# Not secret. Who can open UAT is reviewable here, in git.
account_id = "428ea87520c8e9e165626ee87159965c"
zone_id    = "40a4499699d2cd84796e07ccd8ffcf77"
banks      = [] # shared portal API serves every bank; add a key when a bank gets its own cell

# Railway private URLs in project ficium-prd. Ports: check each service's
# PORT. Leave out a service until it is deployed there.
origins = {
  borrower_api     = "http://ficium-api.railway.internal:8080"
  auth             = "http://ficium-auth.railway.internal:8080"
  admin_app_api    = "http://admin-app-api.railway.internal:8080"
  admin_portal_api = "http://admin-portal-api.railway.internal:8080"
  portal_api       = "http://ficium-portal-api.railway.internal:8000"
}

staff_emails = ["kishan.jeebun@ficium.net"]
# Production frontends are public: no tester list.
