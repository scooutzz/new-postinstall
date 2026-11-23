#!/usr/bin/env bash
# Install Brave Origin and make it the default browser.
#
# Both actions go through the Omarchy CLI: the installer takes care of the
# package, the browser policy and the theme integration, and the default
# command updates the XDG handler used by the launcher.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/common.sh
source "$SCRIPT_DIR/../lib/common.sh"

readonly BROWSER="brave-origin"

require_omarchy

log "Installing $BROWSER"
omarchy install browser "$BROWSER" || die "Could not install $BROWSER"

log "Making $BROWSER the default browser"
omarchy default browser "$BROWSER" || die "Could not make $BROWSER the default browser"

ok "$BROWSER is installed and set as the default browser"
