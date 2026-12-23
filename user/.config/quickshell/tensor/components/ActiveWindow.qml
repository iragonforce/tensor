// Read-only Hyprland application name, using the workspace labels.
// No polling subprocess or desktop changes; uses Quickshell's Hyprland integration.
import QtQuick
import "WorkspaceApps.js" as WorkspaceApps
import "Stillwater.js" as Theme
import Quickshell.Hyprland

Rectangle {
    id: root

    readonly property var active: Hyprland.activeToplevel
    readonly property string appClass: active ? ((active.lastIpcObject || {}).class ||
        (active.wayland && active.wayland.appId) || "") : ""
    readonly property string displayTitle: appClass ? WorkspaceApps.displayName({className: appClass}) : "Arch Linux"

    // LeftPill provides the shared background in embedded mode.
    property bool embedded: false

    implicitWidth: Math.min(455, Math.ceil(titleText.implicitWidth) + (embedded ? 0 : 22))
    implicitHeight: 42
    radius: embedded ? 0 : Theme.indicatorRadius
    color: embedded ? "transparent" : Theme.clear
    border.width: embedded ? 0 : 1
    border.color: Theme.indicatorRim

    Text {
        id: titleText
        anchors.centerIn: parent
        width: root.width - (embedded ? 0 : 22)
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: 13
        font.bold: true
        textFormat: Text.PlainText
        text: root.displayTitle
        elide: Text.ElideRight
        maximumLineCount: 1
        horizontalAlignment: Text.AlignLeft
    }
}
