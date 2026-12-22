// Adapted from sudarshanmg/liquid-glass quickshell/components/ChromeEdge.qml
// MIT license retained in LICENSE-upstream.txt; source revision e1dffd379e99.
// Shader is the original upstream prismatic ChromeEdge implementation.
import QtQuick
import "../Motion.js" as Motion
import "../Stillwater.js" as Theme

Item {
    id: root
    anchors.fill: parent
    z: 1000

    property real radius: 16
    property vector4d radii: Qt.vector4d(radius, radius, radius, radius)
    property real restIntensity: 0.82
    property real hoverIntensity: 1.0
    property bool reduceMotion: false
    readonly property bool hovered: _hover ? _hover.hovered : false
    property HoverHandler _hover: null
    property PointHandler _press: null

    Component.onCompleted: {
        // An embedded Clock hides its own rim; do not attach an extra
        // pointer handler over the right panel's shared glass surface.
        if (!root.parent || !root.visible) return;
        // Attach nonblocking handlers to the actual pill, not this overlay:
        // existing buttons, tooltips and workspace click targets keep input.
        _hover = Qt.createQmlObject(
            'import QtQuick; HoverHandler { blocking: false }',
            root.parent, "TensorGlassHover");
        _press = Qt.createQmlObject(
            'import QtQuick; PointHandler {}',
            root.parent, "TensorGlassPress");
    }
    Component.onDestruction: {
        if (_hover) _hover.destroy();
        if (_press) _press.destroy();
    }

    Connections {
        target: root._hover
        enabled: !!root._hover
        function onPointChanged() {
            if (root._hover.hovered)
                root._aim(root._hover.point.position.x,
                          root._hover.point.position.y);
        }
        function onHoveredChanged() {
            if (!root._hover.hovered)
                root._aimAngle(root._rest);
        }
    }
    Connections {
        target: root._press
        enabled: !!root._press
        function onActiveChanged() {
            if (root._press.active && !root.reduceMotion) {
                root._target += 2 * Math.PI;
                root.angle = root._target;
            }
        }
    }

    property real bandScale: Math.min(1, Math.max(0.72,
                                Math.min(width, height) / 95))
    readonly property real _rest: -Math.PI / 4
    property real _target: _rest
    property real angle: _rest
    Behavior on angle {
        enabled: !root.reduceMotion
        SpringAnimation { spring: 3.4; damping: 0.3; epsilon: 0.002 }
    }

    function _aimAngle(a) {
        let d = (a - _target) % (2 * Math.PI);
        if (d > Math.PI) d -= 2 * Math.PI;
        if (d < -Math.PI) d += 2 * Math.PI;
        _target += d;
        angle = _target;
    }
    function _aim(x, y) {
        _aimAngle(Math.atan2(x - width / 2, -(y - height / 2)));
    }

    // A small glint on the near lip follows the pointer, even along a wide bar.
    // Keep it inside the straight part of the rim, clear of text and hit testing.
    Rectangle {
        readonly property point cursor: root._hover ? root._hover.point.position : Qt.point(0, 0)
        width: Math.max(0, Math.min(104, root.width - 2 * root.radius))
        height: 2
        radius: 1
        x: Math.max(root.radius, Math.min(root.width - root.radius - width, cursor.x - width / 2))
        y: cursor.y < root.height / 2 ? 0 : root.height - height
        opacity: root.hovered && !root.reduceMotion ? (root._press && root._press.active ? 0.94 : 0.56) : 0
        Behavior on opacity { NumberAnimation { duration: Motion.quick; easing.type: Easing.OutCubic } }
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 0.5; color: Theme.highlight }
            GradientStop { position: 1; color: "transparent" }
        }
    }

    ShaderEffect {
        anchors.fill: parent
        anchors.margins: -10
        visible: intensity > 0.005
        fragmentShader: Qt.resolvedUrl("chromeedge.frag.qsb")
        property vector2d itemSize: Qt.vector2d(width, height)
        property vector2d rectPos: Qt.vector2d(10, 10)
        property vector2d rectSize: Qt.vector2d(root.width, root.height)
        property vector4d radii: root.radii
        property real edgeOffset: -0.75
        property real bandScale: root.bandScale
        property real angle: root.angle
        property real echo: 0.28
        property real bloomOut: 1
        // Static rim light comes from the backdrop. Aim a secondary glint at the pointer.
        property real intensity: root.hovered ? 0.76 * root.hoverIntensity : 0.32 * root.restIntensity
        Behavior on intensity {
            NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic }
        }
        property vector4d occ0: Qt.vector4d(0, 0, 0, 0)
        property vector4d occ1: Qt.vector4d(0, 0, 0, 0)
        property vector4d occ2: Qt.vector4d(0, 0, 0, 0)
        property vector4d occ3: Qt.vector4d(0, 0, 0, 0)
    }
}
