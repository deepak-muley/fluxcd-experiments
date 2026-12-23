#!/usr/bin/env bash
# Force a HelmRelease install/upgrade failure on one spoke.

set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

spoke="${1:-flux-spoke-1}"
context="$(spoke_context "${spoke}")"

need kubectl

echo "breaking HelmRelease/podinfo on ${spoke}"
apply "${context}" "${ROOT}/clusters/spoke/helmrelease-broken.yaml"
echo "watch the hub printer and NATS workers; the invalid replicaCount fails immediately"
echo "  ./hack/watch.sh"
echo "  ./hack/watch-nats.sh"
