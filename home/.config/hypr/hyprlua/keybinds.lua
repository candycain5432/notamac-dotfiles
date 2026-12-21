-- Keybinds matched to impasto's layout (github.com/andreumassanet/impasto,
-- modules/keybinds.lua), with impasto's shell actions pointed at lickintosh's
-- equivalents. impasto-only shell features (overview, pet, games, notes, task
-- board, packages, zen, ...) have no lickintosh counterpart and are left unbound.
-- The original lickintosh binds are in keybinds.lua.bak-20261212-194255.

local programs = require("hyprlua/programs")

local mainMod = "SUPER"

hl.config({
    binds = {
        workspace_back_and_forth = true,
    },
})


-- ── APPLICATIONS ────────────────────────────────────────────────────────────

hl.bind(mainMod .. " + Return", hl.dsp.exec_cmd(programs.terminal))
hl.bind(mainMod .. " + E",      hl.dsp.exec_cmd(programs.fileManager))
hl.bind(mainMod .. " + B",      hl.dsp.exec_cmd(programs.browser))
-- not in impasto; kept from lickintosh since the key is free there
-- (SUPER + C used to open the code editor; it is the scratchpad now)
hl.bind(mainMod .. " + M",      hl.dsp.exec_cmd(programs.mediaPlayer))


-- ── WINDOWS ─────────────────────────────────────────────────────────────────

-- A floated window keeps its tiled size; float it at a fraction of the
-- monitor instead, centred. Only when going tiled → floating.
local FLOAT_FRACTION = 0.6

local function float_centred()
    local window = hl.get_active_window()
    if not window then
        return
    end

    local was_floating = window.floating
    hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
    if was_floating then
        return
    end

    local monitor = hl.get_active_monitor()
    if not monitor then
        return
    end

    -- The monitor reports physical pixels; the dispatcher takes logical ones.
    local scale = monitor.scale or 1
    hl.dispatch(hl.dsp.window.resize({
        x     = math.floor(monitor.width / scale * FLOAT_FRACTION),
        y     = math.floor(monitor.height / scale * FLOAT_FRACTION),
        exact = true,
    }))
    hl.dispatch(hl.dsp.window.center())
end

hl.bind(mainMod .. " + Q",           hl.dsp.window.close())
hl.bind(mainMod .. " + SHIFT + Q",   hl.dsp.window.kill())
-- reopen the app of the last closed window (watcher in autostart.lua)
hl.bind(mainMod .. " + SHIFT + T",   hl.dsp.exec_cmd("~/.local/bin/reopen-last-window"))
hl.bind(mainMod .. " + F",           hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }))
hl.bind(mainMod .. " + ALT + F",     hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }))
hl.bind(mainMod .. " + ALT + Space", float_centred)
hl.bind(mainMod .. " + P",           hl.dsp.window.pseudo())
-- hover-to-grow on/off (hovergrow.lua); was togglesplit, which only dwindle has
hl.bind(mainMod .. " + J",           hl.dsp.layout("toggle"))

-- · move focus
hl.bind(mainMod .. " + left",  hl.dsp.focus({ direction = "l" }))
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "r" }))
hl.bind(mainMod .. " + up",    hl.dsp.focus({ direction = "u" }))
hl.bind(mainMod .. " + down",  hl.dsp.focus({ direction = "d" }))

-- · cycle windows: same keys as impasto, through lickintosh's switcher
hl.bind("ALT + Tab",         hl.dsp.global("quickshell:switcher-next"))
hl.bind("ALT + SHIFT + Tab", hl.dsp.global("quickshell:switcher-prev"))

-- · move the window itself. A tiled window on a hovergrow workspace is moved
-- by hovergrow.lua, the way dwindle does it: Hyprland's own move only swaps
-- it with the window before or after it in its list there.
local function move_window(dir)
    return function()
        local window = hl.get_active_window()
        local ws = window and window.workspace
        if window and not window.floating and (window.fullscreen or 0) == 0
            and ws and ws.tiled_layout == "lua:hovergrow" then
            hl.dispatch(hl.dsp.layout("move " .. dir))
        else
            hl.dispatch(hl.dsp.window.move({ direction = dir }))
        end
    end
end
hl.bind(mainMod .. " + SHIFT + left",  move_window("l"))
hl.bind(mainMod .. " + SHIFT + right", move_window("r"))
hl.bind(mainMod .. " + SHIFT + up",    move_window("u"))
hl.bind(mainMod .. " + SHIFT + down",  move_window("d"))

-- · drag and resize with the mouse
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })


-- ── SCRATCHPAD ──────────────────────────────────────────────────────────────

-- A hidden workspace for windows you want at hand but out of the way.
-- SUPER + SHIFT + C sends the focused window there (you stay where you are);
-- on a window that is already in the scratchpad it brings it back to the
-- workspace underneath. SUPER + C shows or hides the scratchpad.
local SCRATCHPAD = "scratchpad"

local function scratchpad_send()
    local window = hl.get_active_window()
    if not window then
        return
    end

    local ws = window.workspace
    if ws and ws.special and ws.name == "special:" .. SCRATCHPAD then
        local monitor = hl.get_active_monitor()
        local below   = monitor and monitor.active_workspace
        if below and below.id then
            hl.dispatch(hl.dsp.window.move({ workspace = below.id }))
        end
        return
    end

    hl.dispatch(hl.dsp.window.move({ workspace = "special:" .. SCRATCHPAD, follow = false }))
end

hl.bind(mainMod .. " + SHIFT + C", scratchpad_send)
hl.bind(mainMod .. " + C",         hl.dsp.workspace.toggle_special(SCRATCHPAD))


-- ── SHOW DESKTOP ────────────────────────────────────────────────────────────

-- SUPER + D tucks this workspace's windows away to show the desktop; press it
-- again (or go to another workspace) to bring them back. See showdesktop.lua.
hl.bind(mainMod .. " + D", require("hyprlua/showdesktop").toggle)


-- ── WORKSPACES ──────────────────────────────────────────────────────────────

-- The workspace each screen was showing before the one it shows now, so the
-- number of the workspace already here goes back to the one before it.
local before  = {}
local showing = {}

for _, monitor in ipairs(hl.get_monitors() or {}) do
    if monitor.active_workspace then
        showing[monitor.name] = monitor.active_workspace.id
    end
end

hl.on("workspace.active", function(workspace)
    local monitor = workspace and workspace.monitor
    if not monitor then
        return
    end
    local name = monitor.name
    if showing[name] ~= nil and showing[name] ~= workspace.id then
        before[name] = showing[name]
    end
    showing[name] = workspace.id
end)

local function to_workspace(index)
    return function()
        local monitor = hl.get_active_monitor()
        local active  = hl.get_active_workspace()
        local back    = monitor and before[monitor.name]
        local target  = index
        if active and active.id == index and back and back ~= index then
            target = back
        end
        hl.dispatch(hl.dsp.focus({ workspace = target, on_current_monitor = true }))
    end
end

-- · SUPER + [1-9,0] switches; adding SHIFT moves the window there
for i = 1, 10 do
    local key = i % 10
    hl.bind(mainMod .. " + " .. key,         to_workspace(i))
    hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
end

-- · scroll wheel to cycle through the ones on this screen
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "m+1" }))
hl.bind(mainMod .. " + mouse_up",   hl.dsp.focus({ workspace = "m-1" }))


-- ── SCREENS ─────────────────────────────────────────────────────────────────

-- The two screens trade what they are showing, and the keyboard goes with it.
local function trade_workspace(direction)
    return function()
        local here = hl.get_active_monitor()
        if not here then
            return
        end

        hl.dispatch(hl.dsp.focus({ monitor = direction }))

        local there = hl.get_active_monitor()
        if not there or there.name == here.name then
            return
        end

        hl.dispatch(hl.dsp.workspace.swap_monitors({ monitor1 = here.name, monitor2 = there.name }))
    end
end

hl.bind(mainMod .. " + ALT + left",          hl.dsp.focus({ monitor = "l" }))
hl.bind(mainMod .. " + ALT + right",         hl.dsp.focus({ monitor = "r" }))
hl.bind(mainMod .. " + ALT + SHIFT + left",  trade_workspace("l"))
hl.bind(mainMod .. " + ALT + SHIFT + right", trade_workspace("r"))


-- ── MEDIA KEYS ──────────────────────────────────────────────────────────────

hl.bind("XF86AudioRaiseVolume",  hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume",  hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),      { locked = true, repeating = true })
hl.bind("XF86AudioMute",         hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),     { locked = true })
hl.bind("XF86AudioMicMute",      hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),   { locked = true })
-- brightness: ~/.local/bin/brightnessctl targets the screen, not the Touch Bar
-- (which is also a "backlight" on T2 Macs); lickintosh's OSD reads the same one
local brightnessctl = os.getenv("HOME") .. "/.local/bin/brightnessctl"
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd(brightnessctl .. " -e2 set 5%+"), { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd(brightnessctl .. " -e2 set 5%-"), { locked = true, repeating = true })
-- · keyboard backlight (Touch Bar media layer)
hl.bind("XF86KbdBrightnessUp",   hl.dsp.exec_cmd("brightnessctl -d ':white:kbd_backlight' set 10%+"), { locked = true, repeating = true })
hl.bind("XF86KbdBrightnessDown", hl.dsp.exec_cmd("brightnessctl -d ':white:kbd_backlight' set 10%-"), { locked = true, repeating = true })

hl.bind("XF86AudioPlay",  hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioNext",  hl.dsp.exec_cmd("playerctl next"),       { locked = true })
hl.bind("XF86AudioPrev",  hl.dsp.exec_cmd("playerctl previous"),   { locked = true })


-- ── SESSION ─────────────────────────────────────────────────────────────────

hl.bind(mainMod .. " + L",         hl.dsp.global("lickintosh:lock"))
-- Switch to text console 1-6 (Ctrl+Option+fn+F1..F6). The F-keys come from the
-- Touch Bar, a separate keyboard, so the built-in Ctrl+Alt+F switch never fires.
-- chvt needs root: /etc/sudoers.d/chvt allows it without a password.
for n = 1, 6 do
    hl.bind("CTRL + ALT + F" .. n, hl.dsp.exec_cmd("sudo -n /usr/bin/chvt " .. n))
end
hl.bind(mainMod .. " + SHIFT + E",hl.dsp.exec_cmd("command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || hyprctl dispatch 'hl.dsp.exit()'"))


-- ── UTILITIES ───────────────────────────────────────────────────────────────

hl.bind(mainMod .. " + SHIFT + D", hl.dsp.dpms(), { locked = true })
hl.bind(mainMod .. " + CTRL + R",  hl.dsp.exec_cmd("qs -c lickintosh kill; sleep 0.5; " .. programs.shell))


-- ── SHELL ───────────────────────────────────────────────────────────────────

hl.bind(mainMod .. " + Space",     hl.dsp.global("quickshell:spotlight"))
hl.bind("XF86Search",            hl.dsp.global("quickshell:spotlight"))  -- Touch Bar search button
hl.bind(mainMod .. " + comma",     hl.dsp.exec_cmd("quickshell -p ~/.config/quickshell/lickintosh/settings.qml"))
-- colour picker (was SUPER + SHIFT + C, which is the scratchpad now)
hl.bind(mainMod .. " + SHIFT + P", hl.dsp.exec_cmd("hyprpicker -a"))

-- · screenshots: a region, saved to ~/Pictures/Screenshots and copied
local capture_region = [[mkdir -p ~/Pictures/Screenshots && grim -g "$(slurp)" - | tee ~/Pictures/Screenshots/$(date +%F_%T).png | wl-copy]]
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd(capture_region))
hl.bind("Print",                   hl.dsp.exec_cmd(capture_region))


hl.on("config.reloaded", function()
    hl.dispatch(hl.dsp.submap("reset"))
end)
