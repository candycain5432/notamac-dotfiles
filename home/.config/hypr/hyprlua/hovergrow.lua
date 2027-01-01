-- Hover-to-grow tiling: the "lua:hovergrow" layout set in general.lua.
--
-- Windows tile like dwindle (with preserve_split): a new window splits the
-- focused one in two, side by side if it is wider than tall, else stacked,
-- and goes in the half the mouse is in. Rest the mouse on a small window (or
-- focus it from the keyboard) for GROW_DELAY_MS and it grows where it is;
-- rest on another for as long and the first shrinks back. A grown window
-- always still covers the spot it had, so the mouse stays on it. SUPER+J
-- turns growing off and on. To go back to plain dwindle, set
-- layout = "dwindle" in general.lua.
--
-- SUPER + left-drag a tiled window onto another to move it, as in dwindle:
-- the window it is let go on splits in two and it takes the half the mouse is
-- in; the other windows stay where they are. A drag that barely moves puts it
-- back where it was. A window you drop or move does not grow until the mouse
-- has been on another window. SUPER + SHIFT + arrows (keybinds.lua) move a
-- window the same way: into the neighbour on that side, or across the split
-- it shares with a single window.
--
-- SUPER + right-drag a tiled window to resize it: the edge on the side of the
-- window the cursor is on follows the mouse (the other edge, if that side is the
-- screen's edge). The sizes you drag to are what windows shrink back to; a
-- small window still grows over them when you rest on it. A resize starts
-- from what is on screen, so a grown window you drag keeps its size.
-- Lua layouts get no resize or drop events from Hyprland, so this file does
-- that itself; floating windows still use the built-in drag and resize.
--
-- A config reload starts this file afresh, so the layout is written to
-- STATE_FILE just before and read back after: windows keep their places.

local GROW_DELAY_MS = 1000 -- how long to rest on a window before it grows
local SMALL         = 0.5  -- only windows narrower or shorter than this share of the screen grow
local GROW_W        = 0.55 -- a grown window gets at least this share of the screen's width
local GROW_H        = 0.6  -- ... and of its height
local MAX_SHARE     = 0.75 -- but at most this much of each split it is in, so its neighbours stay visible
local MIN_SIZE      = 80   -- a resize leaves each side of a split at least this many pixels
local DRAG_POLL_MS  = 16   -- how often a resize follows the mouse
local CLICK_PX      = 8    -- a move drag shorter than this puts the window back where it was

local NAME       = "hovergrow"
local STATE_FILE = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/hyprland-hovergrow-state.lua"

local enabled = true
local grown   = {} -- workspace id -> address of the window grown there
local waiting = 0  -- bumped on every focus change; a timer from an older one does nothing
local timer
local no_grow      -- a window just dropped or moved: it does not grow until focus has left it

-- Each workspace's windows are the leaves of a split tree, as in dwindle. A
-- leaf is { address = "0x..." }; a split is { side_by_side = true or false,
-- ratio = the first part's share, first = node, second = node }. Every node
-- but the root has `up`, its split.
local trees     = {} -- workspace id -> root of its tree
local seen      = {} -- workspace id -> its windows' addresses in Hyprland's order, at the last layout
local placed    = {} -- workspace id -> the last layout: area, root, boxes and ratios on screen
local restoring = {} -- workspace name -> saved tree that windows coming back take their places from
local drag           -- the resize in progress: where it started and the edges it moves
local drag_timer
local dragging       -- the tiled window being moved with SUPER + left-drag: where it started, the tree then

-- ── the tree ────────────────────────────────────────────────────────────────

local function leaf(address)
    return { address = address }
end

local function join(side_by_side, ratio, first, second)
    local node = { side_by_side = side_by_side, ratio = ratio, first = first, second = second }
    first.up, second.up = node, node
    return node
end

local function each_leaf(node, fn)
    if not node then
        return
    end
    if node.address then
        fn(node)
    else
        each_leaf(node.first, fn)
        each_leaf(node.second, fn)
    end
end

local function find_leaf(root, address)
    local found
    each_leaf(root, function(l)
        if l.address == address then
            found = l
        end
    end)
    return found
end

-- A copy of the tree with only the windows in `present` (all, if nil).
local function prune(node, present)
    if not node then
        return nil
    end
    if node.address then
        return (not present or present[node.address]) and leaf(node.address) or nil
    end
    local a, b = prune(node.first, present), prune(node.second, present)
    if a and b then
        return join(node.side_by_side, node.ratio, a, b)
    end
    return a or b
end

-- Take leaf l out; its sibling takes their split's place. Returns the root.
local function remove_leaf(root, l)
    local parent = l.up
    if not parent then
        return nil -- it was the root
    end
    local sibling = parent.first == l and parent.second or parent.first
    local grand = parent.up
    sibling.up, l.up = grand, nil
    if not grand then
        return sibling
    end
    if grand.first == parent then
        grand.first = sibling
    else
        grand.second = sibling
    end
    return root
end

-- Split leaf `target` in two: it and `new`, new in the first part if `first`.
local function split_leaf(root, target, new, side_by_side, first)
    local parent = target.up
    local node
    if first then
        node = join(side_by_side, 0.5, new, target)
    else
        node = join(side_by_side, 0.5, target, new)
    end
    node.up = parent
    if not parent then
        return node
    end
    if parent.first == target then
        parent.first = node
    else
        parent.second = node
    end
    return root
end

-- ── where things go ─────────────────────────────────────────────────────────

-- Cut box in two, side by side or stacked; the first part gets `ratio` of it.
local function cut(box, side_by_side, ratio)
    if side_by_side then
        local w = box.w * ratio
        return { x = box.x, y = box.y, w = w, h = box.h },
               { x = box.x + w, y = box.y, w = box.w - w, h = box.h }
    end
    local h = box.h * ratio
    return { x = box.x, y = box.y, w = box.w, h = h },
           { x = box.x, y = box.y + h, w = box.w, h = box.h - h }
end

-- Every node's box, splits cut by ratio_of(split).
local function boxes_of(root, area, ratio_of)
    local out = {}
    local function walk(node, box)
        out[node] = box
        if not node.address then
            local a, b = cut(box, node.side_by_side, ratio_of(node))
            walk(node.first, a)
            walk(node.second, b)
        end
    end
    if root then
        walk(root, area)
    end
    return out
end

-- Ratios that give leaf z at least GROW_W x GROW_H of the area while it
-- still covers `old`, its box at rest. Each split it is in gives it at most
-- MAX_SHARE, unless it had more already.
local function grow_ratios(area, z, old)
    local ratios = {}
    local path = {} -- the splits above z, from the root down, and which side z is on
    local node = z
    while node.up do
        table.insert(path, 1, { split = node.up, first = node.up.first == node })
        node = node.up
    end
    for _, axis in ipairs({ true, false }) do
        local size = axis and area.w or area.h
        local goal = (axis and GROW_W or GROW_H) * size
        local have = axis and old.w or old.h
        local splits = {}
        for _, p in ipairs(path) do
            if p.split.side_by_side == axis then
                splits[#splits + 1] = p
            end
        end
        if #splits > 0 and have < goal then
            local k = (goal / have) ^ (1 / #splits)
            local lo = axis and area.x or area.y -- z's stretch of this axis, going down
            local hi = lo + size
            local old_lo = axis and old.x or old.y
            local old_hi = old_lo + have
            for _, p in ipairs(splits) do
                local len = hi - lo
                local share = p.first and p.split.ratio or 1 - p.split.ratio
                share = math.max(share, math.min(MAX_SHARE, share * k))
                -- and still reach the far side of where it was
                if p.first then
                    share = math.min(1, math.max(share, (old_hi - lo) / len))
                    hi = lo + share * len
                    ratios[p.split] = share
                else
                    share = math.min(1, math.max(share, (hi - old_lo) / len))
                    lo = hi - share * len
                    ratios[p.split] = 1 - share
                end
            end
        end
    end
    return ratios
end

-- Lay out tree `root` in `area` on workspace ws, growing the window grown there.
local function arrange(ws, root, area)
    local layout = { area = area, root = root, boxes = {}, ratios = {}, leaves = {} }
    if not root then
        return layout
    end
    each_leaf(root, function(l)
        layout.leaves[l.address] = l
    end)
    local address = enabled and ws and grown[ws]
    local z = address and not root.address and layout.leaves[address]
    if z then
        local resting = boxes_of(root, area, function(split) return split.ratio end)
        local b = resting[z]
        if b.w < area.w * SMALL or b.h < area.h * SMALL then
            layout.ratios = grow_ratios(area, z, b)
        end
    end
    local ratios = layout.ratios
    layout.boxes = boxes_of(root, area, function(split) return ratios[split] or split.ratio end)
    return layout
end

-- The window nearest point (x, y) in `layout`.
local function closest_leaf(layout, x, y)
    local best, best_d
    each_leaf(layout.root, function(l)
        local b = layout.boxes[l]
        local dx = math.max(b.x - x, 0, x - (b.x + b.w))
        local dy = math.max(b.y - y, 0, y - (b.y + b.h))
        local d = dx * dx + dy * dy
        if not best or d < best_d then
            best, best_d = l, d
        end
    end)
    return best
end

-- Put window `address` in the tree as dwindle does: split the focused window,
-- or the one nearest the mouse if that is the one coming in (a drag) or not
-- here; side by side if it is wider than tall, the new one in the half the
-- mouse is in. `point` stands in for the mouse and always picks the window;
-- `force` = { side_by_side, first } sets how it splits.
local function insert(ws, root, area, address, point, force)
    local new = leaf(address)
    if not root then
        return new
    end
    local shown = arrange(ws, root, area)
    local target
    if not point and not (dragging and dragging.address == address) then
        local active = hl.get_active_window()
        if active and active.address ~= address and not active.floating then
            target = shown.leaves[active.address]
        end
    end
    local at = point or hl.get_cursor_pos() or { x = area.x + area.w / 2, y = area.y + area.h / 2 }
    target = target or closest_leaf(shown, at.x, at.y)
    local b = shown.boxes[target]
    local side_by_side, first
    if force then
        side_by_side, first = force.side_by_side, force.first
    else
        side_by_side = b.w > b.h
        if side_by_side then
            first = at.x < b.x + b.w / 2
        else
            first = at.y < b.y + b.h / 2
        end
    end
    return split_leaf(root, target, new, side_by_side, first)
end

local function workspace_of(ctx)
    for _, t in ipairs(ctx.targets) do
        if t.window and t.window.workspace then
            return t.window.workspace
        end
    end
end

-- A workspace's key in the tables above: its id, or its name for a special
-- workspace (the scratchpad), whose id Hyprland's Lua API gives as nil.
local function key_of(ws)
    return ws and (ws.id or ws.name)
end

local function workspace_id(ctx)
    return key_of(workspace_of(ctx))
end

local function recalculate(ctx)
    local targets = ctx.targets
    local n = #targets
    if n == 0 then
        return
    end
    local area = { x = ctx.area.x, y = ctx.area.y, w = ctx.area.w, h = ctx.area.h }
    local addresses, present = {}, {}
    for i, t in ipairs(targets) do
        addresses[i] = t.window and t.window.address or ("target " .. i)
        present[addresses[i]] = true
    end
    local workspace = workspace_of(ctx)
    local ws = key_of(workspace)
    local name = workspace and workspace.name

    local root
    local saved = name and restoring[name]
    if saved then
        -- Windows coming back (after a reload or show desktop) take their old places.
        root = prune(saved, present)
        local all = true
        each_leaf(saved, function(l)
            if not present[l.address] then
                all = false
            end
        end)
        if all then
            restoring[name] = nil
        end
    elseif ws and trees[ws] then
        root = trees[ws]
        -- The same windows in another order: Hyprland swapped some (a swap
        -- dispatcher, a group changing tabs). Each takes the place of the one
        -- that was at its index.
        local before = seen[ws]
        if before and #before == n then
            local moves = {}
            for i = 1, n do
                if before[i] ~= addresses[i] then
                    local l = find_leaf(root, before[i])
                    if l then
                        moves[#moves + 1] = { l, addresses[i] }
                    end
                end
            end
            for _, m in ipairs(moves) do
                m[1].address = m[2]
            end
        end
        -- Windows that left: their sibling takes their place.
        local gone = {}
        each_leaf(root, function(l)
            if not present[l.address] then
                gone[#gone + 1] = l
            end
        end)
        for _, l in ipairs(gone) do
            root = remove_leaf(root, l)
        end
    end

    -- A window being dragged comes back: let go where it started, it goes
    -- back to its old place; anywhere else, it splits the window it is on.
    if dragging and dragging.ws == ws and present[dragging.address] and not find_leaf(root, dragging.address) then
        local cursor = hl.get_cursor_pos()
        if cursor and dragging.tree and math.abs(cursor.x - dragging.x) + math.abs(cursor.y - dragging.y) < CLICK_PX then
            root = prune(dragging.tree, present)
        end
    end

    for _, address in ipairs(addresses) do
        if not find_leaf(root, address) then
            if dragging and dragging.address == address then
                no_grow = address
                if ws and grown[ws] == address then
                    grown[ws] = nil
                end
            end
            root = insert(ws, root, area, address)
        end
    end

    local layout = arrange(ws, root, area)
    for i, t in ipairs(targets) do
        local b = layout.boxes[layout.leaves[addresses[i]]]
        if b then
            t:place(b)
        end
    end
    if ws then
        trees[ws], seen[ws] = root, addresses
        layout.name = name
        placed[ws] = layout
    end
end

-- ── resizing ────────────────────────────────────────────────────────────────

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
    -- An open scratchpad is what has the focus, but get_active_workspace still
    -- gives the workspace under it.
    local active = hl.get_active_special_workspace() or hl.get_active_workspace()
    if active and key_of(active) ~= drag.ws then
        return -- the mouse is on another screen; layout messages would go there
    end
    drag.last_x, drag.last_y = cursor.x, cursor.y
    for _, e in ipairs(drag.edges) do
        if e.length > 2 * MIN_SIZE then
            local at = e.edge + (e.axis and cursor.x - drag.x or cursor.y - drag.y) - e.from
            e.split.ratio = math.min(e.length - MIN_SIZE, math.max(MIN_SIZE, at)) / e.length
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
    local z = last.leaves[window.address]
    if not z then
        return
    end

    -- Keep what is on screen: a grown window keeps its size, as if resized.
    for split, ratio in pairs(last.ratios) do
        split.ratio = ratio
    end
    grown[ws] = nil

    -- On each axis, move the edge on the cursor's side of the window: its
    -- near edge is made by the nearest split above it this way that it is
    -- the second part of, its far edge by the nearest it is the first part
    -- of; an edge with no split is the screen's.
    local box = last.boxes[z]
    local edges = {}
    for _, axis in ipairs({ true, false }) do
        local near, far
        local node = z
        while node.up do
            local split = node.up
            if split.side_by_side == axis then
                if split.second == node then
                    near = near or split
                else
                    far = far or split
                end
            end
            node = split
        end
        local before_middle
        if axis then
            before_middle = cursor.x < box.x + box.w / 2
        else
            before_middle = cursor.y < box.y + box.h / 2
        end
        local split
        if before_middle then
            split = near or far
        else
            split = far or near
        end
        if split then
            local b = last.boxes[split]
            local from   = axis and b.x or b.y
            local length = axis and b.w or b.h
            edges[#edges + 1] = {
                axis = axis, split = split,
                from = from, length = length, edge = from + split.ratio * length,
            }
        end
    end
    if #edges == 0 then
        return
    end

    drag = { ws = ws, x = cursor.x, y = cursor.y, edges = edges }
    drag_timer = hl.timer(follow_mouse, { timeout = DRAG_POLL_MS, type = "repeat" })
end

-- ── moving with the keyboard ────────────────────────────────────────────────

-- Move the focused window one way (l, r, u or d), as dwindle's movewindow:
-- take it out and put it back into the window just past its edge that way.
-- Moving across the split it shares with a single window changes sides with it.
local function move_window(ctx, dir)
    local ws = workspace_id(ctx)
    local last = ws and placed[ws]
    local root = ws and trees[ws]
    local window = hl.get_active_window()
    if not (last and root and window) then
        return
    end
    local z = last.leaves[window.address]
    if not (z and z.up) then
        return
    end
    local b = last.boxes[z]
    local point
    if dir == "l" then
        point = { x = b.x - 1, y = b.y + b.h / 2 }
    elseif dir == "r" then
        point = { x = b.x + b.w + 1, y = b.y + b.h / 2 }
    elseif dir == "u" then
        point = { x = b.x + b.w / 2, y = b.y - 1 }
    elseif dir == "d" then
        point = { x = b.x + b.w / 2, y = b.y + b.h + 1 }
    else
        return
    end

    local split = z.up
    local sibling = split.first == z and split.second or split.first
    local across = dir == "l" or dir == "r"
    local toward_first = dir == "l" or dir == "u"
    local force
    if sibling.address and split.side_by_side == across and (split.second == z) == toward_first then
        force = { side_by_side = across, first = toward_first }
    end

    if grown[ws] == window.address then
        grown[ws] = nil
    end
    no_grow = window.address
    root = insert(ws, remove_leaf(root, z), last.area, window.address, point, force)
    trees[ws] = root

    -- Keep the mouse on the window if it was on it, as Hyprland's own move does.
    local cursor = hl.get_cursor_pos()
    if cursor and cursor.x >= b.x and cursor.x < b.x + b.w and cursor.y >= b.y and cursor.y < b.y + b.h then
        local now = arrange(ws, root, last.area)
        local nb = now.boxes[now.leaves[window.address]]
        if nb then
            local x = nb.x + (cursor.x - b.x) / b.w * nb.w
            local y = nb.y + (cursor.y - b.y) / b.h * nb.h
            hl.timer(function()
                hl.dispatch(hl.dsp.cursor.move({ x = x, y = y }))
            end, { timeout = 1, type = "oneshot" })
        end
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
    elseif msg == "refresh" then
        return true
    elseif msg == "resize_start" then
        start_resize(ctx)
        return true
    elseif msg == "resize_stop" then
        stop_resize()
        return true
    elseif msg:match("^move [lrud]$") then
        move_window(ctx, msg:sub(6))
        return true
    elseif msg == "even" then
        -- forget the resizes of this workspace's windows
        local function even(node)
            if node and not node.address then
                node.ratio = 0.5
                even(node.first)
                even(node.second)
            end
        end
        even(ws and trees[ws])
        if ws then
            grown[ws] = nil
        end
        return true
    end
    return false
end

hl.layout.register(NAME, { recalculate = recalculate, layout_msg = layout_msg })

-- ── mouse ───────────────────────────────────────────────────────────────────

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

-- SUPER + left button down on a tiled window: Hyprland's drag (keybinds.lua,
-- bound after this, so it runs after this) floats the window while it is
-- dragged and gives it back to this layout when it is let go, which happens
-- before the release below runs. Note which window it is and where it was,
-- so recalculate can put it where it is let go.
hl.bind("SUPER + mouse:272", function()
    dragging = nil
    local window = hl.get_active_window()
    local ws = window and window.workspace
    local cursor = hl.get_cursor_pos()
    if window and cursor and not window.floating and (window.fullscreen or 0) == 0
        and ws and ws.tiled_layout == "lua:" .. NAME then
        dragging = {
            address = window.address, ws = key_of(ws), x = cursor.x, y = cursor.y,
            tree = prune(trees[key_of(ws)]),
        }
    end
end)
hl.bind("SUPER + mouse:272", function()
    dragging = nil
end, { release = true, ignore_mods = true, non_consuming = true })

-- ── growing ─────────────────────────────────────────────────────────────────

-- Focus follows the mouse, so resting on a window focuses it; once it has
-- stayed focused for GROW_DELAY_MS, grow it. Not while resizing or moving:
-- the mouse crosses other windows then.
hl.on("window.active", function()
    waiting = waiting + 1
    local mine = waiting
    if timer then
        timer:set_enabled(false)
    end
    local active = hl.get_active_window()
    if no_grow and not (active and active.address == no_grow) then
        no_grow = nil
    end
    if drag then
        return
    end
    timer = hl.timer(function()
        if mine ~= waiting or not enabled or drag or dragging then
            return
        end
        local window = hl.get_active_window()
        if not window or window.floating or (window.fullscreen or 0) ~= 0 or window.address == no_grow then
            return
        end
        local ws = window.workspace
        if not ws or ws.tiled_layout ~= "lua:" .. NAME or grown[key_of(ws)] == window.address then
            return
        end
        hl.dispatch(hl.dsp.layout("grow"))
    end, { timeout = GROW_DELAY_MS, type = "oneshot" })
end)

-- ── surviving a reload ──────────────────────────────────────────────────────

local function serialize(node)
    if node.address then
        return string.format("{address=%q}", node.address)
    end
    return string.format("{side_by_side=%s,ratio=%.17g,first=%s,second=%s}",
        tostring(node.side_by_side), node.ratio, serialize(node.first), serialize(node.second))
end

hl.on("config.unload", function()
    local saved, kept = {}, {}
    for ws, layout in pairs(placed) do
        if trees[ws] and layout.name then
            saved[#saved + 1] = string.format("[%q]=%s", layout.name, serialize(trees[ws]))
        end
    end
    for ws, address in pairs(grown) do
        -- a number, or a special workspace's name (see key_of)
        local key = type(ws) == "number" and string.format("%d", ws) or string.format("%q", ws)
        kept[#kept + 1] = string.format("[%s]=%q", key, address)
    end
    local f = io.open(STATE_FILE, "w")
    if f then
        f:write(string.format("return {time=%d,enabled=%s,trees={%s},grown={%s}}",
            os.time(), tostring(enabled), table.concat(saved, ","), table.concat(kept, ",")))
        f:close()
    end
end)

-- Read back what the last reload saved. Windows come back to this layout one
-- by one after a reload; until all of a workspace's have (or a few seconds
-- pass), each takes its saved place.
do
    local f = io.open(STATE_FILE, "r")
    if f then
        local text = f:read("a")
        f:close()
        os.remove(STATE_FILE)
        local chunk = load(text, "=hovergrow state", "t", {})
        local ok, state = false, nil
        if chunk then
            ok, state = pcall(chunk)
        end
        if ok and type(state) == "table" and os.time() - (state.time or 0) < 60 then
            if type(state.enabled) == "boolean" then
                enabled = state.enabled
            end
            local mine = {}
            for name, tree in pairs(state.trees or {}) do
                restoring[name] = tree
                mine[name] = tree
            end
            for ws, address in pairs(state.grown or {}) do
                grown[ws] = address
            end
            hl.timer(function()
                for name, tree in pairs(mine) do
                    if restoring[name] == tree then
                        restoring[name] = nil
                    end
                end
            end, { timeout = 5000, type = "oneshot" })
        end
    end
end

-- For show desktop (showdesktop.lua): save(ws id) copies a workspace's tree;
-- restore(name, tree) makes windows coming back to workspace `name` take
-- their places from it, until all are back or restore(name, nil).
return {
    save = function(ws)
        return prune(trees[ws])
    end,
    restore = function(name, tree)
        restoring[name] = tree
    end,
    order = function(ws)
        local out = {}
        each_leaf(trees[ws], function(l)
            out[#out + 1] = l.address
        end)
        return out
    end,
}
