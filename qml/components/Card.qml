import QtQuick
import QtQuick.Layouts
import "../" as App

// Panel container with an optional header (icon badge, title, subtitle and
// a slot for extra header controls). Children go into a ColumnLayout body.
Rectangle {
    id: card
    property string title: ""
    property string subtitle: ""
    property string iconGlyph: ""
    property color accent: App.Theme.primary
    property int padding: 18
    default property alias content: body.data
    property alias headerExtras: extras.data

    radius: App.Theme.radiusLarge
    color: App.Theme.panelBg
    border.color: App.Theme.border

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: card.padding
        spacing: 14

        RowLayout {
            visible: card.title !== ""
            Layout.fillWidth: true
            spacing: 12

            Rectangle {
                visible: card.iconGlyph !== ""
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
                radius: 10
                color: App.Theme.alpha(card.accent, 0.15)
                Icon {
                    anchors.centerIn: parent
                    glyph: card.iconGlyph
                    size: 20
                    color: card.accent
                }
            }

            ColumnLayout {
                spacing: 0
                Layout.fillWidth: true
                Text {
                    text: card.title
                    color: App.Theme.textMain
                    font.pixelSize: 15
                    font.weight: Font.Bold
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignLeft
                    elide: Text.ElideRight
                }
                Text {
                    visible: card.subtitle !== ""
                    text: card.subtitle
                    color: App.Theme.textMuted
                    font.pixelSize: 12
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignLeft
                    elide: Text.ElideRight
                }
            }

            RowLayout {
                id: extras
                spacing: 8
            }
        }

        ColumnLayout {
            id: body
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10
        }
    }
}
