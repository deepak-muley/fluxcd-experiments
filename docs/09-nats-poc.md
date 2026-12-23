# NATS POC

This lesson adds the scalable path next to the lab printer.

Spokes still decide locally that a HelmRelease failed. Instead of only POSTing to the hub web server, they also publish the same Flux event to NATS. Hub workers read from JetStream. The workers never accept spoke connections.

## What gets deployed

| Piece | Where | Job |
| --- | --- | --- |
| NATS + JetStream | hub `hub-system/nats`, NodePort `30222` | store events |
| status worker | hub `status-worker` | keep current failures |
| notify worker | hub `notify-worker` | print events, stand-in for Slack |
| `Provider/hub-nats` | spoke `apps` | publish to `flux.events.helm.failed` |
| `Alert/helmrelease-failures-nats` | spoke `apps` | error events only |

Code:

- `workers/worker.py`
- `clusters/hub/nats.yaml`
- `clusters/hub/workers.yaml`
- `clusters/spoke/provider-nats.yaml`
- `clusters/spoke/alert-nats.yaml`

`./hack/up.sh` deploys this together with the original printer.

## Why two workers

They are separate durable consumers on the same subject:

- `status-workers`
- `notify-workers`

JetStream delivers each message to both groups. Scaling or pausing notify does not stop status. That is independent worker scaling.

## Happy path

```sh
./hack/up.sh
./hack/watch-nats.sh
```

In another terminal:

```sh
./hack/break.sh flux-spoke-1
```

The broken overlay sets `replicaCount: not-a-number`, so Helm fails immediately. Both workers should log `cluster=flux-spoke-1` and `UpgradeFailed`. After the failed upgrade, the HelmRelease may show `Ready=False` with reason `RollbackSucceeded` because Helm rolled back to the last good revision while the spec is still invalid. The event reason on the workers is still `UpgradeFailed`.

Restore with:

```sh
./hack/restore.sh flux-spoke-1
```

## Replay after a worker is down

This is the downtime lesson.

```sh
./hack/pause-workers.sh notify
./hack/break.sh flux-spoke-2
```

`pause-workers.sh` scales notify to zero and waits until the Pod is gone. Notify is down. Status should still print the spoke-2 failure. JetStream keeps the message for the notify durable consumer.

To prove the later notify log is replay and not a new Flux publish, suspend the spoke NATS Provider after status has the event:

```sh
kubectl --context kind-flux-spoke-2 -n apps patch provider hub-nats \
  --type merge -p '{"spec":{"suspend":true}}'
./hack/resume-workers.sh notify
```

Notify should print the missed spoke-2 event after it comes back. That is replay. Flux does not resend the webhook; JetStream retained the published event. Unsuspend the Provider afterwards:

```sh
kubectl --context kind-flux-spoke-2 -n apps patch provider hub-nats \
  --type merge -p '{"spec":{"suspend":false}}'
```

If NATS itself is down when the spoke publishes, Flux retries only until `Provider.spec.timeout`. After that, the event is not replayed unless helm-controller emits a new failure later.

## What this POC does not do

- NATS clustering / HA
- persistent volume for JetStream (`emptyDir` is lab-only)
- JWT auth (lab uses username/password)
- real Slack or Alertmanager
- dedupe across repeated reconcile failures

Those belong in the ideal design in [Ideal scalable architecture](08-ideal-architecture.md).

## Useful commands

```sh
./hack/status.sh
kubectl --context kind-flux-hub -n hub-system logs deploy/status-worker
kubectl --context kind-flux-hub -n hub-system logs deploy/notify-worker
kubectl --context kind-flux-spoke-1 -n apps get provider,alert
```

## Further reading

- Flux [`nats` Provider](https://fluxcd.io/flux/components/notification/providers/)
- [JetStream concepts](https://docs.nats.io/concepts/jetstream)
- [Durable consumer tutorial](https://docs.nats.io/tutorials/stream-consumer)

The wider notification reading list is in [Further reading](10-further-reading.md).
