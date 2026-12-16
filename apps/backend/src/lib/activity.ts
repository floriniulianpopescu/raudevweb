/**
 * Who used the API recently, kept in memory only (no database writes).
 * Each signed-in request records "user X was here at time T"; /internal/stats counts from it.
 * A restart clears it, so stats report `started_at` and the admin agent knows how far back it reaches.
 */

const DAY_MS = 24 * 60 * 60 * 1000;
const ONLINE_MS = 5 * 60 * 1000;

const lastSeen = new Map<string, number>();

export const startedAt = new Date();

export function recordActivity(userId: string) {
  lastSeen.set(userId, Date.now());
}

/** Users seen in the last 5 minutes and the last 24 hours. Forgets anyone older than 24 hours. */
export function activityCounts() {
  const now = Date.now();
  let online = 0;
  for (const [userId, at] of lastSeen) {
    if (now - at > DAY_MS) lastSeen.delete(userId);
    else if (now - at <= ONLINE_MS) online++;
  }
  return { online_now: online, active_24h: lastSeen.size };
}
