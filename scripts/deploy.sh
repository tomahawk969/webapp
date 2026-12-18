#!/usr/bin/env bash
# deploy.sh IMAGE:TAG - roll out, verify, roll back automatically on failure.
set -euo pipefail
IMAGE="${1:?usage: deploy.sh REGISTRY/NAME:TAG}"
NS=cicd
DEPLOY=webapp
HOST=app.lab.la

# accept only an 8-character commit SHA as the tag
[[ "$IMAGE" =~ ^[a-z0-9.:/_-]+:[0-9a-f]{8}$ ]] || { echo "refusing tag: $IMAGE" >&2; exit 2; }

kubectl -n "$NS" set image "deploy/$DEPLOY" "$DEPLOY=$IMAGE"

if ! kubectl -n "$NS" rollout status "deploy/$DEPLOY" --timeout=120s \
  || ! curl -fsS --retry 5 --retry-delay 2 -H "Host: $HOST" http://127.0.0.1/healthz >/dev/null
then
  echo "ERROR: $IMAGE did not become healthy - rolling back" >&2
  kubectl -n "$NS" rollout undo "deploy/$DEPLOY"
  kubectl -n "$NS" rollout status "deploy/$DEPLOY" --timeout=120s
  exit 1
fi
echo "Deployed $IMAGE"
