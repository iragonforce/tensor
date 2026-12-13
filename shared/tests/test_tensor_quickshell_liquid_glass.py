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
        self.assertIn("capture.captureFrame()", src)
        self.assertIn("onHasContentChanged:", src)
        self.assertIn("console.info(\"tensor.glass:\"", src)
        self.assertIn("property real rimOnly: 1", src)
        self.assertNotIn("awww", src.split("import QtQuick", 1)[1])

    def test_chrome_and_refraction_present_in_three_preview_surfaces(self):
        for name in ("LeftPill.qml", "WorkspaceStrip.qml", "Clock.qml"):
            src = (ROOT / "components" / name).read_text()
            self.assertIn('import "glass"', src)
            self.assertIn("ChromeEdge {", src)
            self.assertIn("Refraction {", src)
            self.assertIn("captureEnabled: glassEdge.hovered", src)
            self.assertIn("restIntensity: 0.82", src)
            self.assertIn("GlassSheen { radius: root.radius }", src)
            self.assertIn('color: "#130D151E"', src)

    def test_glass_body_is_clear_not_legacy_gray(self):
        src = (GLASS / "GlassSheen.qml").read_text()
        self.assertIn("GradientStop", src)
        self.assertNotIn("#33BEBEBE", src)
        chrome = (GLASS / "ChromeEdge.qml").read_text()
        self.assertIn("property real restIntensity: 0.82", chrome)
        self.assertIn("property real echo: 0.28", chrome)

    def test_pilot_not_full_desktop_cutover(self):
        shell = (ROOT / "shell.qml").read_text()
        self.assertIn('screen.name === "DP-5"', shell)
        self.assertIn("margins {", shell)
        self.assertIn("top: 69", shell)
        self.assertIn("ExclusionMode.Ignore", shell)
        self.assertIn("glassWindowX: 8", shell)
        self.assertIn("glassWindowX: Math.round(", shell)
        self.assertIn("glassWindowX: rightPanel.screen.width", shell)
        self.assertIn("WorkspaceStrip {", shell)
        self.assertIn("Clock {", shell)


if __name__ == "__main__":
    unittest.main()
