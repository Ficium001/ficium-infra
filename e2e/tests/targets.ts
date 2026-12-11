/**
 * Where each app lives (ADR 0007 hostnames). Defaults are UAT, the only environment deployed
 * today; override any of them per environment with env vars.
 */
const env = (k: string, d: string) => (process.env[k] ?? d).replace(/\/$/, "");

export const T = {
  env: process.env.E2E_ENV ?? "uat",
  borrowerApp: env("E2E_BORROWER_URL", "https://app-uat.ficium.net"),
  portal: env("E2E_PORTAL_URL", "https://portal-uat.ficium.net"),
  adminApp: env("E2E_ADMIN_APP_URL", "https://admin-app-uat.ficium.net"),
  adminPortal: env("E2E_ADMIN_PORTAL_URL", "https://admin-portal-uat.ficium.net"),
  identity: env("E2E_IDENTITY_URL", "https://identity-uat.ficium.net"),
  portalApi: env("E2E_PORTAL_API_URL", "https://portal-api-uat.ficium.net"),
  /** ficium-auth: still answers until it retires (ADR 0008 step 3d). */
  auth: env("E2E_AUTH_URL", "https://auth-uat.ficium.net"),
  /** The rating engine has no public address; set E2E_RATING_URL only where one exists. */
  rating: env("E2E_RATING_URL", ""),
};

/**
 * UAT front ends sit behind Cloudflare Access (ADR 0007). A service token lets these checks
 * through; without one, the checks that need the page itself are skipped and say why.
 */
export const ACCESS = process.env.CF_ACCESS_CLIENT_ID && process.env.CF_ACCESS_CLIENT_SECRET
  ? { "CF-Access-Client-Id": process.env.CF_ACCESS_CLIENT_ID, "CF-Access-Client-Secret": process.env.CF_ACCESS_CLIENT_SECRET }
  : null;
export const NEEDS_ACCESS = "behind Cloudflare Access: set CF_ACCESS_CLIENT_ID / CF_ACCESS_CLIENT_SECRET";

/** The web front ends, each with the realm and path its sign-in starts from. */
export const SITES = [
  { name: "institution portal", url: T.portal, login: "/auth/login", realm: "ficium" },
  { name: "app admin", url: T.adminApp, login: "/sso/login", realm: "ficium-staff" },
  { name: "portal admin", url: T.adminPortal, login: "/sso/login", realm: "ficium-staff" },
] as const;

/** Refused, not crashed: an unauthenticated call must get 401/403 (or 405/404 for a wrong verb). */
export const REFUSED = [401, 403];

/**
 * Failed-login probes write an audit event and count toward lockouts, so they
 * run on PRs and manual runs, not on the hourly schedule.
 */
export const LOGIN_PROBES = process.env.E2E_LOGIN_PROBES === "true";
