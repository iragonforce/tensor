#!/usr/bin/env python3
"""Regress Quickshell's stable workspace icon semantics and presentation."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2] / "user/.config/quickshell/tensor/components"
PALETTE = ROOT / "WorkspaceIcons.js"
STRIP = ROOT / "WorkspaceStrip.qml"


class WorkspaceIconTests(unittest.TestCase):
    def test_known_workspace_roles_preserved(self):
        text = PALETTE.read_text()
        mapping = {
            "terminal": "\U000f018d",
            "notes": "\U000f1781",
            "firefox": "\uf269",
            "steam": "\uf1b6",
            "apple": "\uf8ff",
            "generic": "\U000f0570",
            "add": "\U000f0415",
        }
        for name, symbol in mapping.items():
            with self.subTest(name=name):
                self.assertRegex(text, rf'var {name} = "{re.escape(symbol)}";')
        for id_, name in [(1, "terminal"), (2, "notes"), (3, "firefox"),
                          (4, "steam"), (9, "apple")]:
            self.assertIn(f"case {id_}: return {name};", text)
        self.assertIn("default: return generic;", text)

    def test_strip_uses_registry_and_numbers_on_hover(self):
        text = STRIP.read_text()
        self.assertIn('import "WorkspaceIcons.js" as WorkspaceIcons', text)
        self.assertIn("function iconFor(id) { return WorkspaceIcons.glyph(id); }", text)
        self.assertIn("String(workspaceButton.workspace.id)", text)
        self.assertIn("text: WorkspaceIcons.add", text)

    def test_workspace_behavior_and_selection_unmodified(self):
        text = STRIP.read_text()
        self.assertIn("root.activate(workspaceButton.workspace.id)", text)
        self.assertIn("savedOrder", text)
        self.assertIn("width: workspaceButton.selected ? 18 : 0", text)
        self.assertIn("Hyprland.refreshWorkspaces()", text)


if __name__ == "__main__":
    unittest.main()
