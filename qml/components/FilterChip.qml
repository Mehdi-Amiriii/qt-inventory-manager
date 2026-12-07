import QtQuick
import QtQuick.Layouts
import "../" as App

// Toggleable pill used for quick filters.
Rectangle {
    id: chip
    property string text: ""
    property string iconGlyph: ""
    property bool checked: false
    property color accent: App.Theme.primary

    signal clicked()

    implicitWidth: row.implicitWidth + 28
    implicitHeight: 36
    Layout.preferredHeight: 36
    radius: height / 2
    color: chip.checked ? App.Theme.alpha(chip.accent, 0.20)
           : (mouseArea.containsMouse ? App.Theme.panelHover : App.Theme.panelBg)
    border.color: chip.checked ? chip.accent
                  : (mouseArea.containsMouse ? App.Theme.borderStrong : App.Theme.border)
    border.width: 1
    scale: mouseArea.pressed ? 0.95 : 1.0

    Behavior on color { ColorAnimation { duration: App.Theme.animFast } }
    Behavior on border.color { ColorAnimation { duration: App.Theme.animFast } }
    Behavior on scale { NumberAnimation { duration: 110 } }

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 6
        Icon {
            visible: chip.iconGlyph !== ""
            glyph: chip.checked ? App.Icons.checkCircle : chip.iconGlyph
            size: 16
            color: chip.checked ? chip.accent : App.Theme.textMuted
        }
        Text {
            text: chip.text
            color: chip.checked ? App.Theme.textMain : App.Theme.textMuted
            font.pixelSize: 13
            font.weight: chip.checked ? Font.DemiBold : Font.Normal
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: chip.clicked()
    }
}
