import { test, expect } from "@playwright/test";
import { T } from "../targets";

test.describe("transport security", () => {
  for (const [name, url] of Object.entries({ borrowerApp: T.borrowerApp, portal: T.portal, portalApi: `${T.portalApi}/health`, auth: `${T.auth}/health/live` })) {
    test(`${name} sends HSTS`, async ({ request }) => {
      const r = await request.get(url);
      expect(r.headers()["strict-transport-security"] ?? "", url).toMatch(/max-age=\d{7,}/);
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

  test("auth CORS does not trust an arbitrary origin", async ({ request }) => {
    const r = await request.fetch(`${T.auth}/auth/login`, {
      method: "OPTIONS",
      headers: { Origin: "https://evil.example", "Access-Control-Request-Method": "POST" },
    });
    const allowed = r.headers()["access-control-allow-origin"];
    expect(allowed === undefined || (allowed !== "*" && allowed !== "https://evil.example")).toBeTruthy();
  });

  test("security headers on the web apps", async ({ request }) => {
    for (const url of [T.borrowerApp, T.portal]) {
      const h = (await request.get(url)).headers();
      expect(h["x-content-type-options"], url).toBe("nosniff");
      expect(h["content-security-policy"] ?? h["x-frame-options"], `${url} has no clickjacking protection`).toBeTruthy();
    }
  });
});
