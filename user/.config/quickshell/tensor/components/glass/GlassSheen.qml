// Low-opacity fill above the compositor lens. Keep the rim clear for reflected detail.
import QtQuick

Item {
    id: root
    anchors.fill: parent
    property real radius: 16

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        border.width: 0
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#19FFFFFF" }
            GradientStop { position: 0.20; color: "#09FFFFFF" }
            GradientStop { position: 0.65; color: "#04FFFFFF" }
            GradientStop { position: 1.0; color: "#10000000" }
        }
    }

    Rectangle {
        anchors.top: parent.top
        anchors.topMargin: 1
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.max(0, parent.width - 2 * root.radius)
        height: 1
        radius: 1
        color: "#80FFFFFF"
        opacity: 0.24
    }
}
