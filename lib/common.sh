#!/usr/bin/env bash
# Shared helpers for every step of the postinstall.
#
# Conventions:
#   * Prefer the `omarchy` CLI (`omarchy pkg add`, `omarchy install ...`,
#     `omarchy default ...`) over raw pacman/systemctl calls, the same way the
#     scripts shipped in /usr/share/omarchy/bin do.
#   * Never destroy user data: whatever gets replaced is backed up first.
#   * Every step must be safe to run twice (idempotent).
#
# Source it from a step with:
#   source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/common.sh"

# Colors only help on a terminal; keep logs and pipes free of escape codes.
if [[ -t 1 && -z ${NO_COLOR:-} ]]; then
  readonly C_RESET=$'\033[0m'
  readonly C_INFO=$'\033[36m'
  readonly C_OK=$'\033[32m'
  readonly C_WARN=$'\033[33m'
  readonly C_ERR=$'\033[31m'
  readonly C_BOLD=$'\033[1m'
else
  readonly C_RESET=''
  readonly C_INFO=''
  readonly C_OK=''
  readonly C_WARN=''
  readonly C_ERR=''
  readonly C_BOLD=''
fi

log() { printf '%s==>%s %s\n' "$C_INFO" "$C_RESET" "$*"; }
ok() { printf '%s  ok%s %s\n' "$C_OK" "$C_RESET" "$*"; }
warn() { printf '%swarn%s %s\n' "$C_WARN" "$C_RESET" "$*" >&2; }
err() { printf '%serr%s  %s\n' "$C_ERR" "$C_RESET" "$*" >&2; }
die() { err "$*"; exit 1; }

has_cmd() { command -v "$1" >/dev/null 2>&1; }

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

require_cmd() {
  has_cmd "$1" || die "Required command not found: $1"
}

# Everything this postinstall does is an Omarchy workflow, so the CLI has to be
# there before any step starts.
require_omarchy() {
  has_cmd omarchy || die "The 'omarchy' command is not available; this postinstall targets Omarchy."
}

pkg_present() {
  pacman -Q -- "$1" >/dev/null 2>&1
}

# Install an official repository package through Omarchy, which handles the
# sudo prompt and skips packages that are already present.
pkg_add() {
  local package

  for package in "$@"; do
    if pkg_present "$package"; then
      ok "$package is already installed"
      continue
    fi

    log "Installing $package"
    omarchy pkg add "$package" || die "Could not install $package"
  done
}

# Same as pkg_add, but from the AUR.
pkg_add_aur() {
  local package

  for package in "$@"; do
    if pkg_present "$package"; then
      ok "$package is already installed"
      continue
    fi

    log "Installing $package (AUR)"
    omarchy pkg aur add "$package" || die "Could not install $package"
  done
}

# Run a privileged command. The timestamp is refreshed first so a step with
# several privileged commands asks for the password only once.
sudo_run() {
  has_cmd sudo || die "sudo is required for this step"
  sudo -v >/dev/null 2>&1 || true
  sudo "$@"
}

# Move an existing path aside instead of overwriting it. The timestamp keeps
# repeated runs from clobbering an older backup.
#
# The second argument says that the move needs root.
backup_path() {
  local path="$1"
  local privileged="${2:-false}"
  local stamp backup counter

  [[ -e "$path" || -L "$path" ]] || return 0

  stamp="$(date +%Y%m%d-%H%M%S)"
  backup="${path}.bak.${stamp}"
  counter=1
  while [[ -e "$backup" || -L "$backup" ]]; do
    backup="${path}.bak.${stamp}.${counter}"
    counter=$((counter + 1))
  done

  if [[ "$privileged" == true ]]; then
    sudo_run mv -- "$path" "$backup" || die "Could not move $path aside"
  else
    mv -- "$path" "$backup" || die "Could not move $path aside"
  fi

  warn "Backed up $path to $backup"
}

# Point <destination> at <source> without ever overwriting something the user
# owns: an already correct link is kept, anything else is backed up first.
#
# The third argument says that the destination needs root to be written to.
ensure_symlink() {
  local source="$1"
  local destination="$2"
  local privileged="${3:-false}"
  local current=""

  [[ -e "$source" ]] || die "Cannot link a missing path: $source"

  if [[ -L "$destination" ]]; then
    current="$(readlink -- "$destination")"
    if [[ "${current%/}" == "${source%/}" ]]; then
      ok "$destination already points to $source"
      return 0
    fi
  fi

  if [[ "$privileged" == true ]]; then
    sudo_run mkdir -p -- "$(dirname -- "$destination")"
    backup_path "$destination" true
    sudo_run ln -s -- "$source" "$destination" || die "Could not link $destination"
  else
    mkdir -p -- "$(dirname -- "$destination")"
    backup_path "$destination"
    ln -s -- "$source" "$destination" || die "Could not link $destination"
  fi

  ok "Linked $destination -> $source"
}

# The remote of a checkout, empty when the directory is not a git repository.
git_remote() {
  local directory="$1"

  [[ -d "$directory/.git" ]] || return 0
  git -C "$directory" remote get-url origin 2>/dev/null || true
}

# True when <directory> is a checkout of <url>.
git_matches_remote() {
  local directory="$1"
  local url="$2"

  [[ -d "$directory/.git" ]] || return 1
  [[ "$(git_remote "$directory")" == "$url" ]]
}

# Make sure <directory> holds a checkout of <url>. An existing checkout of a
# different repository is reported instead of being replaced.
ensure_git_checkout() {
  local url="$1"
  local directory="$2"
  local remote=""

  if [[ -d "$directory/.git" ]]; then
    remote="$(git_remote "$directory")"
    [[ "$remote" == "$url" ]] ||
      die "$directory belongs to '$remote', expected '$url'; move it aside and run again"
    ok "Checkout already present at $directory"
    return 0
  fi

  [[ -e "$directory" ]] &&
    die "$directory exists but is not a git checkout; move it aside and run again"

  mkdir -p -- "$(dirname -- "$directory")"
  git clone "$url" "$directory" || die "Could not clone $url"
  ok "Cloned $url into $directory"
}

# Fast-forward a checkout. Local modifications are never touched.
update_git_checkout() {
  local directory="$1"
  local upstream=""

  [[ -d "$directory/.git" ]] || return 0

  if ! git -C "$directory" diff --quiet || ! git -C "$directory" diff --cached --quiet; then
    warn "$directory has local changes; skipping the update"
    return 0
  fi

  upstream="$(git -C "$directory" rev-parse --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null || true)"
  if [[ -z "$upstream" ]]; then
    warn "$directory has no upstream branch; skipping the update"
    return 0
  fi

  git -C "$directory" pull --ff-only --quiet || warn "Could not update $directory"
}

# Ask the user to confirm. OMARCHY_POSTINSTALL_ASSUME_YES skips the question,
# for a run that cannot ask.
#
# A run with no terminal and no answer to fall back on fails instead of
# pretending the answer was no: a step that removes things has to say it did
# nothing, and the summary has to show it as a failure.
confirm() {
  local question="$1"
  local answer=""

  if [[ ${OMARCHY_POSTINSTALL_ASSUME_YES:-} == "1" ]]; then
    return 0
  fi

  if [[ ! -t 0 || ! -t 1 ]]; then
    die "Cannot ask '$question' without a terminal; set OMARCHY_POSTINSTALL_ASSUME_YES=1 to answer yes."
  fi

  if has_cmd gum; then
    gum confirm --affirmative "Yes" --negative "No" "$question"
    return
  fi

  read -r -p "$question [y/N] " answer
  [[ $answer == [yY] || $answer == [yY][eE][sS] ]]
}

# Add or replace a managed block in a file. The block is delimited by markers
# that carry a name, so it can be updated without touching anything else in the
# file, and it can be removed by deleting the block.
#
# The name is what keeps two steps that write to the same file from erasing
# each other's block, so every step passes its own.
write_managed_block() {
  local file="$1"
  local content="$2"
  local name="${3:-omarchy-postinstall}"
  local begin="# >>> $name >>>"
  local end="# <<< $name <<<"
  local temporary

  mkdir -p -- "$(dirname -- "$file")"
  [[ -f "$file" ]] || touch -- "$file"

  temporary="$(mktemp)"

  # Drop the previous block and the blank lines it left behind.
  sed "\|^$begin\$|,\|^$end\$|d" "$file" |
    awk '{ lines[NR] = $0 } END { last = NR; while (last > 0 && lines[last] == "") last--; for (i = 1; i <= last; i++) print lines[i] }' \
      >"$temporary"

  printf '\n%s\n%s\n%s\n' "$begin" "$content" "$end" >>"$temporary"

  # Writing through the original file keeps its permissions and ownership.
  cat "$temporary" >"$file"
  rm -f -- "$temporary"
}

# Remove a managed block from a file. A file that does not hold the block is
# left alone, so this is safe to call on every run: it is how a step drops the
# block an older version of itself wrote under another name.
remove_managed_block() {
  local file="$1"
  local name="${2:-omarchy-postinstall}"
  local begin="# >>> $name >>>"
  local end="# <<< $name <<<"
  local temporary

  [[ -f "$file" ]] || return 0
  grep -qxF -- "$begin" "$file" || return 0

  temporary="$(mktemp)"

  sed "\|^$begin\$|,\|^$end\$|d" "$file" |
    awk '{ lines[NR] = $0 } END { last = NR; while (last > 0 && lines[last] == "") last--; for (i = 1; i <= last; i++) print lines[i] }' \
      >"$temporary"

  cat "$temporary" >"$file"
  rm -f -- "$temporary"

  ok "Removed the '$name' block from $file"
}

# Install a file of this repository as a real copy instead of a link.
#
# A link into the home directory can only be read once the home directory is
# mounted, which is not the case when the system reads a unit at boot: the unit
# is then skipped for the whole session, silently. A copy under /etc or
# /usr/local depends on nothing.
#
# The third argument is the mode and the fourth says that the destination needs
# root. A destination that holds something else is backed up first, and a
# destination that already holds this exact file is left alone.
install_managed_file() {
  local source="$1"
  local destination="$2"
  local mode="${3:-0644}"
  local privileged="${4:-false}"

  [[ -f "$source" ]] || die "Cannot install a missing file: $source"

  if [[ -f "$destination" && ! -L "$destination" ]] && cmp -s -- "$source" "$destination"; then
    ok "$destination is already up to date"
    return 0
  fi

  if [[ "$privileged" == true ]]; then
    sudo_run mkdir -p -- "$(dirname -- "$destination")"
    backup_path "$destination" true
    sudo_run install -m "$mode" -- "$source" "$destination" ||
      die "Could not install $destination"
  else
    mkdir -p -- "$(dirname -- "$destination")"
    backup_path "$destination"
    install -m "$mode" -- "$source" "$destination" ||
      die "Could not install $destination"
  fi

  ok "Installed $destination"
}

# The desktop entry id of an installed application by name.
desktop_id_for() {
  local pattern="$1"
  local file name

  for file in /usr/share/applications/*.desktop \
    "${XDG_DATA_HOME:-$HOME/.local/share}"/applications/*.desktop; do
    [[ -e "$file" ]] || continue
    name="$(basename -- "$file" .desktop)"
    [[ "$name" == *"$pattern"* ]] || continue
    printf '%s\n' "$name"
    return 0
  done

  return 1
}

# Start a desktop application the way Omarchy does: through uwsm-app, detached
# from the terminal, so the installer never waits for the app to close.
launch_app() {
  local desktop_id="$1"

  if ! has_cmd uwsm-app || ! has_cmd gtk-launch; then
    warn "Cannot launch $desktop_id: uwsm-app or gtk-launch is missing"
    return 0
  fi

  if has_cmd setsid; then
    setsid uwsm-app -- gtk-launch "$desktop_id" >/dev/null 2>&1 &
  else
    uwsm-app -- gtk-launch "$desktop_id" >/dev/null 2>&1 &
  fi
  ok "Launched $desktop_id"
}

# True when a graphical session is available to launch applications.
has_graphical_session() {
  [[ -n ${WAYLAND_DISPLAY:-} || -n ${DISPLAY:-} ]]
}
