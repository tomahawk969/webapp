#!/usr/bin/env bash
# ci-build.sh IMAGE TAG - build, scan and push one image.
set -euo pipefail
IMAGE="${1:?usage: ci-build.sh IMAGE TAG}"
TAG="${2:?usage: ci-build.sh IMAGE TAG}"
REGISTRY="${IMAGE%%/*}"

docker build --pull --build-arg APP_VERSION="$TAG" -t "$IMAGE:$TAG" .

# fail on a CRITICAL vulnerability that already has a fix
docker save "$IMAGE:$TAG" -o image.tar
docker run --rm -v "$PWD/image.tar":/image.tar:ro -v trivy-cache:/root/.cache/ \
  aquasec/trivy:0.54.1 image --input /image.tar \
  --severity CRITICAL --ignore-unfixed --exit-code 1
rm -f image.tar

if [ -n "${REGISTRY_PASSWORD:-}" ]; then
  echo "$REGISTRY_PASSWORD" | docker login "$REGISTRY" -u "$REGISTRY_USER" --password-stdin
fi
docker push "$IMAGE:$TAG"
docker logout "$REGISTRY" >/dev/null 2>&1 || true
