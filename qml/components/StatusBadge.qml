import QtQuick
import QtQuick.Layouts
import "../" as App

// Small coloured pill: "ناموجود", "موجودی کم", "لپ‌تاپ", ...
Rectangle {
    id: badge
    property string text: ""
    property string iconGlyph: ""
    property color accent: App.Theme.info
    property bool pulse: false

    implicitWidth: row.implicitWidth + 16
    implicitHeight: 22
    radius: 11
    color: App.Theme.alpha(badge.accent, 0.15)
    border.color: App.Theme.alpha(badge.accent, 0.35)

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 4

        Rectangle {
            visible: badge.iconGlyph === ""
            Layout.preferredWidth: 6
            Layout.preferredHeight: 6
            radius: 3
            color: badge.accent

            SequentialAnimation on opacity {
                running: badge.pulse
                loops: Animation.Infinite
                NumberAnimation { from: 1; to: 0.25; duration: 700; easing.type: Easing.InOutSine }
                NumberAnimation { from: 0.25; to: 1; duration: 700; easing.type: Easing.InOutSine }
            }
        }
        Icon {
            visible: badge.iconGlyph !== ""
            glyph: badge.iconGlyph
            size: 13
            color: badge.accent
        }
        Text {
            text: badge.text
            color: badge.accent
            font.pixelSize: 11
            font.weight: Font.DemiBold
        }
    }
}
