// Centered power menu with its own compositor lens.
// HyprlandFocusGrab dismisses clicks outside the menu without
// overlaying or intercepting the rest of the desktop.
import QtQuick
import "Stillwater.js" as Theme
import "Motion.js" as Motion
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland

PanelWindow {
    id: popup
    WlrLayershell.namespace: "tensor-power-menu"
    required property var modelData
    signal dismissed()
    // Keep NoNewPrivileges on the bar. The user manager owns the existing
    // standby action and its CPU/GPU helpers, independently of this popup.
    readonly property string bin: Quickshell.env("HOME") + "/.local/bin/"
    property bool caffeinated: false
    property bool known: false
    function checkState() {
        if (!coffee.running) {
            coffee.command = [bin + "caffeinate", "status"];
            coffee.running = true;
        }
    }
    onVisibleChanged: if (visible) checkState()
    Timer { interval: 1500; running: popup.visible; repeat: true; onTriggered: popup.checkState() }
    Process {
        id: coffee
        stdout: SplitParser {
            onRead: line => {
                popup.caffeinated = line.startsWith("caffeinate: ON");
                popup.known = popup.caffeinated || line.startsWith("caffeinate: OFF");
            }
        }
        onExited: code => { if (code !== 0) popup.known = false; }
    }

    screen: modelData

    anchors {
        top: true
        left: true
    }

    margins {
        top: Math.round((popup.screen.height - popup.implicitHeight) / 2)
        left: Math.round((popup.screen.width - popup.implicitWidth) / 2)
    }

    implicitWidth: 704
    implicitHeight: 210
    color: "transparent"
    BackgroundEffect.blurRegion: Region { item: menu }
    exclusionMode: ExclusionMode.Ignore
    focusable: true

    HyprlandFocusGrab {
        windows: [popup]
        active: popup.visible
        onCleared: popup.dismissed()
    }

    GlassPopupSurface {
        id: menu
        anchors.fill: parent
        focus: true

        Shortcut {
            sequence: "Escape"
            context: Qt.WindowShortcut
            enabled: popup.visible
            onActivated: popup.dismissed()
        }

        Column {
            anchors.centerIn: parent
            spacing: Theme.gapSection

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Power"
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 20
                font.bold: true
            }

            Row {
                spacing: Theme.gapAction

                Repeater {
                    model: [
                        { "icon": "", "label": "Off", "command": ["systemctl", "poweroff"] },
                        { "icon": "", "label": "Reboot", "command": ["systemctl", "reboot"] },
                        { "icon": "", "label": "Lock", "command": ["hyprlock"] },
                        { "icon": "", "label": "Sleep", "command": ["systemd-run", "--user", "--collect",
                            "--unit=stillwater-sleep", "--property=Type=exec", "/bin/bash", "-c",
                            '"$HOME/.local/bin/caffeinate" off && exec "$HOME/.local/bin/hibernate"'] },
                        { "icon": "", "label": "Caffeinate", "bean": true }
                    ]

                    delegate: Rectangle {
                        id: actionButton
                        required property var modelData

                        readonly property bool bean: modelData.bean === true
                        readonly property bool down: buttonArea.pressed || (bean && popup.caffeinated)
                        scale: down ? 0.94 : 1
                        Behavior on scale { NumberAnimation { duration: Motion.quick } }
                        width: 115
                        height: 108
                        radius: Theme.controlRadius
                        color: down ? Theme.depressed : buttonArea.containsMouse ? Theme.hover : Theme.control
                        Behavior on color { ColorAnimation { duration: Motion.quick } }
                        border.width: 1
                        border.color: down ? Theme.selectedRim : Theme.buttonRim

                        Column {
                            anchors.centerIn: parent
                            spacing: Theme.gapCompact

                            anchors.verticalCenterOffset: actionButton.down ? 3 : 0
                            Canvas {
                                width: 36; height: 36
                                anchors.horizontalCenter: parent.horizontalCenter
                                visible: actionButton.bean
                                rotation: 32
                                onPaint: {
                                    const c = getContext("2d");
                                    c.reset(); c.fillStyle = Theme.text;
                                    c.beginPath(); c.ellipse(7, 2, 22, 32); c.fill();
                                    c.globalCompositeOperation = "destination-out";
                                    c.lineWidth = 2.5; c.beginPath(); c.moveTo(19, 1);
                                    c.bezierCurveTo(7, 14, 29, 20, 17, 35); c.stroke();
                                }
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                visible: !actionButton.bean
                                text: actionButton.modelData.icon
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 29
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: actionButton.modelData.label
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 11
                                font.bold: true
                            }
                        }

                        MouseArea {
                            id: buttonArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (actionButton.bean) {
                                    if (!popup.known || coffee.running) return;
                                    coffee.command = [popup.bin + "caffeinate", popup.caffeinated ? "off" : "on"];
                                    coffee.running = true;
                                    return;
                                }
                                if (actionButton.modelData.label === "Sleep" && coffee.running) return;
                                Quickshell.execDetached(actionButton.modelData.command);
                                popup.dismissed();
                            }
                        }
                    }
                }
            }
        }
    }
}
