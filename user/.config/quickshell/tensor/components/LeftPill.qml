// One shared left-hand pill, matching Waybar's group/pill-left.
// The tested logo and active-title components remain independently reusable.
import QtQuick

Rectangle {
    id: root

    signal powerMenuRequested()

    implicitWidth: contents.implicitWidth + 14
    implicitHeight: 42
    radius: 16
    color: "#33BEBEBE"
    border.width: 1
    border.color: "#29FFFFFF"

    Row {
        id: contents
        anchors.centerIn: parent
        spacing: 0

        ArchLogo {
            embedded: true
            onPowerMenuRequested: root.powerMenuRequested()
        }

        ActiveWindow {
            embedded: true
        }
    }
}
