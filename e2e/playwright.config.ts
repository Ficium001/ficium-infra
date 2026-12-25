import { defineConfig, devices } from "@playwright/test";
import { ACCESS } from "./tests/targets";

// Read-only checks against the deployed platform. Nothing here creates data,
// so it is safe to run against production on a schedule. Full user journeys
// (they create requests, bids, deals) run only where E2E_ENV=uat; see README.
export default defineConfig({
  testDir: "./tests",
  timeout: 30_000,
  expect: { timeout: 10_000 },
  retries: process.env.CI ? 2 : 0, // a cold Railway/Vercel start shouldn't page anyone
  workers: 4,
  reporter: process.env.CI ? [["github"], ["html", { open: "never" }], ["list"]] : [["list"]],
  use: { trace: "retain-on-failure", extraHTTPHeaders: { "User-Agent": "ficium-e2e/1.0 (+automated test)", ...(ACCESS ?? {}) } },
  projects: [
    { name: "api", testMatch: /api\/.*\.spec\.ts/ },
    { name: "journeys", testMatch: /journeys\/.*\.spec\.ts/ },
    { name: "web", testMatch: /web\/.*\.spec\.ts/, use: { ...devices["Desktop Chrome"] } },
    { name: "web-mobile", testMatch: /web\/.*\.spec\.ts/, use: { ...devices["Pixel 7"] } },
  ],
});
