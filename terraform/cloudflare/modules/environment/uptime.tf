# Uptime: every minute Cloudflare asks each API for its health, from outside and the way a client
# reaches it, and emails staff when one stops answering and when it answers again.
#
# It replaces the scheduled GitHub workflow in ficium-portal-api (keepalive.yml): set to run every
# five minutes, GitHub ran it about every five hours. Needs the Pro plan, which covers ten checks.
#
# Only hosts anybody can reach: the front ends stand behind Access, which would answer instead.
#
# Two of the three do real work, because a page can answer while nothing behind it does: on
# 25 December 2026 Keycloak's database stopped, nobody could sign in, and its page said 200.
#   portal-api  the bank API and its database
#   sign-in     the portal API gets a token from Keycloak, which needs Keycloak's database
#   identity    Keycloak from outside, through the tunnel
locals {
  checks = {
    portal-api = { api = "portal_api", path = "/health/database" }
    sign-in    = { api = "portal_api", path = "/health/sign-in" }
    identity   = { api = "identity", path = "/realms/ficium/.well-known/openid-configuration" }
  }
  watched = {
    for name, c in local.checks : name => { host = module.names.apis[c.api], path = c.path }
    if contains(keys(var.origins), c.api)
  }
}

resource "cloudflare_healthcheck" "api" {
  for_each = local.watched

  zone_id     = var.zone_id
  name        = "ficium-${var.env}-${each.key}"
  description = "${each.value.host}${each.value.path} (terraform)"
  address     = each.value.host
  type        = "HTTPS"
  interval    = 60
  timeout     = 10
  retries     = 2
  # Two in a row either way, so a deploy that takes a few seconds wakes nobody.
  consecutive_fails     = 2
  consecutive_successes = 2
  # What Cloudflare picks when this is left out. Named, or every plan shows a change that is not one.
  check_regions = ["WNAM"]
  http_config = {
    method         = "GET"
    port           = 443
    path           = each.value.path
    expected_codes = ["200"]
  }
}

resource "cloudflare_notification_policy" "uptime" {
  account_id  = var.account_id
  name        = "ficium-${var.env}-uptime"
  description = "An API of ${var.env} stopped answering, or answers again (terraform)"
  alert_type  = "health_check_status_notification"
  enabled     = true
  filters = {
    health_check_id = [for h in cloudflare_healthcheck.api : h.id]
    status          = ["Unhealthy", "Healthy"]
  }
  mechanisms = { email = [for e in var.staff_emails : { id = e }] }
}
