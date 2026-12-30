pragma Singleton
import QtCore
import Quickshell
import qs.Common

Singleton {
    function key(name) {
        return (name || "").toLowerCase().replace(/\.desktop$/, "").replace(/[ _-]/g, "");
    }

    readonly property var aliases: {
        const entries = [...DesktopEntries.applications.values].filter(e => e.icon);
        const index = new Map();
        for (const field of ["startupClass", "id", "name", "command"]) {
            for (const entry of entries) {
                const value = field === "command" ? entry.command[0]?.split("/").pop() : entry[field];
                const alias = key(value);
                if (alias && !index.has(alias))
                    index.set(alias, entry.icon);
            }
        }
        return index;
    }

    readonly property var nativePaths: new Map()

    function iconUrl(name) {
        if (!name)
            return "";
        if (name.startsWith("/"))
            return "file://" + name.split("/").map(encodeURIComponent).join("/");
        if (name.startsWith("file:///"))
            return name;
        if (!name.includes("/") && Quickshell.env("QS_ICON_THEME") === Theme.palette.nativeAppIconTheme) {
            if (nativePaths.has(name))
                return nativePaths.get(name);
            for (const size of ["scalable", "64x64", "48x48", "128x128", "32x32", "256x256", "512x512"]) {
                const file = name + (size === "scalable" ? ".svg" : ".png");
                const path = StandardPaths.locate(StandardPaths.GenericDataLocation, "icons/hicolor/" + size + "/apps/" + file).toString();
                if (path) {
                    nativePaths.set(name, path);
                    return path;
                }
            }
        }
        return Quickshell.iconPath(name, true);
    }

    function lookup(appId) {
        if (!appId)
            return "";
        const id = appId.replace(/\.desktop$/, "");
        const alias = aliases.get(key(id));
        return DesktopEntries.byId(id)?.icon || DesktopEntries.heuristicLookup(id)?.icon || alias || id;
    }
}
