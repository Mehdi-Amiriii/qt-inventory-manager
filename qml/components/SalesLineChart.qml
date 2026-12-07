import QtQuick
import "../" as App

// Smooth area chart of daily sales with an animated reveal and a hover
// tooltip. data: array of {date: "YYYY-MM-DD", amount: number, quantity: n}
Item {
    id: root
    property var chartData: []
    property color lineColor: App.Theme.primary
    property color lineColorEnd: App.Theme.primaryEnd
    property color gridColor: App.Theme.border
    property color labelColor: App.Theme.textMuted

    property real reveal: 0
    property int hoverIndex: -1

    readonly property var pad: ({ left: 52, right: 14, top: 14, bottom: 28 })

    NumberAnimation {
        id: revealAnimation
        target: root
        property: "reveal"
        from: 0
        to: 1
        duration: 900
        easing.type: Easing.OutCubic
    }

    function maxValue() {
        let points = root.chartData || []
        let maxVal = 0
        for (let i = 0; i < points.length; i++) {
            if (points[i].amount > maxVal) maxVal = points[i].amount
        }
        if (maxVal <= 0) return 4   // empty chart: axis 0..4 instead of fractional labels
        // Round the axis up to a "nice" number
        let magnitude = Math.pow(10, Math.floor(Math.log(maxVal) / Math.LN10))
        return Math.ceil(maxVal / magnitude * 2) / 2 * magnitude
    }

    function xFor(i) {
        let points = root.chartData || []
        let plotW = canvas.width - pad.left - pad.right
        return points.length > 1 ? pad.left + plotW * i / (points.length - 1) : pad.left + plotW / 2
    }

    function yFor(v, maxVal) {
        let plotH = canvas.height - pad.top - pad.bottom
        return pad.top + plotH - plotH * (v / maxVal) * root.reveal
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        renderStrategy: Canvas.Cooperative

        onPaint: {
            let ctx = getContext("2d")
            ctx.reset()
            ctx.clearRect(0, 0, width, height)

            let points = root.chartData || []
            let pad = root.pad
            let plotW = width - pad.left - pad.right
            let plotH = height - pad.top - pad.bottom
            if (plotW <= 0 || plotH <= 0) return

            let maxVal = root.maxValue()

            // Grid + y-axis labels
            ctx.font = "11px Vazirmatn"
            ctx.lineWidth = 1
            let bands = 4
            for (let b = 0; b <= bands; b++) {
                let y = Math.round(pad.top + plotH - plotH * b / bands) + 0.5
                ctx.strokeStyle = root.gridColor
                ctx.setLineDash(b === 0 ? [] : [3, 4])
                ctx.beginPath()
                ctx.moveTo(pad.left, y)
                ctx.lineTo(width - pad.right, y)
                ctx.stroke()
                ctx.fillStyle = root.labelColor
                ctx.textAlign = "right"
                ctx.fillText(App.NumberUtils.compactNumber(maxVal * b / bands), pad.left - 10, y + 4)
            }
            ctx.setLineDash([])

            if (points.length === 0) return

            let coords = []
            for (let i = 0; i < points.length; i++) {
                coords.push({ x: root.xFor(i), y: root.yFor(points[i].amount, maxVal) })
            }

            function tracePath() {
                ctx.moveTo(coords[0].x, coords[0].y)
                for (let i = 1; i < coords.length; i++) {
                    let prev = coords[i - 1]
                    let cur = coords[i]
                    let midX = (prev.x + cur.x) / 2
                    ctx.bezierCurveTo(midX, prev.y, midX, cur.y, cur.x, cur.y)
                }
            }

            // Gradient area
            let baseY = pad.top + plotH
            ctx.beginPath()
            tracePath()
            ctx.lineTo(coords[coords.length - 1].x, baseY)
            ctx.lineTo(coords[0].x, baseY)
            ctx.closePath()
            let fill = ctx.createLinearGradient(0, pad.top, 0, baseY)
            fill.addColorStop(0, App.Theme.alpha(root.lineColor, 0.38))
            fill.addColorStop(1, App.Theme.alpha(root.lineColor, 0.0))
            ctx.fillStyle = fill
            ctx.fill()

            // Line
            ctx.beginPath()
            tracePath()
            let stroke = ctx.createLinearGradient(pad.left, 0, width - pad.right, 0)
            stroke.addColorStop(0, root.lineColor)
            stroke.addColorStop(1, root.lineColorEnd)
            ctx.strokeStyle = stroke
            ctx.lineWidth = 3
            ctx.lineJoin = "round"
            ctx.lineCap = "round"
            ctx.stroke()

            // Hover crosshair + point
            if (root.hoverIndex >= 0 && root.hoverIndex < coords.length) {
                let hp = coords[root.hoverIndex]
                ctx.strokeStyle = App.Theme.alpha(root.lineColor, 0.5)
                ctx.setLineDash([4, 4])
                ctx.beginPath()
                ctx.moveTo(hp.x, pad.top)
                ctx.lineTo(hp.x, baseY)
                ctx.stroke()
                ctx.setLineDash([])
                ctx.fillStyle = App.Theme.alpha(root.lineColor, 0.25)
                ctx.beginPath()
                ctx.arc(hp.x, hp.y, 10, 0, Math.PI * 2)
                ctx.fill()
                ctx.fillStyle = root.lineColor
                ctx.beginPath()
                ctx.arc(hp.x, hp.y, 5, 0, Math.PI * 2)
                ctx.fill()
                ctx.fillStyle = "#ffffff"
                ctx.beginPath()
                ctx.arc(hp.x, hp.y, 2, 0, Math.PI * 2)
                ctx.fill()
            }

            // X labels (Jalali): first, a few in between, last
            ctx.fillStyle = root.labelColor
            ctx.textAlign = "center"
            let step = Math.max(1, Math.ceil(points.length / 7))
            for (let i = 0; i < points.length; i += step) {
                ctx.fillText(App.NumberUtils.isoToJalaliShort(points[i].date), coords[i].x, height - 6)
            }
        }
    }

    MouseArea {
        id: hoverArea
        anchors.fill: parent
        hoverEnabled: true
        onPositionChanged: (mouse) => {
            let points = root.chartData || []
            if (points.length === 0) {
                root.hoverIndex = -1
                return
            }
            let best = 0
            let bestDist = 1e9
            for (let i = 0; i < points.length; i++) {
                let d = Math.abs(root.xFor(i) - mouse.x)
                if (d < bestDist) {
                    bestDist = d
                    best = i
                }
            }
            root.hoverIndex = best
        }
        onExited: root.hoverIndex = -1
    }

    // Tooltip
    Rectangle {
        id: tip
        LayoutMirroring.enabled: false
        visible: root.hoverIndex >= 0 && root.hoverIndex < (root.chartData || []).length
        readonly property var point: visible ? root.chartData[root.hoverIndex] : null
        width: tipColumn.implicitWidth + 24
        height: tipColumn.implicitHeight + 16
        radius: 10
        color: App.Theme.panelRaised
        border.color: App.Theme.borderStrong
        x: {
            if (!visible) return 0
            let px = root.xFor(root.hoverIndex)
            let candidate = px + 14
            return candidate + width > root.width ? px - width - 14 : candidate
        }
        y: root.pad.top + 4

        Column {
            id: tipColumn
            anchors.centerIn: parent
            spacing: 2
            Text {
                anchors.right: parent.right
                text: tip.point ? App.NumberUtils.isoToJalali(tip.point.date) : ""
                color: App.Theme.textMuted
                font.pixelSize: 11
            }
            Text {
                anchors.right: parent.right
                text: tip.point ? App.NumberUtils.formatNumber(tip.point.amount) + " تومان" : ""
                color: App.Theme.textMain
                font.pixelSize: 13
                font.weight: Font.Bold
            }
            Text {
                anchors.right: parent.right
                text: tip.point ? (tip.point.quantity || 0) + " قلم فروخته شد" : ""
                color: App.Theme.textMuted
                font.pixelSize: 11
            }
        }
    }

    onChartDataChanged: revealAnimation.restart()
    onRevealChanged: canvas.requestPaint()
    onHoverIndexChanged: canvas.requestPaint()
    onWidthChanged: canvas.requestPaint()
    onHeightChanged: canvas.requestPaint()

    Connections {
        target: App.Theme
        function onDarkChanged() { canvas.requestPaint() }
    }

    EmptyState {
        anchors.centerIn: parent
        visible: (root.chartData || []).length === 0
        iconGlyph: App.Icons.showChart
        title: "داده‌ای برای نمایش وجود ندارد"
    }
}
