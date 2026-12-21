-- Hover-to-grow tiling: the "lua:hovergrow" layout set in general.lua.
--
-- Windows tile like dwindle: each new one splits the space left by the one
-- before it, alternating side by side and stacked. Rest the mouse on a small
-- window (or focus it from the keyboard) for GROW_DELAY_MS and it grows where
-- it is; rest on another window for as long and the first shrinks back.
-- A grown window always still covers the spot it had, so the mouse stays on it.
-- SUPER+J turns growing off and on. To go back to plain dwindle, set
-- layout = "dwindle" in general.lua.
--
-- SUPER + right-drag a tiled window to resize it: the edge on the side of the
-- window the cursor is on follows the mouse (the other edge, if that side is the
-- screen's edge). The sizes you drag to are what windows shrink back to; a
-- small window still grows over them when you rest on it. A resize starts
-- from what is on screen, so a grown window you drag keeps its size.
-- Lua layouts get no resize events from Hyprland, so this file does the
-- dragging itself; floating windows still use the built-in resize.

local GROW_DELAY_MS = 1000 -- how long to rest on a window before it grows
local SMALL         = 0.5  -- only windows narrower or shorter than this share of the screen grow
local GROW_W        = 0.55 -- a grown window gets at least this share of the screen's width
local GROW_H        = 0.6  -- ... and of its height
local MAX_SHARE     = 0.75 -- but at most this much of each split it is in, so its neighbours stay visible
local MIN_SIZE      = 80   -- a resize leaves each side of a split at least this many pixels
local DRAG_POLL_MS  = 16   -- how often a resize follows the mouse

local NAME = "hovergrow"

local enabled = true
local grown   = {} -- workspace id -> address of the window grown there
local waiting = 0  -- bumped on every focus change; a timer from an older one does nothing
local timer

-- Window i owns split i, the one that cuts it off from windows i+1..n.
local ratios = {} -- window address -> its share of its split, set by a resize
local placed = {} -- workspace id -> what recalculate last placed there, for a resize to start from
local drag        -- the resize in progress: where it started and the edges it moves
local drag_timer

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

-- Every window's box for split ratios r, and the box each split cuts
-- (rests[i] is what windows i..n share).
local function boxes(area, side_by_side, r, n)
    local out, rests = {}, {}
    local rest = area
    for i = 1, n do
        rests[i] = rest
        if i == n then
            out[i] = rest
        else
            out[i], rest = split(rest, side_by_side[i], r[i])
        end
    end
    return out, rests
end

-- Change r so window z gets at least GROW_W x GROW_H of the area while still
-- covering `old`, its box before. Each split it is in gives it at most
-- MAX_SHARE, unless it had more already.
local function grow(area, side_by_side, r, n, z, old)
    for _, axis in ipairs({ true, false }) do
        local size  = axis and area.w or area.h
        local start = axis and area.x or area.y
        local goal  = (axis and GROW_W or GROW_H) * size

        -- The splits that set z's size this way: those before it, where z is
        -- on the far side, and its own, where it is on the near side.
        local splits, have = {}, size
        for i = 1, math.min(z, n - 1) do
            if side_by_side[i] == axis then
                splits[#splits + 1] = i
                have = have * (i < z and 1 - r[i] or r[i])
            end
        end

        if #splits > 0 and have < goal then
            local k = (goal / have) ^ (1 / #splits)
            local left = size -- what the splits before z leave for windows z..n
            for _, i in ipairs(splits) do
                local share = i < z and 1 - r[i] or r[i]
                share = math.max(share, math.min(MAX_SHARE, share * k))
                if i < z then
                    r[i] = 1 - share
                    left = left * share
                else
                    -- The far side of each split before z is the area's far
                    -- edge, so z's near edge only moves out; at its own split,
                    -- keep its far edge from moving in.
                    local near    = start + size - left
                    local old_end = axis and old.x + old.w or old.y + old.h
                    r[i] = math.max(share, (old_end - near) / left)
                end
            end
        end
    end
end

local function recalculate(ctx)
    local targets = ctx.targets
    local n = #targets
    if n == 0 then
        return
    end
    local area = ctx.area

    -- Which way each split goes, from the even layout, so a resize never
    -- turns one.
    local side_by_side = {}
    local rest = area
    for i = 1, n - 1 do
        side_by_side[i] = rest.w >= rest.h
        local _
        _, rest = split(rest, side_by_side[i], 0.5)
    end

    -- Each split's ratio: what it was resized to, or half.
    local addresses, r = {}, {}
    for i, t in ipairs(targets) do
        addresses[i] = t.window and t.window.address
    end
    for i = 1, n - 1 do
        r[i] = addresses[i] and ratios[addresses[i]] or 0.5
    end
    local resting = boxes(area, side_by_side, r, n)

    -- The window to grow: the one recorded for this workspace, if it is small.
    local z
    local ws = workspace_id(ctx)
    local address = enabled and ws and grown[ws]
    if address and n > 1 then
        for i = 1, n do
            if addresses[i] == address then
                z = i
                break
            end
        end
    end
    if z and (resting[z].w < area.w * SMALL or resting[z].h < area.h * SMALL) then
        grow(area, side_by_side, r, n, z, resting[z])
    end

    local out, rests = boxes(area, side_by_side, r, n)
    for i = 1, n do
        targets[i]:place(out[i])
    end
    if ws then
        placed[ws] = {
            n = n, addresses = addresses, side_by_side = side_by_side,
            r = r, boxes = out, rests = rests,
        }
    end
end

local function stop_resize()
    if drag_timer then
        drag_timer:set_enabled(false)
        drag_timer = nil
    end
    drag = nil
end

-- Move the dragged edges to follow the mouse.
local function follow_mouse()
    local cursor = hl.get_cursor_pos()
    if not (drag and cursor) or (cursor.x == drag.last_x and cursor.y == drag.last_y) then
        return
    end
    local active = hl.get_active_workspace()
    if active and active.id ~= drag.ws then
        return -- the mouse is on another screen; layout messages would go there
    end
    drag.last_x, drag.last_y = cursor.x, cursor.y
    for _, e in ipairs(drag.edges) do
        if e.length > 2 * MIN_SIZE then
            local at = e.edge + (e.axis and cursor.x - drag.x or cursor.y - drag.y) - e.from
            ratios[e.address] = math.min(e.length - MIN_SIZE, math.max(MIN_SIZE, at)) / e.length
        end
    end
    hl.dispatch(hl.dsp.layout("refresh"))
end

-- Start resizing the focused window (the one under the mouse, as focus
-- follows it) from what is on screen now.
local function start_resize(ctx)
    stop_resize()
    local ws = workspace_id(ctx)
    local last = ws and placed[ws]
    local window = hl.get_active_window()
    local cursor = hl.get_cursor_pos()
    if not (last and window and cursor) or window.floating or (window.fullscreen or 0) ~= 0 then
        return
    end
    local z
    for i = 1, last.n do
        if last.addresses[i] == window.address then
            z = i
        end
    end
    if not z then
        return
    end

    -- Keep what is on screen: a grown window keeps its size, as if resized.
    for i = 1, last.n - 1 do
        if last.addresses[i] then
            ratios[last.addresses[i]] = last.r[i]
        end
    end
    grown[ws] = nil

    -- On each axis, move the edge on the cursor's side of the window. Its
    -- near edge is made by the last split before it that goes this way, its
    -- far edge by its own split; an edge with no split is the screen's.
    local box = last.boxes[z]
    local edges = {}
    for _, axis in ipairs({ true, false }) do
        local near, far
        for i = 1, z - 1 do
            if last.side_by_side[i] == axis then
                near = i
            end
        end
        if z < last.n and last.side_by_side[z] == axis then
            far = z
        end
        local before_middle
        if axis then
            before_middle = cursor.x < box.x + box.w / 2
        else
            before_middle = cursor.y < box.y + box.h / 2
        end
        local i
        if before_middle then
            i = near or far
        else
            i = far or near
        end
        if i and last.addresses[i] then
            local rest = last.rests[i]
            local from   = axis and rest.x or rest.y
            local length = axis and rest.w or rest.h
            edges[#edges + 1] = {
                axis = axis, address = last.addresses[i],
                from = from, length = length, edge = from + last.r[i] * length,
            }
        end
    end
    if #edges == 0 then
        return
    end

    drag = { ws = ws, x = cursor.x, y = cursor.y, edges = edges }
    drag_timer = hl.timer(follow_mouse, { timeout = DRAG_POLL_MS, type = "repeat" })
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
    elseif msg == "refresh" then
        return true
    elseif msg == "resize_start" then
        start_resize(ctx)
        return true
    elseif msg == "resize_stop" then
        stop_resize()
        return true
    elseif msg == "even" then
        -- forget the resizes of this workspace's windows
        for _, t in ipairs(ctx.targets) do
            if t.window then
                ratios[t.window.address] = nil
            end
        end
        if ws then
            grown[ws] = nil
        end
        return true
    end
    return false
end

hl.layout.register(NAME, { recalculate = recalculate, layout_msg = layout_msg })

-- SUPER + right button down on a tiled window starts a resize; letting go of
-- the button ends it, whatever keys are still held then. This runs next to
-- the built-in SUPER + right-drag in keybinds.lua, which resizes floating windows.
hl.bind("SUPER + mouse:273", function()
    local window = hl.get_active_window()
    local ws = window and window.workspace
    if window and not window.floating and ws and ws.tiled_layout == "lua:" .. NAME then
        hl.dispatch(hl.dsp.layout("resize_start"))
    end
end)
hl.bind("SUPER + mouse:273", function()
    if drag then
        stop_resize()
    end
end, { release = true, ignore_mods = true, non_consuming = true })

hl.on("window.close", function(window)
    if window and window.address then
        ratios[window.address] = nil
    end
end)

-- Focus follows the mouse, so resting on a window focuses it; once it has
-- stayed focused for GROW_DELAY_MS, grow it. Not while resizing: the mouse
-- crosses other windows then.
hl.on("window.active", function()
    waiting = waiting + 1
    local mine = waiting
    if timer then
        timer:set_enabled(false)
    end
    if drag then
        return
    end
    timer = hl.timer(function()
        if mine ~= waiting or not enabled or drag then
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

-- For show desktop (showdesktop.lua): a workspace's tiled windows in the
-- order they tile, so they can be put back in the same places.
return {
    order = function(workspace)
        local last = placed[workspace]
        return last and last.addresses or {}
    end,
}
