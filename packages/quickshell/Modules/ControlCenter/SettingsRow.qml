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
    property real extraHeight: 0
    property bool destructive: false
    signal activated()

    width: parent.width
    height: 34 + extraHeight
    radius: 7
    color: activeFocus || mouse.containsMouse ? Theme.highlight : Theme.surface
    border.width: activeFocus ? 1 : 0
    border.color: Theme.foreground
    activeFocusOnTab: true
    Accessible.role: toggle ? Accessible.CheckBox : Accessible.Button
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
        size: 16
        color: row.destructive ? Theme.warning : row.selected ? Theme.success : Theme.foreground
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
        color: row.destructive ? Theme.warning : row.enabled ? Theme.foreground : Theme.muted
        font.family: Theme.fontFamily
        font.pixelSize: 13
    }

    Text {
        id: status
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -row.extraHeight / 2
        width: Math.min(implicitWidth, row.width * 0.56)
        text: row.detail
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: row.destructive ? Theme.warning : row.selected ? Theme.success : Theme.muted
        font.family: Theme.fontFamily
        font.pixelSize: 12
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
