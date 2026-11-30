# One environment (uat or prd): its Tunnel to Railway, the DNS records that
# point API hostnames at the Tunnel, and its Access applications.
#
# Zone-wide rulesets (WAF, rate limits, cache) are NOT here: Cloudflare allows
# one ruleset per phase per zone, so they live in ../../zone and cover every
# environment's hostnames.

terraform {
  required_providers {
    cloudflare = { source = "cloudflare/cloudflare" }
  }
}

module "names" {
  source = "../naming"
  env    = var.env
  banks  = var.banks
}

locals {
  apis = module.names.apis

  # Only hostnames that have an origin on Railway get a Tunnel route and a DNS
  # record. A service that does not exist yet (e.g. the borrower API while it
  # is still Vercel functions) is simply left out of var.origins.
  routed = { for k, h in local.apis : k => h if contains(keys(var.origins), k) }

  # Staff-only: the admin sites, in every environment.
  staff_gated = module.names.admin

  # Testers (staff + invited bank testers): the UAT frontends. Production
  # frontends are public.
  tester_gated = var.env == "prd" ? {} : module.names.frontends
}

# ---------------------------------------------------------------- Tunnel ---

resource "cloudflare_zero_trust_tunnel_cloudflared" "this" {
  account_id = var.account_id
  name       = "ficium-${var.env}"
  config_src = "cloudflare"
}

resource "cloudflare_zero_trust_tunnel_cloudflared_config" "this" {
  account_id = var.account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.this.id

  config = {
    ingress = concat(
      [for k, h in local.routed : {
        hostname = h
        service  = var.origins[k]
        # Plain HTTP is inside Railway's private network only; the public
        # leg (visitor to Cloudflare to cloudflared) is TLS end to end.
        origin_request = { connect_timeout = 10 }
      }],
      # Anything else that reaches the tunnel is refused.
      [{ service = "http_status:404" }],
    )
  }
}

data "cloudflare_zero_trust_tunnel_cloudflared_token" "this" {
  account_id = var.account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.this.id
}

resource "cloudflare_dns_record" "api" {
  for_each = local.routed

  zone_id = var.zone_id
  name    = each.value
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.this.id}.cfargotunnel.com"
  proxied = true
  ttl     = 1
  comment = "ficium-${var.env} ${each.key} via tunnel (terraform)"
}

# ---------------------------------------------------------------- Access ---

resource "cloudflare_zero_trust_access_policy" "staff" {
  account_id       = var.account_id
  name             = "ficium-${var.env}-staff"
  decision         = "allow"
  session_duration = var.env == "prd" ? "1h" : "8h"
  include          = [for e in var.staff_emails : { email = { email = e } }]
}

resource "cloudflare_zero_trust_access_policy" "testers" {
  count = length(local.tester_gated) > 0 ? 1 : 0

  account_id       = var.account_id
  name             = "ficium-${var.env}-testers"
  decision         = "allow"
  session_duration = "8h"
  include          = [for e in distinct(concat(var.staff_emails, var.tester_emails)) : { email = { email = e } }]
}

resource "cloudflare_zero_trust_access_application" "staff" {
  for_each = local.staff_gated

  account_id                = var.account_id
  name                      = "ficium-${var.env}-${each.key}"
  domain                    = each.value
  type                      = "self_hosted"
  session_duration          = var.env == "prd" ? "1h" : "8h"
  app_launcher_visible      = false
  auto_redirect_to_identity = true
  policies                  = [{ id = cloudflare_zero_trust_access_policy.staff.id, precedence = 1 }]
}

resource "cloudflare_zero_trust_access_application" "testers" {
  for_each = local.tester_gated

  account_id                = var.account_id
  name                      = "ficium-${var.env}-${each.key}"
  domain                    = each.value
  type                      = "self_hosted"
  session_duration          = "8h"
  app_launcher_visible      = false
  auto_redirect_to_identity = true
  policies                  = [{ id = cloudflare_zero_trust_access_policy.testers[0].id, precedence = 1 }]
}
