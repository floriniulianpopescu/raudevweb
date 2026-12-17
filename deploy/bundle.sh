#!/usr/bin/env bash
# Writes this app's deploy bundle to stdout, for ~/carpathum/bin/deploy on the VPS. The same file in every
# app's deploy/ folder: it reads deploy/app.env and needs IMAGE:latest built locally.
#   app.env (+ VERSION)   image.tar.gz   compose.yaml (from compose.prod.yaml)   files/ (if deploy/files exists)
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
image="$(sed -n 's/^IMAGE=//p' "$here/app.env")"
[ -n "$image" ] || { echo "bundle.sh: no IMAGE in $here/app.env" >&2; exit 1; }
version="${GITHUB_SHA:-$(git -C "$here" rev-parse --verify -q HEAD 2>/dev/null || true)}"
version="${version:-unknown}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
{ cat "$here/app.env"; echo "VERSION=${version:0:7}"; } > "$tmp/app.env"
docker save "$image:latest" | gzip -1 > "$tmp/image.tar.gz"
cp "$here/compose.prod.yaml" "$tmp/compose.yaml"
parts=(app.env image.tar.gz compose.yaml)
# -L: files/ may hold symlinks to folders kept elsewhere in the repo (they are copied as real files).
if [ -d "$here/files" ]; then cp -RL "$here/files" "$tmp/files" && parts+=(files); fi
tar -c -C "$tmp" "${parts[@]}"
