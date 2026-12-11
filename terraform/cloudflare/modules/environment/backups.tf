# Off-site database backups for this environment (doc "Next", step 2): nightly, encrypted
# dumps of every database land here from .github/workflows/db-backup.yml.
#
# - Private: no custom domain, no public access. Written with an R2 API token scoped to this
#   bucket (Object Read & Write), created by hand and kept in GitHub secrets; Terraform never
#   holds it.
# - Every object is encrypted before it leaves the runner (age, public key only); this bucket
#   never sees plaintext, and the key that decrypts is not stored next to it.
# - Kept 35 days, then deleted by R2 itself.
resource "cloudflare_r2_bucket" "backups" {
  account_id = var.account_id
  name       = "ficium-backups-${var.env}"
  location   = "weur" # a different region from the databases (Singapore, Mumbai): off-site in place too
}

resource "cloudflare_r2_bucket_lifecycle" "backups" {
  account_id  = var.account_id
  bucket_name = cloudflare_r2_bucket.backups.name
  rules = [{
    id         = "expire-after-35-days"
    enabled    = true
    conditions = { prefix = "" }
    delete_objects_transition = {
      condition = { type = "Age", max_age = 35 * 24 * 3600 }
    }
  }]
}
