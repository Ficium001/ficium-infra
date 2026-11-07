import { test, expect } from "@playwright/test";
import { T } from "../targets";

test.describe("services are up", () => {
  test("portal-api /health", async ({ request }) => {
    const r = await request.get(`${T.portalApi}/health`);
    expect(r.status()).toBe(200);
  });

  test("auth /health and /health/live", async ({ request }) => {
    expect((await request.get(`${T.auth}/health/live`)).status()).toBe(200);
    expect((await request.get(`${T.auth}/health`)).status()).toBe(200);
  });

  test("rating engine /", async ({ request }) => {
    const r = await request.get(`${T.rating}/`);
    expect(r.status()).toBe(200);
    expect((await r.json()).status).toBe("ok");
  });

  test("borrower app, portal and admin site serve their app shell", async ({ request }) => {
    for (const url of [T.borrowerApp, T.portal]) {
      const r = await request.get(url);
      expect(r.status(), url).toBe(200);
      expect(r.headers()["content-type"], url).toContain("text/html");
    }
    // The admin site may sit behind an access gate; it must answer, never 5xx.
    expect((await request.get(T.admin, { maxRedirects: 0 })).status()).toBeLessThan(500);
  });
});

test.describe("token signing keys", () => {
  test("JWKS publishes at least one RS256 key with a kid", async ({ request }) => {
    const r = await request.get(`${T.auth}/.well-known/jwks.json`);
    expect(r.status()).toBe(200);
    const { keys } = await r.json();
    expect(Array.isArray(keys) && keys.length).toBeTruthy();
    for (const k of keys) {
      expect(k.kty).toBe("RSA");
      expect(k.alg ?? "RS256").toBe("RS256");
      expect(k.kid).toBeTruthy();
      expect(k.d, "private part must never be published").toBeUndefined();
      expect(Buffer.from(k.n, "base64url").length * 8).toBeGreaterThanOrEqual(2048);
    }
  });
});
