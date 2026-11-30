output "name_servers" {
  description = "Set these at the registrar (bootstrap step 6)."
  value       = cloudflare_zone.ficium.name_servers
}

output "dnssec_ds" {
  description = "DS record to add at the registrar once DNS is on Cloudflare."
  value       = cloudflare_zone_dnssec.this.ds
}
