#!/usr/bin/env bash
# Set up virt-manager to run QEMU/KVM virtual machines.
#
# The pieces depend on each other, and the order matters:
#
#   * qemu-desktop brings the emulator itself. Without it libvirt cannot probe
#     the capabilities of the host and every connection to qemu:///system ends
#     in "Timeout was reached".
#   * the modular daemons of libvirt 12 (virtqemud, virtnetworkd,
#     virtstoraged, ...) hold the drivers, so a pool of storage is only visible
#     once virtstoraged is running.
#   * dnsmasq is what gives the default network its DHCP and its DNS.
#   * edk2-ovmf brings the UEFI firmware; without it the wizard can only
#     create a BIOS machine.
#   * swtpm emulates the TPM that Windows 11 refuses to install without.
#
# Everything here is safe to run again.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=../lib/common.sh
source "$SCRIPT_DIR/../lib/common.sh"

# The schema ids have a hyphen in the middle, which is easy to get wrong, and
# the connections and the wizard live in schemas of their own.
readonly VIRT_MANAGER_CONNECTIONS_SCHEMA="org.virt-manager.virt-manager.connections"
readonly VIRT_MANAGER_NEW_VM_SCHEMA="org.virt-manager.virt-manager.new-vm"
readonly SYSTEM_URI="qemu:///system"
readonly LIBVIRT_GROUP="libvirt"
readonly POOL_NAME="default"
readonly POOL_PATH="/var/lib/libvirt/images"
readonly NETWORK_NAME="default"
readonly BRIDGE_NAME="virbr0"

readonly PACKAGES=(
  virt-manager
  qemu-desktop
  edk2-ovmf
  swtpm
  dnsmasq
  dmidecode
  acl
)

# The daemons that hold the libvirt drivers. The sockets are enabled instead
# of the services: the daemons then start on the first connection.
readonly LIBVIRT_UNITS=(
  libvirtd.socket
  virtlogd.socket
  virtlockd.socket
  virtqemud.socket
  virtnetworkd.socket
  virtstoraged.socket
  virtsecretd.socket
  virtproxyd.socket
  virtnodedevd.socket
  virtinterfaced.socket
  virtlxcd.socket
)

# True when the host exposes a usable /dev/kvm. Without it the machines run
# under emulation (TCG), which is orders of magnitude slower.
kvm_available() {
  [[ -c /dev/kvm && -r /dev/kvm && -w /dev/kvm ]]
}

# True when the user is already a member of the group.
user_in_libvirt_group() {
  id -nG | tr ' ' '\n' | grep -qx "$LIBVIRT_GROUP"
}

# The libvirt units that this installation actually ships.
available_units() {
  local unit listing
  for unit in "${LIBVIRT_UNITS[@]}"; do
    listing="$(systemctl list-unit-files "$unit" --no-legend 2>/dev/null || true)"
    [[ "$listing" == "$unit"* ]] && printf '%s\n' "$unit"
  done
}

# The storage pool where the disk images live.
write_pool_xml() {
  local file="$1"
  cat >"$file" <<EOF
<pool type='dir'>
  <name>$POOL_NAME</name>
  <target>
    <path>$POOL_PATH</path>
  </target>
</pool>
EOF
}

# The NAT network the wizard attaches the new machines to.
write_network_xml() {
  local file="$1"
  cat >"$file" <<EOF
<network>
  <name>$NETWORK_NAME</name>
  <forward mode='nat'/>
  <bridge name='$BRIDGE_NAME' stp='on' delay='0'/>
  <ip address='192.168.122.1' netmask='255.255.255.0'>
    <dhcp>
      <range start='192.168.122.2' end='192.168.122.254'/>
    </dhcp>
  </ip>
</network>
EOF
}

# The state of the storage pool.
#
# The output is captured before it is searched: a grep that stops at the first
# match closes the pipe, and the writer then dies of SIGPIPE, which pipefail
# reports as a failure.
pool_state() {
  local output
  output="$(sudo_run virsh -c "$SYSTEM_URI" pool-info "$POOL_NAME" 2>/dev/null || true)"
  printf '%s\n' "$output" | awk '/^State:/ { print $2 }'
}

# Whether the default network is up.
network_active() {
  local output
  output="$(sudo_run virsh -c "$SYSTEM_URI" net-info "$NETWORK_NAME" 2>/dev/null || true)"
  printf '%s\n' "$output" | awk '/^Active:/ { print $2 }'
}

# The value of a GSettings list of strings, one entry per line.
read_settings_list() {
  local schema="$1" key="$2"
  gsettings get "$schema" "$key" 2>/dev/null |
    tr -d "[]'" | tr ',' '\n' | sed 's/^ *//; s/ *$//' | grep -v '^$' || true
}

# Make sure a GSettings list of strings holds a value. The other entries are
# kept: the list belongs to the user.
write_settings_list() {
  local schema="$1" key="$2" keep="$3" entry value
  local -a wanted=()

  while IFS= read -r entry; do
    [[ -n "$entry" ]] || continue
    contains_step "$entry" ${wanted[@]+"${wanted[@]}"} && continue
    wanted+=("$entry")
  done < <(read_settings_list "$schema" "$key")

  if ! contains_step "$keep" ${wanted[@]+"${wanted[@]}"}; then
    wanted=("$keep" ${wanted[@]+"${wanted[@]}"})
  fi

  value="'${wanted[0]}'"
  for entry in "${wanted[@]:1}"; do
    value+=", '$entry'"
  done

  gsettings set "$schema" "$key" "[$value]" &&
    ok "$schema $key = [$value]" ||
    warn "Could not set $schema $key"
}

# The machines that already exist have to keep their connections, so the list
# is only rewritten when it does not hold the system URI yet.
configure_virt_manager() {
  local uri

  if ! gsettings list-schemas 2>/dev/null | grep -qx "$VIRT_MANAGER_CONNECTIONS_SCHEMA"; then
    warn "The virt-manager schema is not installed; skipping its configuration"
    return 0
  fi

  uri="$(read_settings_list "$VIRT_MANAGER_CONNECTIONS_SCHEMA" uris | grep -x "$SYSTEM_URI" || true)"

  if [[ -n "$uri" ]]; then
    ok "virt-manager already points at $SYSTEM_URI"
  else
    write_settings_list "$VIRT_MANAGER_CONNECTIONS_SCHEMA" uris "$SYSTEM_URI"
  fi

  # The system connection is the one that talks to the machines of the host.
  write_settings_list "$VIRT_MANAGER_CONNECTIONS_SCHEMA" autoconnect "$SYSTEM_URI"
  gsettings set "$VIRT_MANAGER_NEW_VM_SCHEMA" firmware "uefi" &&
    ok "new machines boot with UEFI" ||
    warn "Could not set the default firmware"

  return 0
}

# The user that runs the QEMU processes, as the libvirt configuration says.
qemu_user() {
  local user=""

  if [[ -r /etc/libvirt/qemu.conf ]]; then
    user="$(sed -n 's/^[[:space:]]*user[[:space:]]*=[[:space:]]*"\(.*\)".*/\1/p' /etc/libvirt/qemu.conf | head -1)"
  fi

  printf '%s\n' "${user:-libvirt-qemu}"
}

# The bridge of the network, as libvirt has it. The step defines the network
# with $BRIDGE_NAME, but a network that was already there keeps whatever it was
# defined with.
network_bridge() {
  local bridge

  bridge="$(virsh -c "$SYSTEM_URI" net-dumpxml "$NETWORK_NAME" 2>/dev/null |
    sed -n "s/.*<bridge name='\([^']*\)'.*/\1/p" | head -1 || true)"

  printf '%s\n' "${bridge:-$BRIDGE_NAME}"
}

# The machines reach the host over the bridge: they ask it for an address
# (DHCP), for the names they look up (the DNS of the network), and they send
# everything else through it to the internet.
#
# A firewall that drops what it does not know takes all three away, and a
# machine with no address looks exactly like a machine with no network. ufw
# does drop by default, and the three openings are what the machines need and
# nothing more. ufw skips a rule it already holds, so this can run again.
open_the_bridge() {
  local bridge="${1:-$BRIDGE_NAME}" status

  if ! has_cmd ufw; then
    ok "ufw is not installed; the bridge needs no opening"
    return 0
  fi

  status="$(sudo_run ufw status 2>/dev/null || true)"

  if [[ "$status" != *"Status: active"* ]]; then
    ok "ufw is not active; the bridge needs no opening"
    return 0
  fi

  log "Opening $bridge in the firewall"

  # The address. The request arrives before the machine has one, so it cannot
  # be restricted to the network of the bridge.
  sudo_run ufw allow in on "$bridge" proto udp from any to any port 67 ||
    warn "Could not open the DHCP port on $bridge"

  # The names: the network hands the host out as the resolver.
  sudo_run ufw allow in on "$bridge" proto udp from any to any port 53 ||
    warn "Could not open the DNS port on $bridge"

  # The way out: what the machines send to the internet is forwarded.
  sudo_run ufw route allow in on "$bridge" ||
    warn "Could not open the forwarding of $bridge"

  ok "The firewall lets the machines of $bridge reach the network"
}

# The QEMU process runs as a user of its own and cannot reach the media of
# the session, so an ISO that sits in a stick is out of reach and the wizard
# answers "Permission denied".
#
# Both files are installed as copies, never as links: the unit is read by the
# system at boot, before the home directory is mounted, and a link into the
# repository would leave the unit unreadable and skipped for the whole session.
setup_media_access() {
  local helper="$REPO_DIR/config/libvirt/libvirt-media-access"
  local unit="$REPO_DIR/config/libvirt/libvirt-media-access.service"

  [[ -f "$helper" ]] || die "The media access helper is missing: $helper"
  [[ -f "$unit" ]] || die "The media access unit is missing: $unit"

  install_managed_file "$helper" /usr/local/lib/libvirt-media-access 0755 true
  install_managed_file "$unit" /etc/systemd/system/libvirt-media-access.service 0644 true

  sudo_run systemctl daemon-reload

  # 'reenable' recreates the links of the [Install] section against the unit as
  # it is now. A link created while the unit was a symlink into the repository
  # points at the repository, which is exactly what has to go.
  #
  # 'restart' rather than 'start': a oneshot that is already active answers a
  # start with a no-op, and the ACLs would not be applied again.
  if sudo_run systemctl reenable libvirt-media-access.service &&
    sudo_run systemctl restart libvirt-media-access.service; then
    ok "The media access service is enabled"
  else
    warn "Could not enable the media access service"
  fi
}

# Check that the QEMU user really reaches an ISO of the mounted media.
verify_media_access() {
  local user iso

  user="$(qemu_user)"

  iso="$(find /run/media -maxdepth 3 -iname '*.iso' -print -quit 2>/dev/null || true)"
  [[ -n "$iso" ]] || return 0

  if sudo_run -u "$user" test -r "$iso"; then
    ok "The QEMU user reads $(basename -- "$iso")"
  else
    warn "The QEMU user cannot read $iso"
  fi
}

require_omarchy

log "Installing the packages of the virtualisation stack"
pkg_add "${PACKAGES[@]}"

log "Enabling the libvirt daemons"
for unit in $(available_units); do
  if sudo_run systemctl enable --now "$unit" >/dev/null 2>&1; then
    ok "$unit"
  else
    warn "Could not enable $unit"
  fi
done

# The group gives the user access to the system instance of libvirt. The
# membership only reaches the running processes on the next login, so the
# virt-manager started from the current session falls back to the permissions
# of the socket.
if user_in_libvirt_group; then
  ok "The user is already a member of the $LIBVIRT_GROUP group"
else
  if sudo_run usermod -aG "$LIBVIRT_GROUP" "$USER"; then
    ok "Added the user to the $LIBVIRT_GROUP group"
  else
    warn "Could not add the user to the $LIBVIRT_GROUP group"
  fi
fi

log "Preparing the storage pool"
if sudo_run virsh -c "$SYSTEM_URI" pool-info "$POOL_NAME" >/dev/null 2>&1; then
  ok "The pool $POOL_NAME already exists"
else
  xml="$(mktemp)"
  write_pool_xml "$xml"
  if sudo_run virsh -c "$SYSTEM_URI" pool-define "$xml" >/dev/null 2>&1; then
    ok "Defined the pool $POOL_NAME at $POOL_PATH"
  else
    warn "Could not define the pool $POOL_NAME"
  fi
  rm -f -- "$xml"
fi

if [[ "$(pool_state)" == "running" ]]; then
  ok "The pool $POOL_NAME is running"
elif sudo_run virsh -c "$SYSTEM_URI" pool-start "$POOL_NAME" >/dev/null 2>&1; then
  ok "The pool $POOL_NAME is running"
else
  warn "The pool $POOL_NAME could not be started"
fi

sudo_run virsh -c "$SYSTEM_URI" pool-autostart "$POOL_NAME" >/dev/null 2>&1 &&
  ok "The pool $POOL_NAME starts with the machine" ||
  warn "Could not set the pool $POOL_NAME to start with the machine"

log "Preparing the default network"
if ! sudo_run virsh -c "$SYSTEM_URI" net-info "$NETWORK_NAME" >/dev/null 2>&1; then
  xml="$(mktemp)"
  write_network_xml "$xml"
  if sudo_run virsh -c "$SYSTEM_URI" net-define "$xml" >/dev/null 2>&1; then
    ok "Defined the network $NETWORK_NAME"
  else
    warn "Could not define the network $NETWORK_NAME"
  fi
  rm -f -- "$xml"
fi

if [[ "$(network_active)" == "yes" ]]; then
  ok "The network $NETWORK_NAME is running"
elif sudo_run virsh -c "$SYSTEM_URI" net-start "$NETWORK_NAME" >/dev/null 2>&1; then
  ok "The network $NETWORK_NAME is running"
else
  warn "The network $NETWORK_NAME could not be started"
fi

sudo_run virsh -c "$SYSTEM_URI" net-autostart "$NETWORK_NAME" >/dev/null 2>&1 &&
  ok "The network $NETWORK_NAME starts with the machine" ||
  warn "Could not set the network $NETWORK_NAME to start with the machine"

log "Opening the bridge in the firewall"
open_the_bridge "$(network_bridge)"

log "Configuring virt-manager"
configure_virt_manager

log "Opening the media to the QEMU process"
setup_media_access
verify_media_access

if kvm_available; then
  ok "The host exposes /dev/kvm, the machines run with hardware acceleration"
else
  warn "The host does not expose a usable /dev/kvm; the machines will run in emulation, which is very slow. Nested virtualisation may be disabled in the BIOS."
fi

log "Checking the installation"
if timeout 60 virsh -c "$SYSTEM_URI" list --all >/dev/null 2>&1; then
  ok "libvirt answers on $SYSTEM_URI"
else
  warn "libvirt did not answer on $SYSTEM_URI; log out and back in so the session picks up the $LIBVIRT_GROUP group"
fi

ok "virt-manager is ready to run QEMU/KVM machines"
