#!/usr/bin/env bash
# Differential test of the port of zsh-syntax-highlighting for ble.sh.
#
# The reference is the real plugin running in zsh; the implementation is the
# port in ~/.config/blesh/zsh-syntax-highlighting.bash.  For every line of
# the corpus, the regions of the two are compared.
#
# The zsh used here is the one of the system, or the one unpacked under
# $ZSH_ROOT (see setup.sh).

set -u

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

ZSH_ROOT=${ZSH_ROOT:-/tmp/opencode/zshroot}
ZSH_BIN=$ZSH_ROOT/usr/bin/zsh
[[ -x $ZSH_BIN ]] || ZSH_BIN=$(command -v zsh || true)
PLUGIN_DIR=${PLUGIN_DIR:-/tmp/opencode/zsh-syntax-highlighting}
OUR_IMPL=${OUR_IMPL:-$HOME/.config/blesh/zsh-syntax-highlighting.bash}
CORPUS=${1:-$here/corpus.txt}

[[ -x $ZSH_BIN ]] || { echo "zsh not found (set ZSH_ROOT)" >&2; exit 1; }
[[ -r $PLUGIN_DIR/zsh-syntax-highlighting.zsh ]] || { echo "plugin not found in $PLUGIN_DIR" >&2; exit 1; }
[[ -r $OUR_IMPL ]] || { echo "implementation not found: $OUR_IMPL" >&2; exit 1; }

# The oracle: the real plugin, on the buffer given on stdin.
oracle=$(mktemp)
cat >"$oracle" <<ZEOF
typeset -g module_path=($ZSH_ROOT/usr/lib/zsh/5.9.2 \${module_path})
FPATH=$ZSH_ROOT/usr/share/zsh/functions:\$FPATH
zmodload zsh/zle
zmodload zsh/parameter

typeset -a region_highlight
typeset BUFFER CURSOR PREBUFFER WIDGET

BUFFER=\$(cat)
CURSOR=\${#BUFFER}
PREBUFFER=
WIDGET=z-sy-h-test-harness
KEYS_QUEUED_COUNT=0
PENDING=0

. $PLUGIN_DIR/zsh-syntax-highlighting.zsh

ZSH_HIGHLIGHT_HIGHLIGHTERS=(main)

_zsh_highlight_add_highlight() {
  region_highlight+=("\$1 \$2 \$3")
}

_zsh_highlight

print -l -- \$region_highlight
ZEOF

total=0
same=0
declare -a failures=()

while IFS= read -r line || [[ -n $line ]]; do
  [[ -z $line ]] && continue
  [[ $line == \#* ]] && continue
  total=$((total+1))

  reference=$(printf '%s' "$line" | "$ZSH_BIN" "$oracle" 2>/dev/null)
  ours=$(bash "$OUR_IMPL" --regions "$line" 2>/dev/null)

  if [[ $reference == "$ours" ]]; then
    same=$((same+1))
  else
    failures+=("$line")
    if [[ ${VERBOSE:-0} == 1 ]]; then
      echo "=== MISMATCH: $line"
      echo "--- reference (zsh plugin):"
      printf '%s\n' "$reference" | sed 's/^/    /'
      echo "--- ours:"
      printf '%s\n' "$ours" | sed 's/^/    /'
    fi
  fi
done <"$CORPUS"

rm -f "$oracle"

echo
echo "identical: $same/$total"
if ((${#failures[@]})); then
  echo "differing:"
  printf '  %s\n' "${failures[@]}"
fi
