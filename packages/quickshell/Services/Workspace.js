function label(ws) {
    if (!ws)
        return "";
    if (/^w\d$/.test(ws.name))
        return String((Number(ws.name.slice(1)) + 1) % 10);
    return ws.name || String(ws.idx);
}

function arrange(windows) {
    const tiles = windows.map(w => {
        const pos = w.layout?.tile_pos_in_workspace_view;
        const size = w.layout?.tile_size;
        if (!pos || !size || !(size[0] > 0 && size[1] > 0))
            return null;
        return {window: w, x: pos[0], y: pos[1], width: size[0], height: size[1]};
    });
    if (tiles.some(tile => !tile))
        return windows.map((window, i) => ({window, x: i / windows.length, y: 0, width: 1 / windows.length, height: 1}));
    if (!tiles.length)
        return [];
    const left = Math.min(...tiles.map(t => t.x));
    const top = Math.min(...tiles.map(t => t.y));
    const width = Math.max(...tiles.map(t => t.x + t.width)) - left;
    const height = Math.max(...tiles.map(t => t.y + t.height)) - top;
    return tiles.map(t => ({window: t.window, x: (t.x - left) / width, y: (t.y - top) / height,
        width: t.width / width, height: t.height / height}));
}
