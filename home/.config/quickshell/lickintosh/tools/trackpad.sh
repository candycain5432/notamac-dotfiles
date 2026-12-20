#!/bin/sh
# Settings -> Trackpad: "Use trackpad while typing" (Hyprland's
# input.touchpad.disable_while_typing, the other way round).
#   trackpad.sh get          prints true if the trackpad works while typing
#   trackpad.sh set true|false   saves it and applies it to the running Hyprland
# The choice is saved in hyprlua/trackpad.lua, which input.lua loads, so it
# survives Hyprland reloads and restarts.
file="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprlua/trackpad.lua"

case "$1" in
get)
    if hyprctl getoption input:touchpad:disable_while_typing | grep -q 'bool: false'; then
        echo true
    else
        echo false
    fi
    ;;
set)
    case "$2" in
    true)  dwt=false ;;
    false) dwt=true ;;
    *) echo "usage: trackpad.sh set true|false" >&2; exit 2 ;;
    esac
    line="hl.config({ input = { touchpad = { disable_while_typing = $dwt } } })"
    {
        echo "-- Written by Settings -> Trackpad (lickintosh tools/trackpad.sh)."
        echo "-- Change it there: this file is rewritten on every change. Loaded by input.lua."
        echo "$line"
    } > "$file.tmp" && mv "$file.tmp" "$file" || exit 1
    hyprctl eval "$line" >/dev/null
    ;;
*)
    echo "usage: trackpad.sh get | set true|false" >&2
    exit 2
    ;;
esac
