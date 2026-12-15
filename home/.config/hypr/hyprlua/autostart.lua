local programs = require("hyprlua/programs")

hl.on("hyprland.start", function()
    hl.exec_cmd("hyprctl setcursor " .. programs.cursor.theme .. " " .. programs.cursor.size)
    hl.exec_cmd(programs.shell)
    hl.exec_cmd("sh ~/.local/bin/lickintosh-boot-lock")
    hl.exec_cmd("pgrep -x hypridle > /dev/null || hypridle")
    hl.exec_cmd("wl-paste --type text --watch cliphist store &")
    hl.exec_cmd("wl-paste --type image --watch cliphist store &")
    hl.exec_cmd("systemctl --user start hyprpolkitagent")
    -- Nautilus sidebar layout: rebuild it if Nautilus was updated, and pass
    -- G_RESOURCE_OVERLAYS (env.lua) to apps started over D-Bus too.
    hl.exec_cmd("~/.local/bin/nautilus-sidebar-patch; dbus-update-activation-environment --systemd G_RESOURCE_OVERLAYS")
end)
