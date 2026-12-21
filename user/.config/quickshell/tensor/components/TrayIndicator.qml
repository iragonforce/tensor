// StatusNotifier tray beside Bluetooth; follows live background app entries.
// Native platform menus require UseQApplication in root shell.qml.
import QtQuick
import "Stillwater.js" as Theme
import QtQuick.Controls
import Quickshell
import Quickshell.Services.SystemTray
import "Motion.js" as Motion

Rectangle {
    id: root
    // Transparent inside the shared right-hand glass surface; collectors,
    // event handlers and popup behavior are otherwise unchanged.
    property bool glassEmbedded: false
    property var panelWindow: null

    // Quickshell's ObjectModel exposes its reactive contents via values.
    // `count` is not a documented property and can evaluate as undefined,
    // permanently hiding the entire tray even while Waybar shows SNI icons.
    visible: SystemTray.items.values.length > 0 || wallpaper.visible
    implicitWidth: visible ? icons.implicitWidth + (root.glassEmbedded ? 8 : 16) : 0
    implicitHeight: 42
    radius: Theme.indicatorRadius
    color: root.glassEmbedded ? "transparent" : Theme.clear
    border.width: root.glassEmbedded ? 0 : 1
    border.color: Theme.indicatorRim

    Row {
        id: icons
        anchors.centerIn: parent
        spacing: Theme.gapBadge

        // The Linux picker is a launcher, not a StatusNotifier service.
        Item {
            id: wallpaper
            width: 28
            height: 34
            visible: wallpaperIcon.status === Image.Ready
            Rectangle {
                anchors.fill: parent
                radius: Theme.iconRadius
                color: wallpaperHover.hovered ? Theme.workspaceHover : "transparent"
                Behavior on color { ColorAnimation { duration: Motion.quick } }
            }
            Image {
                id: wallpaperIcon
                anchors.centerIn: parent
                width: 20
                height: 20
                source: Quickshell.iconPath("steam_icon_431960", true)
                sourceSize.width: 32
                sourceSize.height: 32
                fillMode: Image.PreserveAspectFit
                smooth: true
            }
            HoverHandler { id: wallpaperHover }
            GlassHint { targetItem: wallpaper; requested: wallpaperHover.hovered; label: "Wallpaper Engine" }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/wallpaper-engine-browser"])
            }
        }

        Repeater {
            model: SystemTray.items
            delegate: Item {
                id: iconSlot
                required property var modelData
                width: 28
                height: 34

                Rectangle {
                    anchors.fill: parent
                    radius: Theme.iconRadius
                    color: hit.hovered ? Theme.workspaceHover : "transparent"
                    Behavior on color { ColorAnimation { duration: Motion.quick } }
                }

                Image {
                    anchors.centerIn: parent
                    width: 20
                    height: 20
                    // Battery SNI requests battery-100, absent from the active
                    // Qt icon theme; preserve all other genuine app icons.
                    source: {
                        const uri = String(iconSlot.modelData.icon || "");
                        return /^image:\/\/icon\/battery-100(?:[?#]|$)/.test(uri)
                            ? Qt.resolvedUrl("../assets/battery-100.svg") : uri;
                    }
                    sourceSize.width: 32
                    sourceSize.height: 32
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    asynchronous: true
                }

                HoverHandler { id: hit }

                GlassHint { targetItem: iconSlot; requested: hit.hovered; label: iconSlot.modelData.tooltipTitle || iconSlot.modelData.title || iconSlot.modelData.id || "" }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: function(mouse) {
                        const entry = iconSlot.modelData;
                        if (mouse.button === Qt.MiddleButton) {
                            entry.secondaryActivate();
                            return;
                        }
                        if (mouse.button === Qt.LeftButton && !entry.onlyMenu) {
                            entry.activate();
                            return;
                        }
                        if (entry.hasMenu && root.panelWindow) {
                            const pos = iconSlot.mapToItem(null, mouse.x, iconSlot.height);
                            entry.display(root.panelWindow, Math.round(pos.x), Math.round(pos.y));
                        }
                    }
                }
            }
        }
    }
}
