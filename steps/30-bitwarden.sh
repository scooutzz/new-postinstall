#!/usr/bin/env bash
# Install Bitwarden, the desktop vault and its command line companion.
#
# Both packages come from the official Arch repositories, so the Omarchy
# package helper is enough. The desktop application is started once at the end
# so the vault can be unlocked right away.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/common.sh
source "$SCRIPT_DIR/../lib/common.sh"

readonly BITWARDEN_PACKAGES=(bitwarden bitwarden-cli)

require_omarchy

log "Installing Bitwarden"
pkg_add "${BITWARDEN_PACKAGES[@]}"

if has_graphical_session && desktop_id="$(desktop_id_for bitwarden)"; then
  launch_app "$desktop_id"
else
  warn "Bitwarden was installed; start it from the app launcher when you need it"
fi

ok "Bitwarden is installed"
