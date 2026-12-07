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
  if pkg_present bitwarden-cli; then
    warn "The 'bitwarden-cli' package is installed; it drags in nodejs-lts-jod, which conflicts with the nodejs package yt-dlp needs"
    return 0
  fi

  # The command has to answer, not only exist: a wrapper left behind by an
  # older Omarchy release can be there while the tool it wraps is gone.
  if has_cmd "$BITWARDEN_CLI_COMMAND" && "$BITWARDEN_CLI_COMMAND" --version >/dev/null 2>&1; then
    ok "The Bitwarden CLI ($BITWARDEN_CLI_COMMAND) is already installed"
    return 0
  fi

  if ! has_cmd mise; then
    warn "mise is not available; install the Bitwarden CLI by hand with 'mise use -g $BITWARDEN_CLI_PACKAGE'"
    return 0
  fi

  # 'omarchy mise install' no longer installs anything: it only retires the
  # wrapper an older release left in ~/.local/bin. Declaring the tool in the
  # global mise config is what puts the command on the PATH, through the shims
  # of mise, and it survives a reinstall of the machine.
  log "Installing the Bitwarden CLI through mise"
  mise use -g --quiet "$BITWARDEN_CLI_PACKAGE" || die "Could not install the Bitwarden CLI"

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
