// Native Quickshell power menu (preview only), preserving Eww's center position.
// HyprlandFocusGrab dismisses clicks outside the 430x150 hitbox without
// overlaying or intercepting the rest of the desktop.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland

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
        // Upstream glass: actual screen-sampled rim refraction, not only the edge glow.
        opticalName: "powermenu"
        opticalScreen: popup.screen
        opticalCaptureEnabled: popup.visible
        opticalLive: true
        opticalWindowX: Math.round((popup.screen.width - popup.implicitWidth) / 2)
        opticalWindowY: Math.round((popup.screen.height - popup.implicitHeight) / 2)
        focus: true

        Shortcut {
            sequence: "Escape"
            context: Qt.WindowShortcut
            enabled: popup.visible
            onActivated: popup.dismissed()
        }

        Column {
            anchors.centerIn: parent
            spacing: 16

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Power"
                color: "#EAF4FF"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 20
                font.bold: true
            }

            Row {
                spacing: 17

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
                                font.pixelSize: 29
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
