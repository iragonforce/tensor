// Arch logo: user-preferred left/middle click toggles the Eww power menu.
// Preview-only: its Eww power menu remains managed by the existing daemon.
import QtQuick
import Quickshell.Io

Rectangle {
    id: root
    // Hide standalone background when hosted by LeftPill.
    property bool embedded: false

    implicitWidth: logo.implicitWidth + 26
    implicitHeight: 42
    radius: embedded ? 0 : 16
    color: embedded ? "transparent" : "#33BEBEBE"
    border.width: embedded ? 0 : 1
    border.color: "#29FFFFFF"

    Text {
        id: logo
        anchors.centerIn: parent
        text: "󰣇"
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 26
        color: "#EAF4FF"
    }

    Process {
        id: togglePowerMenu
        command: ["eww", "open", "--toggle", "powermenu"]
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (!togglePowerMenu.running)
                togglePowerMenu.running = true;
        }
    }
}
