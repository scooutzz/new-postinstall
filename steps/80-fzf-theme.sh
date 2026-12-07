#!/usr/bin/env bash
# Paint every fzf of the system with the colors of the current Omarchy theme.
#
# The fzf default scheme is hardcoded in fzf itself, so the picker looks the
# same in every terminal and never follows the theme. The colors are resolved
# from the theme when a session starts, so they follow whatever theme is
# active, light or dark.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/common.sh
source "$SCRIPT_DIR/../lib/common.sh"

readonly FZF_THEME_SOURCE="$(realpath "$SCRIPT_DIR/../config/fzf/fzf-theme.sh")"
readonly FZF_THEME_BIN="$HOME/.local/bin/omarchy-postinstall-fzf-opts"
readonly ENVIRONMENTD_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/environment.d/omarchy-postinstall.conf"
readonly UWSM_ENV_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/uwsm/env.d/90-omarchy-postinstall"
readonly BASHRC="$HOME/.bashrc"

require_omarchy

log "Setting the fzf colors to the current theme"
ensure_symlink "$FZF_THEME_SOURCE" "$FZF_THEME_BIN"

fzf_options="$("$FZF_THEME_BIN")"

# The systemd user environment, read when the user manager starts.
mkdir -p -- "$(dirname -- "$ENVIRONMENTD_FILE")"
cat >"$ENVIRONMENTD_FILE" <<EOF
# Managed by ~/new-postinstall. The colors follow the current Omarchy theme.
FZF_DEFAULT_OPTS=$fzf_options
EOF

# The uwsm session environment, read when the session starts. The colors are
# resolved there, so a session that outlives a theme change still catches up
# with the next one.
mkdir -p -- "$(dirname -- "$UWSM_ENV_FILE")"
cat >"$UWSM_ENV_FILE" <<EOF
# Managed by ~/new-postinstall.
export FZF_DEFAULT_OPTS="\$("$FZF_THEME_BIN" 2>/dev/null || echo '--color=base16')"
EOF

# Interactive shells read this one. The block carries the name of this step, so
# the block the shell step writes in the same file does not erase it.
write_managed_block "$BASHRC" \
  "export FZF_DEFAULT_OPTS=\"\$(\"$FZF_THEME_BIN\" 2>/dev/null || echo '--color=base16')\"" \
  "omarchy-postinstall:fzf"

# Apply it to the applications started from now on, without waiting for the
# next session.
if has_cmd systemctl; then
  systemctl --user set-environment "FZF_DEFAULT_OPTS=$fzf_options" ||
    warn "Could not set the systemd user environment"
fi

if has_cmd dbus-update-activation-environment; then
  dbus-update-activation-environment --systemd "FZF_DEFAULT_OPTS=$fzf_options" ||
    warn "Could not update the activation environment"
fi

ok "The fzf colors follow the theme ($fzf_options)"
