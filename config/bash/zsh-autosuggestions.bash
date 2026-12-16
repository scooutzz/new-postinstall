#!/usr/bin/env bash
# zsh-autosuggestions for ble.sh
#
# The auto-suggestion of zsh-users/zsh-autosuggestions for the line editor
# of ble.sh.
#
# ble.sh already knows how to suggest: the entry of the history that matches
# the line being typed is shown right after the cursor, the right arrow (and
# the end of the line) accept it, the forward word accepts it word by word,
# and the Enter key runs only what was typed.  Those are the keys of the
# plugin, and the behaviour is the same.
#
# What was missing is the *look* of the plugin.  ble.sh paints the suggestion
# with the face of the completion menu (a grey background, the dark text on
# it), while zsh-autosuggestions paints it with a grey text and no background
# at all.  This file turns the suggestion into the one of the plugin:
#
#   * the face "auto_complete" (the suggestion) is painted with the style of
#     ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE, which is fg=8 by default: the same
#     grey the plugin uses, with the same escape sequences on the wire;
#   * the suggestion comes from the history only, the same way the plugin's
#     default strategy (ZSH_AUTOSUGGEST_STRATEGY=(history)) does;
#   * the entries that match ZSH_AUTOSUGGEST_HISTORY_IGNORE are never
#     suggested.
#
# The differences that are left, and why:
#
#   * the suggestion of the plugin is not part of the line, it is only drawn
#     after it; here it is part of the line, but marked, so it is painted
#     with the face of the suggestion and it goes away with the line when the
#     suggestion is refused.  The line that is run is the same;
#   * the plugin shows the suggestion even when the cursor is in the middle
#     of the line; here it is shown only when the cursor is at the end of it,
#     because that is where the entry of the history is looked for.

# ------------------------------------------------------------------ setup ---

# The colour of the suggestion: the plugin's default is fg=8, which zsh
# paints with SGR 90 (the bright black of the terminal).
: ${ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE:=fg=8}

# The history entries that are never suggested (a glob pattern).
: ${ZSH_AUTOSUGGEST_HISTORY_IGNORE:=}

# ----------------------------------------------------------------- colour ---

# The names zsh knows for the first eight colours.  The numbers are used
# instead of the names because ble.sh's names are the ones of the 256-colour
# palette (its "yellow" is the bright yellow, index 11, which would be
# painted with SGR 93 instead of the SGR 33 of zsh).
declare -gA _zshas_color_names=(
  [black]=0
  [red]=1
  [green]=2
  [yellow]=3
  [blue]=4
  [magenta]=5
  [cyan]=6
  [white]=7
)

# The number of a colour, by name or by number.
function zshas/color-index {
  local name=$1
  if [[ -n $name && $name != *[!0-9]* ]]; then
    printf '%s' "$((10#$name))"
    return 0
  fi
  local index=${_zshas_color_names[$name]:-}
  [[ $index ]] || return 1
  printf '%s' "$index"
  return 0
}

# The specification of a face of ble.sh for a style of zsh.  The styles of
# zsh are the ones of region_highlight: a list of colours and attributes,
# separated by commas.
function zshas/style2face {
  local style=$1
  local -a parts=()
  local IFS=,
  read -ra parts <<< "$style"
  local face= part value
  for part in "${parts[@]}"; do
    case $part in
      (fg=*)
        value=$(zshas/color-index "${part#fg=}") || value=default
        face+="${face:+,}fg=$value" ;;
      (bg=*)
        value=$(zshas/color-index "${part#bg=}") || value=default
        face+="${face:+,}bg=$value" ;;
      (bold|underline|italic|reverse|blink|standout)
        face+="${face:+,}$part" ;;
      (none|default) ;;
      (*) ;;
    esac
  done
  printf '%s' "$face"
  return 0
}

# ---------------------------------------------------------------- history ---

# The search of the history that skips the entries that are never suggested.
# It is the search of ble.sh (the same one the up arrow walks through), with
# the extra condition that the entry is not ignored.
#
# It is only installed when there is something to ignore: without a pattern,
# the search of ble.sh is used, which is the same thing.
function zshas/search-history {
  local text=$1
  local count
  ble/history/get-count -v count
  local start=$((count - 1))
  local index=$((count - 1))

  # the condition is run with the entry in LINE and its number in INDEX
  local prefix
  printf -v prefix '%q' "$text"
  local needle="[[ \$LINE == $prefix* ]]"
  needle+=" && [[ \$LINE != \$ZSH_AUTOSUGGEST_HISTORY_IGNORE ]]"

  local isearch_opts=condition
  [[ :$comp_type: == *:sync:* ]] || isearch_opts=$isearch_opts:stop_check

  # the pattern of the ignored entries is the one of zsh, with the extended
  # glob; it is only needed while the entries are looked for
  local extglob_was=0
  shopt -q extglob || extglob_was=1
  shopt -s extglob
  ble/history/isearch-backward-blockwise "$isearch_opts"
  local ext=$?
  ((extglob_was)) && shopt -u extglob

  ((ext)) && return "$ext"
  ble/history/get-edited-entry -v ret "$index"
  return 0
}

# The source of the suggestion of the history, with the search that skips the
# ignored entries.  It is the source of ble.sh, with the search replaced.
function zshas/source-history {
  local ret
  ((_ble_edit_ind == ${#_ble_edit_str})) || return 1
  zshas/search-history "$_ble_edit_str" || return "$?"
  local command=$ret
  [[ $command == "$_ble_edit_str" ]] && return 1
  ble/complete/auto-complete/enter h 0 "${command:${#_ble_edit_str}}" '' "$command"
}

# ------------------------------------------------------------------ setup ---

function zshas_init {
  # the suggestion is painted like the plugin paints it: a grey text, with no
  # background (ble.sh paints it with the face of the completion menu)
  ble/color/setface auto_complete \
    "$(zshas/style2face "$ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE")"

  # the suggestion comes from the history, the same way the plugin's default
  # strategy does; the commands of the system are not suggested
  #
  # the completion of ble.sh is loaded after this file, so the change is made
  # when it arrives
  blehook/eval-after-load complete '_ble_complete_auto_source=(history)'

  # the entries that are never suggested
  if [[ -n $ZSH_AUTOSUGGEST_HISTORY_IGNORE ]]; then
    blehook/eval-after-load complete \
      'function ble/complete/auto-complete/source:history/.impl {
         zshas/source-history
       }'
  fi

  # The suggestion of ble.sh is recomputed only after a character is typed, so
  # deleting one left the line without a suggestion until the next keystroke.
  # The plugin recomputes it on every change of the line, so the widgets that
  # delete are accepted here as well.
  #
  # This is the function of ble.sh with one more case, and it is copied rather
  # than wrapped because the whole of it is a whitelist of widgets.
  blehook/eval-after-load complete \
    'function ble/complete/auto-complete.idle {
       ble/util/idle.wait-user-input
       [[ $bleopt_complete_auto_complete ]] || return 1
       [[ $_ble_decode_keymap == emacs || $_ble_decode_keymap == vi_[ic]map ]] || return 0
       case $_ble_decode_widget_last in
       (ble/widget/self-insert|ble/widget/magic-space|ble/widget/magic-slash) ;;
       (ble/widget/delete-*|ble/widget/kill-*) ;;
       (ble/widget/complete|ble/widget/vi_imap/complete)
         [[ :$bleopt_complete_auto_complete_opts: == *:suppress-after-complete:* ]] && return 0 ;;
       (*) return 0 ;;
       esac
       [[ $_ble_edit_str ]] || return 0
       ble/util/idle.sleep-until "$((_ble_idle_clock_start+bleopt_complete_auto_delay))" checked && return 0
       ble/complete/auto-complete.impl
     }'

  return 0
}
