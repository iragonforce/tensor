// One row of supported output settings. Apply explicitly after selecting a value.
import QtQuick
import "Stillwater.js" as Theme
import "Motion.js" as Motion

Row {
    id: row
    required property var choices
    required property var current
    required property string unit
    signal picked(var value)
    spacing: Theme.gapCompact
    Repeater {
        model: row.choices
        delegate: Rectangle {
            id: option
            required property var modelData
            width: (row.width + row.spacing) / Math.max(1, row.choices.length) - row.spacing
            height: 32
            radius: Theme.controlRadius
            readonly property bool chosen: modelData === row.current
            color: chosen ? Theme.hover : hit.containsMouse ? Theme.control : Theme.deviceFill
            Behavior on color { ColorAnimation { duration: Motion.quick } }
            border.width: 1
            border.color: chosen ? Theme.selectedRim : Theme.buttonRim
            Text {
                anchors.centerIn: parent
                text: row.unit === "codec" ? String(option.modelData).toUpperCase().replace("_", "-")
                    : row.unit === "kHz" ? (option.modelData / 1000) + " kHz" : option.modelData + " bit"
                color: option.chosen ? Theme.accent : Theme.text
                font.family: Theme.font
                font.pixelSize: 11
            }
            MouseArea {
                id: hit
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: row.picked(option.modelData)
            }
        }
    }
}
