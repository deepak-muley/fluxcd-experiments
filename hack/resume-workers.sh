#!/usr/bin/env bash
# Scale a worker group back to one replica so it can catch up from JetStream.
# Usage: ./hack/resume-workers.sh notify|status|all

set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

target="${1:-notify}"
need kubectl

scale() {
  kubectl --context "${HUB_CONTEXT}" -n hub-system scale "deploy/$1" --replicas=1
  kubectl --context "${HUB_CONTEXT}" -n hub-system rollout status "deploy/$1" --timeout=180s
  kubectl --context "${HUB_CONTEXT}" -n hub-system wait --for=condition=Ready "pod" -l "app=$1" --timeout=180s
}

case "${target}" in
  notify) scale notify-worker ;;
  status) scale status-worker ;;
  all)
    scale notify-worker
    scale status-worker
    ;;
  *)
    echo "usage: $0 notify|status|all" >&2
    exit 1
    ;;
esac

echo "resumed ${target} worker(s)"
