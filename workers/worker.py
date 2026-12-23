#!/usr/bin/env python3
"""JetStream workers for Flux events.

ROLE=status keeps the latest failure per cluster/object.
ROLE=notify prints each event, standing in for Slack or Alertmanager.

Each role uses its own durable consumer, so the two worker types scale
independently and a restart resumes from the last ack.
"""

from __future__ import annotations

import asyncio
import json
import os
import signal
import sys
from datetime import datetime, timezone
from pathlib import Path

import nats
from nats.js.api import AckPolicy, ConsumerConfig, DeliverPolicy, StreamConfig


NATS_URL = os.environ.get("NATS_URL", "nats://nats.hub-system.svc:4222")
NATS_USER = os.environ.get("NATS_USER", "")
NATS_PASSWORD = os.environ.get("NATS_PASSWORD", "")
ROLE = os.environ.get("ROLE", "notify")
STREAM = os.environ.get("STREAM", "FLUX_EVENTS")
SUBJECT = os.environ.get("SUBJECT", "flux.events.helm.failed")
DURABLE = os.environ.get("DURABLE", f"{ROLE}-workers")
READY_FILE = Path(os.environ.get("READY_FILE", "/tmp/worker-ready"))


def utc_now() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def event_key(event: dict) -> str:
    involved = event.get("involvedObject") or {}
    metadata = event.get("metadata") or {}
    return "/".join(
        [
            str(metadata.get("cluster", "unknown")),
            str(involved.get("namespace", "")),
            str(involved.get("kind", "")),
            str(involved.get("name", "")),
        ]
    )


def summarize(event: dict) -> str:
    involved = event.get("involvedObject") or {}
    metadata = event.get("metadata") or {}
    return (
        f"[{utc_now()}] role={ROLE} cluster={metadata.get('cluster', 'unknown')} "
        f"severity={event.get('severity', '')} "
        f"object={involved.get('kind', '')}/{involved.get('namespace', '')}/{involved.get('name', '')} "
        f"reason={event.get('reason', '')} message={event.get('message', '')}"
    )


class StatusStore:
    def __init__(self) -> None:
        self.failures: dict[str, dict] = {}

    def apply(self, event: dict) -> None:
        key = event_key(event)
        self.failures[key] = {
            "cluster": (event.get("metadata") or {}).get("cluster"),
            "reason": event.get("reason"),
            "message": event.get("message"),
            "timestamp": event.get("timestamp"),
        }
        print(summarize(event), flush=True)
        print(
            f"[{utc_now()}] role=status current_failures={len(self.failures)} keys={sorted(self.failures)}",
            flush=True,
        )


async def ensure_stream(js) -> None:
    try:
        await js.stream_info(STREAM)
    except Exception:
        await js.add_stream(
            StreamConfig(
                name=STREAM,
                subjects=["flux.events.>"],
                max_msgs=10000,
            )
        )
        print(f"[{utc_now()}] created JetStream stream {STREAM}", flush=True)


async def run() -> None:
    if ROLE not in ("status", "notify"):
        print("ROLE must be status or notify", file=sys.stderr)
        sys.exit(1)

    nc = await nats.connect(
        servers=[NATS_URL],
        user=NATS_USER or None,
        password=NATS_PASSWORD or None,
        name=f"flux-{ROLE}-worker",
    )
    js = nc.jetstream()
    await ensure_stream(js)

    sub = await js.pull_subscribe(
        SUBJECT,
        durable=DURABLE,
        stream=STREAM,
        config=ConsumerConfig(
            durable_name=DURABLE,
            ack_policy=AckPolicy.EXPLICIT,
            deliver_policy=DeliverPolicy.ALL,
            filter_subject=SUBJECT,
        ),
    )
    print(
        f"[{utc_now()}] role={ROLE} durable={DURABLE} waiting on {SUBJECT}",
        flush=True,
    )
    READY_FILE.write_text("ready\n", encoding="utf-8")

    stop = asyncio.Event()
    loop = asyncio.get_running_loop()
    for sig in (signal.SIGTERM, signal.SIGINT):
        loop.add_signal_handler(sig, stop.set)

    store = StatusStore()
    while not stop.is_set():
        try:
            messages = await sub.fetch(10, timeout=1)
        except nats.errors.TimeoutError:
            continue
        for msg in messages:
            try:
                event = json.loads(msg.data.decode("utf-8"))
            except (UnicodeDecodeError, json.JSONDecodeError):
                print(f"[{utc_now()}] role={ROLE} skipping non-JSON payload", flush=True)
                await msg.ack()
                continue
            if ROLE == "status":
                store.apply(event)
            else:
                print(summarize(event), flush=True)
                print(json.dumps(event, indent=2, sort_keys=True), flush=True)
                print("-" * 72, flush=True)
            await msg.ack()

    READY_FILE.unlink(missing_ok=True)
    await nc.drain()
    print(f"[{utc_now()}] role={ROLE} stopped", flush=True)


if __name__ == "__main__":
    asyncio.run(run())
