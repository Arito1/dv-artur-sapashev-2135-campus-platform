#!/usr/bin/env bash
# Apply manifests. Runs ON THE K3S SERVER: at first boot (platform) and from CI/CD
# through the SSM document <prefix>-deploy. Rollback = deploy an older tag.
set -euo pipefail

usage() { echo "usage: $0 platform | $0 staging|prod IMAGE_TAG" >&2; exit 2; }
P=dv-artur-sapashev-2135
cd "$(dirname "$0")/.."
# shellcheck disable=SC1091
source /etc/campus.env
export AWS_REGION UPLOADS_BUCKET KUBECONFIG=/etc/rancher/k3s/k3s.yaml
kubectl() { k3s kubectl "$@"; }

# Only these variables are replaced; every other $ in the manifests stays as it is.
render() { kubectl kustomize "$1" | envsubst '$IMAGE $APP_VERSION $AWS_REGION $UPLOADS_BUCKET'; }

exec 9> /run/campus-deploy.lock
flock -w 600 9 # one deploy at a time

case "${1:-}" in
  platform)
    [ $# -eq 1 ] || usage
    render k8s/platform | kubectl apply -f -
    echo "waiting for External Secrets Operator"
    for _ in $(seq 60); do kubectl get crd externalsecrets.external-secrets.io > /dev/null 2>&1 && break; sleep 5; done
    kubectl wait --for=condition=Established crd/externalsecrets.external-secrets.io crd/clustersecretstores.external-secrets.io --timeout=120s
    for _ in $(seq 60); do kubectl -n "$P-ops" get deploy "$P-eso-webhook" > /dev/null 2>&1 && break; sleep 5; done
    kubectl -n "$P-ops" rollout status "deploy/$P-eso-webhook" --timeout=300s
    kubectl -n "$P-ops" rollout status "deploy/$P-eso" --timeout=300s
    # the webhook needs a few seconds to get its certificate
    for attempt in $(seq 12); do
      render k8s/observability | kubectl apply -f - && break
      [ "$attempt" -lt 12 ] || exit 1
      sleep 10
    done
    ;;
  staging | prod)
    [ $# -eq 2 ] || usage
    export IMAGE="$ECR_REPO:$2" APP_VERSION="$2"
    render "k8s/app/overlays/$1" | kubectl apply -f -
    if ! kubectl -n "$P-$1" rollout status "deployment/$P-app" --timeout=240s; then
      kubectl -n "$P-$1" get pods -o wide
      kubectl -n "$P-$1" get events --sort-by=.lastTimestamp | tail -n 15
      echo "deploy FAILED, going back to the previous version" >&2
      kubectl -n "$P-$1" rollout undo "deployment/$P-app" || true
      exit 1
    fi
    echo "deployed $2 to $1"
    ;;
  *) usage ;;
esac
