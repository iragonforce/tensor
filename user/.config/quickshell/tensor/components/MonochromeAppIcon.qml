// Render an actual installed app icon as a flat monochrome silhouette.
// Qt 6.12 MultiEffect retains the source alpha while discarding brand colors.
// If a desktop entry or themed icon cannot be resolved, show an initial,
// not a misleading generic app logo.
import QtQuick
import QtQuick.Effects

Item {
    id: root
    property string iconSource: ""
    property string appName: ""
    property color tint: "#EAF4FF"

    width: 18
    height: 18

    Image {
        id: sourceIcon
        anchors.fill: parent
        source: root.iconSource
        sourceSize.width: 36
        sourceSize.height: 36
        fillMode: Image.PreserveAspectFit
        smooth: true
        asynchronous: true
        visible: false
    }

    MultiEffect {
        anchors.fill: sourceIcon
        source: sourceIcon
        visible: root.iconSource !== "" && sourceIcon.status === Image.Ready
        autoPaddingEnabled: false
        brightness: 1.0
        colorization: 1.0
        colorizationColor: root.tint
    }

    Text {
        anchors.centerIn: parent
        // Show a readable initial while the themed image is loading or
        // when no icon is installed; never leave an invisible blank slot.
        visible: root.iconSource === "" || sourceIcon.status !== Image.Ready
        text: root.appName ? root.appName.charAt(0).toUpperCase() : "?"
        color: root.tint
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 13
        font.bold: true
    }
}
