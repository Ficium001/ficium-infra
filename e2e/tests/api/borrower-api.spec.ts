import { test, expect } from "@playwright/test";
import { T, ACCESS, NEEDS_ACCESS } from "../targets";

// The borrower API, /api/v1 (ficium docs/BORROWER_API_SERVER.md), as deployed: it reaches its
// database, and lets nobody in who isn't signed in. What each operation does is tested in ficium.

const v1 = `${T.borrowerApp}/api/v1`;
const nobody = "00000000-0000-4000-8000-000000000000";
const part = (v: object) => Buffer.from(JSON.stringify(v)).toString("base64url");
const forged = `${part({ alg: "HS256", typ: "JWT" })}.${part({ sub: nobody, role: "authenticated", exp: 4102444800 })}.c2lnbmF0dXJl`;

test.describe("borrower API", () => {
  test.skip(!ACCESS, NEEDS_ACCESS);

  for (const path of ["/settings", "/catalogue", "/release-policy", "/markets", "/markets/news"]) {
    test(`GET ${path} answers from the database`, async ({ request }) => {
      const r = await request.get(v1 + path);
      const body = await r.text();
      expect(r.status(), body.slice(0, 200)).toBe(200);
      expect(JSON.parse(body)).toMatchObject({ ok: true, data: expect.anything() });
    });
  }

  for (const [method, path] of [["GET", "/profile"], ["PATCH", "/profile"], ["POST", "/requests"], ["DELETE", "/notifications"]] as const) {
    test(`${method} ${path} needs a session`, async ({ request }) => {
      const r = await request.fetch(v1 + path, { method, ...(method === "PATCH" || method === "POST" ? { data: {} } : {}) });
      expect(r.status()).toBe(401);
      expect(await r.json()).toMatchObject({ ok: false, code: "NO_TOKEN" });
    });
  }

  test("file storage takes the link our API makes as the only proof", async ({ request }) => {
    const supabase = /"?supabaseUrl"?\s*:\s*"([^"]+)"/.exec(await (await request.get(`${T.borrowerApp}/config.js`)).text())?.[1];
    // A made-up link, no key and no session, as the app sends files: storage itself judges the link.
    const r = await request.put(`${supabase}/storage/v1/object/upload/sign/kyc-documents/${nobody}/x.jpg?token=made-up`, {
      headers: { "Content-Type": "image/jpeg" }, data: Buffer.from("x"),
    });
    const body = await r.text();
    expect(r.status(), body).toBe(400);
    expect(body).not.toMatch(/api ?key/i);
    expect(body).toMatch(/jwt|token|signature/i);
  });

  test("the database answers our API only", async ({ request }) => {
    const config = await (await request.get(`${T.borrowerApp}/config.js`)).text();
    const value = (name: string) => new RegExp(`"?${name}"?\\s*:\\s*"([^"]+)"`).exec(config)?.[1] ?? "";
    // The app's public key, as any visitor can read it. It used to be enough to read public tables.
    for (const path of ["/app_release_policy", "/market_data", "/requests"]) {
      const r = await request.get(`${value("supabaseUrl")}/rest/v1${path}`, { headers: { apikey: value("supabasePublishableKey") } });
      expect(r.status(), path).toBe(403);
      expect(await r.json()).toMatchObject({ code: "PT403" });
    }
  });

  test("a forged session is refused by the database", async ({ request }) => {
    const r = await request.get(`${v1}/profile`, { headers: { Authorization: `Bearer ${forged}` } });
    expect(r.status()).toBe(401);
    expect(await r.json()).toMatchObject({ ok: false, code: "SESSION_ENDED" });
  });
});
