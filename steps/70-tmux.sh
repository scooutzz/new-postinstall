#!/usr/bin/env bash
# Install tmux and the configuration.
#
# The configuration lives in the repository, so it is versioned and survives a
# reinstall. ~/.config/tmux/tmux.conf is a link to it: edit the file in the
# repository and reload tmux (prefix + q) to apply the change.
#
# The plugins declared in the configuration (set -g @plugin 'owner/name') are
# installed with TPM, the plugin manager tmux uses. Without a declaration
# there is nothing to install and TPM is not even cloned.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/common.sh
source "$SCRIPT_DIR/../lib/common.sh"

readonly TMUX_CONFIG_SOURCE="$(realpath "$SCRIPT_DIR/../config/tmux/tmux.conf")"
readonly TMUX_CONFIG_TARGET="${XDG_CONFIG_HOME:-$HOME/.config}/tmux/tmux.conf"
readonly TPM_REPO="https://github.com/tmux-plugins/tpm"
readonly TPM_DIR="$HOME/.tmux/plugins/tpm"

require_omarchy

log "Installing tmux"
pkg_add tmux

[[ -r "$TMUX_CONFIG_SOURCE" ]] || die "Missing tmux configuration: $TMUX_CONFIG_SOURCE"

ensure_symlink "$TMUX_CONFIG_SOURCE" "$TMUX_CONFIG_TARGET"

# The plugins the configuration asks for. grep finds nothing when the
# configuration declares no plugin, which is not an error here.
declared_plugins() {
  grep -oE "^[[:space:]]*set[[:space:]]+-g[[:space:]]+@plugin[[:space:]]+'[^']+'" \
    "$TMUX_CONFIG_SOURCE" |
    sed -E "s/.*'([^']+)'.*/\1/" |
    sort -u || true
}

plugins="$(declared_plugins)"

if [[ -n "$plugins" ]]; then
  ensure_git_checkout "$TPM_REPO" "$TPM_DIR"

  while IFS= read -r plugin; do
    [[ -n "$plugin" ]] || continue
    log "Installing the tmux plugin $plugin"
    "$TPM_DIR/bin/install_plugins" ||
      warn "Could not install the tmux plugin $plugin"
  done <<<"$plugins"
else
  ok "The configuration declares no tmux plugin"
fi

# Apply the configuration to a running tmux server.
omarchy restart tmux

ok "tmux is installed and configured"
