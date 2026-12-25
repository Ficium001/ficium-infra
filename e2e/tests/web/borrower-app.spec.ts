import { test, expect } from "@playwright/test";
import { T, ACCESS, NEEDS_ACCESS, LOGIN_PROBES } from "../targets";

// The borrower app talks to our API. From its own code, Supabase is only for signing in and files.

test("borrower app: a wrong password is refused, and no call goes to the database", async ({ page }) => {
  test.skip(!ACCESS, NEEDS_ACCESS);
  test.skip(!LOGIN_PROBES, "failed-login probe: PRs and manual runs only");
  const elsewhere: string[] = [];
  const ours: string[] = [];
  page.on("request", (r) => {
    const u = new URL(r.url());
    if (u.hostname.endsWith(".supabase.co")) elsewhere.push(u.pathname);
    if (u.pathname.startsWith("/api/v1/")) ours.push(u.pathname);
  });
  page.on("websocket", (w) => elsewhere.push(`websocket ${new URL(w.url()).pathname}`));
  await page.goto(`${T.borrowerApp}/login`, { waitUntil: "networkidle" });
  await page.locator('input[type="email"]').fill(`e2e-nobody-${Date.now()}@example.invalid`);
  await page.locator('input[type="password"]').fill("Wrong-password-123!");
  await page.getByRole("button", { name: /sign in|log in/i }).first().click();
  await expect(page.getByText(/Incorrect email or password/)).toBeVisible();
  expect(elsewhere.length, "sign-in was reached").toBeGreaterThan(0);
  expect(elsewhere.filter((p) => !p.startsWith("/auth/v1/"))).toEqual([]);
  console.log("our API:", [...new Set(ours)].join(" ") || "none on this page");
});
