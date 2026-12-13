"""Offline tests for read-only OpenLinkHub RGB inventory and SDK probe."""
import importlib.util
import io
import json
from pathlib import Path
import struct
import sys
import tempfile
import unittest
from unittest.mock import patch

MODULE_PATH = Path(__file__).with_name("rgb_olh_probe.py")
spec = importlib.util.spec_from_file_location("rgb_olh_probe", MODULE_PATH)
module = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = module
spec.loader.exec_module(module)


class FakeConnection:
    def __init__(self):
        self.incoming = io.BytesIO(
            struct.pack("<4sIII", b"ORGB", 0, 40, 4) +
            struct.pack("<I", 4) +
            struct.pack("<4sIII", b"ORGB", 0, 0, 4) +
            struct.pack("<I", 2)
        )
        self.outbound = b""

    def __enter__(self):
        return self

    def __exit__(self, *args):
        return False

    def settimeout(self, value):
        assert 0 < value < 10

    def sendall(self, payload):
        self.outbound += payload

    def recv(self, count):
        return self.incoming.read(count)


class OLHProbeTest(unittest.TestCase):
    def test_channel_inventory_from_hub_and_commander(self):
        response = {"devices": {
            "cluster": {"GetDevice": {"product": "Cluster"}},
            "serial-lsh": {"GetDevice": {
                "product": "iCUE LINK System Hub",
                "DeviceProfile": {"OpenRGBIntegration": False,
                                  "RGBCluster": False},
                "userProfiles": {"default": {}, "Off": {}},
                "devices": {
                    "1": {"LedChannels": 8, "HasSpeed": True,
                          "description": "RX Fan"},
                    "2": {"LedChannels": 8, "HasSpeed": True,
                          "description": "RX Fan"},
                    "3": {"LedChannels": 0, "HasSpeed": True,
                          "description": "AIO"},
                },
            }},
            "serial-cc": {"GetDevice": {
                "product": "iCUE COMMANDER Core",
                "DeviceProfile": {"OpenRGBIntegration": False},
                "rgbDevices": {"5": {"LedChannels": 12,
                                     "description": "LED fan"}},
            }},
        }}
        devices = module.describe_devices(response)
        self.assertEqual(len(devices), 2)
        self.assertEqual(devices[1]["name"], "iCUE LINK System Hub")
        self.assertEqual(devices[1]["channels"][0]["leds"], 8)
        self.assertEqual(devices[1]["channels"][0]["source"], "devices")
        self.assertEqual(devices[1]["channels"][2]["description"], "AIO")
        self.assertTrue(devices[1]["channels"][2]["has_speed"])
        self.assertFalse(devices[1]["openrgb_integration"])
        self.assertEqual(devices[0]["channels"][0]["leds"], 12)
        self.assertEqual(devices[0]["channels"][0]["source"], "rgbDevices")

    def test_refuses_missing_inventory(self):
        with self.assertRaises(ValueError):
            module.describe_devices({"status": 1})
        with self.assertRaises(ValueError):
            module.describe_devices({"devices": []})

    def test_no_untrusted_led_counts(self):
        data = {"devices": {"serial": {"GetDevice": {
            "product": "Hub", "devices": {
                "1": {"LedChannels": -1, "HasSpeed": True},
                "2": {"LedChannels": 90000, "HasSpeed": True},
                "3": {"LedChannels": "40", "HasSpeed": True}
            },
        }}}}
        channels = module.describe_devices(data)[0]["channels"]
        self.assertEqual([ch["leds"] for ch in channels], [None, None, None])


    def test_rest_led_channels_omitted_not_zero(self):
        data = {"devices": {"hub": {"GetDevice": {
            "product": "iCUE LINK System Hub",
            "devices": {
                "1": {"HasSpeed": True, "description": "Fan"},
            },
        }}}}
        result = module.describe_devices(data)[0]
        self.assertIsNone(result["channels"][0]["leds"])

    def test_sdk_bridge_zones_are_source_of_actual_led_counts(self):
        class FakeZone:
            def __init__(self, name, count):
                self.name = name
                self.leds = [object()] * count
        class FakeMetadata:
            serial = "serial12345678"
        class FakeMode:
            name = "Direct"
        class FakeDevice:
            def __init__(self, name, zones):
                self.name = name
                self.zones = zones
                self.colors = [0] * sum(len(z.leds) for z in zones)
                self.modes = [FakeMode()]
                self.active_mode = 0
                self.metadata = FakeMetadata()
        class FakeClient:
            instances = []
            def __init__(self, host, port, name):
                assert host == "127.0.0.1" and port == 6743
                self.devices = [
                    FakeDevice("iCUE LINK System Hub",
                               [FakeZone("RX1", 8), FakeZone("RX2", 8),
                                FakeZone("RX3", 8), FakeZone("RX4", 8)]),
                    FakeDevice("iCUE COMMANDER Core",
                               [FakeZone("LED port", 12)])]
                FakeClient.instances.append(self)
            def disconnect(self):
                self.closed = True
        result = module.bridge_inventory(6743, FakeClient)
        self.assertEqual([x["leds"] for x in result], [32, 12])
        self.assertEqual(result[0]["serial_suffix"], "12345678")
        self.assertEqual(result[0]["zones"][0]["leds"], 8)
        self.assertTrue(FakeClient.instances[0].closed)

    def test_sdk_bridge_rejects_unexpected_controller(self):
        class FakeClient:
            def __init__(self, *args, **kwargs):
                self.devices = []
            def disconnect(self):
                self.closed = True
        with self.assertRaises(ValueError):
            module.bridge_inventory(6743, FakeClient)

    def test_target_version_and_count_are_read_only(self):
        fake = FakeConnection()
        with patch.object(module.socket, "create_connection",
                          return_value=fake) as connector:
            result = module.bridge_probe(6743)
        self.assertEqual(result, {
            "reachable": True, "sdk_version": 4, "controllers": 2
        })
        connector.assert_called_once_with(("127.0.0.1", 6743), timeout=1.2)
        self.assertEqual(fake.outbound[:16],
                         struct.pack("<4sIII", b"ORGB", 0, 40, 4))
        self.assertEqual(fake.outbound[16:20], struct.pack("<I", 4))
        self.assertEqual(fake.outbound[20:36],
                         struct.pack("<4sIII", b"ORGB", 0, 0, 0))
        self.assertEqual(len(fake.outbound), 36)

    def test_target_refuses_normal_openrgb_port(self):
        with self.assertRaises(ValueError):
            module.bridge_probe(6742)

    def test_target_unavailable_is_reported(self):
        with patch.object(module.socket, "create_connection",
                          side_effect=ConnectionRefusedError):
            status = module.bridge_probe(6743)
        self.assertEqual(status["reachable"], False)
        self.assertEqual(status["reason"], "ConnectionRefusedError")

    def test_read_only_config_selection(self):
        with tempfile.TemporaryDirectory() as directory:
            config = Path(directory) / "config.json"
            config.write_text(json.dumps({
                "enableOpenRGBTargetServer": True, "openRGBPort": 6743,
                "listenAddress": "127.0.0.1",
                "irrelevantSecret": "never-output-this"
            }))
            with patch.object(module, "CONFIG", config):
                status = module.get_configuration()
        self.assertEqual(status["bridge_enabled"], True)
        self.assertEqual(status["port"], 6743)
        self.assertNotIn("never-output-this", str(status))

    def test_no_remote_write_function(self):
        self.assertFalse(hasattr(module, "post"))
        self.assertFalse(hasattr(module, "enable"))
        self.assertFalse(hasattr(module, "set_rgb"))
        self.assertFalse(hasattr(module, "set_speed"))


if __name__ == "__main__":
    unittest.main()
