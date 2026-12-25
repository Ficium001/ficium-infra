import { expect, test, type APIResponse } from "@playwright/test";
import { T } from "../targets";

/**
 * The business itself, on UAT: a client asks, the bank bids, the client accepts, the deal opens.
 * It goes through the bank API as a bank's own system would, on a test request (ficium-portal-api
 * docs/API-INTEGRATION-GUIDE.md, "Test without a client"): only the test bank sees it, no client is
 * told and no fee is charged. Each run leaves one test deal in that bank.
 *
 * The borrower app's half is proven on every change by tests/test_golden_path_two_sides.py there.
 */
const KEY = process.env.E2E_BANK_API_KEY;
const PRODUCT = process.env.E2E_BANK_PRODUCT || "personal_loan";

test.skip(T.env !== "uat", "creates records: UAT only");
test.skip(!KEY, "needs E2E_BANK_API_KEY, a key of the test bank (e2e/README.md)");
test.describe.configure({ retries: 0 }); // a second try would only hide that the first one failed

test("a client's request gets a bid, the client accepts it, and the deal opens", async ({ request }) => {
  const headers = { Authorization: `Bearer ${KEY}` };
  const answer = async (step: string, r: APIResponse, status: number) => {
    const text = await r.text();
    expect(r.status(), `${step}: ${text.slice(0, 400)}`).toBe(status);
    return JSON.parse(text);
  };
  const get = async (step: string, path: string) => answer(step, await request.get(`${T.portalApi}/v1${path}`, { headers }), 200);
  const post = async (step: string, path: string, data: object, status: number, more = {}) =>
    answer(step, await request.post(`${T.portalApi}/v1${path}`, { headers: { ...headers, ...more }, data }), status);

  const asked = await post("the client asks", "/test-requests", { product_type: PRODUCT, profile: "strong", open_hours: 1 }, 201);
  expect(asked.test).toBe(true);

  const open = await get("the bank sees it", `/requests`);
  expect(open.requests.map((r: { request_id: string }) => r.request_id)).toContain(asked.request_id);

  const { amount, term_months } = asked.facts;
  const offer = { request_id: asked.request_id, rate: 0.0875, rate_type: "fixed", amount_offered: amount, term_months };
  const once = { "Idempotency-Key": `e2e-${asked.request_id}` };
  // 202 here means the test bank wants a colleague to approve bids: switch that off for it.
  const bid = await post("the bank bids", "/bids", offer, 201, once);
  expect((await post("the same bid sent again", "/bids", offer, 201, once)).id, "a retry must not bid twice").toBe(bid.id);

  const accepted = await post("the client accepts", `/test-requests/${asked.request_id}/answer`, { answer: "accept" }, 200);
  expect(accepted.bid_id).toBe(bid.id);
  expect(accepted.loan_id, "accepting must open a deal").toBeTruthy();

  const client = await get("the bank may now see who it is", `/bids/${bid.id}/client`);
  expect(client.full_name).toMatch(/^Test Client/);
  const deal = await get("the deal is there", `/pipeline/${accepted.loan_id}`);
  expect(deal).toMatchObject({ status: "active", test: true });
});
