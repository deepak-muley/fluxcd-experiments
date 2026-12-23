# Architecture

This lab is a small hub-and-spoke fleet:

```text
                 +---------------------------+
                 | flux-hub                  |
                 |                           |
                 |  event-printer            |
                 |  NodePort 30080           |
                 |  POST /flux-events        |
                 +------------^--------------+
                              |
              HMAC-signed Flux Event JSON
                              |
          +-------------------+-------------------+
          |                                       |
+---------+----------+                 +----------+---------+
| flux-spoke-1       |                 | flux-spoke-2       |
|                    |                 |                    |
| OCIRepository      |                 | OCIRepository      |
| HelmRelease        |                 | HelmRelease        |
| Alert + Provider   |                 | Alert + Provider   |
+--------------------+                 +--------------------+
```

## Roles

**Spokes** own reconciliation. Each spoke pulls the podinfo Helm chart from GHCR, installs it with a `HelmRelease`, and watches for failures.

**Hub** owns visibility. It does not need kubeconfig access to the spokes for this lesson. It only receives webhook events and prints them.

**Printer** is a stand-in for Slack, Microsoft Teams, or Alertmanager. Keep the Flux `Provider`/`Alert` shape the same when you later change the destination.

## Event path

1. `helm-controller` on a spoke tries to install or upgrade `HelmRelease/apps/podinfo`.
2. On failure it emits a Kubernetes event with `severity=error`.
3. `notification-controller` matches that event to `Alert/helmrelease-failures`.
4. The Alert sends the event through `Provider/hub-printer`.
5. The provider POSTs JSON to `http://flux-hub-control-plane:30080/flux-events`.
6. The printer verifies `X-Signature` and writes the event to stdout.

Kind places every cluster on the shared `kind` Docker network, so a spoke pod can reach the hub control-plane container by name. NodePort `30080` is how that traffic enters the hub cluster.

## Why the hub prints

The first learning goal is to see the event, not to operate a chat integration. `./hack/watch.sh` follows the printer logs. After that path is clear, swap the provider type and address.

## What this lab does not do yet

- Flux `Receiver` objects. Those are inbound webhooks that trigger reconciliation.
- Packaging the spoke desired state itself as an OCI artifact. The chart is already gitless; the HelmRelease is still applied by the lab scripts.
- Multi-tenant isolation flags such as `--no-cross-namespace-refs=true`.

Those are natural next lessons once the failure notification path works.

The hub URL in the spoke Provider is the printer in `printer/server.py`, exposed on NodePort `30080`. That process is enough for two kind spokes. Fleet scale is covered in [Scalability](07-scalability.md).

The same lab also publishes failures to hub NATS on NodePort `30222`. Status and notify workers read JetStream independently of the printer. That path is in [NATS POC](09-nats-poc.md).
