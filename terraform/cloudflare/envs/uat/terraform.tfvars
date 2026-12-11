# Not secret. Who can open UAT is reviewable here, in git.
account_id = "428ea87520c8e9e165626ee87159965c"
zone_id    = "40a4499699d2cd84796e07ccd8ffcf77"
banks      = [] # shared portal API serves every bank; add a key when a bank gets its own cell

# Railway private URLs. UAT is the existing Singapore project
# (cheerful-fascination, to be renamed ficium-uat), which already runs
# ficium-auth and ficium-portal-api against today's databases. Ports are
# what each service listens on: FastAPI services 8000, Node services 8080.
origins = {
  borrower_api     = "http://ficium-api.railway.internal:8080"
  auth             = "http://ficium-auth.railway.internal:8000"
  identity         = "http://ficium-identity.railway.internal:8080"
  admin_app_api    = "http://admin-app-api.railway.internal:8080"
  admin_portal_api = "http://admin-portal-api.railway.internal:8080"
  portal_api       = "http://ficium-portal-api.railway.internal:8000"
}

staff_emails  = ["kishan.jeebun@ficium.net"]
tester_emails = ["kishanjeebun@ymail.com"] # KJ's test bank user (added by hand 8 Dec); MCB testers when invited
