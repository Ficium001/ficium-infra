variable "account_id" {
  type = string
}

variable "zone_id" {
  description = "ficium.net zone id, from the dashboard after the bootstrap."
  type        = string
}

variable "prd_banks" {
  type    = list(string)
  default = ["mcb"]
}

variable "uat_banks" {
  type    = list(string)
  default = ["mcb"]
}

variable "hsts_max_age" {
  description = "Start at one day; raise to 31536000 once every subdomain is confirmed HTTPS-only."
  type        = number
  default     = 86400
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
