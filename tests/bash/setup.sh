#!/usr/bin/env bash
# Set up the reference used by difftest.sh: a zsh that needs no root and the
# plugin itself.
#
#   tests/setup.sh
#
# The zsh of the system is used when it is installed; otherwise the package
# is unpacked under $ZSH_ROOT (no root needed, the package is only unpacked).

set -euo pipefail

ZSH_ROOT=${ZSH_ROOT:-/tmp/opencode/zshroot}
PLUGIN_DIR=${PLUGIN_DIR:-/tmp/opencode/zsh-syntax-highlighting}
PLUGIN_URL=https://github.com/zsh-users/zsh-syntax-highlighting
AS_PLUGIN_DIR=${AS_PLUGIN_DIR:-/tmp/opencode/zsh-autosuggestions}
AS_PLUGIN_URL=https://github.com/zsh-users/zsh-autosuggestions

mkdir -p "$(dirname "$ZSH_ROOT")"

# the plugin
if [[ ! -r $PLUGIN_DIR/zsh-syntax-highlighting.zsh ]]; then
  echo "Fetching the plugin..."
  rm -rf "$PLUGIN_DIR"
  git clone --depth 1 -q "$PLUGIN_URL" "$PLUGIN_DIR"
fi
echo "plugin: $PLUGIN_DIR"

# the plugin of the auto-suggestion
if [[ ! -r $AS_PLUGIN_DIR/zsh-autosuggestions.zsh ]]; then
  echo "Fetching the plugin of the auto-suggestion..."
  rm -rf "$AS_PLUGIN_DIR"
  git clone --depth 1 -q "$AS_PLUGIN_URL" "$AS_PLUGIN_DIR"
fi
echo "auto-suggestion plugin: $AS_PLUGIN_DIR"

# zsh
if command -v zsh >/dev/null 2>&1; then
  echo "zsh: $(command -v zsh)"
  exit 0
fi

if [[ ! -x $ZSH_ROOT/usr/bin/zsh ]]; then
  echo "Unpacking zsh into $ZSH_ROOT (no root needed)..."
  url=$(pacman -Sp zsh 2>/dev/null | tail -1)
  if [[ -z $url ]]; then
    echo "Could not find the zsh package; install zsh or set ZSH_ROOT." >&2
    exit 1
  fi
  tmp=$(mktemp)
  curl -fsSL -o "$tmp" "$url"
  mkdir -p "$ZSH_ROOT"
  bsdtar -xf "$tmp" -C "$ZSH_ROOT"
  rm -f "$tmp"
fi
echo "zsh: $ZSH_ROOT/usr/bin/zsh"
