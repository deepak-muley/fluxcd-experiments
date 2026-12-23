#!/usr/bin/env bash
# Shared helpers for the Flux hub-and-spoke lab.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LAB_DIR="${ROOT}/.lab"
HUB_CLUSTER="flux-hub"
HUB_CONTEXT="kind-${HUB_CLUSTER}"
# Override with LAB_SPOKES="flux-spoke-1" on machines that cannot fit two spokes.
if [[ -n "${LAB_SPOKES:-}" ]]; then
  # shellcheck disable=SC2206
  SPOKES=(${LAB_SPOKES})
else
  SPOKES=("flux-spoke-1" "flux-spoke-2")
fi
HMAC_FILE="${LAB_DIR}/hmac-token"
NATS_FILE="${LAB_DIR}/nats-password"
PRINTER_NODEPORT="30080"
PRINTER_PATH="/flux-events"
NATS_USER="flux"
NATS_NODEPORT="30222"

need() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "missing required command: $1" >&2
    exit 1
  }
}

spoke_context() {
  echo "kind-$1"
}

ensure_hmac_token() {
  mkdir -p "${LAB_DIR}"
  if [[ ! -f "${HMAC_FILE}" ]]; then
    openssl rand -hex 32 > "${HMAC_FILE}"
    chmod 600 "${HMAC_FILE}"
  fi
}

hmac_token() {
  cat "${HMAC_FILE}"
}

ensure_nats_password() {
  mkdir -p "${LAB_DIR}"
  if [[ ! -f "${NATS_FILE}" ]]; then
    openssl rand -hex 24 > "${NATS_FILE}"
    chmod 600 "${NATS_FILE}"
  fi
}

nats_password() {
  cat "${NATS_FILE}"
}

apply() {
  local context="$1"
  shift
  kubectl --context "${context}" apply --server-side --force-conflicts -f "$@"
}

wait_deploy() {
  local context="$1"
  local namespace="$2"
  local name="$3"
  kubectl --context "${context}" -n "${namespace}" rollout status "deploy/${name}" --timeout=180s
}
