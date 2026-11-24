# The ble.sh settings.
#
# ble.sh replaces the readline of bash with a line editor of its own, and that
# is what brings the syntax highlighting and the auto-suggestion: readline
# cannot color the line being typed.
#
# This file is loaded by ble.sh at the end of the shell setup, so the prompt
# (starship) and the completions are already in place when it takes over.
#
# There is nothing to change here: ble.sh is used exactly as it comes, with
# its own syntax highlighting and its own keybindings. The file is kept so
# there is a place to put a change, when there is one.
