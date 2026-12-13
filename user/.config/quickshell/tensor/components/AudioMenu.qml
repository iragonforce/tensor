// Native Stillwater audio panel: larger, same optical rim as the Tensor bar.
// Preserve reactive PipeWire status, existing SwayOSD wheel controls and
// Eww audio-menu as an explicit advanced-mixer fallback.
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Wayland

PopupWindow {
    id: popup

    property var anchorItem: null
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var audio: sink && sink.ready ? sink.audio : null
    readonly property var mic: source && source.ready ? source.audio : null
    readonly property int volumePercent: audio ? Math.round(audio.volume * 100) : 0

    readonly property string headphoneSink:
        "alsa_output.usb-Generic_USB_Audio-00.HiFi__Speaker__sink"
    readonly property string speakerSink:
        "alsa_output.usb-Generic_USB_Audio-00.HiFi__SPDIF__sink"

    function selectOutput(name) {
        // Whitelisted sink identifiers only; migrate existing streams like the
        // original GTK chooser. No dynamic command is accepted from users.
        if (name !== headphoneSink && name !== speakerSink)
            return;
        const command = "sink=" + name +
            '; pactl set-default-sink "$sink" && ' +
            'pactl list short sink-inputs | while read -r id rest; do ' +
            'pactl move-sink-input "$id" "$sink" || true; done';
        Quickshell.execDetached(["bash", "-lc", command]);
    }

    function setVolume(value) {
        if (!popup.audio)
            return;
        const percent = Math.max(0, Math.min(100, Math.round(value * 100)));
        Quickshell.execDetached(["pactl", "set-sink-volume", "@DEFAULT_SINK@",
                                  percent + "%"]);
    }

    visible: false
    grabFocus: true
    color: "transparent"
    anchor.item: popup.anchorItem
    anchor.edges: Edges.Bottom | Edges.Right
    anchor.gravity: Edges.Bottom | Edges.Left
    anchor.margins.bottom: 10
    implicitWidth: 540
    implicitHeight: 520

    BackgroundEffect.blurRegion: Region { item: glassCard }

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource]
    }

    GlassPopupSurface {
        id: glassCard
        anchors.fill: parent
        // Upstream glass: actual screen-sampled rim refraction, not only the edge glow.
        opticalName: "audiomenu"
        opticalScreen: popup.screen
        opticalCaptureEnabled: popup.visible
        opticalLive: true
        opticalWindowX: {
            void popup.visible; void popup.width;
            const p = glassCard.mapToGlobal(0, 0);
            return p.x - (popup.screen ? popup.screen.x : 0);
        }
        opticalWindowY: {
            void popup.visible; void popup.height;
            const p = glassCard.mapToGlobal(0, 0);
            return p.y - (popup.screen ? popup.screen.y : 0);
        }
        glassRadius: 24

        Column {
            anchors.fill: parent
            anchors.margins: 24
            spacing: 17

            Row {
                width: parent.width
                Text {
                    text: "AUDIO"
                    color: "#F1F6F8"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 18
                    font.bold: true
                }
                Item { width: Math.max(0, parent.width - 235); height: 1 }
                Text {
                    text: "ESC / click outside"
                    color: "#AABACB"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 10
                }
            }
            Rectangle { width: parent.width; height: 1; color: "#3FFFFFFF" }

            Column {
                width: parent.width
                spacing: 8
                Text {
                    text: "DEFAULT OUTPUT"
                    color: "#A8D8D2"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 12
                    font.bold: true
                }
                Text {
                    width: parent.width
                    text: popup.sink ? (popup.sink.description || popup.sink.name || "Audio output")
                                     : "No connected output"
                    color: "#F1F6F8"
                    elide: Text.ElideRight
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 13
                }
                Row {
                    width: parent.width
                    spacing: 16
                    Text {
                        width: 74
                        text: popup.audio && popup.audio.muted ? "MUTED" : popup.volumePercent + "%"
                        color: "#F1F6F8"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 22
                        font.bold: true
                    }
                    Slider {
                        id: volume
                        width: parent.width - 166
                        height: 36
                        from: 0
                        to: 1
                        stepSize: 0.01
                        enabled: !!popup.audio
                        value: popup.audio ? Math.max(0, Math.min(1, popup.audio.volume)) : 0
                        onMoved: popup.setVolume(value)
                    }
                    Rectangle {
                        width: 60
                        height: 36
                        radius: 11
                        color: muteHit.containsMouse ? "#338FAAC2" : "#24405260"
                        border.width: 1
                        border.color: "#60FFFFFF"
                        Text {
                            anchors.centerIn: parent
                            text: popup.audio && popup.audio.muted ? "Unmute" : "Mute"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                            color: "#F1F6F8"
                        }
                        MouseArea {
                            id: muteHit
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Quickshell.execDetached(
                                ["pactl", "set-sink-mute", "@DEFAULT_SINK@", "toggle"])
                        }
                    }
                }
            }

            Rectangle { width: parent.width; height: 1; color: "#3FFFFFFF" }

            Text {
                text: "OUTPUT DEVICE"
                color: "#A8D8D2"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 12
                font.bold: true
            }

            Row {
                width: parent.width
                spacing: 12

                Repeater {
                    model: [
                        { title: "Beyerdynamic", subtitle: "Headphones",
                          sinkName: popup.headphoneSink, symbol: "󰋋" },
                        { title: "Edifier", subtitle: "Speakers",
                          sinkName: popup.speakerSink, symbol: "󰓃" }
                    ]
                    delegate: Rectangle {
                        id: deviceTile
                        required property var modelData
                        width: (glassCard.width - 60) / 2
                        height: 98
                        radius: 15
                        readonly property bool active: popup.sink
                            && popup.sink.name === modelData.sinkName
                        color: active ? "#36A8D8D2"
                                      : tileHover.containsMouse ? "#253F5C73" : "#1A293A4A"
                        border.width: 1
                        border.color: active ? "#C0A8D8D2" : "#4DFFFFFF"

                        Column {
                            anchors.centerIn: parent
                            spacing: 5
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: deviceTile.modelData.symbol
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 25
                                color: "#F1F6F8"
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: deviceTile.modelData.title
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                                font.bold: true
                                color: "#F1F6F8"
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: deviceTile.modelData.subtitle
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 11
                                color: "#C2CCD3"
                            }
                        }
                        MouseArea {
                            id: tileHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: popup.selectOutput(deviceTile.modelData.sinkName)
                        }
                    }
                }
            }

            Rectangle { width: parent.width; height: 1; color: "#3FFFFFFF" }

            Row {
                width: parent.width
                spacing: 12
                Text {
                    width: 153
                    text: "MICROPHONE"
                    color: "#C2CCD3"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 12
                    verticalAlignment: Text.AlignVCenter
                    height: 32
                }
                Text {
                    width: 185
                    text: popup.source ? (popup.source.description || "Default input") : "Not available"
                    color: "#F1F6F8"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                    elide: Text.ElideRight
                    verticalAlignment: Text.AlignVCenter
                    height: 32
                }
                Rectangle {
                    width: 105
                    height: 32
                    radius: 10
                    color: micHit.containsMouse ? "#338FAAC2" : "#24405260"
                    border.width: 1
                    border.color: "#50FFFFFF"
                    Text {
                        anchors.centerIn: parent
                        text: popup.mic && popup.mic.muted ? "Unmute mic" : "Mute mic"
                        color: "#F1F6F8"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 11
                    }
                    MouseArea {
                        id: micHit
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Quickshell.execDetached(
                            ["pactl", "set-source-mute", "@DEFAULT_SOURCE@", "toggle"])
                    }
                }
            }

            Rectangle { width: parent.width; height: 1; color: "#3FFFFFFF" }
            Rectangle {
                width: parent.width
                height: 36
                radius: 11
                color: legacyHit.containsMouse ? "#28465F73" : "#18283848"
                border.width: 1
                border.color: "#42FFFFFF"
                Text {
                    anchors.centerIn: parent
                    text: "Open advanced mixer (existing Eww menu)"
                    color: "#C2CCD3"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                }
                MouseArea {
                    id: legacyHit
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        popup.visible = false;
                        Quickshell.execDetached(["eww", "open", "--toggle", "audio-menu"]);
                    }
                }
            }
        }
    }
}
