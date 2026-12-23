#!/usr/bin/env python3
"""Workspace switcher: no misleading static application glyphs."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2] / "user/.config/quickshell/tensor/components"
PALETTE = ROOT / "WorkspaceIcons.js"
STRIP = ROOT / "WorkspaceStrip.qml"


class WorkspaceIconTests(unittest.TestCase):
    def test_palette_only_contains_create_control(self):
        text = PALETTE.read_text()
        self.assertIn('var add = "\U000f0415";', text)
        self.assertNotIn("case 4:", text)
        self.assertNotIn("steam", text.lower())

    def test_empty_workspace_shows_id_not_fake_app(self):
        text = STRIP.read_text()
        self.assertIn('import "WorkspaceIcons.js" as WorkspaceIcons', text)
        self.assertIn("String(root.localNumber(workspaceButton.workspace.id))", text)
        self.assertIn("workspaceButton.appCount === 0", text)
        self.assertNotIn("root.iconFor(", text)
        self.assertIn("text: WorkspaceIcons.add", text)

    def test_workspace_behavior_and_selection_unmodified(self):
        text = STRIP.read_text()
        self.assertIn("root.activate(workspaceButton.workspace.id)", text)
        self.assertIn("savedOrder", text)
        self.assertIn("width: workspaceButton.selected ? 18 : workspaceButton.urgent ? 8 : 0", text)
        self.assertIn("Hyprland.refreshWorkspaces()", text)


if __name__ == "__main__":
    unittest.main()
