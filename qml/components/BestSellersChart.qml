pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../" as App

// Ranked horizontal bars (RTL: bars grow from the right) with a staggered
// grow-in animation. data: array of {name, quantity, amount}, sorted desc.
Item {
    id: root
    property var chartData: []
    property var barPalette: [App.Theme.primary, App.Theme.info, App.Theme.success,
                           App.Theme.warning, App.Theme.violet, App.Theme.danger]

    readonly property real maxQuantity: {
        let items = root.chartData || []
        let m = 0
        for (let i = 0; i < items.length; i++) m = Math.max(m, items[i].quantity)
        return m > 0 ? m : 1
    }

    // Bumped on each data refresh so every bar replays its animation.
    property int generation: 0
    onChartDataChanged: generation++

    ColumnLayout {
        anchors.fill: parent
        spacing: 6
        visible: (root.chartData || []).length > 0

        Repeater {
            model: root.chartData
            delegate: Item {
                id: row
                required property var modelData
                required property int index
                readonly property color barColor: root.barPalette[row.index % root.barPalette.length]
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.maximumHeight: 46

                property real progress: 0
                readonly property real fraction: (row.modelData.quantity / root.maxQuantity) * row.progress

                function animateIn() {
                    growAnimation.stop()
                    row.progress = 0
                    growAnimation.start()
                }

                Component.onCompleted: animateIn()
                Connections {
                    target: root
                    function onGenerationChanged() { row.animateIn() }
                }

                SequentialAnimation {
                    id: growAnimation
                    PauseAnimation { duration: Math.max(0, row.index) * 70 }
                    NumberAnimation {
                        target: row
                        property: "progress"
                        from: 0
                        to: 1
                        duration: 650
                        easing.type: Easing.OutCubic
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    spacing: 10

                    // Rank badge
                    Rectangle {
                        Layout.preferredWidth: 26
                        Layout.preferredHeight: 26
                        radius: 8
                        color: App.Theme.alpha(row.barColor, 0.16)
                        Text {
                            anchors.centerIn: parent
                            text: String(row.index + 1)
                            color: row.barColor
                            font.pixelSize: 12
                            font.weight: Font.Bold
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: row.modelData.name || ""
                                color: App.Theme.textMain
                                font.pixelSize: 12
                                elide: Text.ElideRight
                                horizontalAlignment: Text.AlignLeft
                                Layout.fillWidth: true
                            }
                            Text {
                                text: App.NumberUtils.formatNumber(row.modelData.quantity) + " عدد"
                                color: App.Theme.textMuted
                                font.pixelSize: 11
                            }
                        }

                        // Track + bar
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 8
                            radius: 4
                            color: App.Theme.alpha(row.barColor, 0.12)

                            Rectangle {
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.left: parent.left    // mirrored -> grows from the right
                                width: Math.max(8, parent.width * row.fraction)
                                radius: 4
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0.0; color: Qt.lighter(row.barColor, 1.25) }
                                    GradientStop { position: 1.0; color: row.barColor }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    EmptyState {
        anchors.centerIn: parent
        visible: (root.chartData || []).length === 0
        iconGlyph: App.Icons.barChart
        title: "هنوز فروشی برای نمایش وجود ندارد"
    }
}
