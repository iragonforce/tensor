// Production date/time capsule with SwayNC time-click action.
import QtQuick
import "Stillwater.js" as Theme
import "Motion.js" as Motion
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "glass"

Rectangle {
    id: root
    required property var panel
    property int count: -1
    function toggleCenter() {
        panel.dismiss();
        if (!toggleNotifications.running) toggleNotifications.running = true;
    }
    Process {
        id: subscription
        command: ["swaync-client", "-s"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                try {
                    const state = JSON.parse(line);
                    root.count = state.count;
                    if (state.visible) root.panel.dismiss();
                } catch (e) { root.count = -1; }
            }
        }
        onExited: { root.count = -1; retry.restart(); }
    }
    Timer { id: retry; interval: 3000; onTriggered: subscription.running = true }
    PanelWindow {
        id: corner
        screen: root.panel.screen
        WlrLayershell.namespace: "tensor-clock-corner"
        WlrLayershell.layer: WlrLayer.Overlay
        anchors { top: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        implicitHeight: 6
        implicitWidth: 6
        color: "transparent"
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
            property bool armed: true
            onEntered: {
                rearm.stop();
                if (armed) { armed = false; root.toggleCenter(); }
            }
            onExited: rearm.restart()
            Timer { id: rearm; interval: Motion.standard; onTriggered: parent.armed = true }
        }
    }
    // Transparent inside the shared right-hand glass surface; collectors,
    // event handlers and popup behavior are otherwise unchanged.
    property bool glassEmbedded: false

    implicitWidth: labels.implicitWidth + (root.glassEmbedded ? 18 : 28)
    implicitHeight: 42
    radius: Theme.panelRadius
    color: root.glassEmbedded ? "transparent" : Theme.clear
    border.width: root.glassEmbedded ? 0 : 1
    border.color: Theme.rim

    SystemClock {
        id: systemClock
        precision: SystemClock.Minutes
    }

    Process {
        id: toggleNotifications
        command: ["swaync-client", "-t", "-sw"]
    }


    GlassSheen { radius: root.radius; visible: !root.glassEmbedded }

    ChromeEdge {
        visible: !root.glassEmbedded
        id: glassEdge
        radius: root.radius
        restIntensity: 0.82
        hoverIntensity: 1.0
    }

    Row {
        id: labels
        anchors.centerIn: parent
        spacing: Theme.gapGroup

        Text {
            id: dateLabel
            height: 42
            verticalAlignment: Text.AlignVCenter
            text: Qt.formatDateTime(systemClock.date, "ddd MMM dd")
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 12
            font.bold: true

            GlassHint { targetItem: dateLabel; requested: dateHover.containsMouse; label: Qt.formatDateTime(systemClock.date, "dddd, MMMM d, yyyy") }

            MouseArea {
                id: dateHover
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.NoButton
            }
        }

        Text {
            id: timeLabel
            height: 42
            verticalAlignment: Text.AlignVCenter
            text: Qt.formatDateTime(systemClock.date, "hh:mm AP")
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 12
            font.bold: true

            GlassHint {
                targetItem: timeLabel
                mask: Region {}
                anchor.edges: Edges.Bottom | Edges.Right
                anchor.gravity: Edges.Bottom | Edges.Left
                requested: timeHover.containsMouse && !root.panel.pinned
                label: root.count < 0 ? "Notifications unavailable" :
                    root.count + (root.count === 1 ? " notification" : " notifications")
            }
            MouseArea {
                id: timeHover
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggleCenter()
            }
        }
    }
}
