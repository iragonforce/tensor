// Reactive Bluetooth status matching Waybar's indicator and click actions.
// Reads BlueZ state via Quickshell; no polling subprocess.
import QtQuick
import "Stillwater.js" as Theme
import QtQuick.Controls
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import "Icons.js" as Icons

Rectangle {
    id: root
    // Transparent inside the shared right-hand glass surface; collectors,
    // event handlers and popup behavior are otherwise unchanged.
    property bool glassEmbedded: false

    readonly property var adapter: Bluetooth.defaultAdapter

    readonly property var connectedNames: {
        var names = [];
        if (!root.adapter || !root.adapter.enabled)
            return names;

        var devices = root.adapter.devices;
        if (!devices)
            return names;

        for (var i = 0; i < devices.count; ++i) {
            var device = devices.get(i);
            if (device && device.connected)
                names.push(device.name || device.deviceName || "Unknown device");
        }
        return names;
    }

    readonly property string statusLabel: !adapter ? "No controller"
                                           : adapter.enabled ? "On" : "Off"

    readonly property string tooltipText: {
        var info = root.connectedNames.length > 0
            ? "Bluetooth: " + root.connectedNames.length + " connected\n"
                + root.connectedNames.join("\n")
            : "Bluetooth: " + root.statusLabel;

        return info + "\nLeft click: manage devices"
                    + "\nRight click: toggle power";
    }

    implicitWidth: statusText.implicitWidth + (root.glassEmbedded ? 14 : 26)
    implicitHeight: 42
    radius: Theme.indicatorRadius
    color: root.glassEmbedded ? "transparent" : Theme.clear
    border.width: root.glassEmbedded ? 0 : 1
    border.color: Theme.indicatorRim

    ToolTip.visible: pointer.containsMouse
    ToolTip.delay: 600
    ToolTip.text: root.tooltipText

    Process {
        id: toggleAdapter
        command: [Quickshell.env("HOME") + "/.local/bin/bluetooth-toggle"]
    }

    Text {
        id: statusText
        anchors.centerIn: parent
        text: (root.adapter && root.adapter.enabled ? Icons.bluetooth : Icons.bluetoothOff) + (root.connectedNames.length > 0
                      ? " " + root.connectedNames.length : "")
        color: Theme.text
        opacity: root.adapter && root.adapter.enabled ? 1.0 : 0.45
        font.family: Theme.font
        font.pixelSize: 18
    }

    MouseArea {
        id: pointer
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: function(mouse) {
            if (mouse.button === Qt.LeftButton) {
                Quickshell.execDetached(["blueman-manager"]);
            } else if (mouse.button === Qt.RightButton) {
                if (!toggleAdapter.running)
                    toggleAdapter.running = true;
            }
        }
    }
}
