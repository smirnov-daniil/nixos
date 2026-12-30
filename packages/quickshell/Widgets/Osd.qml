import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Services
import qs.Common

Scope {
    id: osd

    property real value: 0
    property bool active: false
    property int timeout: 1000
    property string icon: ""

    function show(name, level) {
        icon = name;
        value = Math.max(0, Math.min(1, level));
        active = true;
        hideTimer.restart();
    }

    Timer {
        id: hideTimer
        interval: osd.timeout
        onTriggered: osd.active = false
    }

    LazyLoader {
        active: osd.active

        PanelWindow {
            screen: Compositor.focusedScreen
            anchors.bottom: true
            margins.bottom: screen.height / 40
            exclusiveZone: 0

            implicitWidth: 400
            implicitHeight: 50
            color: "transparent"

            // An empty click mask prevents the window from blocking mouse events.
            mask: Region {}

            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: Theme.surface

                RowLayout {
                    anchors {
                        fill: parent
                        leftMargin: 10
                        rightMargin: 15
                    }

                    ActionIcon {
                        size: 24
                        name: osd.icon
                        color: Theme.foreground
                    }

                    Rectangle {
                        Layout.fillWidth: true

                        implicitHeight: 10
                        radius: 20
                        color: Theme.highlight

                        Rectangle {
                            anchors {
                                left: parent.left
                                top: parent.top
                                bottom: parent.bottom
                            }

                            color: Theme.success
                            width: parent.width * osd.value
                            radius: parent.radius
                        }
                    }
                }
            }
        }
    }
}
