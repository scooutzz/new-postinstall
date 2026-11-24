#!/usr/bin/env bash
# Check the shell setup: it opens without errors and the line editor works.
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

# Types a text one character at a time. The highlighter of ble.sh classifies
# the command word while the line is being typed, so a line that arrives all
# at once is not classified at all.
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

version="$(printf 'echo BLED=${BLE_VERSION:-}\nexit\n' |
  script -qec 'bash -i' /dev/null 2>/dev/null |
  tr -d '\r' |
  grep -aoE 'BLED=[0-9][^[:space:]]*' |
  head -1 |
  cut -d= -f2 || true)"

if [[ -n "$version" ]]; then
  ok "o ble.sh carregou (versao $version)"
else
  fail "o ble.sh nao carregou"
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

printf '\n== 3. o highlighting funciona ==\n'

output="$(shell_output 'clear ')"

if printf '%s\n' "$output" | grep -aqE "${ESC}\[[0-9;]*m"; then
  ok "a linha e colorida"
else
  fail "a linha nao foi colorida"
fi

printf '\n== 4. o ble.sh esta no estado dele ==\n'

offenders="$(grep -nE "^[[:space:]]*ble-face|^[[:space:]]*ble-bind|^[[:space:]]*bleopt|^[[:space:]]*blehook" \
  "$ROOT/config/bash/init.sh" || true)"

if [[ -n "$offenders" ]]; then
  printf '%s\n' "$offenders"
  fail "a configuracao mexe nas faces ou nas binds do ble.sh"
else
  ok "nenhuma face, bind ou opcao alterada"
fi

printf '\n'
if [[ $failures -gt 0 ]]; then
  printf '%d verificacao(oes) falharam\n' "$failures"
  exit 1
fi

printf 'tudo certo\n'
