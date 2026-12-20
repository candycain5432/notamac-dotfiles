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

-- Screen-specific settings (GDK_SCALE for a 2x screen, ...) are in hyprlua/local.lua,
-- which each machine keeps for itself (not in git).
