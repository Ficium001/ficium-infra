variable "account_id" {
  type = string
}

variable "zone_id" {
  description = "ficium.net zone id, from the dashboard after the bootstrap."
  type        = string
}

variable "prd_banks" {
  type    = list(string)
  default = []
}

variable "uat_banks" {
  type    = list(string)
  default = []
}

variable "hsts_max_age" {
  description = "One year (raised 12 Dec: every subdomain HTTPS-only; it had been a year by hand before). Preload stays off."
  type        = number
  default     = 31536000
}

variable "owasp_on_prd" {
  description = "Extend the OWASP ruleset to production hostnames."
  type        = bool
  default     = false
}

variable "auth_requests_per_10s" {
  type    = number
  default = 10
}

variable "otp_requests_per_10s" {
  type    = number
  default = 5
}
