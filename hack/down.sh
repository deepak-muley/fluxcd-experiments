#!/usr/bin/env bash
# Delete only the lab clusters created by this repo.

set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

need kind

for cluster in "${HUB_CLUSTER}" flux-spoke-1 flux-spoke-2; do
  if kind get clusters | grep -qx "${cluster}"; then
    echo "deleting cluster ${cluster}"
    kind delete cluster --name "${cluster}"
  else
    echo "cluster ${cluster} is already gone"
  fi
done
