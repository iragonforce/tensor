#!/usr/bin/env python3
"""Guardrails for expanded Tensor glass popovers (Git staged, no host changes)."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
C = ROOT / "user/.config/quickshell/tensor/components"


class LargeGlassPopupsTests(unittest.TestCase):
    def test_shared_native_optics_not_additional_screen_capture(self):
        src = (C / "GlassPopupSurface.qml").read_text()
        for required in ('import "glass"', "GlassSheen {", "ChromeEdge {",
                         "restIntensity: 0.82", 'color: "#A8121821"'):
            self.assertIn(required, src)
        self.assertNotIn("ScreencopyView", re.sub(r"//[^\n]*", "", src))
        self.assertIn("Refraction {", src)
        self.assertIn("opticalCaptureEnabled", src)
        self.assertIn("captureEnabled: root.opticalCaptureEnabled && root.opticalLive", src)

    def test_all_original_native_popovers_are_larger_and_optical(self):
        widths = {
            "GpuIndicator.qml": 430,
            "SystemIndicator.qml": 610,
            "SsdIndicator.qml": 680,
            "NetworkIndicator.qml": 540,
        }
        for filename, width in widths.items():
            src = (C / filename).read_text()
            self.assertIn("PopupWindow {", src)
            self.assertIn(f"implicitWidth: {width}", src)
            self.assertIn("GlassPopupSurface {", src)
            self.assertIn("BackgroundEffect.blurRegion: Region { item: glassCard }", src)
            self.assertIn("opticalScreen:", src)
            self.assertIn("opticalWindowX:", src)
            self.assertIn("opticalWindowY:", src)
            self.assertIn("opticalCaptureEnabled:", src)
            self.assertIn("opticalLive: true", src)
            self.assertNotIn("ScreencopyView {", src)
            self.assertIn("anchor.item: root", src)
        for filename in ("NetworkIndicator.qml", "SsdIndicator.qml",
                         "SystemIndicator.qml", "GpuIndicator.qml"):
            src = (C / filename).read_text()
            self.assertIn("FileView {", src)
            self.assertIn("onLoaded: root.acceptSnapshot()", src)

    def test_power_menu_enlarged_but_actions_preserved(self):
        src = (C / "PowerMenu.qml").read_text()
        self.assertIn("implicitWidth: 560", src)
        self.assertIn("implicitHeight: 210", src)
        self.assertIn("GlassPopupSurface {", src)
        self.assertIn("BackgroundEffect.blurRegion: Region { item: menu }", src)
        self.assertIn("opticalScreen: popup.screen", src)
        self.assertIn("opticalCaptureEnabled: popup.visible", src)
        self.assertIn("opticalLive: true", src)
        for item in ("poweroff", "reboot", "hyprlock", "suspend",
                     "HyprlandFocusGrab", "onCleared: popup.dismissed()"):
            self.assertIn(item, src)

    def test_native_audio_has_advanced_eww_fallback_and_all_controls(self):
        indicator = (C / "AudioIndicator.qml").read_text()
        menu = (C / "AudioMenu.qml").read_text()
        self.assertEqual(indicator.count("audioPopup.visible = !audioPopup.visible"), 2)
        self.assertIn("AudioMenu {", indicator)
        self.assertNotIn('["eww", "open", "--toggle", "audio-menu"]', indicator)
        for required in (
            "PopupWindow {", "implicitWidth: 540", "implicitHeight: 520",
            "grabFocus: true", "BackgroundEffect.blurRegion: Region { item: glassCard }",
            "GlassPopupSurface {", "PwObjectTracker {", "onMoved: popup.setVolume(value)",
            '"set-sink-volume"', '"set-sink-mute"', '"set-source-mute"',
            'pactl set-default-sink', 'pactl move-sink-input', "Edifier", "Beyerdynamic",
            '["eww", "open", "--toggle", "audio-menu"]',
        ):
            self.assertIn(required, menu)
        for unchanged in ("swayosd-client", '/audio-output.sh", "toggle"'):
            self.assertIn(unchanged, indicator)
        self.assertNotIn("ScreencopyView", menu)
        for optical in ("opticalScreen:", "opticalWindowX:", "opticalWindowY:",
                        "opticalCaptureEnabled:", "opticalLive: true"):
            self.assertIn(optical, menu)

    def test_existing_bar_not_repositioned(self):
        src = (C.parent / "shell.qml").read_text()
        self.assertIn("exclusiveZone: 50", src)
        self.assertEqual(src.count("top: 8"), 3)
        self.assertIn("AudioIndicator { glassEmbedded: true }", src)
        self.assertIn("WorkspaceStrip {", src)

    def test_all_qml_changed_files_have_balanced_curly_braces(self):
        # Rough structural sanity check; host qmllint is the final syntax gate.
        files = ("GlassPopupSurface.qml", "AudioMenu.qml", "AudioIndicator.qml",
                 "GpuIndicator.qml", "SystemIndicator.qml", "SsdIndicator.qml",
                 "NetworkIndicator.qml", "PowerMenu.qml")
        for filename in files:
            src = (C / filename).read_text()
            self.assertEqual(src.count("{"), src.count("}"), filename)

    def test_actual_shader_preview_is_separate_and_non_destructive(self):
        demo = (ROOT / "experiments/popup-refraction-preview/shell.qml").read_text()
        runner = (ROOT / "experiments/popup-refraction-preview/run.sh").read_text()
        self.assertIn("PopupWindow {", demo)
        self.assertIn("GlassPopupSurface {", demo)
        self.assertIn("opticalLive: true", demo)
        self.assertIn("BackgroundEffect.blurRegion", demo)
        self.assertIn("opticalCard.mapToGlobal(0, 0)", demo)
        self.assertIn("hyprctl getoption decoration:blur:enabled", runner)
        self.assertIn("ext_background_effect_manager_v1", runner)
        self.assertIn('qs -p "$root/experiments/popup-refraction-preview/shell.qml"', runner)
        self.assertNotIn("systemctl", runner)
        self.assertNotIn("hyprctl keyword", runner)
        self.assertNotIn("pkill", runner)

    def test_deployment_guards_and_restores_original_state(self):
        script = (ROOT / "scripts/deploy-quickshell-glass-popovers.sh").read_text()
        self.assertIn("preserve live changes in", script)
        self.assertIn("ROLLBACK: restore original popovers", script)
        self.assertIn("systemctl --user stop", script)
        self.assertIn("systemctl --user start", script)
        self.assertNotIn("pkill", script)
        self.assertNotIn("hyprctl reload", script)
        self.assertIn("quickshell-bar.service", script)


if __name__ == "__main__":
    unittest.main()
