"""Check HTTP availability from the machine running this script."""

import argparse
from datetime import datetime, timezone
from http.client import HTTPConnection, HTTPException, HTTPSConnection
import ipaddress
import ssl
import sys
import time
from urllib.error import HTTPError, URLError
from urllib.parse import urlsplit
from urllib.request import (
    build_opener,
    HTTPHandler,
    HTTPRedirectHandler,
    HTTPSHandler,
    ProxyHandler,
    Request,
)


class WebRedirects(HTTPRedirectHandler):
    """Allow HTTP(S) redirects while keeping HTTPS requests encrypted."""

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        scheme = urlsplit(newurl).scheme
        if scheme not in ("http", "https") or (req.type == "https" and scheme != "https"):
            return None
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def address_override_connection(base_class, hostname, address):
    class AddressOverrideConnection(base_class):
        def connect(self):
            if self.host.lower() != hostname.lower():
                return super().connect()
            original_create_connection = self._create_connection

            def create_connection(endpoint, timeout, source_address):
                return original_create_connection(
                    (address, endpoint[1]), timeout, source_address
                )

            self._create_connection = create_connection
            try:
                return super().connect()
            finally:
                self._create_connection = original_create_connection

    return AddressOverrideConnection


class AddressOverrideHTTPHandler(HTTPHandler):
    def __init__(self, hostname, address):
        super().__init__()
        self.connection_class = address_override_connection(
            HTTPConnection, hostname, address
        )

    def http_open(self, request):
        return self.do_open(self.connection_class, request)


class AddressOverrideHTTPSHandler(HTTPSHandler):
    def __init__(self, hostname, address, context):
        super().__init__(context=context)
        self.connection_class = address_override_connection(
            HTTPSConnection, hostname, address
        )

    def https_open(self, request):
        return self.do_open(
            self.connection_class, request, context=self._context
        )


def build_health_opener(ca_file=None, resolve=None):
    context = ssl.create_default_context()
    if ca_file:
        context.load_verify_locations(cafile=ca_file)
    if resolve:
        hostname, address = resolve
        return build_opener(
            ProxyHandler({}),
            WebRedirects(),
            AddressOverrideHTTPHandler(hostname, address),
            AddressOverrideHTTPSHandler(hostname, address, context),
        )
    return build_opener(WebRedirects(), HTTPSHandler(context=context))


def probe(opener, url, timeout, expected):
    request = Request(url, headers={"User-Agent": "WisecowHealth/1.0"})
    try:
        with opener.open(request, timeout=timeout) as response:
            status = response.status
            ok = status in expected if expected else 200 <= status < 300
            return ok, f"HTTP {status}"
    except HTTPError as exc:
        exc.close()
        return False, f"HTTP {exc.code}"
    except URLError as exc:
        return False, str(exc.reason)
    except (OSError, HTTPException, ValueError) as exc:
        return False, str(exc)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("url", help="HTTP or HTTPS endpoint")
    parser.add_argument("--timeout", type=float, default=10, help="Socket timeout in seconds")
    parser.add_argument("--checks", type=int, default=1, help="Number of attempts")
    parser.add_argument("--interval", type=float, default=1, help="Seconds between attempts")
    parser.add_argument("--expect", type=int, action="append", help="Accepted 2xx code, repeatable")
    parser.add_argument("--ca-file", help="Additional trusted public CA certificate in PEM format")
    parser.add_argument(
        "--resolve",
        metavar="HOST=IP",
        help="Connect directly to this IP for the URL hostname, preserving Host and TLS validation",
    )
    args = parser.parse_args()
    if args.checks < 1 or not 0 < args.timeout <= 300 or not 0 <= args.interval <= 86400:
        parser.error("Use positive checks, a timeout of up to 300 s and an interval of 0 to 86400 s")
    if any(not 200 <= status < 300 for status in args.expect or []):
        parser.error("--expect must be a 2xx status")
    try:
        url = urlsplit(args.url)
        if url.scheme not in ("http", "https") or not url.hostname or url.username is not None:
            parser.error("Provide an HTTP(S) URL without embedded credentials")
        if url.port == 0:
            parser.error("Invalid port")
        resolve = None
        if args.resolve:
            resolve_host, separator, resolve_address = args.resolve.partition("=")
            if not separator or resolve_host.lower() != url.hostname.lower():
                parser.error("--resolve host must exactly match the URL hostname")
            try:
                resolve_address = str(ipaddress.ip_address(resolve_address))
            except ValueError as exc:
                parser.error(f"Invalid --resolve IP address: {exc}")
            resolve = (resolve_host, resolve_address)
        opener = build_health_opener(args.ca_file, resolve)
    except (ValueError, OSError) as exc:
        parser.error(str(exc))
    passed = 0
    for i in range(args.checks):
        if i:
            time.sleep(args.interval)
        stamp = datetime.now(timezone.utc).isoformat(timespec="seconds")
        start = time.monotonic()
        ok, detail = probe(opener, args.url, args.timeout, args.expect)
        elapsed = (time.monotonic() - start) * 1000
        passed += ok
        print(f"{stamp} | {'UP' if ok else 'DOWN'} | {detail} | {elapsed:.1f} ms", flush=True)
    print(f"Successful samples {passed}/{args.checks} ({100 * passed / args.checks:.2f}%)")
    return int(passed != args.checks)


if __name__ == "__main__":
    sys.exit(main())
