// Native Stillwater audio panel: larger, same optical rim as the Tensor bar.
// Preserve reactive PipeWire status, existing SwayOSD wheel controls and
// Eww audio-menu as an explicit advanced-mixer fallback.
import QtQuick
import "Motion.js" as Motion
import "Stillwater.js" as Theme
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
    anchor.margins.bottom: Theme.popupGap
    implicitWidth: 540
    implicitHeight: 520

    BackgroundEffect.blurRegion: Region { item: glassCard }

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource]
    }

    GlassPopupSurface {
        id: glassCard
        anchors.fill: parent

        Column {
            anchors.fill: parent
            anchors.margins: Theme.gapWide
            spacing: Theme.gapAction

            Row {
                width: parent.width
                Text {
                    text: "AUDIO"
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 18
                    font.bold: true
                }
                Item { width: Math.max(0, parent.width - 235); height: 1 }
                Text {
                    text: "ESC / click outside"
                    color: Theme.secondary
                    font.family: Theme.font
                    font.pixelSize: 10
                }
            }
            Rectangle { width: parent.width; height: 1; color: Theme.divider }

            Column {
                width: parent.width
                spacing: Theme.gapSmall
                Text {
                    text: "DEFAULT OUTPUT"
                    color: Theme.accent
                    font.family: Theme.font
                    font.pixelSize: 12
                    font.bold: true
                }
                Text {
                    width: parent.width
                    text: popup.sink ? (popup.sink.description || popup.sink.name || "Audio output")
                                     : "No connected output"
                    color: Theme.text
                    elide: Text.ElideRight
                    font.family: Theme.font
                    font.pixelSize: 13
                }
                Row {
                    width: parent.width
                    spacing: Theme.gapSection
                    Text {
                        width: 74
                        text: popup.audio && popup.audio.muted ? "MUTED" : popup.volumePercent + "%"
                        color: Theme.text
                        font.family: Theme.font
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
                        radius: Theme.controlRadius
                        Behavior on color { ColorAnimation { duration: Motion.quick } }
                        color: muteHit.containsMouse ? Theme.hover : Theme.control
                        border.width: 1
                        border.color: Theme.audioRim
                        Text {
                            anchors.centerIn: parent
                            text: popup.audio && popup.audio.muted ? "Unmute" : "Mute"
                            font.family: Theme.font
                            font.pixelSize: 11
                            color: Theme.text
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

            Rectangle { width: parent.width; height: 1; color: Theme.divider }

            Text {
                text: "OUTPUT DEVICE"
                color: Theme.accent
                font.family: Theme.font
                font.pixelSize: 12
                font.bold: true
            }

            Row {
                width: parent.width
                spacing: Theme.gapGroup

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
                        radius: Theme.controlRadius
                        Behavior on color { ColorAnimation { duration: Motion.quick } }
                        readonly property bool active: popup.sink
                            && popup.sink.name === modelData.sinkName
                        color: active ? Theme.hover
                                      : tileHover.containsMouse ? Theme.control : Theme.deviceFill
                        border.width: 1
                        border.color: active ? Theme.selectedRim : Theme.buttonRim

                        Column {
                            anchors.centerIn: parent
                            spacing: Theme.gapStack
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: deviceTile.modelData.symbol
                                font.family: Theme.font
                                font.pixelSize: 25
                                color: Theme.text
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: deviceTile.modelData.title
                                font.family: Theme.font
                                font.pixelSize: 13
                                font.bold: true
                                color: Theme.text
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: deviceTile.modelData.subtitle
                                font.family: Theme.font
                                font.pixelSize: 11
                                color: Theme.secondary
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

            Rectangle { width: parent.width; height: 1; color: Theme.divider }

            Row {
                width: parent.width
                spacing: Theme.gapGroup
                Text {
                    width: 153
                    text: "MICROPHONE"
                    color: Theme.secondary
                    font.family: Theme.font
                    font.pixelSize: 12
                    verticalAlignment: Text.AlignVCenter
                    height: 32
                }
                Text {
                    width: 185
                    text: popup.source ? (popup.source.description || "Default input") : "Not available"
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 11
                    elide: Text.ElideRight
                    verticalAlignment: Text.AlignVCenter
                    height: 32
                }
                Rectangle {
                    width: 105
                    height: 32
                    radius: Theme.controlRadius
                    Behavior on color { ColorAnimation { duration: Motion.quick } }
                    color: micHit.containsMouse ? Theme.hover : Theme.control
                    border.width: 1
                    border.color: Theme.micRim
                    Text {
                        anchors.centerIn: parent
                        text: popup.mic && popup.mic.muted ? "Unmute mic" : "Mute mic"
                        color: Theme.text
                        font.family: Theme.font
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

            Rectangle { width: parent.width; height: 1; color: Theme.divider }
            Rectangle {
                width: parent.width
                height: 36
                radius: Theme.controlRadius
                Behavior on color { ColorAnimation { duration: Motion.quick } }
                color: legacyHit.containsMouse ? Theme.hover : Theme.control
                border.width: 1
                border.color: Theme.secondaryRim
                Text {
                    anchors.centerIn: parent
                    text: "Open advanced mixer (existing Eww menu)"
                    color: Theme.secondary
                    font.family: Theme.font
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
