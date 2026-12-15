import QtQuick

// Text with the dashboard's defaults: white ink, Inter, and a 1px drop shadow
// so it stays readable on bright wallpapers.
Text {
    property var st
    color: st ? st.ink : "#ffffff"
    font.family: st ? st.font : "Inter"
    font.pixelSize: 12
    style: Text.Raised
    styleColor: st ? st.shadow : "transparent"
    renderType: Text.NativeRendering
    elide: Text.ElideRight
    maximumLineCount: 1
}
