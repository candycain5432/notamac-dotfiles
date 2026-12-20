-- Hover-to-grow tiling: the "lua:hovergrow" layout set in general.lua.
--
-- Windows tile like dwindle: each new one splits the space left by the one
-- before it, alternating side by side and stacked. Rest the mouse on a small
-- window (or focus it from the keyboard) for GROW_DELAY_MS and it grows where
-- it is; rest on another window for as long and the first shrinks back.
-- A grown window always still covers the spot it had, so the mouse stays on it.
-- SUPER+J turns growing off and on. To go back to plain dwindle, set
-- layout = "dwindle" in general.lua.

local GROW_DELAY_MS = 1000 -- how long to rest on a window before it grows
local SMALL         = 0.5  -- only windows narrower or shorter than this share of the screen grow
local GROW_W        = 0.55 -- a grown window gets at least this share of the screen's width
local GROW_H        = 0.6  -- ... and of its height
local MAX_SHARE     = 0.75 -- but at most this much of each split it is in, so its neighbours stay visible

local NAME = "hovergrow"

local enabled = true
local grown   = {} -- workspace id -> address of the window grown there
local waiting = 0  -- bumped on every focus change; a timer from an older one does nothing
local timer

local function workspace_id(ctx)
    for _, t in ipairs(ctx.targets) do
        if t.window and t.window.workspace then
            return t.window.workspace.id
        end
    end
end

-- Cut box in two, side by side or stacked; the first part gets `ratio` of it.
local function split(box, side_by_side, ratio)
    if side_by_side then
        local w = box.w * ratio
        return { x = box.x, y = box.y, w = w, h = box.h },
               { x = box.x + w, y = box.y, w = box.w - w, h = box.h }
    end
    local h = box.h * ratio
    return { x = box.x, y = box.y, w = box.w, h = h },
           { x = box.x, y = box.y + h, w = box.w, h = box.h - h }
end

local function recalculate(ctx)
    local targets = ctx.targets
    local n = #targets
    if n == 0 then
        return
    end
    local area = ctx.area

    -- Even layout first: which way each split goes, and every window's box.
    local side_by_side, even = {}, {}
    local rest = area
    for i = 1, n - 1 do
        side_by_side[i] = rest.w >= rest.h
        even[i], rest = split(rest, side_by_side[i], 0.5)
    end
    even[n] = rest

    -- The window to grow: the one recorded for this workspace, if it is small.
    local z
    local ws = workspace_id(ctx)
    local address = enabled and ws and grown[ws]
    if address and n > 1 then
        for i, t in ipairs(targets) do
            if t.window and t.window.address == address then
                z = i
                break
            end
        end
    end
    if z and even[z].w >= area.w * SMALL and even[z].h >= area.h * SMALL then
        z = nil
    end

    -- Split i puts window i on one side and windows i+1..n on the other, so
    -- the splits around window z are 1..z. At each, z's side gets `share`;
    -- at its own split (z on the first side) it gets `own`, a little more,
    -- so the edge on that side does not move in.
    local share = { [true] = 0.5, [false] = 0.5 }
    local own   = { [true] = 0.5, [false] = 0.5 }
    if z then
        for _, axis in ipairs({ true, false }) do
            local goal = axis and GROW_W or GROW_H
            local before, total = 0, 0
            for i = 1, math.min(z, n - 1) do
                if side_by_side[i] == axis then
                    total = total + 1
                    if i < z then
                        before = before + 1
                    end
                end
            end
            if total > 0 then
                local s = math.min(MAX_SHARE, math.max(0.5, goal ^ (1 / total)))
                share[axis] = s
                if s > 0.5 then
                    own[axis] = math.max(s, 1 - 0.5 ^ (before + 1) / s ^ before)
                end
            end
        end
    end

    rest = area
    for i = 1, n do
        local box
        if i == n then
            box = rest
        else
            local axis = side_by_side[i]
            local ratio = 0.5
            if z and i < z then
                ratio = 1 - share[axis]
            elseif z and i == z then
                ratio = own[axis]
            end
            box, rest = split(rest, axis, ratio)
        end
        targets[i]:place(box)
    end
end

local function layout_msg(ctx, msg)
    local ws = workspace_id(ctx)
    if msg == "grow" then
        local window = hl.get_active_window()
        if ws and window and not window.floating then
            grown[ws] = window.address
        end
        return true
    elseif msg == "reset" then
        if ws then
            grown[ws] = nil
        end
        return true
    elseif msg == "toggle" then
        enabled = not enabled
        hl.notification.create({
            text = enabled and "Hover to grow: on" or "Hover to grow: off",
            timeout = 1500,
        })
        return true
    end
    return false
end

hl.layout.register(NAME, { recalculate = recalculate, layout_msg = layout_msg })

-- Focus follows the mouse, so resting on a window focuses it; once it has
-- stayed focused for GROW_DELAY_MS, grow it.
hl.on("window.active", function()
    waiting = waiting + 1
    local mine = waiting
    if timer then
        timer:set_enabled(false)
    end
    timer = hl.timer(function()
        if mine ~= waiting or not enabled then
            return
        end
        local window = hl.get_active_window()
        if not window or window.floating or (window.fullscreen or 0) ~= 0 then
            return
        end
        local ws = window.workspace
        if not ws or ws.tiled_layout ~= "lua:" .. NAME or grown[ws.id] == window.address then
            return
        end
        hl.dispatch(hl.dsp.layout("grow"))
    end, { timeout = GROW_DELAY_MS, type = "oneshot" })
end)
