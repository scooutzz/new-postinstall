# The ble.sh settings.
#
# ble.sh replaces the readline of bash with a line editor of its own, and that
# is what brings the syntax highlighting and the auto-suggestion: readline
# cannot color the line being typed.
#
# This file is loaded by ble.sh at the end of the shell setup, so the prompt
# (starship) and the completions are already in place when it takes over.
#
# The syntax highlighting is the one of zsh-syntax-highlighting, the plugin the
# shell used before it moved to bash: the same palette, the same rules and the
# same regions.  It lives in zsh-syntax-highlighting.bash, next to this file.
#
# The auto-suggestion is the one of zsh-autosuggestions, with the same grey
# and the same keys.  It lives in zsh-autosuggestions.bash, next to this file.

if [[ -r ${XDG_CONFIG_HOME:-$HOME/.config}/blesh/zsh-syntax-highlighting.bash ]]; then
  source "${XDG_CONFIG_HOME:-$HOME/.config}/blesh/zsh-syntax-highlighting.bash"

  # The faces of the styles, and the layer that paints them.
  zshhl_init

  # ble.sh brings its own syntax highlighting; this one replaces it, so the
  # work of the two is not done twice.
  bleopt highlight_syntax=0
fi

if [[ -r ${XDG_CONFIG_HOME:-$HOME/.config}/blesh/zsh-autosuggestions.bash ]]; then
  source "${XDG_CONFIG_HOME:-$HOME/.config}/blesh/zsh-autosuggestions.bash"

  # The face of the suggestion, and the history it comes from.
  zshas_init
fi

# The shortcuts of fzf (Ctrl-R, Ctrl-T and Alt-C) belong to the setup of
# Omarchy, and they must keep working: ble.sh does not inherit the "bind -x"
# bindings of readline, so they are bound here, with the widgets of ble.sh.
#
# The fzf of the Omarchy is the same one: the integration of ble.sh calls the
# functions that the setup of Omarchy defined (__fzf_history__, __fzf_select__
# and __fzf_cd__).
ble-import -f contrib/integration/fzf-key-bindings

# The arrows search the history for what is already typed, which is what the
# inputrc of Omarchy asks of readline.  ble.sh does not inherit the bindings of
# readline, and its own Ctrl-P and Ctrl-N walk the whole history instead of
# filtering it, so they are given the same widgets the arrows have.
ble-bind -m emacs -f 'C-p' 'history-search-backward empty=emulate-readline'
ble-bind -m emacs -f 'C-n' 'history-search-forward empty=emulate-readline'

# The sessionizer: Ctrl-F opens it, the same key that opens it in tmux and
# in Neovim.  Inside tmux the key is caught by tmux itself, which opens the
# sessionizer in a popup; here it is the shell that runs it, and the
# sessionizer takes over the terminal (it creates the session and attaches to
# it, or switches to the one that was picked).
#
# Ctrl-F is also the key that accepts the suggestion of the history in the
# zsh-autosuggestions plugin.  Here the sessionizer wins: the suggestion is
# accepted with the right arrow, with the end of the line, or word by word
# with M-f.
if command -v tmux-sessionizer > /dev/null 2>&1; then
  ble-bind -m emacs -c 'C-f' 'tmux-sessionizer'
  ble-bind -m vi_imap -c 'C-f' 'tmux-sessionizer'

  # the same key, while the suggestion is being shown
  blehook/eval-after-load complete \
    "ble-bind -m auto_complete -c 'C-f' 'tmux-sessionizer'"
fi

# The diagnostics of ble.sh are noise in a shell of Omarchy: the time spent in
# a command and the end of the input are printed by the shell itself, in its
# own way.
#
# To bring them back:
#   bleopt exec_elapsed_mark=$'\e[94m[ble: elapsed %s (CPU %s%%)]\e[m'
#   bleopt prompt_eol_mark=$'\e[94m[ble: EOF]\e[m'
bleopt exec_elapsed_mark=
bleopt prompt_eol_mark=

# The history of the shell is appended, never overwritten.  ble.sh writes the
# history file when the shell exits, and it rewrites it from scratch when the
# option is off, which loses every entry that came before.
shopt -s histappend
