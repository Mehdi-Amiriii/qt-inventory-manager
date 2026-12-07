import QtQuick
import QtQuick.Controls
import "../" as App

// Compact tinted icon button with a tooltip (used for row actions).
Rectangle {
    id: root
    property string glyph: ""
    property color accent: App.Theme.primary
    property string tooltip: ""
    property int iconSize: 18

    signal clicked()

    implicitWidth: 34
    implicitHeight: 34
    width: implicitWidth
    height: implicitHeight
    radius: App.Theme.radiusSmall + 2
    opacity: root.enabled ? 1.0 : 0.35
    color: !root.enabled ? App.Theme.alpha(root.accent, 0.10)
           : mouseArea.pressed ? App.Theme.alpha(root.accent, 0.40)
           : mouseArea.containsMouse ? App.Theme.alpha(root.accent, 0.26)
           : App.Theme.alpha(root.accent, 0.13)
    scale: mouseArea.pressed ? 0.92 : (mouseArea.containsMouse ? 1.06 : 1.0)

    Behavior on color { ColorAnimation { duration: App.Theme.animFast } }
    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutBack } }

    Icon {
        anchors.centerIn: parent
        glyph: root.glyph
        size: root.iconSize
        color: root.accent
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabled
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
    }

    ToolTip {
        visible: mouseArea.containsMouse && root.tooltip !== ""
        delay: 450
        text: root.tooltip
        contentItem: Text {
            text: root.tooltip
            color: App.Theme.textMain
            font.pixelSize: 12
        }
        background: Rectangle {
            color: App.Theme.panelRaised
            border.color: App.Theme.borderStrong
            radius: 6
        }
    }
}
