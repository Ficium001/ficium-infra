# ficium.net: zone settings and every zone-level ruleset.
# One ruleset per phase per zone, so UAT and production hostnames are both
# covered here. Environment-specific resources live in ../envs/*.

module "prd" {
  source = "../modules/naming"
  env    = "prd"
  banks  = var.prd_banks
}

module "uat" {
  source = "../modules/naming"
  env    = "uat"
  banks  = var.uat_banks
}

locals {
  zone_id = cloudflare_zone.ficium.id

  api_hosts   = concat(values(module.prd.apis), values(module.uat.apis))
  app_hosts   = [module.prd.frontends["app"], module.uat.frontends["app"]]
  admin_hosts = concat(values(module.prd.admin), values(module.uat.admin))
  uat_hosts   = concat(values(module.uat.apis), values(module.uat.frontends), values(module.uat.admin))

  # Wirefilter set literal: {"a.ficium.net" "b.ficium.net"}
  api_set   = "{${join(" ", [for h in local.api_hosts : "\"${h}\""])}}"
  app_set   = "{${join(" ", [for h in local.app_hosts : "\"${h}\""])}}"
  admin_set = "{${join(" ", [for h in local.admin_hosts : "\"${h}\""])}}"
  owasp_set = "{${join(" ", [for h in(var.owasp_on_prd ? concat(local.uat_hosts, values(module.prd.apis), values(module.prd.frontends), values(module.prd.admin)) : local.uat_hosts) : "\"${h}\""])}}"

  # Keycloak (sign-in for banks and staff, ADR 0008).
  identity_set = "{\"${module.prd.apis["identity"]}\" \"${module.uat.apis["identity"]}\"}"
}

# The zone is created by hand in the bootstrap (so Cloudflare's DNS scan can
# copy the existing records, including Resend's), then adopted here.
import {
  to = cloudflare_zone.ficium
  id = var.zone_id
}

resource "cloudflare_zone" "ficium" {
  account = { id = var.account_id }
  name    = "ficium.net"
  type    = "full"
}

# ------------------------------------------------------------- settings ---

locals {
  zone_settings = {
    ssl                      = "strict" # Full (strict): origin cert always verified
    min_tls_version          = "1.2"
    tls_1_3                  = "on"
    always_use_https         = "on"
    automatic_https_rewrites = "on"
    browser_check            = "on"
    "0rtt"                   = "off" # 0-RTT data is replayable; never for a fintech API
    opportunistic_encryption = "on"
  }
}

resource "cloudflare_zone_setting" "this" {
  for_each   = local.zone_settings
  zone_id    = local.zone_id
  setting_id = each.key
  value      = each.value
}

resource "cloudflare_zone_setting" "hsts" {
  zone_id    = local.zone_id
  setting_id = "security_header"
  value = {
    strict_transport_security = {
      enabled            = true
      max_age            = var.hsts_max_age
      include_subdomains = true
      preload            = false
      nosniff            = true
    }
  }
}

resource "cloudflare_zone_dnssec" "this" {
  zone_id = local.zone_id
  status  = "active"
}
