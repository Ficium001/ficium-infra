# Uptime: every minute Cloudflare asks each API for its health, from outside and the way a client
# reaches it, and emails staff when one stops answering and when it answers again.
#
# It replaces the scheduled GitHub workflow in ficium-portal-api (keepalive.yml): set to run every
# five minutes, GitHub ran it about every five hours. Needs the Pro plan, which covers ten checks.
#
# Only hosts anybody can reach: the front ends stand behind Access, which would answer instead.
locals {
  watched = {
    for name, r in { portal-api = "portal_api", identity = "identity" } : name => module.names.apis[r]
    if contains(keys(var.origins), r)
  }
  health_path = { portal-api = "/health", identity = "/realms/ficium/.well-known/openid-configuration" }
}

resource "cloudflare_healthcheck" "api" {
  for_each = local.watched

  zone_id     = var.zone_id
  name        = "ficium-${var.env}-${each.key}"
  description = "${each.value}${local.health_path[each.key]} (terraform)"
  address     = each.value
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
    path           = local.health_path[each.key]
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
