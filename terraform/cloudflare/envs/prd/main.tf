module "env" {
  source = "../../modules/environment"

  account_id = var.account_id
  zone_id    = var.zone_id
  env        = "prd"
  banks      = var.banks

  origins       = var.origins
  staff_emails  = var.staff_emails
  tester_emails = var.tester_emails
  launched      = var.launched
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
variable "launched" { type = bool }

output "tunnel_id" { value = module.env.tunnel_id }
output "ingress" { value = module.env.ingress }
output "tunnel_token" {
  value     = module.env.tunnel_token
  sensitive = true
}
output "media_host" { value = module.env.media_host }
output "media_bucket" { value = module.env.media_bucket }
output "backups_bucket" { value = module.env.backups_bucket }
output "machine_tokens" {
  value     = module.env.machine_tokens
  sensitive = true
}

output "monitor_token" {
  value     = module.env.monitor_token
  sensitive = true
}
