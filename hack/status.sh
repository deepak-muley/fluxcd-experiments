#!/usr/bin/env bash
# Show Flux and HelmRelease status across the lab fleet.

set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

need flux
need kubectl

echo "==> hub printer, NATS, and workers"
kubectl --context "${HUB_CONTEXT}" -n hub-system get deploy,svc,pods

for spoke in "${SPOKES[@]}"; do
  context="$(spoke_context "${spoke}")"
  echo
  echo "==> ${spoke}"
  flux --context "${context}" get sources oci -A
  flux --context "${context}" get helmreleases -A
  flux --context "${context}" get alerts -A
  kubectl --context "${context}" -n apps get providers
done
