import QtQuick
import "../" as App

// A single glyph from the bundled Material Icons Round font.
// Usage: Comp.Icon { glyph: App.Icons.search; size: 20; color: ... }
Text {
    id: icon
    property string glyph: ""
    property int size: 20

    text: icon.glyph
    font.family: App.Theme.iconFamily
    font.pixelSize: icon.size
    color: App.Theme.textMain
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    renderType: Text.QtRendering
}
