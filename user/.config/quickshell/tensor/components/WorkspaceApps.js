.pragma library
// Live per-workspace app identities. Never substitute the Steam client logo
// for a Steam game, and prefer exact installed desktop-entry IDs.
// Distinct window classes (not window counts) drive workspace icons.

function text(value) {
    return value == null ? "" : String(value).trim();
}

function normalize(value) {
    return text(value).toLowerCase().replace(/\.desktop$/i, "");
}

function steamGameId(app) {
    const match = normalize(app.className).match(/^steam_app_(\d+)$/);
    return match ? match[1] : "";
}

function visibleApps(toplevels, workspaceId, outputName) {
    const result = [];
    const seen = {};
    for (const win of (toplevels || [])) {
        if (!win || !win.workspace || win.workspace.id !== workspaceId)
            continue;
        if (win.monitor && win.monitor.name !== outputName)
            continue;
        const ipc = win.lastIpcObject || {};
        const cls = text(ipc.class || ipc.initialClass ||
            (win.wayland && win.wayland.appId) || "");
        const appId = text((win.wayland && win.wayland.appId) || "");
        const name = cls || appId;
        if (!name)
            continue;
        const id = normalize(name);
        // Wallpaper Engine has its own tray shortcut, not a workspace badge.
        if (id === "steam_app_431960" || seen[id])
            continue;
        seen[id] = true;
        result.push({
            key: id, className: name, appId: appId,
            title: text(win.title || ipc.title || name)
        });
    }
    return result;
}

function candidates(app) {
    const name = text(app.className);
    const appId = text(app.appId);
    const lower = normalize(name + " " + appId);
    const all = [];
    function add(value) {
        value = text(value);
        if (value && all.indexOf(value) === -1)
            all.push(value);
    }

    // A Steam game is not the Steam client. Do not use the generic Steam
    // icon even if a fuzzy desktop-entry lookup suggests it.
    const gameId = steamGameId(app);
    if (gameId) {
        add("steam_icon_" + gameId);
        add("steam_app_" + gameId);
        return all;
    }

    // Exact IDs from the installed desktop metadata on Tensor.
    if (lower.indexOf("ghostty") !== -1)
        add("com.mitchellh.ghostty");
    if (lower.indexOf("chatgpt") !== -1 || lower.indexOf("openai") !== -1)
        add("chatgpt");
    if (lower.indexOf("proton-mail") !== -1 || lower.indexOf("proton mail") !== -1)
        add("proton-mail_proton-mail");
    if (lower === "steam" || lower === "steam steam")
        add("steam");

    add(appId);
    add(name);
    add(normalize(appId));
    add(normalize(name));

    if (lower.indexOf("firefox") !== -1)
        add("firefox");
    if (lower.indexOf("chromium") !== -1)
        add("chromium");
    return all;
}

function cachedGameIconPaths(app, home) {
    const id = steamGameId(app);
    if (!id || !home)
        return [];
    const roots = [
        home + "/.local/share/Steam/appcache/librarycache/",
        home + "/.steam/steam/appcache/librarycache/"
    ];
    const suffixes = [
        id + "_icon.jpg", id + "_icon.png",
        id + "/icon.jpg", id + "/icon.png"
    ];
    const result = [];
    for (const root of roots)
        for (const suffix of suffixes)
            result.push("file://" + root + suffix);
    return result;
}

function displayName(app) {
    const gameId = steamGameId(app);
    if (gameId === "431960")
        return "Wallpaper Engine";
    if (gameId)
        return "Steam game " + gameId;
    const name = normalize(app.className);
    if (name === "proton-mail")
        return "Proton Mail";
    if (name === "chatgpt")
        return "ChatGPT";
    if (name.indexOf("ghostty") !== -1)
        return "Ghostty";
    const labels = { "com.nousresearch.hermes": "Hermes", "zen": "Zen Browser",
        "steam": "Steam", "thunar": "Thunar", "org.kde.dolphin": "Dolphin",
        "com.btop.term": "btop", "obsidian": "Obsidian" };
    return labels[name] || text(app.className) || text(app.appId);
}

// Slots persist independently of window lifetimes. Partial pre-drag lists
// reorder occupied positions only; they must not steal an unused shortcut.
function desktopSlots(first, live, saved) {
    const base = Array.from({length: 9}, (_, i) => first + i);
    const complete = base.every(id => saved.includes(id));
    const slots = base.concat(live.filter(id => id >= 19).sort((a, b) => a - b));
    const ranked = slots.filter(id => complete || live.includes(id));
    const ordered = saved.filter(id => ranked.includes(id)).concat(ranked.filter(id => !saved.includes(id)));
    let next = 0;
    return slots.map(id => ranked.includes(id) ? ordered[next++] : id);
}

function dropOrder(ids, from, to, edge) {
    const out = ids.slice();
    if (from === to || from < 0 || to < 0 || from >= ids.length || to >= ids.length) return out;
    if (!edge) {
        out[from] = ids[to];
        out[to] = ids[from];
    } else {
        out.splice(from, 1);
        out.splice(out.indexOf(ids[to]) + (edge > 0 ? 1 : 0), 0, ids[from]);
    }
    return out;
}
