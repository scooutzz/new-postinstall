#!/usr/bin/env bash
# Install the extensions of the Omarchy menu that live in this repository.
#
# The menu of the shell is a JSONC file: the package ships the default one,
# and ~/.config/omarchy/extensions holds what was added to it. The repository
# holds that file, so the rows added here survive a reinstall of the package.
#
# The command behind a row is installed next to it, in ~/.local/bin, which is
# in the PATH of the login shell the menu runs its actions with.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/common.sh
source "$SCRIPT_DIR/../lib/common.sh"

readonly REPO_CONFIG_DIR="$(realpath "$SCRIPT_DIR/../config/omarchy")"
readonly OMARCHY_EXTENSIONS_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/extensions"
readonly LOCAL_BIN_DIR="${XDG_BIN_HOME:-$HOME/.local/bin}"
readonly TOGGLES_STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/toggles/hypr"

require_omarchy

log "Installing the extensions of the Omarchy menu"

mkdir -p -- "$OMARCHY_EXTENSIONS_DIR" "$LOCAL_BIN_DIR" "$TOGGLES_STATE_DIR"

# The menu file of the user: the repository holds it, and it is linked into
# place, so a row added there is edited in the repository.
ensure_symlink "$REPO_CONFIG_DIR/omarchy-menu.jsonc" "$OMARCHY_EXTENSIONS_DIR/omarchy-menu.jsonc"

# The command behind the row of the software cursor. It is linked as well, so
# it keeps working when the repository is moved.
ensure_symlink "$REPO_CONFIG_DIR/omarchy-toggle-no-hardware-cursors" "$LOCAL_BIN_DIR/omarchy-toggle-no-hardware-cursors"

# The setting of the cursor is kept in this directory, where Hyprland looks
# for it on every start. It is only created: an existing setting belongs to
# the user and is never touched.
ok "The extensions of the Omarchy menu are installed"
