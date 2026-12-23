#!/usr/bin/env bash
# Create the hub-and-spoke kind fleet, hub printer, and NATS JetStream workers.

set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

need kind
need kubectl
need flux
need docker
need openssl

ensure_hmac_token
ensure_nats_password
TOKEN="$(hmac_token)"
NATS_PASSWORD="$(nats_password)"

create_cluster() {
  local name="$1"
  local config="$2"
  if kind get clusters | grep -qx "${name}"; then
    echo "cluster ${name} already exists"
    return
  fi
  echo "creating cluster ${name}"
  kind create cluster --name "${name}" --config "${config}"
}

echo "==> creating dedicated lab clusters (existing kind clusters are left alone)"
create_cluster "${HUB_CLUSTER}" "${ROOT}/hack/kind/hub.yaml"
for spoke in "${SPOKES[@]}"; do
  create_cluster "${spoke}" "${ROOT}/hack/kind/spoke.yaml"
done

echo "==> installing Flux (includes notification-controller)"
flux install --context "${HUB_CONTEXT}"
for spoke in "${SPOKES[@]}"; do
  flux install --context "$(spoke_context "${spoke}")"
done

echo "==> deploying hub event printer"
apply "${HUB_CONTEXT}" "${ROOT}/clusters/hub/namespace.yaml"
kubectl --context "${HUB_CONTEXT}" -n hub-system create secret generic hub-webhook \
  --from-literal=token="${TOKEN}" \
  --dry-run=client -o yaml | kubectl --context "${HUB_CONTEXT}" apply -f -
kubectl --context "${HUB_CONTEXT}" -n hub-system create configmap event-printer \
  --from-file=server.py="${ROOT}/printer/server.py" \
  --dry-run=client -o yaml | kubectl --context "${HUB_CONTEXT}" apply -f -
apply "${HUB_CONTEXT}" "${ROOT}/clusters/hub/event-printer.yaml"
wait_deploy "${HUB_CONTEXT}" hub-system event-printer

echo "==> deploying hub NATS JetStream and independent workers"
kubectl --context "${HUB_CONTEXT}" -n hub-system create secret generic nats-auth \
  --from-literal=username="${NATS_USER}" \
  --from-literal=password="${NATS_PASSWORD}" \
  --dry-run=client -o yaml | kubectl --context "${HUB_CONTEXT}" apply -f -
apply "${HUB_CONTEXT}" "${ROOT}/clusters/hub/nats.yaml"
wait_deploy "${HUB_CONTEXT}" hub-system nats
kubectl --context "${HUB_CONTEXT}" -n hub-system create configmap flux-workers \
  --from-file=worker.py="${ROOT}/workers/worker.py" \
  --dry-run=client -o yaml | kubectl --context "${HUB_CONTEXT}" apply -f -
apply "${HUB_CONTEXT}" "${ROOT}/clusters/hub/workers.yaml"
wait_deploy "${HUB_CONTEXT}" hub-system status-worker
wait_deploy "${HUB_CONTEXT}" hub-system notify-worker
kubectl --context "${HUB_CONTEXT}" -n hub-system wait --for=condition=Ready pod -l 'role in (status,notify)' --timeout=180s

echo "==> deploying gitless HelmReleases and notification wiring on spokes"
for spoke in "${SPOKES[@]}"; do
  context="$(spoke_context "${spoke}")"
  apply "${context}" "${ROOT}/clusters/spoke/namespace.yaml"
  kubectl --context "${context}" -n apps create secret generic hub-webhook \
    --from-literal=token="${TOKEN}" \
    --dry-run=client -o yaml | kubectl --context "${context}" apply -f -
  kubectl --context "${context}" -n apps create secret generic nats-creds \
    --from-literal=username="${NATS_USER}" \
    --from-literal=password="${NATS_PASSWORD}" \
    --dry-run=client -o yaml | kubectl --context "${context}" apply -f -
  apply "${context}" "${ROOT}/clusters/spoke/source.yaml"
  apply "${context}" "${ROOT}/clusters/spoke/helmrelease-healthy.yaml"
  apply "${context}" "${ROOT}/clusters/spoke/provider.yaml"
  apply "${context}" "${ROOT}/clusters/spoke/provider-nats.yaml"
  sed "s/CLUSTER_NAME/${spoke}/g" "${ROOT}/clusters/spoke/alert.yaml" \
    | kubectl --context "${context}" apply --server-side -f -
  sed "s/CLUSTER_NAME/${spoke}/g" "${ROOT}/clusters/spoke/alert-nats.yaml" \
    | kubectl --context "${context}" apply --server-side -f -
done

echo "==> waiting for HelmReleases to become Ready"
for spoke in "${SPOKES[@]}"; do
  kubectl --context "$(spoke_context "${spoke}")" -n apps wait \
    --for=condition=Ready helmrelease/podinfo --timeout=180s
done

cat <<EOF

Lab is up.

Watch hub webhook printer:
  ./hack/watch.sh

Watch NATS workers:
  ./hack/watch-nats.sh

Break spoke-1:
  ./hack/break.sh flux-spoke-1

Pause notify worker, break again, then resume to see JetStream replay:
  ./hack/pause-workers.sh notify
  ./hack/break.sh flux-spoke-1
  ./hack/resume-workers.sh notify

Restore spoke-1:
  ./hack/restore.sh flux-spoke-1

Status:
  ./hack/status.sh

EOF
