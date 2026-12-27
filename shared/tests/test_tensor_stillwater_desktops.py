"""Check dual-display policy, panel roles and safe output choices without hardware."""
from pathlib import Path
import runpy
import shutil
import subprocess
import unittest
from unittest.mock import Mock, patch

CONFIG = Path(__file__).resolve().parents[2] / 'user/.config'
BAR = CONFIG / 'quickshell/tensor'
COMP = BAR / 'components'
AUDIO = runpy.run_path(str(BAR / 'scripts/stillwater-audio.py'))


class Desktops(unittest.TestCase):
    @unittest.skipUnless(shutil.which('lua'), 'requires Lua for the compositor callback')
    def test_active_float_guard(self):
        lua = (CONFIG / 'hypr/hyprland.lua').read_text()
        start = lua.index('    local function fit(w, m)')
        end = lua.index('\nend', start)
        guard = lua[start:end]
        harness = r"""
local events, timer, calls = {}, nil, 0
local w = {mapped=true, floating=true, fullscreen=0, class='probe', size={x=3800,y=2500}}
local m = {width=3440, height=1440, transform=0, scale=1, dpms_status=true,
    reserved={left=0,right=0,top=58,bottom=0}, active_workspace={id=1,get_windows=function() return {w} end}}
hl = {
    on=function(k,f) events[k]=f end,
    timer=function(f,t) assert(not timer and t.type=='repeat'); timer=f; return {} end,
    get_monitors=function() return {m} end,
    dsp={window={resize=function(op) return op end}},
    dispatch=function(op) assert(op.window==w and not op.relative); calls=calls+1; w.size=op end,
}
""" + guard + r"""
assert(not timer)
events['window.open'](); events['window.active'](); events['window.update_state']()
timer(); assert(w.size.x==3430 and w.size.y==1372)
m.width,m.height,m.scale,m.transform = 3840,2160,1.6666666269302368,3
timer(); assert(w.size.x==1286 and w.size.y==1372)
w.size={x=640,y=2500}; timer(); assert(w.size.x==640 and w.size.y==2236)
timer(); w.size={x=3800,y=2500}; w.floating=false; timer()
w.floating=true; w.fullscreen=2; timer(); w.fullscreen=0; w.hidden=true; timer()
w.hidden=false; w.class=''; timer(); w.class='steam_app_431960'; w.title=''; timer()
w.class='probe'; m.dpms_status=false; timer(); assert(calls==3)
"""
        subprocess.run(['lua', '-'], input=harness, text=True, check=True)

    def test_glass_menu_contract(self):
        lua = (CONFIG / 'hypr/hyprland.lua').read_text()
        overlay = (CONFIG.parent / 'overlays/hyprglass-menu.patch').read_text()
        self.assertIn('material("stillwater_menu", 9, 18, 0.36, 0.64)', lua)
        self.assertIn('customPresets.contains("stillwater_menu")', overlay)
        self.assertIn('traits.overrideRedirect && traits.preventsFocus', overlay)
        self.assertIn('isSessionLocked()', overlay)
        self.assertIn('maskInfo.alphaThreshold = threshold', overlay)
        self.assertIn('data.blur = false;', overlay)
        self.assertIn('maskMode == 2', overlay)
        self.assertIn('menu > menuitem', (CONFIG / 'gtk-3.0/gtk.css').read_text())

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
        for function in ('primary_walker()', 'desktop_slots(m)'):
            body = lua.split('local function ' + function, 1)[1].split('\nend', 1)[0]
            self.assertIn('type(ws.id) == "number" and ws.id > 0', body)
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
