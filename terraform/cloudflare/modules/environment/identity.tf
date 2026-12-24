# Keycloak's address (ADR 0008). People sign in on the bank and staff realms, so those stay open to
# the internet. The admin console and the master realm are for staff only, behind Access.
#
# One application per path, never one without a path: that would close sign-in to every bank.
# ficium-identity's scripts/verify.sh checks both (EXPECT_ACCESS=1).
resource "cloudflare_zero_trust_access_application" "identity_admin" {
  for_each = local.owns_identity ? {
    console = "admin"
    master  = "realms/master/*" # a two-level path needs the /*, or only the exact path is covered
  } : {}

  account_id                = var.account_id
  name                      = "ficium-${var.env}-identity-${each.key}"
  domain                    = "${module.names.apis["identity"]}/${each.value}"
  type                      = "self_hosted"
  session_duration          = var.env == "prd" ? "1h" : "8h"
  app_launcher_visible      = false
  auto_redirect_to_identity = true
  allowed_idps              = local.otp_idps
  policies                  = [{ id = cloudflare_zero_trust_access_policy.staff.id, precedence = 1 }]
}
