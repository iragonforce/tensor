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

Rectangle {
    id: root
    property string outputName: "DP-5"
    property var entries: []
    property var savedOrder: []
    property bool ready: false

    implicitWidth: buttons.implicitWidth + 14
    implicitHeight: 42
    radius: 16
    color: "#33BEBEBE"
    border.width: 1
    border.color: "#29FFFFFF"

    function iconFor(id) { return WorkspaceIcons.glyph(id); }

    function appIconSource(app) {
        // Resolve the actual .desktop icon, not a hard-coded imitation.
        for (const candidate of WorkspaceApps.candidates(app)) {
            const desktop = DesktopEntries.heuristicLookup(candidate);
            if (desktop && desktop.icon) {
                if (desktop.icon.charAt(0) === "/")
                    return "file://" + desktop.icon;
                const found = Quickshell.iconPath(desktop.icon, true);
                if (found)
                    return found;
            }
            const direct = Quickshell.iconPath(candidate, true);
            if (direct)
                return direct;
        }
        return "";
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
        path: Quickshell.env("HOME") + "/.local/state/waybar-workspaces/order.json"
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
                width: appCount === 0 ? 37
                    : Math.max(37, 14 + shownCount * 18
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
                // Hover still reveals the numeric workspace ID. Empty
                // workspaces keep their stable role icon.
                Row {
                    id: appRow
                    anchors.centerIn: parent
                    spacing: 3
                    visible: !workspaceHover.hovered && workspaceButton.appCount > 0

                    Repeater {
                        model: workspaceButton.apps.slice(0, 3)
                        delegate: MonochromeAppIcon {
                            required property var modelData
                            iconSource: root.appIconSource(modelData)
                            appName: modelData.className
                            tint: workspaceButton.selected ? "#FFFFFF" : "#CEDBE7"
                            width: 18
                            height: 18
                        }
                    }

                    Text {
                        visible: workspaceButton.appCount > 3
                        text: "+" + (workspaceButton.appCount - 3)
                        color: workspaceButton.selected ? "#FFFFFF" : "#C5D5E2"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 10
                        font.bold: true
                        height: 18
                        verticalAlignment: Text.AlignVCenter
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: workspaceHover.hovered || workspaceButton.appCount === 0
                    text: workspaceHover.hovered
                        ? String(workspaceButton.workspace.id)
                        : root.iconFor(workspaceButton.workspace.id)
                    color: workspaceButton.selected ? "#FFFFFF" : "#DBE8F3"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: workspaceHover.hovered ? 13 : 18
                    font.bold: workspaceHover.hovered && workspaceButton.selected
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
