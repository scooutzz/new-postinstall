# new-postinstall

A personal postinstall for [Omarchy](https://omarchy.org/), written with the
conventions Omarchy itself uses.

The idea is simple: every step is an independent script, it runs once and it
can run again without breaking anything. Nothing is deleted without a backup
first, and everything that depends on Omarchy goes through the `omarchy` CLI
instead of raw `pacman`/`systemctl` calls.

## Requirements

- Omarchy installed, with `omarchy` on the `PATH`.
- Run it as your normal user. The steps ask for the `sudo` password when they
  need a privilege; do not run the whole script with `sudo`.

## Usage

```bash
cd ~/new-postinstall
./install.sh
```

The script runs every step in order, keeps going after a failure and closes
with a summary of what passed and what failed.

```bash
./install.sh --list              # list the steps
./install.sh --only neovim       # run a single step
./install.sh --only neovim,browser
./install.sh --skip tailscale    # skip a step
./install.sh --fail-fast         # stop at the first failure
```

Every step also runs on its own:

```bash
bash steps/50-tailscale.sh
```

A step that has to ask a question needs a terminal. In a run that has none,
set `OMARCHY_POSTINSTALL_ASSUME_YES=1` to answer yes; without it the step fails
instead of quietly doing nothing.

## Steps

| Step | What it does |
| --- | --- |
| `remove-preinstalls` | Turns off the preinstalled keybindings and removes the applications that are not used |
| `neovim` | Installs Neovim and the config from `github.com/scooutzz/nvim` |
| `install-apps` | Installs the applications that replace the preinstalls |
| `browser` | Installs the browsers and makes one of them the default |
| `shell` | Installs ble.sh, the line editor of bash |
| `bitwarden` | Installs Bitwarden (the app) and the CLI through mise |
| `virt-manager` | Installs virt-manager with QEMU/KVM and opens the media to the VMs |
| `ente-auth` | Installs Ente Auth, the TOTP authenticator |
| `plugins` | Installs the Omarchy shell plugins from their git repositories |
| `tailscale` | Installs the Tailscale service, its preferences and the bar widget |
| `mongodb` | Installs MongoDB Compass and generates a launcher adapted to the machine |
| `tmux` | Installs tmux and applies the configuration of this repository |
| `fzf` | Paints every fzf with the colors of the Omarchy theme |
| `hyprland` | Installs the Hyprland config and reloads it |
| `omarchy-menu` | Installs the extensions of the Omarchy menu that live in this repository |

The number in the name of a script is its position in the run order.

### Preinstalled bindings and the applications that are not used

The point of the `remove-preinstalls` step is the keybindings. Omarchy binds a
key to every application and web app it preinstalls, and the step writes the
marker that turns all of them off at once. The applications themselves are not
touched: only the ones that are not on the keep list go away.

| Kept | Removed |
| --- | --- |
| `aether`, `cliamp`, `monologue`, `omacalc`, `omacut`, `omawrite`, Discord, WhatsApp | the other preinstalled packages and web apps |

A web app is removed only when Omarchy ships a launcher of the same name in
`$OMARCHY_PATH/applications`, which is where it keeps the templates of the ones
it preinstalls. Anything else in `~/.local/share/applications` was installed by
hand, or by another step of this postinstall, and stays where it is. The package
list mirrors `omarchy remove preinstalls`. A web app that is pinned in the dock
is reported before it is removed, because the pin would be left pointing at a
launcher that is gone.

Since the bindings go off with the marker, the ones that are still wanted are
added by hand in `config/hypr/bindings.lua`: the calculator on
`SUPER + SHIFT + Q` and on `XF86Calculator`, Omawrite, the music TUI, WhatsApp
and tmux on `SUPER + ALT + RETURN`.

The `install-apps` step makes sure the kept applications are there: the WhatsApp
and Discord web apps, the Omarchy applications, Flea as the file manager and the
ArtCraft launcher from the AUR. On a machine that already has them it changes
nothing.

**Flea writes into `config/hypr/bindings.lua`.** `flea --default` adds its own
block to the Hyprland bindings, and that file is a link to the repository, so
running the step edits the file in git. That is intended: the repository is the
single copy.

### Neovim

The configuration lives in its own git checkout under
`~/.local/share/omarchy-postinstall/neovim`, and `~/.config/nvim` becomes a
symlink to it. That keeps the git history and allows an update with:

```bash
git -C ~/.local/share/omarchy-postinstall/neovim pull
```

A `~/.config/nvim` that already is a checkout of the same repository is moved
to the new place instead of being cloned again, so nothing is lost.

### Browsers

The `browser` step starts by asking which browser should be the default, and
only then installs every browser in its `BROWSERS` list:

```
Which browser should be the default?
> Brave Origin
  Helium
```

The browser that is already the default comes selected, so pressing Enter
changes nothing. Taking a browser out of `BROWSERS` only stops the step from
installing it; it never removes a browser that is already there.

A run that cannot ask — no terminal, or `OMARCHY_POSTINSTALL_ASSUME_YES=1` —
leaves the default alone when it is one of the installed browsers. An answer can
also be given up front, which asks nothing:

```bash
OMARCHY_POSTINSTALL_BROWSER=helium ./install.sh --only browser
```

**Brave Origin** goes through `omarchy install browser brave-origin`, which
does the whole setup.

**Helium** is not one of the browsers Omarchy knows, so the step does the same
setup itself. Helium is a Chromium fork, and it ends up with exactly what an
Omarchy Chromium browser has:

| What | How |
| --- | --- |
| The three bundled extensions | `--load-extension` in `~/.config/helium-browser-flags.conf`, the same flags file Omarchy gives Chromium, copied from `$OMARCHY_PATH/config/chromium-flags.conf` |
| The native messaging hosts | `com.omarchy.copy_url` and `com.omarchy.ytdlp` written into `~/.config/net.imput.helium/NativeMessagingHosts/`, from the templates Omarchy ships |
| The managed policies | Helium reads the **Chromium** policy directory, so it inherits `omarchy.json`, the recommended policy and the low-memory policy that Chromium already has |
| The theme color | `omarchy-theme-set-browser` writes `color.json` into that same directory, so the browser follows the theme like every other one |
| The system title bar | the profile is seeded with `custom_chrome_frame: false`, so a floating window gets the Omarchy titlebar |

The policy directory is not assumed: Chromium embeds the path it was built with
in the binary, and the step reads it from there, falling back to
`/etc/chromium/policies` when it cannot. A machine without Chromium has no such
directory, so the step creates it and installs the default and recommended
policies.

#### A browser that is already installed and configured

A browser that already has everything is left alone. The step refreshes its
native messaging hosts — which live in the profile and drift when Omarchy
updates its templates, and need no privilege — and then makes it the default.
Nothing is installed, no password is asked for, and nothing the user changed is
undone. A browser that is missing any of it is set up from scratch.

"Configured" means the parts that need a package or a privilege are in place:
the browser is installed, its policy directory exists, its flags file loads the
bundled extensions and its profile has preferences. The theme is not part of it,
because Omarchy applies the theme color to every browser on every theme change.

Two details that are easy to get wrong:

- **The extension policy of Chrome must not be there.** Chrome force-installs
  the bundled extensions through `ExtensionSettings`, because it ignores
  `--load-extension`. Chromium refuses that switch while the policy is in
  force, so the policy in the directory Helium reads would both block the
  switch and install the extensions twice. The step warns when it finds it.
- **The flags file is the whole of the extension setup.** Helium has no
  `--load-extension` equivalent of its own, and the wrapper of the AUR package
  is what reads the flags file and passes them to the binary. A flags file that
  is already there is never replaced: only the extensions it does not load yet
  are added to its last `--load-extension` switch, so whatever the user put in
  it stays — and a file that already loads all three is left exactly as it is.

Helium is not the default until you ask for it, and the step never removes the
browser that was the default before.

### Bitwarden

The desktop app comes from the official repository (`omarchy pkg add bitwarden`)
and has no conflict at all.

The CLI is the problem: the `bitwarden-cli` package of Arch is a Node build and
depends on `nodejs-lts-jod`, which **conflicts with `nodejs`** — the package
`yt-dlp` requires. Installing the CLI through pacman would mean removing
`nodejs` (and `yt-dlp` with it), which makes no sense.

So the CLI is declared in the global mise configuration instead:

```bash
mise use -g npm:@bitwarden/cli
```

That puts `bw` on the `PATH` through the shims of mise and uses the Node you
already manage; the system `nodejs` stays untouched for `yt-dlp`. The step calls
`bw --version` once to make sure the CLI really answers.

> `omarchy mise install` is not used on purpose. It used to write a wrapper in
> `~/.local/bin`; today it only retires the wrapper an older Omarchy release
> left behind and installs nothing, so a step that calls it installs no CLI on
> a new machine.

### virt-manager

The virtual machine manager with hardware acceleration. The step installs the
whole stack and solves the three problems that show up when it is installed on
its own.

**QEMU itself.** `virt-manager` does not bring the emulator: without
`qemu-desktop` libvirt cannot probe the capabilities of the host and **every**
connection to `qemu:///system` dies with `Timeout was reached`. With the
emulator present the machine runs with `-accel kvm` for real, not in emulation.

**The daemons.** libvirt 12 takes the drivers out of the monolithic daemons and
spreads them over separate ones (`virtqemud`, `virtnetworkd`, `virtstoraged`,
...). Without `virtstoraged` running the storage pool simply does not exist:
`virsh pool-list` comes back empty and no `virsh` finds the disk image. The step
enables the socket of every one of them, so they come up on the first
connection.

**The pool and the network.** The `default` pool points at
`/var/lib/libvirt/images` and the `default` network is NAT with `dnsmasq` doing
the DHCP — without `dnsmasq` installed the network does not come up. Both get
autostart.

The UEFI firmware (`edk2-ovmf`) and the emulated TPM (`swtpm`, which Windows 11
requires) are installed too. virt-manager ends up pointing at `qemu:///system`
with **UEFI** as the firmware of new machines.

> **About `pc-q35`.** QEMU 11 removed the generic aliases `pc` and `pc-q35`:
> asking for `-machine pc-q35` returns `unsupported machine type`. Use `q35` or
> `pc-i440fx-11.1`. libvirt picks the canonical machine on its own when the VM
> is created, so the wizard is not affected.

#### The firewall

The machines reach the host over the bridge: they ask it for an address (DHCP),
for the names they look up (the DNS of the network), and they send everything
else through it to the internet. A firewall that drops what it does not know
takes all three away, and a machine with no address looks exactly like a machine
with no network — which is what happens with ufw, whose policies drop by default.

So the step opens exactly three things on the bridge, and nothing else:

```bash
ufw allow in on virbr0 proto udp from any to any port 67   # the address
ufw allow in on virbr0 proto udp from any to any port 53   # the names
ufw route allow in on virbr0                               # the way out
```

The DHCP request arrives before the machine has an address, so that rule cannot
be restricted to the network of the bridge. DNS over TCP is left out on purpose:
with EDNS0 the answers fit in UDP. The step reads the bridge name from the
network libvirt has, so a network that was defined with another bridge gets its
own rules, and it does nothing when ufw is not installed or not active. ufw
skips a rule it already holds, so the step can run again.

#### The media and the permission to read it

This is the problem that shows up the most: **the ISO of the stick answers
"Permission denied"** in the wizard.

The cause is the owner of the directory. `udisks2` mounts the volumes under
`/run/media/<user>` and locks that directory to the owner of the session — mode
`0750`, with an ACL for that user only. The QEMU process runs as
`libvirt-qemu`, which does not get through that door. The same happens with the
home directory, which is `0700`, so an ISO in `~/Downloads` fails the same way.
And a `chmod` does not help: the directory is recreated on every mount.

The step solves it with a **traverse ACL** (`--x`) for the QEMU user:

- the QEMU process **opens** a file whose path it knows;
- it does **not list** the directories of the user.

The grant is a **default** ACL on `/run/media`, so the directory `udisks2`
creates for the session inherits it. Since `/run` is a tmpfs, the
`libvirt-media-access` service runs on every boot to apply it again. It lives in
`config/libvirt/` and is installed as a copy in `/usr/local/lib/`.

Two details that cost dearly:

- The `mask` of an ACL is a **ceiling** for the named entries. If it drops to
  `--x`, the owner of the directory loses the listing — and `setfacl`
  recalculates the mask on its own when the directory does not have one yet.
  The helper reads the previous mask and puts it back, so the `chmod` of
  `udisks2` and the grant of QEMU keep living together.
- The unit and the helper are **copies, not links**. The system reads a unit at
  boot, before the home directory is mounted, so a link into this repository
  would leave the unit unreadable and skipped for the whole session, with no
  error anywhere. The helper also creates `/run/media` when it is not there
  yet, because the default ACL has to exist before the first mount point
  inherits from it. Since they are copies, editing them in the repository only
  reaches the system on the next run of the step.

### Ente Auth

The TOTP authenticator comes from the AUR, in `ente-auth-bin`, a package
maintained by the Ente team itself that extracts the official upstream `.deb`.
It brings the dependencies the app needs (libsecret for the keyring, the polkit
action for the system dialogs) and installs the launcher, which shows up in the
application menu as "Ente Auth".

The step also registers the handler of the `enteauth://` scheme, which is what
allows importing a code straight from another application.

The bar widget that shows the codes is a plugin of its own and is installed by
the `plugins` step.

### Omarchy shell plugins

The `plugins` step installs the shell plugins that live in their own git
repositories. A plugin runs as code inside the shell process, so only
repositories that are trusted are listed in the step.

| Plugin | Repository | What it needs |
| --- | --- | --- |
| `artmins96.l2tp` | `github.com/artmin96/omarchy-l2tp-vpn` | `networkmanager-vpn-plugin-l2tp` and `strongswan-ikev1` (AUR) |
| `io.github.scooutzz.ente-auth` | `github.com/scooutzz/omarchy-ente-auth` | `ente` and `ente-client` in `~/.local/bin` |

An installed plugin is updated with `omarchy plugin update`, and a new one is
added with `omarchy plugin add --enable --yes`; adding a plugin that is already
there fails, so the two paths are told apart before anything is attempted. Both
widgets ask for the right-hand section of the bar in their manifest, and the
step makes sure they end up enabled.

The L2TP widget drives NetworkManager, which needs a strongSwan built with
IKEv1: the stock package is built without it and a connection fails with
`IKE version 1 not supported`.

The Ente Auth widget reads the vault with a client of its own and signs in with
the official Ente CLI. Both are installed by the installer that comes with the
plugin, which checks the digests published with each release and needs no root.
Signing in needs a password and a second factor, so the step never does it: the
panel offers it on the first run.

### Tailscale

The step enables the service and applies the preferences (`--accept-routes` and
the operator of the account). Logging in needs a browser, so it is never
forced: when the machine is not authenticated yet, the script says so and prints
the command that finishes it:

```bash
sudo tailscale up
```

### Shell (bash)

The shell stays the **default bash of Omarchy**, with no fork: the stock
`~/.bashrc`, with the starship prompt, zoxide, mise and fzf. The postinstall only
appends a managed block at the end of it.

What goes in is **ble.sh**, a line editor written in bash. It exists for a
technical reason: **readline cannot color the line being typed** — the invisible
markers of readline (`\001`/`\002`) come out literally in the buffer. Syntax
highlighting in bash therefore requires a different line editor.

On top of ble.sh run the two ports of the zsh plugins, which live in this
repository:

| File | What it is |
| --- | --- |
| `config/bash/init.sh` | what ble.sh loads: the two ports, fzf, the `C-f` of the sessionizer and the diagnostics of ble.sh turned off |
| `config/bash/zsh-syntax-highlighting.bash` | the syntax highlighting of `zsh-syntax-highlighting`, ported to ble.sh |
| `config/bash/zsh-autosuggestions.bash` | the suggestion of `zsh-autosuggestions`, with the same grey and the same keys |
| `config/bash/README.md` | the documentation of the port |

**`C-f`** opens the **sessionizer**, the same key that opens it inside tmux and
in Neovim: outside tmux the shell runs it (and the sessionizer creates the
session and attaches to it), inside tmux tmux opens it in a popup. As in zsh,
the key belongs to the sessionizer: the history suggestion is still accepted
with the right arrow, with the end of the line, or word by word with `M-f`.

The `shell` step downloads ble.sh (with the version and the sha256 pinned),
downloads its contrib — where the fzf integration comes from — and links every
file of `config/bash/` into `~/.config/blesh/`. Running the postinstall leaves
the shell exactly as it is now.

The block it writes in `~/.bashrc` is named, so the block the `fzf` step writes
in the same file does not erase it.

### tmux

The configuration lives in the repository, in `config/tmux/tmux.conf`, and
`~/.config/tmux/tmux.conf` is a link to it. To change the binds or the theme,
edit the file of the repository and reload:

```bash
omarchy restart tmux      # or prefix + q inside tmux
```

**About the theme.** The colors of the status bar and of the borders follow the
theme of the terminal because the config uses `terminal-overrides ",*:RGB"` —
tmux reads the palette of the terminal, which Omarchy swaps with the theme. But
`omarchy-theme-set-tmux` overwrites three options at runtime whenever the theme
changes: `window-style`, `window-active-style` and `cursor-colour`. If you
change them in the config, Omarchy wins on the next theme change (and only
while a tmux server is running).

**Careful with `omarchy refresh tmux`.** It copies the Omarchy default over the
file, and since the destination is a link, the copy goes through the link and
replaces the file of the repository. The `.bak` of Omarchy itself keeps your
version, but the simplest is to restore from git:

```bash
git -C ~/new-postinstall checkout config/tmux/tmux.conf
```

**Plugins.** The step reads the `@plugin` declarations of the config and
installs what is there with TPM, the plugin manager of tmux itself:

```tmux
set -g @plugin 'tmux-plugins/tpm'
set -g @plugin 'christoomey/vim-tmux-navigator'
```

TPM goes to `~/.tmux/plugins/tpm` and the plugins to `~/.config/tmux/plugins/`.
Inside tmux, `prefix + I` installs what is declared, `prefix + U` updates and
`prefix + M-u` cleans what is no longer declared. After changing the
declarations, run `./install.sh --only tmux` again.

The `vim-tmux-navigator` swaps the `C-h/j/k/l` binds for versions that hand the
key to Neovim when the pane runs vim/nvim, and move the pane when it does not.
The Neovim side (the `christoomey/vim-tmux-navigator` plugin in lazy.nvim) was
already in your nvim config, so the navigation between the two works from both
sides.

**Sessionizer.** The `tmux-sessionizer` — the one your `<C-f>` keymap in Neovim
calls — is a script, not a tmux configuration, so it goes to the `PATH` in
`~/.local/bin/tmux-sessionizer`. Its original repository was taken off GitHub
and the forks that are left only have the Rust version, so the script is
vendored in `config/tmux-sessionizer/tmux-sessionizer`. Its options live in
`config/tmux-sessionizer/tmux-sessionizer.conf`, which is linked to
`~/.config/tmux-sessionizer/tmux-sessionizer.conf`:

```bash
TS_SEARCH_PATHS=(~/ ~/.config)
TS_SESSION_COMMANDS=(nvim .)
```

Inside tmux, `C-f` opens it in a floating popup:

```tmux
bind -N "Open the tmux sessionizer" -n C-f run-shell "$HOME/.local/bin/tmux-sessionizer-popup"
```

The bind is in the root table (`-n`), so tmux intercepts the key **before** it
reaches Neovim — the popup opens over the editor, and that is why the `<C-f>`
keymap of nvim no longer fires inside tmux.

The popup itself is opened by `config/tmux-sessionizer/tmux-sessionizer-popup`,
which resolves the theme colors at the moment it opens (with
`omarchy-theme-color`) and passes them to fzf through `FZF_DEFAULT_OPTS`.
Without that, fzf paints the list with its own dark grey (`#1c1c1c`) and its
default blue highlight (`#87afd7`), which do not match the terminal. With the
Tokyo Night theme, for example, the list uses the background `#1a1b26`, the
highlight `#7aa2f7` and the selection `#292e42` of the theme itself — and the
border of the popup uses the accent.

### fzf

fzf has its color scheme **hardcoded in its own source**: dark grey background
(`#1c1c1c`) and blue highlight (`#87afd7`), which have nothing to do with the
terminal. The `fzf` step resolves the theme colors and exports
`FZF_DEFAULT_OPTS` for the whole system, so any fzf — in the shell, in tmux,
inside another program — comes out looking like the theme.

The colors come from the semantic keys of the theme (`background`, `foreground`,
`accent`, `selection`, `muted`, `bright_foreground`), with a fallback chain
through **another palette key** — `accent` → `blue` → `cyan`, for example. A
color the theme does not define never becomes a fixed hex: it comes from another
key of the same theme. And what cannot be resolved at all is left out of the
options, so fzf keeps its own default for that element.

It works with any theme, light or dark:

| Theme | background | text | highlight |
| --- | --- | --- | --- |
| Tokyo Night | `#1a1b26` | `#a9b1d6` | `#7aa2f7` |
| Catppuccin | `#1e1e2e` | `#cdd6f4` | `#89b4fa` |
| Nord | `#2e3440` | `#d8dee9` | `#81a1c1` |
| Catppuccin Latte | `#eff1f5` | `#4c4f69` | `#1e66f5` |
| White | `#ffffff` | `#000000` | `#6e6e6e` |

The variable is published in three places, all of them Omarchy's:

| File | Who reads it |
| --- | --- |
| `~/.config/uwsm/env.d/90-omarchy-postinstall` | the uwsm session (terminals and apps) |
| `~/.config/environment.d/omarchy-postinstall.conf` | the systemd --user environment |
| `~/.bashrc` (managed block) | the interactive shells |

The block in `~/.bashrc` is delimited by markers that carry the name of the
step, so it can run as many times as you like without duplicating anything, and
it leaves the file alone except for its own block. After running the step, new
programs already come out with the variable; for the shell that is open, an
`exec bash` or a new terminal is enough.

### Hyprland

Omarchy loads the user config from `~/.config/hypr`, one file per topic,
**after** its defaults:

```lua
require("default.hypr.omarchy")   -- the Omarchy defaults
require("hypr.bindings")           -- your overrides, last
require("hypr.input")
```

So the split into several files is not a preference: it is what the framework
uses. A single file would mean editing `hyprland.lua` — which
`omarchy refresh hyprland` also overwrites — and you would lose the structure on
every refresh.

The `hyprland` step manages only what you customized. Today that is three files,
`bindings.lua`, `input.lua` and `looknfeel.lua`, which live in `config/hypr/` in
the repository and are linked into `~/.config/hypr/`. The other two
(`monitors.lua`, `autostart.lua`) stay the Omarchy default, seeded, and update
with `omarchy refresh hyprland`.

| Situation | What the step does |
| --- | --- |
| The repository has the file | links `~/.config/hypr/<file>` to it |
| The local file differs from the Omarchy default | **adopts** it: copies it into the repository and links it |
| The local file is the Omarchy default | leaves it alone |

So if you edit a file that is not managed yet, the next `./install.sh` adopts
your version into the repository. Nothing is lost.

Editing `~/.config/hypr/bindings.lua` **edits the file of the repository** — it
is the same inode. There is no copy drifting apart: what you type is what ends up
in git.

Before applying, the step runs `luac -p` on the file: if the Lua syntax is
broken, it **does not install** it and reports the error, instead of leaving you
with a broken Hyprland. Then it reloads with `omarchy restart hyprctl` and checks
with `hyprctl configerrors`.

**Careful with `omarchy refresh hyprland`.** It overwrites the 7 files of
`~/.config/hypr` with `cp -f`, and since the destination is a link, the copy goes
through the link and replaces the file of the repository. The `.bak` of Omarchy
itself keeps your version, but the simplest is to restore from git:

```bash
git -C ~/new-postinstall checkout config/hypr/
```

### Omarchy menu extensions

The menu of the shell is a JSONC file. The package ships the default one, and
`~/.config/omarchy/extensions/omarchy-menu.jsonc` holds what was added to it.
The repository holds that file, so the rows added here survive a reinstall of
the package.

The step links it into place, and links the command behind the row into
`~/.local/bin`, which is in the PATH of the login shell the menu runs its
actions and its checks with.

**Software Cursors.** The mouse pointer is drawn by the graphics card itself
when it supports a hardware cursor, and by the computer when it does not. Some
cards draw the pointer wrong, and the pointer is the one thing that has to be
right, so it can also be drawn in software, always. The row is under
**Trigger > Toggle**, and it marks itself with a ✓ when it is on.

The setting is kept in
`~/.local/state/omarchy/toggles/hypr/no-hardware-cursors.lua`, which is where
Hyprland looks for the permanent flags: it loads the file on every start, so
the setting survives a reload and a reboot. The toggle applies it to the
running session right away, without waiting for the next reload:

```bash
omarchy-toggle-no-hardware-cursors          # alterna
omarchy-toggle-no-hardware-cursors on       # liga
omarchy-toggle-no-hardware-cursors off      # desliga
omarchy-toggle-no-hardware-cursors --status # imprime on ou off
```

`cursor:no_hardware_cursors` is an integer: `0` keeps the hardware cursor, `1`
asks for the software one, and `2` leaves the choice to Hyprland. The toggle
turns `1` on and hands the choice back when it is off, which is what Hyprland
does by default.

The command stands on its own: it needs nothing from the repository to run,
only bash and `hyprctl`, so it keeps working when the repository is not
around.

### MongoDB Compass

The AUR package (`mongodb-compass-bin`) ships a launcher that does not work on
every hardware. The step generates its own launcher in
`~/.local/share/applications/mongodb-compass.desktop`, from the system file,
keeping everything and swapping only the `Exec` line. On a QXL virtual GPU
(remote access) it forces the X11 software renderer.

## Structure

```
new-postinstall/
├── install.sh          # entry point: arguments, order and summary
├── config/
│   ├── bash/
│   │   ├── init.sh                     # the ble.sh options and the binds
│   │   ├── zsh-autosuggestions.bash    # the suggestion, ported from zsh
│   │   ├── zsh-syntax-highlighting.bash# the highlighting, ported from zsh
│   │   └── README.md
│   ├── fzf/
│   │   └── fzf-theme.sh                # fzf colors from the theme
│   ├── hypr/
│   │   ├── bindings.lua                # your Hyprland customizations
│   │   ├── input.lua
│   │   └── looknfeel.lua
│   ├── libvirt/
│   │   ├── libvirt-media-access        # opens the media to the QEMU process
│   │   └── libvirt-media-access.service# the unit that runs it on boot
│   ├── omarchy/
│   │   ├── omarchy-menu.jsonc                 # the rows added to the menu
│   │   └── omarchy-toggle-no-hardware-cursors # the software cursor toggle
│   ├── tmux/
│   │   └── tmux.conf                   # the tmux config (versioned)
│   └── tmux-sessionizer/
│       ├── tmux-sessionizer            # the sessionizer script
│       ├── tmux-sessionizer-popup      # the popup, with the theme colors
│       └── tmux-sessionizer.conf       # the sessionizer options
├── lib/
│   ├── common.sh       # helpers (log, backup, symlink, git, packages)
│   └── steps.sh        # the step registry and the runner
├── steps/
│   ├── 05-remove-preinstalls.sh
│   ├── 10-neovim.sh
│   ├── 15-install-apps.sh
│   ├── 20-browser.sh
│   ├── 25-shell.sh
│   ├── 30-bitwarden.sh
│   ├── 35-virt-manager.sh
│   ├── 40-ente-auth.sh
│   ├── 45-omarchy-plugins.sh
│   ├── 50-tailscale.sh
│   ├── 60-mongodb-compass.sh
│   ├── 70-tmux.sh
│   ├── 80-fzf-theme.sh
│   ├── 90-hyprland.sh
│   └── 95-omarchy-menu.sh
└── tests/
    ├── browser-check.sh        # the browser step, against stubbed commands
    ├── shell-check.sh          # the shell opens, with no error and no background color
    ├── software-cursors-check.sh # the software cursor toggle, against a stubbed hyprctl
    └── virt-firewall-check.sh  # the firewall openings of the virt-manager step
```

The number in the name of a script defines the order it runs in. To add a step:
create the script in `steps/`, register it in `lib/steps.sh` (`STEP_ORDER`,
`STEP_SCRIPT` and `STEP_TITLE`) and that is it.

## What this postinstall does not do

Some things belong to Omarchy itself, and duplicating them here would only
mean two places to keep in sync:

| What | The command that does it |
| --- | --- |
| Git identity and the GitHub sign-in | `omarchy setup git --name <name> --email <email>` |
| The OpenSSH server, the firewall and the authorized keys | `omarchy setup security sshd --gh-keys <github-user>` |
| The bar layout, the dock and the widget placement | `omarchy bar ...` |
| The default agent and the dictation engine | `omarchy default agent ...`, `omarchy install dictation ...` |

## Design decisions

- **Everything through the Omarchy CLI.** `omarchy pkg add`,
  `omarchy install browser`, `omarchy default ...`, `omarchy plugin add`. The
  scripts of Omarchy do the same and also take care of the browser policy, the
  theme integration and `sudo` on the inside.
- **Idempotency.** Running twice changes nothing: packages that are already
  installed are skipped, correct links are kept and existing checkouts are
  updated with `git pull --ff-only` (and never over local changes).
- **Nothing is destroyed.** Files that were about to be replaced are renamed to
  `name.bak.YYYYmmdd-HHMMSS` first. The `rm -rf` of `~/.config/nvim` of the old
  version is gone: what exists is moved, never deleted.
- **A system file is a copy, not a link.** Anything the system reads on its own
  — a systemd unit, a helper it calls — is installed as a real file, so it does
  not depend on this repository or on the home directory being mounted.
- **Named blocks.** Two steps that write to the same file each own a block with
  their own name, so one can never erase the other.
- **Isolated failure.** A step that fails does not bring the others down; the
  final summary says exactly which one failed.
