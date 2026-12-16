# Backend image (the frontend is on Cloudflare Pages). Built by CI (.github/workflows/backend.yml)
# or by deploy/deploy.sh, and run on the VPS by deploy/compose.prod.yaml.
FROM oven/bun:1.4.4-slim
# openssl: Prisma's query engine; ca-certificates: HTTPS to Resend.
RUN apt-get update && apt-get install -y --no-install-recommends openssl ca-certificates \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /app

# Dependencies first, in their own layer: code-only changes don't reinstall them.
COPY package.json bun.lock ./
COPY apps/backend/package.json apps/backend/
COPY apps/frontend/package.json apps/frontend/
COPY packages/shared/package.json packages/shared/
RUN bun install --frozen-lockfile --filter backend && rm -rf /root/.bun/install/cache

COPY packages/shared packages/shared
COPY apps/backend apps/backend
RUN cd apps/backend && bunx prisma generate

# The commit, reported by /internal/stats (set by CI and deploy.sh).
ARG GIT_SHA=""
ENV APP_VERSION=$GIT_SHA NODE_ENV=production HOST=0.0.0.0 PORT=3000
USER bun
WORKDIR /app/apps/backend
EXPOSE 3000
CMD ["sh", "/app/apps/backend/start.sh"]
