import QtQuick

// Stillwater QML optical edge adapter.
// Shader is MIT-licensed from sudarshanmg/liquid-glass; see shaders/LICENSE.upstream.
// No system pointer capture, no window management and no external processes.
Item {
    id: root
    anchors.fill: parent
    property real radius: 20
    property bool effectEnabled: true
    property bool reducedMotion: false
    property real restIntensity: 0.10
    property real hoverIntensity: 0.72
    property real angle: -Math.PI / 4
    property real targetAngle: -Math.PI / 4
    z: 25

    Behavior on angle {
        enabled: !root.reducedMotion
        SpringAnimation { spring: 3.4; damping: 0.3; epsilon: 0.002 }
    }

    function aim(x, y) {
        const desired = Math.atan2(x - width / 2, -(y - height / 2));
        let delta = (desired - targetAngle) % (Math.PI * 2);
        if (delta > Math.PI) delta -= Math.PI * 2;
        if (delta < -Math.PI) delta += Math.PI * 2;
        targetAngle += delta;
        angle = targetAngle;
    }

    HoverHandler {
        id: tracking
        blocking: false
        enabled: root.effectEnabled
        onPointChanged: {
            if (hovered) root.aim(point.position.x, point.position.y);
        }
        onHoveredChanged: {
            if (!hovered) {
                root.targetAngle = -Math.PI / 4;
                root.angle = root.targetAngle;
            }
        }
    }

    ShaderEffect {
        id: rim
        anchors.fill: parent
        anchors.margins: -10
        visible: root.effectEnabled && intensity > 0.01
        fragmentShader: Qt.resolvedUrl("shaders/chromeedge.frag.qsb")
        property vector2d itemSize: Qt.vector2d(width, height)
        property vector2d rectPos: Qt.vector2d(10, 10)
        property vector2d rectSize: Qt.vector2d(root.width, root.height)
        property vector4d radii: Qt.vector4d(root.radius, root.radius,
                                              root.radius, root.radius)
        property real edgeOffset: -0.75
        property real bandScale: Math.min(1, Math.max(0.45, Math.min(root.width, root.height) / 160))
        property real angle: root.angle
        property real echo: 0.25
        property real bloomOut: 0.35
        property real intensity: tracking.hovered ? root.hoverIntensity : root.restIntensity
        property vector4d occ0: Qt.vector4d(0, 0, 0, 0)
        property vector4d occ1: Qt.vector4d(0, 0, 0, 0)
        property vector4d occ2: Qt.vector4d(0, 0, 0, 0)
        property vector4d occ3: Qt.vector4d(0, 0, 0, 0)
        Behavior on intensity {
            enabled: !root.reducedMotion
            NumberAnimation { duration: 165; easing.type: Easing.OutCubic }
        }
    }
}
