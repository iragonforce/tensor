// PipeWire audio indicator replacing Waybar's audio icon + volume.
// Reads the default sink reactively; retains existing Eww and SwayOSD actions.
import QtQuick
import "Stillwater.js" as Theme
import QtQuick.Controls
import Quickshell
import Quickshell.Services.Pipewire
import "Icons.js" as Icons

Rectangle {
    id: root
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

    readonly property string statusTooltip: !audio ? "Audio unavailable"
        : "Default output: " + root.friendlyName
          + "\nClick: choose headphones or speakers"

    implicitWidth: items.implicitWidth + (root.glassEmbedded ? 14 : 26)
    implicitHeight: 42
    radius: Theme.indicatorRadius
    color: root.glassEmbedded ? "transparent" : Theme.clear
    border.width: root.glassEmbedded ? 0 : 1
    border.color: Theme.indicatorRim

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink]
    }

    // Native glass menu takes over ordinary clicks; Eww remains available
    // through the explicit Advanced mixer action inside that menu.
    AudioMenu {
        id: audioPopup
        anchorItem: root
    }

    Row {
        id: items
        anchors.centerIn: parent
        spacing: Theme.gapRow

        Text {
            id: iconLabel
            // Shared line box: keep different font sizes vertically centered.
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: root.outputIcon
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 18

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
                        audioPopup.visible = !audioPopup.visible;
                }

                ToolTip.visible: containsMouse
                ToolTip.delay: 600
                ToolTip.text: root.statusTooltip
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
                        audioPopup.visible = !audioPopup.visible;
                }
                onWheel: function(wheel) {
                    if (!root.audio)
                        return;
                    if (wheel.angleDelta.y > 0)
                        Quickshell.execDetached(["swayosd-client", "--output-volume", "raise", "--max-volume", "100"]);
                    else if (wheel.angleDelta.y < 0)
                        Quickshell.execDetached(["swayosd-client", "--output-volume", "lower", "--max-volume", "100"]);
                    wheel.accepted = true;
                }

                ToolTip.visible: containsMouse
                ToolTip.delay: 600
                ToolTip.text: root.statusTooltip
            }
        }
    }
}
