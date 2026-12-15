local programs = require("hyprlua/programs")

hl.env("XCURSOR_THEME", programs.cursor.theme)
hl.env("XCURSOR_SIZE", tostring(programs.cursor.size))
hl.env("HYPRCURSOR_THEME", programs.cursor.theme)
hl.env("HYPRCURSOR_SIZE", tostring(programs.cursor.size))
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")

-- Nautilus: load the patched window layout (sidebar always shown, Thunar-width).
-- Built by ~/.local/bin/nautilus-sidebar-patch; if that file is missing, GLib just
-- uses Nautilus's own layout. Only Nautilus looks up this resource path.
hl.env("G_RESOURCE_OVERLAYS", "/org/gnome/nautilus/ui/nautilus-window.ui=" .. os.getenv("HOME") .. "/.local/share/lickintosh/nautilus-window.ui")

-- X11 apps draw at full resolution (xwayland.force_zero_scaling in misc.lua), so
-- they're told to scale themselves 2x to match the screen. GDK_SCALE only affects
-- GTK apps running as X11 (Wayland apps ignore it); Steam has its own setting.
hl.env("GDK_SCALE", "2")
hl.env("STEAM_FORCE_DESKTOPUI_SCALING", "2")
