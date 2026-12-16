import { createHash, timingSafeEqual } from "node:crypto";
import { Hono } from "hono";
import { prisma } from "../lib/prisma";
import { activityCounts, startedAt } from "../lib/activity";

/**
 * GET /internal/stats: usage numbers for the admin dashboard (admin.carpathum.com).
 * Read by the admin agent on the VPS once a minute. Requires `Authorization: Bearer <STATS_TOKEN>`;
 * without STATS_TOKEN set, the route does not exist (404).
 */
export const internalRouter = new Hono();

const sha256 = (s: string) => createHash("sha256").update(s).digest();

function tokenMatches(header: string | undefined, token: string) {
  const given = header?.startsWith("Bearer ") ? header.slice(7) : "";
  // Compare hashes so the comparison takes the same time whatever the input length
  return timingSafeEqual(sha256(given), sha256(token));
}

const version = (() => {
  // Set in the Docker image (the commit it was built from); in development, ask git.
  if (process.env.APP_VERSION) return process.env.APP_VERSION.slice(0, 7);
  try {
    const git = Bun.spawnSync(["git", "rev-parse", "--short", "HEAD"], { cwd: import.meta.dir });
    return git.success ? git.stdout.toString().trim() : "unknown";
  } catch {
    return "unknown"; // no git installed
  }
})();

internalRouter.get("/stats", async (c) => {
  const token = process.env.STATS_TOKEN;
  if (!token) return c.notFound();
  if (!tokenMatches(c.req.header("Authorization"), token)) {
    return c.json({ error: "Unauthorized" }, 401);
  }

  const dayAgo = new Date(Date.now() - 24 * 60 * 60 * 1000);
  const [usersTotal, signups24h] = await Promise.all([
    prisma.user.count(),
    prisma.user.count({ where: { createdAt: { gte: dayAgo } } }),
  ]);

  return c.json({
    app: "raudev",
    version,
    started_at: startedAt.toISOString(),
    ...activityCounts(),
    users_total: usersTotal,
    signups_24h: signups24h,
  });
});
