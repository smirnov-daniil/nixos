pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// niri state via `niri msg --json event-stream`. The stream sends full
// state (WorkspacesChanged, KeyboardLayoutsChanged, ...) on connect, so no
// one-shot queries are needed. niri drops clients that read too slowly, so
// the process auto-restarts and every reconnect is a full resync.
Singleton {
    id: root

    readonly property bool umbriel: !!Quickshell.env("UMBRIEL_SOCKET")
        && (!Quickshell.env("NIRI_SOCKET") || (Quickshell.env("XDG_CURRENT_DESKTOP") || "").toLowerCase().includes("umbriel"))
    readonly property bool available: umbriel || !!Quickshell.env("NIRI_SOCKET")

    // Workspace objects as sent by niri: id, idx, name, output,
    // is_active, is_focused, is_urgent, active_window_id.
    property var workspaces: []
    property var windows: []
    property var casts: []
    property var kbLayoutNames: []
    property int kbLayoutIdx: 0
    property bool overviewOpen: false

    readonly property string kbLayout: {
        const name = kbLayoutNames[kbLayoutIdx] ?? "";
        return name.slice(0, 2).toUpperCase();
    }

    readonly property var focusedWorkspace: workspaces.find(ws => ws.is_focused) ?? null
    readonly property var focusedWindow: windows.find(window => window.is_focused) ?? null
    readonly property bool screenCasting: casts.length > 0

    readonly property var focusedScreen: {
        const output = focusedWorkspace?.output;
        const screens = Quickshell.screens;
        return screens.find(s => s.name === output) ?? screens[0] ?? null;
    }

    function focusWorkspace(ws) {
        if (umbriel) {
            Quickshell.execDetached(["umbriel", "msg", "workspace-switch", String(ws.idx), "--output", ws.output]);
        } else if (ws.name !== null && ws.name !== "") {
            // Named references are stable across outputs.
            Quickshell.execDetached(["niri", "msg", "action", "focus-workspace", ws.name]);
        } else {
            // Index references resolve against the *focused* monitor, so
            // focus this workspace's monitor first.
            Quickshell.execDetached(["sh", "-c",
                'niri msg action focus-monitor "$1" && niri msg action focus-workspace "$2"',
                "sh", ws.output, String(ws.idx)]);
        }
    }

    function workspacesOn(output) {
        return workspaces
            .filter(ws => ws.output === output)
            .sort((a, b) => a.idx - b.idx);
    }

    function focusWindow(window) {
        if (!window)
            return;
        Quickshell.execDetached(umbriel
            ? ["umbriel", "msg", "window-focus", String(window.id)]
            : ["niri", "msg", "action", "focus-window", "--id", String(window.id)]);
    }

    function snapshot(type, data) {
        switch (type) {
        case "workspaces":
            workspaces = data.map(ws => ({
                id: ws.id,
                idx: ws.index,
                name: ws.named ? ws.name : null,
                output: ws.output,
                is_active: ws.active,
                is_focused: ws.focused,
                is_urgent: ws.urgent,
                occupied: ws.occupied,
                active_window_id: ws.focused_window || null
            }));
            break;
        case "windows":
            windows = data.map(w => ({
                id: w.id,
                app_id: w.app_id,
                title: w.title,
                workspace_id: w.workspace,
                is_focused: w.active,
                is_urgent: w.urgent,
                is_floating: w.floating
            }));
            break;
        case "keyboard_layout":
            kbLayoutNames = data.names;
            kbLayoutIdx = data.current_index;
            break;
        case "overview":
            overviewOpen = data.open;
            break;
        }
    }

    function handleEvent(line) {
        let event;
        try {
            event = JSON.parse(line);
        } catch (e) {
            return;
        }
        if (umbriel) {
            snapshot(event.event, event.data);
            return;
        }
        const type = Object.keys(event)[0];
        const data = event[type];

        switch (type) {
        case "WorkspacesChanged":
            workspaces = data.workspaces;
            break;
        case "WorkspaceActivated": {
            const activated = workspaces.find(ws => ws.id === data.id);
            if (!activated)
                break;
            workspaces = workspaces.map(ws => {
                const copy = Object.assign({}, ws);
                if (ws.output === activated.output)
                    copy.is_active = ws.id === data.id;
                if (data.focused)
                    copy.is_focused = ws.id === data.id;
                return copy;
            });
            break;
        }
        case "WorkspaceActiveWindowChanged":
            workspaces = workspaces.map(ws => ws.id === data.workspace_id
                ? Object.assign({}, ws, {active_window_id: data.active_window_id})
                : ws);
            break;
        case "WorkspaceUrgencyChanged":
            workspaces = workspaces.map(ws => ws.id === data.id
                ? Object.assign({}, ws, {is_urgent: data.urgent})
                : ws);
            break;
        case "WindowsChanged":
            windows = data.windows;
            break;
        case "WindowOpenedOrChanged":
            windows = windows.some(window => window.id === data.window.id)
                ? windows.map(window => window.id === data.window.id ? data.window : window)
                : windows.concat([data.window]);
            if (data.window.is_focused)
                windows = windows.map(window => Object.assign({}, window, {is_focused: window.id === data.window.id}));
            break;
        case "WindowLayoutsChanged": {
            const layouts = new Map(data.changes);
            windows = windows.map(w => layouts.has(w.id)
                ? Object.assign({}, w, {layout: layouts.get(w.id)}) : w);
            break;
        }
        case "WindowClosed":
            windows = windows.filter(window => window.id !== data.id);
            break;
        case "WindowFocusChanged":
            windows = windows.map(window => Object.assign({}, window, {is_focused: window.id === data.id}));
            break;
        case "WindowUrgencyChanged":
            windows = windows.map(window => window.id === data.id
                ? Object.assign({}, window, {is_urgent: data.urgent})
                : window);
            break;
        case "CastsChanged":
            casts = data.casts;
            break;
        case "CastStartedOrChanged":
            casts = casts.some(cast => cast.stream_id === data.cast.stream_id)
                ? casts.map(cast => cast.stream_id === data.cast.stream_id ? data.cast : cast)
                : casts.concat([data.cast]);
            break;
        case "CastStopped":
            casts = casts.filter(cast => cast.stream_id !== data.stream_id);
            break;
        case "KeyboardLayoutsChanged":
            kbLayoutNames = data.keyboard_layouts.names;
            kbLayoutIdx = data.keyboard_layouts.current_idx;
            break;
        case "KeyboardLayoutSwitched":
            kbLayoutIdx = data.idx;
            break;
        case "OverviewOpenedOrClosed":
            overviewOpen = data.is_open;
            break;
        }
    }

    Process {
        id: stream
        command: root.umbriel
            ? ["umbriel", "subscribe", "workspaces,windows,keyboard_layout,overview"]
            : ["niri", "msg", "--json", "event-stream"]
        running: root.available
        stdout: SplitParser {
            onRead: data => root.handleEvent(data)
        }
        onRunningChanged: {
            if (running || !root.available)
                return;
            root.workspaces = [];
            root.windows = [];
            root.casts = [];
            root.kbLayoutNames = [];
            root.kbLayoutIdx = 0;
            root.overviewOpen = false;
            restartTimer.start();
        }
    }

    Timer {
        id: restartTimer
        interval: 1500
        onTriggered: stream.running = true
    }
}
