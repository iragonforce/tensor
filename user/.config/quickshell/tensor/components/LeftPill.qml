// One shared left-hand production pill, Arch logo plus active window.
// The tested logo and active-title components remain independently reusable.
import QtQuick
import "glass"

Rectangle {
    id: root

    signal powerMenuRequested()

    implicitWidth: contents.implicitWidth + 14
    implicitHeight: 42
    radius: 18
    color: "#80121821"
    border.width: 1
    border.color: "#62FFFFFF"


    GlassSheen { radius: root.radius }

    ChromeEdge {
        id: glassEdge
        radius: root.radius
        restIntensity: 0.82
        hoverIntensity: 1.0
    }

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
