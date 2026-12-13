"""Regression coverage for live OpenLinkHub inventory parsing.

No live network, fan speed, profile or LED operations.
"""
from __future__ import annotations
import unittest
import rgb_live_trial as trial


class LiveInventoryTest(unittest.TestCase):
    def setUp(self):
        self.expected = {
            name: {
                "serial_suffix": suffix,
                "path": "/profiles/" + suffix + ".json",
                "speed_profiles": {"0": "Quiet"},
                "original_profile": "default",
            }
            for name, (suffix, _) in trial.baseline.HUBS.items()
        }
        self.checked = {
            name: {"sha256_prefix": "verified"}
            for name in trial.baseline.HUBS
        }
        self.nodes = {
            "cluster": {"GetDevice": None},
            "unused-null": None,
            "unknown": {"GetDevice": "bad"},
        }
        for name, (suffix, _) in trial.baseline.HUBS.items():
            self.nodes["SERIAL" + suffix] = {
                "GetDevice": {"product": name, "serial": "SERIAL" + suffix}
            }

    def test_live_inventory_skips_null_cluster_entries(self):
        result = trial.select_hubs(
            self.nodes, {"hubs": self.expected}, self.checked
        )
        self.assertEqual(set(result), set(trial.baseline.HUBS))
        self.assertEqual(len(result), 2)
        self.assertTrue(all(x["original_profile"] == "default"
                            for x in result.values()))

    def test_duplicate_expected_hub_is_rejected(self):
        self.nodes["duplicate32755531"] = {
            "GetDevice": {
                "product": "iCUE COMMANDER Core",
                "serial": "SERIAL32755531",
            }
        }
        with self.assertRaises(trial.LiveError):
            trial.select_hubs(
                self.nodes, {"hubs": self.expected}, self.checked
            )

    def test_unexpected_serial_is_rejected(self):
        self.nodes["SERIAL8097C61D"]["GetDevice"]["serial"] = "wrong"
        with self.assertRaises(trial.LiveError):
            trial.select_hubs(
                self.nodes, {"hubs": self.expected}, self.checked
            )


if __name__ == "__main__":
    unittest.main()
