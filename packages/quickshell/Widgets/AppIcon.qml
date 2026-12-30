import QtQuick
import Quickshell
import qs.Services

Image {
    id: root

    property string imageUrl: ""
    property string appId: ""
    property string iconName: ""
    property string fallback: "application-x-executable"
    readonly property string name: iconName || AppIcons.lookup(appId)
    readonly property string fallbackUrl: Quickshell.iconPath(fallback)

    source: imageUrl || AppIcons.iconUrl(name)
        || (iconName && appId && AppIcons.iconUrl(AppIcons.lookup(appId)))
        || fallbackUrl
    sourceSize: Qt.size(width * Screen.devicePixelRatio, height * Screen.devicePixelRatio)
    fillMode: Image.PreserveAspectFit
    asynchronous: true
    Image {
        anchors.fill: parent
        sourceSize: root.sourceSize
        source: root.status === Image.Error ? root.fallbackUrl : ""
    }
}
