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
  install-apps
  browser
  shell
  bitwarden
  virt-manager
  ente-auth
  plugins
  tailscale
  mongodb
  tmux
  fzf
  hyprland
  omarchy-menu
)

declare -A STEP_SCRIPT=(
  [remove-preinstalls]="steps/05-remove-preinstalls.sh"
  [neovim]="steps/10-neovim.sh"
  [install-apps]="steps/15-install-apps.sh"
  [browser]="steps/20-browser.sh"
  [shell]="steps/25-shell.sh"
  [bitwarden]="steps/30-bitwarden.sh"
  [virt-manager]="steps/35-virt-manager.sh"
  [ente-auth]="steps/40-ente-auth.sh"
  [plugins]="steps/45-omarchy-plugins.sh"
  [tailscale]="steps/50-tailscale.sh"
  [mongodb]="steps/60-mongodb-compass.sh"
  [tmux]="steps/70-tmux.sh"
  [fzf]="steps/80-fzf-theme.sh"
  [hyprland]="steps/90-hyprland.sh"
  [omarchy-menu]="steps/95-omarchy-menu.sh"
)

declare -A STEP_TITLE=(
  [remove-preinstalls]="Preinstalled bindings and unused applications"
  [neovim]="Neovim configuration"
  [install-apps]="Applications"
  [browser]="Browsers and the default one"
  [shell]="Shell line editor"
  [bitwarden]="Bitwarden password manager"
  [virt-manager]="virt-manager with QEMU/KVM"
  [ente-auth]="Ente Auth authenticator"
  [plugins]="Omarchy shell plugins"
  [tailscale]="Tailscale mesh VPN"
  [mongodb]="MongoDB Compass"
  [tmux]="tmux configuration"
  [fzf]="fzf colors"
  [hyprland]="Hyprland configuration"
  [omarchy-menu]="Omarchy menu extensions"
)

# Filled in while the steps run.
declare -A STEP_STATUS=()
declare -a STEP_FAILURES=()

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
  local id status color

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
