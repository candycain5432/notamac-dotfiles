import QtQuick
import QtQuick.Effects

// Soft dark halo behind a dashboard column so text stays readable on bright
// wallpapers. Only re-rendered when the column's content changes.
MultiEffect {
    shadowEnabled: true
    shadowColor: "#000000"
    shadowOpacity: 1.0
    shadowBlur: 0.35
    blurMax: 16
    shadowVerticalOffset: 1
    shadowHorizontalOffset: 0
}
