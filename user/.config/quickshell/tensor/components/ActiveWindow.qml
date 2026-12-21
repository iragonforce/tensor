// Read-only Hyprland window title, matching Waybar's title rewrites.
// No polling subprocess or desktop changes; uses Quickshell's Hyprland integration.
import QtQuick
import "Stillwater.js" as Theme
import Quickshell.Hyprland

Rectangle {
    id: root

    // Reproduce the Waybar "hyprland/window" rewrite order.
    function formatTitle(title) {
        if (!title)
            return "Arch Linux";

        var rewritten = String(title)
            .replace(/^(.*) — (.*)$/, "$1")
            .replace(/^(.*) - (.*)$/, "$1");

        // Waybar currently has max-length: 48.
        return Array.from(rewritten).slice(0, 48).join("") || "Arch Linux";
    }

    readonly property var active: Hyprland.activeToplevel
    readonly property string displayTitle: formatTitle(active ? active.title : "")

    // LeftPill provides the shared background in embedded mode.
    property bool embedded: false

    implicitWidth: Math.max(115, Math.min(455, titleText.implicitWidth + 22))
    implicitHeight: 42
    radius: embedded ? 0 : Theme.indicatorRadius
    color: embedded ? "transparent" : Theme.clear
    border.width: embedded ? 0 : 1
    border.color: Theme.indicatorRim

    Text {
        id: titleText
        anchors.centerIn: parent
        width: root.width - 22
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: 13
        font.bold: true
        text: root.displayTitle
        elide: Text.ElideRight
        maximumLineCount: 1
        horizontalAlignment: Text.AlignLeft
    }
}
