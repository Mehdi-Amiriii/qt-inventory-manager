pragma Singleton
import QtQuick

// Central design tokens. Every colour used by the UI comes from here, so
// switching `dark` re-themes the whole app live (dark / light mode).
QtObject {
    id: theme

    property bool dark: true

    // --- Typography ---
    readonly property string fontFamily: "Vazirmatn"
    readonly property string iconFamily: "Material Icons Round"
    readonly property int fontSmall: 12
    readonly property int fontBody: 14
    readonly property int fontTitle: 16
    readonly property int fontHeading: 22

    // --- Surfaces ---
    readonly property color bgMain: dark ? "#0a0f1d" : "#f2f4fa"
    readonly property color bgGlow: dark ? "#1a1f4a" : "#e2e6fb"
    readonly property color sidebarBg: dark ? "#0d1426" : "#ffffff"
    readonly property color panelBg: dark ? "#111a2e" : "#ffffff"
    readonly property color panelRaised: dark ? "#17213a" : "#f4f6fb"
    readonly property color panelHover: dark ? "#1c2844" : "#eceff8"
    readonly property color inputBg: dark ? "#0d1527" : "#f7f8fc"
    readonly property color border: dark ? "#1f2a45" : "#e3e7f0"
    readonly property color borderStrong: dark ? "#2c3a5e" : "#cdd5e5"
    readonly property color overlay: dark ? "#b3050812" : "#66222a40"

    // --- Brand ---
    readonly property color primary: "#6c63ff"
    readonly property color primaryHover: "#8079ff"
    readonly property color primaryPressed: "#564de0"
    readonly property color primaryEnd: "#3ea1ff"      // gradient partner
    readonly property color textOnPrimary: "#ffffff"

    // --- Text ---
    readonly property color textMain: dark ? "#e8ecf7" : "#18203a"
    readonly property color textMuted: dark ? "#8995b3" : "#626e8c"
    readonly property color textFaint: dark ? "#56627f" : "#9ba5bc"

    // --- Semantic ---
    readonly property color success: "#22c55e"
    readonly property color successHover: "#3ad374"
    readonly property color successPressed: "#16a34a"
    readonly property color danger: "#f05252"
    readonly property color dangerHover: "#f56c6c"
    readonly property color dangerPressed: "#d43d3d"
    readonly property color warning: "#f5a524"
    readonly property color warningHover: "#f8b84e"
    readonly property color warningPressed: "#d98b0e"
    readonly property color info: "#3ea1ff"
    readonly property color violet: "#a771ff"

    // --- Neutral (secondary) buttons ---
    readonly property color neutralBg: dark ? "#19233d" : "#eef1f8"
    readonly property color neutralHover: dark ? "#213052" : "#e3e8f3"
    readonly property color neutralPressed: dark ? "#141d33" : "#d7deec"

    readonly property color shadow: dark ? "#90000000" : "#33263a6b"

    // --- Shape ---
    readonly property int radiusSmall: 8
    readonly property int radiusMedium: 12
    readonly property int radiusLarge: 16
    readonly property int radiusXL: 22

    // --- Motion ---
    readonly property int animFast: 140
    readonly property int animNormal: 240
    readonly property int animSlow: 450

    function alpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, a)
    }
}
