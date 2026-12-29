// PipeWire audio indicator replacing Waybar's audio icon + volume.
// The audio menu shares telemetry hover intent and keeps SwayOSD wheel controls.
import QtQuick
import "Stillwater.js" as Theme
import "Motion.js" as Motion
import QtQuick.Controls
import Quickshell
import Quickshell.Services.Pipewire
import "Icons.js" as Icons

Rectangle {
    id: root
    required property var dashboard
    readonly property bool pinnedHere: dashboard.pinned === audioPopup
    // Transparent inside the shared right-hand glass surface; collectors,
    // event handlers and popup behavior are otherwise unchanged.
    property bool glassEmbedded: false

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var audio: sink && sink.ready ? sink.audio : null
    readonly property string sinkName: sink ? (sink.name || "") : ""
    readonly property string sinkDescription: sink ? (sink.description || "") : ""
    readonly property int volumePercent: audio ? Math.round(audio.volume * 100) : 0
    readonly property bool muted: audio ? audio.muted : false

    // Preserve the overrides and classification from Waybar audio-status.sh.
    readonly property string friendlyName: {
        switch (root.sinkName) {
        case "alsa_output.usb-Generic_USB_Audio-00.HiFi__SPDIF__sink":
            return "Edifier";
        case "alsa_output.usb-Generic_USB_Audio-00.HiFi__Speaker__sink":
            return "Beyerdynamic";
        case "alsa_output.usb-beyerdynamic_GmbH___Co._KG_beyerdynamic_PRO_X_004900-00.analog-stereo":
            return "PRO X USB";
        default:
            return root.sinkDescription || "Audio";
        }
    }

    readonly property string kind: {
        var name = (root.sinkName + " " + root.friendlyName).toLowerCase();
        if (/headphone|headset|beyerdynamic/.test(name))
            return "headphones";
        if (/speaker|edifier|spdif|line out|analog-stereo/.test(name))
            return "speakers";
        return "audio";
    }

    readonly property string outputIcon: !audio || muted ? Icons.muted
                                       : kind === "headphones" ? Icons.headphones
                                       : kind === "speakers" ? Icons.speakers
                                       : Icons.volume

    DetailHover {
        id: audioHover
        blocking: false
        onSettledChanged: if (settled && !root.dashboard.pinned) root.dashboard.pinned = audioPopup
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.dashboard.pinned = audioPopup
    }

    implicitWidth: items.implicitWidth + (root.glassEmbedded ? 14 : 26)
    implicitHeight: 42
    radius: Theme.indicatorRadius
    color: root.glassEmbedded ? "transparent" : Theme.clear
    border.width: root.glassEmbedded ? 0 : 1
    border.color: Theme.indicatorRim

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink]
    }

    AudioMenu {
        id: audioPopup
        anchorItem: root
        visible: root.pinnedHere
    }

    Row {
        id: items
        anchors.centerIn: parent
        spacing: Theme.gapRow

        Item {
            id: iconLabel
            width: 20
            height: 26

            Image {
                id: buds
                anchors.centerIn: parent
                width: 20; height: 20
                sourceSize.width: 60; sourceSize.height: 60
                mipmap: true
                source: "../assets/device-airpods.svg"
                visible: !!root.audio && !root.muted && audioPopup.bluetoothSink
                    && audioPopup.wireless && status === Image.Ready
            }
            Text {
                anchors.centerIn: parent
                visible: !buds.visible
                text: root.outputIcon
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 18
            }

            MouseArea {
                id: iconArea
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                cursorShape: Qt.PointingHandCursor
                onClicked: function(mouse) {
                    if (mouse.button === Qt.MiddleButton)
                        Quickshell.execDetached([Quickshell.env("HOME") + "/.config/eww/scripts/audio-output.sh", "toggle"]);
                    else
                        root.dashboard.pinned = audioPopup;
                }

            }
        }

        Text {
            id: valueLabel
            // Shared line box: keep different font sizes vertically centered.
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: root.audio ? (root.volumePercent + "%") : "N/A"
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 12
            font.bold: true

            MouseArea {
                id: valueArea
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                cursorShape: Qt.PointingHandCursor
                onClicked: function(mouse) {
                    if (mouse.button === Qt.MiddleButton)
                        Quickshell.execDetached([Quickshell.env("HOME") + "/.config/eww/scripts/audio-output.sh", "toggle"]);
                    else
                        root.dashboard.pinned = audioPopup;
                }
                onWheel: function(wheel) {
                    if (!root.audio)
                        return;
                    if (wheel.angleDelta.y > 0)
                        Quickshell.execDetached(["swayosd-client", "--monitor", "DP-5", "--output-volume", "raise", "--max-volume", "100"]);
                    else if (wheel.angleDelta.y < 0)
                        Quickshell.execDetached(["swayosd-client", "--monitor", "DP-5", "--output-volume", "lower", "--max-volume", "100"]);
                    wheel.accepted = true;
                }

            }
        }
    }
}
