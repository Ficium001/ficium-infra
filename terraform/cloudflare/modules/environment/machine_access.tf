# Machine callers behind Access: one service token per caller, one Access
# application per exact path, so each token opens exactly one endpoint.
#
# Access picks the most specific matching application, so these path apps
# take precedence over the host-wide staff/tester apps for their path only.
# The token gets past Access; the origin still checks its own secret
# (CRON_SECRET for outbox-dispatch). Two locks, held by different systems.
#
# Callers:
#   outbox_dispatch  Supabase pg_cron (App DB) -> admin app API. Both envs.
#   keepalive        GitHub Actions -> borrower API. Only where the app host
#                    is tester-gated (not launched production, where /api/keepalive is public).
#   app_db_jobs      App DB pg_cron/pg_net -> borrower API /api/internal
#                    (integration dispatch, expiring-request notices, vault
#                    extraction). Only where the app host is tester-gated.
#
# Token values go to Doppler and the caller's own store (Supabase Vault,
# GitHub Actions secret); see the README. Never print them.

locals {
  machine_callers = merge(
    {
      outbox_dispatch = { host = local.a["admin_app"], path = "/api/outbox-dispatch" }
    },
    length(local.tester_gated) > 0 ? {
      keepalive   = { host = local.f["app"], path = "/api/keepalive" }
      app_db_jobs = { host = local.f["app"], path = "/api/internal" }
    } : {},
  )
}

resource "cloudflare_zero_trust_access_service_token" "machine" {
  for_each = local.machine_callers

  account_id = var.account_id
  name       = "ficium-${var.env}-${replace(each.key, "_", "-")}"
  # One year. Cloudflare emails before expiry; rotate by tainting this
  # resource, then update Doppler and the caller's store.
  duration = "8760h"
}

resource "cloudflare_zero_trust_access_policy" "machine" {
  for_each = local.machine_callers

  account_id = var.account_id
  name       = "ficium-${var.env}-${replace(each.key, "_", "-")}-token"
  decision   = "non_identity"
  include    = [{ service_token = { token_id = cloudflare_zero_trust_access_service_token.machine[each.key].id } }]
}

resource "cloudflare_zero_trust_access_application" "machine" {
  for_each = local.machine_callers

  account_id           = var.account_id
  name                 = "ficium-${var.env}-${replace(each.key, "_", "-")}"
  domain               = "${each.value.host}${each.value.path}"
  type                 = "self_hosted"
  session_duration     = "0s"
  app_launcher_visible = false
  # A machine without a valid token gets 401, not a login page.
  service_auth_401_redirect = true
  policies                  = [{ id = cloudflare_zero_trust_access_policy.machine[each.key].id, precedence = 1 }]
}

# Monitor: the e2e suite (ficium-infra) and the canary (ficium-portal-api) check
# the front ends from GitHub Actions. One token per environment, only while its
# front ends are closed (launched production is public), allowed:
#   - on the tester-gated front ends (whole host: pages and their API health), and
#   - on each admin host at /sso/login only, which just hands the browser to
#     Keycloak. The rest of the admin hosts stay staff-only; the admin APIs also
#     need a Keycloak staff session, which the token does not give.
locals {
  monitor = length(local.tester_gated) > 0
}

resource "cloudflare_zero_trust_access_service_token" "monitor" {
  count      = local.monitor ? 1 : 0
  account_id = var.account_id
  name       = "ficium-${var.env}-monitor"
  duration   = "8760h"
}

resource "cloudflare_zero_trust_access_policy" "monitor" {
  count      = local.monitor ? 1 : 0
  account_id = var.account_id
  name       = "ficium-${var.env}-monitor-token"
  decision   = "non_identity"
  include    = [{ service_token = { token_id = cloudflare_zero_trust_access_service_token.monitor[0].id } }]
}

resource "cloudflare_zero_trust_access_application" "admin_sso_login" {
  for_each = local.monitor ? local.staff_gated : {}

  account_id                = var.account_id
  name                      = "ficium-${var.env}-${each.key}-sso-login"
  domain                    = "${each.value}/sso/login"
  type                      = "self_hosted"
  session_duration          = "8h"
  app_launcher_visible      = false
  auto_redirect_to_identity = true
  allowed_idps              = local.otp_idps
  # Staff first, as on the rest of the host; the monitor token second.
  policies = [
    { id = cloudflare_zero_trust_access_policy.staff.id, precedence = 1 },
    { id = cloudflare_zero_trust_access_policy.monitor[0].id, precedence = 2 },
  ]
}
