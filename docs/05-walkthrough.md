# Walkthrough

Work through this in order. Each step has an observe command so you can see what Flux did.

## 1. Bring the fleet up

```sh
./hack/up.sh
```

The script:

1. Creates `flux-hub`, `flux-spoke-1`, and `flux-spoke-2`
2. Runs `flux install` on each cluster
3. Generates an HMAC token in `.lab/hmac-token`
4. Deploys the hub printer, NATS JetStream, and the status/notify workers
5. Applies the gitless HelmRelease plus webhook and NATS notification objects on both spokes
6. Waits until both HelmReleases are Ready

If Docker is already hosting several other kind clusters, create only one spoke:

```sh
LAB_SPOKES="flux-spoke-1" ./hack/up.sh
```

Check:

```sh
./hack/status.sh
kubectl --context kind-flux-spoke-1 -n apps get ocirepository,helmrelease,deploy
```

You should see `OCIRepository/podinfo` Ready, `HelmRelease/podinfo` Ready, and a running podinfo Deployment.

## 2. Read the objects before breaking anything

On a spoke:

```sh
kubectl --context kind-flux-spoke-1 -n apps get ocirepository podinfo -o yaml
kubectl --context kind-flux-spoke-1 -n apps get helmrelease podinfo -o yaml
kubectl --context kind-flux-spoke-1 -n apps get provider,alert
```

Notice:

- the chart URL is `oci://...`, with no GitRepository
- the HelmRelease uses `chartRef`
- the Alert severity is `error`
- `eventMetadata.cluster` is the spoke name

On the hub:

```sh
kubectl --context kind-flux-hub -n hub-system get deploy,svc
kubectl --context kind-flux-hub -n hub-system logs deploy/event-printer
```

The printer should be listening on `/flux-events`. NATS should be Ready, and both workers should log `waiting on flux.events.helm.failed`.

## 3. Watch the hub, then break a spoke

Terminal 1:

```sh
./hack/watch.sh
```

Terminal 2:

```sh
./hack/break.sh flux-spoke-1
```

The broken overlay sets `replicaCount` to `not-a-number`, so Helm fails immediately. Expect the hub printer and the NATS workers to log the error.

On the spoke, confirm the failure yourself:

```sh
flux --context kind-flux-spoke-1 get helmreleases -A
kubectl --context kind-flux-spoke-1 -n apps describe helmrelease podinfo
kubectl --context kind-flux-spoke-1 -n apps get pods
flux --context kind-flux-spoke-1 events --for HelmRelease/podinfo -n apps
```

The hub line should include `cluster=flux-spoke-1`, `HelmRelease/apps/podinfo`, and the Helm error.

## 4. Break the second spoke

Leave the watcher running:

```sh
./hack/break.sh flux-spoke-2
```

The next hub events should carry `cluster=flux-spoke-2`. That is the point of Alert metadata in a hub-and-spoke fleet.

## 5. Restore

```sh
./hack/restore.sh flux-spoke-1
./hack/restore.sh flux-spoke-2
./hack/status.sh
```

Because the Alert severity is `error`, a successful restore does not print a recovery event. Add a second Alert with `eventSeverity: info` if you want recoveries on the hub too.

## 6. Optional experiments

**Chart source failure.** Change the spoke `OCIRepository` tag to a version that does not exist. The hub should receive an `OCIRepository` error, and the HelmRelease should fail because the chart artifact is missing.

**Unsigned webhook.** Port-forward the printer and POST JSON without `X-Signature`. The printer should reject it.

```sh
kubectl --context kind-flux-hub -n hub-system port-forward svc/event-printer 8080:8080
curl -i -X POST http://127.0.0.1:8080/flux-events -d '{"message":"nope"}'
```

**Suspend delivery.**

```sh
kubectl --context kind-flux-spoke-1 -n flux-system patch provider hub-printer \
  --type merge -p '{"spec":{"suspend":true}}'
```

Break the release again. The spoke still fails; the hub stays quiet until you unsuspend.

## 7. NATS workers

After the webhook path works, watch the JetStream workers:

```sh
./hack/watch-nats.sh
./hack/break.sh flux-spoke-1
```

Then pause notify, break the other spoke, and resume notify to see replay. The full lesson is in [NATS POC](09-nats-poc.md).

## 8. Tear down

```sh
./hack/down.sh
```

Only `flux-hub`, `flux-spoke-1`, and `flux-spoke-2` are deleted.

Official docs and videos for the notification-controller are collected in [Further reading](10-further-reading.md).
