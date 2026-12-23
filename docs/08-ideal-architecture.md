# Ideal scalable architecture

The lab printer is a web server. Every spoke `notification-controller` opens an HTTP connection to it. That is fine for two kind clusters. It is the wrong place to absorb 400 spokes, many apps, and bursty failures.

This note separates three jobs:

1. **Publish** the Flux event
2. **Store** it durably
3. **Process** it with workers that can scale on their own

## Why the printer does not scale by itself

`printer/server.py` accepts `POST /flux-events`, checks HMAC, prints JSON, and returns `202`.

That couples three things that should be independent:

- inbound HTTP connections from every spoke
- request latency, because printing happens before the response
- durability, because stdout is not a queue

Adding printer replicas behind a Service helps connection count. It does not give you replay, fan-out, or independent consumers. If the only replica is down, spokes retry for `Provider.spec.timeout` and then the event is gone from the hub’s point of view.

## Better shape: NATS in the middle

NATS is a good hub bus for this fleet. Flux already has a `nats` Provider, so spokes can publish without a custom webhook.

```text
spoke Flux Alert
    -> NATS / JetStream subject  flux.events.helm.failed
        -> worker group: dedupe + current status
        -> worker group: Slack / Alertmanager
        -> worker group: audit store
```

Two workable ingest paths:

| Path | How spokes publish | When to use |
| --- | --- | --- |
| Direct NATS | `Provider.spec.type: nats`, `address` = NATS URL, `channel` = subject | Preferred once you leave the lab |
| Webhook ingest | Keep `generic-hmac`, ingest verifies HMAC and publishes to JetStream | Useful if spokes may not reach NATS directly |

Direct NATS removes the hub HTTP server from the spoke path. Ingest replicas are then unnecessary. Workers never accept spoke connections.

Example spoke Provider:

```yaml
apiVersion: notification.toolkit.fluxcd.io/v1beta3
kind: Provider
metadata:
  name: hub-nats
  namespace: apps
spec:
  type: nats
  address: nats://nats.hub.example:4222
  channel: flux.events.helm.failed
  timeout: 30s
  secretRef:
    name: nats-creds
```

Use JetStream, not core NATS alone. Core NATS is fire-and-forget: if no worker is subscribed, the message is gone. JetStream stores the stream and lets consumers catch up.

## Scale workers independently

Workers should not share a process with ingest.

| Component | Scales with | Does |
| --- | --- | --- |
| Spoke notification-controller | cluster size | match Alerts, publish |
| NATS / JetStream | publish rate, retention | accept and store |
| Status workers | consumer lag | dedupe, keep current failure state |
| Notify workers | outbound API limits | Slack, Alertmanager, tickets |
| Audit workers | write throughput | long-term history |

Use a JetStream **queue group** or durable consumer per worker type. Replicas of the same worker share the load. Different worker types each get their own consumer, so a slow Slack worker does not block the status writer.

A status worker is the right place to answer “what is failing right now?” It stores the latest state keyed by:

```text
cluster + namespace + kind + name
```

Notify workers can then page on transitions, not on every repeated Helm timeout.

## What happens when a server goes down

Flux notification-controller does **not** keep an outbound retry log after the Provider timeout. Replay depends on what accepted the event.

### Lab printer, or any webhook with no queue

1. Spoke POSTs the event.
2. If the printer is down, Flux retries until `Provider.spec.timeout` (`30s` in this lab).
3. If the printer never returns 2xx, that delivery attempt is dropped.
4. Flux will **not** automatically resend that same webhook later.
5. You may still see a **new** event later, because the HelmRelease is still failing and helm-controller emits again on the next reconcile. That is a new event, not a replay of the missed one.

If the printer returns `202` and then dies before anyone reads the log, Flux treats delivery as successful. The event is lost.

### Direct NATS with JetStream

1. Spoke publishes to JetStream.
2. If NATS acknowledges the publish, the event is stored.
3. If workers are down, messages stay in the stream. When workers return, they continue from the durable consumer offset. **Yes, they receive the messages.**
4. If NATS itself is down, Flux retries until Provider timeout, same as a down webhook. After that, only a later reconcile can emit a new event.

So: workers can restart and catch up. The bus must be up, or highly available, at publish time.

### Webhook ingest in front of JetStream

Same rule: the ingest server must publish to JetStream **before** returning 2xx. If ingest returns success and then fails to enqueue, the event is lost. If ingest is down, Flux retries until timeout.

## Ideal architecture

```text
                    +---------------------------+
                    | spokes                    |
                    | helm-controller           |
                    | notification-controller   |
                    | Alert: error, scoped      |
                    | Provider: nats            |
                    +-------------+-------------+
                                  |
                                  | publish + JetStream ack
                                  v
                    +---------------------------+
                    | hub NATS JetStream        |
                    | stream: FLUX_EVENTS       |
                    | subjects:                 |
                    |   flux.events.*.failed    |
                    |   flux.events.*.info      |
                    +--+----------+----------+--+
                       |          |          |
           durable     |          |          |  durable
           consumer    |          |          |  consumer
                       v          v          v
                 status      notify      audit
                 workers     workers     workers
                 (N pods)    (N pods)    (N pods)
                       |          |
                       v          v
                 current     Alertmanager
                 failure     Slack / tickets
                 store
```

Properties of this design:

- Spokes never connect to worker Pods.
- HTTP connection scaling disappears if spokes publish to NATS.
- Worker types scale separately.
- JetStream gives at-least-once delivery to workers. Workers must be idempotent.
- Status and paging are different consumers, so one slow sink does not stall the others.
- The hub still does not need kubeconfigs for 400 spokes.

## Delivery guarantees to design for

| Stage | Guarantee | What you must do |
| --- | --- | --- |
| Flux -> NATS | retry until Provider timeout | run NATS HA; keep timeout realistic |
| JetStream store | durable after ack | use a stream, not core NATS only |
| JetStream -> worker | at least once | dedupe; make handlers idempotent |
| Worker -> Slack | depends on the sink | retry with backoff; do not block the consumer forever |

At-least-once means a worker can see the same failure twice. That is expected. Dedupe on `cluster + object + reason + message`.

## What to keep from the lab

- spoke-side Alerts and `eventMetadata.cluster`
- error severity for the hub failure path
- HMAC if you keep a webhook ingest
- source and HelmRelease both watched

## What to replace

- one printer Pod as the system of record
- `kubectl logs -f` as the operator interface
- assuming a down webhook will be replayed later
- scaling only the HTTP server when the real need is durable fan-out

The lab printer remains useful for seeing the first event. The fleet design starts when publish, store, and process are separate.

This repo includes a runnable slice of that design: hub NATS JetStream, a status worker, and a notify worker. Follow [NATS POC](09-nats-poc.md).
