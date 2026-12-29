// Native Stillwater audio panel: larger, same optical rim as the Tensor bar.
// Hover keeps keyboard focus with the application; explicit clicks can grab it.
import QtQuick
import "Motion.js" as Motion
import "Stillwater.js" as Theme
import QtQuick.Controls
import Quickshell
import Quickshell.Io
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

    property var stateInfo: ({})
    property string issue: ""
    readonly property bool connecting: control.running && control.command[3] === "airpods"
    property int bits: 0
    property int rate: 0
    property string codec: ""
    readonly property bool wireless: stateInfo.active === "airpods"
    readonly property bool wired: ["phones", "speakers"].includes(stateInfo.active)
    readonly property bool changed: wireless ? codec !== stateInfo.codec
        : wired && bits > 0 && rate > 0 && (bits !== stateInfo.bits || rate !== stateInfo.rate)
    function request(args) {
        if (control.running) return;
        issue = "";
        control.queriedSink = popup.sink;
        control.command = ["python3", Quickshell.env("HOME") + "/.config/quickshell/tensor/scripts/stillwater-audio.py"].concat(args);
        control.running = true;
    }
    onVisibleChanged: if (visible) request(["status"])
    // The compact bar also needs the verified model for renamed Bluetooth
    // outputs. Forget the old route immediately, even with this menu closed.
    readonly property bool bluetoothSink: !!sink && (sink.name || "").startsWith("bluez_")
    onSinkChanged: {
        stateInfo = {};
        refresh.restart();
    }
    onBluetoothSinkChanged: if (bluetoothSink) refresh.restart()
    // Refresh on a device hotplug, not on every volume update.
    readonly property int nodeCount: Pipewire.nodes.values.length
    onNodeCountChanged: if (visible && !changed) refresh.restart()
    Timer {
        id: refresh
        interval: Motion.deliberate
        onTriggered: {
            if (!popup.visible && !popup.bluetoothSink) return;
            if (control.running) restart();
            else popup.request(["status"]);
        }
    }
    Process {
        id: control
        property var queriedSink: null

        stdout: StdioCollector {
            onStreamFinished: {
                if (control.command[2] === "status" && control.queriedSink !== popup.sink) return;
                try {
                    const result = JSON.parse(text);
                    if (result.error) { popup.issue = result.error; return; }
                    popup.stateInfo = result;
                    popup.bits = result.bits;
                    popup.rate = result.rate;
                    popup.codec = result.codec;
                } catch (e) { popup.issue = "Audio status unavailable"; }
            }
        }
    }

    function setVolume(value) {
        if (!popup.audio)
            return;
        const percent = Math.max(0, Math.min(100, Math.round(value * 100)));
        Quickshell.execDetached(["pactl", "set-sink-volume", "@DEFAULT_SINK@",
                                  percent + "%"]);
    }

    grabFocus: false
    color: "transparent"
    anchor.item: popup.anchorItem
    anchor.edges: Edges.Bottom | Edges.Right
    anchor.gravity: Edges.Bottom | Edges.Left
    anchor.margins.bottom: Theme.popupGap
    implicitWidth: 540
    implicitHeight: content.implicitHeight + 2 * Theme.gapWide

    BackgroundEffect.blurRegion: Region { item: glassCard }

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource]
    }

    GlassPopupSurface {
        id: glassCard
        anchors.fill: parent
        focus: true
        Shortcut {
            sequence: "Escape"
            context: Qt.WindowShortcut
            enabled: popup.visible
            onActivated: popup.anchorItem.dashboard.dismiss()
        }

        Column {
            id: content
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
                    text: popup.wireless ? "AirPods" : popup.sink ? (popup.sink.description || popup.sink.name || "Audio output")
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
                          route: "phones", symbol: "󰋋" },
                        { title: "Edifier", subtitle: "Speakers",
                          route: "speakers", symbol: "󰓃" },
                        { title: "AirPods", subtitle: "Bluetooth", route: "airpods", symbol: "󰋋" }
                    ]
                    delegate: Rectangle {
                        id: deviceTile
                        required property var modelData
                        width: (glassCard.width - 2 * Theme.gapWide - 2 * Theme.gapGroup) / 3
                        height: 98
                        radius: Theme.controlRadius
                        Behavior on color { ColorAnimation { duration: Motion.quick } }
                        readonly property bool active: popup.stateInfo.active === modelData.route
                        readonly property bool connected: (popup.stateInfo.available || []).includes(modelData.route)
                        readonly property bool airpods: modelData.route === "airpods"
                        opacity: connected || airpods ? 1 : 0.55
                        color: active ? Theme.hover
                                      : tileHover.containsMouse ? Theme.control : Theme.deviceFill
                        border.width: 1
                        border.color: active ? Theme.selectedRim : Theme.buttonRim

                        Column {
                            anchors.centerIn: parent
                            spacing: Theme.gapStack
                            Image {
                                id: buds
                                anchors.horizontalCenter: parent.horizontalCenter
                                visible: deviceTile.airpods && status === Image.Ready
                                source: deviceTile.airpods ? "../assets/device-airpods.svg" : ""
                                width: 29; height: 29
                                sourceSize.width: 87; sourceSize.height: 87
                                mipmap: true
                            }
                            Text {
                                visible: !buds.visible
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
                                text: deviceTile.airpods && popup.connecting ? "Connecting…"
                                    : deviceTile.connected ? deviceTile.modelData.subtitle
                                    : deviceTile.airpods ? "Connect" : "Unavailable"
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
                            enabled: (deviceTile.connected || deviceTile.airpods) && !control.running
                            onClicked: popup.request(["select", deviceTile.modelData.route])
                        }
                    }
                }
            }

            Column {
                width: parent.width
                spacing: Theme.gapSmall
                Text {
                    text: popup.connecting ? "Connecting to AirPods…" : control.running ? "Updating audio…" : popup.issue || (popup.wireless
                        ? "AIRPODS  ·  " + String(popup.stateInfo.codec).toUpperCase().replace("_", "-") + "    /    AAC music  ·  mSBC calls"
                        : popup.wired ? "OUTPUT PCM  ·  " + popup.stateInfo.bits + " bit  /  " + (popup.stateInfo.rate / 1000) + " kHz"
                        : "Choose an available output")
                    font.family: Theme.font
                    font.pixelSize: 12
                    color: Theme.accent
                }
                QualityRow {
                    width: parent.width
                    visible: popup.wireless || popup.wired
                    choices: popup.wireless ? (popup.stateInfo.codecs || []) : popup.stateInfo.active === "phones" ? [16, 24, 32] : [16]
                    current: popup.wireless ? popup.codec : popup.bits
                    unit: popup.wireless ? "codec" : "bit"
                    onPicked: value => { if (popup.wireless) popup.codec = value; else popup.bits = value; }
                }
                QualityRow {
                    visible: popup.wired
                    width: parent.width
                    choices: popup.stateInfo.rates || []
                    current: popup.rate
                    unit: "kHz"
                    onPicked: value => popup.rate = value
                }
                Rectangle {
                    height: 32
                    width: parent.width
                    radius: Theme.iconRadius
                    color: applyHit.containsMouse ? Theme.hover : Theme.control
                    Text {
                        anchors.centerIn: parent
                        text: popup.wireless ? "Apply codec  ·  call modes use mono audio" : "Apply format  ·  briefly interrupts audio"
                        font.family: Theme.font
                        font.pixelSize: 11
                        color: applyHit.enabled ? Theme.accent : Theme.secondary
                    }
                    MouseArea {
                        id: applyHit
                        anchors.fill: parent
                        enabled: popup.changed && !control.running
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: popup.request(popup.wireless ? ["codec", popup.codec]
                            : ["pcm", popup.stateInfo.active, String(popup.bits), String(popup.rate)])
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
        }
    }
}
