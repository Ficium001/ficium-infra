# Hostname scheme from ADR 0007: one level below ficium.net, hyphenated, so
# the free Universal SSL certificate covers every name. Production has no
# suffix; other environments append "-<env>". Used by zone/ and envs/* so the
# names are defined once.

variable "env" {
  description = "Environment: prd, uat (dr later)."
  type        = string
  validation {
    condition     = contains(["prd", "uat", "dr"], var.env)
    error_message = "env must be prd, uat or dr."
  }
}

variable "domain" {
  type    = string
  default = "ficium.net"
}

variable "banks" {
  description = "Banks with their OWN cell (API + database), e.g. [\"mcb\"]. Each gets <bank>-api<suffix>. Empty while every bank is served by the shared portal API."
  type        = list(string)
  default     = []
  validation {
    condition     = alltrue([for b in var.banks : can(regex("^[a-z][a-z0-9]{1,15}$", b))])
    error_message = "Bank keys are lowercase letters and digits, 2-16 chars."
  }
}

locals {
  suffix = var.env == "prd" ? "" : "-${var.env}"
  host   = { for k in ["app", "portal", "admin-app", "admin-portal", "auth", "portal-api", "media", "identity"] : k => "${k}${local.suffix}.${var.domain}" }
}

output "frontends" {
  description = "Static sites on Workers. app also serves the borrower API at /api/* (same origin)."
  value = {
    app    = local.host["app"]
    portal = local.host["portal"]
  }
}

output "admin" {
  description = "Admin sites: always behind Cloudflare Access. /api/* and /auth/* go to the admin API and ficium-auth."
  value = {
    admin_app    = local.host["admin-app"]
    admin_portal = local.host["admin-portal"]
  }
}

output "apis" {
  description = "API-only hostnames, reached through the Tunnel. Never cached."
  value = merge(
    # portal_api: the shared institution API serving every bank until banks
    # move to their own cells; cell_<bank>: one per bank once they do.
    # identity: Keycloak (ADR 0008); its admin console is behind Cloudflare Access.
    { auth = local.host["auth"], portal_api = local.host["portal-api"], identity = local.host["identity"] },
    { for b in var.banks : "cell_${b}" => "${b}-api${local.suffix}.${var.domain}" },
  )
}

output "media" {
  description = "Public media (offer images) from this environment's R2 bucket. No code is ever served here."
  value       = local.host["media"]
}
