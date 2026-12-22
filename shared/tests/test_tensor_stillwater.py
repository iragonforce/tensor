"""Check Stillwater roles against non-QML surfaces without a graphical session."""
import json
from pathlib import Path
import re
import unittest


CONFIG = Path(__file__).resolve().parents[2] / 'user/.config'
COMPONENTS = CONFIG / 'quickshell/tensor/components'


def roles(name):
    source = (COMPONENTS / name).read_text()
    return {key: json.loads(value) for key, value in
            re.findall(r'^var (\w+) = (.*);$', source, re.MULTILINE)}


class StillwaterTests(unittest.TestCase):
    def test_audio_osd_targets_main_output(self):
        for entry in [CONFIG / 'hypr/hyprland.lua', COMPONENTS / 'AudioIndicator.qml']:
            calls = [line.replace('", "', ' ') for line in entry.read_text().splitlines()
                     if 'swayosd-client' in line and '-volume' in line]
            self.assertTrue(calls)
            for line in calls:
                self.assertIn('swayosd-client --monitor DP-5', line)

    def test_shared_materials(self):
        theme = roles('Stillwater.js')
        for path, radius in [('walker/themes/expanded/style.css', 'menuRadius'),
                             ('swaync/style.css', 'panelRadius'),
                             ('swayosd/style.css', 'panelRadius'),
                             ('eww/eww.scss', 'menuRadius')]:
            with self.subTest(path=path):
                css = (CONFIG / path).read_text()
                self.assertIn(theme['text'], css)
                self.assertIn(f"border-radius: {theme[radius]}px", css)
        for path in ['eww/eww.scss', 'swayosd/style.css']:
            self.assertIn(theme['accent'], (CONFIG / path).read_text())
        for path in ['swaync/style.css', 'eww/eww.scss']:
            self.assertIn(theme['secondary'], (CONFIG / path).read_text())
        self.assertIn('Theme.frost', (COMPONENTS / 'GlassPopupSurface.qml').read_text())

    def test_swaync_matches_notification_details(self):
        theme = roles('Stillwater.js')
        css = (CONFIG / 'swaync/style.css').read_text()
        for key in ('accent', 'highlight', 'metricCritical'):
            self.assertIn(theme[key], css)
        self.assertIn(f"border-radius: {theme['menuRadius']}px", css)
        # Quickshell uses AARRGGBB; GTK uses RGB and fractional alpha.
        gradient = css.split('linear-gradient(', 1)[1].split(';', 1)[0]
        for key in ('detailTop', 'detailShoulder', 'detailBody', 'detailBottom'):
            a, r, g, b = bytes.fromhex(theme[key][1:])
            stop = f'rgba({r}, {g}, {b}, {a / 255:.2f})'
            self.assertIn(stop, gradient)
            gradient = gradient.split(stop, 1)[1]

    def test_motion_units(self):
        motion = roles('Motion.js')
        self.assertEqual(json.loads((CONFIG / 'swaync/config.json').read_text())['transition-time'],
                         motion['standard'])
        for path, keys in [('swaync/style.css', ['quick', 'standard']),
                           ('walker/themes/expanded/style.css', ['quick']),
                           ('eww/eww.scss', ['standard', 'deliberate'])]:
            css = (CONFIG / path).read_text()
            for key in keys:
                self.assertIn(f'{motion[key]}ms', css, path)
        lua = (CONFIG / 'hypr/hyprland.lua').read_text()
        leaves = dict(re.findall(r'\["leaf"\] = "(\w+)".*?\["speed"\] = ([\d.]+)', lua))
        for leaf, key in [('windowsIn', 'deliberate'), ('windowsOut', 'standard'),
                          ('layersIn', 'standard'), ('layersOut', 'quick'),
                          ('workspaces', 'deliberate')]:
            self.assertEqual(round(float(leaves[leaf]) * 100), motion[key], leaf)

    def test_eww_uses_gtk_model_for_every_window(self):
        source = (CONFIG / 'eww/eww.yuck').read_text()
        windows = re.split(r'(?m)^\(defwindow ', source)[1:]
        self.assertGreaterEqual(len(windows), 4)
        for window in windows:
            self.assertIn(':monitor \'["LG ULTRAWIDE", 0]\'', window, window.split()[0])
        self.assertIn(':width "100%" :height "100%"', source)

    def test_eww_launch_has_local_mount_view_and_fallback(self):
        script = (CONFIG / 'hypr/scripts/session-start.sh').read_text()
        self.assertIn('bwrap --bind / / --tmpfs /mnt/nexus-smb -- eww daemon --no-daemonize', script)
        self.assertIn('run_once eww-daemon eww daemon', script)
