#!/usr/bin/env bash
# Install Tailscale and connect it to the mesh VPN.
#
# The service is enabled and the preferences are applied through the same
# commands Omarchy uses. Signing in needs a browser, so it is never forced
# here: the step reports the state and tells how to finish it.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/common.sh
source "$SCRIPT_DIR/../lib/common.sh"

readonly TAILSCALE_ADMIN_URL="https://login.tailscale.com/admin/machines"
readonly TAILSCALE_ICON_URL="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/tailscale-light.png"
readonly TAILSCALE_RECEIVE_UNIT="omarchy-tailscale-receive.service"

require_omarchy

# The step keeps going after a failure and reports it at the end, so a single
# refused privilege does not stop the plugin and the launcher from being set up.
status=0

# The backend state tells whether the node is signed in, signed out or still
# waiting for the first login.
tailscale_backend_state() {
  local json=""

  json="$(tailscale status --json 2>/dev/null || true)"
  [[ -n "$json" ]] || return 1

  if has_cmd jq; then
    printf '%s\n' "$json" | jq -r '.BackendState // ""'
  else
    printf '%s\n' "$json" | grep -o '"BackendState":"[^"]*"' | head -1 | cut -d'"' -f4 || true
  fi
}

log "Installing Tailscale"
pkg_add tailscale

log "Enabling the Tailscale service"
if ! sudo_run systemctl enable --now tailscaled.service; then
  err "Could not enable tailscaled.service"
  status=1
fi

# Applying the preferences does not sign in, so it is safe to run before the
# account is authenticated.
if ! sudo_run tailscale set --accept-routes=true --operator="$USER"; then
  warn "Could not apply the Tailscale preferences; they can be set later with 'sudo tailscale set'"
fi

state="$(tailscale_backend_state || true)"
case "$state" in
  Running | Stopped)
    ok "Tailscale is connected (state: $state)"
    ;;
  *)
    warn "Tailscale needs an account: run 'sudo tailscale up' and open the URL it prints"
    ;;
esac

# Taildrop drops incoming files into ~/Downloads.
if systemctl --user cat "$TAILSCALE_RECEIVE_UNIT" >/dev/null 2>&1; then
  if ! systemctl --user enable --now "$TAILSCALE_RECEIVE_UNIT"; then
    warn "Could not enable the Taildrop receiver"
  else
    ok "Taildrop receiver enabled"
  fi
fi

# The bar widget shows the connection state.
omarchy plugin enable omarchy.tailscale ||
  warn "Could not enable the Tailscale bar widget"

# A launcher for the administration console.
omarchy webapp install "Tailscale" "$TAILSCALE_ADMIN_URL" "$TAILSCALE_ICON_URL" ||
  warn "Could not create the Tailscale web app launcher"

if [[ $status -ne 0 ]]; then
  die "Tailscale was installed, but the service could not be enabled"
fi

ok "Tailscale is installed"
