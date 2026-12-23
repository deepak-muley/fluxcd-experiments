# Notification controller

The notification-controller is installed by default with `flux install`. It handles inbound and outbound events for the rest of the GitOps toolkit.

This lab uses Flux `2.7.5`, whose notification CRDs are served as `notification.toolkit.fluxcd.io/v1beta3`. Newer Flux releases also serve `v1`. Match the API version to the Flux distribution on the cluster.

## Two directions

| Direction | Objects | Job |
| --- | --- | --- |
| Outbound | `Provider`, `Alert` | Forward reconciliation events to an external system |
| Inbound | `Receiver` | Accept a webhook and ask Flux to reconcile a source |

This lab uses the outbound path. A HelmRelease failure is already inside the cluster; the spoke needs to tell the hub.

A `Receiver` is the right object later, when GHCR or CI should tell a spoke “a new chart exists, reconcile now.” Receivers target sources such as `OCIRepository`. Downstream `HelmRelease` objects reconcile after the source updates.

## Provider

A `Provider` says where to send events and how to encode them.

This lab uses `type: generic-hmac` for the printer path:

```yaml
apiVersion: notification.toolkit.fluxcd.io/v1beta3
kind: Provider
metadata:
  name: hub-printer
  namespace: apps
spec:
  type: generic-hmac
  address: http://flux-hub-control-plane:30080/flux-events
  secretRef:
    name: hub-webhook
```

`generic-hmac` POSTs the Flux Event JSON and adds:

```text
X-Signature: sha256=<hex hmac of the body>
```

The HMAC key is the `token` field of the referenced Secret. The printer rejects requests whose signature does not match.

The NATS POC adds a second Provider, `type: nats`. Flux publishes the same Event JSON to a subject. The Secret then holds `username` and `password`, and `spec.channel` is the subject:

```yaml
apiVersion: notification.toolkit.fluxcd.io/v1beta3
kind: Provider
metadata:
  name: hub-nats
  namespace: apps
spec:
  type: nats
  address: nats://flux-hub-control-plane:30222
  channel: flux.events.helm.failed
  secretRef:
    name: nats-creds
```

Useful provider fields:

- `timeout`: how long delivery may take
- `suspend`: pause sending without deleting the object

## Alert

An `Alert` selects which events go to which provider.

```yaml
apiVersion: notification.toolkit.fluxcd.io/v1beta3
kind: Alert
metadata:
  name: helmrelease-failures
  namespace: apps
spec:
  providerRef:
    name: hub-printer
  eventSeverity: error
  eventMetadata:
    summary: HelmRelease or chart source failed
    cluster: flux-spoke-1
    env: lab
  eventSources:
    - kind: HelmRelease
      name: podinfo
      namespace: apps
    - kind: OCIRepository
      name: podinfo
      namespace: apps
```

### Severity

- `error`: only failures
- `info`: successes, progress, and failures

This lab uses `error` so the hub printer stays readable. A chat channel for deploy progress would use a second Alert with `info`.

### Event sources

Each source needs `kind` and `name`. `namespace` defaults to the Alert namespace, so this lab sets `namespace: apps` explicitly.

`name: '*'` matches every object of that kind in the namespace. That is convenient in a lab and noisy in a large fleet. Prefer names or `matchLabels` once more than one app exists.

This lab puts the Alert and Provider in `apps`, next to the HelmRelease. An Alert in `flux-system` can watch another namespace when `eventSources.namespace` is set, unless the controller was started with `--no-cross-namespace-refs=true`.

### Event metadata

`eventMetadata.cluster` is what lets the hub tell spoke-1 from spoke-2. Put identity in metadata. Do not rely on parsing the free-text `message`.

Metadata can also come from annotations on the involved object. Alert metadata and object annotations are merged; see the Flux Alert docs for precedence.

## Event payload

A generic webhook body looks like this:

```json
{
  "involvedObject": {
    "apiVersion": "helm.toolkit.fluxcd.io/v2",
    "kind": "HelmRelease",
    "name": "podinfo",
    "namespace": "apps"
  },
  "metadata": {
    "cluster": "flux-spoke-1",
    "env": "lab",
    "summary": "HelmRelease or chart source failed"
  },
  "severity": "error",
  "reason": "InstallFailed",
  "message": "Helm install failed: ...",
  "reportingController": "helm-controller",
  "timestamp": "2026-12-22T22:00:00Z"
}
```

The printer writes a one-line summary, then the full JSON.

## Observing notification objects

```sh
flux get alerts -A
kubectl -n apps get providers
kubectl -n apps describe alert helmrelease-failures
flux events --for HelmRelease/podinfo -n apps
kubectl -n flux-system logs deploy/notification-controller
```

`Provider` and `Alert` do not expose rich Ready conditions. If the hub stays quiet, the controller logs are the source of truth.

## Further reading

- [Providers](https://fluxcd.io/flux/components/notification/providers/), including `generic-hmac` and `nats`
- [Alerts](https://fluxcd.io/flux/components/notification/alerts/)
- [Receivers](https://fluxcd.io/flux/components/notification/receivers/)
- [Flux alerts guide](https://fluxcd.io/flux/monitoring/alerts/)
- [Setting up Notifications, Alerts, & Webhooks](https://www.youtube.com/watch?v=cakxixc-yQk)

The full list is in [Further reading](10-further-reading.md).
