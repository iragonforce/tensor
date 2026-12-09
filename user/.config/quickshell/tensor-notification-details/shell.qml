import QtQuick
import Quickshell

// Standalone details view. No NotificationServer: SwayNC keeps D-Bus ownership.
ShellRoot {
    id: root

    readonly property var payload: {
        try {
            return JSON.parse(Quickshell.env("TENSOR_NOTIFY_DETAIL_JSON") || "{}");
        } catch (error) {
            return {};
        }
    }
    readonly property var dp5: Quickshell.screens.find(function(screen) {
        return screen.name === "DP-5";
    })

    PanelWindow {
        id: details
        screen: root.dp5
        visible: root.dp5 !== undefined && root.dp5 !== null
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
            anchors.fill: parent
            color: "#ee171c28"
            radius: 14
            border.color: "#a77aa2d4"
            border.width: 1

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
                        color: "#cdd6f4"
                        elide: Text.ElideRight
                        text: root.payload.title || "Notification"
                    }

                    Rectangle {
                        id: closeBox
                        anchors.right: parent.right
                        width: 30
                        height: 30
                        radius: 8
                        color: closeMouse.containsMouse ? "#40516b" : "#293244"

                        Text {
                            anchors.centerIn: parent
                            text: "×"
                            color: "#d9e4f8"
                            font.pixelSize: 20
                        }
                        MouseArea {
                            id: closeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: Qt.quit()
                        }
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: "#354357"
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
                        text: root.payload.body || ""
                        textFormat: Text.PlainText
                        color: "#ced6e8"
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
            Keys.onEscapePressed: Qt.quit()
        }
    }
}
