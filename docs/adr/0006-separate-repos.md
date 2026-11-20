# 0006 — Repositories stay separate, with shared CI and a published contract

- Status: Accepted
- Date: 2026-11-20
- Decided by: KJ

## Context

Nine repositories under Ficium001, maintained by one developer. A monorepo
was considered for less duplication. Costs of the current split: CI drifting
between repos (Python 3.11 to 3.15 across workflows), and `@ficium/contract`
installed from GitHub with a token in the Vercel install step, while
`ficium-portal-api` installs it from a GitHub archive URL that returns 404
since `ficium-integration` became private (CI red on `main` since 17 Nov
2026; the image build uses the same requirements file).

## Decision

Keep separate repositories for segregation. Reduce the cost of the split:

- No repo needs a GitHub token at install time. `@ficium/contract` (npm) is
  published to GitHub Packages. `ficium_contract` (Python) is shipped as a
  built wheel vendored into each consuming repo, pinned by hash (GitHub
  Packages has no Python registry), so CI, Railway and on-prem builds install
  it offline.
- One set of reusable CI workflows referenced by every repo (secret scan,
  Semgrep, dependency audit, tests).
- One pinned Node and Python version across all repos and images.
- Replace personal access tokens with a GitHub App for automation.

## Consequences

- Clear ownership and access per repository.
- Cross-repo changes need coordinated PRs, ordered by the contract's
  compatibility rules (receivers ship support first).
