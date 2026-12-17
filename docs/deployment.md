# Deployment

Production has two independent parts. Both deploy from `main`.

## Frontend: Cloudflare Pages

- Rebuilds automatically on every push to `main`.
- **Check the Pages build command runs the frontend's package script** (`bun run build` in `apps/frontend`), not
  plain `vite build`. The script also prerenders the landing page into `dist/index.html`; with plain `vite build`
  the site still works, but crawlers and link previews get an empty page. The output is `apps/frontend/dist`.
- Build-time environment variables (set in the Pages project settings):

| Variable | Value | Why |
|---|---|---|
| `VITE_API_URL` | the backend's public URL | API calls and auth |
| `VITE_SITE_URL` | the site's public URL, e.g. `https://example.com` | absolute link-preview image + `og:url`. Without it previews may show no image. A malformed value fails the build on purpose. |

- SPA routing relies on Pages' default SPA mode: there must be **no `404.html`** in `public/`, so unknown paths serve
  `index.html` and the app shows its own 404.
- After a deploy, open tabs may request old code files; the app reloads itself once to pick up the new version.

## Backend: VPS (Docker)

- Runs with Docker Compose in **`~/raudev`** on the VPS: the API (`raudev-api` image, on `127.0.0.1:3000` behind
  nginx) and its own **Postgres 17** (no published port). Files: [`Dockerfile`](../Dockerfile) and
  [`deploy/`](../deploy).
- **Deploys automatically**: every push to `main` that touches the backend runs
  [`.github/workflows/backend.yml`](../.github/workflows/backend.yml): type check, build the image, stream it to the
  VPS. There, the shared deploy script `~/carpathum/bin/deploy raudev` (from the carpathum repo, used by every app on
  the VPS) restarts the API, waits for `GET /health`, and **rolls back to the previous image and `compose.yaml`** if
  the new one isn't healthy within 60 s. Every deploy is logged in `~/carpathum/deploys.log`. What it needs to know
  about raudev is in [`deploy/app.env`](../deploy/app.env).
- On start the container runs **`prisma db push`** (stops instead of deleting data if a change is destructive; the
  deploy then rolls back and the change needs handling by hand).
- By hand, from your machine: `deploy/deploy.sh` (same steps). CI's SSH key may only run the deploy script, for
  raudev.
- Environment: `~/raudev/.env` on the VPS. Same variables as in dev (see the root README), with production values:
  `CORS_ORIGIN` = the site URL, `BETTER_AUTH_URL` = the API URL, a real `RESEND_API_KEY` and `EMAIL_FROM`, plus
  `DB_PASSWORD` (the database's) and `STATS_TOKEN` (admin dashboard). `DATABASE_URL`, `HOST` and `PORT` are set by
  the compose file.
- Logs: `cd ~/raudev && docker compose logs -f server`. Database shell: `docker compose exec postgres psql -U rau rau_db`.

## Backups

- Every night at **01:45 UTC** the `backup` service dumps the database (`pg_dump`, custom format), encrypts it with
  [age](https://age-encryption.org) to a public key, and writes `raudev-<UTC time>.dump.age` to the `raudev_backups`
  volume. It keeps **14 days**. When the service starts with no backups at all, it makes one right away.
- The VPS has **only the public key**, so it can write backups but never read them. The private key is on paper, the
  same one as for openlifeapp.
- Off the server: the carpathum admin setup copies the volume to Cloudflare R2 every night, and the admin dashboard
  warns when the newest backup is older than 26 hours.
- Backup now: `cd ~/raudev && docker compose exec backup bash -c 'source <(sed -n "/^backup()/,/^}/p" /backup.sh); log(){ echo "$*"; }; backup'`
- Logs: `docker compose logs backup`.

**Restore** (on a desktop with the private key in `key.txt`; never put the key on the VPS):

```sh
age -d -i key.txt raudev-2026-12-17T0145Z.dump.age > raudev.dump
pg_restore --list raudev.dump | head          # check it's readable
# Into the VPS database (replaces the contents; stop the API first):
scp raudev.dump myserver:/tmp/ && ssh myserver
cd ~/raudev && docker compose stop server
docker compose exec -T postgres pg_restore -U rau -d rau_db --clean --if-exists < /tmp/raudev.dump
docker compose start server && rm /tmp/raudev.dump
```

## Loading content

Content (lessons, practice, quizzes) lives in the database, not in the code, so a deploy doesn't add it. Load the
packs from `content/packs` into production with an admin account (dry run first):

```sh
CONTENT_ADMIN_EMAIL=… CONTENT_ADMIN_PASSWORD='…' bun run content:import -- --api <production API URL> --dry-run
CONTENT_ADMIN_EMAIL=… CONTENT_ADMIN_PASSWORD='…' bun run content:import -- --api <production API URL>
```

It only adds items whose titles aren't on the site yet. Details: [content/README.md](../content/README.md).

## Release checklist

1. Everything in [Verify a change before pushing](development.md#verify-a-change-before-pushing) passes.
2. Schema changed? [Rehearse it](development.md#rehearse-a-schema-change) against the production schema.
3. The changelog's **Unreleased** section lists the changes and any **Deploy notes**. Rename it to the release
   date when merging.
4. Merge the PR into `main` → Pages rebuilds the frontend.
5. The backend deploys itself (GitHub Actions → **Backend**); check the run is green. The frontend and backend deploy separately, so make backend changes
   backward-compatible with the previous frontend (add endpoints/fields, don't remove them in the same release).
6. Smoke test production: landing page, login, a list page, a lesson, the leaderboard, one done check.

## Rolling back

- **Frontend**: in Cloudflare Pages, roll back to the previous deployment.
- **Backend**: a failed health check already rolls back by itself. Otherwise revert the commit on `main`; the push
  deploys the previous code. Schema changes are additive by convention, so
  the older code keeps working with the newer tables/columns; nothing needs to be dropped.
