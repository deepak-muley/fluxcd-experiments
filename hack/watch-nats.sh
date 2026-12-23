#!/usr/bin/env bash
# Stream hub NATS worker logs. Status and notify workers are independent consumers.

set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

need kubectl

kubectl --context "${HUB_CONTEXT}" -n hub-system logs -f \
  -l 'role in (status,notify)' --prefix --max-log-requests=4
