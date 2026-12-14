#!/usr/bin/env bash
# Prepares a fresh cluster (kind or EKS) for Runway: loads the Sealed Secrets key,
# installs ArgoCD, sets how often it checks Git, and hands over to GitOps.
# Usage: ./scripts/bootstrap-cluster.sh kind|eks
set -euo pipefail

TARGET="${1:-}"
[[ "$TARGET" == "kind" || "$TARGET" == "eks" ]] || { echo "Usage: $0 kind|eks"; exit 1; }

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KEY_DIR="${RUNWAY_KEY_DIR:-$HOME/.runway-keys}"
ARGOCD_VERSION="v3.6.6"

echo "==> Target cluster: $(kubectl config current-context)"
read -r -p "Continue with this cluster? [y/N] " answer
[[ "$answer" == "y" ]] || { echo "Stopped."; exit 1; }

echo "==> 1/5 Loading the Sealed Secrets key"
kubectl -n kube-system create secret tls runway-sealed-secrets-key \
  --cert="$KEY_DIR/sealed-secrets.crt" --key="$KEY_DIR/sealed-secrets.key" \
  --dry-run=client -o yaml | kubectl apply -f -
kubectl -n kube-system label secret runway-sealed-secrets-key \
  sealedsecrets.bitnami.com/sealed-secrets-key=active --overwrite

echo "==> 2/5 Installing ArgoCD $ARGOCD_VERSION"
kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -n argocd --server-side --force-conflicts \
  -f "https://raw.githubusercontent.com/argoproj/argo-cd/${ARGOCD_VERSION}/manifests/install.yaml"
kubectl -n argocd wait --for=condition=Available deployment --all --timeout=900s

echo "==> 3/5 Checking Git every 60 seconds"
kubectl -n argocd patch configmap argocd-cm --type merge \
  -p '{"data":{"timeout.reconciliation":"60s"}}'
kubectl -n argocd rollout restart statefulset argocd-application-controller

if [[ "$TARGET" == "kind" ]]; then
  echo "==> 4/5 Giving kind access to ECR"
  "$ROOT/scripts/kind-ecr-login.sh"
else
  echo "==> 4/5 EKS nodes pull from ECR with their IAM role, nothing to do"
fi

echo "==> 5/5 Handing over to GitOps"
kubectl apply -f "$ROOT/gitops/argocd/root.yaml"

cat <<EOF

Done. ArgoCD now builds the rest from Git (about 10 to 15 minutes on a new cluster).
Watch it:  kubectl -n argocd get applications
EOF
