import QtQuick

// Stillwater visual prototype ONLY.
// The shared material is native Qt Quick; it does not sample pixels
// behind the Wayland surface or implement compositor refraction.
Rectangle {
    id: surface

    property bool lightBackdrop: false
    property bool reducedMotion: false
    property bool emphasized: false
    property bool sheenEnabled: true
    property real tintOpacity: 0.52

    radius: 20
    clip: true
    color: Qt.rgba(0.045, 0.064, 0.095,
                   lightBackdrop ? Math.max(tintOpacity, 0.82) : tintOpacity)
    border.width: 1
    border.color: emphasized ? "#CAE9F2" : "#82B8C8D5"

    Behavior on color {
        enabled: !surface.reducedMotion
        ColorAnimation { duration: 140; easing.type: Easing.OutCubic }
    }

    // A two-sided optical rim keeps clear glass visible on dark and white
    // backdrops without painting every interior element opaque white.
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        height: 1
        opacity: rimHover.hovered ? 1 : 0.72
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "#08FFFFFF" }
            GradientStop { position: 0.18; color: "#C8FFFFFF" }
            GradientStop { position: 0.55; color: "#68E7FBFF" }
            GradientStop { position: 1; color: "#07FFFFFF" }
        }
        Behavior on opacity { NumberAnimation { duration: 120 } }
    }

    Rectangle {
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.topMargin: 13
        anchors.bottomMargin: 13
        width: 1
        gradient: Gradient {
            GradientStop { position: 0; color: "#A2F1FCFF" }
            GradientStop { position: 0.62; color: "#28DFEBF5" }
            GradientStop { position: 1; color: "#08000000" }
        }
    }

    // A thin trailing specular sweep, never a continuously looping glow.
    Rectangle {
        id: sweep
        visible: surface.sheenEnabled
        width: 64
        height: surface.height * 2
        y: -surface.height * 0.5
        rotation: 13
        x: rimHover.hovered && !surface.reducedMotion
           ? surface.width + 65 : -120
        opacity: 0.21
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "#00FFFFFF" }
            GradientStop { position: 0.47; color: "#C0FFFFFF" }
            GradientStop { position: 0.58; color: "#38D7F2FF" }
            GradientStop { position: 1; color: "#00FFFFFF" }
        }
        Behavior on x {
            enabled: !surface.reducedMotion
            NumberAnimation { duration: 440; easing.type: Easing.OutCubic }
        }
    }

    HoverHandler { id: rimHover; enabled: surface.sheenEnabled }
}
