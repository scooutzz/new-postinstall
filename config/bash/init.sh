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
ble-face -s syntax_command 'none'                # a known command keeps the default
ble-face -s syntax_error 'fg=red,bold'           # unknown-token
ble-face -s syntax_quoted 'fg=yellow'            # double-quoted-argument
ble-face -s syntax_quotation 'fg=yellow'         # the quotes themselves
ble-face -s syntax_escape 'fg=magenta'           # command-substitution-delimiter
ble-face -s syntax_expr 'fg=cyan'                # dollar-double-quoted-argument
ble-face -s syntax_varname 'none'
ble-face -s syntax_delimiter 'none'
ble-face -s syntax_param_expansion 'none'
ble-face -s syntax_history_expansion 'fg=blue'   # history-expansion
ble-face -s syntax_function_name 'none'
ble-face -s syntax_comment 'fg=black,bold'       # comment
ble-face -s syntax_brace 'none'
ble-face -s syntax_glob 'fg=blue'                # globbing
ble-face -s syntax_tilde 'none'
ble-face -s syntax_document 'none'
ble-face -s syntax_document_begin 'none'

# The face of the line that filters a completion menu belongs to the completion
# module, which is loaded on demand. Setting it before that would fail, so it
# waits for the module to arrive.
blehook/eval-after-load complete \
  'ble-face -s menu_filter_input "bg=none,fg=default"'

# zsh-syntax-highlighting colors no file name and no variable on its own. ble.sh
# does, with faces that carry a background of their own.
bleopt highlight_filename=
bleopt highlight_variable=

# The syntax highlighting of zsh-syntax-highlighting. Also the default.
bleopt highlight_syntax=1

# History navigation with the keys of vim. The arrows keep the prefix search of
# the Omarchy inputrc, and these do the same. The keymap names are the ones of
# the pinned version of ble.sh.
for keymap in emacs vi_imap; do
  ble-bind -m "$keymap" -f 'C-p' 'history-search-backward'
  ble-bind -m "$keymap" -f 'C-n' 'history-search-forward'
  ble-bind -m "$keymap" -f 'M-up' 'history-search-backward'
  ble-bind -m "$keymap" -f 'M-down' 'history-search-forward'
done

# The suggestion is accepted with the right arrow, Ctrl-F, Ctrl-E or End, and
# the next word is accepted with Alt-F. Those are the defaults of ble.sh, the
# same keys zsh-autosuggestions uses.
#
# The vi editing mode gives h, j, k and l in the command line. Uncomment it to
# turn it on.
# set -o vi
