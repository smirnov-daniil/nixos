pragma ComponentBehavior: Bound
import QtQuick
import qs.Common

Item {
    id: root

    required property var rows
    property string placeholder: ""
    property string emptyText: "No matches"
    property bool selectable: true
    property string selected: ""
    signal picked(var row)

    function reset() {
        if (!visible)
            return;
        filter.text = "";
        list.positionViewAtBeginning();
        if (filter.visible)
            filter.edit();
        else
            list.forceActiveFocus();
    }

    function choose(index) {
        if (selectable && index >= 0 && index < list.count)
            picked(list.model[index]);
    }

    BrowsecField {
        id: filter
        width: parent.width
        visible: !!root.placeholder
        placeholder: root.placeholder
        onAccepted: root.choose(list.currentIndex)
        onMove: delta => {
            if (list.count)
                list.currentIndex = (list.currentIndex + delta + list.count) % list.count;
        }
    }

    ListView {
        id: list
        anchors.fill: parent
        anchors.topMargin: filter.visible ? filter.height + 8 : 0
        clip: true
        spacing: 5
        boundsBehavior: Flickable.StopAtBounds
        activeFocusOnTab: true
        keyNavigationEnabled: true
        readonly property string hint: root.selectable ? "j/k rows   Enter select   Esc back" : "j/k rows   Esc back"
        Keys.onPressed: event => {
            if (event.key === Qt.Key_J && currentIndex < count - 1)
                incrementCurrentIndex();
            else if (event.key === Qt.Key_K && currentIndex > 0)
                decrementCurrentIndex();
            else
                return;
            event.accepted = true;
        }
        Keys.onReturnPressed: root.choose(currentIndex)
        Keys.onEnterPressed: root.choose(currentIndex)
        model: {
            const q = filter.text.trim().toLowerCase();
            return q ? root.rows.filter(row => (row.text + " " + row.detail).toLowerCase().includes(q)) : root.rows;
        }

        delegate: BrowsecButton {
            required property int index
            required property var modelData
            width: list.width - (list.contentHeight > list.height ? 8 : 0)
            text: modelData.text
            detail: modelData.detail || ""
            active: !!root.selected && root.selected === modelData.value
            activeFocusOnTab: false
            interactive: root.selectable
            highlighted: root.selectable && ListView.isCurrentItem && (list.activeFocus || filter.editing)
            onClicked: root.choose(index)
        }
    }

    Text {
        anchors.centerIn: list
        width: list.width - 16
        visible: !list.count
        text: root.emptyText
        textFormat: Text.PlainText
        horizontalAlignment: Text.AlignHCenter
        font.family: Theme.fontFamily
        font.pixelSize: 11
        color: Theme.base04
        wrapMode: Text.Wrap
        maximumLineCount: 4
        elide: Text.ElideRight
    }

    Rectangle {
        visible: list.contentHeight > list.height
        anchors.right: parent.right
        y: list.y + list.visibleArea.yPosition * list.height
        width: 3
        height: list.visibleArea.heightRatio * list.height
        radius: 2
        color: Theme.primary
    }
}
