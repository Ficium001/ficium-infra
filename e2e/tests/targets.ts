/** Where each app lives. Override any of them per environment (e.g. UAT) with env vars. */
const env = (k: string, d: string) => (process.env[k] ?? d).replace(/\/$/, "");

export const T = {
  env: process.env.E2E_ENV ?? "production",
  borrowerApp: env("E2E_BORROWER_URL", "https://ficium.vercel.app"),
  portal: env("E2E_PORTAL_URL", "https://ficium-portal.vercel.app"),
  portalApi: env("E2E_PORTAL_API_URL", "https://ficium-portal-api-production.up.railway.app"),
  auth: env("E2E_AUTH_URL", "https://ficium-auth-production.up.railway.app"),
  rating: env("E2E_RATING_URL", "https://ficium-rating-engine-production.up.railway.app"),
  admin: env("E2E_ADMIN_URL", "https://ficium-admin.vercel.app"),
};

/** Refused, not crashed: an unauthenticated call must get 401/403 (or 405/404 for a wrong verb). */
export const REFUSED = [401, 403];

/**
 * Failed-login probes write an audit event and count toward rate limits, so they
 * run on PRs and manual runs, not on the hourly schedule.
 */
export const LOGIN_PROBES = process.env.E2E_LOGIN_PROBES === "true";
