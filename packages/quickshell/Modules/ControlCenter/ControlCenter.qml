import QtQuick
import Quickshell.Bluetooth
import qs.Common
import qs.Services
import qs.Widgets

// Wifi / bluetooth / audio / system in one panel next to the bar, split into
// tabs. The bar's QuickSettings flyout opens it straight on a tab; the strip
// along the bottom switches between them once it is open.
PopupPanel {
    id: root

    panelHeight: Math.min(Math.max(0, height - 16), 520)
    readonly property var focusedControl: root.contentItem.Window.window?.activeFocusItem
    readonly property var tabNames: ["network", "bluetooth", "audio", "system"]
    contentItem {
        Keys.onPressed: event => {
            if (event.modifiers !== Qt.NoModifier || root.focusedControl instanceof TextInput)
                return;
            if (event.key >= Qt.Key_1 && event.key <= Qt.Key_4) {
                root.openTab(root.tabNames[event.key - Qt.Key_1]);
                tabs.forceActiveFocus();
            } else if (event.key === Qt.Key_R && root.tab === "bluetooth" && root.adapter?.enabled) {
                bluetoothTab.toggleDiscovery();
            } else if (event.key === Qt.Key_R && root.tab === "network" && !root.routing && Network.wifiEnabled) {
                Network.scan();
            } else if (event.key === Qt.Key_J || event.key === Qt.Key_K) {
                const previous = root.lastControl[root.tab];
                delete root.lastControl[root.tab];
                const next = !root.routing && tabs.activeFocus && previous?.visible && previous.enabled
                    ? previous : root.focusedControl?.nextItemInFocusChain(event.key === Qt.Key_J);
                if (!next)
                    return;
                next.forceActiveFocus(Qt.TabFocusReason);
            } else if (!root.routing && (event.key === Qt.Key_H || event.key === Qt.Key_L)) {
                const names = root.tabNames;
                const index = (names.indexOf(root.tab) + (event.key === Qt.Key_H ? 3 : 1)) % 4;
                root.openTab(names[index]);
                tabs.forceActiveFocus();
            } else {
                return;
            }
            event.accepted = true;
        }
    }

    function insideContent(item) {
        for (let p = item; p; p = p.parent)
            if (p === content)
                return true;
        return false;
    }

    Connections {
        target: root.contentItem.Window.window
        function onActiveFocusItemChanged() {
            const item = target.activeFocusItem;
            if (!item || routing || !insideContent(item))
                return;
            const y = item.mapToItem(content, 0, 0).y;
            flick.contentY = Math.max(0, Math.min(y, Math.max(flick.contentY, y + item.height - flick.height)));
        }
    }
    panelWidth: 380

    // PopupPanel insets its content by 14px a side; grid cells divide what is
    // left so tiles line up across tabs.
    readonly property int contentWidth: panelWidth - 28
    exclusiveKeyboard: true

    // "network" | "bluetooth" | "audio" | "system"
    property string tab: "network"

    property bool routing: false

    property var offsets: ({})
    property var lastControl: ({})

    function openTab(name) {
        if (!tabNames.includes(name) && name !== "browsec")
            return;
        const changed = shown && (routing || tab !== name);
        if (changed && !routing) {
            offsets[tab] = flick.contentY;
            if (insideContent(focusedControl) && !(focusedControl instanceof TextInput))
                lastControl[tab] = focusedControl;
        }
        tab = name === "browsec" ? "network" : name;
        routing = name === "browsec";
        if (routing)
            networkTab.clearPrompt();
        shown = true;
        if (changed && !routing) {
            tabs.forceActiveFocus();
            Qt.callLater(() => {
                if (shown && !routing && tab === name)
                    flick.contentY = Math.min(offsets[name] || 0, Math.max(0, flick.contentHeight - flick.height));
            });
        }
    }

    Binding {
        target: Browsec
        property: "watching"
        value: root.shown && root.tab === "network"
    }

    readonly property var adapter: Bluetooth.defaultAdapter

    property bool startedDiscovery: false

    // Scanning is per-tab: no bluetooth discovery while the audio tab is up.
    function syncScans() {
        if (shown && !routing && tab === "network") {
            Network.refresh();
            if (Network.wifiEnabled)
                Network.scan();
        }
        if (adapter?.enabled && tab === "bluetooth" && shown) {
            if (!adapter.discovering) {
                adapter.discovering = true;
                startedDiscovery = true;
            }
        } else if (startedDiscovery) {
            if (adapter?.enabled)
                adapter.discovering = false;
            startedDiscovery = false;
        }
    }

    // A network can look known (a NetworkManager profile exists) and still have
    // no usable secret, which nmcli only discovers on the failed attempt.
    Connections {
        target: Network
        function onSecretsRequired(ssid) {
            root.openTab("network");
            networkTab.requestPassword(ssid);
        }
    }

    onShownChanged: {
        if (shown) {
            systemTab.refreshBrightness();
        } else {
            routing = false;
            lastControl = ({});
            offsets = ({});
            flick.contentY = 0;
            networkTab.clearPrompt();
        }
        syncScans();
    }

    onTabChanged: {
        networkTab.clearPrompt();
        flick.contentY = 0;
        syncScans();
    }

    // Deliberately not a chip. An active ToggleChip is a solid accent block
    // with inverted text; a selected tab is an unfilled cell marked by a bar
    // on the edge facing its content, lettered in primary rather than accent.
    // The two states must not be mistakable for each other.
    component TabPill: Item {
        id: pill

        required property string glyph
        required property string tabName
        Accessible.role: Accessible.PageTab
        Accessible.name: label
        Accessible.onPressAction: root.openTab(tabName)
        Keys.onReturnPressed: root.openTab(tabName)
        Keys.onEnterPressed: root.openTab(tabName)
        Keys.onSpacePressed: root.openTab(tabName)
        Rectangle {
            anchors.fill: parent
            z: 1
            visible: pill.current && tabs.activeFocus
            color: "transparent"
            border.color: Theme.foreground
            radius: 6
        }
        required property string label

        readonly property bool current: root.tab === tabName

        width: (root.contentWidth - 18) / 4
        height: 34

        Rectangle {
            anchors.fill: parent
            radius: 8
            color: pillArea.containsMouse ? Theme.surface : "transparent"
        }

        // The strip sits at the bottom of the panel, so the marker goes on the
        // top edge, pointing at the content the tab belongs to.
        SelectionLine {
            visible: pill.current
            color: Theme.primary
        }

        Row {
            anchors.centerIn: parent
            spacing: 5

            ActionIcon {
                name: pill.glyph
                color: pill.current ? Theme.foreground : Theme.muted
                size: 15
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                text: pill.label
                color: pill.current ? Theme.foreground : Theme.muted
                font.pixelSize: 12
                font.family: Theme.fontFamily
                font.bold: pill.current
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        MouseArea {
            id: pillArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: {
                root.openTab(pill.tabName);
                tabs.forceActiveFocus();
            }
        }
    }

    Rectangle {
        width: parent.width
        height: 1
        color: Theme.highlight
        anchors.bottom: hints.top
        anchors.bottomMargin: 7
    }

    ActionHints {
        id: hints
        x: 8
        width: parent.width - 16
        anchors.bottom: tabs.top
        item: root.focusedControl
        fallback: root.routing ? "j/k focus   Enter select   Esc back" : root.tab === "bluetooth" && root.adapter?.enabled ? "j/k move   r scan   1–4 tab" : "j/k move   h/l tab   1–4 jump"
    }

    Row {
        id: tabs
        activeFocusOnTab: true
        readonly property string hint: root.routing ? "Enter network   Esc back" : "h/l tab   j/k controls"
        Keys.onReturnPressed: root.openTab(root.tab)
        Keys.onEnterPressed: root.openTab(root.tab)
        Keys.onEscapePressed: event => {
            event.accepted = root.routing;
            if (root.routing)
                routes.goBack();
        }

        anchors {
            bottom: parent.bottom
            left: parent.left
            right: parent.right
        }
        spacing: 6

        TabPill {
            glyph: "network-wireless"
            tabName: "network"
            label: "Net"
        }

        TabPill {
            glyph: "bluetooth"
            tabName: "bluetooth"
            label: "BT"
        }

        TabPill {
            glyph: audioTab.sink?.audio.muted ? "audio-volume-muted" : "audio-volume-high"
            tabName: "audio"
            label: "Audio"
        }

        TabPill {
            glyph: "preferences-system"
            tabName: "system"
            label: "System"
        }
    }

    BrowsecPanel {
        id: routes
        anchors.fill: flick
        visible: root.shown && root.routing
        onBack: root.openTab("network")
    }

    Rectangle {
        visible: flick.visible && flick.contentHeight > flick.height
        x: flick.width + 5
        y: flick.y + flick.visibleArea.yPosition * flick.height
        width: 3
        height: flick.height * flick.visibleArea.heightRatio
        radius: 1
        color: Theme.primary
    }

    Flickable {
        id: flick
        visible: !root.routing

        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            bottom: hints.top
            bottomMargin: 16
        }
        clip: true
        contentHeight: content.implicitHeight
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: content
            width: parent.width
            spacing: 8

            // ---------------------------------------------------------- network

            NetworkTab {
                id: networkTab
                visible: root.tab === "network" && !root.routing
                onOpenRouting: root.openTab("browsec")
                adapter: root.adapter
            }

            // -------------------------------------------------------- bluetooth

            BluetoothTab {
                id: bluetoothTab
                visible: root.tab === "bluetooth"
                adapter: root.adapter
                onAdapterToggled: root.syncScans()
                onDiscoveryChanged: running => root.startedDiscovery = running
            }

            // ------------------------------------------------------------ audio

            AudioTab {
                id: audioTab
                visible: root.tab === "audio"
            }

            // ----------------------------------------------------------- system

            SystemTab {
                id: systemTab
                visible: root.tab === "system"
            }

            Item {
                width: 1
                height: 2
            }
        }
    }
}
