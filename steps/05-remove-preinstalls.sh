#!/usr/bin/env bash
# Turn off the keybindings of the preinstalled applications, and remove the
# applications that are not used.
#
# The point of this step is the bindings. Omarchy binds a key to every
# application and web app it preinstalls, and the marker this step writes is
# what turns all of them off at once. The applications themselves stay, so a
# binding that is still wanted is added by hand in config/hypr/bindings.lua.
#
# Only what is not on the keep list is removed, and only what Omarchy itself
# ships: a web app that was installed by hand, or that another step of this
# postinstall created, stays where it is.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/common.sh
source "$SCRIPT_DIR/../lib/common.sh"

# The marker Omarchy reads to decide whether the preinstalled bindings are
# still on. It is the same file the native command writes.
readonly PREINSTALLS_MARKER="$HOME/.local/state/omarchy/preinstalls-removed"

# The packages Omarchy preinstalls. Mirrors omarchy-remove-preinstalls.
readonly PREINSTALLS_PACKAGES=(
  aether
  cliamp
  libreoffice-fresh
  pinta
  obsidian
  omacut
  monologue
  omacalc
  omawrite
  hype
  signed
  fantasi
  flowtunes
)

# The ones this machine keeps. Removing and installing a package again only to
# have it back is churn: the application is missing in between and has to be
# downloaded again. The bindings of these go off with the marker, so the ones
# that are wanted are added in config/hypr/bindings.lua.
readonly KEEP_PACKAGES=(
  aether
  cliamp
  monologue
  omacalc
  omacut
  omawrite
)

# The web apps this machine keeps.
readonly KEEP_WEB_APPS=(
  Discord
  WhatsApp
)

readonly OMARCHY_APPLICATIONS="${OMARCHY_PATH:-/usr/share/omarchy}/applications"
readonly USER_APPLICATIONS="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
readonly SHELL_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/shell.json"

require_omarchy

# The web apps Omarchy preinstalls, which are the ones that have a launcher of
# the same name in the Omarchy applications directory. Anything else in the
# user directory was installed by hand and is left alone.
preinstalled_web_apps() {
  local file name

  [[ -d "$OMARCHY_APPLICATIONS" ]] || return 0

  for file in "$USER_APPLICATIONS"/*.desktop; do
    [[ -e "$file" ]] || continue
    name="$(basename -- "$file" .desktop)"
    [[ -f "$OMARCHY_APPLICATIONS/$name.desktop" ]] || continue
    grep -q "Exec=omarchy-launch-webapp\|Exec=omarchy-webapp-handler" "$file" 2>/dev/null || continue
    printf '%s\n' "$name"
  done
}

# True when the web app is pinned in the dock. Removing its launcher leaves the
# pin pointing at something that is gone, which is worth saying out loud.
dock_pinned() {
  local name="$1"

  [[ -r "$SHELL_CONFIG" ]] || return 1
  has_cmd jq || return 1

  jq -e --arg name "$name" 'any(.dock.pinned[]?; . == $name)' "$SHELL_CONFIG" >/dev/null 2>&1
}

mapfile -t preinstalled < <(preinstalled_web_apps)

apps=()
for app in ${preinstalled[@]+"${preinstalled[@]}"}; do
  contains_step "$app" ${KEEP_WEB_APPS[@]+"${KEEP_WEB_APPS[@]}"} && continue
  apps+=("$app")
done

installed_packages=()
for package in "${PREINSTALLS_PACKAGES[@]}"; do
  contains_step "$package" ${KEEP_PACKAGES[@]+"${KEEP_PACKAGES[@]}"} && continue
  pkg_present "$package" && installed_packages+=("$package")
done

if [[ ! -d "$OMARCHY_APPLICATIONS" ]]; then
  warn "The Omarchy applications directory is missing; the web apps are left alone"
fi

log "The following will be removed:"
for package in ${installed_packages[@]+"${installed_packages[@]}"}; do
  printf '  %s\n' "$package"
done
for app in ${apps[@]+"${apps[@]}"}; do
  printf '  %s\n' "$app"
  if dock_pinned "$app"; then
    warn "$app is pinned in the dock, and the pin will point at a launcher that is gone"
  fi
done
printf '  %s\n' "the keybindings of every preinstalled application and web app"

confirm "Remove them?" || {
  warn "Nothing was removed"
  exit 0
}

# The marker turns the preinstalled keybindings off. Hyprland reads it when the
# configuration is loaded. It goes first, because it needs no privileges and a
# run that stops at the removal still leaves the bindings off.
log "Turning the preinstalled keybindings off"
mkdir -p -- "$(dirname -- "$PREINSTALLS_MARKER")"
touch -- "$PREINSTALLS_MARKER"

if [[ ${#apps[@]} -gt 0 ]]; then
  log "Removing the web apps that are not kept"
  for app in "${apps[@]}"; do
    omarchy webapp remove "$app" || warn "Could not remove the $app web app"
  done
fi

if [[ ${#installed_packages[@]} -gt 0 ]]; then
  log "Removing the packages that are not kept"
  omarchy pkg drop "${installed_packages[@]}"
fi

omarchy restart hyprctl

ok "The preinstalled keybindings are off and the unused applications are gone"
