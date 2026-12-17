#!/usr/bin/env bash
# Deploy the backend by hand from this machine (GitHub Actions does the same on push:
# .github/workflows/backend.yml). Builds the image here and streams the bundle to the VPS's shared deploy
# script (~/carpathum/bin/deploy, from the carpathum repo): load, restart, health check, rollback of image
# and compose.yaml.
# Usage: deploy/deploy.sh
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(dirname "$here")"
host="${DEPLOY_HOST:-myserver}"
app="$(sed -n 's/^APP=//p' "$here/app.env")"

echo "→ Building image"
docker build --build-arg GIT_SHA="$(git -C "$repo" rev-parse --short HEAD)" -t raudev-api:latest "$repo"

echo "→ Deploying $app"
# shellcheck disable=SC2088,SC2029 # the command line runs, and "~" expands, on the VPS
"$here/bundle.sh" | ssh "$host" "~/carpathum/bin/deploy $app"
