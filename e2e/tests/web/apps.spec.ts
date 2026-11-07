import { test, expect, type Page } from "@playwright/test";
import { T } from "../targets";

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
  const errors = await openClean(page, T.borrowerApp);
  await expect(page.getByRole("button", { name: /sign in|log in|get started|continue/i }).or(page.getByRole("link", { name: /sign in|log in|get started/i })).first()).toBeVisible();
  expect(errors).toEqual([]);
});

test("institution portal loads cleanly and shows the login form", async ({ page }) => {
  const errors = await openClean(page, T.portal);
  await expect(page.locator('input[type="email"], input[name="email"]').first()).toBeVisible();
  await expect(page.locator('input[type="password"]').first()).toBeVisible();
  expect(errors).toEqual([]);
});

test("institution portal rejects a wrong password without revealing whether the email exists", async ({ page }) => {
  await openClean(page, T.portal);
  await page.locator('input[type="email"], input[name="email"]').first().fill("nobody@example.invalid");
  await page.locator('input[type="password"]').first().fill("Wrong-password-123!");
  await page.getByRole("button", { name: /sign in|log in|continue/i }).first().click();
  const alert = page.getByRole("alert").or(page.locator("[class*=error], [class*=err]")).first();
  await expect(alert).toBeVisible();
  await expect(alert).not.toContainText(/not found|no such|doesn.t exist/i);
  await expect(page).not.toHaveURL(/dashboard|home|marketplace/i);
});
