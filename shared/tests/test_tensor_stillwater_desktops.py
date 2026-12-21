"""Check dual-display policy, panel roles and safe output choices without hardware."""
from pathlib import Path
import runpy
import unittest
from unittest.mock import patch

CONFIG = Path(__file__).resolve().parents[2] / 'user/.config'
BAR = CONFIG / 'quickshell/tensor'
COMP = BAR / 'components'
AUDIO = runpy.run_path(str(BAR / 'scripts/stillwater-audio.py'))


class Desktops(unittest.TestCase):
    def test_routes(self):
        lua = (CONFIG / 'hypr/hyprland.lua').read_text()
        for key in ('SUPER + space', 'F4', 'XF86Search'):
            self.assertIn(f'hl.bind("{key}", primary_walker)', lua)
        for item in ('hl.get_monitor_at_cursor()', 'ws.monitor.name == m.name',
                     'ws.id ~= home.isolated', 'w.fullscreen == 2', 'homes[w.address] = nil'):
            self.assertIn(item, lua)
        self.assertNotIn('ghostty', lua.split('stillwater-desktop-float')[1].split('float = true')[0])

    def test_shared_window_cycle(self):
        lua = (CONFIG / 'hypr/hyprland.lua').read_text()
        self.assertEqual(lua.count('hl.bind("SUPER + F",'), 1)
        self.assertIn('hl.bind("SUPER + F", cycle_mode)', lua)
        wheel = lua.split('local function wheel_click()', 1)[1].split('local function sync_wheel()', 1)[0]
        for rule in ('pending.address == w.address', 'cycle_mode()', 'timeout = 360',
                     'hl.bind("mouse:274", wheel_click, { click = true })',
                     'hl.bind("mouse:274", hl.dsp.window.drag()'):
            self.assertIn(rule, wheel)
        for app in ('com.mitchellh.ghostty', 'Chatgpt'):
            self.assertIn(f'w.class ~= "{app}"', lua)

    def test_output_scoped_labels(self):
        shell = (BAR / 'shell.qml').read_text()
        self.assertIn('screen.name === "DP-3"', shell)
        self.assertIn('outputName: modelData.name', shell)
        for item in ('WorkspaceStrip', 'TrayIndicator', 'AudioIndicator', 'BluetoothIndicator', 'Clock'):
            source = (COMP / (item + '.qml')).read_text()
            self.assertIn('GlassHint {', source)
            self.assertNotIn('ToolTip.visible', source)
        self.assertIn('grabFocus: false', (COMP / 'GlassHint.qml').read_text())

    def test_format_bounds(self):
        for key, setting in [('speakers', (24, 48000)), ('phones', (32, 384000)),
                             ('airpods', (16, 48000)), ('speakers', (16, 176400))]:
            with self.assertRaises(ValueError):
                AUDIO['config']({key: setting})
        override = AUDIO['config']({'phones': (24, 96000)})
        self.assertIn('S24LE', override)
        self.assertIn('Speaker__sink', override)
        self.assertNotIn('SPDIF', override)

    def test_airpods_require_unique_connected_card(self):
        card = {'properties': {'device.api': 'bluez5', 'device.vendor.id': 'bluetooth:004c',
                               'device.product.id': '0x2027', 'object.id': '5'}}
        sink = {'name': 'test', 'properties': {'device.api': 'bluez5', 'device.id': '5'}}
        for cards, expected in [([], ''), ([card], 'airpods'), ([card, card], '')]:
            with patch.dict(AUDIO['discover'].__globals__, {
                'items': lambda kind: cards if kind == 'cards' else [sink],
                'call': lambda *args: 'test',
            }):
                self.assertEqual(AUDIO['discover']()[2], expected)

    def test_hidden_or_changed_profiles_are_not_offered(self):
        self.assertEqual(AUDIO['codecs']({'profiles': {
            'a2dp-sink': {'description': 'SBC', 'available': True},
            'a2dp-sink-sbc': {'description': 'SBC', 'available': False},
            'headset-head-unit': {'description': 'mSBC', 'available': True},
        }}), ['msbc'])
