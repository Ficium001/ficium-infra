# Not secret. Who can open production before launch is reviewable here, in git.
account_id = "428ea87520c8e9e165626ee87159965c"
zone_id    = "40a4499699d2cd84796e07ccd8ffcf77"
banks      = [] # shared portal API serves every bank; add a key when a bank gets its own cell

# Railway private URLs in project ficium-prd. Ports: check each service's
# PORT. Leave out a service until it is deployed there.
origins = {
  borrower_api     = "http://ficium-api.railway.internal:8080"
  identity         = "http://ficium-identity.railway.internal:8080"
  admin_app_api    = "http://admin-app-api.railway.internal:8080"
  admin_portal_api = "http://admin-portal-api.railway.internal:8080"
  portal_api       = "http://ficium-portal-api.railway.internal:8000"
}

staff_emails  = ["kishan.jeebun@ficium.net"]
tester_emails = [] # pen testers, and a bank's people before launch

# false: the borrower app and the bank portal stay closed to everyone but staff and testers.
# Set to true, in its own pull request, on the day production opens.
launched = false
