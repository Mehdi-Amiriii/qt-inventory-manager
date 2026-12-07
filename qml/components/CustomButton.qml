import QtQuick
import QtQuick.Layouts
import "../" as App

// Primary/secondary action button with optional icon, hover + press motion.
// API is backwards compatible with the original CustomButton.
Rectangle {
    id: root
    property string text: ""
    property string iconGlyph: ""
    property color normalColor: App.Theme.primary
    property color hoverColor: App.Theme.primaryHover
    property color pressedColor: App.Theme.primaryPressed
    property color textColor: (normalColor === App.Theme.neutralBg) ? App.Theme.textMain : "#ffffff"
    property color borderColor: "transparent"
    property int borderWidth: 0
    // Brand gradient for the default (primary) button.
    property bool gradientFill: normalColor === App.Theme.primary
    property int fontSize: 13
    // NOTE: 'enabled' is intentionally NOT redeclared here - Rectangle
    // (via QQuickItem) already provides it.

    signal clicked()

    readonly property bool hovered: mouseArea.containsMouse
    readonly property bool pressed: mouseArea.pressed

    Layout.preferredHeight: 42
    implicitWidth: contentRow.implicitWidth + 32
    implicitHeight: 42
    radius: App.Theme.radiusMedium
    border.color: root.borderColor
    border.width: root.borderWidth
    opacity: root.enabled ? 1.0 : 0.45
    scale: mouseArea.pressed ? 0.96 : 1.0

    color: !root.enabled ? root.normalColor
           : mouseArea.pressed ? root.pressedColor
           : (mouseArea.containsMouse ? root.hoverColor : root.normalColor)

    Behavior on color { ColorAnimation { duration: App.Theme.animFast } }
    Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutQuad } }
    Behavior on opacity { NumberAnimation { duration: App.Theme.animFast } }

    // Gradient sheen for primary buttons
    Rectangle {
        anchors.fill: parent
        radius: root.radius
        visible: root.gradientFill
        opacity: mouseArea.containsMouse ? 1.0 : 0.92
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: mouseArea.pressed ? App.Theme.primaryPressed : App.Theme.primary }
            GradientStop { position: 1.0; color: mouseArea.pressed ? Qt.darker(App.Theme.primaryEnd, 1.15) : App.Theme.primaryEnd }
        }
        Behavior on opacity { NumberAnimation { duration: App.Theme.animFast } }
    }

    // Soft top highlight
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 1
        height: parent.height / 2
        radius: root.radius
        color: "#ffffff"
        opacity: mouseArea.containsMouse ? 0.08 : 0.04
        Behavior on opacity { NumberAnimation { duration: App.Theme.animFast } }
    }

    RowLayout {
        id: contentRow
        anchors.centerIn: parent
        spacing: 6

        Icon {
            visible: root.iconGlyph !== ""
            glyph: root.iconGlyph
            size: 18
            color: root.textColor
        }
        Text {
            visible: root.text !== ""
            text: root.text
            color: root.textColor
            font.pixelSize: root.fontSize
            font.weight: Font.DemiBold
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabled
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
    }
}
