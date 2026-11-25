#!/usr/bin/env bash
# Differential test of the auto-suggestion.
#
# The reference is the real zsh-autosuggestions running in zsh; the
# implementation is the one of ble.sh, configured by
# ~/.config/blesh/zsh-autosuggestions.bash.  For every prefix of the corpus,
# the entry of the history that the two suggest is compared.
#
# The zsh used here is the one of the system, or the one unpacked under
# $ZSH_ROOT (see setup.sh).

set -u

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

ZSH_ROOT=${ZSH_ROOT:-/tmp/opencode/zshroot}
ZSH_BIN=$ZSH_ROOT/usr/bin/zsh
[[ -x $ZSH_BIN ]] || ZSH_BIN=$(command -v zsh || true)
PLUGIN_DIR=${PLUGIN_DIR:-/tmp/opencode/zsh-autosuggestions}
OUR_IMPL=${OUR_IMPL:-$HOME/.config/blesh/zsh-autosuggestions.bash}
CORPUS=${1:-$here/suggest-corpus.txt}

[[ -x $ZSH_BIN ]] || { echo "zsh not found (set ZSH_ROOT)" >&2; exit 1; }
[[ -r $PLUGIN_DIR/zsh-autosuggestions.zsh ]] || { echo "plugin not found in $PLUGIN_DIR" >&2; exit 1; }
[[ -r $OUR_IMPL ]] || { echo "implementation not found: $OUR_IMPL" >&2; exit 1; }

# The history used by the test, the oldest entry first.
history_file=$(mktemp)
cat >"$history_file" <<'HEOF'
alpha one
beta two
alpha three
gamma four
HEOF

# ---------------------------------------------------------------- reference --

# The oracle: the real plugin, on the prefixes given on stdin.  The history is
# the one of the test, and the suggestion of each prefix is printed.
oracle=$(mktemp)
cat >"$oracle" <<ZEOF
typeset -g module_path=($ZSH_ROOT/usr/lib/zsh/5.9.2 \${module_path})
FPATH=$ZSH_ROOT/usr/share/zsh/functions:\$FPATH
zmodload zsh/zle
zmodload zsh/parameter

. $PLUGIN_DIR/zsh-autosuggestions.zsh

# the history of the test, the oldest entry first
while IFS= read -r entry; do
  print -s -- "\$entry"
done < $history_file

typeset BUFFER CURSOR
while IFS= read -r prefix; do
  BUFFER=\$prefix
  CURSOR=\${#BUFFER}
  _zsh_autosuggest_fetch_suggestion "\$prefix"
  print -rn -- "\${suggestion}"
  print
done
ZEOF

# --------------------------------------------------------------- ours ---

# The implementation, with the history of the test already in place.
ours=$(mktemp)
cat >"$ours" <<'BEOF'
source "$OUR_IMPL"

# the history of ble.sh, with the entries of the test
mapfile -t _ble_history <"$HISTORY_FILE"
_ble_history_edit=("${_ble_history[@]}")
_ble_history_count=${#_ble_history[@]}
_ble_history_load_done=1

while IFS= read -r prefix; do
  ret=
  ble/complete/auto-complete/source:history/.search-heavy "$prefix" 2>/dev/null
  printf '%s\n' "$ret"
done
BEOF

export HISTORY_FILE="$history_file"

reference=$(<"$CORPUS" | "$ZSH_BIN" "$oracle" 2>/dev/null)
ours=$(<"$CORPUS" | OUR_IMPL="$OUR_IMPL" bash "$ours" 2>/dev/null)

# ---------------------------------------------------------------- compare --

total=0
same=0
declare -a failures=()

mapfile -t prefixes <"$CORPUS"
mapfile -t reference_lines <<<"$reference"
mapfile -t ours_lines <<<"$ours"

for ((i = 0; i < ${#prefixes[@]}; i++)); do
  prefix=${prefixes[i]}
  [[ -z $prefix ]] && continue
  [[ $prefix == \#* ]] && continue
  total=$((total + 1))

  ref=${reference_lines[i]:-}
  our=${ours_lines[i]:-}

  if [[ $ref == "$our" ]]; then
    same=$((same + 1))
  else
    failures+=("$prefix")
    if [[ ${VERBOSE:-0} == 1 ]]; then
      echo "=== MISMATCH: $prefix"
      echo "--- reference (zsh plugin): $ref"
      echo "--- ours: $our"
    fi
  fi
done

rm -f "$oracle" "$ours" "$history_file"

echo
echo "identical: $same/$total"
if ((${#failures[@]})); then
  echo "differing:"
  printf '  %s\n' "${failures[@]}"
  exit 1
fi

# ------------------------------------------------------------------ colour --

# The colour of the suggestion: the plugin paints it with fg=8, the bright
# black of the terminal.  The face of ble.sh must be that same colour.
#
# The bytes on the wire are not compared here: the SGR that ble.sh emits
# depends on what the terminal says it understands, and the check runs in a
# pty that does not answer to that.  What is compared is the colour itself.
colour_oracle=$(mktemp)
cat >"$colour_oracle" <<ZEOF
typeset -g module_path=($ZSH_ROOT/usr/lib/zsh/5.9.2 \${module_path})
FPATH=$ZSH_ROOT/usr/share/zsh/functions:\$FPATH
zmodload zsh/zle
zmodload zsh/parameter

. $PLUGIN_DIR/zsh-autosuggestions.zsh

# the region of the suggestion, as the plugin writes it
typeset -a region_highlight
BUFFER=abc
CURSOR=3
POSTDISPLAY=def
_zsh_autosuggest_highlight_apply
print -rn -- "\${region_highlight[1]}"
ZEOF

colour_reference=$("$ZSH_BIN" "$colour_oracle" 2>/dev/null)
rm -f "$colour_oracle"

# the face of ble.sh, and the name that ble.sh gives to the colour
colour_ours=$(
  (sleep 1; printf 'echo "BLED_FACE=$(ble/color/list-faces | grep -c "auto_complete=fg=$(ble/color/.color2name 8)")"\nexit\n') |
    script -qec 'bash -i' /dev/null 2>/dev/null |
    tr -d '\r' |
    grep -aoE 'BLED_FACE=[0-9]+' |
    head -1 || true
)

echo
echo "colour of the suggestion:"
echo "  reference (zsh plugin): $colour_reference"
echo "  ours (ble.sh):          $colour_ours"

if [[ $colour_reference == *"fg=8"* && $colour_ours == *"BLED_FACE=1"* ]]; then
  echo "  ok: the same grey"
else
  echo "  FAIL: not the same grey"
  exit 1
fi
