import QtQuick
import qs.Common

// Glyph + horizontal slider. Emits moved(value) while dragging.
Item {
    id: root

    property string displayValue: Math.round(value * 100) + "%"
    property string hint: "h/l adjust"
    property string glyph: ""
    property real value: 0 // 0..1
    property color fillColor: Theme.accent

    signal moved(real value)

    implicitHeight: 26
    activeFocusOnTab: true
    Accessible.role: Accessible.Slider
    Accessible.name: glyph + " " + displayValue
    Keys.onPressed: event => {
        if (event.key === Qt.Key_H || event.key === Qt.Key_Left)
            moved(Math.max(0, value - 0.05));
        else if (event.key === Qt.Key_L || event.key === Qt.Key_Right)
            moved(Math.min(1, value + 0.05));
        else
            return;
        event.accepted = true;
    }

    ActionIcon {
        id: icon
        name: root.glyph
        color: Theme.foreground
        x: 10
        size: 16
        anchors.verticalCenter: parent.verticalCenter
    }

    Text {
        id: readout
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        text: root.displayValue
        font.family: Theme.fontFamily
        font.pixelSize: 12
        color: root.activeFocus ? Theme.success : Theme.foreground
    }

    Rectangle {
        id: track
        anchors {
            left: icon.right
            leftMargin: 10
            right: readout.left
            rightMargin: 12
            verticalCenter: parent.verticalCenter
        }
        height: 5
        radius: 4
        color: root.activeFocus ? Theme.foreground : Theme.highlight

        Rectangle {
            anchors {
                left: parent.left
                top: parent.top
                bottom: parent.bottom
            }
            width: parent.width * Math.max(0, Math.min(1, root.value))
            radius: parent.radius
            color: root.fillColor
        }

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            x: parent.width * Math.max(0, Math.min(1, root.value)) - width / 2
            width: 11
            height: width
            radius: width / 2
            color: root.activeFocus ? Theme.success : Theme.foreground
        }

        MouseArea {
            anchors.fill: parent
            anchors.margins: -6

            function update(mouse) {
                const v = Math.max(0, Math.min(1, (mouse.x - 6) / track.width));
                root.moved(v);
            }

            onPressed: mouse => update(mouse)
            onPositionChanged: mouse => {
                if (pressed)
                    update(mouse);
            }
        }
    }
}
