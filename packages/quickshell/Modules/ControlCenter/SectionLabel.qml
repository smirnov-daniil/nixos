import QtQuick
import qs.Common

Text {
    id: heading
    width: parent.width
    height: 22
    leftPadding: 8
    verticalAlignment: Text.AlignVCenter
    textFormat: Text.PlainText
    elide: Text.ElideRight

    Rectangle {
        x: heading.leftPadding + heading.contentWidth + 12
        width: Math.max(0, heading.width - x - 8)
        height: 1
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.highlight
    }

    color: Theme.muted
    font.pixelSize: 12
    font.family: Theme.fontFamily
    font.bold: true
}
