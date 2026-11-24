# The settings of ble.sh, the line editor of bash.
#
# ble.sh replaces the readline of bash with a line editor of its own, and that
# is what makes the syntax highlighting and the auto-suggestion possible:
# readline cannot color the line being typed.
#
# This file is loaded by ble.sh at the end of the shell setup, so the prompt
# (starship) and the completions are already in place when it takes over.

# The fzf widgets of the Omarchy setup, wired into ble.sh. Without this, Ctrl-R
# stops being the fzf history search.
_ble_contrib_fzf_base=/usr/share/fzf
ble-import contrib/integration/fzf-key-bindings

# The auto-suggestion is the plain ghost text of zsh-autosuggestions: the rest
# of the history command that matches what was typed, dimmed, with no menu.
# These are the defaults of ble.sh, set here so they survive a change of them.
bleopt complete_auto_menu=''
bleopt complete_auto_history=1

# The suggestion is drawn dim, without a background of its own, the way
# zsh-autosuggestions does. The default of ble.sh paints it on a light gray
# box (bg=254) that ignores the theme and covers whatever is behind the
# terminal.
ble-face -s auto_complete 'bg=none,fg=8'
ble-face -s region_insert 'fg=12,bg=none'
ble-face -s region 'bg=none,fg=8'
ble-face -s region_match 'bg=none,fg=8'
ble-face -s region_target 'bg=none,fg=8'

# The colors of zsh-syntax-highlighting, with no background at all: every
# token is painted in the foreground color, so nothing covers what is behind
# the terminal. The table is the default of the plugin, face by face.
ble-face -s syntax_default 'none'
ble-face -s syntax_command 'fg=green'             # arg0
ble-face -s syntax_error 'fg=red,bold'           # unknown-token
ble-face -s syntax_quoted 'fg=yellow'            # double-quoted-argument
ble-face -s syntax_quotation 'fg=yellow'         # the quotes themselves
ble-face -s syntax_escape 'fg=magenta'           # command-substitution-delimiter
ble-face -s syntax_expr 'fg=cyan'                # dollar-double-quoted-argument
ble-face -s syntax_varname 'none'
ble-face -s syntax_delimiter 'none'
ble-face -s syntax_param_expansion 'none'
ble-face -s syntax_history_expansion 'fg=blue'   # history-expansion
ble-face -s syntax_function_name 'fg=green'      # arg0
ble-face -s syntax_comment 'fg=black,bold'       # comment
ble-face -s syntax_brace 'none'
ble-face -s syntax_glob 'fg=blue'                # globbing
ble-face -s syntax_tilde 'none'
ble-face -s syntax_document 'none'
ble-face -s syntax_document_begin 'none'

# zsh-syntax-highlighting colors no file name and no variable on its own. ble.sh
# does, with faces that carry a background of their own.
bleopt highlight_filename=
bleopt highlight_variable=

# The syntax highlighting of zsh-syntax-highlighting. Also the default.
bleopt highlight_syntax=1

# The face of the line that filters a completion menu belongs to the completion
# module, which is loaded on demand. Setting it before that would fail, so it
# waits for the module to arrive.
blehook/eval-after-load complete \
  'ble-face -s menu_filter_input "bg=none,fg=default"'

# History navigation with the keys of vim. The arrows keep the prefix search of
# the Omarchy inputrc, and these do the same. The keymap names are the ones of
# the pinned version of ble.sh.
for keymap in emacs vi_imap; do
  ble-bind -m "$keymap" -f 'C-p' 'history-search-backward'
  ble-bind -m "$keymap" -f 'C-n' 'history-search-forward'
  ble-bind -m "$keymap" -f 'M-up' 'history-search-backward'
  ble-bind -m "$keymap" -f 'M-down' 'history-search-forward'
done

# The plugin paints a command that does not exist in red. ble.sh has no such
# check, so the first word of the line is looked up when the word ends, the
# same moment the plugin decides it. The lookup is the command builtin, so no
# process is started.
_ble_checked_command=

set_command_face() {
  local word="$1"

  [[ -n "$word" && "$word" != "$_ble_checked_command" ]] || return 0
  _ble_checked_command="$word"

  if command -v -- "$word" >/dev/null 2>&1; then
    ble-face -s syntax_command 'fg=green'
  else
    ble-face -s syntax_command 'fg=red,bold'
  fi
}

update_command_face() {
  local line="${_ble_edit_str:-$READLINE_LINE}"
  local word

  # The word has to be finished. The plugin decides on the delimiter that
  # follows it, and not before, so the command does not turn red while it is
  # being typed.
  [[ "$line" == *[[:space:]]* ]] || return 0

  word="${line%%[[:space:]]*}"
  set_command_face "$word"
}

# The keymap of ble.sh runs a widget after every key. That is where the command
# is looked up: the word ends with the space that follows it, and the line is
# repainted right after, so the command turns red right away. The original
# widget is kept under another name and called first.
#
# A binding for the space key itself would not work: the keymap of ble.sh is
# loaded after this file and takes the key.
blehook/eval-after-load keymap_emacs '
  eval "$(declare -f ble/widget/emacs/__after_widget__ |
    sed "1s/^function /function ble\/widget\/emacs\/__after_widget__.original /")"
  ble/widget/emacs/__after_widget__() {
    ble/widget/emacs/__after_widget__.original "$@"
    update_command_face
  }'

# The suggestion is accepted with the right arrow, Ctrl-F, Ctrl-E or End, and
# the next word is accepted with Alt-F. Those are the defaults of ble.sh, the
# same keys zsh-autosuggestions uses.
#
# The vi editing mode gives h, j, k and l in the command line. Uncomment it to
# turn it on.
# set -o vi
