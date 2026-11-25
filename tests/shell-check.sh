#!/usr/bin/env bash
# Check the shell setup: it opens without errors, the plugins ported from zsh
# are loaded and the shortcuts of fzf are bound.
#
# Run it from the repository root:
#   bash tests/shell-check.sh
set -uo pipefail

readonly ESC=$'\033'
readonly ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"

failures=0

fail() {
  printf 'FAIL: %s\n' "$*"
  failures=$((failures + 1))
}

ok() {
  printf 'ok  : %s\n' "$*"
}

# Types a text one character at a time. The highlighter classifies the command
# word while the line is being typed, so a line that arrives all at once is
# not classified at all.
type_slowly() {
  local text="$1"
  local i

  for ((i = 0; i < ${#text}; i++)); do
    printf '%s' "${text:i:1}"
    sleep 0.05
  done
}

# A shell that starts, types the given text and reports everything it
# printed. The line is discarded with Ctrl-C, so nothing is executed and the
# output holds only what the shell itself painted.
#
# The history is empty on purpose: a word that is in the history is drawn as a
# suggestion, not as a command, and that would change what is on the screen.
shell_output() {
  {
    type_slowly "$1"
    sleep 0.3
    printf '\003'
    sleep 0.3
    printf 'exit\n'
  } |
    script -qec 'HISTFILE=/dev/null bash -i' /dev/null 2>&1 |
    tr -d '\r'
}

# Runs a probe in a shell and returns what it printed.
#
# The probe lives in a file: written inline, the shell that runs the test
# would expand the command substitutions before the shell under test sees
# them. One probe per run, because a second line of the same probe never
# reaches the screen.
run_probe() {
  local probe="$1"

  (
    sleep 1
    cat -- "$probe"
    printf 'exit\n'
  ) |
    script -qec 'bash -i' /dev/null 2>/dev/null |
    tr -d '\r' |
    grep -aoE 'BLED_[A-Z_]+=[^ ]*' |
    grep -av '\$' || true
}

# The value of a key in what a probe printed. The shell echoes the line it is
# given before running it, and the echo still has the substitution in it.
probe_value() {
  printf '%s\n' "$1" | grep -aoE "$2=[^ ]*" | tail -1 | cut -d= -f2- || true
}

# The errors the shell printed.
errors_in() {
  printf '%s\n' "$1" |
    grep -aE 'No such file or directory|command not found|: line [0-9]+:|^ble-(face|bind|opt|hook|util|widget):' || true
}

printf '== 1. o shell abre sem erro ==\n'

output="$(shell_output 'exit')"

errors="$(errors_in "$output")"

if [[ -n "$errors" ]]; then
  printf '%s\n' "$errors"
  fail "o shell reportou erros"
else
  ok "nenhum erro no shell"
fi

printf '\n== 2. nada de erro enquanto a linha e digitada ==\n'

for label in 'a linha' 'o menu de completacao' 'a sugestao'; do
  case "$label" in
    'a linha') output="$(shell_output 'echo "texto" $HOME *.txt')" ;;
    'o menu de completacao') output="$(shell_output 'ls /usr/lo'$'\t')" ;;
    'a sugestao') output="$(shell_output 'ec')" ;;
  esac

  errors="$(errors_in "$output")"
  if [[ -n "$errors" ]]; then
    printf '%s\n' "$errors"
    fail "$label reportou erros"
  else
    ok "$label sem erro"
  fi
done

printf '\n== 3. o ble.sh e as portas do zsh estao carregados ==\n'

probe="$(mktemp)"

printf '%s\n' 'echo BLED_VERSION=${BLE_VERSION:-}' >"$probe"
version="$(probe_value "$(run_probe "$probe")" 'BLED_VERSION')"

if [[ -n "$version" ]]; then
  ok "o ble.sh carregou (versao $version)"
else
  fail "o ble.sh nao carregou"
fi

printf '%s\n' 'echo BLED_ZSHHL=$(type -t zshhl_init) BLED_ZSHAS=$(type -t zshas_init)' >"$probe"
plugins="$(run_probe "$probe")"

if [[ $(probe_value "$plugins" 'BLED_ZSHHL') == "function" ]]; then
  ok "o realce de sintaxe do zsh esta carregado"
else
  fail "o realce de sintaxe do zsh nao esta carregado"
fi

if [[ $(probe_value "$plugins" 'BLED_ZSHAS') == "function" ]]; then
  ok "a sugestao do zsh esta carregada"
else
  fail "a sugestao do zsh nao esta carregada"
fi

printf '\n== 4. a sugestao e pintada como a do zsh-autosuggestions ==\n'

printf '%s\n' \
  'echo "BLED_FACE=$(ble/color/list-faces | grep -c "auto_complete=fg=gray") BLED_FZF=$(ble-bind -m emacs --print | grep -c fzf-history-widget)"' \
  >"$probe"
faces="$(run_probe "$probe")"

if [[ $(probe_value "$faces" 'BLED_FACE') == "1" ]]; then
  ok "a sugestao usa o cinza do plugin, sem fundo"
else
  fail "a sugestao nao esta pintada como a do plugin"
fi

if [[ $(probe_value "$faces" 'BLED_FZF') == "1" ]]; then
  ok "os atalhos do fzf (Ctrl-R, Ctrl-T e Alt-C) estao ligados"
else
  fail "os atalhos do fzf nao estao ligados"
fi

printf '%s\n' \
  'echo "BLED_SESSIONIZER=$(ble-bind -m emacs --print | grep -c sessionizer)"' \
  >"$probe"
sessionizer="$(run_probe "$probe")"

if [[ $(probe_value "$sessionizer" 'BLED_SESSIONIZER') == "1" ]]; then
  ok "o Ctrl-F abre o sessionizer"
else
  fail "o Ctrl-F nao abre o sessionizer"
fi

rm -f -- "$probe"

printf '\n== 5. os arquivos de configuracao estao no lugar ==\n'

for file in init.sh zsh-syntax-highlighting.bash zsh-autosuggestions.bash README.md; do
  if [[ -r "$HOME/.config/blesh/$file" ]]; then
    ok "~/.config/blesh/$file"
  else
    fail "~/.config/blesh/$file nao esta no lugar"
  fi
done

printf '\n'
if [[ $failures -gt 0 ]]; then
  printf '%d verificacao(oes) falharam\n' "$failures"
  exit 1
fi

printf 'tudo certo\n'
