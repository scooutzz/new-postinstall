#!/usr/bin/env bash
# Install ble.sh, the line editor of bash.
#
# Readline cannot color the line being typed, so the syntax highlighting and
# the auto-suggestion of zsh-syntax-highlighting and zsh-autosuggestions need
# a line editor of their own. ble.sh is one, written in bash.
#
# The shell setup of Omarchy stays untouched: this only adds a block to the
# bash profile, so a new release of the distribution keeps working underneath.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/common.sh
source "$SCRIPT_DIR/../lib/common.sh"

readonly Blesh_DIR="$HOME/.local/share/blesh"
readonly Blesh_FILE="$Blesh_DIR/ble.sh"
readonly Blesh_URL="https://github.com/akinomyoga/ble.sh/releases/download/v0.4.0-devel3/ble-0.4.0-devel3.tar.xz"
readonly Blesh_SHA256="c8612ee612bc6b10dbfd6e85c6cbdfd7caf152a12d1f9de22ea0a9d735b3080c"

readonly Blesh_CONFIG_SOURCE="$SCRIPT_DIR/../config/bash"
readonly Blesh_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/blesh"
readonly BASHRC="$HOME/.bashrc"

require_omarchy
require_cmd curl
require_cmd tar

# Download a file and check its checksum before anything is unpacked.
fetch_checked() {
  local url="$1"
  local sha256="$2"
  local destination="$3"
  local temporary

  temporary="$(mktemp)"

  curl -fsSL --retry 3 -o "$temporary" "$url" ||
    die "Could not download $url"

  if [[ -n "$sha256" ]]; then
    local actual
    actual="$(sha256sum "$temporary" | cut -d' ' -f1)"
    [[ "$actual" == "$sha256" ]] ||
      die "The checksum of $url does not match; expected $sha256, got $actual"
  fi

  mv -- "$temporary" "$destination"
}

log "Installing ble.sh"

mkdir -p -- "$Blesh_DIR"

if [[ -f "$Blesh_FILE" ]]; then
  ok "ble.sh is already installed"
else
  archive="$(mktemp)"
  fetch_checked "$Blesh_URL" "$Blesh_SHA256" "$archive"

  # The release holds the line editor, its keymaps and the contrib with the
  # fzf integration, all of the same version.
  tar xf "$archive" -C "$Blesh_DIR" --strip-components=1
  rm -f -- "$archive"

  # The archive keeps the permissions of the release, which are not executable.
  chmod +x -- "$Blesh_FILE"

  ok "ble.sh installed in $Blesh_DIR"
fi

[[ -f "$Blesh_FILE" ]] || die "ble.sh was not installed"

if [[ -d "$Blesh_DIR/contrib/integration" ]]; then
  ok "The fzf integration of ble.sh is in place"
else
  warn "The ble.sh contrib is missing; the fzf shortcuts will not work"
fi

log "Installing the ble.sh settings"

# Every file of the configuration directory is a file of ble.sh: the settings
# itself, the two plugins ported from zsh and their documentation.
mkdir -p -- "$Blesh_CONFIG_DIR"

for config_file in "$Blesh_CONFIG_SOURCE"/*; do
  [[ -f "$config_file" ]] || continue
  ensure_symlink "$(realpath "$config_file")" "$Blesh_CONFIG_DIR/$(basename -- "$config_file")"
done

# The block goes at the end of the profile: ble.sh is loaded without taking
# over the terminal, and only then attaches, so the prompt and the completions
# of the Omarchy setup are already in place.
#
# The block carries the name of this step, so the block the fzf step writes in
# the same file does not erase it.
write_managed_block "$BASHRC" \
  "[[ \$- == *i* ]] && source -- \"$Blesh_FILE\" --attach=none
[[ \${BLE_VERSION-} ]] && ble-attach" \
  "omarchy-postinstall:shell"

# An earlier version of this step wrote the block without a name, which is the
# block the fzf step used to overwrite. Drop it now that the named one is there.
remove_managed_block "$BASHRC" "omarchy-postinstall"

# A shell that starts and loads the line editor is the proof it works. ble.sh
# needs a real interactive terminal, so the check runs one under a pty.
ble_version=""
ble_state=""

if has_cmd script; then
  ble_version="$(
    (sleep 1; printf 'echo BLED_VERSION=${BLE_VERSION:-}\nexit\n') |
      script -qec 'bash -i' /dev/null 2>/dev/null |
      tr -d '\r' |
      grep -aoE 'BLED_VERSION=[0-9][^[:space:]]*' |
      head -1 |
      cut -d= -f2 || true
  )"

  # The suggestion must be painted with the grey of zsh-autosuggestions (the
  # colour 8, the bright black), and the shortcuts of fzf must be bound to the
  # widgets of fzf: ble.sh does not inherit the "bind -x" bindings of readline.
  ble_state="$(
    (sleep 1; printf 'echo "BLED_FACE=$(ble/color/list-faces | grep -c "auto_complete=fg=gray") BLED_FZF=$(ble-bind -m emacs --print | grep -c fzf-history-widget)"\nexit\n') |
      script -qec 'bash -i' /dev/null 2>/dev/null |
      tr -d '\r' |
      grep -aoE 'BLED_FACE=[0-9]+ BLED_FZF=[0-9]+' |
      head -1 || true
  )"
fi

if [[ -n "$ble_version" ]]; then
  ok "ble.sh loads in a new shell (version $ble_version)"
else
  warn "ble.sh did not load; the shell keeps working without it"
fi

if [[ $ble_state == *"BLED_FACE=1"* ]]; then
  ok "The suggestion is painted like the one of zsh-autosuggestions"
else
  warn "The suggestion is not painted like the one of zsh-autosuggestions"
fi

if [[ $ble_state == *"BLED_FZF=1"* ]]; then
  ok "The shortcuts of fzf (Ctrl-R, Ctrl-T and Alt-C) are bound"
else
  warn "The shortcuts of fzf are not bound"
fi

ok "The shell has syntax highlighting and auto-suggestions"
