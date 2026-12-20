# linux-dotfiles

Arch Linux desktop dotfiles: KDE Plasma 6.8 (Wayland) themed with
[VistaThemePlasma](https://github.com/aeroshell-desktop/vistathemeplasma), managed with
[GNU Stow](https://www.gnu.org/software/stow/).

The repo lives at `~/dotfiles`. `stow .` symlinks every file into `~` one by one
(`--no-folding`, see `.stowrc`), so directories in `~` stay real and only the
tracked files are links.

```
~/dotfiles
├── .zshrc, .zsh/, .gitconfig         shell + git
├── .AeroShell/                       VistaThemePlasma helper scripts + start orb
├── .config/                          Plasma/KWin/VTP configs and app configs
├── .local/share/                     .desktop overrides, KWin script, Dolphin toolbar
├── vtp/, vtp-repos/ (not stowed)     VistaThemePlasma source, pinned git submodules
├── assets/          (not stowed)     custom icons, applied by hand / referenced by path
├── system/          (not stowed)     files outside ~ and package lists
├── llm/             (not stowed)     `llm` local-model server manager, linked from /mnt/NVME/models
├── install.sh       (not stowed)     fetch the VTP source, stow, optional system install
└── .stowrc
```

---

## Restore on a fresh Arch install

### 1. Clone

```bash
git clone https://github.com/Haruno19/linux-dotfiles ~/dotfiles
```

The VistaThemePlasma source comes with it as git submodules (`vtp/`, `vtp-repos/`), pinned
to the version that was installed and working, and fetched from a private mirror
(`Haruno19/aeroshell-mirror`, so the `gh` login has to be set up first). `install.sh` fetches it in step 3, so a plain
clone is enough. The `surface` branch is the Surface laptop's version (`-b surface`).

### 2. Packages

```bash
sudo pacman -S --needed - < ~/dotfiles/system/packages/pacman.txt
```

Then install [yay](https://aur.archlinux.org/packages/yay) and the AUR packages
(`ttf-segoe-ui-variable` is the Segoe UI font the theme uses):

```bash
yay -S --needed - < ~/dotfiles/system/packages/aur.txt
```

The lists were made with `pacman -Qqen` / `pacman -Qqem`; refresh them before committing
after installing something.

### 3. Stow

```bash
cd ~/dotfiles && ./install.sh --system
```

On the first run `install.sh` fetches the pinned VTP source from the mirror
(`.AeroShell/vtp-setup.sh init`; the big main repo and libplasma are fetched shallow). Then it does a dry run of the stow
and stops if a real file is in the way (a fresh
Plasma login creates `kdeglobals`, `kwinrc`, `plasmarc` and friends). Delete or back
those up and run it again. `--system` also needs sudo for:

- `/etc/pacman.d/aeroshell-hold.conf` + its `Include` line in `/etc/pacman.conf`
  (holds the `plasma` and `qt6` groups, see below)
- `/etc/sddm.conf.d/kde_settings.conf` (Vista login theme, cursor, Segoe UI font) and the
  theme's `theme.conf.user` (clock, startup animation)
- `/etc/sddm.conf.d/10-wayland.conf` (login screen on KWin Wayland, see
  [Login screen on Wayland](#login-screen-on-wayland)) and a copy of
  `~/.config/kwinoutputconfig.json` for the login screen. On a fresh install that file
  only exists after the first Plasma login, so run
  `sudo sh ~/dotfiles/system/sddm-wayland-greeter.sh sync` once after it.

Without `--system` it only fetches and stows.

### 4. Build VistaThemePlasma

```bash
~/.AeroShell/update.sh --rebuild
```

This builds exactly the pinned version with every patch in `.AeroShell/patches` (takes a
while, asks for sudo), then runs `fix-libplasma.sh` so `libPlasma.so.8` points at the VTP
build. VTP's own README has more about the SDDM session ("VistaThemePlasma" in the session list).

### 5. After the build

- `gh auth login`: the token file `.config/gh/hosts.yml` is not tracked.
- Log out, pick the **VistaThemePlasma** session in SDDM, log in.

---

## VistaThemePlasma maintenance

All in `~/.AeroShell` (scripts tracked here; the source too, see below):

| Script | What it does |
| --- | --- |
| `update.sh` | `yay -Syu`, then if Plasma/Qt updates are held: lifts the hold for one upgrade and rebuilds the **VTP version you have now** against them (no new VTP code). New VTP commits are never installed on their own: they show up as a changelog in a yellow "VISTATHEMEPLASMA UPDATE AVAILABLE" box, and are only pulled and built if you type `update` (Enter keeps your version). A new Plasma minor version (e.g. 6.9) needs VTP's branch for it, so it asks the same way and otherwise keeps Plasma held. `--vtp` only checks VTP for updates; `--rebuild` rebuilds your current version. `AERO_JOBS=8` limits build jobs (default: all threads). Keeps a custom login-screen wallpaper, which VTP's install would otherwise reset. |
| `vtp-setup.sh` | Keeps the VTP source as submodules of this repo. `adopt` turns an existing clone into them (once per machine), `init` fetches them after a fresh clone (`install.sh` runs it), `record` commits the commits that are checked out (`update.sh` runs it after every successful build), `mirror` copies upstream and the pinned commits to the mirror (`update.sh` runs it after every VTP check, `record` after every pin). |
| `fix-libplasma.sh` | Points `libPlasma.so.8` back at the VTP build after `ldconfig` re-points it at the stock one (breaks the start menu). `update.sh` runs it after each rebuild. |
| `shutdown-dialog.sh` | Vista's "Shut Down Windows" dialog (`shutdown-dialog/ShutdownDialog.qml`): Switch user, Log off, Lock, Restart, Sleep, Hibernate, Shut down. The start menu's power button opens it (see the patches below). `--dry-run` only prints the choice. Its list opens as a real Kvantum menu (the KDE Qt Quick style would draw a flat, rounded one). A `kwinrulesrc` rule keeps it centered and on top. |
| `orb-fix.sh` | Puts the floating start orb back on the taskbar by hand (the KWin script below does it automatically). |
| `rollback.sh` | `snapshot` / `restore` of the Plasma look from before VTP. |
| `uninstall.sh` | Removes VTP, reinstalls stock `libplasma`, removes the hold and the extras. |

### VTP source, pinned

VTP is ten git repos: the main one (GitHub) and nine components (gitgud.io: libplasma,
aeroshell-workspace, aeroshell-kwin-components, smod, uac-polkit-agent, aeroshell-sddm-kcm,
icons, sounds, the WMP toolbar). All of them are submodules here:

```
~/dotfiles/vtp                  main repo           ~/.AeroShell/vistathemeplasma -> ../dotfiles/vtp
~/dotfiles/vtp-repos/<name>     components          ~/dotfiles/vtp/repos -> ../vtp-repos
```

VTP's own `install.sh` clones its components into `repos/` inside the main repo (gitignored
there), so they can't be submodules inside it; the `repos` link points it at `vtp-repos/`.
Each submodule stays on its branch (`branch =` in `.gitmodules`) with its upstream set, so
the changelog and `update` work. Build output, logs and the link are ignored
(`ignore = untracked`).

The commits recorded here are always a version that built and works with the patches:
`update.sh` only records after a successful build (a VTP update, a Plasma branch switch,
or a rebuild). It commits locally; push with `git -C ~/dotfiles push`. A pinned rebuild
runs VTP's `install.sh` with a `git` wrapper that skips its `git pull` and
`git checkout <branch>`, so it builds exactly what is checked out.

**The mirror.** All ten repos are copied into one private repo,
[`Haruno19/aeroshell-mirror`](https://github.com/Haruno19/aeroshell-mirror), with their
full history. Each one has its own prefix there, its folder name (`vtp`, `libplasma`,
`vistathemeplasma-icons`, ...):

```
refs/heads/<name>/<branch>       upstream's branches      e.g. vtp/Plasma/6.8
refs/tags/<name>/<tag>           upstream's tags
refs/tags/pins/<name>/<sha12>    every commit this repo ever pinned
```

`url =` in `.gitmodules` is the mirror and `upstream =` the original. In each submodule,
`origin` is upstream (what `update.sh` and VTP's `install.sh` fetch and pull from) and
`mirror` is the mirror, limited to that repo's prefix. `update.sh` copies every upstream
fetch to the mirror, and `record` pushes each new pin there. Nothing in the mirror is
ever lost: a branch that upstream rewrote is first saved as
`<name>/<branch>-before-<date>`, and the `pins/` tags keep every pinned commit reachable.
If upstream deletes a repo or rewrites its history, a fresh clone still gets the pinned
version.

`init` clones each submodule's own branch from the mirror, not the whole mirror (a plain
`git submodule update` would download all ten repos for each one), and then sets up the
two remotes. Don't run `git submodule sync`: it points `origin` at the mirror. Running
`init` again puts it back.

**On the Surface:** after pulling this, run `~/.AeroShell/vtp-setup.sh adopt` once if it
still has its old clone in `~/.AeroShell/vistathemeplasma`. It moves that clone in
(keeping exactly its commits, which may differ from the desktop's), then commits them
on the `surface` branch and pushes its pins to the mirror. If it was already adopted,
run `~/.AeroShell/vtp-setup.sh init` instead, which switches its remotes to the mirror
layout, then `~/.AeroShell/vtp-setup.sh mirror`.

The `yay()` function in `.zshrc` sends plain `yay` / `yay -Syu` through `update.sh --auto`.
`command yay -Syu` skips it. The pacman hold only lets Plasma/Qt update through `update.sh`,
because an upgrade without a rebuild breaks VTP's KWin effects and libplasma patches.

`.local/share/kwin/scripts/aeroshell-orb-fullscreen` (enabled in `kwinrc` `[Plugins]`)
hides the orb while a fullscreen window is active, and recreates it when it isn't flush
with the bottom of its screen. That happens when it gets dropped at the top-left corner
(VTP Wayland issue #5: after an unlock, or when the monitor sleeps and reconnects), or
when it sits too low after a plasmashell restart.

`.local/share/kwin/effects/aeroshell-orb-elevate` (enabled the same way) keeps the orb
above the panel while the Slide effect switches desktops. Slide draws the panel over
everything during the animation, and this effect gives the orb the same treatment.

`.AeroShell/patches/*.patch` are small changes to VTP's own source, and
`.AeroShell/patches/<component>/*.patch` to one of its components (`vtp-repos/<component>`).
`update.sh` applies them right before each build and reverts them afterwards, so
`git pull` stays clean. It reads them from `~/dotfiles` itself, so a new patch counts
even before the next `stow` links it into `~/.AeroShell/patches`. A
patch that no longer applies is skipped with a warning. To put one on the installed theme
without a rebuild: `cd /usr/share && sudo git apply ~/.AeroShell/patches/<name>.patch`
(the SDDM ones, `black-login-*.patch`: `cd /usr/share/sddm/themes/vista-theme-mod && sudo git apply -p4 ...`).
Current patches:

- `white-desktop-selection.patch`: draws the desktop's drag-selection box in white
  instead of Kvantum's blue highlight.
- `black-login-buttons.patch`: black glass for the login screen's arrow button and
  Switch User / Accessibility / Dismiss buttons, matching the black taskbar. The power
  button stays Vista red. It is a binary patch, applied with `git apply`.
- `black-ctrl-alt-del-buttons.patch`: the same black glass for the Ctrl+Alt+Del screen's
  Cancel and Accessibility buttons (`button.svg` in the shell and the authuiVista global
  theme, recolored to grayscale).
- `vistastart-shutdown-dialog.patch`: when the start menu's power button is set to shut
  down (`disableSleep=true`), it opens `~/.AeroShell/shutdown-dialog.sh` instead of
  shutting down at once. If the script is missing it falls back to Plasma's shutdown
  prompt. In sleep mode the button still sleeps, and the arrow menu's entries still act
  at once (as in Vista).
- `black-user-frame.patch`: black glass for the user picture's frame in the start menu
  (`user-frame.png`) and on the lock screen (`pfp/user.png`). The ring around the picture
  was blue-gray (cyan edges in the menu). Now it's dark, and the gloss over the picture is
  unchanged. The lock screen's frame is the same image as the login screen's, so it's
  the same file as `black-login-user-frame.patch` makes (with VTP's original shadow).
- `black-lock-screen-buttons.patch`: the black glass from the login and Ctrl+Alt+Del
  screens on the lock screen (Win+L) too: its arrow (`login-*.png`, the same images as
  the login screen's) and its Switch User / Accessibility buttons (`images/button.svg`,
  the same file as the shell's `svgs/button.svg`).
- `vistathemeplasma-icons/overview-small-add-icon.patch`: the Overview's "Add Virtual
  Desktop" button stretches its `list-add` icon over the whole tile, and the Vista
  theme's green cross only went up to 48 px, so it was blown up blurry and huge. It adds
  64 and 128 px sizes that are the same cross centred on a larger transparent canvas.
  Installed by hand with `cd /usr/share/icons && sudo git apply ...`.
- `uac-polkit-agent/black-uac-dialog.patch`: the UAC password dialog's header banner is
  black instead of Vista's navy-to-teal, and the frame around the user picture
  (`qml/res/frame.png`) is the same black frame as the login screen's. The yellow banner
  for unknown programs stays yellow (it's a warning). Its images are compiled into the
  agent, so it takes effect only after the agent is rebuilt and restarted
  (`systemctl --user restart plasma-polkit-agent`).
- `lock-screen-sound.patch`: the logon sound when you unlock. The lock screen reads the
  sound theme with `kreadconfig6 --file ~/.config/kdeglobals`, but the `~` isn't
  expanded (no shell), so it read nothing and played Ocean's 2 s login sound instead of
  Vista's. It also quit about 1.1 s after the password was accepted, which cut that sound
  off. Now it reads `--file kdeglobals`, and plays the sound with `pw-play` in a process
  of its own (`setsid -f`), which keeps playing after the lock screen quits. Played by
  the lock screen itself, the end of the sound (what the sound server still had
  buffered) died with it, even when it waited for the sound to finish.
- `black-login-user-frame.patch`: the same frame on the login screen
  (`Assets/user/normal.png`). Only the ring changes; the soft drop shadow around it is
  VTP's original. The small frames for the user list (several users only)
  are left as they are.
- `vistastart-avatar-first-open.patch`: the start menu's floating user picture is its own
  Notification-type window, and KWin's sliding-notifications effect animates its moves.
  On the first open of a session the menu has no size yet, and its position settles
  through a few wrong values (above the screen, then at y=0) in about 100 ms. The picture
  was shown at the first of these, so it slid in from the top-left corner. Now it's shown
  only once the menu has a real size and position, and it's centered on its fixed 64 px
  size (its window is 1 px wide until first shown). Showing it later made its window
  appear after the menu's, and it took focus from the menu, which then closed at once
  (it hides when it loses focus). A `kwinrulesrc` rule (`START_MENU_AVATAR_RULES`)
  stops that window from taking focus.
- `neutral-dialog-frame.patch`: the Vista-Black Plasma theme's dialog frame
  (`dialogs/background.svgz`, used by KRunner and other Plasma dialogs) had a cyan line
  on its right and bottom edges; it's light gray now, like the rest of the frame.
- `networkmanagement-scan-only-when-open.patch`: the network applet only scans for wifi
  while its popup is open.
- `sidebar-saved-order.patch`: the Windows Sidebar keeps the gadget order you drag it
  into. Upstream declares the order table as `{}`, which QML reads as an empty block
  (undefined), and loads it only after the first sort, so the saved order was ignored
  (and every start logged "Cannot read property ... of undefined").
- `sidebar-reshow-after-resume.patch`: the Windows Sidebar comes back after sleep. It's a
  layer-shell window on one output, and the monitor disconnects while the PC sleeps, so
  KWin closed it and nothing showed it again after unlocking. Now it's shown again
  whenever it ends up hidden while it should be open (not collapsed, not in edit mode),
  once there's a screen.
- `sidebar-toolbox-option.patch`: a setting in the Windows Sidebar's Properties, "Show
  the gadgets bar (+)", to show its **+ ◄ ►** bar always, only on mouse over, or never.
  Without the bar, gadgets are added from the sidebar's right-click menu or its tray
  icon (**Add Gadgets...**).
- `splash-no-early-fade.patch`: the login splash ("Welcome") stays up until the desktop
  is ready. VTP's splash fades to black on stage 5, which was written for VTP's own
  `aeroshell-splash`. Under Plasma's `ksplashqml`, stage 5 is `ksmserver` and arrives
  right after the splash appears, so it faded to black almost at once. `ksplashqml`
  quits by itself on stage 6 (`desktop`).

The login wallpaper lives in `/usr/share/sddm/themes/vista-theme-mod/background` (set it
in System Settings > Login Screen); it isn't tracked here.

### Sidebar gadgets

VTP's Windows Sidebar (docked on the right) holds ten gadgets of our own, in
`.AeroShell/gadgets` (plain QML, no build). The black glass ones share one look.

- **Calendar** (`io.github.haruno19.gadgets.calendar`): a paper page with two views, like
  the Windows 7 calendar gadget; it remembers the one that was open.
  - Month view: the arrows or the mouse wheel change the month, clicking the title goes
    back to the current one, and clicking a day opens it in the day view. Today is a
    black glass tile, and the week starts on Monday.
  - Day view: the weekday on a black glass bar, the date large, the month and year
    below. The arrows or the wheel change the day, clicking the bar goes back to today,
    and clicking the page opens that month.
- **Weather** (`io.github.haruno19.gadgets.weather`): a tile whose sky follows the weather
  and the time of day (blue for sun, grey for clouds, slate for rain, pale for snow,
  purple for storms, navy at night) with the Vista theme's weather icon, the
  temperature, the condition and the city, and the next three days below. Hovering the
  top shows feels-like, wind and humidity; clicking it folds the forecast away or back
  (remembered, with a small triangle under the icon). The city is set from its right-click menu
  (Set City..., "Naples" or "Naples, Italy"). `code/weather.py` asks Open-Meteo (no
  key) every 30 minutes and keeps the city's coordinates in `~/.cache/weather-gadget`.
- **Device Battery** (`io.github.haruno19.gadgets.devicebattery`): the battery of Bluetooth
  and other wireless devices (the Magic Trackpad, headphones...) on a black glass tile,
  with a Vista style meter (yellow at 30%, red at 15%). It reads the battery model of
  Plasma's own battery applet (`org.kde.plasma.private.battery`), which follows devices
  that disconnect and come back. It updates by itself and grows by one row per device.
- **System Monitor** (`io.github.haruno19.gadgets.sysmon`): CPU (and its temperature),
  RAM, GPU (and its temperature) and video memory, each with a meter (yellow from 75%,
  red from 90%). It reads Plasma's sensors (ksystemstats, as System Monitor does).
- **Network** (`io.github.haruno19.gadgets.network`): the connection (wifi name and a
  four-bar signal meter), download and upload speed with a one-minute graph (green
  download, orange upload), and the ping to the router and to the internet (1.1.1.1)
  with a light each: green under 60 ms, yellow under 150 ms, red above or no reply.
  Clicking the speeds row folds the graph away or back (remembered). Speeds and wifi
  come from Plasma's sensors; `code/ping.sh` pings both every 2 s.
- **Disks** (`io.github.haruno19.gadgets.disks`): every mounted disk (System for `/`,
  then NVME, SSD, and USB drives while plugged in) with its free space and a meter
  (yellow from 85% used, red from 95%). Clicking a disk opens it in Dolphin. It runs
  `lsblk` every 30 s and leaves out `/boot` and swap.
- **Gmail** (`io.github.haruno19.gadgets.gmail`): the newest mails in the inbox (at most
  5), subject over sender, unread ones in bold, and a status bar with the unread count
  and a refresh button. Clicking a mail opens it in Vista Mail (`vista-mail --open`, from
  ~/Code/GitHub/Vista-Mail) when that's installed. Otherwise it opens in Gmail in the
  default browser (Zen, which shows links from other apps in its small "Little Zen"
  window unless Space Routing sends them to a space). It's read-only: `code/unread.py` opens the inbox
  read-only over IMAP every 2 minutes and fetches only the headers, so nothing is
  marked as read. It signs in with an app password (myaccount.google.com > Security >
  App passwords; it needs 2-Step Verification) kept in
  `~/.config/gmail-gadget/credentials`, mode 600 and not in this repo: the address on
  the first line, the app password on the second
  (KWallet is off here, so there's no secret service to keep it in). It's the one app
  password for both: Vista Mail uses this file when it has no password of its own,
  and the gadget prefers Vista Mail's (`~/.config/vista-mail/password`) when there is one. To set it up:

  ```bash
  mkdir -p -m 700 ~/.config/gmail-gadget && (umask 077; read -r "a?Address: " && read -rs "p?App password: " && echo && printf '%s\n%s\n' "$a" "$p" > ~/.config/gmail-gadget/credentials)
  ```

- **GitHub** (`io.github.haruno19.gadgets.github`): pull requests waiting for your review,
  then your own open ones (at most 5), with a light for their checks (green passed, red
  failed, pulsing amber running, gray none) and a tag (review, draft, approved, changes).
  Clicking one opens it in the browser; a status bar has the counts and a refresh button.
  `code/prs.py` runs one `gh api graphql` query every 5 minutes, with `gh`'s own sign-in.
- **Local Models** (`io.github.haruno19.gadgets.llm`): the models enabled in
  `llm/gadget.conf` (`llm list --gadget`; one id per line, `#` hides one) with a status light per model: gray off, pulsing amber loading, green ready, pulsing
  blue generating ("on the LAN" in network mode). Hovering a model shows ▶ to load it
  (`llm serve`, which unloads the current one; right-click it to serve on the LAN) or ■
  to unload it (`llm stop`). Its `code/status.sh` reads the unit, the `llm` state file
  and the server's `/health`, `/slots` and (for Strata) `/status`.
- **Updates** (`io.github.haruno19.gadgets.updates`): pending updates from
  `checkupdates` (no root, its own copy of the sync db) and `yay -Qua`, 15 s after login
  and then hourly. Plasma/Qt packages that `update.sh` holds are listed as "held".
  **Install** opens Ghostty on `update.sh` (like `yay`, it asks before Plasma/Qt), and
  the gadget checks again when that window closes. Its script is `code/check.sh`.

They're installed by copying, not stowed: KPackage refuses package files that are
symlinks pointing outside the package. After a fresh install, or after editing one:

```bash
~/.AeroShell/gadgets/install.sh && systemctl --user restart plasma-plasmashell
```

The **+ ◄ ►** bar at the top of the sidebar can be hidden: sidebar **Properties** >
"Show the gadgets bar (+)": Always, On mouse over, or Never (set to Never here). That
option is `patches/sidebar-toolbox-option.patch`. Without the bar, gadgets are added from
the sidebar's right-click menu or its tray icon (**Add Gadgets...**).

The sidebar and its gadgets are saved in
`.config/plasma-io.gitgud.catpswin56.desktop-appletsrc`. To add one by hand: **Add
Gadgets...** in the sidebar's right-click menu, then drag the gadget from the widget list
onto the sidebar. Drag a gadget by its handle to reorder; the order is kept (with
`sidebar-saved-order.patch`).

## Login screen on Wayland

SDDM runs its login screen on KWin Wayland instead of Xorg
(`system/etc/sddm.conf.d/10-wayland.conf`). The Vista theme works the same on both.

**Why:** with the X11 login screen, the Plasma loading splash never showed. Logging in
went black screen, then monitor off, then desktop, and the startup sound got lost too
(the monitor's speakers are the default output, over DisplayPort). A `drm.debug` capture
showed the cause: when the login screen's Xorg exits, it deletes the framebuffer that is
still on screen, so the kernel switches the display off (`Disabling [CRTC] because [FB]
is removed`, then puts the monitor to sleep). Plasma's KWin then has to bring the
DisplayPort link up from scratch, and the monitor takes about 2 s to come back, which is
longer than the splash lasts. KWin exits with `drmModeCloseFB`, which leaves its last
frame on screen, so a KWin login screen hands over without a blackout.

Matching the refresh rate and colour depth alone did **not** fix it (the display was
being switched off, not just changed). They're still worth keeping equal on both sides,
so the handoff doesn't need a modeset either.

`system/sddm-wayland-greeter.sh` (run with sudo):

| Command | What it does |
| --- | --- |
| `on` | installs `10-wayland.conf` and runs `sync`. Reboot afterwards. `install.sh --system` runs it. |
| `sync` | copies `~/.config/kwinoutputconfig.json` (resolution, refresh rate, colour depth) to `/var/lib/sddm/.config/`, so the login screen uses the same display settings as Plasma, and writes your cursor theme and size (`~/.config/kcminputrc`) to the `sddm` user's `kcminputrc`. Run it after changing display settings or the cursor, or use "Apply Plasma Settings" in System Settings > Login Screen. |
| `off` | removes `10-wayland.conf` (back to the X11 login screen). Reboot afterwards. |

If the login screen ever fails to start: Ctrl+Alt+F2, log in on the text console, run
`sudo sh ~/dotfiles/system/sddm-wayland-greeter.sh off`, reboot.

Display settings on this machine (Acer VG270 V on DP-1, kept in
`~/.config/kwinoutputconfig.json`, not tracked): 1920×1080 at 143.85 Hz, the monitor's
preferred mode (165 Hz is its overclock mode), and max bpc 8. These were set while
tracking the bug down and kept because they look the same. Change them with
`kscreen-doctor output.DP-1.mode.<id>` / `output.DP-1.maxbpc.<n>`, then `sync`.

With the Wayland login screen the Plasma session starts on VT 2 (the login screen keeps
VT 1). That's normal. The startup sound still doesn't play; not looked into. The splash itself is fixed by `splash-no-early-fade.patch` (below).

The login screen's cursor (`vista-aero-drop`, the same as the desktop's `kcminputrc`) is set
in two places. The greeter's KWin reads `CursorTheme=` from
`system/etc/sddm.conf.d/kde_settings.conf` only together with `CursorSize=`; otherwise it
uses the `sddm` user's own `/var/lib/sddm/.config/kcminputrc`, which `sync` above writes.
(A stale one there named an uninstalled theme, so the login screen fell back to Breeze's
black cursor.) The size is 32 everywhere (`cursorSize=` in `.config/kcminputrc`): the theme
only has 32 and 48 px images, and KWin draws the desktop's at 32. The theme must be installed system-wide in `/usr/share/icons`, since the login
screen runs as the `sddm` user. If it isn't, KWin logs `Failed to load cursor theme` (see
`journalctl -b | grep "cursor theme"`). SDDM reads its config only when it starts, so a
change here shows up after a reboot.

## Touchpad gestures (InputActions)

KWin's own touchpad gestures are fixed, so they're remapped with
[InputActions](https://wiki.inputactions.org) (`inputactions-kwin`, a KWin plugin from
the AUR, enabled as `kwin_gesturesEnabled` in `kwinrc`). Its config is
`.config/inputactions/config.yaml`:

- 3 fingers up or down: Overview (KWin's default is switching desktop vertically,
  which does nothing with the 4 desktops in one row).

Everything else is KWin's default: 3 or 4 fingers left/right slide between desktops,
4 fingers up is Overview and down is Grid View. A matched gesture blocks KWin's built-in one. The
plugin reloads the file when it changes; `inputactions config issues` checks it. Holding
Backspace+Space+Enter for 2 s turns it off in an emergency.

The plugin is built against the exact KWin version, so `update.sh` rebuilds it (from a
clean build dir) right after it upgrades the held Plasma packages; it loads again at the
next login. By hand: `yay -S --rebuild --answerclean All inputactions-kwin`.

## Accent popup (fcitx5)

Holding a letter (e.g. `e`) shows a popup of accented variants, like macOS. It's fcitx5's
keyboard engine (`fcitx5` + `fcitx5-qt`), started by KWin as the virtual keyboard
(`kwinrc` `[Wayland] InputMethod=`, set in System Settings → Keyboard → Virtual Keyboard).
The only input method is `keyboard-us` (`.config/fcitx5/profile`).

- **Picking:** `1`–`9` pick a variant; space or Tab move the highlight forward (Shift+Tab
  back), and the next key you type commits it. Backspace cancels back to the plain letter.
- **`.config/fcitx5/conf/keyboard.conf`:** `EnableLongPress=True`, plus `Choose Modifier=None`.
  The default is Alt, which makes a plain digit cancel the popup and type itself ("e1").
  Konsole is on fcitx5's default long-press blocklist.
- **Look:** `.config/fcitx5/conf/classicui.conf` selects the `Vista` theme
  (`.local/share/fcitx5/themes/Vista/`), Segoe UI 11. It's a Vista tooltip box with the
  Explorer selection highlight from VTP's `viewitem.svg`. `panel.png` and `highlight.png`
  are rendered from `assets/fcitx5-vista/*.svg`:
  `rsvg-convert assets/fcitx5-vista/panel.svg -o .local/share/fcitx5/themes/Vista/panel.png`.
- **Apply an edit without restarting:**
  `dbus-send --session --dest=org.fcitx.Fcitx5 /controller org.fcitx.Fcitx.Controller1.ReloadAddonConfig string:keyboard`
  (or `string:classicui`). `fcitx5-remote -r` doesn't reload addon settings.

fcitx5 saves through symlinks (it resolves them first), so the stowed files stay links.

## Local LLM server (`llm`)

`llm/llm` manages a local model server on the RX 5700 XT. The engine is set per model (`ENGINE=` in its `model.conf`):
llama.cpp (AUR `llama.cpp-vulkan-bin`, Vulkan) or Strata (HIP on ROCm 7.14, built by `llm/engines/strata/build.sh`;
its Inkling engine or its Qwen4 engine, `STRATA_ENGINE=`).
It serves one model at a time through the systemd user unit `.config/systemd/user/llm.service`.
That unit is stowed but never enabled, so nothing loads at login. The API is at
`http://127.0.0.1:11434/v1`; `/v1/responses` and `/v1/chat/completions` are both there.

```
llm list [--gadget]             models, size, engine, context default/max (* = loaded); --gadget: gadget.conf's
llm serve <model> [network] [--vision] [--max-ctx] [engine flags]
llm serve | stop | status | logs [-f]
```

- `network` listens on 0.0.0.0 (`http://navi.local:11434/v1`). Put keys in `~/.config/llm/api-key` to require one.
- **Model configs:** `llm/models/<org>/<name>/model.conf`, tracked in git. Each holds tuned flags and context limits;
  the format is in `llm/README.md`.
- **Weights:** stay on the data disk, at `/mnt/NVME/models/<org>/<name>/` (`.gguf` or `.strata`).
- Links on a new install:

```bash
ln -s ~/dotfiles/llm/llm /mnt/NVME/models/llm
ln -s ~/dotfiles/llm/README.md /mnt/NVME/models/README.md
sudo ln -s /mnt/NVME/models/llm /usr/local/bin/llm
systemctl --user daemon-reload
```

## Layout notes

- **VTP look:** colors and glass transparency are `kwinrc` `[Effect-aeroglassblur]`
  and `kdeglobals` (`ColorScheme=Aero`). The panel, start menu and Quick Launch are
  `plasma-io.gitgud.catpswin56.desktop-appletsrc`. The start orb image is
  `.AeroShell/start-orb.png` (a 60x138 PNG with three stacked 46px frames).
- **Fonts:** `.config/fontconfig/conf.d/60-aeroshell-segoe-ui.conf` makes "Segoe UI" fall
  back to Segoe UI Variable (from the AUR package).
- **assets/icons:** custom app icons. `heroic.desktop` points at them
  by absolute path, so the repo must stay at `~/dotfiles`.
- **Absolute paths:** a few KDE files store `/home/haru/...` paths (wallpapers in
  `~/Pictures/Wallpapers`, which live in a separate repo).
- **Not tracked:** the pre-Vista "Home" look (its themes and the `~/.AeroShell/snapshot`
  used by `rollback.sh restore` stay local), `plasma-org.kde.plasma.desktop-appletsrc`
  (the plain Plasma layout), app state such as Spotify, and secrets.
- **Links replaced by real files:** KDE writes through the symlinks, but an app that
  saves by writing a new file and renaming it over the old one replaces the link. Check
  with `cd ~/dotfiles && stow -n -R .`: every "existing target" it reports is a real file
  that has drifted from the repo. Copy it back into the repo, delete it, and stow again.
  `rollback.sh restore` does this on purpose (the repo keeps the Aero versions). To go
  back afterwards, delete the restored files and run `stow -R .`.
