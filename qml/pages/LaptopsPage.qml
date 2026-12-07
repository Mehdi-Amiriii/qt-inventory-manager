pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import "../" as App
import "../components" as Comp

Item {
    id: page

    property string searchText: ""
    property string sortColumn: "id"
    property bool sortDescending: false
    property int currentPage: 0
    property int pageSize: 12
    property int totalCount: 0

    property int currentSellId: -1
    property int currentSellStock: 0
    property real currentSellPrice: 0
    property string currentSellName: ""
    property int currentDeleteId: -1
    property string currentDeleteName: ""
    property string currentImagePath: ""

    // Responsive columns
    readonly property bool showVga: page.width > 1080
    readonly property int colThumb: 44
    readonly property int colCpu: 96
    readonly property int colRam: 64
    readonly property int colStorage: 104
    readonly property int colVga: 100
    readonly property int colPrice: 110
    readonly property int colStock: 72
    readonly property int colActions: 114
    readonly property int colSpacing: 10

    signal statusMessage(string message)

    // Every call into productManager below is wrapped in try/catch.
    // If the Python side is out of sync (e.g. an older product_manager.py
    // that doesn't yet define these methods), QML would otherwise fail
    // completely silently - the button click would just do nothing, with
    // no error shown anywhere. Wrapping every call means that failure
    // mode now always surfaces a visible message instead.

    ListModel { id: laptopModel }

    function reload() {
        try {
            let result = productManager.get_laptops_page(
                page.searchText, page.sortColumn, page.sortDescending,
                page.currentPage, page.pageSize
            )
            if (!result || !result.items) {
                page.statusMessage("خطا: پاسخ نامعتبر از سرور هنگام بارگذاری لپ‌تاپ‌ها. لطفا مطمئن شوید فایل‌های برنامه به‌روز هستند.")
                return
            }
            laptopModel.clear()
            for (let i = 0; i < result.items.length; i++) {
                laptopModel.append(result.items[i])
            }
            page.totalCount = result.total_count || 0
        } catch (e) {
            page.statusMessage("خطا در بارگذاری لپ‌تاپ‌ها: " + e)
            console.log("LaptopsPage.reload() failed:", e)
        }
    }

    function sortBy(column) {
        if (page.sortColumn === column) {
            page.sortDescending = !page.sortDescending
        } else {
            page.sortColumn = column
            page.sortDescending = false
        }
        page.reload()
    }

    function totalPages() {
        return Math.max(1, Math.ceil(page.totalCount / page.pageSize))
    }

    function openAddDialog() {
        editDialog.openForAdd()
    }

    function focusSearch() {
        searchInput.forceActiveFocus()
        searchInput.selectAll()
    }

    Component.onCompleted: reload()

    Timer {
        id: searchDebounce
        interval: 250
        onTriggered: {
            page.searchText = searchInput.text
            page.currentPage = 0
            page.reload()
        }
    }

    FileDialog {
        id: fileDialog
        title: "انتخاب تصویر لپ‌تاپ"
        nameFilters: ["Image files (*.jpg *.png *.jpeg)"]
        onAccepted: {
            try {
                editDialog.currentImagePath = productManager.process_image_url(fileDialog.selectedFile)
            } catch (e) {
                page.statusMessage("خطا در انتخاب تصویر: " + e)
            }
        }
    }

    FileDialog {
        id: csvImportDialog
        title: "وارد کردن فایل CSV لپ‌تاپ‌ها"
        nameFilters: ["CSV files (*.csv)"]
        onAccepted: {
            try {
                let result = productManager.import_laptops_from_csv(
                    productManager.process_image_url(csvImportDialog.selectedFile)
                )
                if (!result) {
                    page.statusMessage("خطا: پاسخ نامعتبر هنگام وارد کردن CSV.")
                    return
                }
                page.statusMessage(result.message)
                if (result.success) page.reload()
            } catch (e) {
                page.statusMessage("خطا در وارد کردن CSV: " + e)
                console.log("LaptopsPage CSV import failed:", e)
            }
        }
    }

    // --- Delete confirmation ---
    Comp.AppDialog {
        id: deleteConfirmDialog
        width: 380
        title: "تایید حذف"
        iconGlyph: App.Icons.trash
        accent: App.Theme.danger

        contentItem: ColumnLayout {
            spacing: 18
            Text {
                text: "آیا از حذف لپ‌تاپ «" + page.currentDeleteName + "» مطمئن هستید؟ این کار قابل بازگشت نیست."
                color: App.Theme.textMuted
                font.pixelSize: 13
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignLeft
                wrapMode: Text.WordWrap
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Comp.CustomButton {
                    text: "انصراف"; Layout.fillWidth: true
                    normalColor: App.Theme.neutralBg; hoverColor: App.Theme.neutralHover; pressedColor: App.Theme.neutralPressed
                    borderColor: App.Theme.border; borderWidth: 1
                    onClicked: deleteConfirmDialog.close()
                }
                Comp.CustomButton {
                    text: "بله، حذف شود"; Layout.fillWidth: true
                    iconGlyph: App.Icons.trash
                    normalColor: App.Theme.danger; hoverColor: App.Theme.dangerHover; pressedColor: App.Theme.dangerPressed
                    onClicked: {
                        try {
                            productManager.delete_laptop(page.currentDeleteId)
                            page.reload()
                            page.statusMessage("لپ‌تاپ حذف شد.")
                        } catch (e) {
                            page.statusMessage("خطا در حذف: " + e)
                            console.log("delete_laptop failed:", e)
                        }
                        deleteConfirmDialog.close()
                    }
                }
            }
        }
    }

    // --- Sell dialog ---
    Comp.AppDialog {
        id: sellDialog
        width: 400
        title: "فروش لپ‌تاپ"
        iconGlyph: App.Icons.cart
        accent: App.Theme.success

        readonly property int quantity: App.NumberUtils.toInt(sellQuantityInput.text, 0)

        function submit() {
            let qty = App.NumberUtils.toInt(sellQuantityInput.text, 0)
            if (qty > 0 && qty <= page.currentSellStock) {
                try {
                    let ok = productManager.sell_laptop(page.currentSellId, qty)
                    if (ok) {
                        page.reload()
                        sellDialog.close()
                        page.statusMessage("فروش با موفقیت ثبت شد.")
                    } else {
                        page.statusMessage("خطا در ثبت فروش.")
                    }
                } catch (e) {
                    page.statusMessage("خطا در ثبت فروش: " + e)
                    console.log("sell_laptop failed:", e)
                }
            } else if (qty > page.currentSellStock) {
                page.statusMessage("موجودی کافی نیست. موجودی فعلی: " + page.currentSellStock)
            }
        }

        contentItem: ColumnLayout {
            spacing: 16

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 64
                radius: App.Theme.radiusMedium
                color: App.Theme.panelRaised
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    ColumnLayout {
                        spacing: 2
                        Layout.fillWidth: true
                        Text {
                            text: page.currentSellName
                            color: App.Theme.textMain
                            font.pixelSize: 14
                            font.weight: Font.Bold
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignLeft
                        }
                        Text {
                            text: "قیمت واحد: " + App.NumberUtils.formatNumber(page.currentSellPrice) + " تومان"
                            color: App.Theme.textMuted
                            font.pixelSize: 12
                        }
                    }
                    Comp.StatusBadge {
                        text: "موجودی: " + page.currentSellStock
                        accent: page.currentSellStock <= 5 ? App.Theme.warning : App.Theme.success
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Comp.IconButton {
                    implicitWidth: 46; implicitHeight: 46
                    glyph: App.Icons.add
                    accent: App.Theme.success
                    enabled: sellDialog.quantity < page.currentSellStock
                    onClicked: sellQuantityInput.text = String(sellDialog.quantity + 1)
                }
                Comp.StyledTextField {
                    id: sellQuantityInput
                    hintText: "تعداد"
                    validator: IntValidator { bottom: 1 }
                    horizontalAlignment: TextInput.AlignHCenter
                    font.pixelSize: 18
                    onAccepted: sellDialog.submit()
                }
                Comp.IconButton {
                    implicitWidth: 46; implicitHeight: 46
                    glyph: "\ue15b"   // remove
                    accent: App.Theme.textMuted
                    enabled: sellDialog.quantity > 1
                    onClicked: sellQuantityInput.text = String(sellDialog.quantity - 1)
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Text { text: "مبلغ کل"; color: App.Theme.textMuted; font.pixelSize: 13 }
                Item { Layout.fillWidth: true }
                Text {
                    text: App.NumberUtils.formatNumber(page.currentSellPrice * sellDialog.quantity) + " تومان"
                    color: sellDialog.quantity > page.currentSellStock ? App.Theme.danger : App.Theme.success
                    font.pixelSize: 18
                    font.weight: Font.Bold
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Comp.CustomButton {
                    text: "انصراف"; Layout.fillWidth: true
                    normalColor: App.Theme.neutralBg; hoverColor: App.Theme.neutralHover; pressedColor: App.Theme.neutralPressed
                    borderColor: App.Theme.border; borderWidth: 1
                    onClicked: sellDialog.close()
                }
                Comp.CustomButton {
                    text: "تایید فروش"; Layout.fillWidth: true
                    iconGlyph: App.Icons.checkCircle
                    normalColor: App.Theme.success; hoverColor: App.Theme.successHover; pressedColor: App.Theme.successPressed
                    onClicked: sellDialog.submit()
                }
            }
        }
        onOpened: {
            sellQuantityInput.text = "1"
            sellQuantityInput.forceActiveFocus()
            sellQuantityInput.selectAll()
        }
    }

    // --- Add/Edit dialog ---
    Comp.AppDialog {
        id: editDialog
        width: 560
        height: Math.min(720, page.height + 40)
        title: editDialog.isNew ? "افزودن لپ‌تاپ جدید" : "ویرایش لپ‌تاپ"
        iconGlyph: editDialog.isNew ? App.Icons.add : App.Icons.edit
        accent: App.Theme.info

        property bool isNew: true
        property int currentEditId: -1
        property string currentImagePath: ""

        onClosed: editDialog.currentImagePath = ""

        function openForAdd() {
            isNew = true
            currentEditId = -1
            currentImagePath = ""
            editBrandInput.text = ""
            editModelInput.text = ""
            editCpuInput.text = ""
            editRamInput.text = "8"
            editStorageInput.text = "256"
            editStorageTypeInput.text = "SSD"
            editVgaInput.text = ""
            editMonitorInput.text = ""
            editTouchCheck.checked = false
            editBacklitCheck.checked = false
            editOtherInput.text = ""
            editPriceInput.text = ""
            editStockInput.text = ""
            editSoldInput.text = "0"
            open()
        }

        function openForEdit(laptop) {
            if (!laptop) {
                page.statusMessage("خطا: اطلاعات این لپ‌تاپ در دسترس نیست.")
                return
            }
            isNew = false
            currentEditId = laptop.id !== undefined ? laptop.id : -1
            currentImagePath = laptop.image_path || ""
            editBrandInput.text = laptop.brand || ""
            editModelInput.text = laptop.model || ""
            editCpuInput.text = laptop.cpu || ""
            editRamInput.text = String(laptop.ram_gb !== undefined ? laptop.ram_gb : 0)
            editStorageInput.text = String(laptop.storage_gb !== undefined ? laptop.storage_gb : 0)
            editStorageTypeInput.text = laptop.storage_type || ""
            editVgaInput.text = laptop.vga || ""
            editMonitorInput.text = laptop.monitor_size || ""
            editTouchCheck.checked = laptop.has_touch === true
            editBacklitCheck.checked = laptop.has_backlit_keyboard === true
            editOtherInput.text = laptop.other_features || ""
            editPriceInput.text = String(laptop.price !== undefined ? laptop.price : 0)
            editStockInput.text = String(laptop.stock !== undefined ? laptop.stock : 0)
            editSoldInput.text = String(laptop.sold !== undefined ? laptop.sold : 0)
            open()
        }

        function save() {
            if (editBrandInput.text === "" || editModelInput.text === "" || editPriceInput.text === "" || editStockInput.text === "") {
                page.statusMessage("لطفا برند، مدل، قیمت و موجودی را کامل وارد کنید.")
                return
            }
            let ramGb = App.NumberUtils.toInt(editRamInput.text, 0)
            let storageGb = App.NumberUtils.toInt(editStorageInput.text, 0)
            let price = App.NumberUtils.toFloat(editPriceInput.text, 0)
            let stock = App.NumberUtils.toInt(editStockInput.text, 0)
            let sold = App.NumberUtils.toInt(editSoldInput.text, 0)

            try {
                if (editDialog.isNew) {
                    productManager.add_laptop(
                        editBrandInput.text, editModelInput.text, editCpuInput.text,
                        ramGb, storageGb, editStorageTypeInput.text, editVgaInput.text,
                        editMonitorInput.text, editTouchCheck.checked, editBacklitCheck.checked,
                        editOtherInput.text, price, stock, sold, editDialog.currentImagePath
                    )
                    page.statusMessage("لپ‌تاپ با موفقیت اضافه شد.")
                } else {
                    productManager.update_laptop(
                        editDialog.currentEditId, editBrandInput.text, editModelInput.text, editCpuInput.text,
                        ramGb, storageGb, editStorageTypeInput.text, editVgaInput.text,
                        editMonitorInput.text, editTouchCheck.checked, editBacklitCheck.checked,
                        editOtherInput.text, price, stock, sold, editDialog.currentImagePath
                    )
                    page.statusMessage("تغییرات ذخیره شد.")
                }
                page.reload()
                editDialog.close()
            } catch (e) {
                page.statusMessage("خطا در ذخیره‌سازی: " + e + " — لطفا مطمئن شوید فایل‌های برنامه (به‌خصوص product_manager.py) به‌روز هستند.")
                console.log("add/update_laptop failed:", e)
            }
        }

        component SectionTitle: Text {
            color: App.Theme.textMuted
            font.pixelSize: 12
            font.weight: Font.DemiBold
            Layout.fillWidth: true
            Layout.topMargin: 6
            horizontalAlignment: Text.AlignLeft
        }

        contentItem: ColumnLayout {
            spacing: 14

            ScrollView {
                id: editScroll
                Layout.fillWidth: true
                Layout.fillHeight: true
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                contentWidth: availableWidth
                clip: true

                ColumnLayout {
                    width: editScroll.availableWidth
                    spacing: 14

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 2
                        spacing: 14

                        Rectangle {
                            Layout.preferredWidth: 76
                            Layout.preferredHeight: 76
                            radius: App.Theme.radiusMedium
                            color: App.Theme.inputBg
                            border.color: App.Theme.border
                            clip: true
                            Image {
                                id: editPreview
                                anchors.fill: parent
                                anchors.margins: 1
                                source: {
                                    if (editDialog.currentImagePath === "") return ""
                                    try { return productManager.image_url(editDialog.currentImagePath) }
                                    catch (e) { return "" }
                                }
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                visible: status === Image.Ready
                            }
                            Comp.Icon {
                                anchors.centerIn: parent
                                visible: editPreview.status !== Image.Ready
                                glyph: App.Icons.addPhoto
                                size: 30
                                color: App.Theme.textFaint
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text {
                                text: editDialog.currentImagePath === "" ? "تصویری انتخاب نشده" : "تصویر انتخاب شد ✓"
                                color: editDialog.currentImagePath === "" ? App.Theme.textMuted : App.Theme.success
                                font.pixelSize: 13
                            }
                            Comp.CustomButton {
                                text: editDialog.currentImagePath === "" ? "انتخاب تصویر" : "تغییر تصویر"
                                iconGlyph: App.Icons.image
                                Layout.preferredHeight: 36
                                normalColor: App.Theme.neutralBg; hoverColor: App.Theme.neutralHover; pressedColor: App.Theme.neutralPressed
                                borderColor: App.Theme.border; borderWidth: 1
                                onClicked: fileDialog.open()
                            }
                        }
                    }

                    SectionTitle { text: "مدل" }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Comp.StyledTextField { id: editBrandInput; hintText: "برند (مثلا DELL) *" }
                        Comp.StyledTextField { id: editModelInput; hintText: "مدل *" }
                    }

                    SectionTitle { text: "مشخصات فنی" }
                    Comp.StyledTextField { id: editCpuInput; hintText: "پردازنده (CPU)" }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Comp.StyledTextField { id: editRamInput; hintText: "رم (GB)"; validator: IntValidator { bottom: 0 } }
                        Comp.StyledTextField { id: editStorageInput; hintText: "حافظه (GB)"; validator: IntValidator { bottom: 0 } }
                        Comp.StyledTextField { id: editStorageTypeInput; hintText: "نوع حافظه (SSD…)" }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Comp.StyledTextField { id: editVgaInput; hintText: "گرافیک (VGA)" }
                        Comp.StyledTextField { id: editMonitorInput; hintText: "سایز مانیتور (اینچ)" }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Comp.FilterChip {
                            id: editTouchCheck
                            text: "صفحه لمسی"
                            iconGlyph: App.Icons.touch
                            accent: App.Theme.info
                            onClicked: checked = !checked
                        }
                        Comp.FilterChip {
                            id: editBacklitCheck
                            text: "کیبورد نوردار"
                            iconGlyph: App.Icons.keyboard
                            accent: App.Theme.info
                            onClicked: checked = !checked
                        }
                        Item { Layout.fillWidth: true }
                    }
                    Comp.StyledTextField { id: editOtherInput; hintText: "سایر امکانات (finger, sim, hdmi, bt, ...)" }

                    SectionTitle { text: "قیمت و موجودی" }
                    Comp.StyledTextField { id: editPriceInput; hintText: "قیمت (تومان) *" }
                    Text {
                        visible: editPriceInput.text !== ""
                        text: "≈ " + App.NumberUtils.formatNumber(App.NumberUtils.toFloat(editPriceInput.text, 0)) + " تومان"
                        color: App.Theme.primary
                        font.pixelSize: 12
                        Layout.topMargin: -8
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignLeft
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Comp.StyledTextField { id: editStockInput; hintText: "موجودی *"; validator: IntValidator { bottom: 0 } }
                        Comp.StyledTextField { id: editSoldInput; hintText: "فروخته‌شده"; validator: IntValidator { bottom: 0 } }
                    }
                    Item { Layout.preferredHeight: 2 }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Comp.CustomButton {
                    text: "انصراف"; Layout.fillWidth: true
                    normalColor: App.Theme.neutralBg; hoverColor: App.Theme.neutralHover; pressedColor: App.Theme.neutralPressed
                    borderColor: App.Theme.border; borderWidth: 1
                    onClicked: editDialog.close()
                }
                Comp.CustomButton {
                    text: editDialog.isNew ? "افزودن لپ‌تاپ" : "ذخیره تغییرات"
                    iconGlyph: editDialog.isNew ? App.Icons.add : App.Icons.checkCircle
                    Layout.fillWidth: true
                    onClicked: editDialog.save()
                }
            }
        }
    }

    // --- Page layout ---
    ColumnLayout {
        anchors.fill: parent
        spacing: 14

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Comp.StyledTextField {
                id: searchInput
                hintText: "جستجو در برند، مدل، CPU، VGA…  (Ctrl+F)"
                iconGlyph: App.Icons.search
                floatingLabel: false
                Layout.fillWidth: false
                Layout.preferredWidth: Math.min(380, page.width * 0.4)
                onTextChanged: searchDebounce.restart()
            }

            Item { Layout.fillWidth: true }

            Comp.CustomButton {
                text: "ورود CSV"
                iconGlyph: App.Icons.upload
                normalColor: App.Theme.neutralBg; hoverColor: App.Theme.neutralHover; pressedColor: App.Theme.neutralPressed
                borderColor: App.Theme.border; borderWidth: 1
                onClicked: csvImportDialog.open()
            }
            Comp.CustomButton {
                text: "خروجی CSV"
                iconGlyph: App.Icons.download
                normalColor: App.Theme.neutralBg; hoverColor: App.Theme.neutralHover; pressedColor: App.Theme.neutralPressed
                borderColor: App.Theme.border; borderWidth: 1
                onClicked: {
                    try {
                        let ok = productManager.export_laptops_to_csv()
                        page.statusMessage(ok ? "فایل CSV با موفقیت ذخیره شد." : "داده‌ای برای خروجی گرفتن وجود ندارد.")
                    } catch (e) {
                        page.statusMessage("خطا در خروجی گرفتن: " + e)
                        console.log("export_laptops_to_csv failed:", e)
                    }
                }
            }
            Comp.CustomButton {
                text: "لپ‌تاپ جدید"
                iconGlyph: App.Icons.add
                onClicked: editDialog.openForAdd()
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: App.Theme.radiusLarge
            color: App.Theme.panelBg
            border.color: App.Theme.border
            clip: true

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 1
                spacing: 0

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 46
                    color: App.Theme.panelRaised
                    topLeftRadius: App.Theme.radiusLarge
                    topRightRadius: App.Theme.radiusLarge

                    component HeaderCell: Item {
                        id: headerCell
                        property string label: ""
                        property string key: ""
                        property string activeKey: ""
                        property bool descending: false
                        property int align: Text.AlignHCenter
                        signal sortRequested(string key)
                        Layout.fillHeight: true

                        RowLayout {
                            anchors.fill: parent
                            spacing: 2
                            Item { Layout.fillWidth: headerCell.align !== Text.AlignLeft }
                            Text {
                                text: headerCell.label
                                color: headerCell.activeKey === headerCell.key && headerCell.key !== ""
                                       ? App.Theme.textMain : App.Theme.textMuted
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                            }
                            Comp.Icon {
                                visible: headerCell.key !== ""
                                opacity: headerCell.activeKey === headerCell.key ? 1 : (headerMouse.containsMouse ? 0.5 : 0)
                                glyph: headerCell.activeKey === headerCell.key && headerCell.descending
                                       ? App.Icons.arrowDown : App.Icons.arrowUp
                                size: 14
                                color: App.Theme.primary
                                Behavior on opacity { NumberAnimation { duration: App.Theme.animFast } }
                            }
                            Item { Layout.fillWidth: true }
                        }
                        MouseArea {
                            id: headerMouse
                            anchors.fill: parent
                            enabled: headerCell.key !== ""
                            hoverEnabled: true
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: headerCell.sortRequested(headerCell.key)
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: page.colSpacing

                        Item { Layout.preferredWidth: page.colThumb }
                        HeaderCell {
                            label: "برند / مدل"; key: "brand"; align: Text.AlignLeft
                            Layout.fillWidth: true; Layout.preferredWidth: 130; Layout.minimumWidth: 110
                            activeKey: page.sortColumn; descending: page.sortDescending
                            onSortRequested: (k) => page.sortBy(k)
                        }
                        HeaderCell {
                            label: "پردازنده"; key: "cpu"; Layout.preferredWidth: page.colCpu
                            activeKey: page.sortColumn; descending: page.sortDescending
                            onSortRequested: (k) => page.sortBy(k)
                        }
                        HeaderCell {
                            label: "رم"; key: "ram_gb"; Layout.preferredWidth: page.colRam
                            activeKey: page.sortColumn; descending: page.sortDescending
                            onSortRequested: (k) => page.sortBy(k)
                        }
                        HeaderCell {
                            label: "حافظه"; key: "storage_gb"; Layout.preferredWidth: page.colStorage
                            activeKey: page.sortColumn; descending: page.sortDescending
                            onSortRequested: (k) => page.sortBy(k)
                        }
                        HeaderCell {
                            visible: page.showVga
                            label: "گرافیک"; Layout.preferredWidth: page.colVga
                        }
                        HeaderCell {
                            label: "قیمت (تومان)"; key: "price"; Layout.preferredWidth: page.colPrice
                            activeKey: page.sortColumn; descending: page.sortDescending
                            onSortRequested: (k) => page.sortBy(k)
                        }
                        HeaderCell {
                            label: "موجودی"; key: "stock"; Layout.preferredWidth: page.colStock
                            activeKey: page.sortColumn; descending: page.sortDescending
                            onSortRequested: (k) => page.sortBy(k)
                        }
                        HeaderCell { label: "عملیات"; Layout.preferredWidth: page.colActions }
                    }
                }

                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: App.Theme.border }

                ListView {
                    id: laptopList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    model: laptopModel
                    clip: true
                    spacing: 0
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                    delegate: Rectangle {
                        id: laptopRow
                        // Each role is declared as its own explicitly-named
                        // required property, matching the dict keys
                        // returned by _row_to_laptop() exactly. We
                        // deliberately do NOT use the "whole row object"
                        // capture pattern (required property var model)
                        // here, because this table's data itself contains
                        // a field literally named "model" (the laptop's
                        // model number), which would collide with it.
                        required property int index
                        required property int id
                        required property string brand
                        required property string model
                        required property string cpu
                        required property int ram_gb
                        required property int storage_gb
                        required property string storage_type
                        required property string vga
                        required property string monitor_size
                        required property bool has_touch
                        required property bool has_backlit_keyboard
                        required property string other_features
                        required property real price
                        required property int stock
                        required property int sold
                        required property string image_path
                        required property bool low_stock
                        required property bool out_of_stock

                        width: ListView.view.width
                        height: 68
                        color: rowHover.hovered ? App.Theme.panelHover
                               : (laptopRow.index % 2 === 1 ? App.Theme.alpha(App.Theme.panelRaised, 0.45) : "transparent")
                        Behavior on color { ColorAnimation { duration: App.Theme.animFast } }

                        HoverHandler { id: rowHover }

                        opacity: 0
                        transform: Translate { id: rowShift; y: 10 }
                        Component.onCompleted: rowIntro.start()
                        ParallelAnimation {
                            id: rowIntro
                            SequentialAnimation {
                                PauseAnimation { duration: Math.max(0, Math.min(laptopRow.index, 14)) * 22 }
                                NumberAnimation { target: laptopRow; property: "opacity"; to: 1; duration: 220; easing.type: Easing.OutCubic }
                            }
                            SequentialAnimation {
                                PauseAnimation { duration: Math.max(0, Math.min(laptopRow.index, 14)) * 22 }
                                NumberAnimation { target: rowShift; property: "y"; to: 0; duration: 280; easing.type: Easing.OutCubic }
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.topMargin: 12
                            anchors.bottomMargin: 12
                            width: 3
                            radius: 2
                            visible: laptopRow.low_stock || laptopRow.out_of_stock
                            color: laptopRow.out_of_stock ? App.Theme.danger : App.Theme.warning
                        }
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: 1
                            color: App.Theme.alpha(App.Theme.border, 0.6)
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: page.colSpacing

                            Rectangle {
                                Layout.preferredWidth: page.colThumb
                                Layout.preferredHeight: page.colThumb
                                radius: 10
                                color: App.Theme.inputBg
                                border.color: App.Theme.border
                                clip: true
                                Image {
                                    id: thumb
                                    anchors.fill: parent
                                    anchors.margins: 1
                                    source: {
                                        try { return productManager.image_url(laptopRow.image_path) }
                                        catch (e) { return "" }
                                    }
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    visible: status === Image.Ready
                                }
                                Comp.Icon {
                                    anchors.centerIn: parent
                                    visible: thumb.status !== Image.Ready
                                    glyph: App.Icons.laptop
                                    size: 20
                                    color: App.Theme.textFaint
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    enabled: thumb.status === Image.Ready
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        try { productManager.open_image(laptopRow.image_path) }
                                        catch (e) { page.statusMessage("خطا در باز کردن تصویر: " + e) }
                                    }
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 130
                                Layout.minimumWidth: 110
                                Layout.maximumWidth: 100000
                                clip: true
                                spacing: 4
                                RowLayout {
                                    spacing: 6
                                    Layout.fillWidth: true
                                    Text {
                                        text: laptopRow.brand
                                        color: App.Theme.textMain
                                        font.pixelSize: 14
                                        font.weight: Font.Bold
                                    }
                                    Text {
                                        text: laptopRow.model
                                        color: App.Theme.textMain
                                        font.pixelSize: 14
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                        horizontalAlignment: Text.AlignLeft
                                    }
                                }
                                RowLayout {
                                    spacing: 6
                                    Comp.StatusBadge {
                                        visible: laptopRow.low_stock || laptopRow.out_of_stock
                                        text: laptopRow.out_of_stock ? "ناموجود" : "موجودی کم"
                                        accent: laptopRow.out_of_stock ? App.Theme.danger : App.Theme.warning
                                        pulse: laptopRow.out_of_stock
                                    }
                                    Comp.StatusBadge {
                                        visible: laptopRow.has_touch
                                        text: "لمسی"
                                        iconGlyph: App.Icons.touch
                                        accent: App.Theme.info
                                    }
                                    Comp.StatusBadge {
                                        visible: laptopRow.has_backlit_keyboard
                                        text: "نوردار"
                                        iconGlyph: App.Icons.keyboard
                                        accent: App.Theme.violet
                                    }
                                }
                            }

                            Text {
                                Layout.preferredWidth: page.colCpu
                                horizontalAlignment: Text.AlignHCenter
                                text: laptopRow.cpu || "—"
                                color: App.Theme.textMuted
                                font.pixelSize: 13
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.preferredWidth: page.colRam
                                horizontalAlignment: Text.AlignHCenter
                                text: laptopRow.ram_gb + " GB"
                                color: App.Theme.textMuted
                                font.pixelSize: 13
                            }
                            Text {
                                Layout.preferredWidth: page.colStorage
                                horizontalAlignment: Text.AlignHCenter
                                text: laptopRow.storage_gb + " GB " + laptopRow.storage_type
                                color: App.Theme.textMuted
                                font.pixelSize: 13
                                elide: Text.ElideRight
                            }
                            Text {
                                visible: page.showVga
                                Layout.preferredWidth: page.colVga
                                horizontalAlignment: Text.AlignHCenter
                                text: laptopRow.vga || "—"
                                color: App.Theme.textMuted
                                font.pixelSize: 13
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.preferredWidth: page.colPrice
                                horizontalAlignment: Text.AlignHCenter
                                text: App.NumberUtils.formatNumber(laptopRow.price)
                                color: App.Theme.textMain
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                            }
                            Item {
                                Layout.preferredWidth: page.colStock
                                Layout.preferredHeight: 28
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: laptopStockText.implicitWidth + 22
                                    height: 26
                                    radius: 13
                                    color: laptopRow.out_of_stock ? App.Theme.alpha(App.Theme.danger, 0.14)
                                           : laptopRow.low_stock ? App.Theme.alpha(App.Theme.warning, 0.14)
                                           : App.Theme.alpha(App.Theme.success, 0.12)
                                    Text {
                                        id: laptopStockText
                                        anchors.centerIn: parent
                                        text: laptopRow.stock
                                        color: laptopRow.out_of_stock ? App.Theme.danger
                                               : (laptopRow.low_stock ? App.Theme.warning : App.Theme.success)
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }

                            RowLayout {
                                Layout.preferredWidth: page.colActions
                                spacing: 6
                                Comp.IconButton {
                                    glyph: App.Icons.cart
                                    accent: App.Theme.success
                                    tooltip: "فروش"
                                    enabled: laptopRow.stock > 0
                                    onClicked: {
                                        page.currentSellId = laptopRow.id
                                        page.currentSellStock = laptopRow.stock
                                        page.currentSellPrice = laptopRow.price
                                        page.currentSellName = laptopRow.brand + " " + laptopRow.model
                                        sellDialog.open()
                                    }
                                }
                                Comp.IconButton {
                                    glyph: App.Icons.edit
                                    accent: App.Theme.info
                                    tooltip: "ویرایش"
                                    onClicked: {
                                        editDialog.openForEdit({
                                            id: laptopRow.id,
                                            brand: laptopRow.brand,
                                            model: laptopRow.model,
                                            cpu: laptopRow.cpu,
                                            ram_gb: laptopRow.ram_gb,
                                            storage_gb: laptopRow.storage_gb,
                                            storage_type: laptopRow.storage_type,
                                            vga: laptopRow.vga,
                                            monitor_size: laptopRow.monitor_size,
                                            has_touch: laptopRow.has_touch,
                                            has_backlit_keyboard: laptopRow.has_backlit_keyboard,
                                            other_features: laptopRow.other_features,
                                            price: laptopRow.price,
                                            stock: laptopRow.stock,
                                            sold: laptopRow.sold,
                                            image_path: laptopRow.image_path
                                        })
                                    }
                                }
                                Comp.IconButton {
                                    glyph: App.Icons.trash
                                    accent: App.Theme.danger
                                    tooltip: "حذف"
                                    onClicked: {
                                        page.currentDeleteId = laptopRow.id
                                        page.currentDeleteName = laptopRow.brand + " " + laptopRow.model
                                        deleteConfirmDialog.open()
                                    }
                                }
                            }
                        }
                    }

                    Comp.EmptyState {
                        anchors.centerIn: parent
                        visible: laptopModel.count === 0
                        iconGlyph: page.searchText !== "" ? App.Icons.search : App.Icons.laptop
                        title: "لپ‌تاپی یافت نشد"
                        subtitle: page.searchText !== ""
                                  ? "عبارت جستجو را تغییر دهید"
                                  : "با دکمه «لپ‌تاپ جدید» اولین مورد را اضافه کنید"
                    }
                }
            }
        }

        Comp.Pagination {
            Layout.fillWidth: true
            currentPage: page.currentPage
            totalPages: page.totalPages()
            totalCount: page.totalCount
            itemLabel: "لپ‌تاپ"
            onPageRequested: (target) => {
                page.currentPage = target
                page.reload()
            }
        }
    }
}
