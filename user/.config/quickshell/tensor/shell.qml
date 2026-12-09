// Incremental Waybar preview: Bluetooth, audio, SSD, network, clock, left pill, power menu.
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

                BluetoothIndicator {}

                AudioIndicator {}

                SsdIndicator {}

                NetworkIndicator {}

                Clock {}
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
                onPowerMenuRequested: shellRoot.powerMenuOpen = !shellRoot.powerMenuOpen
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
