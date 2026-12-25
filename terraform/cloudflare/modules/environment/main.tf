# One environment (uat or prd): its Tunnel to Railway, the DNS records and
# Worker route exclusions that send API traffic through it, and its Access
# applications.
#
# Pages and their APIs share an origin: app<suffix>.ficium.net/api/* goes to
# the borrower API, and admin-*<suffix>.ficium.net/api/* goes to that site's
# admin API. Sign-in is Keycloak on identity<suffix> (ficium-auth retired
# 11 Dec 2026). The static Worker is attached by route
# (in each app repo's wrangler.jsonc); the exclusions below let those paths
# fall through to the Tunnel. No CORS, CSP stays 'self'.
#
# Zone-wide rulesets (WAF, rate limits, cache) are NOT here: Cloudflare allows
# one ruleset per phase per zone, so they live in ../../zone.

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
  f = module.names.frontends
  a = module.names.admin

  # Every path the Tunnel serves: hostname, optional path regex, origin key.
  candidate_ingress = concat(
    [
      { hostname = module.names.apis["portal_api"], path = null, origin = "portal_api" },
    ],
    [for b in var.banks : { hostname = module.names.apis["cell_${b}"], path = null, origin = "cell_${b}" }],
    [
      { hostname = local.f["app"], path = "^/api/", origin = "borrower_api" },
      { hostname = local.a["admin_app"], path = "^/api/", origin = "admin_app_api" },
      { hostname = local.a["admin_portal"], path = "^/api/", origin = "admin_portal_api" },
      # Keycloak (ADR 0008), last as on the live tunnel: added by hand on 7 Dec, now in code so an apply keeps it.
      { hostname = module.names.apis["identity"], path = null, origin = "identity" },
    ],
  )

  # Only what has an origin on Railway is routed. A service that does not
  # exist yet is simply left out of var.origins.
  ingress = [for r in local.candidate_ingress : r if contains(keys(var.origins), r.origin)]

  # UAT's sign-in record and its Access apps were made by hand on 7 Dec: creating
  # them again would fail, so there only the tunnel route is managed (import them
  # before removing this exception). Everywhere else they are created here (identity.tf).
  owns_identity = var.env != "uat" && contains(keys(var.origins), "identity")

  # One proxied CNAME to the tunnel per hostname. For app/admin hosts the
  # static Worker's route sits on top of it.
  tunnel_hosts = toset([for r in local.ingress : r.hostname if r.origin != "identity" || local.owns_identity])

  # "^/api/" -> "app-uat.ficium.net/api/*": routes with no Worker.
  bypass_routes = { for r in local.ingress : "${r.hostname}${trimprefix(r.path, "^")}*" => r if r.path != null }

  staff_gated = local.a
  # The front ends open to everyone only in production, and only once it is launched.
  tester_gated = var.env == "prd" && var.launched ? {} : local.f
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
      [for r in local.ingress : {
        hostname = r.hostname
        path     = r.path
        service  = var.origins[r.origin]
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

resource "cloudflare_dns_record" "tunnel" {
  for_each = local.tunnel_hosts

  zone_id = var.zone_id
  name    = each.value
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.this.id}.cfargotunnel.com"
  proxied = true
  ttl     = 1
  comment = "ficium-${var.env} via tunnel (terraform)"
}

# Routes with no Worker: these paths skip the static Worker and reach the
# Tunnel. The Worker's own route (host/*) is set by wrangler.
resource "cloudflare_workers_route" "bypass" {
  for_each = local.bypass_routes

  zone_id = var.zone_id
  pattern = each.key
}

# ---------------------------------------------------------------- Access ---

resource "cloudflare_zero_trust_access_policy" "staff" {
  account_id       = var.account_id
  name             = "ficium-${var.env}-staff"
  decision         = "allow"
  session_duration = var.env == "prd" ? "1h" : "8h"
  include          = [for e in var.staff_emails : { email = { email = e } }]
}

# Testers (UAT, and production until it is launched) sign in with the email PIN once a week. The site
# stays closed to anyone not on the list; never use a Bypass policy for convenience: it opens
# the whole host to the internet. Admin hosts keep 8h (1h in production).
locals {
  tester_session = "168h"
}

resource "cloudflare_zero_trust_access_policy" "testers" {
  count = length(local.tester_gated) > 0 ? 1 : 0

  account_id       = var.account_id
  name             = "ficium-${var.env}-testers"
  decision         = "allow"
  session_duration = local.tester_session
  include          = [for e in distinct(concat(var.staff_emails, var.tester_emails)) : { email = { email = e } }]
}

# Access covers the whole admin host, /api included: the admin API is
# reached only by staff who passed Access.
# Sign-in is One-time PIN only. Without an explicit list Cloudflare chooses
# the login method itself, which sent visitors to the Cloudflare dashboard
# login. The PIN method is account-wide and created once in Zero Trust.
data "cloudflare_zero_trust_access_identity_providers" "all" {
  account_id = var.account_id
}

locals {
  otp_idps = [for p in data.cloudflare_zero_trust_access_identity_providers.all.result : p.id if p.type == "onetimepin"]
}

resource "terraform_data" "otp_required" {
  input = local.otp_idps
  lifecycle {
    precondition {
      condition     = length(local.otp_idps) == 1
      error_message = "Add One-time PIN under Zero Trust > Settings > Authentication > Login methods."
    }
  }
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
  allowed_idps              = local.otp_idps
  policies                  = [{ id = cloudflare_zero_trust_access_policy.staff.id, precedence = 1 }]
}

resource "cloudflare_zero_trust_access_application" "testers" {
  for_each = local.tester_gated

  account_id                = var.account_id
  name                      = "ficium-${var.env}-${each.key}"
  domain                    = each.value
  type                      = "self_hosted"
  session_duration          = local.tester_session
  app_launcher_visible      = false
  auto_redirect_to_identity = true
  allowed_idps              = local.otp_idps
  policies = concat(
    [{ id = cloudflare_zero_trust_access_policy.testers[0].id, precedence = 1 }],
    local.monitor ? [{ id = cloudflare_zero_trust_access_policy.monitor[0].id, precedence = 2 }] : [],
  )
}
