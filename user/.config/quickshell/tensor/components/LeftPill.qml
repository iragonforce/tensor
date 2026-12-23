// One shared left-hand production pill, Arch logo plus active window.
// The tested logo and active-title components remain independently reusable.
import QtQuick
import "Stillwater.js" as Theme
import "glass"

Rectangle {
    id: root

    signal powerMenuRequested()

    implicitWidth: contents.implicitWidth + 22
    implicitHeight: 42
    radius: Theme.panelRadius
    color: Theme.clear
    border.width: 1
    border.color: Theme.rim


    GlassSheen { radius: root.radius }

    ChromeEdge {
        id: glassEdge
        radius: root.radius
        restIntensity: 0.82
        hoverIntensity: 1.0
    }

    Row {
        id: contents
        anchors.left: parent.left
        anchors.leftMargin: 7
        anchors.verticalCenter: parent.verticalCenter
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
