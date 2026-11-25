#!/usr/bin/env bash
# Extract the command lines of the test suite of the plugin, to use them as
# a corpus for the differential test.
#
#   extract-corpus.sh [plugin-dir] > corpus.txt

set -u
PLUGIN_DIR=${1:-/tmp/opencode/zsh-syntax-highlighting}

for file in "$PLUGIN_DIR"/highlighters/*/test-data/*.zsh; do
  [[ -r $file ]] || continue
  # the buffer is set with BUFFER=... ; the setups (aliases, options) are
  # ignored, they are zsh specific
  line=$(sed -n "s/^BUFFER=\$'\(.*\)'$/\1/p" "$file" | head -1)
  if [[ -n $line ]]; then
    printf '%s\n' "$line"
    continue
  fi
  line=$(sed -n "s/^BUFFER='\(.*\)'$/\1/p" "$file" | head -1)
  [[ -n $line ]] && printf '%s\n' "$line"
done
