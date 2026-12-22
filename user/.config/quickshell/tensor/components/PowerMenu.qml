// Centered power menu with its own compositor lens.
// HyprlandFocusGrab dismisses clicks outside the 430x150 hitbox without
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

    screen: modelData

    anchors {
        top: true
        left: true
    }

    margins {
        top: Math.round((popup.screen.height - popup.implicitHeight) / 2)
        left: Math.round((popup.screen.width - popup.implicitWidth) / 2)
    }

    implicitWidth: 560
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
                        { "icon": "", "label": "Sleep", "command": ["systemctl", "suspend"] }
                    ]

                    delegate: Rectangle {
                        id: actionButton
                        required property var modelData

                        width: 115
                        height: 108
                        radius: Theme.controlRadius
                        color: buttonArea.containsMouse ? Theme.hover : Theme.control
                        Behavior on color { ColorAnimation { duration: Motion.quick } }
                        border.width: 1
                        border.color: Theme.buttonRim

                        Process {
                            id: invokeAction
                            command: actionButton.modelData.command
                        }

                        Column {
                            anchors.centerIn: parent
                            spacing: Theme.gapCompact

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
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
                                popup.dismissed();
                                if (!invokeAction.running)
                                    invokeAction.running = true;
                            }
                        }
                    }
                }
            }
        }
    }
}
