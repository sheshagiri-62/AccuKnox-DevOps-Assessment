"""Offline tests for the two Python assessment scripts."""

import contextlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import io
import os
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import application_health
import system_health as health


class SystemTests(unittest.TestCase):
    def test_cpu(self):
        self.assertEqual(health.cpu_percent((100, 50), (200, 70)), 80)

    def test_memory(self):
        self.assertEqual(health.memory_percent("MemTotal: 400 kB\nMemAvailable: 100 kB"), 75)

    def test_missing_data(self):
        with self.assertRaises(ValueError):
            health.memory_percent("MemTotal: 400 kB")
        with self.assertRaises(ValueError):
            health.cpu_percent((0, 0), (0, 0))

    def test_process_states(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for pid, state in [(1, "S"), (2, "R"), (3, "Z")]:
                (root / str(pid)).mkdir()
                (root / str(pid) / "stat").write_text(f"{pid} (name ) example) {state} 1")
            self.assertEqual(health.process_counts(root), (1, 3))

    def test_thresholds(self):
        with contextlib.redirect_stdout(io.StringIO()) as output:
            self.assertEqual(health.report([("CPU", 80, 80, "%")]), 0)
            self.assertEqual(health.report([("CPU", 81, 80, "%")]), 1)
            self.assertEqual(health.report([("Running processes", 2, 1, "")]), 1)
        self.assertEqual(output.getvalue().count("ALERT"), 2)


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/redirect":
            self.send_response(308)
            self.send_header("Location", "/200")
        else:
            if self.path == "/slow":
                time.sleep(0.4)
                self.path = "/200"
            self.send_response(int(self.path[1:]))
        self.end_headers()

    def log_message(self, *args):
        pass


class ApplicationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        cls.url = f"http://127.0.0.1:{cls.server.server_port}"
        threading.Thread(target=cls.server.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls):
        cls.server.shutdown()
        cls.server.server_close()

    def check(self, route, *args):
        return subprocess.run(
            [sys.executable, str(ROOT / "scripts/application_health.py"), self.url + route, *args],
            capture_output=True, text=True, timeout=8,
            env=dict(os.environ, NO_PROXY="127.0.0.1", no_proxy="127.0.0.1"),
        )

    def test_success(self):
        result = self.check("/200", "--checks", "2", "--interval", "0")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("2/2", result.stdout)

    def test_other_success(self):
        self.assertEqual(self.check("/204").returncode, 0)
        self.assertEqual(self.check("/204", "--expect", "200").returncode, 1)

    def test_redirect(self):
        result = self.check("/redirect")
        self.assertIn("UP | HTTP 200", result.stdout)

    def test_explicit_local_address_resolution(self):
        url = f"http://wisecow.localhost:{self.server.server_port}/200"
        result = self.check_url(url, "--resolve", "wisecow.localhost=127.0.0.1")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("UP | HTTP 200", result.stdout)

    def test_error_codes(self):
        for status in (404, 500, 503):
            result = self.check(f"/{status}")
            self.assertEqual(result.returncode, 1)
            self.assertIn(f"DOWN | HTTP {status}", result.stdout)

    def test_timeout(self):
        result = self.check("/slow", "--timeout", "0.1")
        self.assertEqual(result.returncode, 1)
        self.assertIn("DOWN", result.stdout)

    def test_connection_failure(self):
        with socket.socket() as listener:
            listener.bind(("127.0.0.1", 0))
            port = listener.getsockname()[1]
        result = self.check_url(f"http://127.0.0.1:{port}/")
        self.assertEqual(result.returncode, 1)
        self.assertIn("DOWN", result.stdout)

    def test_https_verification_defaults(self):
        opener = application_health.build_health_opener()
        https = next(handler for handler in opener.handlers if isinstance(handler, application_health.HTTPSHandler))
        self.assertEqual(https._context.verify_mode, application_health.ssl.CERT_REQUIRED)
        self.assertTrue(https._context.check_hostname)

    def test_ca_file_is_loaded(self):
        context = mock.Mock()
        with mock.patch.object(application_health.ssl, "create_default_context", return_value=context):
            application_health.build_health_opener("trusted-root.pem")
        context.load_verify_locations.assert_called_once_with(cafile="trusted-root.pem")

    def test_redirect_does_not_downgrade_https(self):
        handler = application_health.WebRedirects()
        request = application_health.Request("https://example.test/")
        self.assertIsNone(handler.redirect_request(
            request, None, 302, "Found", {}, "http://example.test/"
        ))

    def test_invalid_input(self):
        result = self.check("/200", "--checks", "0")
        self.assertEqual(result.returncode, 2)
        mismatch = self.check("/200", "--resolve", "other.localhost=127.0.0.1")
        self.assertEqual(mismatch.returncode, 2)
        invalid_ip = self.check("/200", "--resolve", "127.0.0.1=not-an-ip")
        self.assertEqual(invalid_ip.returncode, 2)

    def check_url(self, url, *args):
        return subprocess.run(
            [sys.executable, str(ROOT / "scripts/application_health.py"), url, *args],
            capture_output=True, text=True, timeout=8,
            env=dict(os.environ, NO_PROXY="127.0.0.1", no_proxy="127.0.0.1"),
        )


if __name__ == "__main__":
    unittest.main()
