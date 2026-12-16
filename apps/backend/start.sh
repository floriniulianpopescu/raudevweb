#!/bin/sh
# Container start: bring the database schema up to date, then run the API.
# `prisma db push` stops (non-zero exit) instead of deleting data; the container then fails its health
# check and remote-deploy.sh rolls back to the previous image. Handle such a change by hand.
set -e
bunx prisma db push --skip-generate
exec bun run src/index.ts
