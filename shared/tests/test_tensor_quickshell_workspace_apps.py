#!/usr/bin/env python3
"""Static and optional Node regressions for dynamic monochrome app workspaces."""
from pathlib import Path
import shutil
import subprocess
import textwrap
import unittest

ROOT = Path(__file__).resolve().parents[2] / "user/.config/quickshell/tensor/components"
SCRIPT = ROOT / "WorkspaceApps.js"
STRIP = ROOT / "WorkspaceStrip.qml"
ICON = ROOT / "MonochromeAppIcon.qml"


class WorkspaceAppsTests(unittest.TestCase):
    def test_live_sources_are_connected(self):
        source = STRIP.read_text()
        self.assertIn('import "WorkspaceApps.js" as WorkspaceApps', source)
        self.assertIn("Hyprland.toplevels.values", source)
        self.assertIn("WorkspaceApps.visibleApps(windows, ws.id, root.outputName)", source)
        self.assertIn("Hyprland.refreshToplevels()", source)
        self.assertIn("DesktopEntries.heuristicLookup(candidate)", source)
        self.assertIn("Quickshell.iconPath", source)

    def test_app_icons_are_monochrome_without_flattening_opaque_backgrounds(self):
        source = ICON.read_text()
        self.assertIn("import QtQuick.Effects", source)
        self.assertIn("MultiEffect {", source)
        self.assertIn("saturation: -1.0", source)
        self.assertIn("contrast: 0.65", source)
        self.assertIn("width: 21", source)
        self.assertIn("height: 21", source)
        self.assertNotIn("brightness: 1.0", source)
        self.assertNotIn("colorization: 1.0", source)
        self.assertIn("visible: false", source)
        self.assertIn("sourceIcon.status !== Image.Ready", source)

    def test_workspace_interactions_and_fallback_remain(self):
        source = STRIP.read_text()
        self.assertIn("root.activate(workspaceButton.workspace.id)", source)
        self.assertNotIn("root.iconFor(workspaceButton.workspace.id)", source)
        self.assertIn("text: String(workspaceButton.workspace.id)", source)
        self.assertIn("shownCount * 21", source)
        self.assertIn("workspaceButton.appCount === 0", source)
        self.assertIn("String(workspaceButton.workspace.id)", source)
        self.assertIn("WorkspaceIcons.add", source)
        self.assertIn("Math.min(appCount, 3)", source)
        self.assertIn("workspaceButton.appCount - 3", source)

    @unittest.skipUnless(shutil.which("node"), "Node.js not installed; static tests still run")
    def test_live_window_class_dedup_moves_and_icon_candidates(self):
        js = textwrap.dedent(r"""
            const fs = require("fs");
            const vm = require("vm");
            const assert = require("assert");
            const source = fs.readFileSync(process.argv[1], "utf8")
                .replace(/^\s*\.pragma library\s*$/gm, "");
            const sandbox = {};
            vm.runInNewContext(source, sandbox);

            function win(id, className, monitor="DP-5") {
                return {workspace:{id}, monitor:{name:monitor},
                    lastIpcObject:{class:className}, title:className};
            }
            const windows = [
                win(1, "com.mitchellh.ghostty"),
                win(1, "com.mitchellh.ghostty"),
                win(1, "ChatGPT"),
                win(1, "Steam", "DP-3"),
                win(2, "Firefox"),
            ];
            let apps = sandbox.visibleApps(windows, 1, "DP-5");
            assert.equal(apps.length, 2);
            assert.equal(apps[0].className, "com.mitchellh.ghostty");
            assert.equal(apps[1].className, "ChatGPT");
            assert.ok(sandbox.candidates(apps[0]).includes("ghostty"));
            assert.ok(sandbox.candidates(apps[1]).includes("com.openai.ChatGPT"));

            windows[2].workspace.id = 2;
            apps = sandbox.visibleApps(windows, 1, "DP-5");
            assert.equal(apps.length, 1);
            assert.equal(sandbox.visibleApps(windows, 2, "DP-5").length, 2);

            windows.splice(0, 2);
            assert.equal(sandbox.visibleApps(windows, 1, "DP-5").length, 0);
            console.log("PASS: dynamic workspace app membership and deduplication");
        """)
        run = subprocess.run(["node", "-e", js, str(SCRIPT)],
                             capture_output=True, text=True)
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertIn("PASS:", run.stdout)


if __name__ == "__main__":
    unittest.main()
