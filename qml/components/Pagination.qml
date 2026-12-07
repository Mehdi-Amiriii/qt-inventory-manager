pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../" as App

// Numbered pager: « ‹ 1 … 4 5 6 … 12 › »
RowLayout {
    id: pager
    property int currentPage: 0      // zero-based
    property int totalPages: 1
    property int totalCount: 0
    property string itemLabel: "مورد"

    signal pageRequested(int page)

    spacing: 6

    function pageList() {
        let total = pager.totalPages
        let cur = pager.currentPage
        let pages = []
        if (total <= 7) {
            for (let i = 0; i < total; i++) pages.push(i)
            return pages
        }
        pages.push(0)
        let start = Math.max(1, cur - 1)
        let end = Math.min(total - 2, cur + 1)
        if (start > 1) pages.push(-1)
        for (let i = start; i <= end; i++) pages.push(i)
        if (end < total - 2) pages.push(-1)
        pages.push(total - 1)
        return pages
    }

    Text {
        text: App.NumberUtils.formatNumber(pager.totalCount) + " " + pager.itemLabel
        color: App.Theme.textMuted
        font.pixelSize: 13
    }

    Item { Layout.fillWidth: true }

    IconButton {
        glyph: App.Icons.chevronRight     // RTL: "previous" points right
        accent: App.Theme.textMuted
        tooltip: "صفحه قبل"
        enabled: pager.currentPage > 0
        onClicked: pager.pageRequested(pager.currentPage - 1)
    }

    Repeater {
        model: pager.pageList()
        delegate: Rectangle {
            id: pageButton
            required property int modelData
            readonly property bool isGap: modelData < 0
            readonly property bool isCurrent: modelData === pager.currentPage
            implicitWidth: 34
            implicitHeight: 34
            radius: 10
            color: pageButton.isCurrent ? App.Theme.primary
                   : (pageMouse.containsMouse && !pageButton.isGap ? App.Theme.panelHover : "transparent")
            border.color: pageButton.isCurrent || pageButton.isGap ? "transparent" : App.Theme.border
            Behavior on color { ColorAnimation { duration: App.Theme.animFast } }

            Text {
                anchors.centerIn: parent
                text: pageButton.isGap ? "…" : String(pageButton.modelData + 1)
                color: pageButton.isCurrent ? "#ffffff" : App.Theme.textMuted
                font.pixelSize: 13
                font.weight: pageButton.isCurrent ? Font.Bold : Font.Normal
            }
            MouseArea {
                id: pageMouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: !pageButton.isGap && !pageButton.isCurrent
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: pager.pageRequested(pageButton.modelData)
            }
        }
    }

    IconButton {
        glyph: App.Icons.chevronLeft
        accent: App.Theme.textMuted
        tooltip: "صفحه بعد"
        enabled: pager.currentPage + 1 < pager.totalPages
        onClicked: pager.pageRequested(pager.currentPage + 1)
    }
}
