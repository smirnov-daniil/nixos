import QtQuick
import qs.Common

Item {
    id: root

    required property string name
    property int size: 16
    property bool bold: false
    property color color: Theme.foreground
    readonly property string path: Theme.palette.actionIcons[name] || ""
    implicitWidth: name ? size : 0
    implicitHeight: size

    Image {
        anchors.fill: parent
        smooth: root.size % 12 !== 0
        sourceSize: Qt.size(width * Screen.devicePixelRatio, height * Screen.devicePixelRatio)
        source: root.path ? "data:image/svg+xml," + encodeURIComponent(
            '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 12 12" shape-rendering="crispEdges">'
            + '<path fill="' + root.color + '" fill-rule="evenodd" d="' + root.path + '"/></svg>') : ""
    }

    Text {
        visible: !root.path
        anchors.centerIn: parent
        text: visible ? root.name : ""
        color: root.color
        font.bold: root.bold
        font.pixelSize: root.size
        font.family: Theme.fontFamily
    }
}
