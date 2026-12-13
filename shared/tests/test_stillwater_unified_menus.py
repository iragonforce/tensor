#!/usr/bin/env python3
"""Static guardrails for opt-in GTK Stillwater menu styling."""
from pathlib import Path
import re
import unittest
import tomllib

ROOT = Path(__file__).resolve().parents[2]


class StillwaterMenusTests(unittest.TestCase):
    def test_surfaces_share_neutral_glass_tokens(self):
        paths = [
            "user/.config/walker/themes/expanded/style.css",
            "user/.config/swaync/style.css",
            "user/.config/hypr/scripts/audio-switcher.sh",
        ]
        for path in paths:
            css = (ROOT / path).read_text()
            self.assertIn("rgba(16, 21, 29,", css)
            self.assertIn("#F1F6F8", css)
            self.assertIn("rgba(255, 255, 255,", css)
            self.assertEqual(css.count("{"), css.count("}"))
            # GTK 4.24+ Walker explicitly requests blur; GTK3/GTK4 styles
            # for SwayNC and the legacy audio selector must not use it.
            if path == "user/.config/walker/themes/expanded/style.css":
                self.assertIn("backdrop-filter: blur(20px);", css)
                self.assertIn(".box-wrapper {", css)
            else:
                self.assertNotIn("backdrop-filter:", css)

    def test_walker_class_names_match_unmodified_xml(self):
        css = (ROOT / "user/.config/walker/themes/expanded/style.css").read_text()
        layout = (ROOT / "user/.config/walker/themes/expanded/layout.xml").read_text()
        for cls in ("box-wrapper", "input"):
            self.assertIn("." + cls, css)
            self.assertIn('name="' + cls + '"', layout)
        for cls in ("item-box", "item-text"):
            self.assertIn("." + cls, css)
        self.assertIn("child:selected .item-box", css)
        config = tomllib.loads((ROOT / "user/.config/walker/config.toml").read_text())
        self.assertEqual(config["theme"], "expanded")
        self.assertTrue(config["ext_background_effect_blur"])
        self.assertEqual(config["providers"]["actions"]["runner"][0]["bind"], "Return")

    def test_swaync_toast_and_center_selectors(self):
        css = (ROOT / "user/.config/swaync/style.css").read_text()
        for selector in (".notification", ".notification-content",
                         ".control-center", ".widget-title", ".widget-dnd",
                         ".notification-action", ".blank-window"):
            self.assertIn(selector, css)
        self.assertIn("margin: 4px 8px", css)

    def test_audio_routing_and_keyboard_actions_retained(self):
        audio = (ROOT / "user/.config/hypr/scripts/audio-switcher.sh").read_text()
        for marker in ("def select_device(device):", '"set-default-sink"',
                       '"move-sink-input"', "Gdk.KEY_1", "Gdk.KEY_2",
                       "Gdk.KEY_Escape", "Gtk.main()"):
            self.assertIn(marker, audio)

    def test_walker_blur_correction_is_version_guarded(self):
        script = (ROOT / "scripts/deploy-stillwater-walker-blur.sh").read_text()
        self.assertIn("require Walker >=2.17.2", script)
        self.assertIn("require gtk4 >=4.24", script)
        self.assertIn("preserve unknown Walker edits", script)
        self.assertNotIn("systemctl", script)
        self.assertNotIn("hyprctl", script)
        self.assertNotIn("pkill", script)

    def test_deployment_guard_does_not_modify_other_desktop_services(self):
        script = (ROOT / "scripts/deploy-stillwater-menus.sh").read_text()
        self.assertIn("preserve unknown live edits", script)
        self.assertIn("swaync-client --reload-css", script)
        self.assertNotIn("hyprctl reload", script)
        self.assertNotIn("pkill", script)
        self.assertNotIn("rm -rf", script)


if __name__ == "__main__":
    unittest.main()
