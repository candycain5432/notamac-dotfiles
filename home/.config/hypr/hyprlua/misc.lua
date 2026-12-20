hl.config({
    misc = {
        force_default_wallpaper = 0,
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        background_color = "rgb(1e1e1e)",

        middle_click_paste = false,
        focus_on_activate = true,

        allow_session_lock_restore = true,
        session_lock_xray = true,

        mouse_move_enables_dpms = true,
        key_press_enables_dpms = true,
    },

    binds = {
        hide_special_on_workspace_change = true,
    },

    -- X11 apps (Steam, games, Audacity, KiCad...) draw at the screen's full
    -- resolution instead of being drawn small and enlarged 2x, which looked
    -- pixelated. They scale themselves instead: see GDK_SCALE and
    -- STEAM_FORCE_DESKTOPUI_SCALING in hyprlua/local.lua (per machine).
    xwayland = {
        force_zero_scaling = true,
    },
})
