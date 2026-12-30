import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs.Common
import qs.Services
import qs.Widgets

// App launcher over DesktopEntries: type to filter, Enter to launch.
PopupPanel {
    id: root

    alignment: "center"
    panelWidth: 520
    panelHeight: 440
    exclusiveKeyboard: true

    property string query: ""
    property int selectedIndex: 0

    required property var actions

    readonly property var aliases: ({
        Windows: "окна", Clipboard: "буфер", Calendar: "календарь",
        Network: "сеть", Bluetooth: "блютуз", Audio: "звук громкость микрофон",
        System: "система", Session: "сеанс", Notifications: "уведомления",
        "Toggle Do Not Disturb": "не беспокоить", "Keep awake for 30 minutes": "не спать",
        "Resume idle lock": "возобновить блокировку"
    })

    readonly property var entries: {
        if (!shown)
            return [];
        const prefix = query.charAt(0);
        const needle = query.slice(1).trim().toLowerCase();
        if (prefix === ">")
            return actions.filter(a => (a[0].toLowerCase() + " " + (aliases[a[0]] || "")).includes(needle))
                .map(a => ({name: a[0], genericName: "Action", actionIcon: a[1], run: a[2]}));
        if (prefix === "@")
            return Compositor.windows.filter(w => [w.title, w.app_id].join(" ").toLowerCase().includes(needle))
                .map(w => ({name: w.title || w.app_id || "Window", genericName: w.app_id || "",
                    appId: w.app_id, run: () => Compositor.focusWindow(w)}));
        if (prefix === "#")
            return [...SystemTray.items.values].filter(t => (t.title || t.id || "").toLowerCase().includes(needle))
                .map(t => ({name: t.title || t.id || "Tray", genericName: "Tray", tray: t, trayIcon: t.icon,
                    run: () => t?.activate()}));
        const all = [...DesktopEntries.applications.values]
            .filter(entry => !entry.noDisplay && entry.name !== "");
        const q = query.toLowerCase().trim();
        if (q === "")
            return all.sort((a, b) => a.name.localeCompare(b.name));
        return all
            .map(entry => ({entry, score: root.score(entry, q)}))
            .filter(item => item.score > 0)
            .sort((a, b) => b.score - a.score || a.entry.name.localeCompare(b.entry.name))
            .map(item => item.entry);
    }

    onEntriesChanged: selectedIndex = Math.min(selectedIndex, Math.max(0, entries.length - 1))

    function score(entry, q) {
        const name = entry.name.toLowerCase();
        if (name.startsWith(q))
            return 100;
        if (name.split(/\s+/).some(word => word.startsWith(q)))
            return 80;
        if (name.includes(q))
            return 60;
        const haystack = (entry.genericName + " " + entry.keywords.join(" ")).toLowerCase();
        if (haystack.includes(q))
            return 30;
        return 0;
    }

    QsMenuAnchor {
        id: trayMenu
        anchor.item: input
        anchor.edges: Edges.Bottom
    }

    function launch(entry) {
        if (!entry)
            return;
        if (entry.tray?.onlyMenu && entry.tray.hasMenu) {
            trayMenu.menu = entry.tray.menu;
            trayMenu.open();
            return;
        }
        root.close();
        // Launch after the keyboard-grabbing surface is gone, so the new
        // window gets focus.
        Qt.callLater(() => {
            if (entry.run)
                entry.run();
            else if (entry.runInTerminal)
                Quickshell.execDetached({
                    command: SystemActions.actions.terminalCommand.concat([...entry.command]),
                    workingDirectory: entry.workingDirectory
                });
            else
                entry.execute();
        });
    }

    function move(delta) {
        const count = entries.length;
        if (count === 0)
            return;
        selectedIndex = ((selectedIndex + delta) % count + count) % count;
        list.positionViewAtIndex(selectedIndex, ListView.Contain);
    }

    onShownChanged: {
        input.text = ""; // syncs query via onTextChanged
        selectedIndex = 0;
        if (shown)
            // The window isn't mapped yet when shown flips; grab focus after
            // the surface exists or the compositor drops the request.
            Qt.callLater(() => input.start());
    }

    Column {
        anchors.fill: parent
        spacing: 10

        Rectangle {
            width: parent.width
            height: 36
            radius: 8
            color: Theme.surface

            Text {
                visible: root.query === ""
                text: "Search…"
                color: Theme.muted
                font.pixelSize: 14
                font.family: Theme.fontFamily
                anchors {
                    left: parent.left
                    leftMargin: 12
                    verticalCenter: parent.verticalCenter
                }
            }

            SearchInput {
                id: input

                anchors {
                    fill: parent
                    leftMargin: 12
                    rightMargin: 12
                }
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.foreground
                font.pixelSize: 14
                font.family: Theme.fontFamily
                clip: true
                focus: root.shown

                onTextChanged: {
                    root.query = text;
                    root.selectedIndex = 0;
                }

                Keys.onUpPressed: root.move(-1)
                Keys.onDownPressed: root.move(1)
                Keys.onTabPressed: root.move(1)
                Keys.onBacktabPressed: root.move(-1)
                Keys.onReturnPressed: root.launch(root.entries[root.selectedIndex])
                Keys.onEnterPressed: root.launch(root.entries[root.selectedIndex])
                onDismissed: root.close()
                onNavigate: delta => root.move(delta)
            }
        }

        Row {
            height: 18
            spacing: 18
            Repeater {
                model: ["Apps", "@ Windows", "> Actions", "# Tray"]
                Text {
                    required property int index
                    required property string modelData
                    readonly property bool current: index === "@>#".split("").indexOf(root.query.charAt(0)) + 1
                    text: modelData
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.bold: current
                    color: current ? Theme.success : Theme.muted
                }
            }
        }

        ListView {
            id: list

            width: parent.width
            height: parent.height - 74
            clip: true
            model: root.entries
            currentIndex: root.selectedIndex

            delegate: Rectangle {
                id: row

                required property var modelData
                required property int index

                width: list.width
                height: 40
                radius: 8
                color: index === root.selectedIndex ? Theme.highlight : "transparent"

                Row {
                    anchors {
                        fill: parent
                        leftMargin: 10
                        rightMargin: 10
                    }
                    spacing: 10

                    ActionIcon {
                        visible: !!row.modelData.actionIcon
                        name: row.modelData.actionIcon || ""
                        size: 24
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    AppIcon {
                        visible: !row.modelData.actionIcon
                        width: 24
                        height: 24
                        anchors.verticalCenter: parent.verticalCenter
                        appId: row.modelData.appId || ""
                        iconName: row.modelData.icon || ""
                        imageUrl: row.modelData.trayIcon || ""
                    }

                    Column {
                        width: parent.width - 34
                        anchors.verticalCenter: parent.verticalCenter

                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                            text: row.modelData.name
                            color: Theme.foreground
                            font.pixelSize: 13
                            font.family: Theme.fontFamily
                        }

                        Text {
                            visible: text !== ""
                            width: parent.width
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                            text: row.modelData.genericName
                            color: Theme.muted
                            font.pixelSize: 10
                            font.family: Theme.fontFamily
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onPositionChanged: root.selectedIndex = row.index
                    onClicked: root.launch(row.modelData)
                }
            }
        }
    }
}
