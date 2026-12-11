import { test, expect, type Page } from "@playwright/test";
import { T, SITES, ACCESS, NEEDS_ACCESS, LOGIN_PROBES } from "../targets";

/** Load a page and fail on any uncaught JavaScript error or failed same-origin asset. */
async function openClean(page: Page, url: string) {
  const errors: string[] = [];
  page.on("pageerror", (e) => errors.push(`pageerror: ${e.message}`));
  page.on("response", (r) => {
    const u = new URL(r.url());
    if (u.origin === new URL(url).origin && r.status() >= 500) errors.push(`${r.status()} ${u.pathname}`);
  });
  page.on("requestfailed", (r) => {
    if (new URL(r.url()).origin === new URL(url).origin && r.resourceType() !== "fetch" && r.resourceType() !== "xhr") {
      errors.push(`failed ${r.resourceType()} ${r.url()}`);
    }
  });
  const resp = await page.goto(url, { waitUntil: "networkidle" });
  expect(resp?.status(), url).toBeLessThan(400);
  return errors;
}

test("borrower app loads cleanly and offers sign-in", async ({ page }) => {
  test.skip(!ACCESS, NEEDS_ACCESS);
  const errors = await openClean(page, T.borrowerApp);
  await expect(page.getByRole("button", { name: /sign in|log in|get started|continue/i }).or(page.getByRole("link", { name: /sign in|log in|get started/i })).first()).toBeVisible();
  expect(errors).toEqual([]);
});

// Every front end signs in through Keycloak (ADR 0008): its /login path must hand the browser to
// the right realm with PKCE S256, and Keycloak must show a sign-in page, not an error.
for (const site of SITES) {
  test(`${site.name}: sign-in goes to Keycloak realm ${site.realm} with PKCE`, async ({ page }) => {
    test.skip(!ACCESS, NEEDS_ACCESS);
    await page.goto(`${site.url}${site.login}`, { waitUntil: "networkidle" });
    const u = new URL(page.url());
    expect(u.origin).toBe(new URL(T.identity).origin);
    expect(u.pathname).toContain(`/realms/${site.realm}/`);
    const auth = page.url().includes("code_challenge_method=S256") ? page.url()
      : (await page.evaluate(() => performance.getEntriesByType("navigation").map((e) => e.name).join(" ")));
    expect(auth).toContain("code_challenge_method=S256");
    await expect(page.locator("#kc-page-title, h1").first()).toBeVisible();
    await expect(page.getByText(/we are sorry|invalid parameter|page not found/i)).toHaveCount(0);
  });
}

test("bank sign-in rejects a wrong password without revealing whether the account exists", async ({ page }) => {
  test.skip(!LOGIN_PROBES, "failed-login probe: PRs and manual runs only");
  test.skip(!ACCESS, NEEDS_ACCESS);
  await page.goto(`${T.portal}/auth/login`, { waitUntil: "networkidle" });
  await page.locator("#username").fill(`e2e-nobody-${Date.now()}@example.invalid`);
  await page.locator("#password").fill("Wrong-password-123!");
  await page.locator("#kc-login").click();
  const msg = page.locator("#input-error, .kc-feedback-text, [role=alert]").first();
  await expect(msg).toBeVisible();
  await expect(msg).not.toContainText(/not found|no such|doesn.t exist|unknown user/i);
  expect(new URL(page.url()).origin).toBe(new URL(T.identity).origin);
});
