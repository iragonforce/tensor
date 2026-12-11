"""Pure metadata validation tests; no host or hardware access."""
import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location(
    "rgb_pilot_preflight", Path(__file__).with_name("rgb_pilot_preflight.py")
)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


def inventory():
    return [
        {"name": module.RAM, "location": "I2C /dev/i2c-8, address 0x19", "leds": 10, "mode": "Direct"},
        {"name": module.RAM, "location": "I2C /dev/i2c-8, address 0x1B", "leds": 10, "mode": "Direct"},
        {"name": module.GPU, "location": "I2C /dev/i2c-11, address 0x67", "leds": 4, "mode": "Direct"},
        {"name": module.BOARD, "location": "HID: /dev/hidraw3", "leds": 13, "mode": "Direct"},
    ]


class PilotPreflightTest(unittest.TestCase):
    def test_expected_inventory(self):
        self.assertEqual(module.check_inventory(inventory()), [])

    def test_reject_wrong_ram_address(self):
        items = inventory()
        items[1]["location"] = "I2C /dev/i2c-8, address 0x1C"
        self.assertTrue(module.check_inventory(items))

    def test_reject_duplicate_ram(self):
        items = inventory()
        items[1]["location"] = items[0]["location"]
        self.assertTrue(module.check_inventory(items))

    def test_rain_is_valid_original_mode(self):
        items = inventory()
        items[0]["mode"] = "Rain"
        items[1]["mode"] = "Rain"
        self.assertEqual(module.check_inventory(items), [])

    def test_missing_mode_is_blocked(self):
        items = inventory()
        items[0]["mode"] = ""
        self.assertTrue(module.check_inventory(items))
        items[0]["mode"] = None
        self.assertTrue(module.check_inventory(items))

    def test_reject_bad_gpu_or_board(self):
        items = inventory()
        items[2]["leds"] = 0
        self.assertTrue(module.check_inventory(items))
        items = inventory()
        items[3]["location"] = "HID: /dev/hidraw9"
        self.assertTrue(module.check_inventory(items))

    def test_snapshot_requirements(self):
        saved = {
            "format": 3,
            "native_devices": [
                {"identity": [n], "mode": {"name": "Direct"}, "colors": [[0, 0, 0]]}
                for n in ("ram-a", "ram-b", "gpu", "board")
            ],
            "hub": {"one": {}, "two": {}}
        }
        self.assertEqual(module.check_snapshot(saved), [])
        saved["native_devices"][0].pop("colors")
        self.assertTrue(module.check_snapshot(saved))

    def test_hub_ownership(self):
        payload = {"devices": {
            "a": {"GetDevice": {"product": "iCUE LINK System Hub",
                                "DeviceProfile": {"OpenRGBIntegration": False}}},
            "b": {"GetDevice": {"product": "iCUE COMMANDER Core",
                                "DeviceProfile": {"OpenRGBIntegration": False}}},
        }}
        self.assertEqual(module.check_hubs(payload), [])
        payload["devices"]["a"]["GetDevice"]["DeviceProfile"]["OpenRGBIntegration"] = True
        self.assertTrue(module.check_hubs(payload))

    def test_empty_inputs_fail_closed(self):
        self.assertTrue(module.check_inventory([]))
        self.assertTrue(module.check_snapshot({}))
        self.assertTrue(module.check_hubs({}))


if __name__ == "__main__":
    unittest.main()
