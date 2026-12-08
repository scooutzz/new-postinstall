#!/usr/bin/env bash
# Check the firewall part of steps/35-virt-manager.sh: ufw and virsh are stubbed,
# so nothing on the machine is touched and no password is asked for.
set -uo pipefail

REPO="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
STEP="$REPO/steps/35-virt-manager.sh"
SANDBOX=$(mktemp -d)
LOG="$SANDBOX/log"
mkdir -p "$SANDBOX/bin"

trap 'rm -rf "$SANDBOX"' EXIT

FAILED=0

check() {
  local name="$1" expected="$2" got="$3"
  if [[ "$got" == *"$expected"* ]]; then
    printf '  ok   %s\n' "$name"
  else
    printf '  FAIL %s\n       esperado conter: %s\n       obtido: %s\n' "$name" "$expected" "$got"
    FAILED=1
  fi
}

check_not() {
  local name="$1" forbidden="$2" got="$3"
  if [[ "$got" != *"$forbidden"* ]]; then
    printf '  ok   %s\n' "$name"
  else
    printf '  FAIL %s\n       nao devia conter: %s\n       obtido: %s\n' "$name" "$forbidden" "$got"
    FAILED=1
  fi
}

check_eq() {
  local name="$1" expected="$2" got="$3"
  if [[ "$got" == "$expected" ]]; then
    printf '  ok   %s\n' "$name"
  else
    printf '  FAIL %s\n       esperado: %s\n       obtido:   %s\n' "$name" "$expected" "$got"
    FAILED=1
  fi
}

# ---- the functions under test --------------------------------------------

extract_function() {
  awk -v name="$1" '
    $0 ~ "^" name "\\(\\) \\{" { inside = 1 }
    inside { print }
    inside && /^}/ { exit }
  ' "$STEP"
}

{
  extract_function network_bridge
  extract_function open_the_bridge
} >"$SANDBOX/functions.sh"

if ! grep -q "open_the_bridge()" "$SANDBOX/functions.sh"; then
  echo "FAIL: open_the_bridge was not found in $STEP"
  exit 1
fi

# ---- stubs ---------------------------------------------------------------

cat >"$SANDBOX/bin/ufw" <<'EOF'
#!/bin/bash
echo "ufw $*" >>"$LOG"
if [[ $1 == status ]]; then
  case "${UFW_STATE:-active}" in
    active) echo "Status: active" ;;
    inactive) echo "Status: inactive" ;;
    missing) exit 127 ;;
  esac
fi
exit 0
EOF

cat >"$SANDBOX/bin/sudo" <<'EOF'
#!/bin/bash
echo "sudo $*" >>"$LOG"
[[ $1 == -v ]] && exit 0
exec "$@"
EOF

cat >"$SANDBOX/bin/virsh" <<'EOF'
#!/bin/bash
echo "virsh $*" >>"$LOG"
[[ ${VIRSH_XML:-} ]] && printf '%s\n' "$VIRSH_XML"
exit "${VIRSH_STATUS:-0}"
EOF

chmod +x "$SANDBOX/bin/ufw" "$SANDBOX/bin/sudo" "$SANDBOX/bin/virsh"

TEST_BASH="$(command -v bash)"

run() {
  : >"$LOG"
  env -i \
    PATH="${TEST_PATH:-$SANDBOX/bin:/usr/bin:/bin}" \
    HOME="$SANDBOX" \
    LOG="$LOG" \
    UFW_STATE="${UFW_STATE:-active}" \
    VIRSH_XML="${VIRSH_XML:-}" \
    VIRSH_STATUS="${VIRSH_STATUS:-0}" \
    "$TEST_BASH" -c '
      set -Eeuo pipefail
      source "$1/lib/common.sh"
      readonly BRIDGE_NAME="virbr0"
      readonly SYSTEM_URI="qemu:///system"
      readonly NETWORK_NAME="default"
      source "$2"
      shift 2
      "$@"
    ' _ "$REPO" "$SANDBOX/functions.sh" "$@" 2>&1
}

# ---- 1. ufw active: the three openings, and nothing else -----------------

echo "== 1. ufw ativo =="
VIRSH_XML="<network><name>default</name><bridge name='virbr0' stp='on' delay='0'/></network>"
out="$(run open_the_bridge "$(VIRSH_XML="$VIRSH_XML" run network_bridge)")"
log="$(cat "$LOG")"
echo "$out" | sed 's/^/     | /'
check "abre o DHCP" "ufw allow in on virbr0 proto udp from any to any port 67" "$log"
check "abre o DNS" "ufw allow in on virbr0 proto udp from any to any port 53" "$log"
check "abre o encaminhamento" "ufw route allow in on virbr0" "$log"
check_not "NAO abre DNS por TCP" "proto tcp" "$log"
check_not "NAO abre a bridge inteira" "ufw allow in on virbr0$" "$log"
check_eq "tres regras de allow" "3" "$(grep -c '^ufw allow\|^ufw route allow' "$LOG")"

# ---- 2. the bridge comes from the network libvirt has --------------------

echo
echo "== 2. a bridge vem da rede que o libvirt tem =="
VIRSH_XML="<network><name>default</name><bridge name='virbr42' stp='on' delay='0'/></network>"
out="$(run open_the_bridge "$(VIRSH_XML="$VIRSH_XML" run network_bridge)")"
log="$(cat "$LOG")"
echo "$out" | sed 's/^/     | /'
check "usa a bridge da rede" "ufw allow in on virbr42 proto udp from any to any port 67" "$log"
check_not "nao usa a bridge do step" "on virbr0" "$log"

# ---- 3. virsh fails: the bridge of the step is the fallback --------------

echo
echo "== 3. virsh falha =="
out="$(VIRSH_STATUS=1 VIRSH_XML= run open_the_bridge "$(VIRSH_STATUS=1 VIRSH_XML= run network_bridge)")"
log="$(cat "$LOG")"
echo "$out" | sed 's/^/     | /'
check "cai para a bridge do step" "ufw allow in on virbr0 proto udp from any to any port 67" "$log"

# ---- 4. ufw inactive: nothing is opened ----------------------------------

echo
echo "== 4. ufw inativo =="
out="$(UFW_STATE=inactive run open_the_bridge virbr0)"
log="$(cat "$LOG")"
echo "$out" | sed 's/^/     | /'
check "diz que nao ha o que abrir" "ufw is not active" "$out"
check_eq "nenhuma regra" "0" "$(grep -c '^ufw allow\|^ufw route allow' "$LOG")"

# ---- 5. ufw is not installed --------------------------------------------

echo
echo "== 5. ufw ausente =="
# Only the stubs are on the PATH, and the ufw stub is taken away: the real one
# lives in /usr/bin, so it would answer for one that is not installed.
rm -f "$SANDBOX/bin/ufw"
out="$(TEST_PATH="$SANDBOX/bin" run open_the_bridge virbr0)"
echo "$out" | sed 's/^/     | /'
check "diz que nao ha o que abrir" "ufw is not installed" "$out"

echo
if [[ $FAILED -eq 0 ]]; then
  echo "TODOS OS TESTES PASSARAM"
else
  echo "HOUVE FALHAS"
  exit 1
fi
