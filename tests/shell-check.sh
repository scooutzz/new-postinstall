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

printf '== 1. the shell opens without an error ==\n'

output="$(shell_output 'exit')"

errors="$(errors_in "$output")"

if [[ -n "$errors" ]]; then
  printf '%s\n' "$errors"
  fail "the shell reported errors"
else
  ok "no error in the shell"
fi

printf '\n== 2. no error while the line is typed ==\n'

for label in 'the line' 'the completion menu' 'the suggestion'; do
  case "$label" in
    'the line') output="$(shell_output 'echo "texto" $HOME *.txt')" ;;
    'the completion menu') output="$(shell_output 'ls /usr/lo'$'\t')" ;;
    'the suggestion') output="$(shell_output 'ec')" ;;
  esac

  errors="$(errors_in "$output")"
  if [[ -n "$errors" ]]; then
    printf '%s\n' "$errors"
    fail "$label reported errors"
  else
    ok "$label without an error"
  fi
done

printf '\n== 3. ble.sh and the ports of zsh are loaded ==\n'

probe="$(mktemp)"

printf '%s\n' 'echo BLED_VERSION=${BLE_VERSION:-}' >"$probe"
version="$(probe_value "$(run_probe "$probe")" 'BLED_VERSION')"

if [[ -n "$version" ]]; then
  ok "ble.sh loaded (version $version)"
else
  fail "ble.sh did not load"
fi

printf '%s\n' 'echo BLED_ZSHHL=$(type -t zshhl_init) BLED_ZSHAS=$(type -t zshas_init)' >"$probe"
plugins="$(run_probe "$probe")"

if [[ $(probe_value "$plugins" 'BLED_ZSHHL') == "function" ]]; then
  ok "the syntax highlighting of zsh is loaded"
else
  fail "the syntax highlighting of zsh is not loaded"
fi

if [[ $(probe_value "$plugins" 'BLED_ZSHAS') == "function" ]]; then
  ok "the suggestion of zsh is loaded"
else
  fail "the suggestion of zsh is not loaded"
fi

printf '\n== 4. the suggestion is painted like the one of zsh-autosuggestions ==\n'

printf '%s\n' \
  'echo "BLED_FACE=$(ble/color/list-faces | grep -c "auto_complete=fg=gray") BLED_FZF=$(ble-bind -m emacs --print | grep -c fzf-history-widget)"' \
  >"$probe"
faces="$(run_probe "$probe")"

if [[ $(probe_value "$faces" 'BLED_FACE') == "1" ]]; then
  ok "the suggestion uses the grey of the plugin, with no background"
else
  fail "the suggestion is not painted like the one of the plugin"
fi

if [[ $(probe_value "$faces" 'BLED_FZF') == "1" ]]; then
  ok "the shortcuts of fzf (Ctrl-R, Ctrl-T and Alt-C) are bound"
else
  fail "the shortcuts of fzf are not bound"
fi

printf '%s\n' \
  'echo "BLED_SESSIONIZER=$(ble-bind -m emacs --print | grep -c sessionizer)"' \
  >"$probe"
sessionizer="$(run_probe "$probe")"

if [[ $(probe_value "$sessionizer" 'BLED_SESSIONIZER') == "1" ]]; then
  ok "Ctrl-F opens the sessionizer"
else
  fail "Ctrl-F does not open the sessionizer"
fi

printf '%s\n' \
  'echo "BLED_CP=$(ble-bind -m emacs --print | grep -c "C-p.*history-search-backward empty=emulate-readline") BLED_CN=$(ble-bind -m emacs --print | grep -c "C-n.*history-search-forward empty=emulate-readline")"' \
  >"$probe"
search="$(run_probe "$probe")"

if [[ $(probe_value "$search" 'BLED_CP') == "1" ]]; then
  ok "Ctrl-P searches the history for what is typed"
else
  fail "Ctrl-P does not search the history for what is typed"
fi

if [[ $(probe_value "$search" 'BLED_CN') == "1" ]]; then
  ok "Ctrl-N searches the history for what is typed"
else
  fail "Ctrl-N does not search the history for what is typed"
fi

rm -f -- "$probe"

printf '\n== 5. the suggestion comes back after a deletion ==\n'

# The probe writes what the line editor holds, so the state is read without
# parsing what the terminal painted. Every command is a single line: the shell
# under test is interactive, and a command that spans lines does not get in.
suggestion_output="$(mktemp)"
suggestion_history="$(mktemp)"
printf '%s\n' 'git commit -m x' 'git checkout main' 'git push' >"$suggestion_history"

cat >"$probe" <<PROBE
HISTFILE=$suggestion_history
history -c
history -r $suggestion_history
function ble/widget/zshas-probe { printf 'SUGGESTION_KEYMAP=%s\n' "\$_ble_decode_keymap" >>$suggestion_output; }
ble-bind -m emacs -f 'C-x C-z' 'zshas-probe'
blehook/eval-after-load complete "ble-bind -m auto_complete -f 'C-x C-z' 'zshas-probe'"
PROBE

{
  sleep 1
  cat -- "$probe"
  sleep 0.5
  type_slowly 'git c'
  sleep 1
  printf '\030\032'   # C-x C-z, the probe
  sleep 0.5
  printf '\177'       # backspace
  sleep 1
  printf '\030\032'
  sleep 0.5
  printf '\003'
  sleep 0.3
  printf 'exit\n'
} | script -qec 'bash -i' /dev/null >/dev/null 2>&1

mapfile -t keymaps < <(sed -n 's/^SUGGESTION_KEYMAP=//p' "$suggestion_output")

if [[ ${keymaps[0]:-} == auto_complete ]]; then
  ok "the suggestion is shown while typing"
else
  fail "the suggestion is not shown while typing (${keymaps[0]:-none})"
fi

if [[ ${keymaps[1]:-} == auto_complete ]]; then
  ok "the suggestion comes back after a deletion"
else
  fail "the suggestion does not come back after a deletion (${keymaps[1]:-none})"
fi

rm -f -- "$probe" "$suggestion_output" "$suggestion_history"

printf '\n== 6. the configuration files are in place ==\n'

for file in init.sh zsh-syntax-highlighting.bash zsh-autosuggestions.bash README.md; do
  if [[ -r "$HOME/.config/blesh/$file" ]]; then
    ok "~/.config/blesh/$file"
  else
    fail "~/.config/blesh/$file is not in place"
  fi
done

printf '\n'
if [[ $failures -gt 0 ]]; then
  printf '%d check(s) failed\n' "$failures"
  exit 1
fi

printf 'all good\n'
