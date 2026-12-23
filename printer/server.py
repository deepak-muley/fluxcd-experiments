#!/usr/bin/env python3
"""Hub webhook printer for Flux notification-controller events.

Spokes POST generic-hmac payloads here. Each accepted event is printed to
stdout so `kubectl logs -f` shows failures as they arrive.
"""

from __future__ import annotations

import hashlib
import hmac
import json
import os
import sys
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


LISTEN_HOST = "0.0.0.0"
LISTEN_PORT = int(os.environ.get("PORT", "8080"))
HMAC_TOKEN = os.environ.get("HMAC_TOKEN", "")
EVENT_PATH = os.environ.get("EVENT_PATH", "/flux-events")


def utc_now() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def verify_signature(header: str, body: bytes, token: str) -> bool:
    if not header or "=" not in header:
        return False
    algorithm, received = header.split("=", 1)
    if algorithm.lower() != "sha256":
        return False
    expected = hmac.new(token.encode("utf-8"), body, hashlib.sha256).hexdigest()
    return hmac.compare_digest(expected, received.strip())


def summarize(event: dict) -> str:
    involved = event.get("involvedObject") or {}
    metadata = event.get("metadata") or {}
    cluster = metadata.get("cluster", "unknown")
    kind = involved.get("kind", "Unknown")
    namespace = involved.get("namespace", "")
    name = involved.get("name", "")
    severity = event.get("severity", "")
    reason = event.get("reason", "")
    message = event.get("message", "")
    obj = f"{kind}/{namespace}/{name}" if namespace else f"{kind}/{name}"
    return (
        f"[{utc_now()}] cluster={cluster} severity={severity} "
        f"object={obj} reason={reason} message={message}"
    )


class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt: str, *args) -> None:
        sys.stdout.write("%s - %s\n" % (utc_now(), fmt % args))
        sys.stdout.flush()

    def _write(self, status: int, body: str) -> None:
        payload = body.encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def do_GET(self) -> None:  # noqa: N802
        if self.path in ("/healthz", "/readyz"):
            self._write(200, "ok\n")
            return
        self._write(404, "not found\n")

    def do_POST(self) -> None:  # noqa: N802
        if self.path != EVENT_PATH:
            self._write(404, "not found\n")
            return

        length = int(self.headers.get("Content-Length", "0"))
        body = self.rfile.read(length)

        if HMAC_TOKEN:
            signature = self.headers.get("X-Signature", "")
            if not verify_signature(signature, body, HMAC_TOKEN):
                print(f"[{utc_now()}] rejected unsigned or invalid webhook", flush=True)
                self._write(401, "invalid signature\n")
                return

        try:
            event = json.loads(body.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError):
            print(f"[{utc_now()}] rejected non-JSON payload", flush=True)
            self._write(400, "invalid json\n")
            return

        print(summarize(event), flush=True)
        print(json.dumps(event, indent=2, sort_keys=True), flush=True)
        print("-" * 72, flush=True)
        self._write(202, "accepted\n")


def main() -> None:
    if not HMAC_TOKEN:
        print("HMAC_TOKEN is required", file=sys.stderr)
        sys.exit(1)
    server = ThreadingHTTPServer((LISTEN_HOST, LISTEN_PORT), Handler)
    print(
        f"[{utc_now()}] event printer listening on {LISTEN_HOST}:{LISTEN_PORT}{EVENT_PATH}",
        flush=True,
    )
    server.serve_forever()


if __name__ == "__main__":
    main()
