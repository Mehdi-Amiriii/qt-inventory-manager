import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../" as App

// Text input with a floating label: the hint sits inside the field while it
// is empty and glides up onto the border once the field has focus or text,
// so filled-in forms (e.g. edit dialogs) still show what each value is.
TextField {
    id: field
    property string hintText: ""
    property string iconGlyph: ""
    property bool floatingLabel: true
    // Colour behind the floated label (should match the surface the field is on).
    property color labelBackground: App.Theme.panelBg

    readonly property bool floated: field.floatingLabel && (field.activeFocus || field.text.length > 0)
    readonly property int iconSpace: field.iconGlyph !== "" ? 40 : 14

    Layout.fillWidth: true
    Layout.minimumWidth: 100
    Layout.preferredHeight: 46
    Layout.topMargin: field.floatingLabel ? 4 : 0
    placeholderText: ""
    color: App.Theme.textMain
    selectionColor: App.Theme.alpha(App.Theme.primary, 0.45)
    selectedTextColor: App.Theme.textMain
    font.pixelSize: 14
    verticalAlignment: TextInput.AlignVCenter
    // The field lays itself out explicitly right-to-left (icon and label on
    // the right, text right-aligned), so it opts out of inherited mirroring
    // to keep those anchors literal.
    LayoutMirroring.enabled: false
    LayoutMirroring.childrenInherit: true
    horizontalAlignment: TextInput.AlignRight
    rightPadding: field.iconSpace
    leftPadding: 14

    background: Rectangle {
        color: field.activeFocus ? App.Theme.panelRaised : App.Theme.inputBg
        radius: App.Theme.radiusMedium
        border.color: field.activeFocus ? App.Theme.primary
                      : (hoverArea.hovered ? App.Theme.borderStrong : App.Theme.border)
        border.width: field.activeFocus ? 2 : 1
        Behavior on border.color { ColorAnimation { duration: App.Theme.animFast } }
        Behavior on color { ColorAnimation { duration: App.Theme.animFast } }

        // Focus glow ring
        Rectangle {
            anchors.fill: parent
            anchors.margins: -4
            radius: parent.radius + 4
            color: "transparent"
            border.width: 4
            border.color: App.Theme.alpha(App.Theme.primary, 0.16)
            opacity: field.activeFocus ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: App.Theme.animNormal } }
        }
    }

    HoverHandler { id: hoverArea }

    Icon {
        visible: field.iconGlyph !== ""
        glyph: field.iconGlyph
        size: 20
        color: field.activeFocus ? App.Theme.primary : App.Theme.textMuted
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        LayoutMirroring.enabled: false
        Behavior on color { ColorAnimation { duration: App.Theme.animFast } }
    }

    // Hint / floating label
    Rectangle {
        id: labelPatch
        LayoutMirroring.enabled: false
        visible: field.hintText !== "" && (field.floatingLabel || field.text.length === 0)
        color: field.floated ? field.labelBackground : "transparent"
        radius: 4
        height: hintLabel.implicitHeight
        width: hintLabel.implicitWidth + (field.floated ? 10 : 0)
        anchors.right: parent.right
        anchors.rightMargin: field.floated ? 12 : field.iconSpace
        y: field.floated ? -height / 2 : (field.height - height) / 2

        Behavior on y { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
        Behavior on anchors.rightMargin { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }

        Text {
            id: hintLabel
            anchors.centerIn: parent
            text: field.hintText
            color: field.activeFocus ? App.Theme.primary : App.Theme.textMuted
            font.pixelSize: field.floated ? 11 : 14
            font.family: field.font.family
            elide: Text.ElideLeft
            Behavior on font.pixelSize { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
        }
    }
}
