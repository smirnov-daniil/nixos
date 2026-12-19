function applications(entries) {
    const rows = new Map();
    const shared = new Set(["env", "flatpak", "snap", "gtk-launch", "xdg-open", "nix", "nix-shell", "nixglhost",
        "sh", "bash", "zsh", "fish", "dash", "java", "node", "electron", "wine", "wine64", "systemd-run", "bwrap"]);
    for (const entry of entries) {
        if (entry.noDisplay || !entry.name || !entry.command?.length)
            continue;
        const args = [...entry.command];
        let name = args.shift().split("/").pop();
        if (name === "env") {
            while (args.length && (/^[A-Za-z_][A-Za-z_0-9]*=/.test(args[0]) || ["--", "-i"].includes(args[0])))
                args.shift();
            name = (args.shift() || "").split("/").pop();
        }
        if (!name || name.startsWith("-") || shared.has(name) || /^(python|pythonw|electron)[0-9.]*$/i.test(name))
            continue;
        if (rows.has(name) && rows.get(name)?.text !== entry.name)
            rows.set(name, null);
        else
            rows.set(name, {text: entry.name, detail: name, value: name});
    }
    return [...rows.values()].filter(Boolean).sort((a, b) => a.text.localeCompare(b.text));
}

function processes(entries) {
    return entries.filter(p => p.name && p.id && p.id.startsWith(p.pid + ":"))
        .map(p => ({text: p.name, detail: "PID " + p.pid, id: p.id, value: p.name}))
        .sort((a, b) => a.text.localeCompare(b.text));
}

function validRouting(data) {
    return !!data && typeof data.enabled === "boolean"
        && typeof data.state === "string" && !!data.state
        && typeof data.default === "string" && !!data.default
        && (data.country == null || typeof data.country === "string")
        && ["all", "include", "exclude"].includes(data.mode)
        && Array.isArray(data.rules) && data.rules.every(r => r
            && ["domain", "app", "pid"].includes(r.kind)
            && typeof r.value === "string" && typeof r.route === "string")
        && Array.isArray(data.countries) && data.countries.every(c => typeof c === "string");
}
