# The Deterministic gate split (devops/ci-speed, 22 Dec 2026)

## Why

Specrew CI ran its Deterministic gate as one job of about 60 steps, after Lint, with the Contract lane after it. A push
waited 36 to 47 minutes; the gate alone took 29 to 38 (Specrew CI 50919770093 on this branch, 50971331339 on 207). Its
three long steps were the F-198 honesty registry (701 to 912 s), the census script suites (424 to 578 s) and the
bootstrap suite (251 to 318 s). The setup steps took about 30 s. The user's word, relayed by the reviewer session,
between 11:30 and 11:40 on 22 Dec 2026: "Split it, bring to 207 now".

## What changed

`specrew-ci.yml` only. The gate's steps run in four parts at once, and none of them, nor the Contract lane, waits for
Lint:

- **Deterministic gate - honesty registry:** the F-198 registry and the upload of its timing record. Job bound 60 min,
  step bound 30 min, as before.
- **Deterministic gate - census script suites:** the step "Integration - script suites no lane ran before the test
  census (F-206 T015)". Job bound 30 min; the step keeps its 20.
- **Deterministic gate - bootstrap suite:** the step "Bootstrap suite (F-174 ...)". Job bound 20 min.
- **Deterministic gate - workshop, structural and integration steps:** the other 48 steps, in their old order. Job bound
  30 min.
- **Deterministic gate:** needs the four parts, runs always, and is green only when all four succeeded. A failed,
  cancelled or skipped part, or a part missing from its needs, turns it red. It keeps the name that branch protection
  requires (`Lint`, `Deterministic gate`, `Contract lane` and `test` are required on main; the protection settings were
  read, not changed).
- **Contract lane:** no longer needs the gate. It used none of the gate's output and has its own checkout and installs.

Each part starts with the old gate's seven setup steps, copied unchanged: checkout with full history, Node 24,
markdownlint-cli, uv, the specify CLI, the squad CLI pair and its health check. So every step runs on the same tools as
before. The honesty registry's split into shards was not needed. The registry runner has no shard switch, the 207 patch
must be the workflow alone, and the registry measured 11.7 to 15.2 min alone, inside the 17-minute target. Later the
same day the registry became the longest part and was sharded after all; see `honesty-registry-shards.md`.

## How the same tests are proved to run

A comparison script (kept by the crew outside the repository) reads the old and the new workflow. A step is its text
without comment and blank lines. It checks that:

- each part starts with the old seven setup steps, unchanged;
- the parts' other steps together equal the old gate's 52 test steps, each once, and each part keeps their old order;
- the 74 suite-file mentions in the run lines are the same, each as often as before;
- the aggregator needs exactly the four parts, runs always and runs no test;
- every other job is unchanged, apart from the Contract lane's `needs:` line.

It passes on this change. It fails, as it should, on three planted faults: a dropped step, a step copied into a
second part, and a part missing from the aggregator's needs. The workflow parses as YAML, and the aggregator's script
was run on three inputs: all four parts green (exit 0); one failed, one cancelled and one skipped (exit 1); and one
part only (exit 1). The small suites that read this workflow pass on it: ci-registry-lane-tooling 4 of 4,
release-script-refuses-unasked-publish 12 of 12, every-suite-is-named-by-a-lane, tier2-dry-run-ci, squad-install-pair
and github-actions-node-runtime-pins.

## Step mapping

Numbers are the old gate's steps, setup included.

| Old step | Name | New job (Deterministic gate - ...) |
| --- | --- | --- |
| 1 | Checkout code | every part (setup) |
| 2 | Setup Node.js | every part (setup) |
| 3 | Install markdownlint-cli | every part (setup) |
| 4 | Setup uv | every part (setup) |
| 5 | Install specify CLI | every part (setup) |
| 6 | Install squad CLI | every part (setup) |
| 7 | Check squad CLI health | every part (setup) |
| 8 | F-198 honesty regression suite (NFR-007) | honesty registry |
| 9 | Upload the F-198 registry timing record | honesty registry |
| 10 | Workshop lens order - parity (index.yml is the one order; FR-001/FR-005) | workshop, structural and integration steps |
| 11 | Workshop lens order - agent-led workshop replay | workshop, structural and integration steps |
| 12 | Workshop lens order - agenda vocabulary (skill copies + agenda writer) | workshop, structural and integration steps |
| 13 | Workshop lens order - intake completion survives the agenda | workshop, structural and integration steps |
| 14 | Workshop lens order - material packet language | workshop, structural and integration steps |
| 15 | Workshop lens order - code-implementation lens | workshop, structural and integration steps |
| 16 | Workshop lens order - applicability selector (always-on order) | workshop, structural and integration steps |
| 17 | Workshop lens order - product-domain lens | workshop, structural and integration steps |
| 18 | Workshop lens order - workshop delegation | workshop, structural and integration steps |
| 19 | Workshop lens order - workshop question tool | workshop, structural and integration steps |
| 20 | Workshop length budget and question consumers (FR-028/FR-029) | workshop, structural and integration steps |
| 21 | Code lens freshness (FR-030/SC-011) | workshop, structural and integration steps |
| 22 | Workshop agenda grouping (FR-032) | workshop, structural and integration steps |
| 23 | Records-only check on a case-sensitive volume (203 review round 1, finding 2) | workshop, structural and integration steps |
| 24 | Tier-2 production harness contract dry run (zero provider spend) | workshop, structural and integration steps |
| 25 | Integration - bootstrap to iteration | workshop, structural and integration steps |
| 26 | Integration - brownfield conflict handling | workshop, structural and integration steps |
| 27 | Integration - deploy extension missing-source tolerance | workshop, structural and integration steps |
| 28 | Integration - FileList completeness (bidirectional) | workshop, structural and integration steps |
| 29 | Structural - no shipped script assigns to a PowerShell automatic variable (W42) | workshop, structural and integration steps |
| 30 | Structural - twin copies of the hook dispatcher and providers are byte-identical | workshop, structural and integration steps |
| 31 | Structural - deployed extension runtime matches its integrity hashes (W43) | workshop, structural and integration steps |
| 32 | Structural - no internal requirement ids in emitted strings (W46) | workshop, structural and integration steps |
| 33 | Structural - host-coupling firewall (no hardcoded host enum outside hosts/) | workshop, structural and integration steps |
| 34 | Structural - every shipped machinery file is in the package FileList | workshop, structural and integration steps |
| 35 | Structural - deployed .specify mirror matches the co-review source (F-197) | workshop, structural and integration steps |
| 36 | Structural - deployed extension runtime hashes are the committed bytes (E92) | workshop, structural and integration steps |
| 37 | Integration - a project built from this repository validates as installed (self-repo review integrity) | workshop, structural and integration steps |
| 38 | Integration - a dispatcher without the git status reader still runs its Stop | workshop, structural and integration steps |
| 39 | Integration - bootstrap resolver guard (F-174 P1) | workshop, structural and integration steps |
| 40 | Bootstrap suite (F-174 hook chain - incl. directive delivery cap, P2) | bootstrap suite |
| 41 | Integration - drift scenario | workshop, structural and integration steps |
| 42 | Integration - iteration resume | workshop, structural and integration steps |
| 43 | Integration - task progress tracking | workshop, structural and integration steps |
| 44 | Integration - iteration state truth | workshop, structural and integration steps |
| 45 | Integration - planning effort model | workshop, structural and integration steps |
| 46 | Integration - planning overcommit | workshop, structural and integration steps |
| 47 | Integration - process quality report | workshop, structural and integration steps |
| 48 | Integration - process quality scorer | workshop, structural and integration steps |
| 49 | Integration - version info states + prerelease-label parse (Proposal 079 + finding #2) | workshop, structural and integration steps |
| 50 | Integration - boundary-sync markdownlint gate (.squad exclusion regression guard) | workshop, structural and integration steps |
| 51 | Integration - version mismatch warning (start, non-blocking + actionable) | workshop, structural and integration steps |
| 52 | Integration - module-path announce origin (dev-trial vs module-announce) | workshop, structural and integration steps |
| 53 | Integration - Unix resolver path semantics (F-160 / Proposal 160; POSIX branch runs on this Ubuntu lane) | workshop, structural and integration steps |
| 54 | Integration - managed runtime sidecar marker provenance (F-160 / Proposal 161) | workshop, structural and integration steps |
| 55 | Integration - managed-skill stuck-preserving deploy-level guard (F-161) | workshop, structural and integration steps |
| 56 | Integration - gate-stop skill contract (F-165; disallowed-tools + six-section packet + Claude routing + .specify mirror parity) | workshop, structural and integration steps |
| 57 | Integration - GitHub Actions Node runtime pins | workshop, structural and integration steps |
| 58 | Unit - Squad install names the paired SDK (init, update, printed repair) | workshop, structural and integration steps |
| 59 | Integration - script suites no lane ran before the test census (F-206 T015) | census script suites |
