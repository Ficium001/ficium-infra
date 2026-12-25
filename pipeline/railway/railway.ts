/**
 * Railway as code: how each server runs, in every environment. deploy.py applies it, for one
 * component at a time and with the build to run:
 *
 *   TARGET     uat | production
 *   COMPONENT  whose servers these are; no other server is read or changed
 *   IMAGE      the build, by digest
 *   REGISTRY_USER, GHCR_READ_TOKEN   how Railway downloads it
 *
 * Variables are Doppler's: this file never reads or writes them.
 */
import { defineRailway, image, project, service } from "railway/iac";

type Target = "uat" | "production";
interface Server {
  /** Asked on the port in the server's PORT variable, which it must listen on. */
  health: string;
  /** Seconds a new version has to answer it. */
  healthWithin?: number;
  copies: Record<Target, number>;
}

/**
 * The Railway project of each environment. Pinned, so a key of one environment can never deploy to
 * the other. Production is added here when its project exists.
 */
const PROJECTS: Partial<Record<Target, string>> = {
  uat: "1a858802-2f5b-4def-b349-1a9abfcfd528",
};

const SERVERS: Record<string, Record<string, Server>> = {
  "ficium-admin": {
    "admin-app-api": { health: "/healthz", copies: { uat: 1, production: 2 } },
    "admin-portal-api": { health: "/healthz", copies: { uat: 1, production: 2 } },
  },
  ficium: {
    "ficium-api": { health: "/healthz", copies: { uat: 1, production: 2 } },
  },
  "ficium-portal-api": {
    // Two copies once rate limits are shared (its app/core/ratelimit.py): each now counts on its own.
    "ficium-portal-api": { health: "/health", copies: { uat: 1, production: 1 } },
  },
  "ficium-identity": {
    // Keycloak runs as one node (KC_CACHE=local) and takes its time to start.
    "ficium-identity": { health: "/health/ready", healthWithin: 180, copies: { uat: 1, production: 1 } },
  },
};

const SINGAPORE = "asia-southeast1-eqsg3a";

function given(name: string): string {
  const value = process.env[name];
  if (!value) throw new Error(`${name} is not set`);
  return value;
}

const target = given("TARGET") as Target;
const component = given("COMPONENT");
const build = given("IMAGE");
const registry = { username: given("REGISTRY_USER"), password: given("GHCR_READ_TOKEN") };

const id = PROJECTS[target];
if (!id) throw new Error(`${target} has no Railway project yet (PROJECTS in pipeline/railway/railway.ts)`);
const servers = SERVERS[component];
if (!servers) throw new Error(`${component} has no servers in pipeline/railway/railway.ts`);

/** Railway records which component owns which server, and refuses a change by another. */
export const partial = component;

export default defineRailway(() =>
  project("ficium", {
    id,
    variables: { managed: false },
    resources: Object.entries(servers).map(([name, server]) =>
      service(name, {
        source: image(build),
        healthcheck: server.health,
        healthcheckTimeout: server.healthWithin ?? 30,
        replicas: { [SINGAPORE]: server.copies[target] },
        deploy: {
          registryCredentials: registry,
          restartPolicyType: "ON_FAILURE",
          restartPolicyMaxRetries: 5,
          // The old version keeps serving for 20 s after the new one is healthy, then has 25 s to finish.
          overlapSeconds: 20,
          drainingSeconds: 25,
        },
      }),
    ),
  }),
);
