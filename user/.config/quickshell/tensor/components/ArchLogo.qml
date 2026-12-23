// Arch logo: user-preferred left/middle click toggles the power menu.
// The menu is provided by a centered Quickshell PanelWindow.
import QtQuick
import "Stillwater.js" as Theme

Rectangle {
    id: root
    // Hide standalone background when hosted by LeftPill.
    property bool embedded: false
    signal powerMenuRequested()

    implicitWidth: logo.implicitWidth + (embedded ? 14 : 26)
    implicitHeight: 42
    radius: embedded ? 0 : Theme.indicatorRadius
    color: embedded ? "transparent" : Theme.clear
    border.width: embedded ? 0 : 1
    border.color: Theme.indicatorRim

    Text {
        id: logo
        anchors.centerIn: parent
        text: "󰣇"
        font.family: Theme.font
        font.pixelSize: 26
        color: Theme.text
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            root.powerMenuRequested();
        }
    }
}
