//@ pragma UseQApplication
// Production Tensor bar: native tray, system metrics, clock and workspace navigation.
// Sole permanent bar on DP-5; launched by quickshell-bar.service on login.
import Quickshell
import QtQuick
import "components"
import "components/glass"

Scope {
    id: shellRoot
    property bool powerMenuOpen: false

    Variants {
        // Do not create a window on the secondary portrait display.
        model: Quickshell.screens.filter(screen => screen.name === "DP-5")

        PanelWindow {
            id: rightPanel
            required property var modelData
            screen: modelData

            anchors {
                top: true
                right: true
            }

            // Permanent production row, 8px from the display top.
            margins {
                top: 8
                right: 8
            }

            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            focusable: false

            implicitWidth: rightPreview.implicitWidth
            implicitHeight: rightPreview.implicitHeight

            // One coherent right-hand glass capsule. One native screenshot
            // source, shared by all live indicators, rather than one per app.
            Rectangle {
                id: rightPreview
                anchors.fill: parent
                implicitWidth: rightReadouts.implicitWidth + 12
                implicitHeight: 42
                radius: 16
                color: "#130D151E"
                border.width: 1
                border.color: "#62FFFFFF"

                Refraction {
                    surfaceName: "right-group"
                    target: rightPreview
                    screen: rightPanel.screen
                    windowX: rightPanel.screen.width - rightPanel.implicitWidth - 8
                    windowY: 8
                    radius: rightPreview.radius
                    captureEnabled: rightGlassEdge.hovered
                }
                GlassSheen { radius: rightPreview.radius }
                ChromeEdge {
                    id: rightGlassEdge
                    radius: rightPreview.radius
                    restIntensity: 0.82
                    hoverIntensity: 1.0
                }

                Row {
                    id: rightReadouts
                    anchors.centerIn: parent
                    spacing: 2

                    TrayIndicator { panelWindow: rightPanel; glassEmbedded: true }
                    BluetoothIndicator { glassEmbedded: true }
                    AudioIndicator { glassEmbedded: true }
                    SsdIndicator { glassEmbedded: true }
                    SystemIndicator { kind: "memory"; glassEmbedded: true }
                    SystemIndicator { kind: "cpu"; glassEmbedded: true }
                    GpuIndicator { glassEmbedded: true }
                    NetworkIndicator { glassEmbedded: true }
                    Clock { glassEmbedded: true }
                }
            }
        }
    }
    // The verified Arch icon and active title now share a single pill.
    Variants {
        model: Quickshell.screens.filter(screen => screen.name === "DP-5")

        PanelWindow {
            required property var modelData
            screen: modelData

            anchors {
                top: true
                left: true
            }

            // Align with the center and right production sections.
            margins {
                top: 8
                left: 8
            }

            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            focusable: false

            implicitWidth: leftPreview.implicitWidth
            implicitHeight: leftPreview.implicitHeight

            LeftPill {
                id: leftPreview
                anchors.fill: parent
                glassScreen: modelData
                glassWindowX: 8
                glassWindowY: 8
                onPowerMenuRequested: shellRoot.powerMenuOpen = !shellRoot.powerMenuOpen
            }
        }
    }
    // Native center switcher: reserve room for all three top capsules.
    Variants {
        model: Quickshell.screens.filter(screen => screen.name === "DP-5")

        PanelWindow {
            required property var modelData
            screen: modelData

            anchors {
                top: true
            }
            margins {
                top: 8
            }

            color: "transparent"
            // One top-anchored surface reserves the entire 50px bar strip.
            // Other capsules float at y=8 with ExclusionMode.Ignore.
            exclusiveZone: 50
            focusable: false

            implicitWidth: workspacePreview.implicitWidth
            implicitHeight: workspacePreview.implicitHeight

            WorkspaceStrip {
                id: workspacePreview
                anchors.fill: parent
                outputName: "DP-5"
                glassScreen: modelData
                glassWindowX: Math.round((modelData.width - workspacePreview.implicitWidth) / 2)
                glassWindowY: 8
            }
        }
    }

    // Centered menu is independent of the production bar surfaces.
    // On click-away or Escape, release only its own focus grab.
    Variants {
        model: Quickshell.screens.filter(screen => screen.name === "DP-5")

        PowerMenu {
            visible: shellRoot.powerMenuOpen
            onDismissed: shellRoot.powerMenuOpen = false
        }
    }
}
