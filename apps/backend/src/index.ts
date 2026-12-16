import { Hono } from "hono";
import { cors } from "hono/cors";
import { HealthCheckResponseSchema } from "@raudevweb/shared";
import { auth } from "./lib/auth";
import { recordActivity } from "./lib/activity";
import { internalRouter } from "./routes/internal.route";
import { userRouter } from "./routes/user.route";
import { adminContentRouter, contentRouter } from "./routes/content.route";
import { adminXpRouter } from "./routes/xp.route";
import { leaderboardRouter } from "./routes/leaderboard.route";
import { adminScheduleRouter, scheduleRouter } from "./routes/schedule.route";
import { progressRouter } from "./routes/progress.route";

const app = new Hono();

const corsOrigin = (process.env.CORS_ORIGIN || "http://localhost:5173").replace(/\/+$/, "");

// CORS configuration for cross-origin frontend support with cookies
app.use(
  "*",
  cors({
    origin: corsOrigin,
    credentials: true,
    allowHeaders: ["Content-Type", "Authorization", "Cookie"],
    allowMethods: ["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
    exposeHeaders: ["Set-Cookie"],
    maxAge: 600,
  })
);
// Better Auth API endpoint handler
app.on(["POST", "GET"], "/api/auth/*", async (c) => {
  const res = await auth.handler(c.req.raw);
  // The frontend checks the session on every page load: count that as activity
  if (c.req.method === "GET" && c.req.path === "/api/auth/get-session" && res.ok) {
    const userId = await res
      .clone()
      .json()
      .then((s: { user?: { id?: string } } | null) => s?.user?.id)
      .catch(() => undefined);
    if (userId) recordActivity(userId);
  }
  return res;
});

// Protected & user-related API routes
app.route("/api/user", userRouter);
app.route("/api/content", contentRouter);
app.route("/api/leaderboard", leaderboardRouter);
app.route("/api/schedule", scheduleRouter);
app.route("/api/progress", progressRouter);
// Must be mounted before adminContentRouter, whose /:type would otherwise match "users"
app.route("/api/admin/users", adminXpRouter);
app.route("/api/admin/schedule", adminScheduleRouter);
app.route("/api/admin", adminContentRouter);

// Usage numbers for the admin dashboard (token required; blocked from the internet in nginx)
app.route("/internal", internalRouter);

// Health check endpoint
app.get("/health", (c) => {
  const data = HealthCheckResponseSchema.parse({
    status: "ok",
    timestamp: new Date().toISOString(),
  });
  return c.json(data);
});

// Root welcome endpoint
app.get("/", (c) => {
  return c.json({
    message: "Raudevweb Backend API",
    docs: "/api/auth/reference",
    health: "/health",
  });
});

export default {
  // Set HOST=127.0.0.1 in production so only nginx (same machine) can reach the API.
  hostname: process.env.HOST || "0.0.0.0",
  port: Number(process.env.PORT) || 3000,
  fetch: app.fetch,
};
