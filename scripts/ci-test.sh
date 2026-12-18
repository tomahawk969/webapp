#!/usr/bin/env bash
# ci-test.sh - lint, unit tests and secret scan in throw-away containers.
# The source is mounted read-only, so no root-owned files are left in the workspace.
set -euo pipefail

docker run --rm -v "$PWD":/mnt:ro koalaman/shellcheck:v0.10.0 scripts/*.sh

docker run --rm -e PYTHONDONTWRITEBYTECODE=1 -v "$PWD":/src:ro -w /src python:3.12-slim \
  sh -c "pip install -q --root-user-action=ignore ruff==0.6.9 pytest==8.3.3 \
    && ruff check --no-cache . && pytest -q -p no:cacheprovider"

docker run --rm -v "$PWD":/repo:ro zricethezav/gitleaks:v8.18.4 \
  detect --source=/repo --no-git --redact
