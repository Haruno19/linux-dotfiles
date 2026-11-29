# desktop-dotfiles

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
├── assets/          (not stowed)     custom icons, applied by hand / referenced by path
├── system/          (not stowed)     files outside ~ and package lists
├── install.sh       (not stowed)     stow + optional system install
└── .stowrc
```

---

## `surface` branch

This branch is the Surface laptop's setup; `main` is the desktop's. It only changes what has
to differ on that machine:

- `kcminputrc`: touchpad natural scroll. `kwinrc`: fcitx5 (Japanese input) + on-screen
  keyboard, and Xwayland scale 1.45.
- `mimeapps.list`: Helium instead of Zen. The Zen and Heroic launchers hide themselves
  when the app isn't installed (`TryExec`).
- `.zshrc`: `~/.dotnet` on `PATH`. `user-dirs.dirs`: a real `~/Music`.
- `system/etc/sddm.conf.d/kde_settings.conf`: the Vista cursor at size 32 (McMojave isn't
  installed here).
- SDDM runs its login screen on Wayland (KWin) instead of X11, with this session's
  `kwinoutputconfig.json` and `kcminputrc` copied to `/var/lib/sddm/.config` by
  `install.sh --system`, so it gets the same 1.45 scaling. Re-run that after changing
  display scaling.
- `system/etc/mkinitcpio.conf.d/surface-typecover.conf`: `hid_multitouch` in the
  initramfs, so the Type Cover touchpad isn't claimed by `hid-generic` first at boot.
- Type Cover touchpad dead after login (keyboard fine, a detach/reattach fixes it): the
  user unit `surface-typecover-reset.service` starts the system unit of the same name 3 s
  after Plasma is up, which reconnects the cover in software
  (`system/usr/local/lib/surface/typecover-reset`; a polkit rule lets it run without a
  password). The keyboard blinks out for about a second right after login.

On this machine, commit only to `surface`. Changes made on the desktop land on `desktop`;
bring them in here with `git pull origin desktop`.

---

## Restore on a fresh Arch install

### 1. Clone

```bash
git clone https://github.com/Haruno19/desktop-dotfiles ~/dotfiles
```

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

### 3. Build VistaThemePlasma

The theme is built from source, not packaged. The source clone goes next to the
helper scripts in `~/.AeroShell` (stow links the scripts in; the clone itself isn't tracked):

```bash
mkdir -p ~/.AeroShell && git clone https://github.com/aeroshell-desktop/vistathemeplasma ~/.AeroShell/vistathemeplasma
```

```bash
cd ~/.AeroShell/vistathemeplasma && CMAKE_BUILD_PARALLEL_LEVEL=$(nproc) bash install.sh
```

Then follow its README for the SDDM session ("VistaThemePlasma" in the session list).

### 4. Stow

```bash
cd ~/dotfiles && ./install.sh --system
```

`install.sh` does a dry run first and stops if a real file is in the way (a fresh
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

Without `--system` it only stows.

### 5. After stowing

- `~/.AeroShell/fix-libplasma.sh` once, so `libPlasma.so.8` points at the VTP build.
- `gh auth login`: the token file `.config/gh/hosts.yml` is not tracked.
- Log out, pick the **VistaThemePlasma** session in SDDM, log in.

---

## VistaThemePlasma maintenance

All in `~/.AeroShell` (scripts tracked here, the source clone is not):

| Script | What it does |
| --- | --- |
| `update.sh` | `yay -Syu`, then if Plasma/Qt updates are held: lifts the hold for one upgrade and rebuilds the **VTP version you have now** against them (no new VTP code). New VTP commits are never installed on their own: they show up as a changelog in a yellow "VISTATHEMEPLASMA UPDATE AVAILABLE" box, and are only pulled and built if you type `update` (Enter keeps your version). A new Plasma minor version (e.g. 6.9) needs VTP's branch for it, so it asks the same way and otherwise keeps Plasma held. `--vtp` only checks VTP for updates; `--rebuild` rebuilds your current version. `AERO_JOBS=8` limits build jobs (default: all threads). Keeps a custom login-screen wallpaper, which VTP's install would otherwise reset. |
| `fix-libplasma.sh` | Points `libPlasma.so.8` back at the VTP build after `ldconfig` re-points it at the stock one (breaks the start menu). `update.sh` runs it after each rebuild. |
| `shutdown-dialog.sh` | Vista's "Shut Down Windows" dialog (`shutdown-dialog/ShutdownDialog.qml`): Switch user, Log off, Lock, Restart, Sleep, Hibernate, Shut down. The start menu's power button opens it (see the patches below). `--dry-run` only prints the choice. A `kwinrulesrc` rule keeps it centered and on top. |
| `orb-fix.sh` | Puts the floating start orb back on the taskbar by hand (the KWin script below does it automatically). |
| `rollback.sh` | `snapshot` / `restore` of the Plasma look from before VTP. |
| `uninstall.sh` | Removes VTP, reinstalls stock `libplasma`, removes the hold and the extras. |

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

`.AeroShell/patches/*.patch` are small changes to VTP's own source. `update.sh` applies
them right before each build and reverts them afterwards, so `git pull` stays clean. A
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
  unchanged.
- `black-login-user-frame.patch`: the same frame on the login screen
  (`Assets/user/normal.png`). The small frames for the user list (several users only)
  are left as they are.
- `vistastart-avatar-first-open.patch`: the start menu's floating user picture is its own
  Notification-type window, and KWin's sliding-notifications effect animates its moves.
  On the first open of a session the menu has no size yet, and its position settles
  through a few wrong values (above the screen, then at y=0) in about 100 ms. The picture
  was shown at the first of these, so it slid in from the top-left corner. Now it's shown
  only once the menu has a real size and position, and it's centered on its fixed 64 px
  size (its window is 1 px wide until first shown).
- `networkmanagement-scan-only-when-open.patch`: the network applet only scans for wifi
  while its popup is open.
- `splash-no-early-fade.patch`: the login splash ("Welcome") stays up until the desktop
  is ready. VTP's splash fades to black on stage 5, which was written for VTP's own
  `aeroshell-splash`. Under Plasma's `ksplashqml`, stage 5 is `ksmserver` and arrives
  right after the splash appears, so it faded to black almost at once. `ksplashqml`
  quits by itself on stage 6 (`desktop`).

The login wallpaper lives in `/usr/share/sddm/themes/vista-theme-mod/background` (set it
in System Settings > Login Screen); it isn't tracked here.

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
| `on` | installs `10-wayland.conf` and runs `sync`. Reboot afterwards. On `desktop`, `install.sh --system` runs it. The Surface sets up its own Wayland login screen in `kde_settings.conf`, and its `install.sh` copies the display and input settings, so it doesn't use this script. |
| `sync` | copies `~/.config/kwinoutputconfig.json` (resolution, refresh rate, colour depth) to `/var/lib/sddm/.config/`, so the login screen uses the same display settings as Plasma. Run it after changing display settings, or use "Apply Plasma Settings" in System Settings > Login Screen. |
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

The login screen's cursor is `CursorTheme=` in `system/etc/sddm.conf.d/kde_settings.conf`
(`vista-aero-drop`, the same as the desktop's `kcminputrc`). The theme must be installed
system-wide in `/usr/share/icons`, since the login screen runs as the `sddm` user. If it
isn't, KWin logs `Failed to load cursor theme` and falls back to the default cursor.
SDDM reads its config only when it starts, so a change here shows up after a reboot.

## Layout notes

- **VTP look:** colors and glass transparency are `kwinrc` `[Effect-aeroglassblur]`
  and `kdeglobals` (`ColorScheme=Aero`). The panel, start menu and Quick Launch are
  `plasma-io.gitgud.catpswin56.desktop-appletsrc`. The start orb image is
  `.AeroShell/start-orb.png` (a 60x138 PNG with three stacked 46px frames).
- **Fonts:** `.config/fontconfig/conf.d/60-aeroshell-segoe-ui.conf` makes "Segoe UI" fall
  back to Segoe UI Variable (from the AUR package).
- **assets/icons:** custom app icons. `helium.desktop` and `heroic.desktop` point at them
  by absolute path, so the repo must stay at `~/dotfiles`.
- **Absolute paths:** a few KDE files store `/home/haru/...` paths (wallpapers in
  `~/Pictures/Wallpapers`, which live in a separate repo).
- **Not tracked:** the pre-Vista "Home" look (its themes and the `~/.AeroShell/snapshot`
  used by `rollback.sh restore` stay local), `plasma-org.kde.plasma.desktop-appletsrc`
  (the plain Plasma layout), app state such as qBittorrent and Spotify, and secrets.
- **Links replaced by real files:** KDE writes through the symlinks, but an app that
  saves by writing a new file and renaming it over the old one replaces the link. Check
  with `cd ~/dotfiles && stow -n -R .`: every "existing target" it reports is a real file
  that has drifted from the repo. Copy it back into the repo, delete it, and stow again.
  `rollback.sh restore` does this on purpose (the repo keeps the Aero versions). To go
  back afterwards, delete the restored files and run `stow -R .`.
