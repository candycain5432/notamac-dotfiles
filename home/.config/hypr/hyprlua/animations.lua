hl.config({
    animations = {
        enabled = true,
    },
})

hl.curve("macOut", { type = "bezier", points = { { 0.22, 1 }, { 0.36, 1 } } })
hl.curve("macIn", { type = "bezier", points = { { 0.32, 0 }, { 0.67, 0 } } })

hl.animation({ leaf = "windowsIn", enabled = true, speed = 4, bezier = "macOut", style = "popin 92%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 3, bezier = "macIn", style = "popin 92%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 4, bezier = "macOut" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 3, bezier = "macOut" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 2.5, bezier = "macIn" })
hl.animation({ leaf = "border", enabled = true, speed = 5, bezier = "macOut" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 5, bezier = "macOut", style = "slide" })
-- The scratchpad (SUPER + C) rises from the bottom and drops back down. Hyprland
-- names the side a workspace enters from, so "top" on the way out sends it down.
hl.animation({ leaf = "specialWorkspaceIn",  enabled = true, speed = 4, bezier = "macOut", style = "slide bottom" })
hl.animation({ leaf = "specialWorkspaceOut", enabled = true, speed = 3, bezier = "macIn",  style = "slide top" })

hl.animation({ leaf = "layers", enabled = false })
hl.animation({ leaf = "fadeLayers", enabled = false })
