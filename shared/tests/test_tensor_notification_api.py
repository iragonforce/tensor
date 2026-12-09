"""Regression tests for the Tensor notification ingress."""

import http.client
import importlib.machinery
import importlib.util
from pathlib import Path
import threading
import unittest
from http.server import ThreadingHTTPServer
import json
import os
import socket
import tempfile
from unittest import mock

ENTRY = Path(__file__).resolve().parents[2] / "user/.local/bin/hyprland-notify-api"
loader = importlib.machinery.SourceFileLoader("tensor_notify_api", str(ENTRY))
spec = importlib.util.spec_from_loader(loader.name, loader)
module = importlib.util.module_from_spec(spec)
loader.exec_module(module)


class ValidationTests(unittest.TestCase):
    def test_valid(self):
        p = module.validate_payload({"title": "Hello", "source": "n8n", "body": "world"})
        self.assertEqual(p["urgency"], "normal")

    def test_missing_title(self):
        with self.assertRaises(ValueError):
            module.validate_payload({"body": "world"})

    def test_reject_unknown(self):
        with self.assertRaises(ValueError):
            module.validate_payload({"title": "Hello", "shell": "rm"})

    def test_reject_boolean_expiration(self):
        with self.assertRaises(ValueError):
            module.validate_payload({"title": "Hello", "expire_ms": True})

    def test_deduplication(self):
        seen = []
        clock = [100.0]
        state = module.NotificationState("token", seen.append, lambda: clock[0])
        p = module.validate_payload({"title": "Hello", "dedupe_key": "evt-1"})
        self.assertTrue(state.submit(p))
        self.assertFalse(state.submit(p))
        self.assertEqual(len(seen), 1)
        clock[0] += module.DEDUP_SECONDS + 1
        self.assertTrue(state.submit(p))
        self.assertEqual(len(seen), 2)

    def test_failed_notification_not_deduplicated(self):
        def fail(_):
            raise OSError("unavailable")
        state = module.NotificationState("token", fail)
        p = module.validate_payload({"title": "Hello", "dedupe_key": "evt-2"})
        with self.assertRaises(OSError):
            state.submit(p)
        self.assertFalse(state.seen)


    def test_preview_short(self):
        self.assertEqual(module.notification_preview("one\ntwo"), "one\ntwo")

    def test_preview_long_is_three_lines(self):
        body = "alpha beta gamma delta " * 30
        preview = module.notification_preview(body)
        self.assertEqual(len(preview.splitlines()), 3)
        self.assertTrue(preview.endswith("…"))
        self.assertLessEqual(max(map(len, preview.splitlines())), 34)

    def test_preview_preserves_full_payload(self):
        body = "first line\nsecond line\nthird line\nfourth line"
        payload = module.validate_payload({"title": "Checkmk", "body": body})
        self.assertEqual(payload["body"], body)
        self.assertNotIn("fourth line", module.notification_preview(body))

    def test_preview_blank_body(self):
        self.assertEqual(module.notification_preview(""), "")
    def test_warm_viewer_missing_socket(self):
        with tempfile.TemporaryDirectory() as runtime:
            with mock.patch.dict(os.environ, {"XDG_RUNTIME_DIR": runtime}):
                payload = {"title": "Checkmk", "body": "Hello"}
                self.assertFalse(module.send_to_warm_viewer(payload))

    def test_warm_viewer_sends_full_body(self):
        with tempfile.TemporaryDirectory() as runtime:
            path = str(Path(runtime) / "tensor-notification-details.sock")
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as server:
                server.bind(path)
                server.listen(1)
                body = "one\ntwo\nthree\nfour"
                with mock.patch.dict(os.environ, {"XDG_RUNTIME_DIR": runtime}):
                    self.assertTrue(module.send_to_warm_viewer(
                        {"title": "Github", "body": body}
                    ))
                conn, _ = server.accept()
                with conn:
                    wire = conn.recv(32768).decode("utf-8")
                self.assertTrue(wire.endswith("\n"))
                self.assertEqual(
                    json.loads(wire),
                    {"title": "Github", "body": body},
                )



class HttpTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.received = []
        cls.state = module.NotificationState("testtoken" * 4, cls.received.append)
        cls.server = ThreadingHTTPServer(("127.0.0.1", 0), module.handler_for(cls.state))
        cls.server.daemon_threads = True
        cls.thread = threading.Thread(target=cls.server.serve_forever, daemon=True)
        cls.thread.start()

    @classmethod
    def tearDownClass(cls):
        cls.server.shutdown()
        cls.server.server_close()
        cls.thread.join(timeout=2)

    def request(self, method, path, payload=None, headers=None):
        conn = http.client.HTTPConnection("127.0.0.1", self.server.server_port, timeout=2)
        conn.request(method, path, body=payload, headers=headers or {})
        result = conn.getresponse()
        code = result.status
        data = json.loads(result.read())
        conn.close()
        return code, data

    def test_healthz(self):
        self.assertEqual(self.request("GET", "/healthz")[0], 200)

    def test_requires_auth(self):
        code, _ = self.request("POST", "/v1/notifications", "{}", {"Content-Type": "application/json"})
        self.assertEqual(code, 401)

    def test_rejects_bad_json(self):
        code, _ = self.request("POST", "/v1/notifications", "{", {
            "Content-Type": "application/json", "Authorization": "Bearer " + self.state.token})
        self.assertEqual(code, 400)

    def test_publish(self):
        before = len(self.received)
        code, value = self.request("POST", "/v1/notifications", json.dumps({
            "title": "HTTP test", "body": "payload", "source": "test"
        }), {"Content-Type": "application/json", "Authorization": "Bearer " + self.state.token})
        self.assertEqual(code, 202)
        self.assertFalse(value["duplicate"])
        self.assertEqual(len(self.received), before + 1)

    def test_duplicate(self):
        payload = json.dumps({"title": "Once", "dedupe_key": "http-once"})
        headers = {"Content-Type": "application/json", "Authorization": "Bearer " + self.state.token}
        self.assertFalse(self.request("POST", "/v1/notifications", payload, headers)[1]["duplicate"])
        self.assertTrue(self.request("POST", "/v1/notifications", payload, headers)[1]["duplicate"])

    def test_rejects_large_body(self):
        code, _ = self.request("POST", "/v1/notifications", "x" * 16385, {
            "Content-Type": "application/json", "Authorization": "Bearer " + self.state.token})
        self.assertEqual(code, 413)


if __name__ == "__main__":
    unittest.main()
