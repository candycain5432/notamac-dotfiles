
require("hyprlua/animations")
require("hyprlua/autostart")
require("hyprlua/decoration")
require("hyprlua/env")
require("hyprlua/hovergrow")
require("hyprlua/general")
require("hyprlua/input")
require("hyprlua/keybinds")
require("hyprlua/misc")
require("hyprlua/monitors")
require("hyprlua/plugins")
require("hyprlua/programs")
require("hyprlua/rules")

-- This machine only (not in git): see templates/hypr-local.lua in the dotfiles.
pcall(require, "hyprlua/local")
