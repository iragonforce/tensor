//@ pragma UseQApplication
// Isolated, read-only optics experiment. Runs alongside production bar.
// Test the *same* GlassPopupSurface as the staged native audio/telemetry menus.
import Quickshell
import Quickshell.Wayland
import QtQuick
import "../../user/.config/quickshell/tensor/components"

Scope {
    Variants {
        model: Quickshell.screens.filter(screen => screen.name === "DP-5")

        PanelWindow {
            id: launch
            required property var modelData
            screen: modelData

            anchors { top: true; right: true }
            margins { top: 70; right: 26 }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            focusable: false
            implicitWidth: 62
            implicitHeight: 46

            Rectangle {
                id: trigger
                anchors.fill: parent
                radius: 13
                color: "#75303A48"
                border.width: 1
                border.color: "#70FFFFFF"

                Text {
                    anchors.centerIn: parent
                    text: "GLASS"
                    font.pixelSize: 11
                    font.bold: true
                    color: "#F1F6F8"
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: optPopup.visible = !optPopup.visible
                }
            }

            PopupWindow {
                id: optPopup
                anchor.item: trigger
                anchor.edges: Edges.Bottom | Edges.Right
                anchor.gravity: Edges.Bottom | Edges.Left
                anchor.margins.bottom: 12
                visible: true
                grabFocus: false
                color: "transparent"
                implicitWidth: 540
                implicitHeight: 490

                BackgroundEffect.blurRegion: Region { item: opticalCard }

                onVisibleChanged: {
                    if (visible) Qt.callLater(() => {
                        const at = opticalCard.mapToGlobal(0, 0);
                        console.info("popup-glass-test:",
                                     "screen", optPopup.screen ? optPopup.screen.name : "none",
                                     "global", at.x, at.y,
                                     "local", opticalCard.opticalWindowX,
                                              opticalCard.opticalWindowY);
                    });
                }

                GlassPopupSurface {
                    id: opticalCard
                    anchors.fill: parent
                    glassRadius: 24
                    opticalName: "experimental-popup"
                    opticalScreen: optPopup.screen
                    opticalCaptureEnabled: optPopup.visible
                    opticalLive: true
                    opticalWindowX: {
                        void optPopup.visible; void optPopup.width;
                        const p = opticalCard.mapToGlobal(0, 0);
                        return p.x - (optPopup.screen ? optPopup.screen.x : 0);
                    }
                    opticalWindowY: {
                        void optPopup.visible; void optPopup.height;
                        const p = opticalCard.mapToGlobal(0, 0);
                        return p.y - (optPopup.screen ? optPopup.screen.y : 0);
                    }

                    Column {
                        anchors.fill: parent
                        anchors.margins: 28
                        spacing: 22
                        Text {
                            text: "TRUE SCREEN-SAMPLED GLASS"
                            font.pixelSize: 17
                            font.bold: true
                            color: "#F1F6F8"
                        }
                        Text {
                            width: parent.width
                            wrapMode: Text.WordWrap
                            text: "The rim is refracted through the live DP-5 screen capture. " +
                                  "The centre requests blur from Hyprland's background-effect protocol. " +
                                  "The GLASS button toggles this popup without touching the production bar."
                            font.pixelSize: 13
                            color: "#C2CCD3"
                        }
                        Rectangle { height: 1; width: parent.width; color: "#35FFFFFF" }
                        Text {
                            text: "Audio      Beyerdynamic"
                            color: "#F1F6F8"
                            font.pixelSize: 16
                        }
                        Text {
                            text: "Volume     48%"
                            color: "#F1F6F8"
                            font.pixelSize: 20
                        }
                        Rectangle {
                            width: parent.width
                            height: 10
                            radius: 5
                            color: "#33445566"
                            Rectangle {
                                width: parent.width * 0.48
                                height: parent.height
                                radius: 5
                                color: "#A8D8D2"
                            }
                        }
                        Row {
                            spacing: 12
                            Repeater {
                                model: ["Beyerdynamic", "Edifier"]
                                delegate: Rectangle {
                                    required property string modelData
                                    width: 220; height: 88
                                    radius: 14
                                    color: "#25192736"
                                    border.width: 1
                                    border.color: "#70FFFFFF"
                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData
                                        font.pixelSize: 14
                                        color: "#F1F6F8"
                                    }
                                }
                            }
                        }
                        Text {
                            width: parent.width
                            text: "Demo only: no volume or output device changes"
                            color: "#A8D8D2"
                            font.pixelSize: 12
                        }
                    }
                }
            }
        }
    }
}
