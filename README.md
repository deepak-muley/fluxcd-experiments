# FluxCD experiments

Learning ground for Flux, starting with the notification-controller in a hub-and-spoke kind fleet.

When a gitless HelmRelease fails on a spoke, that spoke’s Flux `Alert` posts the event to a printer on the hub. The hub prints each event as it arrives.

## What this lab teaches

- Hub-and-spoke notification flow with Flux `Provider` and `Alert`
- Gitless Helm delivery with `OCIRepository` and `HelmRelease.spec.chartRef`
- How to force a Helm install failure and watch the hub receive it
- Notification-controller practices that still apply when the printer is later replaced with Slack or Alertmanager
- A NATS JetStream POC where status and notify workers scale independently and replay after downtime

## Prerequisites

- Docker
- [kind](https://kind.sigs.k8s.io/)
- kubectl
- Flux CLI
- openssl

This lab creates dedicated clusters and leaves any existing kind clusters alone:

- `flux-hub`
- `flux-spoke-1`
- `flux-spoke-2`

Three kind control planes need spare Docker CPU and memory. If cluster creation fails because the machine is already busy, start with one spoke:

```sh
LAB_SPOKES="flux-spoke-1" ./hack/up.sh
```

## Quick start

```sh
./hack/up.sh
./hack/watch.sh
```

In a second terminal:

```sh
./hack/break.sh flux-spoke-1
```

The hub printer should log a `HelmRelease/apps/podinfo` error with `cluster=flux-spoke-1`. Restore with:

```sh
./hack/restore.sh flux-spoke-1
```

Tear down only this lab:

```sh
./hack/down.sh
```

## Docs

1. [Architecture](docs/01-architecture.md)
2. [Notification controller](docs/02-notification-controller.md)
3. [Gitless Helm GitOps](docs/03-gitless-gitops.md)
4. [Best practices](docs/04-best-practices.md)
5. [Walkthrough](docs/05-walkthrough.md)
6. [Troubleshooting](docs/06-troubleshooting.md)
7. [Scalability](docs/07-scalability.md)
8. [Ideal scalable architecture](docs/08-ideal-architecture.md)
9. [NATS POC](docs/09-nats-poc.md)
10. [Further reading](docs/10-further-reading.md) — official Flux docs and videos

## Layout

```text
clusters/hub/     hub printer, NATS, workers
clusters/spoke/   OCIRepository, HelmRelease, webhook and NATS alerts
docs/             lesson notes and practices
hack/             kind configs and lab scripts
printer/          hub webhook printer
workers/          JetStream status and notify workers
```
