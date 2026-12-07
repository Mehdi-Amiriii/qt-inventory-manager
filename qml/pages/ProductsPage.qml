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
    property string filterMode: ""   // "", "low_stock", "out_of_stock", "best_selling"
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

    // Responsive columns: hide the least important ones on narrow windows.
    readonly property bool showSku: page.width > 860
    readonly property bool showSize: page.width > 1040
    readonly property int colThumb: 44
    readonly property int colType: 96
    readonly property int colSku: 84
    readonly property int colSize: 76
    readonly property int colPrice: 112
    readonly property int colStock: 96
    readonly property int colSold: 60
    readonly property int colActions: 114
    readonly property int colSpacing: 10

    signal statusMessage(string message)

    ListModel { id: productModel }

    function reload() {
        let result = productManager.get_products_page(
            page.searchText, page.sortColumn, page.sortDescending,
            page.filterMode, page.currentPage, page.pageSize
        )
        productModel.clear()
        for (let i = 0; i < result.items.length; i++) {
            productModel.append(result.items[i])
        }
        page.totalCount = result.total_count
    }

    function setFilter(mode) {
        page.filterMode = (page.filterMode === mode) ? "" : mode
        page.currentPage = 0
        page.reload()
    }

    // Used by dashboard/sidebar shortcuts: always applies (never toggles off).
    function applyFilter(mode) {
        page.filterMode = mode
        page.currentPage = 0
        page.reload()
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

    // Debounce typing so the list doesn't re-query on every keystroke.
    Timer {
        id: searchDebounce
        interval: 250
        onTriggered: {
            page.searchText = searchInput.text
            page.currentPage = 0
            page.reload()
        }
    }

    // --- File dialogs ---
    FileDialog {
        id: fileDialog
        title: "انتخاب تصویر کالا"
        nameFilters: ["Image files (*.jpg *.png *.jpeg)"]
        onAccepted: page.currentImagePath = productManager.process_image_url(fileDialog.selectedFile)
    }
    FileDialog {
        id: editFileDialog
        title: "انتخاب تصویر جدید کالا"
        nameFilters: ["Image files (*.jpg *.png *.jpeg)"]
        onAccepted: editDialog.currentImagePath = productManager.process_image_url(editFileDialog.selectedFile)
    }
    FileDialog {
        id: csvImportDialog
        title: "وارد کردن فایل CSV"
        nameFilters: ["CSV files (*.csv)"]
        onAccepted: {
            let result = productManager.import_products_from_csv(
                productManager.process_image_url(csvImportDialog.selectedFile)
            )
            page.statusMessage(result.message)
            if (result.success) page.reload()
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
                text: "آیا از حذف «" + page.currentDeleteName + "» مطمئن هستید؟ این کار قابل بازگشت نیست."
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
                        productManager.delete_product(page.currentDeleteId)
                        page.reload()
                        deleteConfirmDialog.close()
                        page.statusMessage("کالا حذف شد.")
                    }
                }
            }
        }
    }

    // --- Sell dialog ---
    Comp.AppDialog {
        id: sellDialog
        objectName: "productSellDialog"
        width: 400
        title: "فروش کالا"
        iconGlyph: App.Icons.cart
        accent: App.Theme.success

        readonly property int quantity: App.NumberUtils.toInt(sellQuantityInput.text, 0)

        function submit() {
            let qty = App.NumberUtils.toInt(sellQuantityInput.text, 0)
            if (qty > 0 && qty <= page.currentSellStock) {
                let ok = productManager.sell_product(page.currentSellId, qty)
                if (ok) {
                    page.reload()
                    sellDialog.close()
                    page.statusMessage("فروش با موفقیت ثبت شد.")
                } else {
                    page.statusMessage("خطا در ثبت فروش.")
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
                Text {
                    text: "مبلغ کل"
                    color: App.Theme.textMuted
                    font.pixelSize: 13
                }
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

    // --- Add/Edit dialog (shared layout via property-driven mode) ---
    Comp.AppDialog {
        id: editDialog
        width: 520
        height: Math.min(700, page.height + 40)
        title: editDialog.isNew ? "افزودن کالای جدید" : "ویرایش کالا"
        iconGlyph: editDialog.isNew ? App.Icons.add : App.Icons.edit

        property bool isNew: true
        property int currentEditId: -1
        property string currentImagePath: ""

        onClosed: editDialog.currentImagePath = ""

        function openForAdd() {
            isNew = true
            currentEditId = -1
            currentImagePath = ""
            editNameInput.text = ""
            editPriceInput.text = ""
            editStockInput.text = ""
            editSoldInput.text = "0"
            editItemTypeInput.text = ""
            editSkuInput.text = ""
            editSizeInput.text = ""
            editSupplierInput.text = ""
            editUnitInput.text = "عدد"
            editDescriptionInput.text = ""
            open()
        }

        function openForEdit(product) {
            isNew = false
            currentEditId = product.id
            currentImagePath = product.image_path
            editNameInput.text = product.name
            editPriceInput.text = product.price
            editStockInput.text = product.stock
            editSoldInput.text = product.sold
            editItemTypeInput.text = product.item_type
            editSkuInput.text = product.sku
            editSizeInput.text = product.size
            editSupplierInput.text = product.supplier
            editUnitInput.text = product.unit
            editDescriptionInput.text = product.description
            open()
        }

        function save() {
            if (editNameInput.text === "" || editPriceInput.text === "" || editStockInput.text === "") {
                page.statusMessage("لطفا نام، قیمت و موجودی را کامل وارد کنید.")
                return
            }
            let price = App.NumberUtils.toFloat(editPriceInput.text, 0)
            let stock = App.NumberUtils.toInt(editStockInput.text, 0)
            let sold = App.NumberUtils.toInt(editSoldInput.text, 0)

            if (editDialog.isNew) {
                productManager.add_product(
                    editNameInput.text, price, stock, sold,
                    editDialog.currentImagePath,
                    editItemTypeInput.text, editSupplierInput.text, editUnitInput.text,
                    editSkuInput.text, editSizeInput.text, editDescriptionInput.text
                )
                page.statusMessage("کالا با موفقیت اضافه شد.")
            } else {
                productManager.update_product(
                    editDialog.currentEditId, editNameInput.text, price, stock, sold,
                    editDialog.currentImagePath,
                    editItemTypeInput.text, editSupplierInput.text, editUnitInput.text,
                    editSkuInput.text, editSizeInput.text, editDescriptionInput.text
                )
                page.statusMessage("تغییرات ذخیره شد.")
            }
            page.reload()
            editDialog.close()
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

                    // Image picker with live preview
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
                                source: editDialog.currentImagePath !== "" ? productManager.image_url(editDialog.currentImagePath) : ""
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
                                onClicked: editFileDialog.open()
                            }
                        }
                    }

                    SectionTitle { text: "اطلاعات اصلی" }
                    Comp.StyledTextField { id: editNameInput; hintText: "نام کالا (مثلاً HDMI) *" }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Comp.StyledTextField { id: editItemTypeInput; hintText: "جنس (کابل، تبدیل، هارد…)" }
                        Comp.StyledTextField { id: editSkuInput; hintText: "کد" }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Comp.StyledTextField { id: editSizeInput; hintText: "اندازه (مثلا 3 متر)" }
                        Comp.StyledTextField { id: editUnitInput; hintText: "واحد" }
                    }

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
                        Comp.StyledTextField { id: editStockInput; hintText: "موجودی انبار *"; validator: IntValidator { bottom: 0 } }
                        Comp.StyledTextField { id: editSoldInput; hintText: "تعداد فروخته شده"; validator: IntValidator { bottom: 0 } }
                    }

                    SectionTitle { text: "سایر اطلاعات" }
                    Comp.StyledTextField { id: editSupplierInput; hintText: "تأمین‌کننده" }
                    Comp.StyledTextField { id: editDescriptionInput; hintText: "توضیحات" }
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
                    text: editDialog.isNew ? "افزودن کالا" : "ذخیره تغییرات"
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

        // Toolbar: search + actions
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Comp.StyledTextField {
                id: searchInput
                objectName: "productSearch"
                hintText: "جستجو در نام، جنس، کد، تأمین‌کننده…  (Ctrl+F)"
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
                    let ok = productManager.export_to_csv()
                    page.statusMessage(ok ? "فایل CSV با موفقیت ذخیره شد." : "داده‌ای برای خروجی گرفتن وجود ندارد.")
                }
            }
            Comp.CustomButton {
                text: "کالای جدید"
                iconGlyph: App.Icons.add
                onClicked: editDialog.openForAdd()
            }
        }

        // Filter chips
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Comp.FilterChip {
                text: "همه کالاها"
                iconGlyph: App.Icons.products
                checked: page.filterMode === ""
                onClicked: page.applyFilter("")
            }
            Comp.FilterChip {
                text: "موجودی کم"
                iconGlyph: App.Icons.warning
                accent: App.Theme.warning
                checked: page.filterMode === "low_stock"
                onClicked: page.setFilter("low_stock")
            }
            Comp.FilterChip {
                text: "ناموجود"
                iconGlyph: App.Icons.outOfStock
                accent: App.Theme.danger
                checked: page.filterMode === "out_of_stock"
                onClicked: page.setFilter("out_of_stock")
            }
            Comp.FilterChip {
                text: "پرفروش‌ترین"
                iconGlyph: App.Icons.fire
                accent: App.Theme.success
                checked: page.filterMode === "best_selling"
                onClicked: page.setFilter("best_selling")
            }

            Item { Layout.fillWidth: true }
        }

        // Table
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

                // Header row (clickable for sorting)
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
                            Item {
                                Layout.fillWidth: headerCell.align !== Text.AlignLeft
                            }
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
                            label: "نام کالا"; key: "name"; align: Text.AlignLeft
                            Layout.fillWidth: true; Layout.preferredWidth: 160
                            activeKey: page.sortColumn; descending: page.sortDescending
                            onSortRequested: (k) => page.sortBy(k)
                        }
                        HeaderCell {
                            label: "جنس"; key: "item_type"; Layout.preferredWidth: page.colType
                            activeKey: page.sortColumn; descending: page.sortDescending
                            onSortRequested: (k) => page.sortBy(k)
                        }
                        HeaderCell {
                            visible: page.showSku
                            label: "کد"; key: "sku"; Layout.preferredWidth: page.colSku
                            activeKey: page.sortColumn; descending: page.sortDescending
                            onSortRequested: (k) => page.sortBy(k)
                        }
                        HeaderCell {
                            visible: page.showSize
                            label: "اندازه"; key: "size"; Layout.preferredWidth: page.colSize
                            activeKey: page.sortColumn; descending: page.sortDescending
                            onSortRequested: (k) => page.sortBy(k)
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
                        HeaderCell {
                            label: "فروش"; key: "sold"; Layout.preferredWidth: page.colSold
                            activeKey: page.sortColumn; descending: page.sortDescending
                            onSortRequested: (k) => page.sortBy(k)
                        }
                        HeaderCell { label: "عملیات"; Layout.preferredWidth: page.colActions }
                    }
                }

                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: App.Theme.border }

                ListView {
                    id: productList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    model: productModel
                    clip: true
                    spacing: 0
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                    delegate: Rectangle {
                        id: productRow
                        required property var model
                        required property int index
                        width: ListView.view.width
                        height: 66
                        property bool lowStock: productRow.model.low_stock === true
                        property bool outOfStock: productRow.model.out_of_stock === true
                        color: rowHover.hovered ? App.Theme.panelHover
                               : (productRow.index % 2 === 1 ? App.Theme.alpha(App.Theme.panelRaised, 0.45) : "transparent")
                        Behavior on color { ColorAnimation { duration: App.Theme.animFast } }

                        HoverHandler { id: rowHover }

                        // Staggered entrance
                        opacity: 0
                        transform: Translate { id: rowShift; y: 10 }
                        Component.onCompleted: rowIntro.start()
                        ParallelAnimation {
                            id: rowIntro
                            SequentialAnimation {
                                PauseAnimation { duration: Math.max(0, Math.min(productRow.index, 14)) * 22 }
                                NumberAnimation { target: productRow; property: "opacity"; to: 1; duration: 220; easing.type: Easing.OutCubic }
                            }
                            SequentialAnimation {
                                PauseAnimation { duration: Math.max(0, Math.min(productRow.index, 14)) * 22 }
                                NumberAnimation { target: rowShift; property: "y"; to: 0; duration: 280; easing.type: Easing.OutCubic }
                            }
                        }

                        // Status stripe on the leading (right) edge
                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.topMargin: 12
                            anchors.bottomMargin: 12
                            width: 3
                            radius: 2
                            visible: productRow.lowStock || productRow.outOfStock
                            color: productRow.outOfStock ? App.Theme.danger : App.Theme.warning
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

                            // Thumbnail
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
                                    source: productManager.image_url(productRow.model.image_path)
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    visible: status === Image.Ready
                                }
                                Comp.Icon {
                                    anchors.centerIn: parent
                                    visible: thumb.status !== Image.Ready
                                    glyph: App.Icons.products
                                    size: 20
                                    color: App.Theme.textFaint
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    enabled: thumb.status === Image.Ready
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: productManager.open_image(productRow.model.image_path)
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 160
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 4

                                Text {
                                    Layout.fillWidth: true
                                    text: productRow.model.name
                                    color: App.Theme.textMain
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                    horizontalAlignment: Text.AlignLeft
                                }
                                RowLayout {
                                    spacing: 6
                                    visible: productRow.lowStock || productRow.outOfStock || productRow.model.supplier !== ""
                                    Comp.StatusBadge {
                                        visible: productRow.lowStock || productRow.outOfStock
                                        text: productRow.outOfStock ? "ناموجود" : "موجودی کم"
                                        accent: productRow.outOfStock ? App.Theme.danger : App.Theme.warning
                                        pulse: productRow.outOfStock
                                    }
                                    Text {
                                        visible: productRow.model.supplier !== ""
                                        text: productRow.model.supplier
                                        color: App.Theme.textFaint
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                        Layout.maximumWidth: 140
                                    }
                                }
                            }

                            Text {
                                Layout.preferredWidth: page.colType
                                horizontalAlignment: Text.AlignHCenter
                                text: productRow.model.item_type
                                color: App.Theme.textMuted
                                font.pixelSize: 13
                                elide: Text.ElideRight
                            }

                            Text {
                                visible: page.showSku
                                Layout.preferredWidth: page.colSku
                                horizontalAlignment: Text.AlignHCenter
                                text: productRow.model.sku || "—"
                                color: App.Theme.textMuted
                                font.pixelSize: 13
                                elide: Text.ElideRight
                            }

                            Text {
                                visible: page.showSize
                                Layout.preferredWidth: page.colSize
                                horizontalAlignment: Text.AlignHCenter
                                text: productRow.model.size || "—"
                                color: App.Theme.textMuted
                                font.pixelSize: 13
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.preferredWidth: page.colPrice
                                horizontalAlignment: Text.AlignHCenter
                                text: App.NumberUtils.formatNumber(productRow.model.price)
                                color: App.Theme.textMain
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                            }

                            // Stock pill
                            Item {
                                Layout.preferredWidth: page.colStock
                                Layout.preferredHeight: 28
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: stockText.implicitWidth + 20
                                    height: 26
                                    radius: 13
                                    color: productRow.outOfStock ? App.Theme.alpha(App.Theme.danger, 0.14)
                                           : productRow.lowStock ? App.Theme.alpha(App.Theme.warning, 0.14)
                                           : App.Theme.alpha(App.Theme.success, 0.12)
                                    Text {
                                        id: stockText
                                        anchors.centerIn: parent
                                        text: productRow.model.stock + " " + productRow.model.unit
                                        color: productRow.outOfStock ? App.Theme.danger
                                               : (productRow.lowStock ? App.Theme.warning : App.Theme.success)
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }

                            Text {
                                Layout.preferredWidth: page.colSold
                                horizontalAlignment: Text.AlignHCenter
                                text: productRow.model.sold
                                color: App.Theme.textMuted
                                font.pixelSize: 13
                            }

                            RowLayout {
                                Layout.preferredWidth: page.colActions
                                spacing: 6

                                Comp.IconButton {
                                    glyph: App.Icons.cart
                                    accent: App.Theme.success
                                    tooltip: "فروش"
                                    enabled: productRow.model.stock > 0
                                    onClicked: {
                                        page.currentSellId = productRow.model.id
                                        page.currentSellStock = productRow.model.stock
                                        page.currentSellPrice = productRow.model.price
                                        page.currentSellName = productRow.model.name
                                        sellDialog.open()
                                    }
                                }

                                Comp.IconButton {
                                    glyph: App.Icons.edit
                                    accent: App.Theme.info
                                    tooltip: "ویرایش"
                                    onClicked: {
                                        editDialog.openForEdit({
                                            id: productRow.model.id,
                                            name: productRow.model.name,
                                            price: productRow.model.price,
                                            stock: productRow.model.stock,
                                            sold: productRow.model.sold,
                                            image_path: productRow.model.image_path,
                                            item_type: productRow.model.item_type,
                                            supplier: productRow.model.supplier,
                                            unit: productRow.model.unit,
                                            sku: productRow.model.sku,
                                            size: productRow.model.size,
                                            description: productRow.model.description
                                        })
                                    }
                                }

                                Comp.IconButton {
                                    glyph: App.Icons.trash
                                    accent: App.Theme.danger
                                    tooltip: "حذف"
                                    onClicked: {
                                        page.currentDeleteId = productRow.model.id
                                        page.currentDeleteName = productRow.model.name
                                        deleteConfirmDialog.open()
                                    }
                                }
                            }
                        }
                    }

                    Comp.EmptyState {
                        anchors.centerIn: parent
                        visible: productModel.count === 0
                        iconGlyph: page.searchText !== "" ? App.Icons.search : App.Icons.products
                        title: "کالایی یافت نشد"
                        subtitle: page.searchText !== "" || page.filterMode !== ""
                                  ? "فیلتر یا عبارت جستجو را تغییر دهید"
                                  : "با دکمه «کالای جدید» اولین کالا را اضافه کنید"
                    }
                }
            }
        }

        // Pagination
        Comp.Pagination {
            Layout.fillWidth: true
            currentPage: page.currentPage
            totalPages: page.totalPages()
            totalCount: page.totalCount
            itemLabel: "کالا"
            onPageRequested: (target) => {
                page.currentPage = target
                page.reload()
            }
        }
    }
}
