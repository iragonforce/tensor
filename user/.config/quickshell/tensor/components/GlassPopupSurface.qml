// Shared popover material using the same *actual* optical shader as the bar.
// ChromeEdge alone is not refraction: Refraction below performs on-demand
// DPMS-gated ScreencopyView sampling with the proven rim-only shader.
// For the central backdrop, Quickshell BackgroundEffect still requests the
// Hyprland blur pass; that compositor effect must be tested independently.
// Keep this opt-in until the isolated popup proves capture and position.
import QtQuick
import "glass"

Rectangle {
    id: root
    property bool reduceMotion: false
    property real glassRadius: 23

    // Screen-local location of this surface, not the main top-bar position.
    property var opticalScreen: null
    property real opticalWindowX: 0
    property real opticalWindowY: 0
    property string opticalName: "popup"
    property bool opticalCaptureEnabled: false
    // The upstream "screen" material captures continuously while open.
    // Start with one frame per opening on the RTX 5070, and allow a separate
    // foreground preview to test the more expensive live mode explicitly.
    property bool opticalLive: false

    radius: glassRadius
    color: "#94121E2B"
    border.width: 1
    border.color: "#70FFFFFF"
    clip: false

    Refraction {
        target: root
        screen: root.opticalScreen
        surfaceName: root.opticalName
        windowX: root.opticalWindowX
        windowY: root.opticalWindowY
        radius: root.glassRadius
        enableSurface: root.opticalCaptureEnabled
        captureEnabled: root.opticalCaptureEnabled && root.opticalLive
    }
    GlassSheen { radius: root.glassRadius }
    ChromeEdge {
        radius: root.glassRadius
        restIntensity: 0.82
        hoverIntensity: 1.0
        reduceMotion: root.reduceMotion
    }
}
