#!/usr/bin/env bash
# Scale a worker group to zero. JetStream keeps unread messages for its durable consumer.
# Usage: ./hack/pause-workers.sh notify|status|all

set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

target="${1:-notify}"
need kubectl

scale() {
  kubectl --context "${HUB_CONTEXT}" -n hub-system scale "deploy/$1" --replicas=0
  if kubectl --context "${HUB_CONTEXT}" -n hub-system get pod -l "app=$1" -o name | grep -q .; then
    kubectl --context "${HUB_CONTEXT}" -n hub-system wait --for=delete pod -l "app=$1" --timeout=60s
  fi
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

echo "paused ${target} worker(s); JetStream will retain unacked messages"
