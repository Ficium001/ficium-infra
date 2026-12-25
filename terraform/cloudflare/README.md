# Cloudflare: ficium.net, UAT and production

Decision: [ADR 0007](../../docs/adr/0007-cloudflare-environments-ha.md).
Everything here is applied by Terraform (or OpenTofu). The only dashboard
work is the one-off bootstrap below.

| Stack | Owns | State key |
|---|---|---|
| `zone/` | Zone settings (TLS, HSTS, DNSSEC) and every zone ruleset: WAF, rate limits, cache | `cloudflare/zone.tfstate` |
| `envs/uat/` | UAT tunnel, API DNS records, Access apps | `cloudflare/uat.tfstate` |
| `envs/prd/` | Production tunnel, API DNS records, Access apps | `cloudflare/prd.tfstate` |

Hostnames are generated in `modules/naming` and nowhere else.

Frontends are deployed from each app repo with wrangler (static assets, no
code). The borrower app and admin Workers attach by **route**
(`app-uat.ficium.net/*`); Terraform creates their proxied CNAME to the Tunnel
and Worker-less routes for `/api/*` (and `/auth/*` on admin hosts), so those
paths reach the Tunnel, which routes by hostname and path. The portal Worker
uses a custom domain, which wrangler creates.

| Host | Worker serves | Tunnel serves |
|---|---|---|
| `app<sfx>` | the SPA | `/api/*` → borrower API |
| `admin-app<sfx>`, `admin-portal<sfx>` | the SPA | `/api/*` → that site's admin API, `/auth/*` → ficium-auth |
| `portal<sfx>` | the SPA (custom domain) | — |
| `identity<sfx>`, `portal-api<sfx>`, `<bank>-api<sfx>` | — | all of it |

Admin hosts are entirely behind Access, `/api` included. Before cutover,
the Supabase cron that calls the admin `outbox-dispatch` endpoint needs an
Access service token (or a path-scoped bypass); it has its own secret too.

## Bootstrap (KJ, once, about an hour)

1. **Cloudflare account** on `kishan.jeebun@ficium.net`, company card in Ficium
   Ltd's name. Turn on MFA with a security key or authenticator app before
   anything else.
2. **Registrar for ficium.net:** transfer lock and MFA on. Do not change the
   nameservers yet.
3. **Add the zone** `ficium.net` (Full setup). Let Cloudflare scan the DNS.
   Then compare every scanned record with the registrar's, especially MX,
   SPF (`TXT v=spf1`), DKIM (`resend._domainkey`) and DMARC (`_dmarc`), and
   set every existing record to **DNS only (grey cloud)**. Nothing gets
   proxied until UAT has been tested.
4. **Upgrade the zone to Pro.**
5. **Zero Trust:** pick a team name, turn on the One-time PIN login method.
6. **R2 bucket** `ficium-tfstate`, private. Create an R2 API token scoped to
   that bucket only (object read and write).
7. **API token for Terraform**, scoped to this account and zone only:
   Zone: Zone Settings, Zone, DNS, DNSSEC, Zone WAF, Cache Rules, Health
   Checks: Edit;
   Account: Cloudflare Tunnel, Access: Apps and Policies, Access: Service
   Tokens, Access: Organizations, Identity Providers, and Groups, Workers R2
   Storage, Workers Scripts, Zero Trust, Notifications: Edit. TTL 90 days.
8. Put both tokens in Doppler (`cloudflare-terraform` project):
   `CLOUDFLARE_API_TOKEN`, `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`
   (the R2 token pair). Never in this repo.
9. ~~Put the account id and zone id in the three `terraform.tfvars` files.~~
   Done: account `428ea875…`, zone `40a44996…` (identifiers, not secrets).
10. GitHub → ficium-infra → Settings → Environments: create `cloudflare-uat`
    and `cloudflare-prd`, each with `CLOUDFLARE_API_TOKEN`,
    `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`. Plans then run on every PR;
    apply from Actions → "Terraform plan / apply" → Run workflow.

## First apply

```sh
cd terraform/cloudflare/zone
cp backend.hcl.example backend.hcl   # fill in the account id
doppler run -p cloudflare-terraform -c prd -- terraform init -backend-config=backend.hcl
doppler run -p cloudflare-terraform -c prd -- terraform plan
```

Read the plan before applying. The zone is imported, never recreated. Apply
`zone/`, then `envs/uat/`. `envs/prd/` waits until UAT has passed testing.

After `envs/uat` is applied:

```sh
terraform output -raw tunnel_token | doppler secrets set TUNNEL_TOKEN -p ficium-tunnel -c uat
```

Then deploy `cloudflared` in Railway project `ficium-uat`
(`cloudflare/cloudflared:<pinned version> tunnel --no-autoupdate run`, token
from Doppler; 2 replicas in production), and turn off public networking on
every API service. Each FastAPI service must listen on `::`, because
Railway's private network is IPv6.

## Machine callers and media (after `envs/<env>` is applied)

Access protects whole admin hosts (and, outside production, the app host), so
schedulers get one **service token each**, valid for one path only
(`modules/environment/machine_access.tf`). Copy each value straight from
Terraform into its store; it never appears in a terminal or chat:

```sh
t() { terraform output -json machine_tokens | jq -r ".$1.$2"; }
# Supabase cron -> admin app API (App DB Vault; run the SQL in the Supabase SQL editor)
#   select vault.create_secret('<client_id>',     'admin_outbox_cf_access_id');
#   select vault.create_secret('<client_secret>', 'admin_outbox_cf_access_secret');
# GitHub Actions keepalive (repo Ficium001/ficium, UAT only)
t keepalive client_id     | gh secret set CF_ACCESS_CLIENT_ID     -R Ficium001/ficium
t keepalive client_secret | gh secret set CF_ACCESS_CLIENT_SECRET -R Ficium001/ficium
```

Offer images live in R2 bucket `ficium-media-<env>`, served at
`https://media<suffix>.ficium.net`. Create an R2 API token scoped to that
bucket (Object Read & Write) and put it in Doppler `ficium-admin` app config
as `R2_ACCESS_KEY_ID` / `R2_SECRET_ACCESS_KEY`, with `R2_ACCOUNT_ID`,
`R2_BUCKET` and `MEDIA_PUBLIC_URL`.

## Switching DNS to Cloudflare

Only after the zone plan applies cleanly and the records match:

1. Change the nameservers at the registrar to the two in
   `terraform output name_servers`. Reversible by switching them back.
2. Wait until `dig NS ficium.net` shows Cloudflare's, then send a test email
   through Resend and check SPF/DKIM/DMARC pass in the headers.
3. Add the DS record from `terraform output dnssec_ds` at the registrar.

## Rules

- No dashboard edits. A change made by hand is overwritten on the next apply.
- HSTS is one year (`hsts_max_age`, raised from one day on 12 Dec; the e2e suite
  requires at least six months). Preload stays off: it cannot be undone quickly.
- OWASP rules run on UAT first. Set `owasp_on_prd = true` once UAT has run a
  week without false blocks.
- The production stack is applied only from a reviewed `main` commit.
- Production starts closed: `launched = false` in `envs/prd/terraform.tfvars` keeps the borrower app and
  the bank portal behind Access, as in UAT. Opening it is one line, in its own pull request.
- Keycloak's address and the Access apps on its admin console are created here for every environment
  except UAT, where they were made by hand (`modules/environment/identity.tf`).
