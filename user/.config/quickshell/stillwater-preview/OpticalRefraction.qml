import QtQuick
import Quickshell.Wayland

// Optional live edge refraction. Texture stays inside this process; nothing
// is recorded, serialized, logged or transmitted. No capture until enabled.
// Adapted from MIT sudarshanmg/liquid-glass Refraction.qml and refract.frag.
// This uses rim-only sampling, since live screen copies may contain the preview.
Item {
    id: root
    anchors.fill: parent

    property var screen: null
    property bool effectEnabled: false
    property real radius: 24
    property real strength: 1
    property real windowX: 0
    property real windowY: 0

    readonly property bool wantCapture: effectEnabled && visible && screen !== null
    readonly property size sourceSize: Qt.size(screen ? screen.width : 1,
                                               screen ? screen.height : 1)
    z: 1

    ScreencopyView {
        id: capture
        visible: false
        width: root.sourceSize.width
        height: root.sourceSize.height
        captureSource: root.wantCapture ? root.screen : null
        live: root.wantCapture
    }

    ShaderEffectSource {
        id: captureTexture
        visible: false
        sourceItem: capture
        live: true
        hideSource: true
    }

    ShaderEffect {
        anchors.fill: parent
        visible: root.wantCapture && capture.hasContent
        fragmentShader: Qt.resolvedUrl("shaders/refract.frag.qsb")
        property variant src: captureTexture
        property vector2d itemSize: Qt.vector2d(width, height)
        property vector2d itemPos: {
            const local = root.mapToItem(null, 0, 0);
            return Qt.vector2d(local.x + root.windowX, local.y + root.windowY);
        }
        property vector2d screenSize: Qt.vector2d(root.sourceSize.width, root.sourceSize.height)
        property real radius: root.radius
        property real rim: Math.min(18, Math.min(width, height) * 0.4)
        property real strength: root.strength
        property real rimOnly: 1
    }
}
