output "tunnel_id" {
  value = cloudflare_zero_trust_tunnel_cloudflared.this.id
}

output "tunnel_token" {
  description = "Put in Doppler as TUNNEL_TOKEN for this environment's cloudflared service, then never print it."
  value       = data.cloudflare_zero_trust_tunnel_cloudflared_token.this.token
  sensitive   = true
}

output "ingress" {
  description = "What the Tunnel serves: hostname, path, origin."
  value       = local.ingress
}

output "media_host" {
  description = "Public hostname of this environment's media bucket (MEDIA_PUBLIC_URL = https://<this>)."
  value       = module.names.media
}

output "media_bucket" {
  value = cloudflare_r2_bucket.media.name
}

output "machine_tokens" {
  description = "Access service tokens per machine caller: { name = { client_id, client_secret } }. Copy into Doppler and the caller's store; never print."
  value = { for k, t in cloudflare_zero_trust_access_service_token.machine : k => {
    client_id     = t.client_id
    client_secret = t.client_secret
  } }
  sensitive = true
}

output "backups_bucket" {
  description = "Private R2 bucket for nightly encrypted database dumps"
  value       = cloudflare_r2_bucket.backups.name
}

output "monitor_token" {
  description = "Access service token for the e2e suite and the canary (UAT, and production until it is launched): { client_id, client_secret }. Copy into Doppler ficium-monitor; never print."
  value = length(cloudflare_zero_trust_access_service_token.monitor) == 0 ? null : {
    client_id     = cloudflare_zero_trust_access_service_token.monitor[0].client_id
    client_secret = cloudflare_zero_trust_access_service_token.monitor[0].client_secret
  }
  sensitive = true
}
