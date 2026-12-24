// Shared iStat-inspired system popover. One collector, two distinct CPU/RAM pills.
// FileView watches a 500 ms snapshot; expensive PSS accounting updates every 5s.
import QtQuick
import "Stillwater.js" as Theme
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "Motion.js" as Motion
import "Icons.js" as Icons

Rectangle {
    id: root
    required property var dashboard
    readonly property bool pinnedHere: dashboard.pinned === detail
    // Transparent inside the shared right-hand glass surface; collectors,
    // event handlers and popup behavior are otherwise unchanged.
    property bool glassEmbedded: false
    property string kind: "cpu" // "cpu" or "memory"
    property var snapshot: ({})

    function uptime(seconds) {
        if (seconds == null) return "—";
        const days = Math.floor(seconds / 86400);
        const hours = Math.floor(seconds / 3600) % 24;
        const minutes = Math.floor(seconds / 60) % 60;
        return (days ? days + "d " : "") + hours + "h " + minutes + "m";
    }

    readonly property bool cpuMode: kind === "cpu"
    readonly property var section: cpuMode ? (snapshot.cpu || ({}))
                                          : (snapshot.memory || ({}))
    readonly property var rankings: section.topProcesses || []
    readonly property string valueText: cpuMode
        ? (section.usagePercent == null ? "—" : Math.round(section.usagePercent) + "%")
        : (section.usedPercent == null ? "—" : Math.round(section.usedPercent) + "%")

    // Optical padding accounts for the trailing glyph and next icon bearings.
    implicitWidth: header.implicitWidth + (root.glassEmbedded ? 16 : 26)
    implicitHeight: 42
    radius: Theme.indicatorRadius
    color: root.glassEmbedded
        ? ((barHover.hovered || root.pinnedHere) ? Theme.control : "transparent")
        : ((barHover.hovered || root.pinnedHere) ? Theme.standaloneHover : Theme.clear)
    border.width: root.glassEmbedded ? 0 : 1
    border.color: Theme.indicatorRim
    Behavior on color { ColorAnimation { duration: Motion.quick } }

    DetailHover { id: barHover }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.PointingHandCursor
        onClicked: root.dashboard.toggle(detail)
    }

    Row {
        id: header
        anchors.centerIn: parent
        spacing: Theme.gapLine
        Text {
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: root.cpuMode ? Icons.cpu : Icons.memory
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 18
        }
        Text {
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: root.valueText
            width: 24
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 9
            horizontalAlignment: root.cpuMode ? Text.AlignLeft : Text.AlignRight
            color: Theme.metricColor(root.cpuMode ? root.section.usagePercent : root.section.usedPercent, "load", Theme.text)
            font.family: Theme.font
            font.pixelSize: 12
            font.bold: true
        }
        Text {
            visible: root.cpuMode
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: root.section.temperatureC == null ? "—°" :
                  Math.round(root.section.temperatureC) + "°"
            width: 24
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 9
            horizontalAlignment: Text.AlignRight
            color: Theme.metricColor(root.section.temperatureC, "cpuTemp", Theme.metricValue)
            font.family: Theme.font
            font.pixelSize: 11
        }
    }

    PopupWindow {
        id: detail
        visible: root.pinnedHere || (!root.dashboard.pinned && barHover.settled)
        grabFocus: false
        color: "transparent"
        BackgroundEffect.blurRegion: Region { item: glassCard }
        anchor.item: root
        anchor.edges: Edges.Bottom | Edges.Right
        anchor.gravity: Edges.Bottom | Edges.Left
        anchor.margins.bottom: Theme.popupGap
        implicitWidth: 610
        implicitHeight: popContents.implicitHeight + 40

        GlassPopupSurface {
            id: glassCard
            anchors.fill: parent

            Column {
                id: popContents
                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                    margins: Theme.compactInset
                }
                spacing: Theme.gapRow

                Row {
                    width: parent.width
                    Text {
                        width: parent.width
                        text: root.cpuMode ? "CPU" : "Memory"
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 16
                        font.bold: true
                    }
                }

                Row {
                    spacing: Theme.gapSection
                    Text {
                        text: root.valueText
                        color: Theme.metricColor(root.cpuMode ? root.section.usagePercent : root.section.usedPercent, "load", Theme.text)
                        font.family: Theme.font
                        font.pixelSize: 30
                        font.bold: true
                    }
                    Column {
                        spacing: Theme.gapStack
                        Text {
                            text: root.cpuMode
                                ? ("Temperature  " + (root.section.temperatureC == null
                                    ? "—" : root.section.temperatureC + "°C"))
                                : ("Available  " + root.formatBytes(root.section.availableBytes))
                            color: Theme.metricColor(root.section.temperatureC, "cpuTemp", Theme.metricHeading)
                            font.family: Theme.font
                            font.pixelSize: 12
                        }
                        Text {
                            text: root.cpuMode
                                ? ("Clock  " + (root.section.frequencyGHz == null
                                    ? "—" : root.section.frequencyGHz + " GHz")
                                    + " · " + (root.section.cores || "—") + " threads")
                                : ("Swap  " + root.formatBytes(root.section.swapUsedBytes)
                                    + " / " + root.formatBytes(root.section.swapTotalBytes))
                            color: Theme.metricLabel
                            font.family: Theme.font
                            font.pixelSize: 12
                        }
                    }
                }

                Row {
                    visible: root.cpuMode
                    spacing: Theme.gapSection
                    Text {
                        text: "Load  1 / 5 / 15 min    " + (root.section.load || []).map(n => n.toFixed(2)).join("   ")
                        font.family: Theme.font
                        font.pixelSize: 12
                        color: Theme.metricHeading
                    }
                    Text {
                        text: "Uptime  " + root.uptime(root.section.uptimeSeconds)
                        font.family: Theme.font
                        font.pixelSize: 12
                        color: Theme.metricValue
                    }
                }

                Rectangle { width: parent.width; height: 1; color: Theme.fineLine }

                Row {
                    width: parent.width
                    Text {
                        width: parent.width - 100
                        text: root.cpuMode ? "CPU utilization" : "Memory use"
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 12
                        font.bold: true
                    }
                    Text {
                        width: 100
                        horizontalAlignment: Text.AlignRight
                        text: "LAST 60 SECONDS"
                        color: Theme.metricLabel
                        font.family: Theme.font
                        font.pixelSize: 11
                    }
                }

                Canvas {
                    id: chart
                    width: popContents.width
                    height: 116
                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);
                        const points = root.snapshot.history || [];
                        const left = 3, top = 5, right = width - 3, bottom = height - 17;
                        const plotHeight = bottom - top;

                        ctx.lineWidth = 1;
                        ctx.strokeStyle = "rgba(190,210,229,0.11)";
                        for (let i = 0; i <= 4; i++) {
                            const y = top + plotHeight * i / 4;
                            ctx.beginPath();
                            ctx.moveTo(left, y);
                            ctx.lineTo(right, y);
                            ctx.stroke();
                        }
                        function plot(key, color) {
                            if (points.length < 2)
                                return;
                            ctx.strokeStyle = color;
                            ctx.lineWidth = 1.7;
                            ctx.lineJoin = "round";
                            ctx.beginPath();
                            const start = Math.max(0, points.length - 120);
                            const visible = points.slice(start);
                            for (let i = 0; i < visible.length; ++i) {
                                const value = Math.max(0, Math.min(100, Number(visible[i][key] || 0)));
                                const x = right - (right - left) * ((visible.length - 1 - i) / 119);
                                const y = bottom - plotHeight * value / 100;
                                if (i === 0) ctx.moveTo(x, y);
                                else ctx.lineTo(x, y);
                            }
                            ctx.stroke();
                        }
                        if (root.cpuMode) {
                            plot("user", Theme.plotPrimary);
                            plot("system", Theme.plotSecondary);
                        } else {
                            plot("ram", Theme.plotPrimary);
                        }
                        ctx.fillStyle = Theme.metricLabel;
                        ctx.font = "10px monospace";
                        ctx.fillText("-60s", 4, height - 3);
                        ctx.fillText("now", width - 26, height - 3);
                    }
                }

                Row {
                    spacing: Theme.gapColumn
                    Text {
                        text: root.cpuMode ? "● User" : "● RAM used"
                        color: Theme.plotPrimary
                        font.family: Theme.font
                        font.pixelSize: 11
                    }
                    Text {
                        visible: root.cpuMode
                        text: "● System"
                        color: Theme.plotSecondary
                        font.family: Theme.font
                        font.pixelSize: 11
                    }
                    Text {
                        text: "0–100%"
                        color: Theme.metricLabel
                        font.family: Theme.font
                        font.pixelSize: 11
                    }
                }

                Rectangle { width: parent.width; height: 1; color: Theme.fineLine }

                Row {
                    width: parent.width
                    Text {
                        width: parent.width - 130
                        text: root.cpuMode ? "Top CPU processes · 5s avg"
                                           : "Top memory processes · PSS preferred"
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 12
                        font.bold: true
                    }
                    Text {
                        width: 130
                        text: root.cpuMode ? "% of one logical CPU" : "resident memory"
                        horizontalAlignment: Text.AlignRight
                        color: Theme.metricLabel
                        font.family: Theme.font
                        font.pixelSize: 9
                    }
                }

                Repeater {
                    model: 10
                    delegate: Row {
                        id: processRow
                        required property int index
                        width: popContents.width
                        height: 20
                        readonly property var entry: index < root.rankings.length
                            ? root.rankings[index] : null

                        Text {
                            width: 25
                            color: Theme.metricEmpty
                            font.family: Theme.font
                            font.pixelSize: 11
                            text: String(processRow.index + 1).padStart(2, "0")
                        }
                        Text {
                            width: processRow.width - 155
                            elide: Text.ElideRight
                            color: processRow.entry ? Theme.processName : Theme.processEmpty
                            font.family: Theme.font
                            font.pixelSize: 12
                            text: processRow.entry
                                ? processRow.entry.name + " (" + processRow.entry.pid + ")"
                                : "—"
                        }
                        Text {
                            width: 130
                            horizontalAlignment: Text.AlignRight
                            color: Theme.metricValue
                            font.family: Theme.font
                            font.pixelSize: 12
                            text: !processRow.entry ? ""
                                : root.cpuMode
                                  ? processRow.entry.cpuPercent.toFixed(1) + "%"
                                  : root.formatBytes(processRow.entry.memoryBytes)
                                    + " " + processRow.entry.method
                        }
                    }
                }

                Text {
                    width: parent.width
                    text: root.cpuMode
                        ? "CPU time since sample · per-core process percentages"
                        : "PSS proportional shared RAM · RSS marked when used"
                    color: Theme.metricMuted
                    font.family: Theme.font
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }
            }
        }
    }

    function formatBytes(value) {
        if (value == null) return "—";
        let amount = Number(value);
        const names = ["B", "KiB", "MiB", "GiB", "TiB"];
        let unit = 0;
        while (amount >= 1024 && unit < names.length - 1) {
            amount /= 1024;
            unit++;
        }
        return amount.toFixed(unit === 0 ? 0 : 1) + " " + names[unit];
    }

    function acceptSnapshot() {
        const data = systemFile.text();
        if (!data) return;
        try {
            root.snapshot = JSON.parse(data);
            chart.requestPaint();
        } catch (error) {
            // Keep last valid frame across an atomic file replacement.
        }
    }

    FileView {
        id: systemFile
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/tensor-system-status.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.acceptSnapshot()
        onTextChanged: root.acceptSnapshot()
    }
}
