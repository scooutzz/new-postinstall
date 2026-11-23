#!/usr/bin/env bash
# Install the Neovim configuration.
#
# The configuration lives in its own git repository. It is checked out under
# the XDG data directory and ~/.config/nvim becomes a symlink to it, so the
# setup survives an update of this postinstall and can be refreshed with a
# plain `git pull` inside the checkout.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/common.sh
source "$SCRIPT_DIR/../lib/common.sh"

readonly NVIM_REPO="https://github.com/scooutzz/nvim.git"
readonly NVIM_CHECKOUT="${XDG_DATA_HOME:-$HOME/.local/share}/omarchy-postinstall/neovim"
readonly NVIM_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/nvim"

require_omarchy

log "Installing Neovim"
pkg_add neovim

if [[ -d "$NVIM_CHECKOUT/.git" ]]; then
  ensure_git_checkout "$NVIM_REPO" "$NVIM_CHECKOUT"
  update_git_checkout "$NVIM_CHECKOUT"
else
  # An existing ~/.config/nvim that already is a checkout of the same
  # repository is moved instead of cloned again, so the local history and any
  # uncommitted work are kept.
  if git_matches_remote "$NVIM_CONFIG" "$NVIM_REPO"; then
    log "Moving the existing checkout to $NVIM_CHECKOUT"
    mkdir -p -- "$(dirname -- "$NVIM_CHECKOUT")"
    mv -- "$NVIM_CONFIG" "$NVIM_CHECKOUT" || die "Could not move $NVIM_CONFIG"
  fi

  ensure_git_checkout "$NVIM_REPO" "$NVIM_CHECKOUT"
fi

ensure_symlink "$NVIM_CHECKOUT" "$NVIM_CONFIG"

# Neovim becomes the editor Omarchy opens for "Edit" and similar actions.
omarchy default editor nvim || warn "Could not set Neovim as the default editor"

ok "Neovim is configured at $NVIM_CONFIG"
