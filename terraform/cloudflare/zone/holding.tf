# ficium.net and www: a static holding page on a Worker, until production serves the apex.
# Replaced when the production frontend takes ficium.net (delete this file then).
# The custom domains create their own DNS records: any old record for ficium.net or
# www.ficium.net (e.g. the former Vercel ones) must be deleted first, or the apply fails.

resource "cloudflare_workers_script" "holding" {
  account_id         = var.account_id
  script_name        = "ficium-holding"
  content            = file("${path.module}/holding/worker.js")
  main_module        = "worker.js"
  compatibility_date = "2026-12-01"
}

resource "cloudflare_workers_custom_domain" "holding" {
  for_each = toset(["ficium.net", "www.ficium.net"])

  account_id = var.account_id
  zone_id    = local.zone_id
  hostname   = each.value
  service    = cloudflare_workers_script.holding.script_name
}
