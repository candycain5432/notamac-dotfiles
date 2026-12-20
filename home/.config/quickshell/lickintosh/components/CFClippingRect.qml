// Wraps Quickshell's built-in ClippingRectangle (same properties).
// The original custom-shader version (CFClippingRect.qml.bak) rendered blank
// here: its mask texture came up null ("Texture t1 is not assigned a valid
// texture provider"), hiding the lock screen avatar, settings previews, etc.
import Quickshell.Widgets

ClippingRectangle {
    color: "transparent"
}
