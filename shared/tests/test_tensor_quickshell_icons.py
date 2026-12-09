#!/usr/bin/env python3
"""Verify Tensor's Material icon registry and hardware-pill imports.

Nerd Fonts 3.5.1 glyphnames.json is the reference. Actual optical alignment
and font availability still require live Quickshell preview validation.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2] / "user/.config/quickshell/tensor/components"
ICONS = {
    "bluetooth": 0xF00AF,
    "bluetoothOff": 0xF00B2,
    "headphones": 0xF02CB,
    "speakers": 0xF04C3,
    "muted": 0xF075F,
    "volume": 0xF057E,
    "disk": 0xF02CA,
    "memory": 0xF035B,
    "cpu": 0xF061A,
    "gpu": 0xF0FB2,
    "ethernet": 0xF0200,
    "ethernetOff": 0xF0202,
}
USAGES = {
    "BluetoothIndicator.qml": ("bluetooth", "bluetoothOff"),
    "AudioIndicator.qml": ("headphones", "speakers", "muted", "volume"),
    "SsdIndicator.qml": ("disk",),
    "SystemIndicator.qml": ("cpu", "memory"),
    "GpuIndicator.qml": ("gpu",),
    "NetworkIndicator.qml": ("ethernet", "ethernetOff"),
}


class IconSystemTests(unittest.TestCase):
    def test_registry_values_match_verified_codepoints(self):
        source = (ROOT / "Icons.js").read_text()
        self.assertTrue(source.startswith(".pragma library"))
        for key, cp in ICONS.items():
            with self.subTest(key=key):
                pattern = rf'var {re.escape(key)} = "([^"]+)";'
                match = re.search(pattern, source)
                self.assertIsNotNone(match, key)
                self.assertEqual(match.group(1), chr(cp))

    def test_all_hardware_components_import_registry(self):
        for filename, names in USAGES.items():
            with self.subTest(component=filename):
                source = (ROOT / filename).read_text()
                self.assertIn('import "Icons.js" as Icons', source)
                for name in names:
                    self.assertIn(f"Icons.{name}", source)

    def test_preserve_application_tray_icons(self):
        tray = (ROOT / "TrayIndicator.qml").read_text()
        self.assertIn("iconSlot.modelData.icon", tray)
        self.assertNotIn('import "Icons.js"', tray)


if __name__ == "__main__":
    unittest.main()
