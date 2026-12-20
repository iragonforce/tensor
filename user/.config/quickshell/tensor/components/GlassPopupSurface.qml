// Shared native optical body for expanded Tensor bar popovers.
// Reuses the exact ChromeEdge/GlassSheen implementations from the bar.
// No duplicate ScreencopyView: GPU-capture teardown in Quickshell 0.3.2
// previously crashed when terminating a preview instance.
import QtQuick
import "Stillwater.js" as Theme
import "Motion.js" as Motion
import "glass"

Rectangle {
    id: root
    property bool reduceMotion: false
    property real glassRadius: Theme.menuRadius

    radius: glassRadius
    color: Theme.frost
    border.width: 1
    border.color: Theme.brightRim
    clip: false

    // Replay on each popup mapping, not on changing telemetry.
    Connections {
        target: root.Window.window
        function onVisibleChanged() {
            if (root.Window.window && root.Window.window.visible && !root.reduceMotion)
                appear.restart();
        }
    }
    NumberAnimation {
        id: appear
        target: root
        property: "opacity"
        from: 0.55
        to: 1
        duration: Motion.quick
        easing.type: Easing.OutCubic
    }

    GlassSheen { radius: root.glassRadius }
    ChromeEdge {
        radius: root.glassRadius
        restIntensity: 0.82
        hoverIntensity: 1.0
        reduceMotion: root.reduceMotion
    }
}
