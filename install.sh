#!/usr/bin/env bash
# Entry point of the postinstall.
#
# It runs every step in order and reports what happened. Steps are independent
# scripts under steps/, so a single one can also be run on its own:
#
#   bash steps/10-neovim.sh
#
# Usage:
#   ./install.sh                    run every step
#   ./install.sh --only neovim      run a single step
#   ./install.sh --only neovim,browser
#   ./install.sh --skip tailscale   skip a step
#   ./install.sh --list             show the available steps
#   ./install.sh --fail-fast        stop at the first failing step
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR

source "$SCRIPT_DIR/lib/common.sh"
source "$SCRIPT_DIR/lib/steps.sh"

ONLY_STEPS=()
SKIP_STEPS=()
FAIL_FAST=false

usage() {
  cat <<'EOF'
Usage: install.sh [options]

Options:
  --only <steps>   Run only the given steps (comma or space separated).
  --skip <steps>   Skip the given steps.
  --fail-fast      Stop at the first failing step instead of continuing.
  --list           List the available steps and exit.
  -h, --help       Show this help and exit.
EOF

  list_steps
}

# Collect step names from the arguments. Names may be separated by spaces or
# commas; the amount of consumed arguments is returned in CONSUMED.
collect_steps() {
  local token name
  local -a parts

  STEP_NAMES=()
  CONSUMED=0

  while [[ $# -gt 0 && "$1" != --* ]]; do
    token="$1"
    IFS=',' read -r -a parts <<<"$token"
    for name in "${parts[@]}"; do
      name="${name//[[:space:]]/}"
      [[ -n "$name" ]] && STEP_NAMES+=("$name")
    done
    shift
    CONSUMED=$((CONSUMED + 1))
  done

  return 0
}

# Refuse unknown step names instead of silently doing nothing.
validate_steps() {
  local -n names="$1"
  local name

  for name in "${names[@]}"; do
    [[ -n ${STEP_SCRIPT[$name]:-} ]] || die "Unknown step: $name (run '$0 --list')"
  done
}

parse_arguments() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --only)
        shift
        collect_steps "$@"
        [[ ${#STEP_NAMES[@]} -gt 0 ]] || die "--only needs at least one step name"
        ONLY_STEPS+=("${STEP_NAMES[@]}")
        shift "$CONSUMED"
        ;;
      --skip)
        shift
        collect_steps "$@"
        [[ ${#STEP_NAMES[@]} -gt 0 ]] || die "--skip needs at least one step name"
        SKIP_STEPS+=("${STEP_NAMES[@]}")
        shift "$CONSUMED"
        ;;
      --fail-fast)
        FAIL_FAST=true
        shift
        ;;
      --list)
        list_steps
        exit 0
        ;;
      -h | --help)
        usage
        exit 0
        ;;
      *)
        err "Unknown option: $1"
        usage >&2
        exit 2
        ;;
    esac
  done
}

# The steps install packages and configure the session, both of which belong
# to the normal user account.
preflight() {
  [[ ${EUID:-$(id -u)} -ne 0 ]] ||
    die "Run this script as your normal user, not with sudo; the steps ask for the password themselves."

  require_omarchy
  require_cmd git
  require_cmd pacman
}

main() {
  parse_arguments "$@"
  validate_steps ONLY_STEPS
  validate_steps SKIP_STEPS
  preflight

  log "Running the postinstall from $SCRIPT_DIR"
  run_steps || true

  print_summary
}

main "$@"
