#!/usr/bin/env bash
# Check steps/20-browser.sh end to end.
# Sandbox test for steps/20-browser.sh: every external command is stubbed, HOME
# is a temporary directory and the step runs in a pty, so the whole step runs
# end to end without touching the machine and without a password.
set -uo pipefail

REPO="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
SANDBOX=$(mktemp -d)
LOG="$SANDBOX/log"
mkdir -p "$SANDBOX/bin" "$SANDBOX/home"

trap 'rm -rf "$SANDBOX"' EXIT

# ---- stubs ---------------------------------------------------------------

cat >"$SANDBOX/bin/omarchy" <<'EOF'
#!/bin/bash
echo "omarchy $*" >>"$LOG"
if [[ $1 == cmd && $2 == default ]]; then echo "${FAKE_DEFAULT:-brave-origin.desktop}"; fi
exit 0
EOF

cat >"$SANDBOX/bin/pacman" <<'EOF'
#!/bin/bash
for arg in "$@"; do
  [[ $arg == -* ]] && continue
  if [[ " ${FAKE_INSTALLED:-} " == *" $arg "* ]]; then exit 0; else exit 1; fi
done
exit 1
EOF

cat >"$SANDBOX/bin/gum" <<'EOF'
#!/bin/bash
# gum choose --header X --selected Y, with the options on stdin
echo "gum $*" >>"$LOG"
echo "gum-options: $(cat | tr '\n' ' ')" >>"$LOG"
echo "${GUM_PICK:-}"
EOF

cat >"$SANDBOX/bin/xdg-settings" <<'EOF'
#!/bin/bash
echo "xdg-settings $*" >>"$LOG"
exit 0
EOF

cat >"$SANDBOX/bin/xdg-mime" <<'EOF'
#!/bin/bash
echo "xdg-mime $*" >>"$LOG"
exit 0
EOF

cat >"$SANDBOX/bin/omarchy-theme-set-browser" <<'EOF'
#!/bin/bash
echo "theme-set-browser $*" >>"$LOG"
exit 0
EOF

cat >"$SANDBOX/bin/sudo" <<'EOF'
#!/bin/bash
echo "sudo $*" >>"$LOG"
exit 1
EOF

cat >"$SANDBOX/bin/helium-browser" <<'EOF'
#!/bin/bash
exit 0
EOF

cat >"$SANDBOX/bin/brave-origin" <<'EOF'
#!/bin/bash
exit 0
EOF

for stub in omarchy pacman gum xdg-settings xdg-mime omarchy-theme-set-browser \
  sudo helium-browser brave-origin; do
  chmod +x "$SANDBOX/bin/$stub"
done

# ---- running the step ----------------------------------------------------

# $1 the default browser the machine reports, $2 the packages that are
# installed, $3 what the menu answers, $4 an optional OMARCHY_POSTINSTALL_BROWSER
run_step() {
  : >"$LOG"
  script -qec "env -i PATH='$SANDBOX/bin:/usr/bin:/bin' HOME='$SANDBOX/home' \
LOG='$LOG' OMARCHY_PATH=/usr/share/omarchy FAKE_DEFAULT='$1' \
FAKE_INSTALLED='$2' GUM_PICK='$3' OMARCHY_POSTINSTALL_BROWSER='${4:-}' \
bash '$REPO/steps/20-browser.sh'" /dev/null 2>&1 | tr -d '\r'
}

# ---- fixtures ------------------------------------------------------------

make_brave_ready() {
  mkdir -p "$SANDBOX/home/.config/BraveSoftware/Brave-Origin/Default"
  cp /usr/share/omarchy/config/chromium-flags.conf \
    "$SANDBOX/home/.config/brave-origin-flags.conf"
  printf '{"browser":{"custom_chrome_frame":false}}\n' \
    >"$SANDBOX/home/.config/BraveSoftware/Brave-Origin/Default/Preferences"
}

make_helium_ready() {
  mkdir -p "$SANDBOX/home/.config/net.imput.helium/Default" \
    "$SANDBOX/home/.config/net.imput.helium/NativeMessagingHosts"
  cp /usr/share/omarchy/config/chromium-flags.conf \
    "$SANDBOX/home/.config/helium-browser-flags.conf"
  printf '{"browser":{"custom_chrome_frame":false}}\n' \
    >"$SANDBOX/home/.config/net.imput.helium/Default/Preferences"
  for host in com.omarchy.copy_url com.omarchy.ytdlp; do
    path=/usr/share/omarchy/bin/omarchy-chromium-copy-url-host
    [[ $host == com.omarchy.ytdlp ]] &&
      path=/usr/share/omarchy/bin/omarchy-chromium-ytdlp-host
    sed "s|__HOST_PATH__|$path|g" \
      "/usr/share/omarchy/default/chromium/native-messaging-hosts/$host.json" \
      >"$SANDBOX/home/.config/net.imput.helium/NativeMessagingHosts/$host.json"
  done
}

# ---- assertions ----------------------------------------------------------

FAILED=0

check() {
  local name="$1" expected="$2" got="$3"
  if [[ "$got" == *"$expected"* ]]; then
    printf '  ok   %s\n' "$name"
  else
    printf '  FAIL %s\n       esperado conter: %s\n       obtido: %s\n' \
      "$name" "$expected" "$got"
    FAILED=1
  fi
}

check_not() {
  local name="$1" forbidden="$2" got="$3"
  if [[ "$got" != *"$forbidden"* ]]; then
    printf '  ok   %s\n' "$name"
  else
    printf '  FAIL %s\n       nao devia conter: %s\n       obtido: %s\n' \
      "$name" "$forbidden" "$got"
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

# ---- 1. Brave chosen, already installed and configured --------------------

echo "== 1. Brave escolhido, ja instalado e configurado =="
make_brave_ready
out="$(run_step "brave-origin.desktop" "brave-origin-bin" "Brave Origin")"
log="$(cat "$LOG")"
echo "$out" | sed 's/^/     | /'
check "diz que ja esta configurado" "Brave Origin is already installed and configured" "$out"
check "chama o menu" "gum choose" "$log"
check "com o header certo" "Which browser should be the default" "$log"
check "com as duas opcoes" "gum-options: Brave Origin Helium" "$log"
check_not "NAO instala nada" "Installing" "$out"
check_not "NAO instala o Helium" "helium" "$log"
check_not "NAO chama omarchy install browser" "omarchy install browser" "$log"
check_not "NAO chama pkg aur add" "omarchy pkg aur add" "$log"
check_not "NAO pede sudo" "sudo" "$log"
check "registra os native hosts" "Registered the native host com.omarchy.copy_url" "$out"
check "ja era o padrao" "is already the default browser" "$out"
check_not "NAO chama xdg-settings" "xdg-settings" "$log"
check_not "NAO chama o tema" "theme-set-browser" "$log"

# ---- 2. Helium chosen, not installed -------------------------------------

echo
echo "== 2. Helium escolhido, nao instalado =="
rm -rf "$SANDBOX/home"
mkdir -p "$SANDBOX/home"
out="$(run_step "brave-origin.desktop" "brave-origin-bin" "Helium")"
log="$(cat "$LOG")"
echo "$out" | sed 's/^/     | /'
check "instala o pacote" "omarchy pkg aur add helium-browser-bin" "$log"
check "cria o flags file" "Installed the Omarchy flags" "$out"
check "registra os 2 hosts" "Registered the native host com.omarchy.ytdlp" "$out"
check "semeia o title bar" "Seeded the Helium preferences" "$out"
check "aplica o tema" "theme-set-browser" "$log"
check "torna o Helium padrao" "xdg-settings set default-web-browser helium.desktop" "$log"
check "registra os handlers" "xdg-mime default helium.desktop" "$log"
check_not "NAO instala o Brave" "omarchy install browser" "$log"
check "flags file carrega as 3" "whatsapp-slim" \
  "$(cat "$SANDBOX/home/.config/helium-browser-flags.conf")"

# ---- 3. Helium chosen, already installed and configured -------------------

echo
echo "== 3. Helium escolhido, ja instalado e configurado =="
rm -rf "$SANDBOX/home"
mkdir -p "$SANDBOX/home"
make_helium_ready
before="$(stat -c %Y "$SANDBOX/home/.config/net.imput.helium/NativeMessagingHosts/com.omarchy.copy_url.json")"
out="$(run_step "brave-origin.desktop" "helium-browser-bin" "Helium")"
log="$(cat "$LOG")"
echo "$out" | sed 's/^/     | /'
check "diz que ja esta configurado" "Helium is already installed and configured" "$out"
check_not "NAO reinstala o pacote" "omarchy pkg aur add" "$log"
check_not "NAO reescreve o flags file" "Installed the Omarchy flags" "$out"
check_not "NAO reescreve os hosts" "Registered the native host" "$out"
check "hosts ja estavam la" "already registered" "$out"
check_eq "o manifesto nao foi tocado" "$before" \
  "$(stat -c %Y "$SANDBOX/home/.config/net.imput.helium/NativeMessagingHosts/com.omarchy.copy_url.json")"
check "torna o Helium padrao" "xdg-settings set default-web-browser helium.desktop" "$log"

# ---- 4. a flags file of the user: only what is missing is added ----------

echo
echo "== 4. flags file do usuario com 1 das 3 extensoes =="
rm -rf "$SANDBOX/home"
mkdir -p "$SANDBOX/home/.config"
printf '%s\n' "# meu comentario" \
  "--load-extension=/usr/share/omarchy/default/chromium/extensions/copy-url" \
  "--no-first-run" >"$SANDBOX/home/.config/helium-browser-flags.conf"
out="$(run_step "brave-origin.desktop" "helium-browser-bin" "Helium")"
flags="$(cat "$SANDBOX/home/.config/helium-browser-flags.conf")"
echo "$flags" | sed 's/^/     | /'
check "completa as que faltam" "yt-dlp" "$flags"
check "preserva o comentario" "# meu comentario" "$flags"
check "preserva o outro switch" "--no-first-run" "$flags"
check_eq "uma unica linha --load-extension" "1" \
  "$(grep -c -- '--load-extension' "$SANDBOX/home/.config/helium-browser-flags.conf")"
check_eq "a que ja estava nao foi duplicada" "1" \
  "$(grep -o 'extensions/copy-url' "$SANDBOX/home/.config/helium-browser-flags.conf" | wc -l)"

# ---- 5. Brave chosen, not configured -------------------------------------

echo
echo "== 5. Brave escolhido, mas nao configurado =="
rm -rf "$SANDBOX/home"
mkdir -p "$SANDBOX/home"
out="$(run_step "brave-origin.desktop" "brave-origin-bin" "Brave Origin")"
log="$(cat "$LOG")"
echo "$out" | sed 's/^/     | /'
check "instala o Brave pelo Omarchy" "omarchy install browser brave-origin" "$log"
check_not "NAO instala o Helium" "helium" "$log"

# ---- 6. an answer given in the environment asks nothing ------------------

echo
echo "== 6. resposta pela variavel de ambiente =="
rm -rf "$SANDBOX/home"
mkdir -p "$SANDBOX/home"
make_helium_ready
out="$(run_step "brave-origin.desktop" "helium-browser-bin" "Brave Origin" "helium")"
log="$(cat "$LOG")"
echo "$out" | sed 's/^/     | /'
check_not "NAO chama o menu" "gum choose" "$log"
check "usa a resposta" "xdg-settings set default-web-browser helium.desktop" "$log"

# ---- 7. an invalid answer fails -----------------------------------------

echo
echo "== 7. resposta invalida =="
rm -rf "$SANDBOX/home"
mkdir -p "$SANDBOX/home"
out="$(run_step "brave-origin.desktop" "" "" "firefox")"
echo "$out" | sed 's/^/     | /'
check "morre com erro claro" "is not one of the available ones" "$out"

echo
if [[ $FAILED -eq 0 ]]; then
  echo "TODOS OS TESTES PASSARAM"
else
  echo "HOUVE FALHAS"
  exit 1
fi
