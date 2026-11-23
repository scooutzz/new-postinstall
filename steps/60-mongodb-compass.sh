#!/usr/bin/env bash
# Install MongoDB Compass and adapt its launcher to this machine.
#
# The package ships a launcher that does not work everywhere, so a per-user
# launcher is generated from the system one. It lives in the user application
# directory and therefore survives package updates, which never touch it.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/common.sh
source "$SCRIPT_DIR/../lib/common.sh"

readonly COMPASS_PACKAGE="mongodb-compass-bin"
readonly COMPASS_COMMAND="mongodb-compass"
readonly COMPASS_DESKTOP="mongodb-compass.desktop"
readonly SYSTEM_DESKTOP="/usr/share/applications/$COMPASS_DESKTOP"
readonly USER_APPLICATIONS_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
readonly USER_DESKTOP="$USER_APPLICATIONS_DIR/$COMPASS_DESKTOP"

# QXL is the virtual GPU of remote desktops. Chromium needs the X11 software
# renderer there, the Wayland backend does not start at all.
readonly QXL_VENDOR_ID="0x1b36"
readonly QXL_DEVICE_ID="0x0100"

temporary_desktop=""

cleanup() {
  [[ -z "$temporary_desktop" ]] || rm -f -- "$temporary_desktop"
}
trap cleanup EXIT

qxl_detected() {
  local device vendor_id device_id

  for device in /sys/class/drm/card*/device; do
    [[ -r "$device/vendor" && -r "$device/device" ]] || continue

    read -r vendor_id <"$device/vendor" || true
    read -r device_id <"$device/device" || true

    if [[ "$vendor_id" == "$QXL_VENDOR_ID" && "$device_id" == "$QXL_DEVICE_ID" ]]; then
      return 0
    fi
  done

  return 1
}

require_omarchy
require_cmd awk

log "Installing MongoDB Compass"
pkg_add_aur "$COMPASS_PACKAGE"

has_cmd "$COMPASS_COMMAND" || die "$COMPASS_COMMAND was not installed"
[[ -r "$SYSTEM_DESKTOP" ]] || die "System launcher not found: $SYSTEM_DESKTOP"

exec_line="env MONGODB_COMPASS_TEST_LOG_DIR=/dev/null $COMPASS_COMMAND --gtk-version=3"

if qxl_detected; then
  exec_line+=" --ozone-platform=x11 --disable-gpu"
  log "QXL virtual GPU detected; using the X11 software renderer"
fi

exec_line+=" --password-store=\"gnome-libsecret\" --ignore-additional-command-line-flags %U"

# Only the Exec line is replaced; every other field of the system launcher is
# kept as it is.
mkdir -p -- "$USER_APPLICATIONS_DIR"
temporary_desktop="$(mktemp --tmpdir="$USER_APPLICATIONS_DIR" ".mongodb-compass.XXXXXX.desktop")"

awk -v exec_line="$exec_line" '
  !replaced && /^Exec=/ {
    print "Exec=" exec_line
    replaced = 1
    next
  }
  { print }
  END { if (!replaced) exit 1 }
' "$SYSTEM_DESKTOP" >"$temporary_desktop" ||
  die "Could not build the launcher"

if has_cmd desktop-file-validate; then
  desktop-file-validate "$temporary_desktop" ||
    die "The generated launcher is invalid"
fi

install -m 0644 -- "$temporary_desktop" "$USER_DESKTOP"

if has_cmd update-desktop-database; then
  update-desktop-database "$USER_APPLICATIONS_DIR"
fi

ok "MongoDB Compass is installed and its launcher is configured"
