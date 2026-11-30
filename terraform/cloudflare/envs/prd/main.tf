module "env" {
  source = "../../modules/environment"

  account_id = var.account_id
  zone_id    = var.zone_id
  env        = "prd"
  banks      = var.banks

  origins       = var.origins
  staff_emails  = var.staff_emails
  tester_emails = var.tester_emails
}

variable "account_id" { type = string }
variable "zone_id" { type = string }
variable "banks" { type = list(string) }
variable "origins" { type = map(string) }
variable "staff_emails" { type = list(string) }
variable "tester_emails" {
  type    = list(string)
  default = []
}

output "tunnel_id" { value = module.env.tunnel_id }
output "routed_hostnames" { value = module.env.routed_hostnames }
output "tunnel_token" {
  value     = module.env.tunnel_token
  sensitive = true
}
