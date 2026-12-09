// Native Quickshell power menu (preview only), preserving Eww's center position.
// HyprlandFocusGrab dismisses clicks outside the 430x150 hitbox without
// overlaying or intercepting the rest of the desktop.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

PanelWindow {
    id: popup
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

    implicitWidth: 430
    implicitHeight: 150
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    focusable: true

    HyprlandFocusGrab {
        windows: [popup]
        active: popup.visible
        onCleared: popup.dismissed()
    }

    Rectangle {
        id: menu
        anchors.fill: parent
        color: "#E6272C36"
        radius: 16
        border.width: 1
        border.color: "#59FFFFFF"
        focus: true

        Shortcut {
            sequence: "Escape"
            context: Qt.WindowShortcut
            enabled: popup.visible
            onActivated: popup.dismissed()
        }

        Column {
            anchors.centerIn: parent
            spacing: 12

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Power"
                color: "#EAF4FF"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 17
                font.bold: true
            }

            Row {
                spacing: 14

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

                        width: 83
                        height: 84
                        radius: 12
                        color: buttonArea.containsMouse ? "#3D4B60" : "#283443"
                        border.width: 1
                        border.color: "#4DFFFFFF"

                        Process {
                            id: invokeAction
                            command: actionButton.modelData.command
                        }

                        Column {
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: actionButton.modelData.icon
                                color: "#EAF4FF"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 25
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: actionButton.modelData.label
                                color: "#EAF4FF"
                                font.family: "JetBrainsMono Nerd Font"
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
