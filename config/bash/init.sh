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

# The diagnostics of ble.sh are noise in a shell of Omarchy: the time spent in
# a command and the end of the input are printed by the shell itself, in its
# own way.
#
# To bring them back:
#   bleopt exec_elapsed_mark=$'\e[94m[ble: elapsed %s (CPU %s%%)]\e[m'
#   bleopt prompt_eol_mark=$'\e[94m[ble: EOF]\e[m'
bleopt exec_elapsed_mark=
bleopt prompt_eol_mark=
