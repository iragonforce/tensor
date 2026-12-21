"""Keep Stillwater chrome limited to controls, not web pages or profiles."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2] / 'user'


class Interiors(unittest.TestCase):
    def test_browser_scope(self):
        css = (ROOT / 'overlays/zen/userChrome.css').read_text()
        self.assertEqual(css.count('@-moz-document'), 1)
        self.assertIn('url("chrome://browser/content/browser.xhtml")', css)
        self.assertIn('prefers-reduced-motion: no-preference', css)
        self.assertNotIn('@import', css)
        self.assertEqual(css.count('{'), css.count('}'))

    def test_shared_roles(self):
        gtk = (ROOT / '.config/gtk-3.0/gtk.css').read_text()
        zen = (ROOT / 'overlays/zen/userChrome.css').read_text()
        for color in ('#192330', '#A8D8D2', '#F1F6F8'):
            self.assertIn(color, gtk)
            self.assertIn(color, zen)
        for selector in ('menuitem:hover', 'filechooser entry:focus', 'tooltip label'):
            self.assertIn(selector, gtk)
