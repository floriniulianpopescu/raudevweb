#!/usr/bin/env bash
# Writes the deploy bundle for remote-deploy.sh to stdout (needs raudev-api:latest built locally).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
docker save raudev-api:latest | gzip -1 > "$tmp/image.tar.gz"
cp "$here/compose.prod.yaml" "$tmp/compose.yaml"
tar -c -C "$tmp" image.tar.gz compose.yaml
