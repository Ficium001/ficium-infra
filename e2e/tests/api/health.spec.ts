import { test, expect } from "@playwright/test";
import { T, SITES, ACCESS } from "../targets";

test.describe("services are up", () => {
  test("portal-api /health", async ({ request }) => {
    expect((await request.get(`${T.portalApi}/health`)).status()).toBe(200);
  });

  test("ficium-auth /health and /health/live (until it retires)", async ({ request }) => {
    expect((await request.get(`${T.auth}/health/live`)).status()).toBe(200);
    expect((await request.get(`${T.auth}/health`)).status()).toBe(200);
  });

  test("rating engine /", async ({ request }) => {
    test.skip(!T.rating, "the rating engine has no public address; set E2E_RATING_URL where it has one");
    const r = await request.get(`${T.rating}/`);
    expect(r.status()).toBe(200);
    expect((await r.json()).status).toBe("ok");
  });

  for (const site of [{ name: "borrower app", url: T.borrowerApp }, ...SITES]) {
    test(`${site.name} answers: its app shell, or the Access gate`, async ({ request }) => {
      const r = await request.get(site.url, { maxRedirects: 0 });
      if (ACCESS) {
        expect(r.status(), site.url).toBe(200);
        expect(r.headers()["content-type"], site.url).toContain("text/html");
      } else {
        // Without a token the only acceptable answers are the page or Access's redirect, never a 5xx.
        expect([200, 302, 303], `${site.url} -> ${r.status()}`).toContain(r.status());
        if (r.status() !== 200) expect(r.headers().location ?? "").toMatch(/cloudflareaccess\.com/);
      }
    });
  }
});

test.describe("sign-in keys (Keycloak, ADR 0008)", () => {
  for (const realm of ["ficium", "ficium-staff"]) {
    test(`${realm}: discovery matches its issuer, JWKS has RS256 keys and no private part`, async ({ request }) => {
      const base = `${T.identity}/realms/${realm}`;
      const d = await request.get(`${base}/.well-known/openid-configuration`);
      expect(d.status()).toBe(200);
      const conf = await d.json();
      expect(conf.issuer).toBe(base);
      expect(conf.code_challenge_methods_supported).toContain("S256");
      const { keys } = await (await request.get(conf.jwks_uri)).json();
      const sig = keys.filter((k: { use?: string }) => (k.use ?? "sig") === "sig");
      expect(sig.length).toBeGreaterThan(0);
      for (const k of sig) {
        expect(k.kid).toBeTruthy();
        expect(k.d, "private part must never be published").toBeUndefined();
        if (k.kty === "RSA") expect(Buffer.from(k.n, "base64url").length * 8).toBeGreaterThanOrEqual(2048);
      }
      expect(sig.some((k: { alg?: string }) => k.alg === "RS256")).toBeTruthy();
    });
  }

  test("ficium-auth JWKS (until it retires)", async ({ request }) => {
    const r = await request.get(`${T.auth}/.well-known/jwks.json`);
    expect(r.status()).toBe(200);
    for (const k of (await r.json()).keys) expect(k.d).toBeUndefined();
  });

  test("the Keycloak admin console is not open to the internet", async ({ request }) => {
    const r = await request.get(`${T.identity}/admin/master/console/`, { maxRedirects: 0, headers: { "CF-Access-Client-Id": "", "CF-Access-Client-Secret": "" } });
    expect([302, 303, 401, 403], `-> ${r.status()}`).toContain(r.status());
  });
});
