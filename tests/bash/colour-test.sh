#!/usr/bin/env bash
# Compare the colours of the port with the ones of the plugin.
#
# The plugin writes the styles of zsh's zle_highlight ("fg=green,underline");
# zsh turns them into the escape sequences of the terminal.  This test checks
# that ble.sh produces the same sequences for the same styles.
#
# The test needs the colour module of ble.sh, so it runs inside an
# interactive bash.

set -u

OUR_IMPL=${OUR_IMPL:-$HOME/.config/blesh/zsh-syntax-highlighting.bash}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

cat >"$tmp/probe.sh" <<'PROBE'
source "$OUR_IMPL"
zshhl_init_faces

# the colours of the terminal, as zsh names them
declare -A FG=( [black]=30 [red]=31 [green]=32 [yellow]=33 [blue]=34 [magenta]=35 [cyan]=36 [white]=37 )

# the styles of the plugin, with the specification zsh would use
declare -A SPEC=(
  [default]=none
  [unknown-token]='fg=red,bold'
  [reserved-word]='fg=yellow'
  [suffix-alias]='fg=green,underline'
  [global-alias]='fg=cyan'
  [precommand]='fg=green,underline'
  [commandseparator]=none
  [autodirectory]='fg=green,underline'
  [path]=underline
  [globbing]='fg=blue'
  [history-expansion]='fg=blue'
  [command-substitution]=none
  [command-substitution-delimiter]='fg=magenta'
  [process-substitution]=none
  [process-substitution-delimiter]='fg=magenta'
  [single-hyphen-option]=none
  [double-hyphen-option]=none
  [back-quoted-argument]=none
  [back-quoted-argument-delimiter]='fg=magenta'
  [single-quoted-argument]='fg=yellow'
  [double-quoted-argument]='fg=yellow'
  [dollar-quoted-argument]='fg=yellow'
  [rc-quote]='fg=cyan'
  [dollar-double-quoted-argument]='fg=cyan'
  [back-double-quoted-argument]='fg=cyan'
  [back-dollar-quoted-argument]='fg=cyan'
  [assign]=none
  [redirection]='fg=yellow'
  [comment]='fg=black,bold'
  [named-fd]=none
  [numeric-fd]=none
  [arg0]='fg=green'
)

total=0
same=0
for style in "${!SPEC[@]}"; do
  spec=${SPEC[$style]}
  total=$((total+1))

  # the escape sequence that zsh would emit
  parts=()
  IFS=,
  for field in $spec; do
    case $field in
      (bold) parts+=(1) ;;
      (underline) parts+=(4) ;;
      (standout) parts+=(7) ;;
      (fg=*) parts+=("${FG[${field#fg=}]}") ;;
      (bg=*) parts+=(40) ;;
      (none) ;;
    esac
  done
  unset IFS
  expected=()
  if ((${#parts[@]})); then
    expected=("${parts[@]}")
  fi

  # the escape sequence that ble.sh emits
  face=${zshhl_face[$style]}
  ret=
  ble/color/face2sgr "$face" && ret=$ret
  ours=()
  if [[ $ret == *$'\e['* ]]; then
    body=${ret#*$'\e['}
    body=${body%m}
    IFS=';' read -r -a ours <<<"$body"
    # ble.sh starts with a reset, and the order of the attributes is its own
    ours=("${ours[@]:1}")
  fi

  # the attributes are the same, in any order
  expected_sorted=("${expected[@]}")
  ours_sorted=("${ours[@]}")
  [[ ${#expected_sorted[@]} -gt 0 ]] && expected_sorted=($(printf '%s\n' "${expected_sorted[@]}" | sort))
  [[ ${#ours_sorted[@]} -gt 0 ]] && ours_sorted=($(printf '%s\n' "${ours_sorted[@]}" | sort))

  if [[ "${expected_sorted[*]}" == "${ours_sorted[*]}" ]]; then
    ((same++))
  else
    printf 'DIFFERENT %-32s expected %-16s got %s\n' "$style" "${expected[*]}" "${ours[*]}"
  fi
done
printf 'RESULT %s/%s\n' "$same" "$total"
PROBE

printf 'source %s\nexit\n' "$tmp/probe.sh" |
  script -qec 'bash -i' /dev/null 2>&1 | tr -d '\r' |
  grep -a -E '^(DIFFERENT|RESULT)'
