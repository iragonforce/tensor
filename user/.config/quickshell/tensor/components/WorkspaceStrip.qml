// Preview-only Quickshell workspace strip for Hyprland Lua.
// Reactive native model, no hyprctl polling. Existing GTK strip remains
// authoritative until drag reorder/close confirmation parity is verified.
import QtQuick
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
    property var glassScreen: null
    property real glassWindowX: 0
    property real glassWindowY: 8
    property var entries: []
    property var savedOrder: []
    property bool ready: false
    // Shared normalized artwork cache, refreshed only when the unique app
    // set changes, not on every Hyprland raw event.
    property var normalizedIcons: ({})
    property string iconBatchSignature: ""
    property string pendingIconBatch: ""

    implicitWidth: buttons.implicitWidth + 14
    implicitHeight: 42
    radius: 16
    color: "#130D151E"
    border.width: 1
    border.color: "#62FFFFFF"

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

    function nextFreeId() {
        const all = Hyprland.workspaces.values || [];
        const used = new Set(all.filter(ws => ws && ws.id > 0).map(ws => ws.id));
        for (let id = 1; id < 1000; id++)
            if (id !== 10 && !used.has(id))
                return id;
        return -1;
    }

    function activate(id) {
        if (id <= 0) return;
        // Always target the primary preview output, even if the focused
        // monitor was previously DP-3. Lua API matches the old GTK strip.
        Hyprland.dispatch('hl.dsp.focus({monitor="' + root.outputName + '"})');
        Hyprland.dispatch('hl.dsp.focus({workspace="' + id + '"})');
    }

    function rebuild() {
        const all = Hyprland.workspaces.values || [];
        // Do not rely solely on ws.toplevels.count; Quickshell 0.3.2 can
        // expose zero toplevels during a Hyprland 0.57 workspace transition.
        // Include all existing workspaces on DP-5, including the active empty
        // workspace, so buttons don't vanish when clients move or minimize.
        let visible = all.filter(ws =>
            ws && ws.id > 0 && ws.monitor &&
            ws.monitor.name === root.outputName
        );
        const positions = {};
        for (let i = 0; i < savedOrder.length; i++)
            positions[Number(savedOrder[i])] = i;
        visible.sort((a, b) => {
            const ra = positions[a.id] !== undefined ? positions[a.id] : 1000 + a.id;
            const rb = positions[b.id] !== undefined ? positions[b.id] : 1000 + b.id;
            return ra - rb;
        });
        if (savedOrder.length === 0 && visible.some(ws => ws.id === 10)) {
            visible.sort((a, b) => a.id === 10 ? -1 : b.id === 10 ? 1 : a.id - b.id);
        }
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
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const parsed = JSON.parse(orderFile.text());
                if (Array.isArray(parsed))
                    root.savedOrder = parsed.filter(id => /^\d+$/.test(String(id)));
            } catch (error) {
                root.savedOrder = [];
            }
            root.rebuild();
        }
    }

    Component.onCompleted: root.rebuild()

    Refraction {
        surfaceName: "workspacestrip"
        target: root
        screen: root.glassScreen
        windowX: root.glassWindowX
        windowY: root.glassWindowY
        radius: root.radius
        captureEnabled: glassEdge.hovered
    }

    GlassSheen { radius: root.radius }

    ChromeEdge {
        id: glassEdge
        radius: root.radius
        restIntensity: 0.82
        hoverIntensity: 1.0
    }

    Row {
        id: buttons
        anchors.centerIn: parent
        spacing: 3

        Repeater {
            model: root.entries

            delegate: Rectangle {
                id: workspaceButton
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
                // Consistent 28px icon badges; empty workspaces stay compact.
                width: appCount === 0 ? 37
                    : Math.max(37, 14 + shownCount * 28
                        + Math.max(0, shownCount - 1) * 3
                        + (appCount > 3 ? 23 : 0))
                height: 34
                Behavior on width { NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }
                radius: 10
                color: selected ? "#2E93B3C7"
                     : urgent ? "#35C08078"
                     : workspaceHover.hovered ? "#1EFFFFFF"
                     : "transparent"
                border.width: selected ? 1 : 0
                border.color: "#55A6D2E8"
                Behavior on color { ColorAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }

                HoverHandler { id: workspaceHover }

                // Underline gives the selected workspace a stable anchor,
                // instead of using only a colored rounded rectangle.
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 2
                    width: workspaceButton.selected ? 18 : 0
                    height: 2
                    radius: 1
                    color: "#BDEBFF"
                    Behavior on width { NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }
                }

                // Every workspace shows its live, distinct app identities.
                // Hover reveals its numeric ID. An empty workspace shows
                // only the ID: never imply Steam/Firefox/etc is still open.
                Row {
                    id: appRow
                    anchors.centerIn: parent
                    spacing: 3
                    visible: !workspaceHover.hovered && workspaceButton.appCount > 0

                    Repeater {
                        model: workspaceButton.apps.slice(0, 3)
                        delegate: MonochromeAppIcon {
                            required property var modelData
                            iconSources: root.appIconSources(modelData)
                            appName: WorkspaceApps.displayName(modelData)
                            normalizedInfo: root.normalizedIcons[modelData.key] || ({})
                            tint: workspaceButton.selected ? "#FFFFFF" : "#CEDBE7"
                            selected: workspaceButton.selected
                            width: 28
                            height: 28
                        }
                    }

                    Text {
                        visible: workspaceButton.appCount > 3
                        text: "+" + (workspaceButton.appCount - 3)
                        color: workspaceButton.selected ? "#FFFFFF" : "#C5D5E2"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 10
                        font.bold: true
                        height: 28
                        verticalAlignment: Text.AlignVCenter
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: workspaceHover.hovered || workspaceButton.appCount === 0
                    text: String(workspaceButton.workspace.id)
                    color: workspaceButton.selected ? "#FFFFFF" : "#DBE8F3"
                    opacity: workspaceHover.hovered || workspaceButton.selected ? 1.0 : 0.60
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 13
                    font.bold: workspaceButton.selected
                    Behavior on color { ColorAnimation { duration: Motion.quick } }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton
                    onClicked: root.activate(workspaceButton.workspace.id)
                }
            }
        }

        Rectangle {
            id: addButton
            width: 32
            height: 32
            radius: 11
            color: addHover.hovered ? "#22FFFFFF" : "#11FFFFFF"
            border.width: 1
            border.color: addHover.hovered ? "#55FFFFFF" : "#25FFFFFF"
            Behavior on color { ColorAnimation { duration: Motion.standard } }
            HoverHandler { id: addHover }
            Text {
                anchors.centerIn: parent
                text: WorkspaceIcons.add
                color: "#EAF4FF"
                opacity: addHover.hovered ? 1 : 0.55
                font.family: "JetBrainsMono Nerd Font"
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
