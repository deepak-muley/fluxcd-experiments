# Best practices

These are the habits this lab is meant to make concrete. The printer is local; the Flux objects are the same ones you would use in a real fleet.

## Notifications

**Send failures and progress on different Alerts.**  
Use `eventSeverity: error` for paging or hub failure logs. Use a second Alert with `info` if a team wants deploy progress. Mixing both into one destination hides the failures.

**Stamp cluster identity on every Alert.**  
Set `eventMetadata.cluster`, and usually `env` and `summary`. In a hub that receives every spoke, the message text is a poor identifier.

**Scope event sources.**  
Match the HelmRelease and its chart source. `name: '*'` is fine while the namespace has one app. After that, select by name or label.

**Alert on the source and the applier.**  
Watch `OCIRepository` and `HelmRelease`. Chart pull errors, auth errors, and missing tags happen before Helm runs.

**Prefer `generic-hmac` for custom webhooks.**  
The hub can reject unsigned traffic. Keep the HMAC token in a Secret. Do not commit tokens, webhook URLs with credentials, or chat bot tokens.

**One Provider per destination.**  
A hub printer, a Slack channel, and PagerDuty should be separate Providers. Alerts then choose the destination without rewriting encoding details.

**Suspend instead of deleting during maintenance.**  
`Provider.spec.suspend: true` stops delivery and keeps the wiring.

**Debug from controller logs.**  
`Provider` and `Alert` are not rich status objects. If events are missing, check Alert selectors, severity, Secret keys, provider address, and `notification-controller` logs.

**Respect tenant boundaries.**  
On shared clusters, run notification-controller with `--no-cross-namespace-refs=true` so one namespace cannot subscribe to another namespace’s events.

## Helm and gitless sources

**Use `OCIRepository` plus `HelmRelease.spec.chartRef`.**  
Chart fetch stays a first-class source. You can pin, alert, and reconcile it independently of the release.

**Pin versions you intend to keep.**  
This lab pins chart tag `7.1.0`. Floating tags are for experiments. Digests are stronger than tags when you promote between environments.

**Set timeout, interval, and remediation on purpose.**  
Defaults are convenient and surprising. A five-minute Helm wait is a long time to learn that an image tag is wrong. Retries are useful in production and noisy if you do not expect them.

**Keep install waits enabled while learning failures.**  
`disableWait: true` hides readiness problems. Use it only when you need to inspect a release that would otherwise roll back or time out.

**Enable drift detection after the happy path works.**  
GitOps is continuous reconciliation. Drift detection makes `kubectl edit` visible as a correction, which is a later lesson.

**Give source-controller credentials that can only pull.**  
Private registries belong in Secrets or workload identity, never in Git.

## Hub and spoke

**Let spokes reconcile and the hub observe.**  
The hub does not need admin kubeconfigs for every spoke just to print failures. Push events out from the cluster that saw them.

**Keep the hub receiver boring.**  
Verify HMAC, log or forward, return quickly. Do not put cluster credentials or reconciliation logic in the printer.

**Use dedicated clusters for experiments.**  
This repo creates `flux-hub`, `flux-spoke-1`, and `flux-spoke-2`. Reusing unrelated kind clusters makes kube-context mistakes look like Flux bugs.

**Make the lab reconstructable.**  
Scripts create clusters, install Flux, generate the HMAC token, and apply manifests. Desired state lives in YAML. Secrets are generated into `.lab/`, which is gitignored.

## What to add after this lab

1. Package spoke manifests as OCI artifacts and reconcile them with a Flux `Kustomization`.
2. Add a `Receiver` so a registry webhook triggers `OCIRepository` reconciliation immediately.
3. Replace the printer with Slack or Alertmanager, keeping the same Alerts.
4. Verify chart signatures with Cosign on the `OCIRepository`.
5. Turn on multi-tenant notification flags and split Alerts by namespace.
6. Replace the lab printer with a fast ingest, queue, and dedupe path before pointing hundreds of spokes at the hub. See [Scalability](07-scalability.md), [Ideal scalable architecture](08-ideal-architecture.md), and the runnable [NATS POC](09-nats-poc.md).

Upstream docs and videos are listed in [Further reading](10-further-reading.md).
