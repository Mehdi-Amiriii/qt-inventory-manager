pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import "../" as App
import "../components" as Comp

Item {
    id: page

    property var statistics: ({
        total_products: 0, total_stock: 0, total_sold: 0,
        stock_value: 0, low_stock: 0, out_of_stock: 0,
        today_revenue: 0, today_items_sold: 0
    })
    property var salesOverTime: []
    property var bestSellers: []
    property var backups: []

    readonly property real periodTotal: {
        let sum = 0
        for (let i = 0; i < page.salesOverTime.length; i++) sum += page.salesOverTime[i].amount || 0
        return sum
    }

    signal statusMessage(string message)
    signal navigateRequested(string pageKey, string action)

    function refresh() {
        statistics = productManager.get_statistics()
        salesOverTime = productManager.get_sales_over_time(14)
        bestSellers = productManager.get_best_sellers(6)
        backups = productManager.list_backups()
    }

    Component.onCompleted: refresh()

    FileDialog {
        id: restoreDialog
        title: "انتخاب فایل بکاپ برای بازیابی"
        nameFilters: ["Backup files (*.zip)"]
        onAccepted: {
            let path = productManager.process_image_url(restoreDialog.selectedFile)
            confirmRestoreDialog.pendingPath = path
            confirmRestoreDialog.open()
        }
    }

    Comp.AppDialog {
        id: confirmRestoreDialog
        property string pendingPath: ""
        width: 420
        title: "تایید بازیابی"
        iconGlyph: App.Icons.restore
        accent: App.Theme.danger

        contentItem: ColumnLayout {
            spacing: 18
            Text {
                text: "بازیابی این بکاپ، اطلاعات فعلی را جایگزین می‌کند (یک نسخه پشتیبان از وضعیت فعلی هم به‌صورت خودکار ذخیره خواهد شد). ادامه می‌دهید؟"
                color: App.Theme.textMuted
                font.pixelSize: 13
                lineHeight: 1.3
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignLeft
                Layout.fillWidth: true
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Comp.CustomButton {
                    text: "انصراف"
                    Layout.fillWidth: true
                    normalColor: App.Theme.neutralBg; hoverColor: App.Theme.neutralHover; pressedColor: App.Theme.neutralPressed
                    borderColor: App.Theme.border; borderWidth: 1
                    onClicked: confirmRestoreDialog.close()
                }
                Comp.CustomButton {
                    text: "بله، بازیابی شود"
                    iconGlyph: App.Icons.restore
                    Layout.fillWidth: true
                    normalColor: App.Theme.danger; hoverColor: App.Theme.dangerHover; pressedColor: App.Theme.dangerPressed
                    onClicked: {
                        let result = productManager.restore_backup(confirmRestoreDialog.pendingPath)
                        page.statusMessage(result.message)
                        if (result.success) page.refresh()
                        confirmRestoreDialog.close()
                    }
                }
            }
        }
    }

    ScrollView {
        id: scroller
        objectName: "dashboardScroll"
        anchors.fill: parent
        contentWidth: availableWidth
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

        ColumnLayout {
            width: scroller.availableWidth
            spacing: 18

            // -- KPI cards (staggered entrance) --
            GridLayout {
                id: kpiGrid
                Layout.fillWidth: true
                columns: page.width >= 880 ? 3 : 2
                columnSpacing: 14
                rowSpacing: 14

                Comp.StatCard {
                    label: "ارزش موجودی انبار"
                    numberValue: page.statistics.stock_value
                    suffix: "تومان"
                    caption: "مجموع قیمت × موجودی"
                    iconGlyph: App.Icons.payments
                    accent: App.Theme.success
                }
                Comp.StatCard {
                    label: "فروش امروز"
                    numberValue: page.statistics.today_revenue
                    suffix: "تومان"
                    caption: App.NumberUtils.formatNumber(page.statistics.today_items_sold) + " قلم فروخته شده"
                    iconGlyph: App.Icons.pointOfSale
                    accent: App.Theme.primary
                    clickable: true
                    onClicked: page.navigateRequested("sales", "")
                }
                Comp.StatCard {
                    label: "کالاها و لپ‌تاپ‌ها"
                    numberValue: page.statistics.total_products
                    suffix: "قلم"
                    caption: App.NumberUtils.formatNumber(page.statistics.total_stock) + " عدد در انبار"
                    iconGlyph: App.Icons.products
                    accent: App.Theme.info
                    clickable: true
                    onClicked: page.navigateRequested("products", "")
                }
                Comp.StatCard {
                    label: "کل فروخته‌شده"
                    numberValue: page.statistics.total_sold
                    suffix: "عدد"
                    caption: "از ابتدای ثبت اطلاعات"
                    iconGlyph: App.Icons.trendingUp
                    accent: App.Theme.violet
                }
                Comp.StatCard {
                    label: "نیازمند تأمین (موجودی کم)"
                    numberValue: page.statistics.low_stock
                    suffix: "مورد"
                    caption: "مشاهده کالاهای کم‌موجود ←"
                    iconGlyph: App.Icons.warning
                    accent: App.Theme.warning
                    clickable: true
                    onClicked: page.navigateRequested("products", "filter:low_stock")
                }
                Comp.StatCard {
                    label: "ناموجود"
                    numberValue: page.statistics.out_of_stock
                    suffix: "مورد"
                    caption: "مشاهده کالاهای تمام‌شده ←"
                    iconGlyph: App.Icons.outOfStock
                    accent: App.Theme.danger
                    clickable: true
                    onClicked: page.navigateRequested("products", "filter:out_of_stock")
                }
            }

            // -- Charts --
            GridLayout {
                Layout.fillWidth: true
                columns: page.width > 900 ? 5 : 1
                columnSpacing: 18
                rowSpacing: 18

                Comp.Card {
                    Layout.fillWidth: true
                    Layout.columnSpan: page.width > 900 ? 3 : 1
                    Layout.preferredWidth: 3
                    Layout.preferredHeight: 330
                    title: "روند فروش ۱۴ روز اخیر"
                    subtitle: "مجموع دوره: " + App.NumberUtils.formatNumber(page.periodTotal) + " تومان"
                    iconGlyph: App.Icons.showChart

                    Comp.SalesLineChart {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        chartData: page.salesOverTime
                    }
                }

                Comp.Card {
                    Layout.fillWidth: true
                    Layout.columnSpan: page.width > 900 ? 2 : 1
                    Layout.preferredWidth: 2
                    Layout.preferredHeight: 330
                    title: "پرفروش‌ترین کالاها"
                    subtitle: "بر اساس تعداد فروش"
                    iconGlyph: App.Icons.fire
                    accent: App.Theme.warning

                    Comp.BestSellersChart {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        chartData: page.bestSellers
                    }
                }
            }

            // -- Quick actions + Backup --
            GridLayout {
                Layout.fillWidth: true
                columns: page.width > 900 ? 2 : 1
                columnSpacing: 18
                rowSpacing: 18

                Comp.Card {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 190
                    title: "دسترسی سریع"
                    subtitle: "کارهای پرتکرار با یک کلیک"
                    iconGlyph: App.Icons.bolt
                    accent: App.Theme.primaryEnd

                    GridLayout {
                        Layout.fillWidth: true
                        columns: 3
                        columnSpacing: 10
                        rowSpacing: 10

                        Repeater {
                            model: [
                                { label: "کالای جدید", icon: App.Icons.add, page: "products", action: "add", color: App.Theme.primary },
                                { label: "لپ‌تاپ جدید", icon: App.Icons.laptop, page: "laptops", action: "add", color: App.Theme.info },
                                { label: "گزارش فروش", icon: App.Icons.receipt, page: "sales", action: "", color: App.Theme.success }
                            ]
                            delegate: Rectangle {
                                id: actionTile
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 84
                                radius: App.Theme.radiusMedium
                                color: tileMouse.containsMouse ? App.Theme.alpha(actionTile.modelData.color, 0.14) : App.Theme.panelRaised
                                border.color: tileMouse.containsMouse ? App.Theme.alpha(actionTile.modelData.color, 0.5) : App.Theme.border
                                scale: tileMouse.pressed ? 0.96 : 1
                                Behavior on color { ColorAnimation { duration: App.Theme.animFast } }
                                Behavior on scale { NumberAnimation { duration: 110 } }

                                ColumnLayout {
                                    anchors.centerIn: parent
                                    spacing: 6
                                    Comp.Icon {
                                        Layout.alignment: Qt.AlignHCenter
                                        glyph: actionTile.modelData.icon
                                        size: 26
                                        color: actionTile.modelData.color
                                    }
                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: actionTile.modelData.label
                                        color: App.Theme.textMain
                                        font.pixelSize: 13
                                    }
                                }
                                MouseArea {
                                    id: tileMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: page.navigateRequested(actionTile.modelData.page, actionTile.modelData.action)
                                }
                            }
                        }
                    }
                }

                Comp.Card {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 190
                    title: "پشتیبان‌گیری از اطلاعات"
                    subtitle: page.backups.length > 0 ? (page.backups.length + " نسخه پشتیبان ذخیره شده") : "هنوز بکاپی گرفته نشده است"
                    iconGlyph: App.Icons.backup
                    accent: App.Theme.success

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Comp.Icon {
                            glyph: page.backups.length > 0 ? App.Icons.cloudDone : App.Icons.warning
                            size: 22
                            color: page.backups.length > 0 ? App.Theme.success : App.Theme.warning
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                text: page.backups.length > 0
                                      ? "آخرین بکاپ: " + page.backups[0].name
                                      : "توصیه می‌شود به‌طور منظم از اطلاعات بکاپ بگیرید."
                                color: App.Theme.textMain
                                font.pixelSize: 13
                                elide: Text.ElideMiddle
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignLeft
                            }
                            Text {
                                text: page.backups.length > 0 ? ("حجم: " + page.backups[0].size_kb + " KB") : ""
                                visible: text !== ""
                                color: App.Theme.textMuted
                                font.pixelSize: 11
                                horizontalAlignment: Text.AlignLeft
                                Layout.fillWidth: true
                            }
                        }
                    }

                    Text {
                        text: "مسیر ذخیره‌سازی: " + productManager.get_app_data_dir()
                        color: App.Theme.textFaint
                        font.pixelSize: 11
                        elide: Text.ElideMiddle
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignLeft
                    }

                    Item { Layout.fillHeight: true }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Comp.CustomButton {
                            text: "بکاپ گرفتن"
                            iconGlyph: App.Icons.backup
                            Layout.fillWidth: true
                            onClicked: {
                                let result = productManager.backup_database()
                                page.statusMessage(result.message)
                                page.refresh()
                            }
                        }
                        Comp.CustomButton {
                            text: "بازیابی از فایل"
                            iconGlyph: App.Icons.restore
                            Layout.fillWidth: true
                            normalColor: App.Theme.neutralBg; hoverColor: App.Theme.neutralHover; pressedColor: App.Theme.neutralPressed
                            borderColor: App.Theme.border; borderWidth: 1
                            onClicked: restoreDialog.open()
                        }
                    }
                }
            }

            Item { Layout.preferredHeight: 4 }
        }
    }
}
