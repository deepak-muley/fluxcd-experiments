# Gitless Helm GitOps

Gitless GitOps means Flux reconciles desired state from an artifact store such as an OCI registry, without a `GitRepository`.

This first lab is gitless for the Helm chart:

```text
GHCR  oci://ghcr.io/stefanprodan/charts/podinfo:7.1.0
        |
        v
OCIRepository/apps/podinfo
        |
        v
HelmRelease/apps/podinfo
        |
        v
Deployment/apps/podinfo
```

There is no GitRepository in the spoke manifests.

## OCIRepository

```yaml
apiVersion: source.toolkit.fluxcd.io/v1
kind: OCIRepository
metadata:
  name: podinfo
  namespace: apps
spec:
  interval: 1m
  url: oci://ghcr.io/stefanprodan/charts/podinfo
  layerSelector:
    mediaType: application/vnd.cncf.helm.chart.content.v1.tar+gzip
    operation: copy
  ref:
    tag: "7.1.0"
```

- `url` must start with `oci://`
- `layerSelector` selects the Helm chart layer
- `ref.tag` pins a chart version for the lab

`source-controller` pulls the chart on the interval and stores it as an artifact. If the pull fails, the `OCIRepository` becomes Not Ready. That is why the Alert watches the source as well as the HelmRelease: a chart fetch failure never becomes a Helm install event.

## HelmRelease

```yaml
apiVersion: helm.toolkit.fluxcd.io/v2
kind: HelmRelease
metadata:
  name: podinfo
  namespace: apps
spec:
  interval: 1m
  timeout: 90s
  chartRef:
    kind: OCIRepository
    name: podinfo
  values:
    replicaCount: 1
```

`chartRef` points at the existing `OCIRepository`. Flux recommended practice is this split, rather than hiding chart fetch inside `HelmRelease.spec.chart`. The source stays visible, alertable, and reusable.

The lab sets a short `timeout` so a failed install shows up quickly. Production timeouts should match how long the app actually needs to become Ready.

## How the lab breaks a release

`clusters/spoke/helmrelease-broken.yaml` keeps the same chart and sets an invalid value:

```yaml
replicaCount: "not-a-number"
```

Helm cannot patch the Deployment, the upgrade fails immediately, and `helm-controller` emits an error event. That failure is the notification you want on the hub.

## Next gitless step

The chart is gitless. The `HelmRelease` YAML is still applied by `hack/up.sh`.

The next lesson is to package spoke manifests with `flux push artifact`, store them in a registry, and reconcile them with:

```yaml
apiVersion: source.toolkit.fluxcd.io/v1
kind: OCIRepository
metadata:
  name: fleet
  namespace: flux-system
spec:
  url: oci://registry.example/fleet/spoke
  ref:
    tag: latest
---
apiVersion: kustomize.toolkit.fluxcd.io/v1
kind: Kustomization
metadata:
  name: fleet
  namespace: flux-system
spec:
  sourceRef:
    kind: OCIRepository
    name: fleet
  path: ./
  prune: true
```

After that, a HelmRelease failure still notifies the hub the same way. The difference is that the HelmRelease itself arrived from OCI.

## Useful commands

```sh
flux get sources oci -A
flux get helmreleases -A
kubectl -n apps describe ocirepository podinfo
kubectl -n apps describe helmrelease podinfo
flux events --for HelmRelease/podinfo -n apps
```

## Further reading

- [OCI cheatsheet](https://fluxcd.io/flux/cheatsheets/oci-artifacts/)
- [OCI Repositories](https://fluxcd.io/flux/components/source/ocirepositories/)
- [Helm Releases](https://fluxcd.io/flux/components/helm/helmreleases/)
- [Flux - The GitLess GitOps Edition](https://www.youtube.com/watch?v=TFv15d0iy8M)
- [Flux Beyond Git: Harnessing the Power of OCI](https://www.youtube.com/watch?v=gKR95Kmc5ac)

More links are in [Further reading](10-further-reading.md).
