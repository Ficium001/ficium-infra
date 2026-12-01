# Account-wide Zero Trust login method, shared by UAT and production Access
# apps. Lives here (not in an environment stack) so tearing down one
# environment can never remove the other's sign-in.
resource "cloudflare_zero_trust_access_identity_provider" "otp" {
  account_id = var.account_id
  name       = "One-time PIN"
  type       = "onetimepin"
  config     = {}
}
