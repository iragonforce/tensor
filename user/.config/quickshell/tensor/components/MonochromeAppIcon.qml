// Render a real installed app icon in monochrome while preserving its detail.
// Full tinting makes opaque app icon backgrounds solid white blocks, losing logos;
// full desaturation retains luminance contrast and the original alpha channel.
// If a desktop entry or themed icon cannot be resolved, show an initial,
// not a misleading generic app logo.
import QtQuick
import QtQuick.Effects

Item {
    id: root
    property string iconSource: ""
    property string appName: ""
    property color tint: "#EAF4FF"

    width: 21
    height: 21

    Image {
        id: sourceIcon
        anchors.fill: parent
        source: root.iconSource
        sourceSize.width: 48
        sourceSize.height: 48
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
        // True neutral black/white family: remove chroma and increase
        // luminance contrast, while retaining internal logo details.
        // Avoid full brightness/tint, which makes opaque icons solid white.
        saturation: -1.0
        contrast: 0.65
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
