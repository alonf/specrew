# Quality Evidence: Iteration 001

**Profile Ref**: `quality-profile.custom-composition.v1`
**Preset Refs**: none (no preset matched this repository's stack; the plan's Phase 1 Quality Planning)
**Findings Ref**: `specs/207-show-stopper-fixes/iterations/001/quality/mechanical-findings.json`
**Reviewed By**: Reviewer (pending)
**Reviewed At**: 2026-12-04T14:40:33Z

## Gate Matrix

| Gate | Requirement | Evidence Source | Status | Exception |
| --- | --- | --- | --- | --- |
| `dead-field` | mechanical quality bar, unused-state hygiene | `specs/207-show-stopper-fixes/iterations/001/quality/mechanical-findings.json` | `planned` | `—` |
| `anti-pattern` | mechanical quality bar, deterministic anti-pattern scan | `specs/207-show-stopper-fixes/iterations/001/quality/mechanical-findings.json` | `planned` | `—` |
| `test-integrity` | mechanical quality bar, assertion-driven tests | `specs/207-show-stopper-fixes/iterations/001/quality/mechanical-findings.json` | `planned` | `—` |
| `stack-tooling-evidence` | stack tooling evidence | `specs/207-show-stopper-fixes/iterations/001/quality/quality-evidence.md` | `planned` | `—` |
| `quality-lens-review` | quality-lens review | `specs/207-show-stopper-fixes/iterations/001/quality/quality-evidence.md` | `planned` | `—` |

## Measurements Owed by This Iteration

- **T003**: the review preflight measured once in the review layout, and the plan's timeout sized from it. Recorded
  below.
- **T006**: the hook-command bound: the Claude Code version, the date, the largest accepted and smallest refused
  lengths, and the bound at 20% under the largest accepted. Not recorded yet.

### T003: The Review Preflight in the Review Layout (2026-12-06)

The twelve lanes of `.specrew/verification-plan.json` at `2462bf22e`, in sequence through
`tools/maintenance/sweep/run-lane.ps1`, with the real environment. They ran in a temp clone of the committed tree, with
no `.specrew/start-context.json` (the review preflight's copy has none) and `origin/main` at `52d8c3ef1` as its base.
The clone was the crew's own temp folder, removed by its exact path after the run. The home hook set (10 files) was
the same before and after.

| Lane | Start (local) | Load at start | Exit | Measured | Limit before | Limit after |
| --- | --- | --- | --- | --- | --- | --- |
| governance-active-iteration | 22:57:44 | 8 % | 0 | 23 s | 180 s | 180 s |
| f203-i001-suites | 22:58:08 | 4 % | 0 | 596 s | 1,500 s | 1,500 s |
| f203-i001-verdict-review | 23:08:05 | 0 % | 0 | 210 s | 900 s | 900 s |
| f203-i001-budget | 23:11:36 | 1 % | 0 | 240 s | 900 s | 900 s |
| f203-i001-authority-sender | 23:15:38 | 3 % | 0 | 46 s | 600 s | 600 s |
| f203-i001-t008-suites | 23:16:24 | 1 % | 0 | 570 s | 1,500 s | 1,500 s |
| f203-i001-validator-scope | 23:25:55 | 4 % | 0 | 164 s | 1,200 s | 1,200 s |
| f203-i002-capture-line | 23:28:40 | 9 % | 0 | 165 s | 600 s | 600 s |
| f203-i001-carried | 23:31:26 | 7 % | 0 | 252 s | 360 s | 510 s |
| f199-class-guards-a | 23:35:39 | 1 % | 0 | 128 s | 270 s | 270 s |
| f199-class-guards-b | 23:37:48 | 6 % | 0 | 81 s | 270 s | 270 s |
| f207-i001-suites | 23:39:10 | 8 % | 0 | 70 s | 300 s | 300 s |

- **Total**: 2,556 s for all twelve.
- **Sizing rule**: every lane's limit is at least twice its measured time, rounded up to 30 s. The failed 203
  preflight of 2026-11-30 ran about 1.7 times slower under load (203 iteration 002 drift log, the diagnosis of that
  day). Only `f203-i001-carried` was under the rule (1.43x); its limit is 510 s (`717dd0c92`). `f207-i001-suites`
  keeps 300 s because T004 to T012 add their suites to it; it is re-measured before each review round.
- **The governance command in this layout**, run alone in a second such clone: "governance: validating the changed
  scope, because there is no .specrew/start-context.json"; the validator's scope line "changed-only to
  origin/main...HEAD (1 iterations, 48 files in diff)"; PASS for `specs/207-show-stopper-fixes/iterations/001`; exit 0
  in 18 s.
