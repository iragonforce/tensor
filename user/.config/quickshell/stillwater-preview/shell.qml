//@ pragma ShellId stillwater-visual-test-v11
// A standalone, non-autostart native Qt Quick material test.
// No Hyprland dispatch, SwayNC D-Bus registration, Walker exec, or writes.
// Live rim refraction is optional and local-only; off unless explicitly enabled.
// The sample widgets are not connected to OS controls.
import Quickshell
import QtQuick

Scope {
    id: demo

    property string backdrop: "live"
    property string motion: "liquid"
    property int workspace: 2
    property bool notificationShown: true
    property bool simulatedDnd: false
    property bool opticsEnabled: false
    readonly property bool reducedMotion: motion === "reduced"
    readonly property int durationMs: reducedMotion ? 0 : motion === "quiet" ? 130 : 235
    readonly property bool lightBackdrop: backdrop === "white" || backdrop === "split"

    Variants {
        // Do not cover the secondary portrait output or replace running bars.
        model: Quickshell.screens.filter(function(s) { return s.name === "DP-5"; })

        PanelWindow {
            id: overlay
            required property var modelData
            screen: modelData

            anchors { top: true; right: true }
            margins { top: 146; right: 24 }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            focusable: false
            implicitWidth: 714
            implicitHeight: 548

            Item {
                anchors.fill: parent

                // Three synthetic contrast test cards and one actual Wayland
                // see-through mode. The latter shows your real wallpaper/apps.
                Rectangle {
                    anchors.fill: parent
                    radius: 24
                    color: demo.backdrop === "white" ? "#FFFFFF"
                         : demo.backdrop === "black" ? "#000000"
                         : demo.backdrop === "split" ? "#FFFFFF"
                         : "transparent"
                    visible: demo.backdrop !== "live"
                }
                Rectangle {
                    visible: demo.backdrop === "split"
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: parent.width / 2
                    color: "#050505"
                }

                GlassSurface {
                    id: frame
                    anchors.fill: parent
                    radius: 24
                    tintOpacity: 0.59
                    lightBackdrop: demo.lightBackdrop
                    reducedMotion: demo.reducedMotion
                    sheenEnabled: false

                    // Draw from the live Wayland screen only on explicit OPTICS
                    // activation, and only while LIVE backdrop is selected.
                    // Samples outside this surface's edge to avoid self-feedback.
                    OpticalRefraction {
                        screen: overlay.screen
                        effectEnabled: demo.opticsEnabled && demo.backdrop === "live"
                        radius: frame.radius
                        strength: 1
                        windowX: overlay.screen ? overlay.screen.width - overlay.width - 24 : 0
                        windowY: 146
                    }
                    OpticalEdge {
                        radius: frame.radius
                        effectEnabled: true
                        reducedMotion: demo.reducedMotion
                        restIntensity: 0.08
                        hoverIntensity: 0.85
                    }

                    Column {
                        anchors.fill: parent
                        anchors.margins: 22
                        spacing: 16

                        Item {
                            height: 34
                            width: parent.width
                            Row {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 10
                                Rectangle {
                                    width: 8; height: 8; radius: 4
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: "#A8D8D2"
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "STILLWATER"
                                    color: "#EFF6FA"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 15
                                    font.bold: true
                                    font.letterSpacing: 1.5
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "v1.1 / Native material test"
                                    color: "#BBCDD8"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 11
                                }
                            }
                            Row {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 10
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "No OS actions"
                                    color: "#BCD1D9"
                                    font.pixelSize: 11
                                    font.family: "JetBrainsMono Nerd Font"
                                }
                                Rectangle {
                                    width: 30; height: 30; radius: 10
                                    color: closeHover.containsMouse ? "#54FFFFFF" : "#20FFFFFF"
                                    border.width: 1
                                    border.color: "#72FFFFFF"
                                    Text {
                                        anchors.centerIn: parent
                                        text: "×"
                                        color: "#FFFFFF"
                                        font.pixelSize: 20
                                    }
                                    MouseArea {
                                        id: closeHover
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Qt.quit()
                                    }
                                }
                            }
                        }

                        Row {
                            width: parent.width
                            height: 58
                            spacing: 14

                            GlassSurface {
                                id: workspaces
                                width: 328
                                height: 56
                                radius: 18
                                tintOpacity: 0.34
                                lightBackdrop: demo.lightBackdrop
                                reducedMotion: demo.reducedMotion
                                emphasized: true

                                Rectangle {
                                    id: selection
                                    x: 13 + (demo.workspace - 1) * 61
                                    y: 8
                                    width: 56
                                    height: 40
                                    radius: 13
                                    color: "#4FADC5D1"
                                    border.width: 1
                                    border.color: "#D0F5FFFF"
                                    Behavior on x {
                                        enabled: !demo.reducedMotion
                                        NumberAnimation {
                                            duration: demo.durationMs
                                            easing.type: Easing.OutBack
                                            easing.overshoot: 0.6
                                        }
                                    }
                                }
                                Row {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 13
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 5
                                    Repeater {
                                        model: 5
                                        Item {
                                            required property int index
                                            width: 56; height: 42
                                            Text {
                                                anchors.centerIn: parent
                                                text: String(index + 1)
                                                font.family: "JetBrainsMono Nerd Font"
                                                font.pixelSize: 15
                                                font.bold: demo.workspace === index + 1
                                                color: "#F4FBFF"
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: demo.workspace = index + 1
                                            }
                                        }
                                    }
                                }
                            }

                            GlassSurface {
                                width: 327
                                height: 56
                                radius: 18
                                tintOpacity: 0.34
                                lightBackdrop: demo.lightBackdrop
                                reducedMotion: demo.reducedMotion

                                Row {
                                    anchors.centerIn: parent
                                    spacing: 18
                                    Text {
                                        text: "ETH  SAMPLE"
                                        color: "#E3F0F5"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 12
                                    }
                                    Rectangle {
                                        width: 1; height: 16
                                        color: "#55DCEAF3"
                                    }
                                    Text {
                                        text: "CPU  SAMPLE"
                                        color: "#E3F0F5"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 12
                                    }
                                    Rectangle {
                                        width: 1; height: 16
                                        color: "#55DCEAF3"
                                    }
                                    Text {
                                        text: "DEMO"
                                        color: "#E3F0F5"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 12
                                    }
                                }
                            }
                        }

                        Row {
                            width: parent.width
                            height: 282
                            spacing: 14

                            GlassSurface {
                                width: 396
                                height: 282
                                radius: 21
                                tintOpacity: 0.52
                                lightBackdrop: demo.lightBackdrop
                                reducedMotion: demo.reducedMotion

                                Column {
                                    anchors.fill: parent
                                    anchors.margins: 18
                                    spacing: 12
                                    Row {
                                        width: parent.width
                                        height: 31
                                        Text {
                                            text: "Notifications"
                                            color: "#F0F8FA"
                                            font.bold: true
                                            font.pixelSize: 16
                                        }
                                        Item { width: 165; height: 1 }
                                        Text {
                                            text: demo.notificationShown ? "Hide sample" : "Show sample"
                                            color: "#B7E4EC"
                                            font.pixelSize: 11
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: demo.notificationShown = !demo.notificationShown
                                            }
                                        }
                                    }

                                    GlassSurface {
                                        id: notice
                                        width: 358
                                        height: 100
                                        radius: 15
                                        tintOpacity: 0.40
                                        lightBackdrop: demo.lightBackdrop
                                        reducedMotion: demo.reducedMotion
                                        emphasized: true
                                        opacity: demo.notificationShown ? 1 : 0
                                        y: demo.notificationShown ? 0 : 12
                                        scale: demo.notificationShown ? 1 : 0.975
                                        Behavior on opacity {
                                            enabled: !demo.reducedMotion
                                            NumberAnimation { duration: demo.durationMs; easing.type: Easing.OutCubic }
                                        }
                                        Behavior on y {
                                            enabled: !demo.reducedMotion
                                            NumberAnimation { duration: demo.durationMs; easing.type: Easing.OutCubic }
                                        }
                                        Behavior on scale {
                                            enabled: !demo.reducedMotion
                                            NumberAnimation { duration: demo.durationMs; easing.type: Easing.OutCubic }
                                        }
                                        Column {
                                            anchors.fill: parent
                                            anchors.margins: 13
                                            spacing: 8
                                            Row {
                                                spacing: 10
                                                Rectangle {
                                                    width: 9; height: 9
                                                    radius: 4.5
                                                    color: "#A8D8D2"
                                                }
                                                Text {
                                                    text: "SYSTEM"
                                                    font.pixelSize: 10
                                                    font.letterSpacing: 1.2
                                                    font.bold: true
                                                    color: "#B6D7DF"
                                                }
                                                Text {
                                                    text: " ·  just now"
                                                    font.pixelSize: 10
                                                    color: "#A9BAC5"
                                                }
                                            }
                                            Text {
                                                text: "Display configuration ready"
                                                color: "#F0F7FA"
                                                font.pixelSize: 14
                                                font.bold: true
                                            }
                                            Text {
                                                text: "Preview rendered separately from your session."
                                                color: "#C9D5DD"
                                                font.pixelSize: 12
                                            }
                                        }
                                    }

                                    Rectangle {
                                        width: parent.width
                                        height: 1
                                        color: "#42D4E7F1"
                                        opacity: 0.7
                                    }
                                    Row {
                                        spacing: 10
                                        Text {
                                            text: "CONTROL GLASS"
                                            color: "#AEC7D1"
                                            font.pixelSize: 10
                                            font.letterSpacing: 1.1
                                            font.bold: true
                                        }
                                        Text {
                                            text: "Opacity adapts over white"
                                            color: "#9FB7C2"
                                            font.pixelSize: 11
                                        }
                                    }
                                    Text {
                                        text: "Clear material, visible boundary, calm interior."
                                        color: "#DDE9EF"
                                        font.pixelSize: 12
                                        wrapMode: Text.WordWrap
                                        width: parent.width
                                    }
                                }
                            }

                            Column {
                                spacing: 12

                                GlassSurface {
                                    width: 259; height: 135
                                    radius: 19
                                    tintOpacity: 0.50
                                    lightBackdrop: demo.lightBackdrop
                                    reducedMotion: demo.reducedMotion
                                    Column {
                                        anchors.fill: parent
                                        anchors.margins: 16
                                        spacing: 14
                                        Text {
                                            text: "Quick settings"
                                            color: "#F2F8FA"
                                            font.pixelSize: 15
                                            font.bold: true
                                        }
                                        Row {
                                            width: parent.width
                                            spacing: 10
                                            Text {
                                                text: "Focus"
                                                color: "#C8D6DD"
                                                font.pixelSize: 12
                                            }
                                            Item { width: 112; height: 1 }
                                            Rectangle {
                                                width: 38; height: 22; radius: 11
                                                color: demo.simulatedDnd ? "#86B2B8" : "#536472"
                                                border.color: "#78E1F5FF"
                                                border.width: 1
                                                Rectangle {
                                                    x: demo.simulatedDnd ? 19 : 3
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: 16; height: 16; radius: 8
                                                    color: "#F7FDFF"
                                                    Behavior on x {
                                                        enabled: !demo.reducedMotion
                                                        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                                                    }
                                                }
                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: demo.simulatedDnd = !demo.simulatedDnd
                                                }
                                            }
                                        }
                                        Text {
                                            text: "Demo control · no DND changes"
                                            color: "#9FB6C0"
                                            font.pixelSize: 10
                                        }
                                    }
                                }

                                GlassSurface {
                                    width: 259; height: 135
                                    radius: 19
                                    tintOpacity: 0.48
                                    lightBackdrop: demo.lightBackdrop
                                    reducedMotion: demo.reducedMotion
                                    Column {
                                        anchors.fill: parent
                                        anchors.margins: 15
                                        spacing: 10
                                        Text {
                                            text: "Material capabilities"
                                            color: "#F2F8FA"
                                            font.pixelSize: 14
                                            font.bold: true
                                        }
                                        Text {
                                            text: "✓ Translucency and edge lighting"
                                            color: "#C2D6E0"
                                            font.pixelSize: 11
                                        }
                                        Text {
                                            text: "✓ Native interaction motion"
                                            color: "#C2D6E0"
                                            font.pixelSize: 11
                                        }
                                        Text {
                                            text: demo.opticsEnabled && demo.backdrop === "live"
                                                ? "✓ Live capture: enabled" : "— Live capture: opt-in"
                                            color: "#E8C6A7"
                                            font.pixelSize: 11
                                        }
                                    }
                                }
                            }
                        }

                        Column {
                            width: parent.width
                            height: 64
                            spacing: 9

                            Text {
                                text: "TEST BACKDROP  ·  MOTION"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 10
                                font.letterSpacing: 1.2
                                color: "#B2CBD4"
                            }
                            Row {
                                spacing: 8

                                Repeater {
                                    model: ["live", "black", "white", "split"]
                                    Rectangle {
                                        required property string modelData
                                        width: 64; height: 29; radius: 10
                                        border.width: 1
                                        border.color: demo.backdrop === modelData ? "#A8E5F4" : "#65C8D9E3"
                                        color: demo.backdrop === modelData ? "#509EBFCF" : "#1DFFFFFF"
                                        Text {
                                            anchors.centerIn: parent
                                            text: modelData.toUpperCase()
                                            color: "#EFF7F9"
                                            font.pixelSize: 10
                                            font.bold: demo.backdrop === modelData
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: demo.backdrop = modelData
                                        }
                                    }
                                }
                                Item { width: 12; height: 1 }
                                Repeater {
                                    model: ["quiet", "liquid", "reduced"]
                                    Rectangle {
                                        required property string modelData
                                        width: modelData === "reduced" ? 77 : 65
                                        height: 29; radius: 10
                                        border.width: 1
                                        border.color: demo.motion === modelData ? "#A8E5F4" : "#65C8D9E3"
                                        color: demo.motion === modelData ? "#509EBFCF" : "#1DFFFFFF"
                                        Text {
                                            anchors.centerIn: parent
                                            text: modelData.toUpperCase()
                                            color: "#EFF7F9"
                                            font.pixelSize: 10
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: demo.motion = modelData
                                        }
                                    }
                                }

                                Rectangle {
                                    width: 96
                                    height: 29
                                    radius: 10
                                    border.width: 1
                                    border.color: demo.opticsEnabled ? "#B7F0FF" : "#65C8D9E3"
                                    color: demo.opticsEnabled ? "#509EBFCF" : "#1DFFFFFF"
                                    Text {
                                        anchors.centerIn: parent
                                        text: demo.opticsEnabled ? "OPTICS ON" : "OPTICS OFF"
                                        color: "#EFF7F9"
                                        font.pixelSize: 10
                                        font.bold: demo.opticsEnabled
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: demo.opticsEnabled = !demo.opticsEnabled
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
