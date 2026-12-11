import { test, expect } from "@playwright/test";
import { T, REFUSED, LOGIN_PROBES } from "../targets";

// Every protected surface must refuse a caller with no credentials, and must
// refuse cleanly (no 5xx, no stack traces). This is the cheapest guard against
// an auth dependency being dropped from a route in a refactor.

const noLeak = async (body: string) => {
  for (const s of ["Traceback", "at Object.", "psycopg", "sqlalchemy", "SUPABASE", "postgres://"]) {
    expect(body, `response leaks "${s}"`).not.toContain(s);
  }
};

test.describe("portal-api refuses anonymous callers", () => {
  for (const path of ["/members", "/institutions/me", "/marketplace/requests", "/approvals"]) {
    test(`GET ${path}`, async ({ request }) => {
      const r = await request.get(`${T.portalApi}${path}`);
      expect([...REFUSED, 404], `${path} -> ${r.status()}`).toContain(r.status());
      await noLeak(await r.text());
    });
  }

  test("a forged bearer token is refused", async ({ request }) => {
    const forged = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ4Iiwicm9sZSI6ImFkbWluIn0.c2lnbmF0dXJl";
    const r = await request.get(`${T.portalApi}/members`, { headers: { Authorization: `Bearer ${forged}` } });
    expect([...REFUSED, 404]).toContain(r.status());
  });

  test("public /v1 API needs an API key", async ({ request }) => {
    const r = await request.get(`${T.portalApi}/v1/requests`);
    expect([...REFUSED, 404]).toContain(r.status());
    await noLeak(await r.text());
  });

  test("admin command channel refuses unsigned calls", async ({ request }) => {
    const r = await request.post(`${T.portalApi}/internal/admin/v1/commands`, { data: { op: "commission.set", args: {} } });
    expect([...REFUSED, 404, 422]).toContain(r.status());
    expect(r.status()).not.toBe(200);
  });

  test("contract acceptance endpoint refuses unsigned calls", async ({ request }) => {
    const r = await request.post(`${T.portalApi}/integration/v1/acceptances`, { data: {} });
    // 503 = acceptance switched off on this environment; anything else must be a clean refusal.
    expect([400, 401, 403, 404, 422, 503]).toContain(r.status());
  });
});

test.describe("auth service refuses anonymous callers", () => {
  test("GET /auth/me without a token", async ({ request }) => {
    const r = await request.get(`${T.auth}/auth/me`);
    expect([...REFUSED, 404]).toContain(r.status());
  });

  test("login with wrong credentials is refused without saying which part was wrong", async ({ request }) => {
    test.skip(!LOGIN_PROBES, "failed-login probe: PRs and manual runs only");
    const r = await request.post(`${T.auth}/auth/login`, { data: { email: "nobody@example.invalid", password: "Wrong-password-123!" } });
    expect([400, 401, 403, 422, 429]).toContain(r.status());
    const body = (await r.text()).toLowerCase();
    expect(body).not.toContain("user not found");
    expect(body).not.toContain("no such user");
  });
});

test.describe("rating engine", () => {
  test("POST /rate without an API key", async ({ request }) => {
    test.skip(!T.rating, "the rating engine has no public address; set E2E_RATING_URL where it has one");
    const r = await request.post(`${T.rating}/rate`, { data: { type: "individual" } });
    expect([401, 503]).toContain(r.status());
  });
});

test.describe("borrower app API refuses anonymous callers", () => {
  for (const path of ["/api/accept-bid", "/api/request-actions", "/api/chat"]) {
    test(`POST ${path}`, async ({ request }) => {
      const r = await request.post(`${T.borrowerApp}${path}`, { data: {}, maxRedirects: 0 });
      // Without an Access token: Cloudflare Access's redirect (never the API). With one: the API refuses.
      if ([302, 303].includes(r.status())) {
        expect(r.headers().location ?? "", `${path} redirects somewhere other than Access`).toMatch(/cloudflareaccess\.com/);
        return;
      }
      expect([...REFUSED, 404, 405], `${path} -> ${r.status()}`).toContain(r.status());
      await noLeak(await r.text());
    });
  }
});

test.describe("admin site APIs refuse callers without a staff token", () => {
  for (const [site, base] of [["app admin", T.adminApp], ["portal admin", T.adminPortal]] as const) {
    for (const path of ["/api/institutions", "/api/audit", "/api/team"]) {
      test(`${site}: GET ${path}`, async ({ request }) => {
        const r = await request.get(`${base}${path}`, { maxRedirects: 0 });
        // Either the Access gate redirects (302/303, no service token) or the API refuses: never data.
        expect([...REFUSED, 302, 303, 404], `${path} -> ${r.status()}`).toContain(r.status());
        if ([302, 303].includes(r.status())) expect(r.headers().location ?? "").toMatch(/cloudflareaccess\.com/);
        await noLeak(await r.text());
      });
    }
  }
});
