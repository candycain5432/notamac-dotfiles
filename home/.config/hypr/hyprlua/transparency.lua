-- Written by Settings -> Transparency (lickintosh tools/transparency.py).
-- Change the values there: this file is rewritten on every change.
-- Loaded by rules.lua, and run again live with hyprctl eval (with a new tag,
-- because rule names must be unique); the previous rules are switched off first.
local tag = _G.lickintosh_tp_tag or ""
for _, r in ipairs(_G.lickintosh_tp or {}) do pcall(function() r:set_enabled(false) end) end
_G.lickintosh_tp = {}

local function opacity(id, class, focused, unfocused)
    table.insert(_G.lickintosh_tp, hl.window_rule({
        name = "lickintosh-tp-" .. id .. tag,
        match = { class = class },
        opacity = focused .. " override " .. unfocused .. " override 1.0 override",
    }))
end

opacity("zen", "^zen$", "0.97", "0.92")
