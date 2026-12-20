// Shared native optical body for expanded Tensor bar popovers.
// Reuses the exact ChromeEdge/GlassSheen implementations from the bar.
// No duplicate ScreencopyView: GPU-capture teardown in Quickshell 0.3.2
// previously crashed when terminating a preview instance.
import QtQuick
import "glass"

Rectangle {
    id: root
    property bool reduceMotion: false
    property real glassRadius: 22

    radius: glassRadius
    color: "#A8121821"
    border.width: 1
    border.color: "#70FFFFFF"
    clip: false

    GlassSheen { radius: root.glassRadius }
    ChromeEdge {
        radius: root.glassRadius
        restIntensity: 0.82
        hoverIntensity: 1.0
        reduceMotion: root.reduceMotion
    }
}
