# Not secret. Who can open UAT is reviewable here, in git.
account_id = "REPLACE_cloudflare_account_id"
zone_id    = "REPLACE_ficium_net_zone_id"
banks      = ["mcb"]

# Railway private URLs in project ficium-uat. Ports: check each service's
# PORT. The borrower API ("api") is added once it exists on Railway.
origins = {
  auth     = "http://ficium-auth.railway.internal:8080"
  cell_mcb = "http://ficium-portal-api.railway.internal:8080"
}

staff_emails  = ["kishan.jeebun@ficium.net"]
tester_emails = [] # MCB testers, added when invited
