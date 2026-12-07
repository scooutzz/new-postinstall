#!/usr/bin/env bash
# Remove the applications Omarchy preinstalls.
#
# The web apps, the preinstalled packages and the keybindings that come with
# them go away. The mise tools Omarchy declares and the agent CLI wrappers in
# ~/.local/bin are left alone, so the machine keeps the tools in daily use.
#
# Only what Omarchy itself ships is removed: a web app that was installed by
# hand, or that an earlier step of this postinstall created, stays where it is.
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

readonly OMARCHY_APPLICATIONS="${OMARCHY_PATH:-/usr/share/omarchy}/applications"
readonly USER_APPLICATIONS="${XDG_DATA_HOME:-$HOME/.local/share}/applications"

require_omarchy

# The web apps Omarchy preinstalls, which are the ones that have a launcher of
# the same name in the Omarchy applications directory. Anything else in the
# user directory was installed by hand and is left alone, so removing the
# preinstalls never takes a web app of the user with it.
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

mapfile -t apps < <(preinstalled_web_apps)
installed_packages=()

for package in "${PREINSTALLS_PACKAGES[@]}"; do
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
done
printf '  %s\n' "the keybindings of the preinstalled apps"

confirm "Remove them?" || {
  warn "Nothing was removed"
  exit 0
}

if [[ ${#apps[@]} -gt 0 ]]; then
  log "Removing the preinstalled web apps"
  for app in "${apps[@]}"; do
    omarchy webapp remove "$app" || warn "Could not remove the $app web app"
  done
fi

log "Removing the preinstalled TUIs"
omarchy tui remove all

# The marker turns the preinstalled keybindings off. Hyprland reads it when
# the configuration is loaded. It goes first, because it needs no privileges
# and a run that stops at the package removal still leaves the bindings off.
mkdir -p -- "$(dirname -- "$PREINSTALLS_MARKER")"
touch -- "$PREINSTALLS_MARKER"

if [[ ${#installed_packages[@]} -gt 0 ]]; then
  log "Removing the preinstalled packages"
  omarchy pkg drop "${installed_packages[@]}"
fi

omarchy restart hyprctl

ok "The preinstalled applications are gone"
