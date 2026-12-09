.pragma library
// Dynamic per-workspace app identities from Hyprland toplevels.
// Return plain data instead of holding QObjects across Hyprland refreshes.
// Distinct apps are deduplicated: two Ghostty windows produce one icon.

function text(value) {
    return value == null ? "" : String(value).trim();
}

function normalize(value) {
    return text(value).toLowerCase().replace(/\.desktop$/i, "");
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
        if (seen[id])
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
    const all = [];
    function add(value) {
        value = text(value);
        if (value && all.indexOf(value) === -1)
            all.push(value);
    }
    add(appId);
    add(name);
    add(normalize(appId));
    add(normalize(name));
    // Accommodate common desktop-entry names and case differences.
    const lower = (appId + " " + name).toLowerCase();
    if (lower.indexOf("ghostty") !== -1) {
        add("com.mitchellh.ghostty");
        add("ghostty");
    }
    if (lower.indexOf("chatgpt") !== -1 || lower.indexOf("openai") !== -1) {
        add("com.openai.ChatGPT");
        add("ChatGPT");
        add("chatgpt");
    }
    if (lower.indexOf("firefox") !== -1)
        add("firefox");
    if (lower.indexOf("steam") !== -1)
        add("steam");
    if (lower.indexOf("chromium") !== -1)
        add("chromium");
    return all;
}
