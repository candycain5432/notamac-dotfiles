local programs = require("hyprlua/programs")

hl.on("hyprland.start", function()
    hl.exec_cmd("hyprctl setcursor " .. programs.cursor.theme .. " " .. programs.cursor.size)
    -- Fetch what the other machine pushed to the dotfiles (fast-forward only, a few
    -- seconds at most), then start the shell on the updated files.
    hl.exec_cmd("~/.local/bin/dots-autopull; " .. programs.shell)
    -- Boot lock off: login is now a password prompt on the text console (greetd/agreety).
    -- hl.exec_cmd("sh ~/.local/bin/lickintosh-boot-lock")
    hl.exec_cmd("pgrep -x hypridle > /dev/null || hypridle")
    -- Touch Bar buttons per app (~/.config/touchbar-apps/layouts.toml), on Macs with
    -- a Touch Bar only. Waits until ~/sys-improve/install.sh has made
    -- /etc/tiny-dfr/config.toml writable.
    hl.exec_cmd("sh -c 'command -v tiny-dfr >/dev/null || exit 0; until [ -w /etc/tiny-dfr/config.toml ]; do sleep 30; done; exec \"$HOME/.local/bin/touchbar-apps\"'")
    hl.exec_cmd("wl-paste --type text --watch cliphist store &")
    hl.exec_cmd("wl-paste --type image --watch cliphist store &")
    hl.exec_cmd("systemctl --user start hyprpolkitagent")
    -- remembers the last closed window's app for SUPER+SHIFT+T
    hl.exec_cmd("~/.local/bin/last-closed-watch")
    -- Nautilus sidebar layout: rebuild it if Nautilus was updated, and pass
    -- G_RESOURCE_OVERLAYS (env.lua) to apps started over D-Bus too.
    hl.exec_cmd("~/.local/bin/nautilus-sidebar-patch; dbus-update-activation-environment --systemd G_RESOURCE_OVERLAYS")
end)
