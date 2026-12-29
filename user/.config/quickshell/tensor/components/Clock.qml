// Production date/time capsule with SwayNC time-click action.
import QtQuick
import "Stillwater.js" as Theme
import "Motion.js" as Motion
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "glass"

Rectangle {
    id: root
    required property var panel
    // Mark the date as a dashboard target so the bar tap handler leaves its pin alone.
    readonly property var dashboard: panel
    readonly property bool pinnedHere: panel.pinned === calendar
    property int count: -1
    function toggleCenter() {
        panel.dismiss();
        if (!toggleNotifications.running) toggleNotifications.running = true;
    }
    Process {
        id: subscription
        command: ["swaync-client", "-s"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                try {
                    const state = JSON.parse(line);
                    root.count = state.count;
                    if (state.visible) root.panel.dismiss();
                } catch (e) { root.count = -1; }
            }
        }
        onExited: { root.count = -1; retry.restart(); }
    }
    Timer { id: retry; interval: 3000; onTriggered: subscription.running = true }
    PanelWindow {
        id: corner
        screen: root.panel.screen
        WlrLayershell.namespace: "tensor-clock-corner"
        WlrLayershell.layer: WlrLayer.Overlay
        anchors { top: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        implicitHeight: 6
        implicitWidth: 6
        color: "transparent"
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
            property bool armed: true
            onEntered: {
                rearm.stop();
                if (armed) { armed = false; root.toggleCenter(); }
            }
            onExited: rearm.restart()
            Timer { id: rearm; interval: Motion.standard; onTriggered: parent.armed = true }
        }
    }
    // Transparent inside the shared right-hand glass surface.
    property bool glassEmbedded: false

    implicitWidth: labels.implicitWidth + (root.glassEmbedded ? 18 : 28)
    implicitHeight: 42
    radius: Theme.panelRadius
    color: root.glassEmbedded ? "transparent" : Theme.clear
    border.width: root.glassEmbedded ? 0 : 1
    border.color: Theme.rim

    SystemClock {
        id: systemClock
        precision: SystemClock.Minutes
    }

    Process {
        id: toggleNotifications
        command: ["swaync-client", "-t", "-sw"]
    }


    GlassSheen { radius: root.radius; visible: !root.glassEmbedded }

    ChromeEdge {
        visible: !root.glassEmbedded
        id: glassEdge
        radius: root.radius
        restIntensity: 0.82
        hoverIntensity: 1.0
    }

    Row {
        id: labels
        anchors.centerIn: parent
        spacing: Theme.gapGroup

        Text {
            id: dateLabel
            height: 42
            verticalAlignment: Text.AlignVCenter
            text: Qt.formatDateTime(systemClock.date, "ddd MMM dd")
            color: dateHover.hovered || root.pinnedHere ? Theme.accent : Theme.text
            Behavior on color { ColorAnimation { duration: Motion.quick } }
            font.family: Theme.font
            font.pixelSize: 12
            font.bold: true

            DetailHover {
                id: dateHover
                margin: 4
                onSettledChanged: if (settled && !root.panel.pinned) calendar.preview = true
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.panel.toggle(calendar);
                    calendar.preview = false;
                }
            }
        }

        Text {
            id: timeLabel
            height: 42
            verticalAlignment: Text.AlignVCenter
            text: Qt.formatDateTime(systemClock.date, "hh:mm AP")
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 12
            font.bold: true

            GlassHint {
                targetItem: timeLabel
                mask: Region {}
                anchor.edges: Edges.Bottom | Edges.Right
                anchor.gravity: Edges.Bottom | Edges.Left
                requested: timeHover.containsMouse && !root.panel.pinned && !calendar.visible
                label: root.count < 0 ? "Notifications unavailable" :
                    root.count + (root.count === 1 ? " notification" : " notifications")
            }
            MouseArea {
                id: timeHover
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggleCenter()
            }
        }
    }

    PopupWindow {
        id: calendar
        // Bridge the gap between the bar and popup without grabbing focus.
        property bool preview: false
        visible: root.pinnedHere || (!root.panel.pinned && preview)
        Timer {
            interval: Motion.standard
            running: calendar.preview && !dateHover.hovered && !cardHover.hovered
            onTriggered: calendar.preview = false
        }
        onVisibleChanged: if (!visible) {
            preview = false;
            offset = 0;
        }
        grabFocus: false
        color: "transparent"
        BackgroundEffect.blurRegion: Region { item: card }
        anchor.item: root
        anchor.edges: Edges.Bottom | Edges.Right
        anchor.gravity: Edges.Bottom | Edges.Left
        // PopupAnchor insets the item rectangle for positive margins.
        anchor.margins.bottom: -Theme.popupGap
        implicitWidth: 296
        implicitHeight: contents.implicitHeight + 2 * Theme.cardInset

        property int offset: 0
        readonly property date today: systemClock.date
        readonly property date shown: new Date(today.getFullYear(), today.getMonth() + offset, 1, 12)

        GlassPopupSurface {
            id: card
            anchors.fill: parent
            HoverHandler { id: cardHover; blocking: false }
            Column {
                id: contents
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.cardInset }
                spacing: Theme.gapCompact
                Row {
                    width: parent.width
                    Repeater {
                        model: 3
                        delegate: Rectangle {
                            required property int index
                            width: index === 1 ? contents.width - 60 : 30
                            height: 30
                            radius: Theme.controlRadius
                            color: nav.containsMouse ? Theme.hover : "transparent"
                            Behavior on color { ColorAnimation { duration: Motion.quick } }
                            Text {
                                anchors.centerIn: parent
                                text: parent.index === 1 ? Qt.formatDate(calendar.shown, "MMMM yyyy")
                                    : (parent.index === 0 ? "‹" : "›")
                                font.family: Theme.font
                                font.pixelSize: parent.index === 1 ? 15 : 20
                                font.bold: true
                                color: parent.index === 1 ? Theme.text : Theme.accent
                            }
                            MouseArea {
                                id: nav
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: calendar.offset = parent.index === 1 ? 0 : calendar.offset + parent.index - 1
                            }
                        }
                    }
                }
                DayOfWeekRow {
                    width: parent.width
                    height: 24
                    padding: 0
                    spacing: 0
                    locale: days.locale
                    delegate: Text {
                        required property string shortName
                        text: shortName
                        font.family: Theme.font
                        font.pixelSize: 11
                        color: Theme.secondary
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
                MonthGrid {
                    id: days
                    width: parent.width
                    height: 180
                    padding: 0
                    spacing: 0
                    month: calendar.shown.getMonth()
                    year: calendar.shown.getFullYear()
                    delegate: Item {
                        required property var model
                        readonly property bool current: model.month === days.month
                        readonly property bool isToday: current && calendar.offset === 0 && model.day === calendar.today.getDate()
                        Rectangle {
                            anchors.centerIn: parent
                            width: 28; height: 28; radius: 14
                            color: Theme.accent
                            visible: parent.isToday
                        }
                        Text {
                            anchors.centerIn: parent
                            text: parent.model.day
                            color: parent.isToday ? Qt.darker(Theme.accent, 6) : Theme.text
                            opacity: parent.current ? 1 : 0.35
                            font.family: Theme.font
                            font.pixelSize: 13
                            font.bold: parent.isToday
                        }
                    }
                }
            }
        }
    }
}
