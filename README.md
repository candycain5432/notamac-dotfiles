# notamac dotfiles

My Arch Linux desktop on a T2 MacBook: Hyprland with my own fork of the
[lickintosh](https://github.com/kelian-4/lickintosh) shell (a macOS Tahoe-style
desktop built with [Quickshell](https://quickshell.org)), plus zsh, kitty and Neovim.

![The desktop: video wallpaper with the dashboard widgets](assets/screenshot.jpg)

![The Dynamic Island opened: now playing, to-do and timers](assets/island.jpg)

![Spotlight, the dock, then btop, fastfetch and Neovim tiling over the video wallpaper](assets/demo.gif)

## What's in here

| In the repo | What it is |
| --- | --- |
| [`shell/`](home/.config/quickshell/lickintosh) | The desktop shell: menu bar, dock, Spotlight, Control Center, lock screen, desktop dashboard. A shortcut to `home/.config/quickshell/lickintosh`. |
| `home/.config/lickintosh/` | The shell's settings: appearance, dock, desktop widgets, window transparency |
| `home/.config/hypr/` | Hyprland (Lua config in `hyprlua/`, with my own hover-to-grow layout) |
| `home/.zshrc`, `home/.config/starship.toml` | zsh with Oh My Zsh and the starship prompt |
| `home/.config/kitty`, `nvim`, `fastfetch`, `btop`, `cava`, `yazi` | Terminal and terminal apps (Neovim is NvChad-based) |
| `home/.config/Thunar`, `imv`, `qt6ct`, `fontconfig`, `gtk-3.0`, `gtk-4.0` | Apps and theming |
| `home/.local/bin/` | Small scripts, listed [below](#scripts) |
| `install.sh` | Sets everything up on a new machine |
| `dots` (in `home/.local/bin/`) | The everyday command for saving and adding configs |
| `links` | Which paths in your home folder point into this repo |
| `packages/` | Packages these configs need |

My terminal apps (ytdl-tui, timelapse) are in their own repo,
[terminal-tools](https://github.com/candycain5432/terminal-tools).

## How my shell differs from lickintosh

Forked from lickintosh at commit
[`ad51f1d`](https://github.com/kelian-4/lickintosh/tree/ad51f1d51ddba37d635033ba93960b678dd514d4)
(2026-12-12). Since then:

- **Desktop dashboard** on the wallpaper: clock, workspaces, weather, to-do
  (scrolls when the list is long), now playing with lyrics, agenda (Google
  Calendar), package updates, system stats and GitHub contributions. Each one
  can be turned off in Settings › Desktop & Dock.
- **Dynamic Island** replaces the notch. Live activities sit beside it (album
  art and an equalizer, timers, focus sessions, stopwatch, camera/mic in use).
  Hover for media or timer controls, or a glance at weather, to-dos and
  battery. Click to open it: Now Playing with seek and lyrics, a to-do list
  with quick add, timers, and a System tab with CPU history, memory, storage,
  network and battery. Settings › Top Bar › Notch switches between the island
  and a plain notch. `qs -c lickintosh ipc call notch toggle` opens it from a
  keybind.
- **To-Do app** (`lickintosh-todo`, in the dock): add tasks with an optional
  description, edit in place, drag to reorder, undo a delete. It shares its
  list with the dashboard and the island.
- **Memory indicator** in the menu bar: turns amber or red when memory runs
  low. Its panel shows the biggest apps with a Quit button and earlyoom's
  activity.
- **Auto appearance**: light during the day, dark at night, following sunrise
  and sunset (or your own times). Settings › Appearance and the Control Center.
- **Trackpad** page in Settings: use the trackpad while typing.
- **Wi-Fi**: a reworked Wi-Fi panel and Settings page, with a Restart Wi-Fi
  button for the T2's flaky Wi-Fi chip.
- **Video wallpaper pauses on battery** (Settings › Wallpaper).
- **AI assistant**: a Claude Code provider that uses your Claude login instead
  of an API key, with web search. Commands that need `sudo` ask for the
  password in the panel instead of hanging.
- **Transparency** page in Settings: window opacity for kitty, Thunar, Zen and
  everything else, applied live.
- **Video wallpaper on the lock screen**: the lock screen plays the desktop's
  video wallpaper, and the desktop video pauses while locked. Can be turned off
  in Settings › Lock Screen. Also fixes the lock state getting stuck after the
  first unlock.
- **Keyring**: unlocking the lock screen also unlocks GNOME Keyring, and the AI
  assistant waits for that instead of opening a second password prompt at login.
- **Less GPU use**: the glass effect no longer repaints at 60 fps while hidden.
- **Battery popup** only appears when the charger is plugged in or out, and
  hides after 4 seconds (low-battery warnings stay).
- **Spotlight**: a resting mouse pointer no longer steals the selection,
  category tiles fill the row, and web search uses DuckDuckGo.
- **Light mode**: Spotlight, Control Center, the Apple menu and every Settings
  page are readable. The Claude tray icon stays white like the others.
- **Runs on NVIDIA** too: shaders rebuilt for every backend, and the battery and
  Bluetooth icons hide on a machine without them.
- **Dock**: opens Nautilus instead of Dolphin, and clicking an app on another
  workspace no longer bounces back.
- The Settings window quits when closed instead of staying in the background,
  and more text is in English.

## Hyprland extras

- **Hover-to-grow layout** (`hyprlua/hovergrow.lua`): tiles like dwindle, but
  a small window you keep focused for a second grows to a usable size. Dragging
  a window with Super splits the window you drop it on, just like dwindle.
  Super+J turns growing off.
- **Super+D** shows the desktop; press it again to bring the windows back.
- **Super+Shift+T** reopens the app whose window you closed last.
- **Super+Shift+arrows** move a window, **Super+right-drag** resizes it.

## Install

You need Arch Linux (or an Arch-based distro) with Hyprland 0.57 or newer.

```sh
git clone https://github.com/candycain5432/notamac-dotfiles ~/.dotfiles
cd ~/.dotfiles
./install.sh
```

The installer:

1. Installs the packages in `packages/pacman.txt` (and the optional ones in
   `packages/aur.txt` if you have paru or yay).
2. Runs upstream lickintosh's own installer, at the commit this fork started
   from. The fork still uses its Hyprland blur plugin, fonts, icon and cursor
   themes and dependencies. It asks its own questions. It's skipped if
   lickintosh is already installed.
3. Installs Oh My Zsh with its two plugins, and offers to make zsh your login
   shell.
4. Links every config into place. Anything already there is moved to
   `~/.local/state/dots/backup/<date>/`, never deleted.

Then log out and back in. Running it again is safe: it skips what's done.

| Option | Does |
| --- | --- |
| `--yes` | Don't ask before each step |
| `--no-packages` | Skip installing packages |
| `--no-lickintosh` | Skip upstream lickintosh's installer |
| `--autologin` | Boot straight to the lock screen with greetd (see below) |

### After installing

- **Agenda widget:** paste your Google Calendar's secret iCal address into
  `~/.config/lickintosh/dashboard.json`. That file stays out of the repo.
- **GitHub widget:** sign in with `gh auth login`.
- **Wallpapers** aren't in the repo. Pick one in Settings › Wallpaper.
- **Logging in:** `hyprlua/autostart.lua` locks the screen once at every login
  (`lickintosh-boot-lock`). With `--autologin`, greetd logs straight into
  Hyprland and that lock screen becomes the login screen. That only makes sense
  with full-disk encryption. If you log in through a normal login manager
  instead, delete that line so you don't have to unlock twice.

## Changing things

Every tracked config is a symlink into this repo, so you edit files where they
always were (`~/.config/hypr/hyprlua/keybinds.lua`, the shell's QML files)
and the change is already in the repo. Hyprland and the shell still reload
live when you save.

```sh
dots save                        # commit everything and push; writes the message for you
dots save "Dock: bigger icons"   # or give your own message
dots add ~/.config/foo           # start tracking another file or folder
dots rm ~/.config/foo            # stop tracking it (your copy stays where it is)
dots status                      # what changed, and whether every link is in place
dots diff                        # changes you haven't saved yet
dots log                         # recent saves
dots pull                        # on another machine: get the latest and relink
cd "$(dots path)"                # go to the repo
```

New files inside a tracked folder, like a new QML component or a new
`hyprlua/` module, are picked up automatically: just `dots save`. You only need
`dots add` for things outside the tracked folders.

To work on the shell, open `~/.dotfiles/shell` in your editor. It's the same
folder as `~/.config/quickshell/lickintosh`.

Because the repo is public, `dots add` and `dots save` refuse anything that
looks like an API key, a token, a private key or a private calendar link. Use
`--force` if it's a false alarm. They also refuse files over GitHub's 100 MB
limit.

### On more than one machine

The same repo runs on my MacBook and on a desktop PC. Save on one with
`dots save`; the other fast-forwards to it at its next login
(`~/.local/bin/dots-autopull`, started from `hyprlua/autostart.lua` before the
shell). It never merges: if the machine has unsaved changes or commits in the
way, it leaves everything as it is and shows a notification. Then run
`dots save` and `dots pull` there. Log: `~/.local/state/dots/autopull.log`.

What stays per machine:

- `~/.config/hypr/hypridle.conf`: idle, screen-off and sleep timings (a desktop
  shouldn't suspend like a laptop). Not in git; `install.sh` starts it from
  `templates/hypridle.conf`.
- `~/.config/hypr/hyprlua/local.lua`: Hyprland settings for this machine's
  screen, loaded last (the MacBook sets `GDK_SCALE=2` there). Not in git.
- `~/.zshrc.local`: shell functions and aliases for this machine only.
- `~/.config/lickintosh/dashboard.json` (private) and `~/.config/lickintosh/env`.

Paths into the home folder in `shell-config.json`, `qt6ct.conf` and Thunar's
`uca.xml` are stored as `@HOME@` and filled in on checkout by a git filter
(`.gitattributes`), since the home folder differs between the machines.
The battery and Bluetooth icons hide themselves on a machine without them.
Wallpaper files aren't in the repo: one set on one machine needs the same file
in `~/Pictures/wallpapers` on the other.

> **Don't use lickintosh's built-in updater or re-run its `setup.fish`.** They
> copy upstream's shell over the shell folder, which is now this repo. If it
> happens, `cd ~/.dotfiles && git status` shows what changed, and
> `git restore . && git clean -fd home/` puts the fork back.

## How it works

- `home/` mirrors your home folder: `home/.config/hypr` is `~/.config/hypr`.
- `links` lists the paths that are symlinks into `home/`. Folders are linked
  whole. A few files are linked one at a time because their folder also holds
  private or per-machine things: `~/.config/lickintosh` has the calendar link,
  notes and alarms, and `~/.config/gtk-3.0` has file manager bookmarks.
- `dots link` swaps each path for its symlink in one atomic step
  (`mv --exchange`), so a running Hyprland or Quickshell never sees its config
  missing.
- Never in the repo: `dashboard.json`, the shell's notes, alarms and other
  state, `~/.gitconfig`, and wallpapers. lickintosh's bundled wallpapers are
  ignored too: `install.sh` copies them in from upstream.

## Scripts

| Script | Does |
| --- | --- |
| `dots` | Saves, adds and links configs (see above) |
| `lickintosh-boot-lock` | Locks the screen once per login, as soon as the shell is up |
| `hyprland-autologin` | greetd's autologin command: waits for the Touch Bar daemon so Hyprland gets the GPU |
| `brightnessctl` | Wraps brightnessctl so it controls the screen, not the T2 Touch Bar |
| `ssh` | Tints the kitty window while you're connected to another computer |
| `folder-color` | Colors folders in Thunar and Nautilus (right-click › Folder Color) |
| `dots-autopull` | Pulls the latest dotfiles at login (see [On more than one machine](#on-more-than-one-machine)) |
| `last-closed-watch`, `reopen-last-window` | Remember the last closed window and reopen it (Super+Shift+T) |
| `nautilus-sidebar-patch` | Keeps the Nautilus sidebar always visible and Thunar-width |

The Touch Bar and backlight scripts are for T2 MacBooks but do nothing harmful
elsewhere.

## Credits and license

- The shell is a fork of [lickintosh](https://github.com/kelian-4/lickintosh)
  by kelian-4, under GPL-3.0. Its bundled third-party licenses are in
  [`third-party-licenses/`](third-party-licenses).
- `.zshrc` and the GTK settings started from
  [impasto](https://github.com/andreumassanet/impasto).
- The Neovim config is based on the
  [NvChad starter](https://github.com/NvChad/starter).

Everything here is under the GPL-3.0, the same as lickintosh. See [LICENSE](LICENSE).
