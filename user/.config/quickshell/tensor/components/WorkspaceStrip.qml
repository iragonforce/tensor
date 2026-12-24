// Per-output workspace strip. Keep icons visible while a name is shown.
import QtQuick
import QtQuick.Effects
import "Stillwater.js" as Theme
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "Motion.js" as Motion
import "WorkspaceIcons.js" as WorkspaceIcons
import "WorkspaceApps.js" as WorkspaceApps
import "glass"

Rectangle {
    id: root
    property string outputName: "DP-5"
    property var entries: []
    property var savedOrder: []
    property bool ready: false
    property var slots: []
    property int held: -1
    property real pressX: 0
    property bool dragging: false
    property var preview: []
    property int marker: -1
    property var pendingOrder: null
    readonly property int firstId: outputName === "DP-3" ? 10 : 1
    // Shared normalized artwork cache, refreshed only when the unique app
    // set changes, not on every Hyprland raw event.
    property var normalizedIcons: ({})
    property string iconBatchSignature: ""
    property string pendingIconBatch: ""

    implicitWidth: buttons.implicitWidth + 14
    implicitHeight: 42
    radius: Theme.panelRadius
    color: Theme.clear
    border.width: 1
    border.color: Theme.rim

    function appIconSources(app) {
        // Prefer exact desktop-entry identities over fuzzy guesses.
        // Keep fallback sources so unsupported SVGs/missing icons cannot
        // strand an app at its initial even if a second icon exists.
        const sources = [];
        function add(url) {
            if (url && sources.indexOf(url) === -1)
                sources.push(url);
        }
        function addIcon(icon) {
            if (!icon) return;
            if (icon.charAt(0) === "/")
                add("file://" + icon);
            else
                add(Quickshell.iconPath(icon, true));
        }
        const game = WorkspaceApps.steamGameId(app);
        for (const candidate of WorkspaceApps.candidates(app)) {
            const desktop = DesktopEntries.byId(candidate)
                || DesktopEntries.byId(candidate + ".desktop");
            if (desktop)
                addIcon(desktop.icon);
            add(Quickshell.iconPath(candidate, true));
            // Steam games must never be misidentified as the Steam client
            // by a fuzzy desktop-entry match.
            if (!game) {
                const guessed = DesktopEntries.heuristicLookup(candidate);
                if (guessed)
                    addIcon(guessed.icon);
            }
        }
        if (game) {
            for (const localPath of WorkspaceApps.cachedGameIconPaths(
                    app, Quickshell.env("HOME")))
                add(localPath);
        }
        return sources;
    }

    function scheduleIconNormalization() {
        const unique = {};
        for (const workspace of root.entries) {
            for (const app of (workspace.apps || [])) {
                if (!unique[app.key]) {
                    unique[app.key] = {
                        key: app.key,
                        className: app.className,
                        candidates: WorkspaceApps.candidates(app),
                        sources: root.appIconSources(app)
                    };
                }
            }
        }
        const keys = Object.keys(unique).sort();
        if (keys.length === 0)
            return;
        const signature = JSON.stringify(keys.map(key => [key,
            unique[key].candidates, unique[key].sources]));
        if (signature === root.iconBatchSignature)
            return;
        root.iconBatchSignature = signature;
        root.pendingIconBatch = JSON.stringify(keys.map(key => unique[key]));
        iconBatchDelay.restart();
    }

    function localNumber(id) {
        return root.slots.indexOf(id) + 1;
    }

    // Hit-test the stationary slots, not the animated preview. A different
    // icon count changes the destination width, not the pointer thresholds.
    function track(x, y) {
        if (held < 0 || (!dragging && Math.abs(x - pressX) < 6)) return;
        dragging = true;
        let target = -1, edge = 0;
        if (y >= 0 && y <= root.height && x >= -buttons.x && x < addButton.x) {
            for (let i = 0; i < tiles.count; ++i) {
                const tile = tiles.itemAt(i);
                if (x > tile.x + tile.width + buttons.spacing / 2 && i + 1 < tiles.count) continue;
                const zone = Math.min(15, tile.width / 4);
                edge = x < tile.x + zone ? -1 : x > tile.x + tile.width - zone ? 1 : 0;
                target = i;
                break;
            }
        }
        const ids = entries.map(e => e.id);
        const next = WorkspaceApps.dropOrder(ids, held, target, edge);
        preview = next.join() === ids.join() ? [] : next;
        marker = edge && preview.length ? target + (edge > 0 ? 1 : 0) : -1;
    }

    function offset(index) {
        if (!preview.length) return 0;
        let left = 0;
        for (const id of preview) {
            const tile = tiles.itemAt(entries.findIndex(e => e.id === id));
            if (!tile) return 0;
            if (id === entries[index].id) return left - tiles.itemAt(index).x;
            left += tile.width + buttons.spacing;
        }
        return 0;
    }

    function finish(commit) {
        const next = preview;
        preview = [];
        marker = -1;
        dragging = false;
        held = -1;
        if (commit && next.length && !pendingOrder) {
            // Preserve inactive slots and the other strip's relative order.
            const order = Array.from(new Set(next.concat(slots, savedOrder)));
            pendingOrder = order;
            orderFile.setText(JSON.stringify(order.map(String)) + "\n");
        }
        settle.restart();
    }

    function nextFreeId() {
        const all = Hyprland.workspaces.values || [];
        const used = new Set(all.filter(ws => ws && ws.id > 0).map(ws => ws.id));
        for (const id of root.slots)
            if (!used.has(id)) return id;
        for (let id = 19; id < 1000; id++)
            if (!used.has(id)) return id;
        return -1;
    }

    function activate(id) {
        if (id <= 0) return;
        // Only activate this strip’s monitor.
        Hyprland.dispatch('hl.dsp.focus({monitor="' + root.outputName + '"})');
        Hyprland.dispatch('hl.dsp.focus({workspace="' + id + '"})');
    }

    function rebuild() {
        if (held >= 0) return;
        const all = Hyprland.workspaces.values || [];
        // Do not rely solely on ws.toplevels.count; Quickshell 0.3.2 can
        // expose zero toplevels during a Hyprland 0.57 workspace transition.
        // Include all existing workspaces on this output, including the active empty
        // workspace, so buttons don't vanish when clients move or minimize.
        let visible = all.filter(ws =>
            ws && ws.id > 0 && ws.monitor &&
            ws.monitor.name === root.outputName
        );
        root.slots = WorkspaceApps.desktopSlots(firstId, visible.map(ws => ws.id), savedOrder);
        visible.sort((a, b) => slots.indexOf(a.id) - slots.indexOf(b.id));
        // Snapshot app membership on each refresh, so moving/opening/closing
        // windows updates the row even without a visible workspace change.
        const windows = Hyprland.toplevels.values || [];
        root.entries = visible.map(ws => ({
            id: ws.id,
            active: ws.active,
            urgent: ws.urgent,
            apps: WorkspaceApps.visibleApps(windows, ws.id, root.outputName)
        }));
        root.ready = true;
        root.scheduleIconNormalization();
    }

    // One batch subprocess for all distinct apps, debounced and cached.
    // A second process never starts while one is running.
    Timer {
        id: iconBatchDelay
        interval: 350
        repeat: false
        onTriggered: {
            if (!root.pendingIconBatch)
                return;
            if (iconNormalizer.running) {
                restart();
                return;
            }
            const batch = root.pendingIconBatch;
            root.pendingIconBatch = "";
            iconNormalizer.exec([
                "/usr/bin/python3",
                Quickshell.env("HOME") + "/.config/quickshell/tensor/scripts/normalize-workspace-icons.py",
                "--batch-json", batch
            ]);
        }
    }

    Process {
        id: iconNormalizer
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(this.text);
                    if (parsed.icons) {
                        const next = Object.assign({}, root.normalizedIcons);
                        for (const key of Object.keys(parsed.icons))
                            next[key] = parsed.icons[key];
                        root.normalizedIcons = next;
                    }
                } catch (error) {
                    console.warn("Workspace icon normalization output:", error);
                }
            }
        }
        onExited: {
            if (root.pendingIconBatch)
                iconBatchDelay.restart();
        }
    }

    Timer {
        id: syncDelay
        interval: 170
        repeat: false
        onTriggered: {
            Hyprland.refreshWorkspaces();
            Hyprland.refreshMonitors();
            Hyprland.refreshToplevels();
            settle.restart();
        }
    }
    Timer {
        id: settle
        interval: 130
        repeat: false
        onTriggered: root.rebuild()
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) { syncDelay.restart(); }
    }

    FileView {
        id: orderFile
        path: Quickshell.env("HOME") + "/.local/state/quickshell/workspace-order.json"
        atomicWrites: true
        blockWrites: true
        watchChanges: true
        onSaved: {
            if (root.pendingOrder) root.savedOrder = root.pendingOrder;
            root.pendingOrder = null;
            settle.restart();
        }
        onSaveFailed: {
            root.pendingOrder = null;
            console.warn("Could not persist desktop order");
            reload();
        }
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const parsed = JSON.parse(orderFile.text());
                if (Array.isArray(parsed))
                    root.savedOrder = Array.from(new Set(parsed.map(Number).filter(
                        id => Number.isInteger(id) && id > 0 && id < 1000)));
            } catch (error) {
                root.savedOrder = [];
            }
            root.rebuild();
        }
    }

    Component.onCompleted: root.rebuild()


    GlassSheen { radius: root.radius }

    ChromeEdge {
        id: glassEdge
        radius: root.radius
        restIntensity: 0.82
        hoverIntensity: 1.0
    }

    Rectangle {
        visible: root.marker >= 0
        x: buttons.x + (root.marker < 0 ? 0 : root.marker >= tiles.count
            ? addButton.x : tiles.itemAt(root.marker).x) - 3
        anchors.verticalCenter: parent.verticalCenter
        width: 2; height: 22; radius: 1
        color: Theme.highlight
        z: 3
    }

    Row {
        id: buttons
        anchors.centerIn: parent
        spacing: Theme.gapBadge

        Repeater {
            id: tiles
            model: root.entries

            delegate: Rectangle {
                id: workspaceButton
                required property int index
                readonly property real shift: root.offset(index)
                readonly property bool moving: shift !== 0
                z: root.dragging && root.held === index ? 2 : 0
                transform: Translate {
                    x: workspaceButton.shift
                    Behavior on x { NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }
                }
                opacity: moving ? (index === root.held ? 0.92 : 0.66) : 1
                Behavior on opacity { NumberAnimation { duration: Motion.quick } }
                layer.enabled: moving
                layer.effect: MultiEffect { blurEnabled: true; blurMax: 6; blur: 0.28 }
                required property var modelData
                readonly property var workspace: modelData
                readonly property bool selected: workspace && (
                    workspace.active ||
                    (Hyprland.monitors.values || []).some(mon =>
                        mon && mon.name === root.outputName &&
                        mon.activeWorkspace && mon.activeWorkspace.id === workspace.id)
                )
                readonly property bool urgent: workspace && workspace.urgent

                readonly property var apps: workspace.apps || []
                readonly property int appCount: apps.length
                readonly property int shownCount: Math.min(appCount, 3)
                // Consistent 30px icon slots; empty workspaces stay compact.
                width: appCount === 0 ? 37
                    : Math.max(37, 14 + shownCount * 30
                        + Math.max(0, shownCount - 1) * 3
                        + (appCount > 3 ? 23 : 0))
                height: 34
                Behavior on width { NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }
                radius: Theme.workspaceRadius
                color: appCount > 0 ? "transparent" : selected ? Theme.workspaceSelected
                     : urgent ? Theme.workspaceUrgent
                     : workspaceHover.hovered ? Theme.workspaceHover
                     : "transparent"
                border.width: selected && !appCount ? 1 : 0
                border.color: Theme.workspaceRim
                Behavior on color { ColorAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }

                HoverHandler { id: workspaceHover }
                GlassHint {
                    targetItem: workspaceButton
                    requested: workspaceHover.hovered && root.held < 0 && workspaceButton.appCount > 0
                    label: workspaceButton.apps.map(app => WorkspaceApps.displayName(app)).join("  ·  ")
                }

                // Underline gives the selected workspace a stable anchor,
                // instead of using only a colored rounded rectangle.
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 2
                    width: workspaceButton.selected ? 18 : workspaceButton.urgent ? 8 : 0
                    height: 2
                    radius: 1
                    color: Theme.highlight
                    Behavior on width { NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }
                }

                // Every workspace shows its live, distinct app identities.
                // Hover reveals the application names. An empty workspace shows
                // only the ID: never imply Steam/Firefox/etc is still open.
                Row {
                    id: appRow
                    anchors.centerIn: parent
                    spacing: Theme.gapBadge
                    visible: workspaceButton.appCount > 0

                    Repeater {
                        model: workspaceButton.apps.slice(0, 3)
                        delegate: MonochromeAppIcon {
                            required property var modelData
                            iconSources: root.appIconSources(modelData)
                            appName: WorkspaceApps.displayName(modelData)
                            normalizedInfo: root.normalizedIcons[modelData.key] || ({})
                            tint: workspaceButton.selected ? Theme.workspaceText : Theme.workspaceIcon
                            selected: workspaceButton.selected
                            width: 30
                            height: 30
                        }
                    }

                    Text {
                        visible: workspaceButton.appCount > 3
                        text: "+" + (workspaceButton.appCount - 3)
                        color: workspaceButton.selected ? Theme.workspaceText : Theme.workspaceCount
                        font.family: Theme.font
                        font.pixelSize: 10
                        font.bold: true
                        height: 30
                        verticalAlignment: Text.AlignVCenter
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: workspaceButton.appCount === 0
                    text: String(root.localNumber(workspaceButton.workspace.id))
                    color: workspaceButton.selected ? Theme.workspaceText : Theme.workspaceLabel
                    opacity: workspaceHover.hovered || workspaceButton.selected ? 1.0 : 0.60
                    font.family: Theme.font
                    font.pixelSize: 13
                    font.bold: workspaceButton.selected
                    Behavior on color { ColorAnimation { duration: Motion.quick } }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton
                    preventStealing: true
                    onPressed: mouse => {
                        root.held = workspaceButton.index;
                        root.pressX = mapToItem(buttons, mouse.x, mouse.y).x;
                    }
                    onPositionChanged: mouse => {
                        if (!pressed) return;
                        const p = mapToItem(buttons, mouse.x, mouse.y);
                        root.track(p.x, p.y + buttons.y);
                    }
                    onReleased: mouse => {
                        const p = mapToItem(buttons, mouse.x, mouse.y);
                        root.track(p.x, p.y + buttons.y);
                        const activate = !root.dragging && containsMouse;
                        root.finish(true);
                        if (activate) root.activate(workspaceButton.workspace.id);
                    }
                    onCanceled: root.finish(false)
                }
            }
        }

        Rectangle {
            id: addButton
            width: 32
            height: 32
            radius: Theme.addRadius
            color: addHover.hovered ? Theme.addHoverFill : Theme.addFill
            border.width: 1
            border.color: addHover.hovered ? Theme.addRim : Theme.fineLine
            Behavior on color { ColorAnimation { duration: Motion.standard } }
            HoverHandler { id: addHover }
            Text {
                anchors.centerIn: parent
                text: WorkspaceIcons.add
                color: Theme.text
                opacity: addHover.hovered ? 1 : 0.55
                font.family: Theme.font
                font.pixelSize: 18
                Behavior on opacity { NumberAnimation { duration: Motion.quick } }
            }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    const id = root.nextFreeId();
                    if (id > 0) root.activate(id);
                }
            }
        }
    }
}
