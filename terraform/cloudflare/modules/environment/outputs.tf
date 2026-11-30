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
