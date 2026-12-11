#!/usr/bin/env bash
# Check the software cursor toggle: hyprctl is stubbed and the state lives in
# a sandbox home, so nothing on the machine is touched.
set -uo pipefail

REPO="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TOGGLE="$REPO/config/omarchy/omarchy-toggle-no-hardware-cursors"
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

# ---- stubs ---------------------------------------------------------------

cat >"$SANDBOX/bin/hyprctl" <<'EOF'
#!/bin/bash
echo "hyprctl $*" >>"$LOG"
exit 0
EOF

chmod +x "$SANDBOX/bin/hyprctl"

run() {
  : >"$LOG"
  env -i \
    PATH="$SANDBOX/bin:/usr/bin:/bin" \
    HOME="$SANDBOX" \
    LOG="$LOG" \
    HYPRLAND_INSTANCE_SIGNATURE="${SESSION_SIGNATURE:-}" \
    "$TOGGLE" "$@" 2>&1
  printf '\n--exit:%s--' "$?"
}

FLAG="$SANDBOX/.local/state/omarchy/toggles/hypr/no-hardware-cursors.lua"

# ---- 1. off by default ---------------------------------------------------

echo "== 1. desligado por padrao =="
out="$(run --status)"
check "imprime off" "off" "$out"
check "falha quando esta off" "--exit:1--" "$out"
if [[ -e "$FLAG" ]]; then
  echo "  FAIL nao criou o arquivo de flag"
  FAILED=1
else
  echo "  ok   nao criou o arquivo de flag"
fi

# ---- 2. on writes the flag and applies it at once -------------------------

echo
echo "== 2. ligando =="
out="$(run on)"
check "imprime on" "on" "$out"
check "aplica o valor na hora" "hyprctl --instance 0 eval hl.config({ cursor = { no_hardware_cursors = 1 } })" "$(cat "$LOG")"

if [[ -f "$FLAG" && ! -L "$FLAG" ]]; then
  echo "  ok   o arquivo de flag e um arquivo de verdade"
else
  echo "  FAIL o arquivo de flag tem de ser um arquivo de verdade, Hyprland pula os links"
  FAILED=1
fi

if command -v luac >/dev/null 2>&1; then
  if luac -p -- "$FLAG" 2>"$SANDBOX/luac.log"; then
    echo "  ok   o Lua do flag compila"
  else
    echo "  FAIL o Lua do flag nao compila"
    cat "$SANDBOX/luac.log" | sed 's/^/       | /'
    FAILED=1
  fi
fi

check "o Lua liga o cursor de software" "no_hardware_cursors = 1" "$(cat "$FLAG")"

out="$(run --status)"
check "o status agora e on" "on" "$out"
check "o status termina com 0" "--exit:0--" "$out"

# ---- 3. toggle goes back to off -------------------------------------------

echo
echo "== 3. alternando =="
out="$(run toggle)"
check "imprime off" "off" "$out"
check "devolve a escolha para o Hyprland" "no_hardware_cursors = 2" "$(cat "$LOG")"
if [[ -e "$FLAG" ]]; then
  echo "  FAIL o arquivo de flag continua ai"
  FAILED=1
else
  echo "  ok   o arquivo de flag foi removido"
fi

out="$(run --status)"
check "o status volta a off" "off" "$out"
check "o status termina com 1" "--exit:1--" "$out"

# Inside the session the instance is known, so hyprctl is called without one.
echo
echo "== 3b. dentro da sessao =="
out="$(SESSION_SIGNATURE=abc123 run toggle)"
check "usa a instancia da sessao" "hyprctl eval hl.config({ cursor = { no_hardware_cursors = 1 } })" "$(cat "$LOG")"
check_not "nao inventa uma instancia" "--instance" "$(cat "$LOG")"

# ---- 4. off twice in a row is not an error --------------------------------

echo
echo "== 4. desligando de novo =="
out="$(run off)"
check "imprime off" "off" "$out"
check "continua funcionando" "--exit:0--" "$out"

# ---- 5. the flag survives where Hyprland looks for it ---------------------

echo
echo "== 5. onde o Hyprland procura =="
out="$(run on)"
check "o flag fica no diretorio de flags do Hyprland" "$FLAG" "$FLAG"
if [[ -d "$SANDBOX/.local/state/omarchy/toggles/hypr" ]]; then
  echo "  ok   o diretorio de flags existe"
else
  echo "  FAIL o diretorio de flags nao existe"
  FAILED=1
fi

echo
if [[ $FAILED -eq 0 ]]; then
  echo "TODOS OS TESTES PASSARAM"
else
  echo "HOUVE FALHAS"
  exit 1
fi
