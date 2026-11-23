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
readonly SESSIONIZER_CONF_SOURCE="$(realpath "$SCRIPT_DIR/../config/tmux-sessionizer/tmux-sessionizer.conf")"
readonly SESSIONIZER_CONF_TARGET="${XDG_CONFIG_HOME:-$HOME/.config}/tmux-sessionizer/tmux-sessionizer.conf"
readonly SESSIONIZER_BIN="$HOME/.local/bin/tmux-sessionizer"
readonly SESSIONIZER_POPUP_BIN="$HOME/.local/bin/tmux-sessionizer-popup"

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

  # The script that installs the plugins reads the plugin directory from the
  # running server, so the configuration has to be loaded first.
  omarchy restart tmux

  install_script="$TPM_DIR/scripts/install_plugins.sh"
  [[ -x "$install_script" ]] || install_script="$TPM_DIR/bin/install_plugins"

  log "Installing the tmux plugins"
  if ! "$install_script"; then
    warn "Could not install the tmux plugins; run 'prefix + I' inside tmux to retry"
  fi
else
  ok "The configuration declares no tmux plugin"
fi

# Apply the configuration to a running tmux server.
omarchy restart tmux

# The sessionizer is a script, not a tmux configuration, so it goes to the PATH
# where keybindings can call it by name. Its repository is gone from GitHub,
# so the script is kept in this repository instead of being installed as a
# plugin.
sessionizer_source="$(realpath "$SCRIPT_DIR/../config/tmux-sessionizer/tmux-sessionizer")"
sessionizer_popup_source="$(realpath "$SCRIPT_DIR/../config/tmux-sessionizer/tmux-sessionizer-popup")"

if [[ -x "$sessionizer_source" ]]; then
  ensure_symlink "$sessionizer_source" "$SESSIONIZER_BIN"
else
  warn "The tmux sessionizer was not found in the repository"
fi

# The wrapper that opens the popup with the colors of the current theme.
if [[ -x "$sessionizer_popup_source" ]]; then
  ensure_symlink "$sessionizer_popup_source" "$SESSIONIZER_POPUP_BIN"
else
  warn "The tmux sessionizer popup was not found in the repository"
fi

if [[ -r "$SESSIONIZER_CONF_SOURCE" ]]; then
  ensure_symlink "$SESSIONIZER_CONF_SOURCE" "$SESSIONIZER_CONF_TARGET"
fi

ok "tmux is installed and configured"
