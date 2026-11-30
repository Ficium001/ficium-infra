# Managed WAF. The Cloudflare Managed Ruleset is on for every hostname. The
# OWASP Core Ruleset blocks by anomaly score, which can trip on legitimate
# JSON (free-text request purposes, document names), so it starts on UAT
# only. Turn on owasp_on_prd once UAT has run clean for a week.
resource "cloudflare_ruleset" "waf_managed" {
  zone_id = local.zone_id
  name    = "ficium managed WAF"
  kind    = "zone"
  phase   = "http_request_firewall_managed"

  rules = [
    {
      description       = "Cloudflare Managed Ruleset, all hostnames"
      expression        = "true"
      action            = "execute"
      action_parameters = { id = "efb7b8c949ac4650a09736fc376e9aee" }
      enabled           = true
    },
    {
      description       = "OWASP Core Ruleset (UAT first; prd when owasp_on_prd)"
      expression        = "http.host in ${local.owasp_set}"
      action            = "execute"
      action_parameters = { id = "4814384a9e5d4991b9815dcfc25d2f1f" }
      enabled           = true
    },
  ]
}

# Rate limits. Pro allows two rules, so they guard the two places a password
# or a one-time code can be guessed. ficium-auth keeps its own lockout; this
# is the outer lock.
resource "cloudflare_ruleset" "ratelimit" {
  zone_id = local.zone_id
  name    = "ficium rate limits"
  kind    = "zone"
  phase   = "http_ratelimit"

  rules = [
    {
      description = "ficium-auth: every POST (sign-in, MFA, reset), direct or via an admin host's /auth, per IP"
      expression  = "http.request.method eq \"POST\" and (http.host in ${local.auth_set} or (http.host in ${local.admin_set} and starts_with(http.request.uri.path, \"/auth/\")))"
      action      = "block"
      enabled     = true
      ratelimit = {
        characteristics     = ["cf.colo.id", "ip.src"]
        period              = 10
        requests_per_period = var.auth_requests_per_10s
        mitigation_timeout  = 10
      }
    },
    {
      description = "Borrower API OTP send/verify (app host /api, path or query), per IP"
      expression  = "http.host in ${local.app_set} and starts_with(http.request.uri.path, \"/api/\") and lower(http.request.uri) contains \"otp\""
      action      = "block"
      enabled     = true
      ratelimit = {
        characteristics     = ["cf.colo.id", "ip.src"]
        period              = 10
        requests_per_period = var.otp_requests_per_10s
        mitigation_timeout  = 10
      }
    },
  ]
}

# Never cache an API response: a cached response can be served to another
# user. Belt and braces: the APIs also send Cache-Control: no-store.
resource "cloudflare_ruleset" "cache" {
  zone_id = local.zone_id
  name    = "ficium cache rules"
  kind    = "zone"
  phase   = "http_request_cache_settings"

  rules = [
    {
      description       = "Bypass cache on every API hostname and every /api/ or /auth/ path"
      expression        = "http.host in ${local.api_set} or starts_with(http.request.uri.path, \"/api/\") or starts_with(http.request.uri.path, \"/auth/\")"
      action            = "set_cache_settings"
      action_parameters = { cache = false }
      enabled           = true
    },
  ]
}
