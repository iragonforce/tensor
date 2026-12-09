// Resolve app icon alternatives and render them in contrast-preserving
// monochrome. Native icons vary in internal whitespace; size for legibility,
// but do not force pure white tint on opaque backgrounds.
import QtQuick
import QtQuick.Effects

Item {
    id: root
    property var iconSources: []
    property string appName: ""
    property color tint: "#EAF4FF"
    property int sourceIndex: 0
    readonly property string iconSource:
        sourceIndex >= 0 && sourceIndex < iconSources.length
            ? iconSources[sourceIndex] : ""

    onIconSourcesChanged: sourceIndex = 0

    width: 25
    height: 25

    Image {
        id: sourceIcon
        anchors.fill: parent
        source: root.iconSource
        sourceSize.width: 64
        sourceSize.height: 64
        fillMode: Image.PreserveAspectFit
        smooth: true
        asynchronous: true
        visible: false
        onStatusChanged: {
            if (status === Image.Error &&
                    root.sourceIndex + 1 < root.iconSources.length)
                root.sourceIndex++;
        }
    }

    MultiEffect {
        anchors.fill: sourceIcon
        source: sourceIcon
        visible: root.iconSource !== "" && sourceIcon.status === Image.Ready
        autoPaddingEnabled: false
        saturation: -1.0
        contrast: 0.65
        // Many icons contain transparent margins inside their source image.
        // A modest zoom makes the actual artwork legible in a 34px button.
        scale: 1.07
    }

    Text {
        anchors.centerIn: parent
        visible: root.iconSource === "" || sourceIcon.status !== Image.Ready
        text: root.appName ? root.appName.charAt(0).toUpperCase() : "?"
        color: root.tint
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 18
        font.bold: true
    }
}
