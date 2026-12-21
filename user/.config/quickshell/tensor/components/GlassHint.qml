// Non-grabbing, delayed label for panel controls. Never intercept a click.
import QtQuick
import Quickshell
import Quickshell.Wayland
import "Stillwater.js" as Theme
import "Motion.js" as Motion

PopupWindow {
    id: hint
    required property Item targetItem
    required property bool requested
    required property string label
    property bool ready: false
    onRequestedChanged: {
        delay.stop();
        ready = false;
        if (requested) delay.start();
    }
    Timer { id: delay; interval: Motion.deliberate; onTriggered: hint.ready = true }
    anchor.item: targetItem
    anchor.edges: Edges.Bottom
    anchor.gravity: Edges.Bottom
    anchor.margins.bottom: Theme.popupGap
    visible: requested && ready && label.length > 0
    grabFocus: false
    color: "transparent"
    implicitWidth: Math.min(420, caption.implicitWidth + 36)
    implicitHeight: caption.implicitHeight + 24
    BackgroundEffect.blurRegion: Region { item: card }
    GlassPopupSurface {
        id: card
        anchors.fill: parent
        glassRadius: Theme.indicatorRadius
        Text {
            id: caption
            anchors.centerIn: parent
            text: hint.label
            textFormat: Text.PlainText
            font.family: Theme.font
            font.pixelSize: 13
            color: Theme.text
            width: Math.min(384, implicitWidth)
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
        }
    }
}
