# Troubleshooting

## Hub printer never logs a failure

Check the spoke HelmRelease actually failed:

```sh
flux --context kind-flux-spoke-1 get helmreleases -A
kubectl --context kind-flux-spoke-1 -n apps describe helmrelease podinfo
```

If the release is still progressing, wait for the Helm action to finish and check `kubectl describe helmrelease`.

Check the Alert and Provider:

```sh
flux --context kind-flux-spoke-1 get alerts -A
kubectl --context kind-flux-spoke-1 -n apps get provider hub-printer -o yaml
kubectl --context kind-flux-spoke-1 -n flux-system logs deploy/notification-controller
```

Common causes:

- Alert `eventSources` namespace does not match `apps`
- Provider is suspended
- HMAC Secret missing `token`
- Spoke cannot reach `flux-hub-control-plane:30080`

From a spoke node:

```sh
docker exec flux-spoke-1-control-plane curl -sS -o /dev/null -w '%{http_code}\n' \
  http://flux-hub-control-plane:30080/healthz
```

A healthy printer returns `200`.

## Printer logs `rejected unsigned or invalid webhook`

The spoke Provider token and the hub printer token differ. Recreate both Secrets from `.lab/hmac-token`, or rerun `./hack/up.sh`.

## HelmRelease never becomes Ready on first install

```sh
flux --context kind-flux-spoke-1 get sources oci -A
kubectl --context kind-flux-spoke-1 -n apps describe ocirepository podinfo
```

The spoke needs egress to GHCR to pull `oci://ghcr.io/stefanprodan/charts/podinfo:7.1.0`.

## NATS workers stay silent

Confirm the spoke can reach hub NATS:

Kind nodes often have no `nc`. Use bash `/dev/tcp` from the spoke control-plane container:

```sh
docker exec flux-spoke-1-control-plane bash -c 'echo >/dev/tcp/flux-hub-control-plane/30222 && echo ok'
```

Then check worker logs for `waiting on flux.events.helm.failed`, and confirm the spoke has `Provider/hub-nats` plus Secret `nats-creds` in `apps`.

If notify was scaled to zero, resume it with `./hack/resume-workers.sh notify`. Missed events should appear after the durable consumer reconnects.

## `no matches for kind "Provider"`

Flux `2.7.5` serves `Provider` and `Alert` as `notification.toolkit.fluxcd.io/v1beta3`. If a manifest uses `v1`, kubectl cannot map the kind. Check the served versions:

```sh
kubectl get crd providers.notification.toolkit.fluxcd.io -o jsonpath='{.spec.versions[*].name}{"\n"}'
```

## `flux install` fails

Confirm the context exists and the API server is reachable:

```sh
kubectl --context kind-flux-hub get nodes
flux --context kind-flux-hub check --pre
```

The Flux CLI in this environment may be older than the current release. Upgrade with the official install method if CRDs or flags do not match these manifests.

## Kind cannot create another cluster

This lab wants three dedicated clusters: hub plus two spokes. Docker Desktop on a laptop with many existing kind clusters can run out of CPU or memory while kubeadm is still starting. Symptoms include `kube-apiserver is not healthy`, TLS handshake timeouts, and `kubernetes-admin` suddenly getting Forbidden.

Stop unused clusters, raise Docker memory, or bring up a smaller fleet:

```sh
LAB_SPOKES="flux-spoke-1" ./hack/up.sh
```

`./hack/down.sh` removes only the lab clusters.

## Events arrive without `cluster=`

The Alert on that spoke was applied without substituting `CLUSTER_NAME`. Re-run `./hack/up.sh`, or apply `clusters/spoke/alert.yaml` after replacing the placeholder.
