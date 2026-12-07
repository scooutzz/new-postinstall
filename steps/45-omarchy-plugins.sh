#!/usr/bin/env bash
# Install the Omarchy shell plugins that live in their own git repositories.
#
# A plugin runs as code inside the shell process, so only repositories that are
# trusted are listed here. Each entry is the id Omarchy uses everywhere else and
# the git URL of the plugin.
#
# A plugin that needs something from the system gets it from its own setup
# function below, which runs once the plugin is on disk.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/common.sh
source "$SCRIPT_DIR/../lib/common.sh"

readonly PLUGINS=(
  "artmins96.l2tp|https://github.com/artmin96/omarchy-l2tp-vpn.git"
  "io.github.scooutzz.ente-auth|https://github.com/scooutzz/omarchy-ente-auth.git"
)

readonly PLUGINS_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/plugins"

# The section of the bar the widgets go to. Both manifests ask for it, so a
# plugin that is enabled without a placement lands there anyway.
readonly BAR_SECTION="right"

require_omarchy
require_cmd jq

plugin_installed() {
  omarchy plugin list --json 2>/dev/null |
    jq -e --arg id "$1" 'any(.[]; .id == $id)' >/dev/null 2>&1
}

plugin_enabled() {
  omarchy plugin list --json 2>/dev/null |
    jq -e --arg id "$1" 'any(.[]; .id == $id and .enabled)' >/dev/null 2>&1
}

# Add the plugin, or update the checkout that is already there. Adding a plugin
# that is installed fails, so the two paths are told apart before anything is
# attempted.
install_plugin() {
  local id="$1" url="$2"

  if plugin_installed "$id"; then
    log "Updating $id"
    omarchy plugin update "$id" --yes ||
      warn "Could not update $id; it stays on the version it has"
  else
    log "Adding $id from $url"
    omarchy plugin add "$url" --enable --yes || die "Could not add $id"
  fi

  if plugin_enabled "$id"; then
    ok "$id is enabled"
  else
    omarchy plugin enable "$id" --section "$BAR_SECTION" ||
      warn "Could not enable $id; run 'omarchy plugin enable $id' to do it by hand"
  fi
}

# The L2TP widget drives NetworkManager, which needs the L2TP plugin of
# NetworkManager and a strongSwan built with IKEv1: the stock package is built
# without it, so a connection fails with "IKE version 1 not supported".
setup_l2tp() {
  pkg_add networkmanager-vpn-plugin-l2tp
  pkg_add_aur strongswan-ikev1
}

# The Ente Auth widget reads the vault with a client of its own and signs in
# with the official Ente CLI. The installer of the plugin installs both into
# ~/.local/bin, checking the digests published with each release, and needs no
# root.
#
# Signing in needs a password and a second factor, so it is never done here:
# the panel offers it on the first run.
setup_ente_auth() {
  local installer="$PLUGINS_DIR/io.github.scooutzz.ente-auth/install.sh"

  if [[ ! -f "$installer" ]]; then
    warn "The Ente Auth installer was not found; open the panel to set it up"
    return 0
  fi

  sh "$installer" --no-login ||
    warn "The Ente Auth setup did not finish; open the panel to run it again"
}

run_setup() {
  local id="$1"

  case "$id" in
    artmins96.l2tp) setup_l2tp ;;
    io.github.scooutzz.ente-auth) setup_ente_auth ;;
    *) ok "$id needs nothing else" ;;
  esac
}

for entry in "${PLUGINS[@]}"; do
  IFS='|' read -r id url <<<"$entry"

  install_plugin "$id" "$url"
  run_setup "$id"
done

ok "The plugins are installed"
