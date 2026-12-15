import QtQuick
import qs.Common

Rectangle {
    id: miniButton

    property string glyph: ""
    property string text: ""
    property bool active: false
    property int glyphSize: 12
    property int textSize: 10
    signal clicked

    width: 100
    height: 30
    radius: 8
    color: active ? Theme.accent : Theme.surface

    Row {
        anchors.centerIn: parent
        spacing: 5

        Text {
            text: miniButton.glyph
            color: miniButton.active ? Theme.background : Theme.foreground
            font.pixelSize: miniButton.glyphSize
            font.family: Theme.fontFamily
        }

        Text {
            text: miniButton.text
            color: miniButton.active ? Theme.background : Theme.foreground
            font.pixelSize: miniButton.textSize
            font.family: Theme.fontFamily
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: miniButton.clicked()
    }
}
