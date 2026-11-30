terraform {
  required_version = ">= 1.10"

  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.13"
    }
  }

  # State lives in a private R2 bucket; see ../../README.md. Run
  # `terraform init -backend-config=backend.hcl`. State contains the tunnel
  # token, so the bucket is private and the R2 key is scoped to it alone.
  backend "s3" {}
}

# Reads CLOUDFLARE_API_TOKEN from the environment (Doppler / CI secret).
provider "cloudflare" {}
