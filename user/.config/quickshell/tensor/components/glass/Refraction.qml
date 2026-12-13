// Adapted from sudarshanmg/liquid-glass quickshell/components/Refraction.qml
// MIT license retained in LICENSE-upstream.txt; source revision e1dffd379e99.
// Tensor uses only the live-screen rim mode: Wallpaper Engine is not awww.
// Never capture when the pointer is not over the preview surface.
import QtQuick
import Quickshell.Wayland

Item {
    id: root
    anchors.fill: parent

    required property Item target
    property var screen: null
    property bool captureEnabled: false
    property real radius: 16
    property real strength: 1
    property real windowX: 0
    property real windowY: 0

    readonly property bool wanted: captureEnabled && screen !== null
        && strength > 0.01 && target.visible && target.opacity > 0.01
    readonly property size screenSize: Qt.size(
        screen ? screen.width : 1, screen ? screen.height : 1)
    visible: wanted && capture.hasContent

    // Quickshell's native Wayland screencopy, never an external polling process.
    // The fragment shader samples ONLY outside the glass boundary to avoid
    // capturing and refracting its own previously rendered frame.
    ScreencopyView {
        id: capture
        visible: false
        width: root.screenSize.width
        height: root.screenSize.height
        captureSource: root.wanted ? root.screen : null
        live: root.wanted
    }
    ShaderEffectSource {
        id: captureTexture
        visible: false
        sourceItem: capture
        live: root.wanted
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
