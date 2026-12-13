// One shared left-hand production pill, Arch logo plus active window.
// The tested logo and active-title components remain independently reusable.
import QtQuick
import "glass"

Rectangle {
    id: root

    signal powerMenuRequested()
    property var glassScreen: null
    property real glassWindowX: 8
    property real glassWindowY: 8

    implicitWidth: contents.implicitWidth + 14
    implicitHeight: 42
    radius: 16
    color: "#130D151E"
    border.width: 1
    border.color: "#62FFFFFF"

    Refraction {
        surfaceName: "leftpill"
        target: root
        screen: root.glassScreen
        windowX: root.glassWindowX
        windowY: root.glassWindowY
        radius: root.radius
        captureEnabled: glassEdge.hovered
    }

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
