#!/usr/bin/env python3
"""Static/Node regressions for workspace app identity and monochrome icons."""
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
    def test_live_sources_and_exact_icon_lookup(self):
        source = STRIP.read_text()
        self.assertIn('import "WorkspaceApps.js" as WorkspaceApps', source)
        self.assertIn("Hyprland.toplevels.values", source)
        self.assertIn("WorkspaceApps.visibleApps(windows, ws.id, root.outputName)", source)
        self.assertIn("Hyprland.refreshToplevels()", source)
        self.assertIn("DesktopEntries.byId(candidate)", source)
        self.assertIn("DesktopEntries.heuristicLookup(candidate)", source)
        self.assertIn("Quickshell.iconPath(candidate, true)", source)
        self.assertIn("WorkspaceApps.cachedGameIconPaths(", source)
        self.assertIn("if (!game)", source)
        self.assertIn("iconSources: root.appIconSources(modelData)", source)
        self.assertIn("normalizedInfo: root.normalizedIcons[modelData.key]", source)
        self.assertIn("root.scheduleIconNormalization();", source)
        self.assertIn("iconBatchDelay", source)
        self.assertIn("onStreamFinished:", source)
        self.assertIn("normalize-workspace-icons.py", source)

    def test_icons_are_monochrome_and_retry_sources(self):
        source = ICON.read_text()
        self.assertIn("import QtQuick.Effects", source)
        self.assertIn("MultiEffect {", source)
        self.assertIn("saturation: -1.0", source)
        self.assertIn("contrast: 0.65", source)
        self.assertIn("normalizedInfo", source)
        self.assertIn("width: 26", source)
        self.assertIn("mipmap: true", source)
        self.assertNotIn("Rectangle {", source)
        self.assertIn('color: appCount > 0 ? "transparent"', STRIP.read_text())
        self.assertNotIn("brightness: 1.0", source)
        self.assertNotIn("colorization: 1.0", source)
        self.assertIn("sourceIndex++;", source)
        self.assertIn("onIconSourcesChanged: sourceIndex = 0", source)
        self.assertIn("sourceIcon.status !== Image.Ready", source)
        self.assertIn("width: 28", source)
        self.assertIn("height: 28", source)
        self.assertIn("width: 30", source)
        self.assertIn("height: 30", source)
        self.assertNotIn("scale: 1.07", source)

    def test_workspace_interactions_and_honest_empty_state(self):
        source = STRIP.read_text()
        self.assertIn("root.activate(workspaceButton.workspace.id)", source)
        self.assertNotIn("root.iconFor(workspaceButton.workspace.id)", source)
        self.assertIn("workspaceButton.appCount === 0", source)
        self.assertIn("text: String(root.localNumber(workspaceButton.workspace.id))", source)
        self.assertIn("WorkspaceIcons.add", source)
        self.assertIn("shownCount * 30", source)
        self.assertIn("workspaceButton.apps.slice(0, 3)", source)
        self.assertIn("workspaceButton.appCount - 3", source)
        self.assertIn("label: workspaceButton.apps.map", source)
        self.assertNotIn('label: "Desktop ', source)
        self.assertIn("onCanceled: root.finish(false)", source)
        self.assertIn("atomicWrites: true", source)

    @unittest.skipUnless(shutil.which("node"), "Node.js unavailable; static tests run")
    def test_live_dedup_exact_aliases_and_steam_game_identity(self):
        js = textwrap.dedent(r"""
            const fs = require("fs");
            const vm = require("vm");
            const assert = require("assert");
            const source = fs.readFileSync(process.argv[1], "utf8")
                .replace(/^\s*\.pragma library\s*$/gm, "");
            const sandbox = {};
            vm.runInNewContext(source, sandbox);
            const {desktopSlots, dropOrder} = sandbox;
            const ids = [1, 2, 3];
            assert.deepEqual(dropOrder(ids, 2, 0, -1), [3, 1, 2]);
            assert.deepEqual(dropOrder(ids, 2, 0, 0), [3, 2, 1]);
            assert.deepEqual(dropOrder(ids, 0, 2, 1), [2, 3, 1]);
            assert.deepEqual(dropOrder(ids, 0, -1, 0), [1, 2, 3]);
            assert.deepEqual(ids, [1, 2, 3]);
            const saved = [3,2,1,4,5,6,7,8,9,12,10,11,13,14,15,16,17,18];
            assert.deepEqual(desktopSlots(1, [3,1], saved).slice(0,3), [3,2,1]);
            assert.deepEqual(desktopSlots(10, [10,12], saved).slice(0,3), [12,10,11]);
            assert.deepEqual(desktopSlots(10, [10,12], [1,2,3]).slice(0,3), [10,11,12]);
            assert.deepEqual(desktopSlots(1, [1,2,19], [19,...saved]).slice(0,3), [19,3,2]);
            function win(id, className, monitor="DP-5") {
                return {workspace:{id}, monitor:{name:monitor},
                    lastIpcObject:{class:className}, title:className};
            }
            const windows = [
                win(1, "com.mitchellh.ghostty"),
                win(1, "com.mitchellh.ghostty"),
                win(1, "Chatgpt"),
                win(3, "proton-mail"),
                win(4, "steam_app_431960"),
                win(5, "steam"),
                win(10, "SonoBus", "DP-3"),
            ];
            const w1 = sandbox.visibleApps(windows, 1, "DP-5");
            assert.equal(w1.length, 2);
            assert.ok(sandbox.candidates(w1[0]).includes("com.mitchellh.ghostty"));
            assert.ok(sandbox.candidates(w1[1]).includes("chatgpt"));
            assert.ok(sandbox.candidates(
                sandbox.visibleApps(windows, 3, "DP-5")[0]
            ).includes("proton-mail_proton-mail"));

            assert.equal(sandbox.visibleApps(windows, 4, "DP-5").length, 0);
            windows.push(win(4, "steam_app_570"));
            assert.equal(sandbox.visibleApps(windows, 4, "DP-5")[0].className, "steam_app_570");
            const game = {className: "steam_app_431960"};
            const steam = sandbox.visibleApps(windows, 5, "DP-5")[0];
            assert.equal(sandbox.steamGameId(game), "431960");
            assert.ok(sandbox.candidates(game).includes("steam_icon_431960"));
            assert.ok(!sandbox.candidates(game).includes("steam"));
            assert.ok(sandbox.candidates(steam).includes("steam"));
            assert.equal(sandbox.displayName(game), "Wallpaper Engine");
            assert.ok(sandbox.cachedGameIconPaths(game, "/home/test")
                .includes("file:///home/test/.local/share/Steam/appcache/librarycache/431960_icon.jpg"));

            assert.equal(sandbox.visibleApps(windows, 10, "DP-5").length, 0);
            windows[2].workspace.id = 2;
            assert.equal(sandbox.visibleApps(windows, 1, "DP-5").length, 1);
            assert.equal(sandbox.visibleApps(windows, 2, "DP-5").length, 1);
            windows.splice(0, 2);
            assert.equal(sandbox.visibleApps(windows, 1, "DP-5").length, 0);
            console.log("PASS: exact app aliases, Steam game identity, dedup and moves");
        """)
        run = subprocess.run(["node", "-e", js, str(SCRIPT)],
                             capture_output=True, text=True)
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertIn("PASS:", run.stdout)


if __name__ == "__main__":
    unittest.main()
