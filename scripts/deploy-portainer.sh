#!/usr/bin/env bash
# deploy-portainer.sh TAG - deploy deploy/compose.yaml as the Portainer stack
# "webapp" with image tag TAG, verify it, and roll back to the previous tag
# if the new one does not become healthy.
set -euo pipefail
TAG="${1:?usage: deploy-portainer.sh TAG}"
[[ "$TAG" =~ ^[0-9a-f]{8}$ ]] || { echo "refusing tag: $TAG" >&2; exit 2; }
: "${PORTAINER_URL:?PORTAINER_URL is not set}"
: "${PORTAINER_TOKEN:?PORTAINER_TOKEN is not set}"

STACK=webapp
ENV_NAME=local
APP=http://192.168.189.125:8090
CA=/srv/ci/portainer.crt

api() { # api METHOD PATH [JSON-BODY]
  local args=(-fsS --cacert "$CA" -X "$1" -H "X-API-Key: $PORTAINER_TOKEN"
              -H "Content-Type: application/json")
  if [ $# -ge 3 ]; then args+=(--data "$3"); fi
  curl "${args[@]}" "$PORTAINER_URL/api$2"
}

payload() { # payload TAG - body for an update: compose file + TAG, pull fresh image
  jq -n --rawfile file deploy/compose.yaml --arg tag "$1" \
    '{stackFileContent: $file, env: [{name: "TAG", value: $tag}],
      prune: true, pullImage: true}'
}

healthy() { # healthy TAG - the app answers and reports this version
  local _
  for _ in $(seq 20); do
    if curl -fsS "$APP/healthz" >/dev/null 2>&1 \
      && curl -fsS "$APP/" 2>/dev/null | grep -q "version: $1"; then
      return 0
    fi
    sleep 3
  done
  return 1
}

# GitHub and GitLab runners share this machine: one deploy at a time.
exec 9>/srv/ci/portainer.lock
flock -w 300 9

EID=$(api GET /endpoints | jq -r --arg n "$ENV_NAME" '.[] | select(.Name == $n) | .Id')
[ -n "$EID" ] || { echo "no Portainer environment named $ENV_NAME" >&2; exit 1; }
SID=$(api GET /stacks | jq -r --arg n "$STACK" '.[] | select(.Name == $n) | .Id')

if [ -z "$SID" ]; then
  echo "first deploy: creating stack $STACK with $TAG"
  api POST "/stacks/create/standalone/string?endpointId=$EID" \
    "$(payload "$TAG" | jq --arg n "$STACK" '{name: $n, stackFileContent, env}')" >/dev/null
  healthy "$TAG" || { echo "ERROR: first deploy of $TAG is not healthy" >&2; exit 1; }
  echo "Deployed $TAG"
  exit 0
fi

PREV=$(api GET "/stacks/$SID" | jq -r '.Env[]? | select(.name == "TAG") | .value')
if [ "$PREV" = "$TAG" ] && healthy "$TAG"; then
  echo "$TAG is already running - nothing to do"
  exit 0
fi

echo "updating $STACK: $PREV -> $TAG"
if api PUT "/stacks/$SID?endpointId=$EID" "$(payload "$TAG")" >/dev/null && healthy "$TAG"; then
  echo "Deployed $TAG"
  exit 0
fi

echo "ERROR: $TAG did not become healthy - rolling back to $PREV" >&2
api PUT "/stacks/$SID?endpointId=$EID" "$(payload "$PREV")" >/dev/null
if healthy "$PREV"; then echo "Rolled back to $PREV" >&2; else echo "ROLLBACK FAILED" >&2; fi
exit 1
