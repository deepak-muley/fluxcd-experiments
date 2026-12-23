#!/usr/bin/env bash
# Restore the healthy HelmRelease on one spoke.

set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

spoke="${1:-flux-spoke-1}"
context="$(spoke_context "${spoke}")"

need kubectl

echo "restoring HelmRelease/podinfo on ${spoke}"
apply "${context}" "${ROOT}/clusters/spoke/helmrelease-healthy.yaml"
kubectl --context "${context}" -n apps wait \
  --for=condition=Ready helmrelease/podinfo --timeout=180s
echo "HelmRelease/podinfo is Ready on ${spoke}"
