pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "Nmcli.js" as Nmcli

// Wifi/ethernet state via nmcli polling (NetworkManager has no QML API).
Singleton {
    id: root

    property bool networkingEnabled: true
    property bool wifiEnabled: true
    property bool wifiConnected: false
    property bool ethernetConnected: false
    property string ssid: ""
    property int signal: 0
    // [{ssid, signal, secured, inUse, known}] strongest first
    property var networks: []
    property bool scanning: false
    property var _savedNames: []
    property var vpnConnections: []
    property var activeVpns: []
    property string lastError: ""

    readonly property string statusIcon: {
        if (ethernetConnected)
            return "󰈀";
        if (!wifiEnabled)
            return "󰖪";
        if (!wifiConnected)
            return "󰤭";
        if (signal >= 75)
            return "󰤨";
        if (signal >= 50)
            return "󰤥";
        if (signal >= 25)
            return "󰤢";
        return "󰤟";
    }

    function refresh() {
        statusProc.running = true;
        savedProc.running = true;
        vpnProc.running = true;
    }

    function scan() {
        if (scanning)
            return;
        scanning = true;
        scanProc.running = true;
    }

    function toggleWifi() {
        Quickshell.execDetached(["nmcli", "radio", "wifi", wifiEnabled ? "off" : "on"]);
        wifiEnabled = !wifiEnabled; // optimistic; poll corrects if needed
        refreshSoon.restart();
    }

    function toggleNetworking() {
        Quickshell.execDetached(["nmcli", "networking", networkingEnabled ? "off" : "on"]);
        networkingEnabled = !networkingEnabled;
        refreshSoon.restart();
    }

    readonly property bool changing: changeProc.running
    property string wifiDevice: ""

    function disconnectWifi() {
        if (wifiDevice)
            change(["device", "disconnect", wifiDevice]);
        else
            lastError = "Cannot identify a single connected Wi-Fi adapter";
    }

    function change(args) {
        if (changing)
            return;
        lastError = "";
        changeProc.command = ["nmcli", "--wait", "30"].concat(args);
        changeProc.running = true;
    }

    Process {
        id: changeProc
        onExited: code => {
            if (code !== 0)
                root.lastError = "Network change failed";
            root.refresh();
            refreshSoon.restart();
        }
    }

    function toggleVpn(name) {
        const active = activeVpns.includes(name);
        change(["connection", active ? "down" : "up", "id", name]);
    }

    property bool connecting: false

    // A saved NetworkManager profile does not imply a usable secret: with the
    // iwd backend the PSK lives in iwd, so NM shows an empty psk even for
    // networks that connect fine. When nmcli reports it needs one anyway, the
    // UI has to fall back to asking.
    signal secretsRequired(string ssid)

    property string _connectSsid: ""
    property bool _askedForSecrets: false

    function connect(ssid, password) {
        if (connecting)
            return;
        connecting = true;
        lastError = "";
        _connectSsid = ssid;
        _askedForSecrets = !!password;
        if (!Nmcli.connectWifi(connectProc, ssid, password)) {
            lastError = "Invalid Wi-Fi password";
            connecting = false;
        }
    }

    Timer {
        interval: 15000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    Timer {
        id: refreshSoon
        interval: 3000
        onTriggered: root.refresh()
    }

    Process {
        id: statusProc
        command: ["sh", "-c", "nmcli networking; nmcli radio wifi; nmcli -t -f TYPE,STATE,DEVICE device; nmcli -t -f IN-USE,SIGNAL,SSID device wifi list --rescan no"]
        environment: ({LC_ALL: "C"})
        stdout: StdioCollector {
            onStreamFinished: {
                const state = Nmcli.status(text);
                root.networkingEnabled = state.networkingEnabled;
                root.wifiEnabled = state.wifiEnabled;
                root.wifiConnected = state.wifiConnected;
                root.ethernetConnected = state.ethernetConnected;
                root.ssid = state.ssid;
                root.wifiDevice = Nmcli.connectedDevice(text);
                root.signal = state.signal;
            }
        }
    }

    Process {
        id: savedProc
        command: ["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show"]
        environment: ({LC_ALL: "C"})
        stdout: StdioCollector {
            onStreamFinished: {
                const profiles = Nmcli.connections(text);
                root._savedNames = profiles.wifi;
                if (JSON.stringify(root.vpnConnections) !== JSON.stringify(profiles.vpn))
                    root.vpnConnections = profiles.vpn;
            }
        }
    }

    Process {
        id: vpnProc
        command: ["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show", "--active"]
        environment: ({LC_ALL: "C"})
        stdout: StdioCollector {
            onStreamFinished: root.activeVpns = Nmcli.connections(text).vpn
        }
    }

    Process {
        id: scanProc
        command: ["nmcli", "-t", "-f", "IN-USE,SIGNAL,SECURITY,SSID", "device", "wifi", "list", "--rescan", "yes"]
        environment: ({LC_ALL: "C"})
        stdout: StdioCollector {
            onStreamFinished: {
                const networks = Nmcli.networks(text, root._savedNames);
                if (JSON.stringify(root.networks) !== JSON.stringify(networks))
                    root.networks = networks;
                root.scanning = false;
            }
        }
        onRunningChanged: {
            if (!running)
                root.scanning = false;
        }
    }

    Process {
        id: connectProc
        environment: ({LC_ALL: "C"})
        stderr: StdioCollector {
            onStreamFinished: {
                const err = text.trim();
                // nmcli cannot prompt non-interactively, so a missing secret
                // surfaces as this message instead of a password prompt.
                const needsSecret = /password not given|Secrets were required/i.test(err);
                if (needsSecret && !root._askedForSecrets) {
                    root.lastError = "";
                    root.secretsRequired(root._connectSsid);
                } else {
                    root.lastError = root._askedForSecrets ? "" : err;
                }
            }
        }
        onExited: exitCode => {
            if (exitCode !== 0 && root._askedForSecrets)
                root.lastError = "Wi-Fi connection failed";
        }
        onRunningChanged: {
            if (!running) {
                root.connecting = false;
                refreshSoon.restart();
            }
        }
    }
}
