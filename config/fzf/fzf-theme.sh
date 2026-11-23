#!/usr/bin/env bash
# Prints the fzf options that paint the picker with the colors of the current
# Omarchy theme.
#
# The fzf default scheme is hardcoded in fzf itself: a dark gray background and
# a blue highlight that have nothing to do with the terminal. Reading the theme
# colors here keeps every fzf of the system in the same look, in every theme,
# light or dark.
#
# The colors come from the semantic keys of the theme, with a chain of palette
# keys as fallback, so a theme that does not define one of them still gets a
# sensible color. A color that cannot be resolved at all is left out of the
# options, and fzf keeps its own default for that element.
set -Eeuo pipefail

# The keys of the current theme, "key<TAB>value" per line. A theme file can be
# given to read the colors of another theme.
if [[ $# -gt 0 ]]; then
  colors="$(omarchy-theme-color --file "$1" --all 2>/dev/null || true)"
else
  colors="$(omarchy-theme-color --all 2>/dev/null || true)"
fi

if [[ -z "$colors" ]]; then
  # Outside Omarchy there is no theme to read. The palette of the terminal is
  # the closest thing available.
  printf -- '--color=base16\n'
  exit 0
fi

# One pass over the theme keys, with a chain of fallbacks per color.
mapfile -t resolved < <(printf '%s\n' "$colors" | awk -F'\t' '
  { value[$1] = $2 }
  END {
    print pick(value, "background", "dark_background", "darker_background")
    print pick(value, "foreground", "light_foreground", "dark_foreground")
    print pick(value, "bright_foreground", "light_foreground", "foreground")
    print pick(value, "accent", "blue", "cyan")
    print pick(value, "selection", "lighter_background", "background")
    print pick(value, "muted", "dark_foreground", "foreground")
  }
  function pick(array, first, second, third) {
    if (first in array) return array[first]
    if (second in array) return array[second]
    return array[third]
  }
')

background="${resolved[0]}"
foreground="${resolved[1]}"
bright_foreground="${resolved[2]}"
accent="${resolved[3]}"
selection="${resolved[4]}"
muted="${resolved[5]}"

spec=""

add() {
  local name="$1"
  local value="$2"

  [[ -n "$value" ]] || return 0

  if [[ -n "$spec" ]]; then
    spec+=","
  fi
  spec+="${name}:${value}"
}

add fg "$foreground"
add bg "$background"
add hl "$accent"
add "fg+" "$bright_foreground"
add "bg+" "$selection"
add "hl+" "$accent"
add info "$muted"
add prompt "$accent"
add pointer "$accent"
add spinner "$accent"
add border "$accent"
add query "$bright_foreground"
add disabled "$muted"
add gutter "$background"
add header "$accent"
add label "$muted"

printf -- '--color=%s\n' "$spec"
