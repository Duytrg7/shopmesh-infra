#!/usr/bin/env bash
# Bootstrap everything a NEW cluster needs that is NOT in Git (Day 27, from the Day 24 EKS run).
# After this, ArgoCD pulls the rest (apps, data, mesh, observability) from shopmesh-gitops.
#
# Usage:  ./cluster-bootstrap/bootstrap.sh <target-context> [source-context]
#   target-context  kubectl context of the new cluster (e.g. eks)
#   source-context  cluster to copy the Postgres Secret/ConfigMap from (default: shopmesh = minikube)
# Safe to run twice: every step is "create or update".
set -euo pipefail

TARGET="${1:?usage: bootstrap.sh <target-context> [source-context]}"
SOURCE="${2:-shopmesh}"
HERE="$(cd "$(dirname "$0")" && pwd)"                   # .../shopmesh-infra/cluster-bootstrap
GITOPS="${GITOPS_DIR:-$HOME/projects/shopmesh-gitops}"
ARGOCD_VERSION="v3.6.3"                                   # same version as minikube
NAMESPACES=(shopmesh-dev shopmesh-staging shopmesh-prod)
k() { kubectl --context "$TARGET" "$@"; }                 # every command goes to the TARGET cluster only
step() { echo; echo "=== $* ==="; }

step "0. Checks"
for tool in kubectl istioctl python3; do command -v "$tool" >/dev/null || { echo "missing: $tool"; exit 1; }; done
k get nodes -o wide
[ -f "$GITOPS/argocd/root.yaml" ] || { echo "root.yaml not found in $GITOPS"; exit 1; }

step "1. Default StorageClass gp3 (EKS only: EKS ships no default class)"
if k get nodes -o jsonpath='{.items[0].spec.providerID}' | grep -q '^aws://'; then
  k apply -f "$HERE/storageclass-gp3.yaml"
else
  echo "not an AWS node -> skip (minikube already has a default class)"
fi

step "2. Namespaces + istio-injection label on dev (label BEFORE any Pod exists)"
for ns in "${NAMESPACES[@]}"; do
  # create only if missing: shopmesh-dev is owned by ArgoCD (mesh/dev/namespace.yaml) – do not fight the owner
  k get namespace "$ns" >/dev/null 2>&1 || k create namespace "$ns"
done
k label namespace shopmesh-dev istio-injection=enabled --overwrite

step "3. Postgres Secret + init ConfigMap copied from '$SOURCE' (values never printed)"
for ns in "${NAMESPACES[@]}"; do
  for obj in secret/postgres-secret configmap/postgres-init; do
    kubectl --context "$SOURCE" -n "$ns" get "$obj" -o json \
      | python3 -c 'import json,sys; o=json.load(sys.stdin); m=o["metadata"]; o["metadata"]={"name":m["name"],"namespace":m["namespace"]}; print(json.dumps(o))' \
      | k apply -f -
  done
done

step "4. ArgoCD $ARGOCD_VERSION (server-side: CRDs too big for client-side apply)"
k create namespace argocd --dry-run=client -o yaml | k apply -f -
k apply -n argocd --server-side --force-conflicts \
  -f "https://raw.githubusercontent.com/argoproj/argo-cd/${ARGOCD_VERSION}/manifests/install.yaml" >/dev/null
k -n argocd rollout status deploy/argocd-server --timeout=5m

step "5. Istio (minimal + ingress gateway + tracing -> Jaeger) from istio.yaml"
istioctl install --context "$TARGET" -f "$HERE/istio.yaml" -y
k -n istio-system rollout status deploy/istiod --timeout=5m

step "6. Connect the cluster to Git: root app-of-apps"
k apply -f "$GITOPS/argocd/root.yaml"

step "Done. ArgoCD now syncs everything else from Git (give it 3-5 minutes):"
echo "  kubectl --context $TARGET -n argocd get applications"
echo "  kubectl --context $TARGET get pods -A"
