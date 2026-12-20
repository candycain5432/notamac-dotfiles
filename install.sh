#!/usr/bin/env bash
# Set these dotfiles up on an Arch Linux machine with Hyprland.
#
#   ./install.sh                  everything, asking before each big step
#   ./install.sh --yes            same, without asking
#   ./install.sh --no-packages    don't install packages
#   ./install.sh --no-lickintosh  don't install upstream lickintosh's base
#   ./install.sh --autologin      also boot straight to the lock screen (greetd)
#
# Safe to run again: it skips what's already done. Anything a link replaces is
# moved to ~/.local/state/dots/backup/<date>/, never deleted.
set -euo pipefail

DOTS=$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")" && pwd)
DOTS_CMD="$DOTS/home/.local/bin/dots"
SHELL_SRC="$DOTS/home/.config/quickshell/lickintosh"
UPSTREAM_URL=https://github.com/kelian-4/lickintosh
UPSTREAM_REV=ad51f1d51ddba37d635033ba93960b678dd514d4   # the commit this fork started from
UPSTREAM_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/dots/lickintosh"

yes=0 packages=1 lickintosh=1 autologin=0
for a in "$@"; do
    case $a in
        -y|--yes) yes=1 ;;
        --no-packages) packages=0 ;;
        --no-lickintosh) lickintosh=0 ;;
        --autologin) autologin=1 ;;
        -h|--help) sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "unknown option: $a (see ./install.sh --help)" >&2; exit 2 ;;
    esac
done

step() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
ok()   { printf '\033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '\033[33m!\033[0m %s\n' "$*" >&2; }
ask()  {  # ask "question": yes unless the answer starts with n
    (( yes )) && return 0
    local reply
    read -r -p "$1 [Y/n] " reply </dev/tty || return 1
    [[ ! $reply =~ ^[Nn] ]]
}

[[ $(id -u) != 0 ]] || { echo "Run this as your normal user, not root: it uses sudo when it needs to." >&2; exit 1; }

install_packages() {
    step "Packages"
    if ! command -v pacman >/dev/null; then
        warn "No pacman (not Arch?): install what's in packages/pacman.txt yourself."
        return
    fi
    local -a repo aur
    mapfile -t repo < <(grep -vE '^[[:space:]]*(#|$)' "$DOTS/packages/pacman.txt")
    mapfile -t aur < <(grep -vE '^[[:space:]]*(#|$)' "$DOTS/packages/aur.txt")
    sudo pacman -S --needed "${repo[@]}"
    local helper
    helper=$(command -v paru || command -v yay || true)
    if [[ -n $helper ]]; then
        "$helper" -S --needed "${aur[@]}" || warn "AUR packages failed; they're optional"
    else
        warn "No AUR helper (paru or yay), so skipped the optional AUR packages: ${aur[*]}"
    fi
}

install_lickintosh_base() {
    step "lickintosh base"
    if [[ -f ${XDG_DATA_HOME:-$HOME/.local/share}/lickintosh/plugins/lickintosh_blur.so || -d $HOME/.config/lickintosh/repo ]]; then
        ok "lickintosh is already installed; keeping its plugin, fonts and themes"
        return
    fi
    echo "This shell is a fork of lickintosh. lickintosh's own installer sets up what"
    echo "the fork still needs: its Hyprland plugin, fonts, icon and cursor themes and"
    echo "dependencies. It asks its own questions. Its shell and Hyprland config get"
    echo "replaced by the ones here right after."
    ask "Run lickintosh's installer (version $UPSTREAM_REV)?" || { warn "Skipped: the glass blur and some icons won't work until it's installed."; return; }
    if [[ ! -d $UPSTREAM_DIR/.git ]]; then
        mkdir -p -- "$(dirname -- "$UPSTREAM_DIR")"
        git clone "$UPSTREAM_URL" "$UPSTREAM_DIR"
    fi
    git -C "$UPSTREAM_DIR" fetch -q origin
    git -C "$UPSTREAM_DIR" -c advice.detachedHead=false checkout -q "$UPSTREAM_REV"
    (cd "$UPSTREAM_DIR" && ./setup.sh --cli)
}

setup_zsh() {
    step "zsh"
    local zsh_dir="$HOME/.oh-my-zsh" p
    if [[ ! -d $zsh_dir ]]; then
        git clone -q --depth 1 https://github.com/ohmyzsh/ohmyzsh.git "$zsh_dir"
        ok "installed Oh My Zsh"
    fi
    for p in zsh-autosuggestions zsh-syntax-highlighting; do
        if [[ ! -d $zsh_dir/custom/plugins/$p ]]; then
            git clone -q --depth 1 "https://github.com/zsh-users/$p" "$zsh_dir/custom/plugins/$p"
            ok "installed $p"
        fi
    done
    local zsh_bin
    zsh_bin=$(command -v zsh || true)
    if [[ -n $zsh_bin && $(getent passwd "$USER" | cut -d: -f7) != "$zsh_bin" ]]; then
        ask "Make zsh your login shell?" && chsh -s "$zsh_bin"
    fi
    ok "zsh ready"
}

copy_wallpapers() {
    # The wallpapers lickintosh ships aren't in this repo (.gitignore); take them
    # from an installed lickintosh before its shell folder gets replaced by a link.
    local dest="$SHELL_SRC/assets/wallpapers" src
    if [[ -d $dest ]] && [[ -n $(ls -A "$dest") ]]; then
        return
    fi
    for src in "$HOME/.config/quickshell/lickintosh/assets/wallpapers" \
               "$HOME/.config/lickintosh/repo/src/assets/wallpapers" \
               "$UPSTREAM_DIR/src/assets/wallpapers"; do
        if [[ -d $src && $(readlink -f -- "$src") != "$(readlink -f -- "$dest")" ]]; then
            cp -r -- "$src" "$dest"
            ok "copied lickintosh's wallpapers from $src"
            return
        fi
    done
    warn "No lickintosh wallpapers found to copy: Settings › Wallpaper starts empty (yours in ~/Pictures/wallpapers still show)."
}

setup_home_filter() {
    # A few configs hold paths into the home folder. git stores them with @HOME@
    # (.gitattributes) and this filter writes this machine's home folder back on
    # checkout, so the same repo works for every user name and home location.
    git -C "$DOTS" config filter.home.clean  'sed -e "s#$HOME/#@HOME@/#g"'
    git -C "$DOTS" config filter.home.smudge 'sed -e "s#@HOME@/#$HOME/#g"'
    local f
    while IFS= read -r f; do
        [[ -n $f ]] && grep -qF '@HOME@' -- "$DOTS/$f" 2>/dev/null || continue
        rm -f -- "$DOTS/$f"
        git -C "$DOTS" checkout -- "$f"
        ok "wrote your home folder into $f"
    done < <(git -C "$DOTS" ls-files | git -C "$DOTS" check-attr --stdin filter | awk -F': ' '$3 == "home" { print $1 }')
}

local_files() {
    # Per machine, not in git (.gitignore): idle/sleep timings and Hyprland overrides
    # for this screen. Keep the ones this machine already has, else use the templates.
    local h="$DOTS/home/.config/hypr" live="$HOME/.config/hypr"
    if [[ ! -e $h/hypridle.conf ]]; then
        if [[ ! -L $live && -f $live/hypridle.conf ]]; then
            cp -- "$live/hypridle.conf" "$h/hypridle.conf"
            ok "kept your hypridle.conf (idle and sleep timings for this machine)"
        else
            cp -- "$DOTS/templates/hypridle.conf" "$h/hypridle.conf"
            ok "created ~/.config/hypr/hypridle.conf (idle and sleep timings for this machine)"
        fi
    fi
    if [[ ! -e $h/hyprlua/local.lua ]]; then
        cp -- "$DOTS/templates/hypr-local.lua" "$h/hyprlua/local.lua"
        ok "created ~/.config/hypr/hyprlua/local.lua (Hyprland settings for this machine only)"
    fi
}

private_files() {
    # Files that hold private things stay out of the repo; start them from a template.
    local d="$HOME/.config/lickintosh/dashboard.json"
    if [[ ! -e $d ]]; then
        mkdir -p -- "$(dirname -- "$d")"
        install -m 600 "$DOTS/templates/dashboard.json" "$d"
        ok "created $d (add your calendar link there for the agenda widget)"
    fi
}

link_configs() {
    step "Linking configs"
    "$DOTS_CMD" link
}

user_services() {
    command -v systemctl >/dev/null || return 0
    systemctl --user daemon-reload || true
    if command -v nautilus >/dev/null; then
        systemctl --user enable --now nautilus-sidebar.path >/dev/null 2>&1 \
            && ok "enabled nautilus-sidebar.path" \
            || warn "couldn't enable nautilus-sidebar.path (run: systemctl --user enable --now nautilus-sidebar.path)"
    fi
}

setup_autologin() {
    step "Autologin to the lock screen"
    echo "greetd logs you straight into Hyprland at boot, and the lickintosh lock"
    echo "screen (started by hyprlua/autostart.lua) is the first thing you see, so"
    echo "it acts as the login screen. Only sensible with full-disk encryption: the"
    echo "disk password is then the real login. This replaces your display manager."
    ask "Set it up?" || return 0
    sudo pacman -S --needed greetd
    local conf=/etc/greetd/config.toml
    [[ -f $conf ]] && sudo cp -a "$conf" "$conf.bak-$(date +%Y%m%d-%H%M%S)"
    sudo tee "$conf" >/dev/null <<EOF
[terminal]
vt = 1

# Runs once per boot: start Hyprland as $USER; lickintosh then shows its lock screen.
[initial_session]
command = "$HOME/.local/bin/hyprland-autologin"
user = "$USER"

# Shown only after you log out: plain text login.
[default_session]
command = "agreety --cmd /usr/bin/start-hyprland"
user = "greeter"
EOF
    sudo systemctl enable -f greetd.service
    ok "greetd enabled (old config backed up next to $conf)"
}

echo "Installing the dotfiles in $DOTS"
(( packages )) && install_packages
(( lickintosh )) && install_lickintosh_base
setup_zsh
step "Configs"
copy_wallpapers
setup_home_filter
private_files
local_files
link_configs
user_services
(( autologin )) && setup_autologin

step "Done"
echo "Log out and back in (or reboot) to start everything fresh."
echo "From now on, edit configs where they are and run 'dots save' to commit and push."
echo "At each login the dotfiles fast-forward to what your other machines pushed"
echo "(dots-autopull). 'dots help' lists the other commands."
