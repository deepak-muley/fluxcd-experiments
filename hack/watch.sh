#!/usr/bin/env bash
# Stream hub printer logs. Leave this running, then break a spoke in another terminal.

set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

need kubectl

kubectl --context "${HUB_CONTEXT}" -n hub-system logs -f deploy/event-printer
