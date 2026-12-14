import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Preloaded, hidden details panel. SwayNC retains the Notifications D-Bus name.
// Full messages travel over a same-user Unix socket, never as CLI arguments.
ShellRoot {
    id: root

    property string notificationTitle: "Notification"
    property string notificationBody: ""
    property bool mapped: false
    property bool expanded: false
    // A newly shown panel does not dismiss until the pointer enters it.
    property bool pointerVisited: false

    readonly property var dp5: Quickshell.screens.find(function(screen) {
        return screen.name === "DP-5";
    })
    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || ""

    function showDetails(title, body) {
        closeDelay.stop();
        openDelay.stop();
        // Preserve hover state when another notification arrives over this panel.
        pointerVisited = mapped && panelHover.hovered;
        notificationTitle = title;
        notificationBody = body;
        if (!mapped) {
            expanded = false;
            mapped = true;
            openDelay.start();
        } else {
            expanded = true;
        }
    }

    function showJson(serialized) {
        try {
            const obj = JSON.parse(serialized);
            if (typeof obj.title === "string" && typeof obj.body === "string")
                showDetails(obj.title, obj.body);
        } catch (error) {
            // Never log message bodies.
        }
    }

    function closeDetails() {
        openDelay.stop();
        pointerVisited = false;
        expanded = false;
        closeDelay.restart();
    }

    Timer {
        id: openDelay
        interval: 16
        repeat: false
        onTriggered: root.expanded = true
    }

    Timer {
        id: closeDelay
        interval: 160
        repeat: false
        onTriggered: root.mapped = false
    }

    SocketServer {
        path: root.runtimeDir + "/tensor-notification-details.sock"
        active: root.runtimeDir.length > 0
        handler: Socket {
            parser: SplitParser {
                onRead: message => root.showJson(message)
            }
        }
    }

    // Keeps the previous on-demand launch method available if service is down.
    Component.onCompleted: {
        const initial = Quickshell.env("TENSOR_NOTIFY_DETAIL_JSON") || "";
        if (initial.length > 0)
            showJson(initial);
    }

    PanelWindow {
        id: details
        WlrLayershell.namespace: "tensor-notification-details"
        screen: root.dp5
        visible: root.mapped && root.dp5 !== undefined && root.dp5 !== null
        anchors {
            top: true
            right: true
        }
        margins {
            top: 76
            right: 12
        }
        aboveWindows: true
        focusable: true
        exclusiveZone: 0
        color: "transparent"
        implicitWidth: 455
        implicitHeight: Math.max(155, Math.min(640, fullBody.paintedHeight + 118))

        Rectangle {
            id: card
            anchors.fill: parent
            // Match the bar popover's material without a second capture or
            // imports outside this Quickshell config root.
            radius: 23
            border.width: 1
            border.color: "#70FFFFFF"
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#AD48535B" }
                GradientStop { position: 0.24; color: "#A81D242D" }
                GradientStop { position: 0.78; color: "#A810151D" }
                GradientStop { position: 1.0; color: "#AD28393E" }
            }

            // HoverHandler observes the whole card without stealing events from
            // the close button or scrollable notification text.
            HoverHandler {
                id: panelHover
                enabled: root.mapped && root.expanded
                onHoveredChanged: {
                    if (hovered) {
                        root.pointerVisited = true;
                    } else if (root.pointerVisited && root.expanded) {
                        root.closeDetails();
                    }
                }
            }

            opacity: root.expanded ? 1 : 0
            scale: root.expanded ? 1 : 0.975

            Behavior on opacity {
                NumberAnimation { duration: 145; easing.type: Easing.OutCubic }
            }
            Behavior on scale {
                NumberAnimation { duration: 145; easing.type: Easing.OutCubic }
            }
            transform: Translate {
                y: root.expanded ? 0 : -12
                Behavior on y {
                    NumberAnimation { duration: 145; easing.type: Easing.OutCubic }
                }
            }

            Column {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 12

                Item {
                    width: parent.width
                    height: 32

                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 45
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 15
                        font.bold: true
                        color: "#F1F6F8"
                        elide: Text.ElideRight
                        text: root.notificationTitle
                    }

                    Rectangle {
                        anchors.right: parent.right
                        width: 30
                        height: 30
                        radius: 8
                        color: closeMouse.containsMouse ? "#33A8D8D2" : "#17FFFFFF"

                        Text {
                            anchors.centerIn: parent
                            text: "×"
                            color: "#F1F6F8"
                            font.pixelSize: 20
                        }

                        MouseArea {
                            id: closeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: root.closeDetails()
                        }
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: "#24FFFFFF"
                }

                Flickable {
                    id: scroll
                    width: parent.width
                    height: parent.height - 58
                    clip: true
                    contentWidth: width
                    contentHeight: fullBody.paintedHeight
                    boundsBehavior: Flickable.StopAtBounds

                    Text {
                        id: fullBody
                        width: scroll.width
                        text: root.notificationBody
                        textFormat: Text.PlainText
                        color: "#C2CCD3"
                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 13
                        lineHeight: 1.3
                    }
                }
            }
        }

        Item {
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: root.closeDetails()
        }
    }
}
