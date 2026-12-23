#!/usr/bin/env python3
"""Static guardrails for Tensor's opt-in, preview-only native liquid glass."""
from pathlib import Path
import hashlib
import unittest

ROOT = Path(__file__).resolve().parents[2] / "user/.config/quickshell/tensor"
GLASS = ROOT / "components/glass"


def git_blob_sha(payload: bytes) -> str:
    header = f"blob {len(payload)}".encode() + bytes([0])
    return hashlib.sha1(header + payload).hexdigest()


class GlassPreviewTests(unittest.TestCase):
    def test_upstream_compiled_shaders_are_exact(self):
        for name, blob in (
            ("chromeedge.frag.qsb", "c7ac3b77516fd1738100deb6efddaacd75563a64"),
            ("refract.frag.qsb", "9f3c92dbe2a34a23bcbaf12d8d9c1d1c63e5e3cf"),
        ):
            self.assertEqual(git_blob_sha((GLASS / name).read_bytes()), blob)
        self.assertIn("MIT License", (GLASS / "LICENSE-upstream.txt").read_text())

    def test_screen_capture_requires_hover_and_visible_target(self):
        src = (GLASS / "Refraction.qml").read_text()
        self.assertIn("root.ipc.dpmsStatus === true", src)
        self.assertIn("root.displayAwake", src)
        self.assertIn("captureAllowed", src)
        self.assertIn("target.visible && target.opacity > 0.01", src)
        self.assertIn("captureSource: root.captureAllowed ? root.screen : null", src)
        self.assertIn("live: root.captureAllowed && root.captureEnabled", src)
        self.assertNotIn("capture.captureFrame();", src)
        self.assertIn("onHasContentChanged:", src)
        self.assertIn("console.info(\"glass:\"", src)
        self.assertIn("property real rimOnly: 1", src)
        self.assertNotIn("awww", src.split("import QtQuick", 1)[1])

    def test_production_surfaces_use_compositor_material_without_capture(self):
        for name in ("LeftPill.qml", "WorkspaceStrip.qml", "Clock.qml"):
            src = (ROOT / "components" / name).read_text()
            self.assertIn('import "glass"', src)
            self.assertIn("ChromeEdge {", src)
            self.assertNotIn("Refraction {", src)
            self.assertNotIn("ScreencopyView {", src)
            self.assertIn("restIntensity: 0.82", src)
            if name == "Clock.qml":
                self.assertIn("GlassSheen { radius: root.radius; visible: !root.glassEmbedded }", src)
                self.assertIn('root.glassEmbedded ? "transparent" : Theme.clear', src)
            else:
                self.assertIn("GlassSheen { radius: root.radius }", src)
                self.assertIn('color: Theme.clear', src)

    def test_glass_body_is_clear_not_legacy_gray(self):
        src = (GLASS / "GlassSheen.qml").read_text()
        self.assertIn("GradientStop", src)
        self.assertNotIn("#33BEBEBE", src)
        chrome = (GLASS / "ChromeEdge.qml").read_text()
        self.assertIn("property real restIntensity: 0.82", chrome)
        self.assertIn("property real echo: 0.28", chrome)

    def test_telemetry_trailing_values_anchor_the_group_gap(self):
        components = ROOT / "components"
        for name in ("SystemIndicator.qml", "GpuIndicator.qml"):
            with self.subTest(name=name):
                header = (components / name).read_text().split("PopupWindow {", 1)[0]
                self.assertEqual(header.count("fontSizeMode: Text.HorizontalFit"), 2)
                self.assertEqual(header.count("width: 24"), 2)
                self.assertIn("horizontalAlignment: Text.AlignRight", header.rsplit("Text {", 1)[1])
                if name == "SystemIndicator.qml":
                    self.assertIn("root.cpuMode ? Text.AlignLeft : Text.AlignRight", header)
        network = (components / "NetworkIndicator.qml").read_text().split("id: labels", 1)[1]
        self.assertIn("width: 16", network.split("Icons.globe", 1)[0])

    def test_right_readouts_use_compact_embedded_spacing(self):
        shell = (ROOT / "shell.qml").read_text()
        self.assertIn("id: rightReadouts", shell)
        self.assertIn("spacing: 2", shell.split("id: rightReadouts", 1)[1].split("}", 1)[0])
        expected = {
            "TrayIndicator.qml": "root.glassEmbedded ? 8 : 16",
            "BluetoothIndicator.qml": "root.glassEmbedded ? 14 : 26",
            "AudioIndicator.qml": "root.glassEmbedded ? 14 : 26",
            "SsdIndicator.qml": "root.glassEmbedded ? 14 : 26",
            "SystemIndicator.qml": "root.glassEmbedded ? 16 : 26",
            "GpuIndicator.qml": "root.glassEmbedded ? 14 : 26",
            "NetworkIndicator.qml": "root.glassEmbedded ? 12 : 14",
            "Clock.qml": "root.glassEmbedded ? 18 : 28",
        }
        for filename, value in expected.items():
            self.assertIn(value, (ROOT / "components" / filename).read_text())

    def test_missing_battery_theme_icon_uses_bundled_fallback(self):
        tray = (ROOT / "components/TrayIndicator.qml").read_text()
        self.assertIn("image:", tray)
        self.assertIn("battery-100", tray)
        self.assertIn("../assets/battery-100.svg", tray)
        svg = ROOT / "assets/battery-100.svg"
        self.assertIn("<svg", svg.read_text())

    def test_system_tray_is_visible_when_sni_items_exist(self):
        tray = (ROOT / "components/TrayIndicator.qml").read_text()
        self.assertIn("visible: SystemTray.items.values.length > 0", tray)
        self.assertNotIn("SystemTray.items.count", tray)
        self.assertIn("model: SystemTray.items", tray)
        self.assertIn("entry.activate()", tray)
        self.assertIn("entry.display(root.panelWindow", tray)

    def test_right_hand_monolithic_glass_capsule(self):
        shell = (ROOT / "shell.qml").read_text()
        self.assertIn('import "components/glass"', shell)
        self.assertNotIn("Refraction {", shell)
        self.assertEqual(shell.count("id: rightPreview"), 1)
        self.assertIn("implicitWidth: rightReadouts.implicitWidth + 12", shell)
        self.assertIn("spacing: 2", shell)
        for name in ("TrayIndicator", "BluetoothIndicator", "AudioIndicator",
                     "SsdIndicator", "GpuIndicator", "NetworkIndicator", "Clock"):
            self.assertIn(name + " {", shell)
            self.assertIn("glassEmbedded: true", shell)
        self.assertIn('SystemIndicator { dashboard: rightPanel; kind: "memory"; glassEmbedded: true }', shell)
        self.assertIn('SystemIndicator { dashboard: rightPanel; kind: "cpu"; glassEmbedded: true }', shell)

    def test_telemetry_components_are_not_replaced(self):
        for name in ("TrayIndicator.qml", "BluetoothIndicator.qml",
                     "AudioIndicator.qml", "SsdIndicator.qml",
                     "SystemIndicator.qml", "GpuIndicator.qml",
                     "NetworkIndicator.qml", "Clock.qml"):
            source = (ROOT / "components" / name).read_text()
            self.assertIn("property bool glassEmbedded: false", source)
            self.assertIn("border.width: root.glassEmbedded ? 0 : 1", source)
        for name in ("SsdIndicator.qml", "SystemIndicator.qml",
                     "GpuIndicator.qml", "NetworkIndicator.qml"):
            source = (ROOT / "components" / name).read_text()
            self.assertIn("FileView {", source)
            self.assertIn('Quickshell.env("XDG_RUNTIME_DIR")', source)
            self.assertIn("onLoaded: root.acceptSnapshot()", source)
        clock = (ROOT / "components/Clock.qml").read_text()
        self.assertIn("visible: !root.glassEmbedded", clock)
        self.assertIn("root.enableSurface && root.displayAwake",
                      (GLASS / "Refraction.qml").read_text())

    def test_production_bar_single_reserved_top_row(self):
        shell = (ROOT / "shell.qml").read_text()
        self.assertIn('screen.name === "DP-5"', shell)
        self.assertIn("margins {", shell)
        self.assertIn("top: 8", shell)
        self.assertIn("exclusiveZone: 50", shell)
        self.assertEqual(shell.count("exclusionMode: ExclusionMode.Ignore"), 2)
        self.assertNotIn("top: 69", shell)
        self.assertNotIn("Waybar", shell)
        self.assertIn("ExclusionMode.Ignore", shell)
        self.assertIn("left: 8", shell)
        self.assertIn("right: 8", shell)
        self.assertNotIn("captureEnabled:", shell)
        self.assertIn("WorkspaceStrip {", shell)
        self.assertIn("Clock {", shell)


if __name__ == "__main__":
    unittest.main()
