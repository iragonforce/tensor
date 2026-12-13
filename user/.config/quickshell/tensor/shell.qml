//@ pragma UseQApplication
// Incremental preview: app tray, Bluetooth, audio, SSD, RAM, CPU, GPU, network, clock and workspaces.
// Intentionally does not replace Waybar or participate in session autostart.
import Quickshell
import QtQuick
import "components"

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

            // Waybar currently occupies y=8..57; keep this pilot beneath it.
            margins {
                top: 69
                right: 8
            }

            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            focusable: false

            implicitWidth: rightPreview.implicitWidth
            implicitHeight: rightPreview.implicitHeight

            // Separate preview pills share one row to avoid overlap as
            // connected-device and output status text change.
            Row {
                id: rightPreview
                anchors.fill: parent
                spacing: 8

                TrayIndicator { panelWindow: rightPanel }

                BluetoothIndicator {}

                AudioIndicator {}

                SsdIndicator {}

                SystemIndicator { kind: "memory" }

                SystemIndicator { kind: "cpu" }

                GpuIndicator {}

                NetworkIndicator {}

                Clock {
                    glassScreen: rightPanel.screen
                    glassWindowX: rightPanel.screen.width - rightPanel.implicitWidth - 8
                    glassWindowY: 69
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

            // Stay beneath Waybar until migration is complete.
            margins {
                top: 69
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
                glassWindowY: 69
                onPowerMenuRequested: shellRoot.powerMenuOpen = !shellRoot.powerMenuOpen
            }
        }
    }
    // Native center switcher preview. The existing GTK workspace-strip remains
    // running above this (at y=8); preview only, no exclusive zone.
    Variants {
        model: Quickshell.screens.filter(screen => screen.name === "DP-5")

        PanelWindow {
            required property var modelData
            screen: modelData

            anchors {
                top: true
            }
            margins {
                top: 69
            }

            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            focusable: false

            implicitWidth: workspacePreview.implicitWidth
            implicitHeight: workspacePreview.implicitHeight

            WorkspaceStrip {
                id: workspacePreview
                anchors.fill: parent
                outputName: "DP-5"
                glassScreen: modelData
                glassWindowX: Math.round((modelData.width - workspacePreview.implicitWidth) / 2)
                glassWindowY: 69
            }
        }
    }

    // Centered menu is independent of the Waybar preview surfaces.
    // On click-away or Escape, release only its own focus grab.
    Variants {
        model: Quickshell.screens.filter(screen => screen.name === "DP-5")

        PowerMenu {
            visible: shellRoot.powerMenuOpen
            onDismissed: shellRoot.powerMenuOpen = false
        }
    }
}
