#!/usr/bin/env bash
# Install Ente Auth, the authenticator used for the TOTP codes.
#
# The package comes from the AUR and is maintained by the Ente team. It brings
# the dependencies the app needs (libsecret for the keyring, the polkit action
# for the system dialogs) and installs the desktop entry and the launcher.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/common.sh
source "$SCRIPT_DIR/../lib/common.sh"

readonly ENTE_AUTH_PACKAGE="ente-auth-bin"
readonly ENTE_AUTH_COMMAND="enteauth"
readonly ENTE_AUTH_DESKTOP="enteauth"

require_omarchy

log "Installing Ente Auth"
pkg_add_aur "$ENTE_AUTH_PACKAGE"

has_cmd "$ENTE_AUTH_COMMAND" || die "The $ENTE_AUTH_COMMAND command was not installed"

# The app registers the enteauth:// scheme, so a code can be imported from
# another application. Registering the handler makes that link work.
if has_cmd xdg-mime; then
  xdg-mime default "$ENTE_AUTH_DESKTOP.desktop" "x-scheme-handler/$ENTE_AUTH_DESKTOP" ||
    warn "Could not register the $ENTE_AUTH_DESKTOP:// link handler"
fi

if has_graphical_session && desktop_id="$(desktop_id_for "$ENTE_AUTH_DESKTOP")"; then
  launch_app "$desktop_id"
else
  warn "Ente Auth was installed; start it from the app launcher when you need it"
fi

ok "Ente Auth is installed"
