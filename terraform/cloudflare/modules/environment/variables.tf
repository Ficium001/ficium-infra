variable "account_id" {
  description = "Cloudflare account id (not secret)."
  type        = string
}

variable "zone_id" {
  description = "Zone id of ficium.net (not secret)."
  type        = string
}

variable "env" {
  type = string
}

variable "banks" {
  description = "Bank cells in this environment, e.g. [\"mcb\"]."
  type        = list(string)
  default     = []
}

variable "origins" {
  description = <<-EOT
    Origin key to its Railway private URL. Keys: borrower_api, identity,
    portal_api, admin_app_api, admin_portal_api, cell_<bank>. Leave out what is not
    deployed yet. e.g. { identity = "http://ficium-identity.railway.internal:8080" }.
    Services must listen on "::" (Railway private networking is IPv6).
  EOT
  type        = map(string)
  validation {
    condition     = alltrue([for k in keys(var.origins) : can(regex("^(borrower_api|identity|portal_api|admin_app_api|admin_portal_api|cell_[a-z][a-z0-9]{1,15})$", k))])
    error_message = "Unknown origin key. Use borrower_api, identity, portal_api, admin_app_api, admin_portal_api or cell_<bank>."
  }
  validation {
    condition     = alltrue([for u in values(var.origins) : can(regex("^http://[a-z0-9-]+\\.railway\\.internal:[0-9]+$", u))])
    error_message = "Origins must be Railway private URLs: http://<service>.railway.internal:<port>."
  }
  validation {
    condition     = contains(keys(var.origins), "identity")
    error_message = "identity is missing: without Keycloak's address nobody can sign in to this environment."
  }
}

variable "staff_emails" {
  description = "Ficium staff allowed through Access to the admin sites."
  type        = list(string)
  validation {
    condition     = length(var.staff_emails) > 0
    error_message = "At least one staff email is required, or the admin sites lock everyone out."
  }
}

variable "tester_emails" {
  description = "Invited testers (e.g. MCB, the pen testers). Ignored in production once it is launched."
  type        = list(string)
  default     = []
}

variable "launched" {
  description = "Production only: true opens the borrower app and the bank portal to everyone. Until then only staff and testers get past Access, as in UAT."
  type        = bool
  default     = false
}
