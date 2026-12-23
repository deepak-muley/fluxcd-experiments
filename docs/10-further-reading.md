# Further reading

Public docs and videos that match this lab: notification-controller, gitless Helm, and the NATS worker path.

Current Flux docs use `notification.toolkit.fluxcd.io/v1`. This lab’s Flux `2.7.5` serves `v1beta3`. The fields are the same; match `apiVersion` to the cluster.

## Notification controller

Start here when you want the upstream object model behind `Provider`, `Alert`, and `Receiver`.

| Topic | Link |
| --- | --- |
| Controller overview | [Notification Controller](https://fluxcd.io/flux/components/notification/) |
| Outbound destinations | [Providers](https://fluxcd.io/flux/components/notification/providers/) |
| Event filters | [Alerts](https://fluxcd.io/flux/components/notification/alerts/) |
| Inbound webhooks | [Receivers](https://fluxcd.io/flux/components/notification/receivers/) |
| Event JSON shape | [Events](https://fluxcd.io/flux/components/notification/events/) |
| Controller flags | [Controller Options](https://fluxcd.io/flux/components/notification/options/) |
| API reference | [Notification API v1](https://fluxcd.io/flux/components/notification/api/v1/) |
| Source repo | [fluxcd/notification-controller](https://github.com/fluxcd/notification-controller) |

Guides that show the same objects in a cluster:

- [Flux alerts](https://fluxcd.io/flux/monitoring/alerts/) — Slack-style Provider + Alert, plus Git commit status
- [Flux events](https://fluxcd.io/flux/monitoring/events/) — how to read the Kubernetes events that Alerts forward
- [Flux monitoring](https://fluxcd.io/flux/monitoring/) — alerts, metrics, logs, and events together
- [Manage Helm Releases](https://fluxcd.io/flux/guides/helmreleases/) — HelmRelease notifications and webhook receivers

Provider pages worth opening next to this lab:

- `generic-hmac` on [Providers](https://fluxcd.io/flux/components/notification/providers/) — the printer path and `X-Signature`
- `nats` on the same page — the JetStream POC path
- `alertmanager` and `slack` — the usual replacements for the lab printer

This lab uses the outbound path only. Receivers are the next lesson: an external webhook asks Flux to reconcile a source.

## Gitless Helm

| Topic | Link |
| --- | --- |
| HelmRelease CRD | [Helm Releases](https://fluxcd.io/flux/components/helm/helmreleases/) |
| Helm guide | [Manage Helm Releases](https://fluxcd.io/flux/guides/helmreleases/) |
| OCIRepository CRD | [OCI Repositories](https://fluxcd.io/flux/components/source/ocirepositories/) |
| OCI how-to | [OCI cheatsheet](https://fluxcd.io/flux/cheatsheets/oci-artifacts/) |
| Source controller | [Source Controllers](https://fluxcd.io/flux/components/source/) |

HelmRelease events such as `UpgradeFailed` are what the spoke Alert matches. The HelmRelease docs list those event reasons.

## NATS JetStream

The POC stores Flux events in JetStream so status and notify workers can scale and replay independently.

- [JetStream concepts](https://docs.nats.io/concepts/jetstream) — streams, consumers, acks, replay
- [Durable consumer tutorial](https://docs.nats.io/tutorials/stream-consumer) — a consumer that survives restarts

## Videos

These are public recordings. Older talks may show `v1beta1` YAML; the objects are still Provider, Alert, and Receiver.

| Video | Why watch it |
| --- | --- |
| [Setting up Notifications, Alerts, & Webhooks with Flux v2](https://www.youtube.com/watch?v=cakxixc-yQk) — Alison Dowdney, Weaveworks | Walkthrough of Provider, Alert, commit status, and Receiver |
| [Full GitOps Tutorial: Getting started with Flux](https://www.youtube.com/watch?v=5u45lXmhgxA) — Anaïs Urlichs | Flux install, Helm, then Slack alerts from about 30:44 |
| [GitOps Tutorial with FluxCD 2](https://www.youtube.com/watch?v=HqTzuOBP0eY) — Stefan Prodan, Rawkode Academy | Toolkit overview, including notification-controller inbound and outbound roles |
| [Flux - The GitLess GitOps Edition](https://www.youtube.com/watch?v=TFv15d0iy8M) — Stefan Prodan and Dipti Pai, KubeCon NA 2025 | Why Flux can treat OCI as the desired-state store |
| [Flux Beyond Git: Harnessing the Power of OCI](https://www.youtube.com/watch?v=gKR95Kmc5ac) — Stefan Prodan and Hidde Beydals | OCI artifacts as the source Flux reconciles |
| [Happier Helming with Flux](https://www.youtube.com/watch?v=AwpOK525imo) — Scott Rigby and Kingdon Barrett | HelmRelease workflows that this lab’s failure path sits on |

More talks are listed on [Flux resources](https://fluxcd.io/resources/).

## How this maps to the lab

1. Read [Notification controller](02-notification-controller.md), then the upstream [Alerts](https://fluxcd.io/flux/components/notification/alerts/) and [Providers](https://fluxcd.io/flux/components/notification/providers/) pages.
2. Watch Alison Dowdney’s notifications video for the same objects in a live demo.
3. Run [Walkthrough](05-walkthrough.md) and [NATS POC](09-nats-poc.md).
4. Use [Receivers](https://fluxcd.io/flux/components/notification/receivers/) when you want GHCR or CI to trigger reconciliation.
