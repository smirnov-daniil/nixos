.pragma library

// Splits an nmcli -t line into `count` fields, keeping any extra ':'
// inside the last field and unescaping it (nmcli -t escapes ':' and
// '\' in values; SSIDs may contain both).
function fields(line, count) {
    const result = [];
    let field = "";
    let escaped = false;
    for (const character of line) {
        if (escaped) {
            field += character;
            escaped = false;
        } else if (character === "\\") {
            escaped = true;
        } else if (character === ":" && result.length < count - 1) {
            result.push(field);
            field = "";
        } else {
            field += character;
        }
    }
    if (escaped)
        field += "\\";
    result.push(field);
    return result;
}

function connectWifi(process, ssid, password) {
    if (/[\r\n\x00]/.test(password))
        return false;
    process.command = ["nmcli", "--wait", "30"].concat(password ? ["--ask"] : [], ["device", "wifi", "connect", ssid]);
    process.stdinEnabled = !!password;
    process.running = true;
    if (password) {
        process.write(password + "\n");
        process.stdinEnabled = false;
    }
    return true;
}

function connectedDevice(text) {
    const devices = text.split("\n").filter(line => line.startsWith("wifi:connected:"));
    return devices.length === 1 ? fields(devices[0], 3)[2] : "";
}

function status(text) {
    const lines = text.split("\n").filter(line => line !== "");
    const state = {
        networkingEnabled: lines[0]?.trim() === "enabled",
        wifiEnabled: lines[1]?.trim() === "enabled",
        wifiConnected: false,
        ethernetConnected: false,
        ssid: "",
        signal: 0
    };
    for (const line of lines.slice(2)) {
        // Wifi-list lines start with "*" (in use) or ":" (empty
        // IN-USE field); everything else is a device line.
        const [type, value, ssid] = fields(line, 3);
        if (type === "wifi" && value === "connected")
            state.wifiConnected = true;
        if (type === "ethernet" && value === "connected")
            state.ethernetConnected = true;
        if (type === "*" && ssid !== undefined) {
            state.signal = parseInt(value, 10) || 0;
            state.ssid = ssid;
        }
    }
    if (!state.wifiConnected) {
        state.ssid = "";
        state.signal = 0;
    }
    return state;
}

function connections(text) {
    const wifi = [];
    const vpn = [];
    for (const line of text.split("\n")) {
        const [name, type] = fields(line, 2);
        if (type === "802-11-wireless" || type === "wifi")
            wifi.push(name);
        if (type === "vpn" || type === "wireguard")
            vpn.push(name);
    }
    return { wifi, vpn };
}

function networks(text, savedNames) {
    const seen = Object.create(null);
    for (const line of text.split("\n")) {
        const [active, strength, security, ssid] = fields(line, 4);
        if (!ssid)
            continue;
        const signal = parseInt(strength, 10) || 0;
        const previous = seen[ssid];
        if (!previous || previous.signal < signal) {
            seen[ssid] = {
                inUse: active === "*" || !!previous?.inUse,
                signal,
                secured: security !== "" && security !== "--",
                ssid,
                known: savedNames.includes(ssid)
            };
        } else if (active === "*") {
            previous.inUse = true;
        }
    }
    return Object.values(seen).sort((a, b) => b.signal - a.signal);
}
