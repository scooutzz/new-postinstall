#!/usr/bin/env bash
# Remove the applications Omarchy preinstalls.
#
# The web apps, the preinstalled packages and the keybindings that come with
# them go away. The mise tools Omarchy declares and the agent CLI wrappers in
# ~/.local/bin are left alone, so the machine keeps the tools in daily use.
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
  moonlight-qt
  omacut
  monologue
  omacalc
  omawrite
  hype
  signed
)

require_omarchy

# The web apps installed on this machine. The path is the one the Omarchy
# command uses, so the list and the removal always agree.
web_apps() {
  local file

  for file in "$HOME/.local/share/applications"/*.desktop; do
    [[ -e "$file" ]] || continue
    grep -q "Exec=omarchy-launch-webapp\|Exec=omarchy-webapp-handler" "$file" 2>/dev/null || continue
    basename -- "$file" .desktop
  done
}

apps="$(web_apps)"
installed_packages=()

for package in "${PREINSTALLS_PACKAGES[@]}"; do
  pkg_present "$package" && installed_packages+=("$package")
done

log "The following will be removed:"
for package in "${installed_packages[@]}"; do
  printf '  %s\n' "$package"
done
for app in $apps; do
  printf '  %s\n' "$app"
done
printf '  %s\n' "the keybindings of the preinstalled apps"

confirm "Remove them?" || {
  warn "Nothing was removed"
  exit 0
}

if [[ -n $apps ]]; then
  log "Removing the web apps"
  omarchy webapp remove all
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
