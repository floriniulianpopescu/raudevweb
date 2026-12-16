#!/usr/bin/env bash
# Deploy the backend by hand from this machine (GitHub Actions does the same on push:
# .github/workflows/backend.yml). Builds the image here, then streams a bundle to the VPS's
# remote-deploy.sh, which loads it, restarts and checks health (with rollback). Also installs/updates
# remote-deploy.sh itself, which CI can't do (its key may only run that script).
# Usage: deploy/deploy.sh
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(dirname "$here")"
host="${DEPLOY_HOST:-myserver}"

echo "→ Building image"
docker build --build-arg GIT_SHA="$(git -C "$repo" rev-parse --short HEAD)" -t raudev-api:latest "$repo"

echo "→ Updating remote-deploy.sh on $host"
ssh "$host" 'mkdir -p ~/raudev'
scp -q "$here/remote-deploy.sh" "$host:raudev/remote-deploy.sh"
ssh "$host" 'chmod 755 ~/raudev/remote-deploy.sh'

echo "→ Deploying"
"$here/bundle.sh" | ssh "$host" '~/raudev/remote-deploy.sh'
