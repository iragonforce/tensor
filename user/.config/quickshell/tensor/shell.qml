// Incremental Waybar migration pilots: clock, Arch logo, and active title on DP-5.
// Intentionally does not replace Waybar or participate in session autostart.
import Quickshell
import QtQuick
import "components"

Scope {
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

            implicitWidth: clockPreview.implicitWidth
            implicitHeight: clockPreview.implicitHeight

            Clock {
                id: clockPreview
                anchors.fill: parent
            }
        }
    }
    // Separate left-hand Arch logo preview; the active title uses its own surface.
    Variants {
        model: Quickshell.screens.filter(screen => screen.name === "DP-5")

        PanelWindow {
            required property var modelData
            screen: modelData

            anchors {
                top: true
                left: true
            }

            // Remain below Waybar until the bar cutover.
            margins {
                top: 69
                left: 8
            }

            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            focusable: false

            implicitWidth: archPreview.implicitWidth
            implicitHeight: archPreview.implicitHeight

            ArchLogo {
                id: archPreview
                anchors.fill: parent
            }
        }
    }

    // Active window title is a distinct test surface next to the Arch logo.
    // We will merge both into one pill after their independent tests pass.
    Variants {
        model: Quickshell.screens.filter(screen => screen.name === "DP-5")

        PanelWindow {
            required property var modelData
            screen: modelData

            anchors {
                top: true
                left: true
            }

            margins {
                top: 69
                left: 82
            }

            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            focusable: false

            implicitWidth: titlePreview.implicitWidth
            implicitHeight: titlePreview.implicitHeight

            ActiveWindow {
                id: titlePreview
                anchors.fill: parent
            }
        }
    }
}
