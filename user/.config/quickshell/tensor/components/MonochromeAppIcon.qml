// Uniform 28px badge for each live app on a Hyprland workspace.
// Prefer a CPU-normalized transparent foreground; while loading or missing,
// preserve contrast with the original icon in the same badge geometry.
import QtQuick
import "Stillwater.js" as Theme
import QtQuick.Effects

Item {
    id: root
    property var iconSources: []
    property var normalizedInfo: ({})
    property string appName: ""
    property color tint: Theme.badgeText
    property bool selected: false
    property int sourceIndex: 0
    readonly property string iconSource:
        sourceIndex >= 0 && sourceIndex < iconSources.length
            ? iconSources[sourceIndex] : ""
    readonly property string normalizedSource: normalizedInfo && normalizedInfo.url
        ? normalizedInfo.url : ""

    onIconSourcesChanged: sourceIndex = 0
    width: 28
    height: 28

    Rectangle {
        id: badge
        anchors.fill: parent
        radius: Theme.badgeRadius
        color: Theme.badgeFill
        border.width: 1
        border.color: Theme.badgeRim
    }

    Image {
        id: normalizedIcon
        anchors.centerIn: badge
        width: 26
        height: 26
        source: root.normalizedSource
        sourceSize.width: 96
        sourceSize.height: 96
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        asynchronous: true
        visible: root.normalizedSource !== "" && status === Image.Ready
        opacity: root.selected ? 1.0 : 0.85
    }

    Image {
        id: sourceIcon
        anchors.fill: badge
        source: root.iconSource
        sourceSize.width: 96
        sourceSize.height: 96
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        asynchronous: true
        visible: false
        onStatusChanged: {
            if (status === Image.Error &&
                    root.sourceIndex + 1 < root.iconSources.length)
                root.sourceIndex++;
        }
    }

    MultiEffect {
        anchors.centerIn: badge
        width: 24
        height: 24
        source: sourceIcon
        visible: !normalizedIcon.visible &&
            root.iconSource !== "" && sourceIcon.status === Image.Ready
        autoPaddingEnabled: false
        saturation: -1.0
        contrast: 0.65
    }

    Text {
        anchors.centerIn: badge
        visible: !normalizedIcon.visible &&
            (root.iconSource === "" || sourceIcon.status !== Image.Ready)
        text: root.appName ? root.appName.charAt(0).toUpperCase() : "?"
        color: root.tint
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 15
        font.bold: true
    }
}
