#!/usr/bin/env python3
"""Production Quickshell baseline: startup, geometry, preserved state and retirement."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
Q = ROOT / "user/.config/quickshell/tensor"


class QuickshellProductionTests(unittest.TestCase):
    def test_single_row_and_one_reserved_zone(self):
        shell = (Q / "shell.qml").read_text()
        self.assertEqual(shell.count("top: 8"), 3)
        self.assertNotIn("top: 69", shell)
        self.assertEqual(shell.count("exclusiveZone: 50"), 1)
        self.assertEqual(shell.count("exclusionMode: ExclusionMode.Ignore"), 2)
        self.assertIn('screen.name === "DP-5"', shell)
        self.assertEqual(shell.count('WlrLayershell.namespace: "tensor-glass-bar"'), 3)
        self.assertNotIn('Waybar', shell)

    def test_graphical_session_starts_one_supervised_bar(self):
        service = (ROOT / "user/.config/systemd/user/quickshell-bar.service").read_text()
        startup = (ROOT / "user/.config/hypr/scripts/session-start.sh").read_text()
        launcher = (ROOT / "user/.local/bin/bar").read_text()
        self.assertIn("ExecStart=%h/.local/bin/bar", service)
        self.assertIn("Restart=on-failure", service)
        self.assertIn("WantedBy=graphical-session.target", service)
        self.assertIn("systemctl --user start quickshell-bar.service", startup)
        self.assertIn("run_in_workspace()", startup)
        self.assertIn("Keycue overlay startup", startup)
        self.assertIn("gpu-app-restore.py", startup)
        self.assertIn("--startup-admit", startup)
        self.assertIn("run_in_workspace 6 hermes-desktop", startup)
        self.assertIn("run_in_workspace 5 chatgpt", startup)
        self.assertNotIn("start-waybar", startup)
        self.assertNotIn("pgrep -u \"$USER\" -x waybar", startup)
        self.assertIn("--no-duplicate", launcher)

    def test_legacy_config_removed_from_current_git_tree(self):
        retired = (
            "user/.config/systemd/user/waybar.service",
            "user/.config/systemd/user/workspace-strip.service",
            "user/.config/hypr/scripts/start-waybar.sh",
            "user/.config/hypr/scripts/start-workspace-strip.sh",
            "user/.config/waybar/workspace-strip.py",
            "user/.config/waybar/config.jsonc",
            "user/.local/bin/waybar-reload",
        )
        for path in retired:
            self.assertFalse((ROOT / path).exists(), path)

    def test_state_migrated_away_from_waybar_path(self):
        strip = (Q / "components/WorkspaceStrip.qml").read_text()
        self.assertIn("/.local/state/quickshell/workspace-order.json", strip)
        self.assertNotIn("waybar-workspaces/order.json", strip)
        for component in ("LeftPill.qml", "WorkspaceStrip.qml", "Clock.qml"):
            src = (Q / "components" / component).read_text()
            self.assertNotIn("glassWindowY", src)
            self.assertIn("Theme.panelRadius", src)

    def test_legacy_removal_is_explicit_and_guarded(self):
        script = (Q / "scripts/promote-quickshell.sh").read_text()
        self.assertIn('"--apply"', script)
        self.assertIn("STOP: Preserve uncommitted live differences", script)
        self.assertIn('git hash-object "$dst"', script)
        self.assertIn('systemctl --user is-active --quiet quickshell-bar.service', script)
        self.assertIn('systemctl --user disable --now waybar.service workspace-strip.service', script)
        self.assertIn("NOTE: Waybar system package is not removed automatically", script)
        self.assertNotIn("rm -rf", script)


    def test_recovery_handoff_targets_only_tensor_bar(self):
        script = (Q / "scripts/finish-quickshell-handoff.sh").read_text()
        self.assertIn('["qs", "list", "--all", "-j"]', script)
        self.assertIn('if i.get("config_path") == target', script)
        self.assertIn('if exe not in ("qs", "quickshell")', script)
        self.assertIn('os.kill(pid, signal.SIGKILL)', script)
        self.assertIn("systemctl --user enable quickshell-bar.service", script)
        self.assertIn("systemctl --user is-active --quiet quickshell-bar.service", script)
        self.assertNotIn('pkill -x qs', script)
        self.assertNotIn('hyprland.lua', script.split("=== RETIRE OLD VISIBLE BARS ===")[0])



if __name__ == "__main__":
    unittest.main()
