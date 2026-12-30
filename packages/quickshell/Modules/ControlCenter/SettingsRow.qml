import QtQuick
import qs.Common
import qs.Widgets

Rectangle {
    id: row

    required property string label
    property string glyph: ""
    property string detail: ""
    property string hint: "Enter activate"
    property bool selected: false
    property bool toggle: false
    property bool heading: false
    property real extraHeight: 0
    property bool destructive: false
    signal activated()

    width: parent.width
    height: 34 + extraHeight
    radius: 3
    color: activeFocus ? Theme.highlight : mouse.containsMouse ? Theme.surface : "transparent"

    Rectangle {
        visible: row.activeFocus
        width: 3
        height: 23
        y: 6
        radius: 1
        color: Theme.primary
    }
    activeFocusOnTab: true
    Accessible.role: toggle ? Accessible.CheckBox : heading ? Accessible.StaticText : Accessible.Button
    Accessible.name: label + " " + detail
    Accessible.checkable: toggle
    Accessible.checked: selected
    Accessible.onPressAction: activated()
    Keys.onReturnPressed: event => { if (!event.isAutoRepeat) activated(); }
    Keys.onEnterPressed: event => { if (!event.isAutoRepeat) activated(); }
    Keys.onSpacePressed: event => { if (!event.isAutoRepeat) activated(); }

    ActionIcon {
        id: icon
        anchors.left: parent.left
        anchors.leftMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -row.extraHeight / 2
        name: row.glyph
        size: row.heading ? 21 : 16
        color: row.destructive ? Theme.warning : row.selected && !row.toggle ? Theme.success : Theme.foreground
    }

    Text {
        anchors.left: icon.right
        anchors.leftMargin: row.glyph ? 9 : 0
        anchors.right: status.left
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -row.extraHeight / 2
        text: row.label
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: row.destructive ? Theme.warning : row.enabled || row.heading ? Theme.foreground : Theme.muted
        font.family: Theme.fontFamily
        font.pixelSize: row.heading ? 17 : 13
        font.bold: row.heading
    }

    Text {
        id: status
        anchors.right: parent.right
        anchors.rightMargin: row.toggle && row.enabled ? 56 : 12
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -row.extraHeight / 2
        width: Math.min(implicitWidth, row.width * 0.56)
        text: row.detail
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: row.destructive ? Theme.warning : row.selected && !row.toggle ? Theme.success : Theme.muted
        font.family: Theme.fontFamily
        font.pixelSize: 12
    }

    Rectangle {
        visible: row.toggle && row.enabled
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        width: 32
        height: 18
        radius: 9
        color: row.selected ? Theme.success : Theme.highlight
        border.color: row.selected ? Theme.success : Theme.muted

        Rectangle {
            x: row.selected ? 16 : 2
            y: 2
            width: 14
            height: 14
            radius: 7
            color: row.selected ? Theme.background : Theme.foreground
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        onClicked: {
            row.forceActiveFocus(Qt.MouseFocusReason);
            row.activated();
        }
    }
}
