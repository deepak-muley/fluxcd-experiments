# Scalability

This lab uses one hub printer so you can see events. The same push model can serve hundreds of spokes. The printer itself cannot.

## Where the lab endpoint runs

`Provider.spec.address` is:

```text
http://flux-hub-control-plane:30080/flux-events
```

That URL is **not** the Flux notification-controller. It is a tiny HTTP server on the hub:

| Piece | Location |
| --- | --- |
| Source code | `printer/server.py` |
| How it gets onto the cluster | `hack/up.sh` copies that file into ConfigMap `hub-system/event-printer` |
| Process | Deployment `hub-system/event-printer`, container command `python3 /app/server.py` |
| In-cluster Service | `hub-system/event-printer:8080` |
| Cross-cluster entry | NodePort `30080` on the hub kind node |
| DNS name spokes use | `flux-hub-control-plane`, the hub control-plane container on the shared `kind` Docker network |

Each spoke notification-controller POSTs to that address. The hub notification-controller does not receive those POSTs.

The handler verifies HMAC, prints the JSON to stdout, and returns `202`. `./hack/watch.sh` is only `kubectl logs -f` on that one Pod.

## What already scales

The expensive work stays on the spokes:

- each spoke runs its own `source-controller`, `helm-controller`, and `notification-controller`
- each spoke decides locally whether an event matches an `Alert`
- the hub does not list HelmReleases across 400 kube-apiservers

Adding spokes adds spoke-side controllers. Hub ingest grows with **event rate**, not with the number of Kubernetes APIs.

That is the design to keep.

## What does not scale in this lab

The current printer is a teaching tool:

- one replica
- one Python process
- pretty-prints every accepted event to stdout
- NodePort on a single kind node
- one shared HMAC token
- a human watching logs

400 spokes with many apps will produce bursts: chart updates, retries, drift corrections, and repeated failures every reconciliation interval. A single log-printing Pod will drop or delay those POSTs. Flux will retry until `Provider.spec.timeout`, then the event is lost from the hub’s point of view.

## Scale the design, not the printer

Keep the Flux side the same: spoke `Alert` + `Provider`. Replace the destination and the filtering.

```text
400 spokes
  notification-controller
        |
        |  HMAC POST, failures only
        v
hub ingest  (N replicas, verify, enqueue, return quickly)
        |
        v
durable queue  (NATS, Kafka, Pub/Sub, SQS)
        |
        +--> dedupe / enrich
        +--> Alertmanager / Slack / ticket / dashboard
```

Flux can also publish directly to NATS with `Provider.spec.type: nats`. That is often a better hub bus than a custom webhook once you leave the lab. This repo runs that path with JetStream, a status worker, and a notify worker. Follow [NATS POC](09-nats-poc.md). The full target design, including worker replay after downtime, is in [Ideal scalable architecture](08-ideal-architecture.md).

### 1. Cut event volume at the spoke

Most scale problems are noise, not HTTP capacity.

- Use `eventSeverity: error` for hub failure ingest. `info` forwards every successful reconcile of every app.
- Scope `eventSources` by name or `matchLabels`. `HelmRelease` `name: '*'` across many namespaces is a flood.
- Split Alerts: platform failures to the hub, app progress to the owning team.
- Use `exclusionList` for known noisy messages.
- Stamp `eventMetadata.cluster`, `env`, and `team` so the hub can route without parsing text.

A quiet fleet of 400 spokes is easier than two chatty spokes with `info` Alerts on every HelmRelease.

### 2. Make hub ingest stateless and fast

The receiver should:

1. verify HMAC or mTLS
2. validate JSON
3. write to a queue
4. return `2xx` immediately

Do not pretty-print, call Slack, or open spoke kubeconfigs on the request path. Those belong in consumers.

Run several replicas behind a ClusterIP or LoadBalancer. Use a readiness probe. Set resource requests. The lab NodePort is only for kind DNS.

### 3. Put a durable buffer behind ingest

Spokes retry for a short timeout. If the hub is restarting, events disappear unless something durable accepted them.

A queue lets ingest stay small while consumers catch up. Partition by cluster or environment if one noisy spoke should not block the rest.

### 4. Deduplicate repeated failures

A broken HelmRelease fails again on every `spec.interval`. 400 spokes times many apps times retries becomes the same error thousands of times.

Dedupe on a key such as:

```text
cluster + involvedObject + reason + message hash
```

Keep the first event, count repeats, and emit a recovery when the object becomes Ready again. Recovery needs a second Alert with `info`, or a separate status watcher. This lab’s error-only Alert will not send recoveries.

### 5. Route by metadata, not by one inbox

One Slack channel or one terminal cannot hold 400 clusters.

Route with Alert metadata:

- prod failures to on-call
- staging failures to the owning team
- source-controller errors to the platform queue

Keep one Provider per destination class. Do not make every spoke Alert know every consumer.

### 6. Treat identity and secrets as fleet objects

A single shared HMAC token is fine for two kind spokes. At 400 spokes:

- prefer per-environment or per-tenant tokens, or mTLS from spoke to hub
- rotate tokens with overlapping validity
- restrict hub ingest with NetworkPolicy and, if exposed, an allowlist or private link
- never put the token in Git

The hub still should not need admin kubeconfigs for the spokes. Push keeps the trust boundary small.

### 7. Size Flux notification-controller on each spoke

The spoke controller is usually not the bottleneck, but it can be if one cluster has thousands of objects and `info` Alerts.

Watch:

- notification-controller CPU, memory, and error logs
- Provider delivery timeouts
- Alert match scope

Scale the spoke controller vertically or narrow Alerts before inventing a hub-side pull model.

### 8. Observe the notification path itself

At fleet scale you need to know when notifications fail:

- ingest request rate, 401s, 5xxs, latency
- queue depth and consumer lag
- dropped or timed-out Provider deliveries, from spoke notification-controller logs
- a heartbeat or canary Alert from each environment

If the hub is silent, that can mean “all healthy” or “ingest is down.” Those must look different.

## Rough capacity picture

These are design numbers, not measurements from this lab.

Assume 400 spokes, 50 Helm apps each, error-only Alerts:

- steady state should be near zero events if the fleet is healthy
- a bad chart rollout can fail many spokes at once: hundreds to thousands of events in a few minutes
- retries and intervals repeat those failures until someone fixes the chart

Design for the burst, not the average. Filtering, fast ingest, a queue, and dedupe matter more than making the Python printer print faster.

## What to keep from this lab

- spokes push, hub observes
- HMAC on the webhook
- cluster identity in `eventMetadata`
- error Alerts for the hub path
- source and HelmRelease both in `eventSources`

## What to replace before 400 spokes

- the single-replica stdout printer
- NodePort as the public contract
- one shared token forever
- `kubectl logs -f` as the operator interface
- `info` severity on fleet-wide Alerts
