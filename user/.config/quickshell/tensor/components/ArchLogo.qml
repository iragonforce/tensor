// Arch logo: matches Waybar custom/arch right/middle click behaviour.
// Preview-only: its Eww power menu remains managed by the existing daemon.
import QtQuick
import Quickshell.Io

Rectangle {
    id: root
    implicitWidth: logo.implicitWidth + 26
    implicitHeight: 42
    radius: 16
    color: "#33BEBEBE"       // rgba(190, 190, 190, 0.20)
    border.width: 1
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
        acceptedButtons: Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (!togglePowerMenu.running)
                togglePowerMenu.running = true;
        }
    }
}
