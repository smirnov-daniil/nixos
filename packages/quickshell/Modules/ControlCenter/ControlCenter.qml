import QtQuick
import Quickshell.Bluetooth
import qs.Common
import qs.Services
import qs.Widgets

// Wifi / bluetooth / audio / system in one panel next to the bar, split into
// tabs. The bar's QuickSettings flyout opens it straight on a tab; the strip
// along the top switches between them once it is open.
PopupPanel {
    id: root

    // Fixed: every tab is the same size, so nothing shifts when switching.
    panelHeight: 680
    panelWidth: 360

    // PopupPanel insets its content by 14px a side; grid cells divide what is
    // left so tiles line up across tabs.
    readonly property int contentWidth: panelWidth - 28
    readonly property int halfWidth: (contentWidth - 8) / 2
    readonly property int thirdWidth: (contentWidth - 12) / 3
    readonly property int quarterWidth: (contentWidth - 18) / 4
    exclusiveKeyboard: true

    // "network" | "bluetooth" | "audio" | "system"
    property string tab: "network"

    property bool routing: false

    function openTab(name) {
        tab = name === "browsec" ? "network" : name;
        routing = name === "browsec";
        if (routing)
            networkTab.clearPrompt();
        shown = true;
    }

    Binding {
        target: Browsec
        property: "watching"
        value: root.shown && root.tab === "network"
    }

    readonly property var adapter: Bluetooth.defaultAdapter

    // Scanning is per-tab: no bluetooth discovery while the audio tab is up.
    function syncScans() {
        if (shown && tab === "network") {
            Network.refresh();
            Network.scan();
        }
        if (adapter && adapter.enabled)
            adapter.discovering = shown && tab === "bluetooth";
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
        if (shown)
            systemTab.refreshBrightness();
        else {
            routing = false;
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
        required property string label

        readonly property bool current: root.tab === tabName

        width: root.quarterWidth
        height: 34

        Rectangle {
            anchors.fill: parent
            radius: 8
            color: pill.current
                ? Theme.surface
                : (pillArea.containsMouse ? Theme.highlight : "transparent")
        }

        // The strip sits at the bottom of the panel, so the marker goes on the
        // top edge, pointing at the content the tab belongs to.
        Rectangle {
            visible: pill.current
            width: parent.width - 18
            height: 2
            radius: 1
            color: Theme.primary
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
        }

        Row {
            anchors.centerIn: parent
            spacing: 5

            Text {
                text: pill.glyph
                color: pill.current ? Theme.primary : Theme.muted
                font.pixelSize: 13
                font.family: Theme.fontFamily
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                text: pill.label
                color: pill.current ? Theme.primary : Theme.muted
                font.pixelSize: 10
                font.family: Theme.fontFamily
                font.bold: pill.current
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        MouseArea {
            id: pillArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.openTab(pill.tabName)
        }
    }

    Row {
        id: tabs

        anchors {
            bottom: parent.bottom
            left: parent.left
            right: parent.right
        }
        spacing: 6

        TabPill {
            glyph: Network.statusIcon
            tabName: "network"
            label: "Net"
        }

        TabPill {
            glyph: root.adapter?.enabled ? "󰂯" : "󰂲"
            tabName: "bluetooth"
            label: "BT"
        }

        TabPill {
            glyph: audioTab.sink?.audio.muted ? "󰖁" : "󰕾"
            tabName: "audio"
            label: "Audio"
        }

        TabPill {
            glyph: "󱐋"
            tabName: "system"
            label: "System"
        }
    }

    BrowsecPanel {
        anchors.fill: flick
        visible: root.shown && root.routing
        onBack: root.openTab("network")
    }

    Flickable {
        id: flick
        visible: !root.routing

        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            bottom: tabs.top
            bottomMargin: 10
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
                visible: root.tab === "network"
                onOpenRouting: root.openTab("browsec")
                halfWidth: root.halfWidth
                adapter: root.adapter
            }

            // -------------------------------------------------------- bluetooth

            BluetoothTab {
                visible: root.tab === "bluetooth"
                halfWidth: root.halfWidth
                adapter: root.adapter
                onAdapterToggled: root.syncScans()
            }

            // ------------------------------------------------------------ audio

            AudioTab {
                id: audioTab
                visible: root.tab === "audio"
                halfWidth: root.halfWidth
            }

            // ----------------------------------------------------------- system

            SystemTab {
                id: systemTab
                visible: root.tab === "system"
                halfWidth: root.halfWidth
                thirdWidth: root.thirdWidth
            }

            Item {
                width: 1
                height: 2
            }
        }
    }
}
