import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import "../" as App

// Modal dialog with the app's look: icon header, close button, soft shadow,
// dimmed backdrop and a scale/fade entrance. Assign `contentItem` as usual.
Dialog {
    id: dialog
    property string iconGlyph: App.Icons.info
    property color accent: App.Theme.primary

    modal: true
    padding: 22
    topPadding: 8
    x: parent ? (parent.width - width) / 2 : 0
    y: parent ? (parent.height - height) / 2 : 0

    header: Item {
        implicitHeight: 70

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 18
            anchors.rightMargin: 22
            anchors.topMargin: 14
            spacing: 12

            Rectangle {
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                radius: 12
                color: App.Theme.alpha(dialog.accent, 0.16)
                Icon {
                    anchors.centerIn: parent
                    glyph: dialog.iconGlyph
                    size: 22
                    color: dialog.accent
                }
            }
            Text {
                text: dialog.title
                color: App.Theme.textMain
                font.pixelSize: 17
                font.weight: Font.Bold
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignLeft
                elide: Text.ElideRight
            }
            IconButton {
                glyph: App.Icons.close
                accent: App.Theme.textMuted
                iconSize: 18
                implicitWidth: 32
                implicitHeight: 32
                onClicked: dialog.close()
            }
        }
    }

    background: Item {
        RectangularShadow {
            anchors.fill: bgRect
            radius: bgRect.radius
            blur: 40
            spread: 2
            offset.y: 12
            color: App.Theme.shadow
        }
        Rectangle {
            id: bgRect
            anchors.fill: parent
            color: App.Theme.panelBg
            radius: App.Theme.radiusXL
            border.color: App.Theme.borderStrong

            // Accent hairline across the top
            Rectangle {
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.topMargin: 1
                width: parent.width * 0.5
                height: 2
                radius: 1
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 0.5; color: dialog.accent }
                    GradientStop { position: 1.0; color: "transparent" }
                }
            }
        }
    }

    Overlay.modal: Rectangle {
        color: App.Theme.overlay
        Behavior on opacity { NumberAnimation { duration: App.Theme.animNormal } }
    }

    enter: Transition {
        ParallelAnimation {
            NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 200; easing.type: Easing.OutCubic }
            NumberAnimation { property: "scale"; from: 0.92; to: 1.0; duration: 260; easing.type: Easing.OutBack }
        }
    }
    exit: Transition {
        ParallelAnimation {
            NumberAnimation { property: "opacity"; from: 1.0; to: 0.0; duration: 150; easing.type: Easing.InCubic }
            NumberAnimation { property: "scale"; from: 1.0; to: 0.95; duration: 150; easing.type: Easing.InCubic }
        }
    }
}
