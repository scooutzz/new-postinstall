#!/usr/bin/env bash
# Install the applications that were removed with the preinstalls.
#
# Everything here is something the machine had before, or a better version of
# it: the web apps, the Omarchy applications, and Flea as the file manager.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/common.sh
source "$SCRIPT_DIR/../lib/common.sh"

# The web apps, with the icon each one ships with.
readonly WEB_APPS=(
  "WhatsApp|https://web.whatsapp.com/|whatsapp"
  "Discord|https://discord.com/channels/@me|omarchy-discord"
)

# The Omarchy applications, from the repository Omarchy ships.
readonly OMARCHY_APPS=(
  omacalc
  omawrite
  omacut
  aether
  cliamp
  monologue
)

# The ArtCraft launcher, from the AUR.
readonly ARTCRAFT_APP="artcraft-launcher-appimage"

require_omarchy

log "Installing the web apps"
for entry in "${WEB_APPS[@]}"; do
  IFS='|' read -r name url icon <<<"$entry"

  log "Installing the $name web app"
  omarchy webapp install "$name" "$url" "$icon" ||
    warn "Could not install the $name web app"
done

# The launchers were written, but the desktop database still lists the ones
# that were removed, so the launcher would show entries that no longer exist.
if has_cmd update-desktop-database; then
  update-desktop-database "${XDG_DATA_HOME:-$HOME/.local/share}/applications" ||
    warn "Could not refresh the desktop database"
fi

log "Installing the Omarchy applications"
pkg_add "${OMARCHY_APPS[@]}"

# Flea registers itself as the file manager: the desktop entry for folders,
# the DBus interface every application asks to open a folder, the file chooser
# portal, and the keybindings. It writes its own block into the Hyprland
# bindings, which the repository keeps under version control.
log "Setting Flea as the file manager"
pkg_add flea

if has_cmd flea; then
  flea --default || warn "Could not register Flea as the file manager"
  systemctl --user restart xdg-desktop-portal 2>/dev/null ||
    warn "Could not restart the desktop portal"
else
  warn "Flea was not installed"
fi

# The ArtCraft launcher comes last: it is an extra, and a failure to fetch it
# should not hold the rest back.
if pkg_present "$ARTCRAFT_APP"; then
  ok "$ARTCRAFT_APP is already installed"
else
  log "Installing the ArtCraft launcher"
  omarchy pkg aur add "$ARTCRAFT_APP" ||
    warn "Could not install $ARTCRAFT_APP"
fi

# Apply the keybindings the applications came with.
omarchy restart hyprctl

ok "The applications are installed"
