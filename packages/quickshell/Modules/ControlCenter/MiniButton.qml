import QtQuick
import qs.Common
import qs.Widgets

Rectangle {
    id: miniButton

    property string glyph: ""
    property string text: ""
    property bool active: false
    property int glyphSize: 12
    property int textSize: 10
    signal clicked
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: text || glyph
    Accessible.onPressAction: miniButton.clicked()
    border.width: activeFocus ? 2 : 0
    border.color: Theme.foreground
    Keys.onSpacePressed: miniButton.clicked()
    Keys.onReturnPressed: miniButton.clicked()
    Keys.onEnterPressed: miniButton.clicked()

    width: 100
    height: 30
    radius: 8
    color: active ? Theme.success : Theme.surface

    Row {
        anchors.centerIn: parent
        spacing: 5

        ActionIcon {
            name: miniButton.glyph
            color: miniButton.active ? Theme.background : Theme.foreground
            size: miniButton.glyphSize
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            text: miniButton.text
            color: miniButton.active ? Theme.background : Theme.foreground
            anchors.verticalCenter: parent.verticalCenter
            font.pixelSize: miniButton.textSize
            font.family: Theme.fontFamily
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: miniButton.clicked()
    }
}
