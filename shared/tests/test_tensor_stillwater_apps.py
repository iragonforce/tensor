"""Check shared Stillwater application roles without starting GUI clients."""
import configparser
from pathlib import Path
import re
import unittest


CONFIG = Path(__file__).resolve().parents[2] / 'user/.config'


class StillwaterApplications(unittest.TestCase):
    def test_application_colors_match_shell(self):
        js = (CONFIG / 'quickshell/tensor/components/Stillwater.js').read_text()
        roles = dict(re.findall(r'var (\w+) = "#([\dA-F]+)";', js))
        base, text, accent = roles['clear'][-6:], roles['text'], roles['accent']
        for filename in ('ghostty/config', 'gtk-3.0/gtk.css', 'dolphin/black-background.qss',
                         'btop/themes/Stillwater.theme'):
            content = (CONFIG / filename).read_text().upper()
            for value in (base, text, accent):
                self.assertIn('#' + value, content, filename)
        qt = configparser.ConfigParser()
        qt.read(CONFIG / 'qt-palette/Stillwater.conf')
        for state in ['active', 'disabled', 'inactive']:
            palette = qt['ColorScheme'][state + '_colors'].upper().split(', ')
            self.assertEqual(len(palette), 21)
            self.assertEqual(palette[9], '#FF' + base)
            if state == 'active':
                self.assertEqual(palette[6], '#FF' + text)
                self.assertEqual(palette[12], '#FF' + accent)
                self.assertEqual(palette[13], '#FF' + base)

    def test_terminal_colors_and_transparency(self):
        source = (CONFIG / 'ghostty/config').read_text()
        slots = re.findall(r'^palette = (\d+)=#[0-9a-fA-F]{6}$', source, re.M)
        self.assertEqual(sorted(map(int, slots)), list(range(16)))
        self.assertIn('background-opacity = 0.85', source)
        self.assertIn('+theme_background = false',
                      (CONFIG.parent / 'overlays/btop-colors.patch').read_text())

    def test_dolphin_uniform_view_and_scoped_glass(self):
        scheme = configparser.ConfigParser()
        scheme.read(CONFIG.parent / '.local/share/color-schemes/StillwaterDolphin.colors')
        view = scheme['Colors:View']
        self.assertEqual(view['BackgroundNormal'], view['BackgroundAlternate'])
        base = '#' + ''.join(f'{int(part):02X}' for part in view['BackgroundNormal'].split(','))
        css = (CONFIG / 'dolphin/black-background.qss').read_text()
        self.assertIn('alternate-background-color: ' + base, css)
        self.assertIn('selection-background-color: #A8D8D2', css)
        self.assertIn('+ColorScheme=StillwaterDolphin',
                      (CONFIG.parent / 'overlays/dolphin-stillwater.patch').read_text())
        lua = (CONFIG / 'hypr/hyprland.lua').read_text()
        rule = lua.split('stillwater-dolphin-glass', 1)[1].split('})', 1)[0]
        self.assertIn(r'^org\.kde\.dolphin$', rule)
        self.assertIn('fullscreen = false', rule)
        self.assertIn('0.85 override 0.85 override', rule)

    def test_menu_exit_is_scoped_to_anonymous_x11_floats(self):
        lua = (CONFIG / 'hypr/hyprland.lua').read_text()
        rule = lua.split('stillwater-menu-exit', 1)[1].split('})', 1)[0]
        for guard in ('xwayland = true', 'float = true', 'class = "^$"', 'title = "^$"',
                      'fullscreen = false', 'pin = false', 'no_initial_focus = true', 'no_anim = true'):
            self.assertIn(guard, rule)
