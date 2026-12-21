-- Show desktop: SUPER + D (bound in keybinds.lua) tucks the windows of the
-- workspace on this screen away so the wallpaper and desktop widgets show;
-- press it again to bring them back where they were. Going to another
-- workspace brings them back too, so nothing gets left behind. Pinned windows
-- stay, and an open scratchpad is hidden as well.
--
-- The windows wait in a hidden workspace named after theirs (special:desktop-3
-- for workspace 3), so a config reload can't strand them: it only forgets
-- their places and which one had focus. hovergrow.lua keeps their places:
-- save() before they go, restore() while they come back.

local ok, hovergrow = pcall(require, "hyprlua/hovergrow")
if not ok or type(hovergrow) ~= "table" then
    hovergrow = nil
end

local HIDDEN = "special:desktop-"

local tucked = {} -- workspace name -> { order = addresses in tiling order, focused = address, tree = hovergrow's places }

local M = {}

-- Bring back the windows tucked away from workspace `name`. Returns true if
-- there were any. `refocus` gives focus back to the window that had it.
function M.untuck(name, refocus)
    local windows = hl.get_workspace_windows(HIDDEN .. name) or {}
    local saved = tucked[name]
    tucked[name] = nil
    if #windows == 0 then
        return false
    end

    local target = tonumber(name) or ("name:" .. name)
    local waiting = {}
    for _, window in ipairs(windows) do
        waiting[window.address] = true
    end
    local function back(address)
        if waiting[address] then
            waiting[address] = nil
            hl.dispatch(hl.dsp.window.move({ workspace = target, follow = false, window = "address:" .. address }))
        end
    end
    -- Each window takes its old place as it comes back.
    if hovergrow and saved and saved.tree then
        hovergrow.restore(name, saved.tree)
    end
    for _, address in ipairs(saved and saved.order or {}) do
        back(address)
    end
    for _, window in ipairs(windows) do
        back(window.address)
    end
    if hovergrow then
        hovergrow.restore(name, nil)
    end

    if refocus and saved and saved.focused and hl.get_window("address:" .. saved.focused) then
        hl.dispatch(hl.dsp.focus({ window = "address:" .. saved.focused }))
    end
    return true
end

-- Tuck the windows of workspace `ws` away.
function M.tuck(ws)
    local windows = hl.get_workspace_windows(ws) or {}
    local mine = {}
    for _, window in ipairs(windows) do
        if not window.pinned then
            mine[window.address] = true
        end
    end

    local order = {}
    local function take(address)
        if mine[address] then
            mine[address] = nil
            order[#order + 1] = address
        end
    end
    for _, address in ipairs(hovergrow and ws.id and hovergrow.order(ws.id) or {}) do
        take(address)
    end
    for _, window in ipairs(windows) do
        take(window.address)
    end
    if #order == 0 then
        return
    end

    local active = hl.get_active_window()
    tucked[ws.name] = {
        order = order,
        focused = active and active.address,
        tree = hovergrow and ws.id and hovergrow.save(ws.id),
    }
    for _, address in ipairs(order) do
        hl.dispatch(hl.dsp.window.move({ workspace = HIDDEN .. ws.name, follow = false, window = "address:" .. address }))
    end
end

function M.toggle()
    local monitor = hl.get_active_monitor()
    local ws = monitor and monitor.active_workspace
    if not ws or not ws.name or ws.special then
        return
    end
    if M.untuck(ws.name, true) then
        return
    end

    local special = monitor.active_special_workspace
    if special and special.name then
        hl.dispatch(hl.dsp.workspace.toggle_special((special.name:gsub("^special:", ""))))
    end
    M.tuck(ws)
end

-- Once a workspace with tucked windows is off every screen, put them back.
hl.on("workspace.active", function()
    local shown = {}
    for _, monitor in ipairs(hl.get_monitors() or {}) do
        local ws = monitor.active_workspace
        if ws and ws.name then
            shown[ws.name] = true
        end
    end
    for _, ws in ipairs(hl.get_workspaces() or {}) do
        local name = ws.name and ws.name:match("^special:desktop%-(.+)$")
        if name and not shown[name] then
            M.untuck(name, false)
        end
    end
end)

return M
