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
#                    is tester-gated (not prd, where /api/keepalive is public).
#   app_db_jobs      App DB pg_cron/pg_net -> borrower API /api/integration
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
      app_db_jobs = { host = local.f["app"], path = "/api/integration" }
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
