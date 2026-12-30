import QtQuick
import qs.Common

Rectangle {
    id: group

    required property var options
    required property var value
    signal chosen(var option)

    width: parent.width
    height: 36
    radius: 8
    color: Theme.surface

    Row {
        anchors.centerIn: parent
        spacing: 2
        Repeater {
            id: segments
            model: group.options
            Rectangle {
                id: segment
                required property var modelData
                required property int index
                readonly property bool selected: group.value === modelData.value
                readonly property string hint: "h/l focus   Enter select"
                width: (group.width - 6 - 2 * (group.options.length - 1)) / group.options.length
                height: 30
                radius: 6
                color: selected ? Theme.success : activeFocus ? Theme.highlight : "transparent"
                border.width: activeFocus ? 2 : 0
                border.color: Theme.foreground
                activeFocusOnTab: true
                Accessible.role: Accessible.RadioButton
                Accessible.name: modelData.label
                Accessible.checked: selected
                Accessible.onPressAction: group.chosen(modelData.value)
                Keys.onPressed: event => {
                    const delta = [Qt.Key_H, Qt.Key_Left].includes(event.key) ? -1 : [Qt.Key_L, Qt.Key_Right].includes(event.key) ? 1 : 0;
                    if (delta)
                        segments.itemAt((index + delta + segments.count) % segments.count).forceActiveFocus();
                    else if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key))
                        group.chosen(modelData.value);
                    else
                        return;
                    event.accepted = true;
                }
                Text {
                    anchors.centerIn: parent
                    text: (segment.selected ? "✓ " : "") + segment.modelData.label
                    color: segment.selected ? Theme.background : Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        segment.forceActiveFocus();
                        group.chosen(segment.modelData.value);
                    }
                }
            }
        }
    }
}
