#!/usr/bin/env bash
# Install Bitwarden, the desktop vault and its command line companion.
#
# The desktop app is an official Arch package with no conflicts. The CLI is a
# different story: the 'bitwarden-cli' package is a Node build that depends on
# nodejs-lts-jod, and that package conflicts with nodejs, which yt-dlp
# requires. Removing nodejs to fit the CLI in is the wrong trade, so the CLI is
# installed through mise instead, on top of the Node the user already manages.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/common.sh
source "$SCRIPT_DIR/../lib/common.sh"

readonly BITWARDEN_PACKAGE="bitwarden"
readonly BITWARDEN_CLI_PACKAGE="npm:@bitwarden/cli"
readonly BITWARDEN_CLI_COMMAND="bw"

require_omarchy

log "Installing Bitwarden"
pkg_add "$BITWARDEN_PACKAGE"

install_bitwarden_cli() {
  if has_cmd "$BITWARDEN_CLI_COMMAND"; then
    ok "The Bitwarden CLI ($BITWARDEN_CLI_COMMAND) is already installed"
    return 0
  fi

  if pkg_present bitwarden-cli; then
    warn "The 'bitwarden-cli' package is installed; it drags in nodejs-lts-jod, which conflicts with the nodejs package yt-dlp needs"
    return 0
  fi

  log "Installing the Bitwarden CLI through mise"
  omarchy mise install "$BITWARDEN_CLI_PACKAGE" "$BITWARDEN_CLI_COMMAND" ||
    die "Could not install the Bitwarden CLI"

  # The mise wrapper installs the package on the first run, so the command is
  # called once here to make sure it really works.
  if ! "$BITWARDEN_CLI_COMMAND" --version >/dev/null 2>&1; then
    warn "The Bitwarden CLI was installed but did not answer; run '$BITWARDEN_CLI_COMMAND --version' to check it"
    return 0
  fi

  ok "The Bitwarden CLI is available as '$BITWARDEN_CLI_COMMAND'"
}

install_bitwarden_cli

if has_graphical_session && desktop_id="$(desktop_id_for bitwarden)"; then
  launch_app "$desktop_id"
else
  warn "Bitwarden was installed; start it from the app launcher when you need it"
fi

ok "Bitwarden is installed"
