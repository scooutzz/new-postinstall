#!/usr/bin/env bash
# Install the browsers, and make one of them the default.
#
# Every browser in BROWSERS is installed and set up the way Omarchy sets up its
# own Chromium browsers: the same flags, the same three bundled extensions, the
# same native messaging hosts, the same managed policies and the same theme
# color.
#
# The default browser is the first thing the step asks for, in the terminal, with
# the browser that is already the default selected, so pressing Enter keeps it.
# A run that cannot ask leaves the default alone, and
# OMARCHY_POSTINSTALL_BROWSER answers the question without asking:
#
#   OMARCHY_POSTINSTALL_BROWSER=helium ./install.sh --only browser
#
# The browsers are installed after the answer, and the one that was chosen
# becomes the default. Removing a browser from BROWSERS only stops this step
# from installing it; it never removes a browser that is already there.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/common.sh
source "$SCRIPT_DIR/../lib/common.sh"

readonly OMARCHY_ROOT="${OMARCHY_PATH:-/usr/share/omarchy}"

readonly BROWSERS=(
  brave-origin
  helium
)

# The browser that becomes the default when the question cannot be asked and
# the current default is not one of the installed browsers.
readonly FALLBACK_BROWSER="brave-origin"

# ---- Helium ----------------------------------------------------------------

readonly HELIUM_PACKAGE="helium-browser-bin"
readonly HELIUM_COMMAND="helium-browser"
readonly HELIUM_DESKTOP="helium.desktop"
readonly HELIUM_PROFILE="${XDG_CONFIG_HOME:-$HOME/.config}/net.imput.helium"
readonly HELIUM_FLAGS="${XDG_CONFIG_HOME:-$HOME/.config}/helium-browser-flags.conf"
readonly OMARCHY_FLAGS="$OMARCHY_ROOT/config/chromium-flags.conf"
readonly HOST_TEMPLATES="$OMARCHY_ROOT/default/chromium/native-messaging-hosts"

require_omarchy

# ---- Brave Origin ----------------------------------------------------------

# Omarchy knows this browser, so its own installer does the whole setup.
install_brave_origin() {
  log "Installing Brave Origin"
  omarchy install browser brave-origin || die "Could not install Brave Origin"
}

# ---- Helium ----------------------------------------------------------------

# The binary behind the wrapper, which is what carries the paths Helium was
# built with.
helium_binary() {
  local wrapper real

  wrapper="$(command -v "$HELIUM_COMMAND" 2>/dev/null || true)"
  [[ -n "$wrapper" ]] || return 1

  real="$(readlink -f -- "$wrapper")"
  printf '%s\n' "$(dirname -- "$real")/helium"
}

# The directory Helium reads its managed policies from. Chromium embeds that
# path in the binary, so it is read from there rather than assumed: a future
# Helium may not use the Chromium one.
helium_policy_dir() {
  local binary path

  binary="$(helium_binary || true)"

  if [[ -n "$binary" && -x "$binary" ]] && has_cmd strings; then
    path="$(strings -a "$binary" 2>/dev/null |
      grep -oE '^/etc/[A-Za-z0-9._-]+/policies$' | head -1 || true)"
    if [[ -n "$path" ]]; then
      printf '%s/managed\n' "$path"
      return 0
    fi
  fi

  printf '%s\n' "/etc/chromium/policies/managed"
}

# Helium reads the Chromium policy directory, so it inherits whatever Omarchy
# set up for Chromium: the defaults, the recommended policy and the theme
# color. Only a machine without Chromium needs the directory to be created.
ensure_helium_policy_dir() {
  local dir="$1"

  if [[ -d "$dir" ]]; then
    ok "Helium reads the policies of $dir"
  else
    log "Creating $dir for Helium"
    sudo_run install -d -m 0755 -o root -g root "$dir" ||
      die "Could not create $dir"

    sudo_run install -m 0644 -o root -g root -T \
      "$OMARCHY_ROOT/default/chromium/policies/omarchy.json" "$dir/omarchy.json" ||
      warn "Could not install the default policies in $dir"

    sudo_run install -d -m 0755 -o root -g root "${dir%/managed}/recommended" &&
      sudo_run install -m 0644 -o root -g root -T \
        "$OMARCHY_ROOT/default/chromium/policies/omarchy-recommended.json" \
        "${dir%/managed}/recommended/omarchy.json" ||
      warn "Could not install the recommended policies"
  fi

  # Google Chrome force-installs the bundled extensions through a policy,
  # because it ignores --load-extension. Helium loads them from its flags file
  # instead, and Chromium refuses that switch while the policy is in force, so
  # the policy must not be in the directory Helium reads.
  if [[ -e "$dir/omarchy-extensions.json" ]]; then
    warn "$dir holds the extension policy of Chrome; Helium will refuse --load-extension and load the extensions twice"
  fi
}

# The flags Omarchy gives its Chromium browsers: the Wayland and keyring
# switches, and the --load-extension line that loads the three bundled
# extensions (Copy URL, Download Video and WhatsApp Slim).
install_helium_flags() {
  [[ -r "$OMARCHY_FLAGS" ]] || die "Missing the Omarchy Chromium flags: $OMARCHY_FLAGS"

  if [[ -f "$HELIUM_FLAGS" ]] && cmp -s -- "$OMARCHY_FLAGS" "$HELIUM_FLAGS"; then
    ok "$HELIUM_FLAGS already holds the Omarchy flags"
    return 0
  fi

  backup_path "$HELIUM_FLAGS"
  install -m 0644 -- "$OMARCHY_FLAGS" "$HELIUM_FLAGS" ||
    die "Could not install $HELIUM_FLAGS"

  ok "Installed the Omarchy flags in $HELIUM_FLAGS"
}

# The bundled extensions talk to two native messaging hosts, which have to be
# registered in the profile of every browser that loads them. The installers of
# Omarchy know the profiles of the browsers it ships, and Helium's is not among
# them.
install_native_host() {
  local name="$1" host="$2"
  local template="$HOST_TEMPLATES/$name.json"
  local directory="$HELIUM_PROFILE/NativeMessagingHosts"
  local target="$directory/$name.json"
  local temporary

  [[ -r "$template" ]] || {
    warn "Missing the native host template: $template"
    return 0
  }
  [[ -x "$host" ]] || {
    warn "Missing the native host: $host"
    return 0
  }

  mkdir -p -- "$directory"
  temporary="$(mktemp --tmpdir="$directory" ".$name.XXXXXXXX")"

  if ! sed "s|__HOST_PATH__|$host|g" "$template" >"$temporary"; then
    rm -f -- "$temporary"
    die "Could not build the native host $name"
  fi

  if [[ -f "$target" ]] && cmp -s -- "$temporary" "$target"; then
    rm -f -- "$temporary"
    ok "The native host $name is already registered"
    return 0
  fi

  if ! install -m 0644 -- "$temporary" "$target"; then
    rm -f -- "$temporary"
    die "Could not install the native host $name"
  fi

  rm -f -- "$temporary"
  ok "Registered the native host $name"
}

# A Chromium browser starts on the system title bar, which gives it Omarchy's
# titlebar when it floats, in place of a frame of its own with only the empty
# end of the tab strip to drag it by. Only a profile that does not exist yet is
# seeded: the browser owns its Preferences once it has run.
seed_helium_title_bar() {
  local preferences="$HELIUM_PROFILE/Default/Preferences"

  if [[ -e "$preferences" ]]; then
    ok "The Helium profile already exists; its preferences are left alone"
    return 0
  fi

  mkdir -p -- "$(dirname -- "$preferences")"
  printf '{"browser":{"custom_chrome_frame":false}}\n' >"$preferences" ||
    warn "Could not seed the Helium preferences"

  ok "Seeded the Helium preferences with the system title bar"
}

install_helium() {
  log "Installing Helium"
  pkg_add_aur "$HELIUM_PACKAGE"

  has_cmd "$HELIUM_COMMAND" || die "$HELIUM_COMMAND was not installed"

  ensure_helium_policy_dir "$(helium_policy_dir)"
  install_helium_flags

  install_native_host "com.omarchy.copy_url" \
    "$OMARCHY_ROOT/bin/omarchy-chromium-copy-url-host"
  install_native_host "com.omarchy.ytdlp" \
    "$OMARCHY_ROOT/bin/omarchy-chromium-ytdlp-host"

  seed_helium_title_bar

  # The theme color reaches Helium through the policy directory it shares with
  # Chromium, which is what this command writes.
  if has_cmd omarchy-theme-set-browser; then
    if timeout 60 omarchy-theme-set-browser; then
      ok "The theme color is applied"
    else
      warn "The theme color could not be applied; run 'omarchy theme set <name>' to retry"
    fi
  else
    warn "omarchy-theme-set-browser is not available; the theme color was not applied"
  fi

  ok "Helium is installed and set up like an Omarchy browser"
}

# ---- The default ----------------------------------------------------------

# "brave-origin" -> "Brave Origin", so the menu reads like a name and not like
# the id the rest of the step uses.
browser_label() {
  local id="$1" word label=""

  for word in ${id//-/ }; do
    label+="${label:+ }${word^}"
  done

  printf '%s\n' "$label"
}

# "Brave Origin" -> "brave-origin".
browser_id() {
  printf '%s\n' "${1,,}" | tr ' ' '-'
}

# The browser that is the default right now, as an id.
current_default_browser() {
  local current

  current="$(omarchy cmd default browser 2>/dev/null || true)"
  printf '%s\n' "${current%.desktop}"
}

# Which browser becomes the default.
#
# An answer given in the environment wins and asks nothing. Otherwise the
# question is asked in the terminal, with the current default already selected,
# so pressing Enter changes nothing. A run that cannot ask leaves the default
# alone when it is one of the installed browsers.
choose_default_browser() {
  local current preselected chosen id
  local -a options=()

  if [[ -n ${OMARCHY_POSTINSTALL_BROWSER:-} ]]; then
    printf '%s\n' "$OMARCHY_POSTINSTALL_BROWSER"
    return 0
  fi

  current="$(current_default_browser)"

  for id in "${BROWSERS[@]}"; do
    options+=("$(browser_label "$id")")
  done

  # The browser that is already the default starts selected, so pressing Enter
  # changes nothing. A default that is not one of the installed browsers cannot
  # be selected, so the fallback takes its place.
  if contains_step "$current" "${BROWSERS[@]}"; then
    preselected="$current"
  else
    preselected="$FALLBACK_BROWSER"
  fi

  # gum draws the menu on the controlling terminal, and the answer comes back
  # through a pipe because it is captured, so the output of this function is
  # never a terminal. The terminal is looked for on the input and on the error
  # stream, which are the ones inherited from the shell that ran the step.
  if { [[ -t 0 ]] || [[ -t 2 ]]; } && has_cmd gum && [[ ${OMARCHY_POSTINSTALL_ASSUME_YES:-} != "1" ]]; then
    chosen="$(printf '%s\n' "${options[@]}" |
      gum choose --header "Which browser should be the default?" \
        --selected "$(browser_label "$preselected")" || true)"

    if [[ -n "$chosen" ]]; then
      printf '%s\n' "$(browser_id "$chosen")"
      return 0
    fi

    warn "No browser was chosen; the default is left as it is"
  fi

  if contains_step "$current" "${BROWSERS[@]}"; then
    printf '%s\n' "$current"
    return 0
  fi

  printf '%s\n' "$FALLBACK_BROWSER"
}

# The handlers Omarchy reads back are in mimeapps.list, where the browser
# itself is kept, so xdg-settings must not see the desktop-specific list.
make_default_helium() {
  require_cmd xdg-settings
  require_cmd xdg-mime

  log "Making Helium the default browser"
  env -u BROWSER XDG_CURRENT_DESKTOP= xdg-settings set default-web-browser "$HELIUM_DESKTOP" ||
    die "Could not make Helium the default browser"

  xdg-mime default "$HELIUM_DESKTOP" x-scheme-handler/http x-scheme-handler/https ||
    die "Could not register Helium as the handler of http and https"
}

make_default() {
  local browser="$1"

  case "$browser" in
    brave-origin)
      log "Making Brave Origin the default browser"
      omarchy default browser brave-origin || die "Could not make Brave Origin the default browser"
      ;;
    helium)
      make_default_helium
      ;;
    *)
      die "Unknown browser: $browser"
      ;;
  esac

  local current
  current="$(omarchy cmd default browser 2>/dev/null || true)"

  if [[ "$current" == "$browser.desktop" ]]; then
    ok "The default browser is $current"
  else
    warn "The default browser reads back as '${current:-unknown}'"
  fi
}

# ---- Run ------------------------------------------------------------------

# The question comes first. Asking it before anything is installed means the
# choice is made before the first sudo prompt, and the answer is what the step
# ends with whatever happens in between.
chosen="$(choose_default_browser)"

contains_step "$chosen" "${BROWSERS[@]}" ||
  die "The default browser '$chosen' is not one of the installed ones: ${BROWSERS[*]}"

for browser in "${BROWSERS[@]}"; do
  case "$browser" in
    brave-origin) install_brave_origin ;;
    helium) install_helium ;;
    *) die "Unknown browser in BROWSERS: $browser" ;;
  esac
done

make_default "$chosen"

ok "The browsers are installed and $chosen is the default"
