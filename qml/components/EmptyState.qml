import QtQuick
import QtQuick.Layouts
import "../" as App

// Friendly placeholder for empty lists / charts, with a gentle float motion.
Item {
    id: root
    property string iconGlyph: App.Icons.products
    property string title: ""
    property string subtitle: ""

    implicitWidth: column.implicitWidth
    implicitHeight: column.implicitHeight

    ColumnLayout {
        id: column
        anchors.centerIn: parent
        spacing: 8

        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 72
            Layout.preferredHeight: 72
            radius: 36
            color: App.Theme.alpha(App.Theme.primary, 0.10)
            border.color: App.Theme.alpha(App.Theme.primary, 0.25)

            Icon {
                id: floatingIcon
                anchors.centerIn: parent
                glyph: root.iconGlyph
                size: 34
                color: App.Theme.primary

                SequentialAnimation on anchors.verticalCenterOffset {
                    running: root.visible
                    loops: Animation.Infinite
                    NumberAnimation { from: 0; to: -4; duration: 1200; easing.type: Easing.InOutSine }
                    NumberAnimation { from: -4; to: 0; duration: 1200; easing.type: Easing.InOutSine }
                }
            }
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: root.title
            color: App.Theme.textMain
            font.pixelSize: 15
            font.weight: Font.DemiBold
        }
        Text {
            visible: root.subtitle !== ""
            Layout.alignment: Qt.AlignHCenter
            text: root.subtitle
            color: App.Theme.textMuted
            font.pixelSize: 12
        }
    }
}
