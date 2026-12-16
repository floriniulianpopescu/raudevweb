#!/usr/bin/env bash
# Runs ON THE VPS (~/raudev/remote-deploy.sh). Reads a deploy bundle (tar) from stdin:
#   image.tar.gz   the API image, tagged raudev-api:latest
#   compose.yaml   deploy/compose.prod.yaml
# Loads it, restarts, and checks /health. If the new version isn't healthy within 60 s, the previous
# image is put back. Used by deploy.sh (by hand) and by GitHub Actions, whose SSH key may run only this
# script (forced command in ~/.ssh/authorized_keys), so CI can't run anything else here.
set -euo pipefail
cd "$HOME/raudev"
[ -f .env ] || { echo "~/raudev/.env is missing (app variables + DB_PASSWORD)"; exit 1; }
exec 9>.deploy.lock
flock -w 600 9 || { echo "another deploy is running"; exit 1; }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
tar -x -C "$work" -f -
[ -f "$work/image.tar.gz" ] && [ -f "$work/compose.yaml" ] || { echo "bad bundle"; exit 1; }

# Keep the running image as :previous for rollback; the one before that is deleted after success.
# (Only our own images are removed — the VPS hosts other projects, so no global prune.)
older="$(docker image inspect -f '{{.Id}}' raudev-api:previous 2>/dev/null || true)"
if docker image inspect raudev-api:latest >/dev/null 2>&1; then
  docker tag raudev-api:latest raudev-api:previous
fi
gunzip -c "$work/image.tar.gz" | docker load -q
cp "$work/compose.yaml" compose.yaml

healthy() {
  for _ in $(seq 1 60); do
    curl -fsS http://127.0.0.1:3000/health >/dev/null 2>&1 && return 0
    sleep 1
  done
  return 1
}

docker compose up -d --remove-orphans
# Same tag, new image: compose doesn't always notice, so always recreate the server (a few seconds).
docker compose up -d --no-deps --force-recreate server
if healthy; then
  echo "health: $(curl -fsS http://127.0.0.1:3000/health)"
  keep="$(docker image inspect -f '{{.Id}}' raudev-api:latest raudev-api:previous 2>/dev/null || true)"
  if [ -n "$older" ] && ! grep -qx "$older" <<<"$keep"; then docker rmi "$older" >/dev/null 2>&1 || true; fi
  exit 0
fi

echo "new version is not healthy — last log lines:"
docker compose logs --tail 30 server || true
if docker image inspect raudev-api:previous >/dev/null 2>&1; then
  echo "rolling back to the previous image"
  docker tag raudev-api:previous raudev-api:latest
  docker compose up -d --no-deps --force-recreate server
  healthy && echo "rolled back, health: $(curl -fsS http://127.0.0.1:3000/health)"
fi
exit 1
