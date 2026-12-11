import { test, expect } from "@playwright/test";
import { T, SITES, ACCESS, NEEDS_ACCESS } from "../targets";

test.describe("transport security", () => {
  const hosts: Record<string, string> = {
    identity: `${T.identity}/realms/ficium/.well-known/openid-configuration`,
    portalApi: `${T.portalApi}/health`,
    auth: `${T.auth}/health/live`,
    ...Object.fromEntries(SITES.map((s) => [s.name, s.url])),
    "borrower app": T.borrowerApp,
  };
  for (const [name, url] of Object.entries(hosts)) {
    test(`${name} sends HSTS of at least 6 months`, async ({ request }) => {
      const r = await request.get(url, { maxRedirects: 0 });
      expect(r.headers()["strict-transport-security"] ?? "", url).toMatch(/max-age=(1[5-9]\d{6}|[2-9]\d{7}|\d{9,})/);
    });
  }

  test("portal-api CORS does not trust an arbitrary origin", async ({ request }) => {
    const r = await request.fetch(`${T.portalApi}/members`, {
      method: "OPTIONS",
      headers: { Origin: "https://evil.example", "Access-Control-Request-Method": "GET" },
    });
    const allowed = r.headers()["access-control-allow-origin"];
    expect(allowed === undefined || (allowed !== "*" && allowed !== "https://evil.example")).toBeTruthy();
  });

  // Keycloak's CORS is not tested from here: it echoes any origin on preflights and on client-
  // authentication errors (a generic "invalid client", so browser apps can read it) by design, and
  // honours each client's web origins on successful responses, which need a secret this suite
  // does not hold. The realm files set no web origins for any client (ficium-identity).

  test("security headers on the web front ends", async ({ request }) => {
    test.skip(!ACCESS, NEEDS_ACCESS);
    for (const url of [T.borrowerApp, ...SITES.map((s) => s.url)]) {
      const h = (await request.get(url)).headers();
      expect(h["x-content-type-options"], url).toBe("nosniff");
      expect(h["content-security-policy"] ?? h["x-frame-options"], `${url} has no clickjacking protection`).toBeTruthy();
    }
  });
});
