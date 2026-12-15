import QtQuick
import QtQuick.Layouts
import qs.services
import qs.components

// Current weather (°F) and a 4-day outlook, from lickintosh's WeatherState.
ColumnLayout {
    id: w
    property var st
    spacing: 10

    function f(c) { return Math.round(c * 9 / 5 + 32) }
    function dayName(iso, i) {
        if (i === 0) return "Today"
        var p = String(iso).split("-")
        var d = new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2]))
        return d.toLocaleDateString(Qt.locale("en_US"), "ddd")
    }

    DashHeader {
        Layout.fillWidth: true
        st: w.st
        title: "Weather"
        trailing: WeatherState.city
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 12

        DashText {
            st: w.st
            text: WeatherState.available ? w.f(WeatherState.tempC) + "°" : "--°"
            color: w.st.mint
            font.family: w.st.display
            font.pixelSize: 46
            font.weight: Font.Bold
            renderType: Text.QtRendering
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            DashText {
                Layout.fillWidth: true
                st: w.st
                text: WeatherState.available ? I18n.tr(WeatherState.description) : "Loading weather…"
                font.pixelSize: 13
                font.weight: Font.Medium
            }
            DashText {
                Layout.fillWidth: true
                st: w.st
                visible: WeatherState.available
                text: "Feels " + w.f(WeatherState.feelsLikeC) + "° · Humidity " + WeatherState.humidity + "%"
                color: w.st.ink3
                font.pixelSize: 11
            }
        }
        CFVI {
            visible: WeatherState.available
            Layout.preferredWidth: 30
            Layout.preferredHeight: 30
            Layout.alignment: Qt.AlignVCenter
            icon: WeatherState.iconFile
            size: 30
            color: w.st.ink
        }
    }

    RowLayout {
        visible: WeatherState.forecast.length > 0
        spacing: 24
        Repeater {
            model: WeatherState.forecast.slice(0, 4)
            delegate: ColumnLayout {
                id: day
                required property var modelData
                required property int index
                spacing: 1
                DashText {
                    st: w.st
                    text: w.dayName(day.modelData.date, day.index)
                    color: w.st.ink3
                    font.pixelSize: 10
                }
                Row {
                    spacing: 4
                    DashText {
                        id: hi
                        st: w.st
                        text: w.f(day.modelData.tempMax) + "°"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }
                    DashText {
                        anchors.baseline: hi.baseline
                        st: w.st
                        text: w.f(day.modelData.tempMin) + "°"
                        color: w.st.ink3
                        font.pixelSize: 11
                    }
                }
            }
        }
    }
}
