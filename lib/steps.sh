#!/usr/bin/env bash
# Registry and runner for the postinstall steps.
#
# A step is a standalone script under steps/. It can be run on its own, which
# keeps every step independently testable, and the runner executes them in a
# fixed order so a failure always points at a single step.
#
# The runner keeps going after a failed step and reports everything at the
# end: a postinstall that stops halfway is harder to fix than one that tells
# exactly which parts worked.

declare -a STEP_ORDER=(
  remove-preinstalls
  neovim
  browser
  shell
  install-apps
  bitwarden
  ente-auth
  tailscale
  mongodb
  tmux
  fzf
  hyprland
)

declare -A STEP_SCRIPT=(
  [remove-preinstalls]="steps/05-remove-preinstalls.sh"
  [neovim]="steps/10-neovim.sh"
  [browser]="steps/20-browser.sh"
  [shell]="steps/25-shell.sh"
  [install-apps]="steps/15-install-apps.sh"
  [bitwarden]="steps/30-bitwarden.sh"
  [ente-auth]="steps/40-ente-auth.sh"
  [tailscale]="steps/50-tailscale.sh"
  [mongodb]="steps/60-mongodb-compass.sh"
  [tmux]="steps/70-tmux.sh"
  [fzf]="steps/80-fzf-theme.sh"
  [hyprland]="steps/90-hyprland.sh"
)

declare -A STEP_TITLE=(
  [remove-preinstalls]="Remove the preinstalled applications"
  [neovim]="Neovim configuration"
  [browser]="Brave Origin browser"
  [shell]="Shell line editor"
  [install-apps]="Applications"
  [bitwarden]="Bitwarden password manager"
  [ente-auth]="Ente Auth authenticator"
  [tailscale]="Tailscale mesh VPN"
  [mongodb]="MongoDB Compass"
  [tmux]="tmux configuration"
  [fzf]="fzf colors"
  [hyprland]="Hyprland configuration"
)

# Filled in while the steps run.
declare -A STEP_STATUS=()
declare -a STEP_FAILURES=()

# True when <needle> is one of the given values.
contains_step() {
  local needle="$1"
  shift

  local item
  for item in "$@"; do
    [[ "$item" == "$needle" ]] && return 0
  done

  return 1
}

# True when a step should run, given the --only and --skip selection.
step_selected() {
  local id="$1"

  contains_step "$id" ${SKIP_STEPS[@]+"${SKIP_STEPS[@]}"} && return 1

  if [[ ${#ONLY_STEPS[@]} -gt 0 ]]; then
    contains_step "$id" ${ONLY_STEPS[@]+"${ONLY_STEPS[@]}"} || return 1
  fi

  return 0
}

# Run a single step and record its outcome.
run_step() {
  local id="$1"
  local script="$SCRIPT_DIR/${STEP_SCRIPT[$id]}"
  local started elapsed

  [[ -f "$script" ]] || die "Step script not found: $script"

  printf '\n%s%s%s\n' "$C_BOLD" "${STEP_TITLE[$id]}" "$C_RESET"
  started="$SECONDS"

  if bash "$script"; then
    elapsed=$((SECONDS - started))
    STEP_STATUS["$id"]="ok"
    ok "Finished in ${elapsed}s"
    return 0
  fi

  elapsed=$((SECONDS - started))
  STEP_STATUS["$id"]="failed"
  STEP_FAILURES+=("$id")
  err "Failed after ${elapsed}s"
  return 1
}

# Run every selected step.
run_steps() {
  local id

  for id in "${STEP_ORDER[@]}"; do
    if ! step_selected "$id"; then
      STEP_STATUS["$id"]="skipped"
      continue
    fi

    if ! run_step "$id" && [[ ${FAIL_FAST:-false} == true ]]; then
      return 1
    fi
  done

  return 0
}

# Print what each step did.
print_summary() {
  local id status

  printf '\n%sSummary%s\n' "$C_BOLD" "$C_RESET"
  for id in "${STEP_ORDER[@]}"; do
    status="${STEP_STATUS[$id]:-skipped}"
    case "$status" in
      ok) color="$C_OK" ;;
      failed) color="$C_ERR" ;;
      *) color="$C_WARN" ;;
    esac
    printf '  %s%-8s%s %s\n' "$color" "$status" "$C_RESET" "${STEP_TITLE[$id]}"
  done

  if [[ ${#STEP_FAILURES[@]} -gt 0 ]]; then
    printf '\n%sFailed steps:%s %s\n' "$C_ERR" "$C_RESET" "${STEP_FAILURES[*]}"
    return 1
  fi

  return 0
}

# Print the available steps.
list_steps() {
  local id

  printf 'Steps:\n'
  for id in "${STEP_ORDER[@]}"; do
    printf '  %-10s %s\n' "$id" "${STEP_TITLE[$id]}"
  done
}
