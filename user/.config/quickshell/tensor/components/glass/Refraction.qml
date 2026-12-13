// Adapted from sudarshanmg/liquid-glass quickshell/components/Refraction.qml
// Original GLSL and .qsb are unchanged (MIT license in LICENSE-upstream.txt).
// Tensor variant: capture one *still frame* when DP-5 is awake and first
// displayed, use live screencopy ONLY while hovered; stop all capture at DPMS
// off so it cannot continually wake the RTX 5070 during visual standby.
import QtQuick
import Quickshell.Wayland
import Quickshell.Hyprland

Item {
    id: root
    anchors.fill: parent

    required property Item target
    property var screen: null
    property string surfaceName: "unnamed"
    property bool enableSurface: true // disable duplicate capture inside the right capsule
    property bool captureEnabled: false // live only on hovered pills
    property real radius: 16
    property real strength: 1
    property real windowX: 0
    property real windowY: 0

    readonly property var monitor: root.screen ? Hyprland.monitorFor(root.screen) : null
    readonly property var ipc: root.monitor ? root.monitor.lastIpcObject : null
    // DPMS unknown => fail closed. Do not capture if the compositor cannot
    // affirm that the display is awake.
    readonly property bool displayAwake: !!(root.ipc && root.ipc.dpmsStatus === true)
    readonly property bool captureAllowed: root.enableSurface && root.displayAwake
        && root.screen !== null && strength > 0.01
        && target.visible && target.opacity > 0.01
    readonly property size screenSize: Qt.size(
        screen ? screen.width : 1, screen ? screen.height : 1)

    visible: captureAllowed && capture.hasContent

    Component.onCompleted: {
        console.info("tensor.glass:", surfaceName,
                     "refraction component initialized; waiting for DPMS/capture");
        Hyprland.refreshMonitors();
    }
    onCaptureAllowedChanged: {
        console.info("tensor.glass:", surfaceName,
                     captureAllowed ? "display awake; capture enabled"
                                    : "capture disabled (DPMS/visibility)");
    }

    ScreencopyView {
        id: capture
        visible: false
        width: root.screenSize.width
        height: root.screenSize.height
        paintCursor: false
        // Retain the last one-shot frame at rest. The first frame is
        // explicitly requested when the display becomes capturable.
        // Switching to live refraction is driven by the existing hover.
        captureSource: root.captureAllowed ? root.screen : null
        live: root.captureAllowed && root.captureEnabled

        onCaptureSourceChanged: {
            if (captureSource && !live) {
                Qt.callLater(() => {
                    if (capture.captureSource && !capture.live)
                        capture.captureFrame();
                });
            }
        }
        onLiveChanged: {
            if (captureSource && !live && !hasContent)
                Qt.callLater(() => {
                    if (capture.captureSource && !capture.live)
                        capture.captureFrame();
                });
        }
        onHasContentChanged: {
            if (hasContent)
                console.info("tensor.glass:", root.surfaceName,
                             "screen frame ready",
                             capture.sourceSize.width, "x", capture.sourceSize.height);
        }
        onStopped: {
            console.warn("tensor.glass:", root.surfaceName,
                         "screencopy stream stopped by compositor");
        }
    }

    ShaderEffectSource {
        id: captureTexture
        visible: false
        sourceItem: capture
        // Keep this texture synced when a one-shot ScreencopyView frame arrives.
        // This does not turn on the underlying Wayland capture stream.
        live: true
        hideSource: true
    }
    ShaderEffect {
        anchors.fill: parent
        fragmentShader: Qt.resolvedUrl("refract.frag.qsb")
        property variant src: captureTexture
        property vector2d itemSize: Qt.vector2d(width, height)
        property vector2d itemPos: {
            void root.target.x;
            void root.target.y;
            void root.target.width;
            void root.target.height;
            void root.windowX;
            void root.windowY;
            const p = root.target.mapToItem(null, 0, 0);
            return Qt.vector2d(p.x + root.windowX, p.y + root.windowY);
        }
        property vector2d screenSize: Qt.vector2d(
            root.screenSize.width, root.screenSize.height)
        property real radius: root.radius
        property real rim: Math.min(18, Math.min(width, height) * 0.4)
        property real strength: root.strength
        property real rimOnly: 1
    }
}
