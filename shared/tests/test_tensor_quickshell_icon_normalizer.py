#!/usr/bin/env python3
"""CPU-only workspace icon normalization regression tests."""
import importlib.util
from pathlib import Path
import shutil
import tempfile
import unittest
from unittest import mock

from PIL import Image, ImageDraw

SCRIPT = (Path(__file__).resolve().parents[2] /
          "user/.config/quickshell/tensor/scripts/normalize-workspace-icons.py")
spec = importlib.util.spec_from_file_location("workspace_normalizer", SCRIPT)
normalizer = importlib.util.module_from_spec(spec)
spec.loader.exec_module(normalizer)


class IconNormalizerTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.cache = self.root / "cache"
        self.apps = self.root / "applications"
        self.icons = self.root / "icons"
        self.apps.mkdir()
        self.icons.mkdir()
        p1 = mock.patch.object(normalizer, "desktop_search_roots",
                               return_value=[self.apps])
        p2 = mock.patch.object(normalizer, "icon_search_roots",
                               return_value=[self.icons])
        p1.start()
        p2.start()
        self.addCleanup(p1.stop)
        self.addCleanup(p2.stop)

    def test_transparent_icon_preserves_holes_and_crops(self):
        im = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        d.rectangle((93, 77, 160, 149), fill=(200, 50, 60, 255))
        d.ellipse((113, 100, 138, 125), fill=(0, 0, 0, 0))
        out, mode = normalizer.normalize(im, "sample")
        self.assertEqual(out.size, (96, 96))
        self.assertEqual(mode, "grayscale")
        bbox = out.getchannel("A").getbbox()
        self.assertTrue(0 < bbox[0] <= 20)
        self.assertLess(bbox[2], 96)
        self.assertEqual(out.getpixel((48, 48))[3], 0)

    def test_transparent_stroke_logo_becomes_white_mask(self):
        im = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        d.line((80, 80, 176, 176), fill=(30, 70, 190, 255), width=12)
        out, mode = normalizer.normalize(im, "symbolic")
        self.assertEqual(mode, "mask")
        foreground = out.getpixel((48, 48))
        self.assertGreater(foreground[0], 230)
        self.assertGreater(foreground[3], 200)
        self.assertEqual(out.getpixel((0, 0))[3], 0)

    def test_white_plate_removal_creates_neutral_logo(self):
        im = Image.new("RGBA", (256, 256), "white")
        d = ImageDraw.Draw(im)
        d.ellipse((70, 70, 186, 186), fill="black")
        d.ellipse((102, 102, 154, 154), fill="white")
        out, mode = normalizer.normalize(im, "Chatgpt")
        self.assertEqual(mode, "mask")
        self.assertEqual(out.getpixel((0, 0))[3], 0)
        self.assertGreater(out.getpixel((48, 24))[3], 200)
        self.assertEqual(out.getpixel((48, 48))[3], 0)

    def test_nonuniform_background_falls_back_safely(self):
        im = Image.new("RGBA", (256, 256), "white")
        im.putpixel((3, 3), (3, 3, 3, 255))
        out, mode = normalizer.normalize(im, "detailed")
        self.assertEqual(mode, "grayscale")
        self.assertEqual(out.size, (96, 96))

    def test_desktop_entry_and_byte_identical_repeat_cache(self):
        icon = self.root / "proton.png"
        im = Image.new("RGBA", (256, 256), "white")
        ImageDraw.Draw(im).rectangle((80, 80, 175, 175), fill="black")
        im.save(icon)
        (self.apps / "proton-mail_proton-mail.desktop").write_text(
            "[Desktop Entry]\nType=Application\nName=Proton Mail\nIcon=" +
            str(icon) + "\n"
        )
        item = {
            "key": "proton-mail", "className": "proton-mail",
            "candidates": ["proton-mail_proton-mail"], "sources": [],
        }
        first = normalizer.normalize_one(item, self.cache)
        self.assertTrue(first["url"].startswith("file://"))
        target = Path(first["url"][7:])
        original_mtime = target.stat().st_mtime_ns
        original_bytes = target.read_bytes()
        self.assertEqual(first, normalizer.normalize_one(item, self.cache))
        self.assertEqual(original_mtime, target.stat().st_mtime_ns)
        self.assertEqual(original_bytes, target.read_bytes())
        with Image.open(target) as normalized:
            self.assertEqual(normalized.size, (96, 96))
            self.assertEqual(normalized.mode, "RGBA")

    def test_no_remote_urls_or_missing_icon_crash(self):
        self.assertIsNone(normalizer.local_path("https://example.org/a.svg"))
        self.assertIsNone(normalizer.local_path("file://evilhost/a.svg"))
        self.assertIsNone(normalizer.local_path("image://icon/steam"))
        result = normalizer.normalize_batch([{
            "key": "missing", "className": "missing",
            "candidates": [], "sources": ["https://example.org/a.png"],
        }])
        self.assertEqual(result, {"icons": {"missing": {}}})

    @unittest.skipUnless(shutil.which("rsvg-convert"),
                         "librsvg unavailable in test environment")
    def test_svg_rendering(self):
        path = self.root / "simple.svg"
        path.write_text(
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">'
            '<rect x="16" y="16" width="32" height="32" fill="black"/>'
            '</svg>'
        )
        im = normalizer.load_source(path)
        self.assertEqual(im.size, (256, 256))
        self.assertGreater(im.getchannel("A").getbbox()[2], 100)


if __name__ == "__main__":
    unittest.main()
