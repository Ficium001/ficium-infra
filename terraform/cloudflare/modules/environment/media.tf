# Public media (offer images) for this environment: an R2 bucket served on
# its own hostname, replacing Vercel Blob.
#
# Separate host from the apps on purpose: user-uploaded files never share an
# origin with code. The admin API writes with an R2 API token scoped to this
# bucket only (Object Read & Write), created by hand and kept in Doppler;
# Terraform never holds it. Objects are immutable (random names), so the
# CDN can cache them for a year.

resource "cloudflare_r2_bucket" "media" {
  account_id = var.account_id
  name       = "ficium-media-${var.env}"
  location   = "apac" # nearest to the Singapore services and Mauritius users
}

resource "cloudflare_r2_custom_domain" "media" {
  account_id  = var.account_id
  bucket_name = cloudflare_r2_bucket.media.name
  domain      = module.names.media
  zone_id     = var.zone_id
  enabled     = true
  min_tls     = "1.2"
}
