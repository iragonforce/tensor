"""Check dual-display policy, panel roles and safe output choices without hardware."""
from pathlib import Path
import runpy
import unittest
from unittest.mock import Mock, patch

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

    def test_local_slot_ranges_and_non_numeric_workspaces(self):
        lua = (CONFIG / 'hypr/hyprland.lua').read_text()
        self.assertIn('local first = m.name == "DP-3" and 10 or 1', lua)
        self.assertIn('local target = tostring(slots[slot])', lua)
        self.assertIn('local slots, live = desktop_slots(m)', lua)
        self.assertIn('for id = 19, 999 do', lua)
        self.assertEqual(lua.count('type(ws.id) == "number" and ws.id > 0'), 2)
        self.assertIn('desktop_key(slot, true)', lua)
        strip = (COMP / 'WorkspaceStrip.qml').read_text()
        self.assertIn('return root.slots.indexOf(id) + 1', strip)
        self.assertIn('root.localNumber(workspaceButton.workspace.id)', strip)

    def test_panel_and_power_actions(self):
        shell = (BAR / 'shell.qml').read_text()
        self.assertIn('[rightPanel, rightPanel.pinned]', shell)
        self.assertIn('onCleared: rightPanel.dismiss()', shell)
        self.assertNotIn('btop-widget', (COMP / 'SsdIndicator.qml').read_text())
        clock = (COMP / 'Clock.qml').read_text()
        self.assertIn('root.count = state.count', clock)
        self.assertIn('armed = false; root.toggleCenter()', clock)
        power = (COMP / 'PowerMenu.qml').read_text()
        self.assertIn('"systemd-run", "--user"', power)
        self.assertIn('caffeinate" off && exec "$HOME/.local/bin/hibernate"', power)
        self.assertNotIn('"suspend"', power)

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
        for item in ('WorkspaceStrip', 'TrayIndicator', 'BluetoothIndicator', 'Clock'):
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

    def test_airpods_pairing_identity(self):
        def obj(**overrides):
            device = dict(Paired=True, Modalias='bluetooth:v004Cp2027d0001', Alias='Headset')
            return {'org.bluez.Device1': {**device, **overrides}}

        lookup = AUDIO['paired_airpods']
        self.assertEqual(lookup({'one': obj(), 'other': obj(Modalias='usb:v004Cp2027d0001')}), 'one')
        for devices in ({}, {'one': obj(Paired=False)}, {'one': obj(Blocked=True)},
                        {'one': obj(Modalias='', Alias='AirPods')}, {'a': obj(), 'b': obj()}):
            with self.assertRaises(RuntimeError):
                lookup(devices)

    def test_select_only_connects_missing_airpods(self):
        sink = {'name': 'test', 'index': 3}
        for available in (True, False):
            with patch.dict(AUDIO['select'].__globals__, {
                'discover': lambda: ({'airpods': sink} if available else {}, None, 'airpods'),
                'items': lambda kind: [], 'call': Mock(), 'connect_airpods': Mock(return_value=sink),
            }) as env:
                AUDIO['select']('airpods')
                self.assertEqual(env['connect_airpods'].call_count, int(not available))
                env['call'].assert_called_once_with('pactl', 'set-default-sink', 'test')

    def test_failed_connection_leaves_routing_alone(self):
        with patch.dict(AUDIO['select'].__globals__, {
            'discover': lambda: ({}, None, ''), 'call': Mock(),
            'connect_airpods': Mock(side_effect=RuntimeError('Offline')),
        }) as env:
            for key in ('speakers', 'airpods'):
                with self.assertRaises(RuntimeError):
                    AUDIO['select'](key)
            env['connect_airpods'].assert_called_once_with()
            env['call'].assert_not_called()

    def test_hidden_or_changed_profiles_are_not_offered(self):
        self.assertEqual(AUDIO['codecs']({'profiles': {
            'a2dp-sink': {'description': 'SBC', 'available': True},
            'a2dp-sink-sbc': {'description': 'SBC', 'available': False},
            'headset-head-unit': {'description': 'mSBC', 'available': True},
        }}), ['msbc'])
