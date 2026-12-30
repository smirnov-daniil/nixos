import QtTest
import "../../../packages/quickshell/Services/Nmcli.js" as Nmcli

TestCase {
    name: "Nmcli"

    function test_fields() {
        compare(Nmcli.fields("a\\:b\\\\c:vpn", 2), ["a:b\\c", "vpn"]);
        compare(Nmcli.fields(":90:  a:b  ", 3), ["", "90", "  a:b  "]);
        compare(Nmcli.fields("test\\", 1), ["test\\"]);
    }

    function test_connect() {
        let input = "";
        const proc = {write: line => {
            verify(proc.running && proc.stdinEnabled);
            input += line;
        }};
        verify(Nmcli.connectWifi(proc, "Room 1", "fixture only"));
        compare(proc.command, ["nmcli", "--wait", "30", "--ask", "device", "wifi", "connect", "Room 1"]);
        compare(input, "fixture only\n");
        verify(!proc.stdinEnabled);
        verify(Nmcli.connectWifi(proc, "Open", ""));
        compare(proc.command, ["nmcli", "--wait", "30", "device", "wifi", "connect", "Open"]);
        compare(input, "fixture only\n");
        proc.running = false;
        verify(!Nmcli.connectWifi(proc, "Room 1", "two\nlines"));
        verify(!proc.running);
    }

    function test_connectedDevice() {
        const devices = "enabled\nenabled\nwifi:connected:wlan0\nethernet:connected:eth0\n";
        compare(Nmcli.connectedDevice(devices), "wlan0");
        compare(Nmcli.connectedDevice(devices + "wifi:connected:wlan1"), "");
        compare(Nmcli.connectedDevice("wifi:disconnected:wlan0"), "");
        verify(Nmcli.status(devices).wifiConnected);
    }

    function test_status() {
        const devices = "enabled\nenabled\nwifi:connected\nethernet:connected\n";
        compare(Nmcli.status(devices + ":92:other\n*:51:wi\\:fi\n"), {
            networkingEnabled: true, wifiEnabled: true, wifiConnected: true,
            ethernetConnected: true, ssid: "wi:fi", signal: 51
        });
    }

    function test_disconnected() {
        const disconnected = {networkingEnabled: false, wifiEnabled: false, wifiConnected: false,
                              ethernetConnected: false, ssid: "", signal: 0};
        compare(Nmcli.status("disabled\ndisabled\nwifi:disconnected\n*:42:old"), disconnected);
        compare(Nmcli.status(""), disconnected);
    }

    function test_connections() {
        const rows = "Home:802-11-wireless\nOffice:wifi\nWork\\:1:vpn\nCloud:wireguard\nLAN:ethernet\n";
        compare(Nmcli.connections(rows), {wifi: ["Home", "Office"], vpn: ["Work:1", "Cloud"]});
        compare(Nmcli.connections(""), {wifi: [], vpn: []});
    }

    function test_scan() {
        const rows = ":12:--:Open\n:89:WPA2:Home\\:5G\n:80::\n:81:WPA2\n\n";
        compare(Nmcli.networks(rows, ["Home:5G"]), [
            {ssid: "Home:5G", signal: 89, inUse: false, secured: true, known: true},
            {ssid: "Open", signal: 12, inUse: false, secured: false, known: false}
        ]);
    }

    function test_multiple_access_points() {
        const active = "*:41:WPA2:Home";
        const other = ":80:WPA2:Home";
        for (const rows of [[active, other], [other, active]]) {
            compare(Nmcli.networks(rows.join("\n"), []), [
                {ssid: "Home", signal: 80, inUse: true, secured: true, known: false}
            ]);
        }
    }

    function test_object_property_names() {
        const rows = ":10::constructor\n:20::__proto__\n:30::toString";
        compare(Nmcli.networks(rows, []).map(row => row.ssid), ["toString", "__proto__", "constructor"]);
    }
}
