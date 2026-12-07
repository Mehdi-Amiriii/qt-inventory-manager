pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../" as App
import "../components" as Comp

Item {
    id: page

    property var salesHistory: []
    property var todayReport: ({ date: "", total_items: 0, total_amount: 0, lines: [] })
    property string kindFilter: ""     // "", "product", "laptop"
    property string localSearch: ""

    // Client-side filter over the latest 500 sales.
    readonly property var visibleSales: {
        let needle = page.localSearch.trim().toLowerCase()
        let out = []
        for (let i = 0; i < page.salesHistory.length; i++) {
            let s = page.salesHistory[i]
            if (page.kindFilter !== "" && (s.item_kind || "product") !== page.kindFilter) continue
            if (needle !== "" && String(s.name).toLowerCase().indexOf(needle) === -1) continue
            out.push(s)
        }
        return out
    }
    readonly property real visibleTotal: {
        let sum = 0
        for (let i = 0; i < page.visibleSales.length; i++) sum += Number(page.visibleSales[i].amount || 0)
        return sum
    }

    signal statusMessage(string message)

    function reload() {
        salesHistory = productManager.get_sales_history()
        todayReport = productManager.get_today_report()
    }

    function focusSearch() {
        salesSearch.forceActiveFocus()
        salesSearch.selectAll()
    }

    Component.onCompleted: reload()

    Comp.AppDialog {
        id: confirmResetDialog
        width: 400
        title: "ریست گزارش امروز"
        iconGlyph: App.Icons.warning
        accent: App.Theme.danger

        contentItem: ColumnLayout {
            spacing: 18
            Text {
                text: "همه فروش‌های ثبت‌شده‌ی امروز از گزارش حذف می‌شوند. ادامه می‌دهید؟"
                color: App.Theme.textMuted
                font.pixelSize: 13
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignLeft
                Layout.fillWidth: true
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Comp.CustomButton {
                    text: "انصراف"; Layout.fillWidth: true
                    normalColor: App.Theme.neutralBg; hoverColor: App.Theme.neutralHover; pressedColor: App.Theme.neutralPressed
                    borderColor: App.Theme.border; borderWidth: 1
                    onClicked: confirmResetDialog.close()
                }
                Comp.CustomButton {
                    text: "بله، ریست شود"; Layout.fillWidth: true
                    iconGlyph: App.Icons.restore
                    normalColor: App.Theme.danger; hoverColor: App.Theme.dangerHover; pressedColor: App.Theme.dangerPressed
                    onClicked: {
                        productManager.reset_today_report()
                        page.reload()
                        confirmResetDialog.close()
                        page.statusMessage("گزارش امروز ریست شد.")
                    }
                }
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 14

        // Today's summary
        RowLayout {
            Layout.fillWidth: true
            spacing: 14

            Comp.StatCard {
                label: "تاریخ امروز"
                value: App.NumberUtils.isoToJalali(page.todayReport.date) || "-"
                caption: page.todayReport.date || ""
                iconGlyph: App.Icons.today
                accent: App.Theme.info
            }
            Comp.StatCard {
                label: "اقلام فروخته‌شده امروز"
                numberValue: page.todayReport.total_items || 0
                suffix: "قلم"
                caption: (page.todayReport.lines || []).length + " کالای متفاوت"
                iconGlyph: App.Icons.cart
                accent: App.Theme.primary
            }
            Comp.StatCard {
                label: "مبلغ فروش امروز"
                numberValue: page.todayReport.total_amount || 0
                suffix: "تومان"
                caption: "جمع کل فاکتورهای امروز"
                iconGlyph: App.Icons.payments
                accent: App.Theme.success
            }
        }

        // Toolbar
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Comp.StyledTextField {
                id: salesSearch
                hintText: "جستجوی نام کالا در سوابق…"
                iconGlyph: App.Icons.search
                floatingLabel: false
                Layout.fillWidth: false
                Layout.preferredWidth: Math.min(300, page.width * 0.3)
                onTextChanged: page.localSearch = text
            }
            Comp.FilterChip {
                text: "همه"
                checked: page.kindFilter === ""
                iconGlyph: App.Icons.receipt
                onClicked: page.kindFilter = ""
            }
            Comp.FilterChip {
                text: "کالا"
                checked: page.kindFilter === "product"
                iconGlyph: App.Icons.products
                accent: App.Theme.info
                onClicked: page.kindFilter = page.kindFilter === "product" ? "" : "product"
            }
            Comp.FilterChip {
                text: "لپ‌تاپ"
                checked: page.kindFilter === "laptop"
                iconGlyph: App.Icons.laptop
                accent: App.Theme.violet
                onClicked: page.kindFilter = page.kindFilter === "laptop" ? "" : "laptop"
            }

            Item { Layout.fillWidth: true }

            Comp.CustomButton {
                text: "خروجی اکسل امروز"
                iconGlyph: App.Icons.download
                normalColor: App.Theme.neutralBg; hoverColor: App.Theme.neutralHover; pressedColor: App.Theme.neutralPressed
                borderColor: App.Theme.border; borderWidth: 1
                onClicked: {
                    let result = productManager.export_today_sales_to_csv()
                    page.statusMessage(result.message)
                }
            }
            Comp.CustomButton {
                text: "ریست امروز"
                iconGlyph: App.Icons.restore
                normalColor: App.Theme.alpha(App.Theme.danger, 0.14)
                hoverColor: App.Theme.alpha(App.Theme.danger, 0.24)
                pressedColor: App.Theme.alpha(App.Theme.danger, 0.32)
                borderColor: App.Theme.alpha(App.Theme.danger, 0.4); borderWidth: 1
                textColor: App.Theme.danger
                onClicked: confirmResetDialog.open()
            }
        }

        // Full history list
        Comp.Card {
            Layout.fillWidth: true
            Layout.fillHeight: true
            title: "تاریخچه فروش"
            subtitle: "آخرین ۵۰۰ فروش ثبت‌شده — نمایش " + page.visibleSales.length + " مورد"
            iconGlyph: App.Icons.history
            padding: 14

            headerExtras: [
                Text {
                    text: "جمع: " + App.NumberUtils.formatNumber(page.visibleTotal) + " تومان"
                    color: App.Theme.success
                    font.pixelSize: 13
                    font.weight: Font.Bold
                }
            ]

            ListView {
                id: historyList
                Layout.fillWidth: true
                Layout.fillHeight: true
                model: page.visibleSales
                clip: true
                spacing: 6
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                delegate: Rectangle {
                    id: historyRow
                    required property var modelData
                    required property int index
                    readonly property bool isLaptop: historyRow.modelData.item_kind === "laptop"
                    readonly property bool newDay: historyRow.index === 0
                        || page.visibleSales[historyRow.index - 1].date !== historyRow.modelData.date
                    width: ListView.view.width - 8
                    height: historyRow.newDay ? 92 : 58
                    color: "transparent"

                    opacity: 0
                    Component.onCompleted: fadeIn.start()
                    NumberAnimation {
                        id: fadeIn
                        target: historyRow
                        property: "opacity"
                        to: 1
                        duration: 240
                    }

                    // Day separator
                    RowLayout {
                        visible: historyRow.newDay
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 30
                        spacing: 8
                        Comp.Icon { glyph: App.Icons.today; size: 15; color: App.Theme.primary }
                        Text {
                            text: App.NumberUtils.isoToJalali(historyRow.modelData.date)
                            color: App.Theme.textMain
                            font.pixelSize: 12
                            font.weight: Font.Bold
                        }
                        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: App.Theme.border }
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 56
                        radius: App.Theme.radiusMedium
                        color: rowHover.hovered ? App.Theme.panelHover : App.Theme.panelRaised
                        Behavior on color { ColorAnimation { duration: App.Theme.animFast } }
                        HoverHandler { id: rowHover }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 12

                            Rectangle {
                                Layout.preferredWidth: 36
                                Layout.preferredHeight: 36
                                radius: 10
                                color: App.Theme.alpha(historyRow.isLaptop ? App.Theme.violet : App.Theme.info, 0.15)
                                Comp.Icon {
                                    anchors.centerIn: parent
                                    glyph: historyRow.isLaptop ? App.Icons.laptop : App.Icons.products
                                    size: 19
                                    color: historyRow.isLaptop ? App.Theme.violet : App.Theme.info
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    text: historyRow.modelData.name
                                    color: App.Theme.textMain
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignLeft
                                    elide: Text.ElideRight
                                }
                                Text {
                                    text: (historyRow.isLaptop ? "لپ‌تاپ" : "کالا") + " · قیمت واحد "
                                          + App.NumberUtils.formatNumber(historyRow.modelData.unit_price)
                                    color: App.Theme.textFaint
                                    font.pixelSize: 11
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignLeft
                                }
                            }
                            Rectangle {
                                Layout.preferredWidth: qtyText.implicitWidth + 18
                                Layout.preferredHeight: 24
                                radius: 12
                                color: App.Theme.alpha(App.Theme.primary, 0.14)
                                Text {
                                    id: qtyText
                                    anchors.centerIn: parent
                                    text: "×" + historyRow.modelData.quantity
                                    color: App.Theme.primary
                                    font.pixelSize: 12
                                    font.weight: Font.Bold
                                }
                            }
                            Text {
                                text: App.NumberUtils.formatNumber(historyRow.modelData.amount) + " تومان"
                                color: App.Theme.success
                                font.pixelSize: 14
                                font.weight: Font.Bold
                                Layout.preferredWidth: 150
                                horizontalAlignment: Text.AlignRight
                            }
                        }
                    }
                }

                Comp.EmptyState {
                    anchors.centerIn: parent
                    visible: page.visibleSales.length === 0
                    iconGlyph: App.Icons.receipt
                    title: page.salesHistory.length === 0 ? "هنوز فروشی ثبت نشده است" : "موردی با این فیلتر یافت نشد"
                }
            }
        }
    }
}
