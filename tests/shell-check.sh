#!/usr/bin/env bash
# Check the shell setup: no errors on load, no background colors, the binds.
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
# suggestion, not as a command, and that would hide the colors.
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

# A shell that types several lines in a row, discarding each one.
shell_sequence() {
  local step

  {
    for step in "$@"; do
      type_slowly "$step"
      sleep 0.3
      printf '\003'
      sleep 0.2
    done
    printf 'exit\n'
  } |
    script -qec 'HISTFILE=/dev/null bash -i' /dev/null 2>&1 |
    tr -d '\r'
}

# A shell that types several steps in a row, keeping the line between them.
shell_flow() {
  local step

  {
    for step in "$@"; do
      type_slowly "$step"
      sleep 0.3
    done
    printf '\003'
    sleep 0.2
    printf 'exit\n'
  } |
    script -qec 'HISTFILE=/dev/null bash -i' /dev/null 2>&1 |
    tr -d '\r'
}

# The background colors in what the shell painted.
backgrounds_in() {
  printf '%s\n' "$1" |
    grep -aoE "${ESC}\[[0-9;]*48;[0-9;]*m" |
    sort -u || true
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

printf '\n== 2. nenhuma cor de fundo em lugar nenhum ==\n'

# A line with one of everything the highlighter knows.
probe='echo "texto" $HOME *.txt `true` $(true)'

for label in 'a linha' 'o menu de completacao' 'a sugestao'; do
  case "$label" in
    'a linha') output="$(shell_output "$probe")" ;;
    'o menu de completacao') output="$(shell_output 'ls /usr/lo'$'\t')" ;;
    'a sugestao') output="$(shell_output 'ec')" ;;
  esac

  backgrounds="$(backgrounds_in "$output")"
  if [[ -n "$backgrounds" ]]; then
    printf '%s\n' "$backgrounds" | cat -v
    fail "$label ainda e desenhada com fundo"
  else
    ok "$label sem fundo"
  fi

  errors="$(errors_in "$output")"
  if [[ -n "$errors" ]]; then
    printf '%s\n' "$errors"
    fail "$label reportou erros"
  else
    ok "$label sem erro"
  fi
done

printf '\n== 3. as cores do zsh-syntax-highlighting ==\n'

expect_color() {
  local label="$1"
  local code="$2"
  local from="$3"

  if printf '%s\n' "$from" | grep -aqF "$code"; then
    ok "$label"
  else
    fail "$label (esperado $(printf '%s' "$code" | cat -v))"
  fi
}

output="$(shell_output "$probe")"

expect_color 'palavra entre aspas em amarelo' "${ESC}[0;93m" "$output"
expect_color 'glob em azul' "${ESC}[0;94m" "$output"

output_comment="$(shell_output 'echo teste # nota')"

expect_color 'comentario em bold preto' "${ESC}[0;1;30m" "$output_comment"

# The command word takes the arg0 style of the plugin, which is green, and a
# command that does not exist takes the unknown-token style, which is red.
output_known="$(shell_output 'clear ')"

expect_color 'comando em verde' "${ESC}[0;32m" "$output_known"

output_unknown="$(shell_output 'zzz-comando-que-nao-existe ')"

expect_color 'comando desconhecido em bold vermelho' "${ESC}[0;1;91m" "$output_unknown"

# The color of a command does not stay behind on the next line: a command that
# comes after an unknown one is green again, even before its own delimiter is
# typed.
output_after_unknown="$(shell_sequence 'zzz-comando-que-nao-existe ' 'clear')"

last_color="$(printf '%s\n' "$output_after_unknown" |
  grep -aoE "${ESC}\[0;(32|1;91)m" |
  tail -1 || true)"

if [[ "$last_color" == "${ESC}[0;32m" ]]; then
  ok 'o comando seguinte volta para o verde'
else
  fail "o comando seguinte continua vermelho (ultima cor: $(printf '%s' "$last_color" | cat -v))"
fi

# Erasing the unknown command with the backspace key leaves no red behind
# either: the word being typed goes back to the normal color.
output_erased="$(shell_flow 'zzz-comando-que-nao-existe ' $'\177\177\177' 'clear')"

last_color="$(printf '%s\n' "$output_erased" |
  grep -aoE "${ESC}\[0;(32|1;91)m" |
  tail -1 || true)"

if [[ "$last_color" == "${ESC}[0;32m" ]]; then
  ok 'o comando digitado depois de apagar o vermelho fica verde'
else
  fail "o vermelho continua depois de apagar o comando (ultima cor: $(printf '%s' "$last_color" | cat -v))"
fi

printf '\n== 4. as binds ==\n'

if printf '%s\n' "$output" | grep -aq 'unbound keyseq'; then
  fail "ha uma bind sem ligacao"
else
  ok "nenhuma bind sem ligacao"
fi

printf '\n== 5. a configuracao nao pede nenhum fundo ==\n'

offenders="$(grep -nE "^[[:space:]]*ble-face .*bg=" "$ROOT/config/bash/init.sh" |
  grep -v "bg=none" || true)"

if [[ -n "$offenders" ]]; then
  printf '%s\n' "$offenders"
  fail "a configuracao ainda pede uma cor de fundo"
else
  ok "nenhuma face com fundo"
fi

printf '\n'
if [[ $failures -gt 0 ]]; then
  printf '%d verificacao(oes) falharam\n' "$failures"
  exit 1
fi

printf 'tudo certo\n'
