#!/usr/bin/env bash
# Install the Hyprland configuration.
#
# Omarchy loads the user configuration from ~/.config/hypr, one file per topic,
# after its own defaults. The files that are customized live in this repository
# and are linked into place, so there is a single copy of each one: editing
# the file in ~/.config/hypr edits the file in the repository.
#
# A file that was customized outside the repository is adopted by this step, so
# nothing is ever lost.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/common.sh
source "$SCRIPT_DIR/../lib/common.sh"

readonly HYPR_CONFIG_SOURCE="$(realpath "$SCRIPT_DIR/../config/hypr")"
readonly HYPR_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/hypr"
readonly OMARCHY_HYPR_DIR="${OMARCHY_PATH:-/usr/share/omarchy}/config/hypr"

# The files Hyprland loads from ~/.config/hypr, in the order Omarchy loads
# them.
readonly HYPR_OVERRIDE_FILES=(monitors.lua input.lua bindings.lua looknfeel.lua autostart.lua)

require_omarchy
require_cmd hyprctl

# A broken file is never installed: Hyprland would fall back to a config that
# does not do what the user wrote.
validate_lua() {
  local file="$1"
  local output=""

  has_cmd luac || return 0

  if ! output="$(luac -p -- "$file" 2>&1)"; then
    err "Lua syntax error in $file:"
    printf '%s\n' "$output" >&2
    return 1
  fi

  return 0
}

log "Installing the Hyprland configuration"

mkdir -p -- "$HYPR_CONFIG_DIR"

for file in "${HYPR_OVERRIDE_FILES[@]}"; do
  repo_file="$HYPR_CONFIG_SOURCE/$file"
  live_file="$HYPR_CONFIG_DIR/$file"
  default_file="$OMARCHY_HYPR_DIR/$file"

  # A file in the repository is the source of truth.
  if [[ -f "$repo_file" ]]; then
    if validate_lua "$repo_file"; then
      ensure_symlink "$repo_file" "$live_file"
    else
      err "Skipping $file: the version in the repository does not compile"
    fi
    continue
  fi

  [[ -f "$live_file" ]] || continue

  # The file is the Omarchy default: leave it alone, so it keeps being
  # updated when the package ships a new one.
  if [[ -f "$default_file" ]] && cmp -s "$live_file" "$default_file"; then
    ok "$file is the Omarchy default; leaving it alone"
    continue
  fi

  # The file was customized outside the repository: adopt it.
  if ! validate_lua "$live_file"; then
    err "Skipping $file: the customized file does not compile"
    continue
  fi

  log "Adopting the customized $file"
  mkdir -p -- "$HYPR_CONFIG_SOURCE"
  cp -- "$live_file" "$repo_file"
  ensure_symlink "$repo_file" "$live_file"
done

# Apply the configuration and check that Hyprland accepted it.
omarchy restart hyprctl

config_errors="$(hyprctl configerrors 2>/dev/null || true)"
if [[ -n "$config_errors" ]]; then
  warn "Hyprland reported configuration errors:"
  printf '%s\n' "$config_errors" >&2
else
  ok "Hyprland accepted the configuration"
fi

ok "Hyprland is configured"
