pragma ComponentBehavior: Bound
import QtCore
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import "." as App
import "pages" as Pages
import "components" as Comp

ApplicationWindow {
    id: mainWindow
    visible: true
    width: 1280
    height: 800
    visibility: Window.Maximized
    minimumWidth: 1000
    minimumHeight: 660
    title: "سیستم مدیریت کالا"
    color: App.Theme.bgMain

    // Persian UI: mirror the whole layout (sidebar on the right, rows
    // reading right-to-left). Popups/dialogs inherit this too.
    LayoutMirroring.enabled: true
    LayoutMirroring.childrenInherit: true

    font.family: App.Theme.fontFamily

    property string currentPageName: "dashboard"
    property bool sidebarCollapsed: mainWindow.width < 1120
    property var quickStats: ({ low_stock: 0, out_of_stock: 0 })
    property date now: new Date()

    readonly property var pages: [
        { key: "dashboard", label: "داشبورد", icon: App.Icons.dashboard, subtitle: "نمای کلی فروشگاه و عملکرد فروش" },
        { key: "products", label: "کالاها", icon: App.Icons.products, subtitle: "مدیریت موجودی، قیمت و فروش کالاها" },
        { key: "laptops", label: "لپ‌تاپ‌ها", icon: App.Icons.laptop, subtitle: "مشخصات و موجودی لپ‌تاپ‌ها" },
        { key: "sales", label: "سوابق فروش", icon: App.Icons.receipt, subtitle: "گزارش روزانه و تاریخچه فروش" }
    ]

    function pageInfo(key) {
        for (let i = 0; i < pages.length; i++) {
            if (pages[i].key === key) return pages[i]
        }
        return pages[0]
    }

    function pageIndex(key) {
        for (let i = 0; i < pages.length; i++) {
            if (pages[i].key === key) return i
        }
        return 0
    }

    function refreshQuickStats() {
        try {
            quickStats = productManager.get_statistics()
        } catch (e) {
            console.log("get_statistics failed:", e)
        }
    }

    function showStatus(message) {
        if (!message) return
        let kind = "success"
        if (/خطا|نامعتبر|ناموفق|error/i.test(message)) kind = "error"
        else if (/لطفا|کافی نیست|وجود ندارد|هنوز/.test(message)) kind = "warning"
        statusToast.show(message, kind)
        refreshQuickStats()
    }

    function refreshCurrentPage() {
        if (currentPageName === "dashboard") dashboardPage.refresh()
        else if (currentPageName === "products") productsPage.reload()
        else if (currentPageName === "laptops") laptopsPage.reload()
        else if (currentPageName === "sales") salesHistoryPage.reload()
        refreshQuickStats()
    }

    // Dashboard quick actions / KPI cards route here.
    function navigate(pageKey, action) {
        currentPageName = pageKey
        if (pageKey === "products") {
            if (action === "add") productsPage.openAddDialog()
            else if (action && action.indexOf("filter:") === 0) productsPage.applyFilter(action.slice(7))
        } else if (pageKey === "laptops" && action === "add") {
            laptopsPage.openAddDialog()
        }
    }

    Component.onCompleted: refreshQuickStats()

    Settings {
        id: uiSettings
        // Explicit file next to store.db (no organization name required).
        location: StandardPaths.writableLocation(StandardPaths.AppDataLocation) + "/ui_settings.ini"
        category: "ui"
        property alias darkMode: themeBinding.value
    }
    QtObject {
        id: themeBinding
        objectName: "themeBinding"
        property bool value: true
        onValueChanged: App.Theme.dark = value
        Component.onCompleted: App.Theme.dark = value
    }

    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: mainWindow.now = new Date()
    }

    // --- Keyboard shortcuts ---
    Shortcut { sequence: "Ctrl+1"; onActivated: mainWindow.currentPageName = "dashboard" }
    Shortcut { sequence: "Ctrl+2"; onActivated: mainWindow.currentPageName = "products" }
    Shortcut { sequence: "Ctrl+3"; onActivated: mainWindow.currentPageName = "laptops" }
    Shortcut { sequence: "Ctrl+4"; onActivated: mainWindow.currentPageName = "sales" }
    Shortcut { sequence: "F5"; onActivated: mainWindow.refreshCurrentPage() }
    Shortcut {
        sequence: "Ctrl+F"
        onActivated: {
            if (mainWindow.currentPageName === "products") productsPage.focusSearch()
            else if (mainWindow.currentPageName === "laptops") laptopsPage.focusSearch()
            else if (mainWindow.currentPageName === "sales") salesHistoryPage.focusSearch()
        }
    }
    Shortcut {
        sequence: "Ctrl+N"
        onActivated: {
            if (mainWindow.currentPageName === "laptops") laptopsPage.openAddDialog()
            else mainWindow.navigate("products", "add")
        }
    }

    // --- Ambient background glows ---
    Rectangle {
        width: 620
        height: 620
        radius: 310
        x: -220
        y: -260
        color: App.Theme.alpha(App.Theme.primary, App.Theme.dark ? 0.10 : 0.07)
    }
    Rectangle {
        width: 520
        height: 520
        radius: 260
        x: mainWindow.width * 0.35
        y: mainWindow.height - 240
        color: App.Theme.alpha(App.Theme.primaryEnd, App.Theme.dark ? 0.06 : 0.05)
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // ================= Sidebar =================
        Rectangle {
            id: sidebar
            Layout.preferredWidth: mainWindow.sidebarCollapsed ? 80 : 236
            Layout.fillHeight: true
            color: App.Theme.sidebarBg
            clip: true

            Behavior on Layout.preferredWidth {
                NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
            }

            // Separator line on the content side
            Rectangle {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                width: 1
                color: App.Theme.border
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                anchors.topMargin: 20
                spacing: 6

                // Brand
                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 22
                    spacing: 12

                    Rectangle {
                        Layout.preferredWidth: 46
                        Layout.preferredHeight: 46
                        Layout.leftMargin: mainWindow.sidebarCollapsed ? 3 : 0
                        radius: 14
                        gradient: Gradient {
                            orientation: Gradient.Vertical
                            GradientStop { position: 0.0; color: App.Theme.primary }
                            GradientStop { position: 1.0; color: App.Theme.primaryEnd }
                        }
                        Comp.Icon {
                            anchors.centerIn: parent
                            glyph: App.Icons.store
                            size: 26
                            color: "#ffffff"
                        }
                    }
                    ColumnLayout {
                        spacing: 0
                        opacity: mainWindow.sidebarCollapsed ? 0 : 1
                        visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: 180 } }
                        Text {
                            text: "مدیریت انبار"
                            color: App.Theme.textMain
                            font.pixelSize: 17
                            font.weight: Font.Bold
                        }
                        Text {
                            text: "سیستم فروش و موجودی"
                            color: App.Theme.textMuted
                            font.pixelSize: 11
                        }
                    }
                    Item { Layout.fillWidth: true }
                }

                Text {
                    text: "منو"
                    color: App.Theme.textFaint
                    font.pixelSize: 11
                    Layout.leftMargin: 10
                    Layout.bottomMargin: 2
                    opacity: mainWindow.sidebarCollapsed ? 0 : 1
                    Behavior on opacity { NumberAnimation { duration: 180 } }
                }

                // Navigation with a sliding active indicator
                Item {
                    id: navContainer
                    Layout.fillWidth: true
                    Layout.preferredHeight: navColumn.implicitHeight

                    readonly property int itemHeight: 48
                    readonly property int itemSpacing: 6

                    Rectangle {
                        id: activeIndicator
                        width: parent.width
                        height: navContainer.itemHeight
                        radius: App.Theme.radiusMedium
                        y: mainWindow.pageIndex(mainWindow.currentPageName) * (navContainer.itemHeight + navContainer.itemSpacing)
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: App.Theme.alpha(App.Theme.primary, 0.95) }
                            GradientStop { position: 1.0; color: App.Theme.alpha(App.Theme.primaryEnd, 0.95) }
                        }
                        Behavior on y { NumberAnimation { duration: 320; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }
                    }

                    Column {
                        id: navColumn
                        width: parent.width
                        spacing: navContainer.itemSpacing

                        Repeater {
                            model: mainWindow.pages
                            delegate: Rectangle {
                                id: navItem
                                required property var modelData
                                readonly property bool active: mainWindow.currentPageName === navItem.modelData.key
                                width: navColumn.width
                                height: navContainer.itemHeight
                                radius: App.Theme.radiusMedium
                                color: !navItem.active && navMouse.containsMouse ? App.Theme.panelHover : "transparent"
                                Behavior on color { ColorAnimation { duration: App.Theme.animFast } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 14
                                    spacing: 12

                                    Comp.Icon {
                                        glyph: navItem.modelData.icon
                                        size: 22
                                        color: navItem.active ? "#ffffff" : App.Theme.textMuted
                                        Layout.leftMargin: mainWindow.sidebarCollapsed ? 4 : 0
                                        Behavior on color { ColorAnimation { duration: App.Theme.animNormal } }
                                    }
                                    Text {
                                        text: navItem.modelData.label
                                        color: navItem.active ? "#ffffff" : App.Theme.textMain
                                        font.pixelSize: 14
                                        font.weight: navItem.active ? Font.Bold : Font.Normal
                                        opacity: mainWindow.sidebarCollapsed ? 0 : 1
                                        Layout.fillWidth: true
                                        horizontalAlignment: Text.AlignLeft
                                        Behavior on opacity { NumberAnimation { duration: 160 } }
                                        Behavior on color { ColorAnimation { duration: App.Theme.animNormal } }
                                    }
                                    Text {
                                        text: "Ctrl+" + (mainWindow.pageIndex(navItem.modelData.key) + 1)
                                        color: navItem.active ? App.Theme.alpha("#ffffff", 0.7) : App.Theme.textFaint
                                        font.pixelSize: 10
                                        visible: !mainWindow.sidebarCollapsed && navMouse.containsMouse
                                    }
                                }

                                MouseArea {
                                    id: navMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: mainWindow.currentPageName = navItem.modelData.key
                                }

                                ToolTip {
                                    visible: mainWindow.sidebarCollapsed && navMouse.containsMouse
                                    text: navItem.modelData.label
                                    delay: 200
                                }
                            }
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                // Stock alert card
                Rectangle {
                    id: alertCard
                    readonly property int alertCount: (mainWindow.quickStats.low_stock || 0) + (mainWindow.quickStats.out_of_stock || 0)
                    visible: alertCount > 0 && !mainWindow.sidebarCollapsed
                    Layout.fillWidth: true
                    Layout.preferredHeight: 92
                    radius: App.Theme.radiusLarge
                    color: alertMouse.containsMouse ? App.Theme.alpha(App.Theme.warning, 0.16) : App.Theme.alpha(App.Theme.warning, 0.09)
                    border.color: App.Theme.alpha(App.Theme.warning, 0.35)
                    Behavior on color { ColorAnimation { duration: App.Theme.animFast } }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 4
                        RowLayout {
                            spacing: 6
                            Comp.Icon {
                                glyph: App.Icons.warning
                                size: 18
                                color: App.Theme.warning
                                SequentialAnimation on opacity {
                                    loops: Animation.Infinite
                                    running: alertCard.visible
                                    NumberAnimation { to: 0.4; duration: 900; easing.type: Easing.InOutSine }
                                    NumberAnimation { to: 1.0; duration: 900; easing.type: Easing.InOutSine }
                                }
                            }
                            Text {
                                text: "هشدار موجودی"
                                color: App.Theme.warning
                                font.pixelSize: 13
                                font.weight: Font.Bold
                            }
                        }
                        Text {
                            text: alertCard.alertCount + " مورد نیاز به تأمین دارد"
                            color: App.Theme.textMain
                            font.pixelSize: 12
                        }
                        Text {
                            text: "مشاهده لیست ←"
                            color: App.Theme.textMuted
                            font.pixelSize: 11
                        }
                    }
                    MouseArea {
                        id: alertMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mainWindow.navigate("products", "filter:low_stock")
                    }
                }

                // Footer controls: theme + collapse
                GridLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 8
                    columns: mainWindow.sidebarCollapsed ? 1 : 2
                    rowSpacing: 6
                    columnSpacing: 6

                    Comp.CustomButton {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        iconGlyph: App.Theme.dark ? App.Icons.lightMode : App.Icons.darkMode
                        text: mainWindow.sidebarCollapsed ? "" : (App.Theme.dark ? "روشن" : "تیره")
                        fontSize: 12
                        normalColor: App.Theme.neutralBg; hoverColor: App.Theme.neutralHover; pressedColor: App.Theme.neutralPressed
                        textColor: App.Theme.textMain
                        onClicked: themeBinding.value = !themeBinding.value
                    }
                    Comp.CustomButton {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        iconGlyph: mainWindow.sidebarCollapsed ? App.Icons.menu : App.Icons.menuOpen
                        text: mainWindow.sidebarCollapsed ? "" : "جمع کردن"
                        fontSize: 12
                        normalColor: App.Theme.neutralBg; hoverColor: App.Theme.neutralHover; pressedColor: App.Theme.neutralPressed
                        textColor: App.Theme.textMain
                        onClicked: mainWindow.sidebarCollapsed = !mainWindow.sidebarCollapsed
                    }
                }
            }
        }

        // ================= Content =================
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            // Page header
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 84

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 26
                    anchors.rightMargin: 26
                    anchors.topMargin: 10
                    spacing: 14

                    ColumnLayout {
                        id: headerTitles
                        spacing: 2
                        Layout.fillWidth: true

                        Text {
                            id: pageTitle
                            text: mainWindow.pageInfo(mainWindow.currentPageName).label
                            color: App.Theme.textMain
                            font.pixelSize: 24
                            font.weight: Font.Bold
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignLeft
                        }
                        Text {
                            text: mainWindow.pageInfo(mainWindow.currentPageName).subtitle
                            color: App.Theme.textMuted
                            font.pixelSize: 13
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignLeft
                        }

                        // Title slides in on every page change
                        transform: Translate { id: titleShift }
                        SequentialAnimation {
                            id: titleAnimation
                            ParallelAnimation {
                                NumberAnimation { target: headerTitles; property: "opacity"; from: 0; to: 1; duration: 320; easing.type: Easing.OutCubic }
                                NumberAnimation { target: titleShift; property: "x"; from: -18; to: 0; duration: 380; easing.type: Easing.OutCubic }
                            }
                        }
                    }

                    // Date chip
                    Rectangle {
                        Layout.preferredHeight: 40
                        Layout.preferredWidth: dateRow.implicitWidth + 28
                        radius: 20
                        color: App.Theme.panelBg
                        border.color: App.Theme.border
                        RowLayout {
                            id: dateRow
                            anchors.centerIn: parent
                            spacing: 8
                            Comp.Icon { glyph: App.Icons.today; size: 18; color: App.Theme.primary }
                            Text {
                                text: App.NumberUtils.longJalali(mainWindow.now)
                                color: App.Theme.textMain
                                font.pixelSize: 13
                            }
                            Rectangle { Layout.preferredWidth: 1; Layout.preferredHeight: 16; color: App.Theme.border }
                            Text {
                                text: App.NumberUtils.toPersianDigits(Qt.formatTime(mainWindow.now, "HH:mm"))
                                color: App.Theme.textMuted
                                font.pixelSize: 13
                            }
                        }
                    }

                    Comp.IconButton {
                        id: refreshButton
                        implicitWidth: 40
                        implicitHeight: 40
                        glyph: App.Icons.refresh
                        accent: App.Theme.primary
                        tooltip: "بروزرسانی (F5)"
                        onClicked: {
                            spin.restart()
                            mainWindow.refreshCurrentPage()
                        }
                        RotationAnimation {
                            id: spin
                            target: refreshButton
                            property: "rotation"
                            from: 0
                            to: -360
                            duration: 600
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }

            // Pages (kept alive to preserve their state; cross-fade + slide)
            Item {
                id: pageHost
                Layout.fillWidth: true
                Layout.fillHeight: true

                component PageFrame: Item {
                    id: frame
                    property string key: ""
                    property string currentKey: ""
                    readonly property bool active: frame.currentKey === frame.key
                    anchors.fill: parent
                    anchors.leftMargin: 26
                    anchors.rightMargin: 26
                    anchors.bottomMargin: 22
                    anchors.topMargin: 4
                    opacity: frame.active ? 1 : 0
                    visible: opacity > 0.01
                    enabled: frame.active
                    z: frame.active ? 1 : 0
                    transform: Translate {
                        y: frame.active ? 0 : 14
                        Behavior on y { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
                    }
                    Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                }

                PageFrame {
                    key: "dashboard"
                    currentKey: mainWindow.currentPageName
                    Pages.DashboardPage {
                        id: dashboardPage
                        objectName: "dashboardPage"
                        anchors.fill: parent
                        onStatusMessage: (message) => mainWindow.showStatus(message)
                        onNavigateRequested: (pageKey, action) => mainWindow.navigate(pageKey, action)
                    }
                }
                PageFrame {
                    key: "products"
                    currentKey: mainWindow.currentPageName
                    Pages.ProductsPage {
                        id: productsPage
                        objectName: "productsPage"
                        anchors.fill: parent
                        onStatusMessage: (message) => mainWindow.showStatus(message)
                    }
                }
                PageFrame {
                    key: "laptops"
                    currentKey: mainWindow.currentPageName
                    Pages.LaptopsPage {
                        id: laptopsPage
                        objectName: "laptopsPage"
                        anchors.fill: parent
                        onStatusMessage: (message) => mainWindow.showStatus(message)
                    }
                }
                PageFrame {
                    key: "sales"
                    currentKey: mainWindow.currentPageName
                    Pages.SalesHistoryPage {
                        id: salesHistoryPage
                        objectName: "salesHistoryPage"
                        anchors.fill: parent
                        onStatusMessage: (message) => mainWindow.showStatus(message)
                    }
                }
            }
        }
    }

    // Refresh a page's data the moment it becomes visible, so switching
    // tabs always shows current data without needing a manual refresh.
    onCurrentPageNameChanged: {
        titleAnimation.restart()
        refreshCurrentPage()
    }

    // ================= Toast =================
    Rectangle {
        id: statusToast
        property string kind: "success"
        property bool shown: false
        readonly property color accent: kind === "error" ? App.Theme.danger
                                        : (kind === "warning" ? App.Theme.warning : App.Theme.success)

        function show(message, messageKind) {
            toastText.text = message
            kind = messageKind
            shown = true
            toastProgress.restart()
        }

        // Lives in the popup overlay so it stays visible above open dialogs.
        parent: Overlay.overlay
        z: 1000
        width: Math.min(toastRow.implicitWidth + 36, mainWindow.width - 120)
        height: Math.max(56, toastText.implicitHeight + 28)
        radius: App.Theme.radiusLarge
        color: App.Theme.panelRaised
        border.color: App.Theme.alpha(statusToast.accent, 0.5)
        anchors.horizontalCenter: parent.horizontalCenter
        y: shown ? mainWindow.height - height - 28 : mainWindow.height + 20
        opacity: shown ? 1 : 0
        visible: opacity > 0.01
        clip: true

        Behavior on y { NumberAnimation { duration: 360; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
        Behavior on opacity { NumberAnimation { duration: 220 } }

        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: App.Theme.shadow
            shadowBlur: 0.8
            shadowVerticalOffset: 6
        }

        RowLayout {
            id: toastRow
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 12

            Rectangle {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                radius: 16
                color: App.Theme.alpha(statusToast.accent, 0.18)
                Comp.Icon {
                    anchors.centerIn: parent
                    glyph: statusToast.kind === "error" ? App.Icons.error
                           : (statusToast.kind === "warning" ? App.Icons.warning : App.Icons.checkCircle)
                    size: 20
                    color: statusToast.accent
                }
            }
            Text {
                id: toastText
                Layout.fillWidth: true
                Layout.maximumWidth: mainWindow.width - 220
                color: App.Theme.textMain
                font.pixelSize: 13
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignLeft
            }
        }

        // Countdown bar
        Rectangle {
            id: toastBar
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            height: 3
            color: statusToast.accent
            width: 0
        }
        NumberAnimation {
            id: toastProgress
            target: toastBar
            property: "width"
            from: statusToast.width
            to: 0
            duration: 3800
            onFinished: statusToast.shown = false
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: toastProgress.pause()
            onExited: toastProgress.resume()
            onClicked: {
                toastProgress.stop()
                statusToast.shown = false
            }
        }
    }
}
