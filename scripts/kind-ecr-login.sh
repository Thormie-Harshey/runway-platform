#!/usr/bin/env bash
# Gives a local kind cluster pull access to Amazon ECR.
# ECR login tokens expire after 12 hours; re-run when image pulls start failing.
set -euo pipefail

REGION="eu-central-1"
REGISTRY="$(aws sts get-caller-identity --query Account --output text).dkr.ecr.${REGION}.amazonaws.com"
TOKEN="$(aws ecr get-login-password --region "$REGION")"

for ns in dev production; do
  kubectl create namespace "$ns" --dry-run=client -o yaml | kubectl apply -f -
  kubectl -n "$ns" create secret docker-registry ecr-pull \
    --docker-server="$REGISTRY" --docker-username=AWS --docker-password="$TOKEN" \
    --dry-run=client -o yaml | kubectl apply -f -
  until kubectl -n "$ns" get serviceaccount default >/dev/null 2>&1; do sleep 1; done
  kubectl -n "$ns" patch serviceaccount default \
    -p '{"imagePullSecrets":[{"name":"ecr-pull"}]}'
done
