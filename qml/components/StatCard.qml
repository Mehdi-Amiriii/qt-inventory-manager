import QtQuick
import QtQuick.Layouts
import "../" as App

// KPI card: icon badge, label, animated count-up value, hover lift.
Rectangle {
    id: card
    property string label: ""
    property real numberValue: 0
    property string suffix: ""
    property string caption: ""
    property string iconGlyph: App.Icons.info
    property color accent: App.Theme.primary
    property bool clickable: false

    // Kept for backwards compatibility: a literal value string overrides
    // the animated number when set.
    property string value: ""

    signal clicked()

    property real shownValue: 0
    Behavior on shownValue {
        NumberAnimation { duration: 900; easing.type: Easing.OutCubic }
    }
    onNumberValueChanged: shownValue = numberValue
    Component.onCompleted: shownValue = numberValue

    Layout.fillWidth: true
    Layout.preferredHeight: 104
    radius: App.Theme.radiusLarge
    color: mouseArea.containsMouse ? App.Theme.panelRaised : App.Theme.panelBg
    border.color: mouseArea.containsMouse ? App.Theme.alpha(card.accent, 0.55) : App.Theme.border
    border.width: 1
    clip: true

    Behavior on color { ColorAnimation { duration: App.Theme.animNormal } }
    Behavior on border.color { ColorAnimation { duration: App.Theme.animNormal } }

    transform: Translate {
        y: mouseArea.containsMouse ? -3 : 0
        Behavior on y { NumberAnimation { duration: App.Theme.animNormal; easing.type: Easing.OutCubic } }
    }

    // Decorative accent glow in the corner
    Rectangle {
        width: 150
        height: 150
        radius: 75
        x: -50
        y: -70
        color: App.Theme.alpha(card.accent, mouseArea.containsMouse ? 0.16 : 0.08)
        Behavior on color { ColorAnimation { duration: App.Theme.animNormal } }
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 14

        Rectangle {
            Layout.preferredWidth: 48
            Layout.preferredHeight: 48
            Layout.alignment: Qt.AlignVCenter
            radius: 14
            color: App.Theme.alpha(card.accent, 0.16)
            border.color: App.Theme.alpha(card.accent, 0.30)

            Icon {
                anchors.centerIn: parent
                glyph: card.iconGlyph
                size: 24
                color: card.accent
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 2

            Text {
                text: card.label
                color: App.Theme.textMuted
                font.pixelSize: 12
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignLeft
                elide: Text.ElideRight
            }
            RowLayout {
                spacing: 5
                Layout.fillWidth: true
                Text {
                    text: card.value !== "" ? card.value : App.NumberUtils.formatNumber(card.shownValue)
                    color: App.Theme.textMain
                    font.pixelSize: 22
                    font.weight: Font.Bold
                }
                Text {
                    visible: card.suffix !== ""
                    text: card.suffix
                    color: App.Theme.textMuted
                    font.pixelSize: 12
                    Layout.alignment: Qt.AlignBaseline
                }
                Item { Layout.fillWidth: true }
            }
            Text {
                visible: card.caption !== ""
                text: card.caption
                color: card.clickable && mouseArea.containsMouse ? card.accent : App.Theme.textFaint
                font.pixelSize: 11
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignLeft
                elide: Text.ElideRight
                Behavior on color { ColorAnimation { duration: App.Theme.animFast } }
            }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: card.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (card.clickable) card.clicked()
    }
}
