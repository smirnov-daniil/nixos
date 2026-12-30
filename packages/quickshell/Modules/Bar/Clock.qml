import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Common
import qs.Widgets

// Stacked HH / mm, with the date on hover. Click opens the calendar.
Item {
    id: root

    signal clicked

    Layout.fillWidth: true
    implicitHeight: column.implicitHeight

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Column {
        id: column
        width: parent.width
        spacing: 0

        Text {
            text: Qt.formatDateTime(clock.date, "HH")
            color: Theme.foreground
            font.pixelSize: 13
            font.family: Theme.fontFamily
            font.bold: true
            anchors.horizontalCenter: parent.horizontalCenter
        }

        Text {
            text: Qt.formatDateTime(clock.date, "mm")
            color: Theme.foreground
            font.pixelSize: 13
            font.family: Theme.fontFamily
            anchors.horizontalCenter: parent.horizontalCenter
        }
    }

    BarFlyout {
        anchorItem: root
        anchorHovered: mouse.containsMouse
        Row {
            spacing: 6
            // Separates the time from the date, which otherwise read as one number.
            Rectangle {
                width: 12
                height: 1
                color: Theme.highlight
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                text: Qt.formatDateTime(clock.date, "dd")
                color: Theme.foreground
                font.pixelSize: 12
                font.family: Theme.fontFamily
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                text: Qt.formatDateTime(clock.date, "MMM")
                // base04 rather than the muted base03: the month is small enough
                // that the dimmer shade was unreadable against the bar.
                color: Theme.base04
                font.pixelSize: 12
                font.family: Theme.fontFamily
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    MouseArea {
        id: mouse
        hoverEnabled: true
        anchors.fill: parent
        onClicked: root.clicked()
    }
}
