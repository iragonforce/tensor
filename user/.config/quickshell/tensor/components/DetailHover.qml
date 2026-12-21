// Show immediate hover feedback, but do not map a detail window in transit.
import QtQuick
import "Motion.js" as Motion

HoverHandler {
    id: pointer
    property bool settled: false
    readonly property Timer dwell: Timer {
        interval: Motion.quick
        onTriggered: pointer.settled = pointer.hovered
    }
    onHoveredChanged: {
        settled = false;
        if (hovered) dwell.restart();
        else dwell.stop();
    }
}
