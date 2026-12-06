# Tasks: show-stopper fixes (iteration 001)

**Feature**: 207-show-stopper-fixes
**Plan**: [plan.md](plan.md)
**Iteration plan**: [iterations/001/plan.md](iterations/001/plan.md)
**Date**: 2026-12-06
**Effort unit**: story points. Iteration 001 plans 19 points; with E35's spent point (`704fb6dad`) it is 20 against the
cap of 20, as approved at the plan verdict (five iterations). Review is governed by the review budget, not by points.

The task ids here are the iteration plan's ids, T001 to T012, and the task ledger uses the same ids: one set, so a
session start cannot misread the iteration (entry E13 is this feature's own defect). Iterations 002 to 005 get their
tasks at their own tasks stage, continuing the numbering.

**Every task lands red first**: its failing test is committed first with the red count stated, then the fix; one bug
per fix commit. On every commit that touches `extensions/specrew-speckit`, the `.specify` mirror and its hash record
change in the same commit; every new test file is named in a lane in the commit that creates it; tests that reach the
updater, init, start, the hooks command or the deployer run with a private home. A fix that adds a report on one
branch lists every branch that reaches the same writer.

## Execution Order

T001 first (the maintainer's ruling), then T002 and T003 (Specrew's own checks green before any engine edit), then T004
and T005 (the same writer, serially), then T006 (the measurement, which T007 needs), T007, T009, T008, then T010, T011
and T012 (the same lint function, serially, landing in that order).

## Phase 1: Specrew's Own Checks

**Goal**: the sealed-iteration test, the lane commands and the governance command work on any head, so the review
preflight and the sweep are trustworthy before the first engine edit.

- [x] T001 [US8] [Owner: Implementer] [Capacity: 2.0] **The sealed-iteration test on its own fixture (E02).**
  Failing test first: `tests/integration/self-repo-review-integrity.tests.ps1` run on a copy whose newest iteration is
  sealed stops on `closed-iteration-edited` today. Fix: the suite builds its own fixture feature with one reviewing
  iteration in a temp copy, asserts that the validator reaches the deployed-extension check, and keeps its control
  case; remove its entry from `Get-SpecrewTestCensusExclusions` (`tests/support/test-census.ps1`); name it in a lane of
  `.specrew/verification-plan.json`. Verify: the suite alone, the census guard
  (`tests/unit/every-suite-is-named-by-a-lane.tests.ps1`), the lane. (Trace: FR-044; E02)
- [x] T002 [US4] [Owner: Implementer] [Capacity: 1.0] **Plan commands keep failure text (E03).** Failing test first:
  `tests/unit/verification-plan-failure-text.tests.ps1` (new) runs a lane command whose suite fails and finds no
  output in its result today. Fix: the commands in `.specrew/verification-plan.json` and
  `.specrew/verification-plan.signoff-lanes.json` keep the failed suite's last lines; the four labels that still
  describe the removed suite describe the suites their commands run. Verify: the new suite, the lane guard. (Trace:
  FR-027; E03)
- [ ] T003 [US8] [Owner: Implementer] [Capacity: 2.0] **The inherited verification plan (E04).** Failing test first:
  `tests/unit/verification-plan-active-iteration.tests.ps1` (new) finds that the governance command names a sealed
  feature-203 iteration. Fix: the governance command finds the active iteration from the session state, and validates
  the changed scope when none is active; one lane `f207-i001-suites` names this feature's suites; the preflight is
  measured once in the review layout and the plan's timeout is sized from it, recorded in the iteration's quality
  evidence. Verify: the new suite, the lane guard, the measured run. (Trace: FR-045; E04)

## Phase 2: Session Start Against Iteration State

**Goal**: reading task progress writes nothing, and a session start leaves the iteration as it was.

- [ ] T004 [US2] [Owner: Implementer] [Capacity: 2.0] **The task-progress read writes nothing (E13).** Failing test
  first: `tests/unit/task-progress-read-only.tests.ps1` (new) shows that `Get-TaskProgressSummary` rewrites the ledger
  and stamps `state.md` on every call. Fix: the summary computes in memory and writes nothing; the sync path writes only
  when a task entry changed; an iteration with no ledger reads as "no ledger yet" and the next status change or sync
  creates it. Every caller of the summary is listed in the commit and covered. Files: `scripts/internal/task-progress.ps1`,
  `scripts/internal/coordinator-resume.ps1`. Verify: the new suite, `tests/unit/task-progress-no-demotion.tests.ps1`,
  `tests/integration/task-progress-tracking.tests.ps1` in a private home, `tests/integration/sealed-iteration-writers.tests.ps1`.
  (Trace: FR-013; E13)
- [ ] T005 [US2] [Owner: Implementer] [Capacity: 2.0] **No invented phase; the plan phase accepted; a reserved name
  named (E13).** Failing test first: `tests/unit/task-progress-phase.tests.ps1` (new) shows an absent phase written as
  `before-implement`, a finished iteration with differing task ids rewritten to "not started", a plan sync's `plan`
  phase refused by its own check, and a refusal over a reserved evidence file name that does not say the name is the
  cause. Fix: in `scripts/internal/task-progress.ps1` and `scripts/internal/sync-boundary-state.ps1`. Verify: the new
  suite, `tests/integration/iteration-state-truth.tests.ps1`, `tests/unit/crossing-mirrors.tests.ps1`. (Trace: FR-014,
  FR-015; E13)

## Phase 3: A Project on the Release Takes Input After the Update

**Goal**: the hook-command bound is measured; the update and the health check prove a released-form project works.

- [ ] T006 [US1] [Owner: Implementer] [Capacity: 1.0] **Measure the hook-command bound (E01).** Failing test first:
  `tests/unit/hook-command-bound.tests.ps1` (new) finds no recorded bound in `hosts/claude/host.psd1`. Measurement:
  Claude Code started in a throwaway folder with a private configuration folder and no login, no credential copied or
  read, a dummy hook command of growing length, binary search on the refusal text; the real home's hook files hashed
  before and after; the throwaway folder removed by exact path. Record the Claude Code version, the date, the largest
  accepted and smallest refused lengths, and the bound at 20% under the largest accepted, in the manifest and in
  `iterations/001/quality/quality-evidence.md`. Verify: the new suite, `tests/unit/hook-command-length.tests.ps1` reading
  the recorded bound. (Trace: FR-002; E01)
- [ ] T007 [US1] [Owner: Implementer] [Capacity: 2.0] **The update replaces released hook commands; the health check
  names what is wrong (E01, E32).** Failing test first: `tests/integration/update-replaces-released-hooks.tests.ps1`
  (new) writes a released-form settings file (four long Specrew commands and one user hook) into a temporary project,
  runs this tree's update path with a private home, and runs the health check: today the check names no over-long
  command and gives the hooks-install advice. Fix: the health check (`scripts/internal/specrew-hook-health.ps1`) names
  each command over the recorded bound and a host version the bound was not measured on, with the update as its fix;
  the deployer's entry replacement is changed only if the replay shows a released entry it does not recognise (all
  three copies of `deploy-refocus-hooks.ps1`). Verify: the new suite, `tests/integration/refocus-deploy.tests.ps1`, the
  home-isolation guard. (Trace: FR-001, FR-003; E01, E32)
- [ ] T008 [US1] [Owner: Implementer] [Capacity: 0.5] **Release notes for Windows projects on Claude Code (E01).** No
  failing test (documentation): the next beta's notes in `CHANGELOG.md` say that every Windows project hosted on Claude
  Code must update; that returning to the previous release is not a recovery; and what to do instead (stay on the beta
  and report; if the hooks stop the session, set the hook disable switch, with nothing recorded while it is set).
  Verify: markdownlint; review. (Trace: FR-004; E01)
- [ ] T009 [US6] [Owner: Implementer] [Capacity: 0.5] **The host setting carries the peer-session rule after the update
  (E36).** Failing test first: a case in T007's suite classes a peer session's message through the updated project's
  host setting, and a case runs the health check on a setting without the rule: today it says nothing. Fix: in the
  health check. Verify: T007's suite. (Trace: FR-005; E36)

## Phase 4: The Lint Step of a Boundary Sync

**Goal**: the lint step runs within the launch limits, its own repairs do not trip the next check, and a preflight run
changes nothing.

- [ ] T010 [US1] [Owner: Implementer] [Capacity: 2.0] **Batches, relative paths, a named launch failure (E05).**
  Failing test first: `tests/unit/lint-gate-batching.tests.ps1` (new), with a recording stand-in for the lint launcher,
  shows one launch carrying every path as an absolute path, and a launch failure that escapes as a raw error. Fix:
  batches under 8,000 characters, relative paths from the project root, a launch that cannot start named with one
  step, a single path over the limit named and not looped; in both copies of `shared-governance.ps1` and in
  `scripts/internal/sync-boundary-state.ps1`. Verify: the new suite, `tests/integration/boundary-sync-markdownlint-gate.tests.ps1`,
  the Linux subset in WSL. (Trace: FR-006, FR-007; E05)
- [ ] T011 [US1] [Owner: Implementer] [Capacity: 2.0] **The lint step's own repairs do not trip the working-tree check
  (E20).** Failing test first: `tests/unit/lint-gate-repaired-files.tests.ps1` (new) repairs one clean file in a fixture
  and shows the same sync's working-tree check refusing on it. Fix: the lint step returns the files it repaired; the
  check in `scripts/internal/gate-preflight.ps1` exempts those that were clean before the run and names them. Verify:
  the new suite, `tests/unit/gate-preflight.Tests.ps1`, `tests/unit/lint-gate-autofix-proceeds.tests.ps1`. (Trace:
  FR-009; E20)
- [ ] T012 [US1] [Owner: Implementer] [Capacity: 2.0] **A preflight-only sync changes no file (E44).** Failing test
  first: `tests/unit/lint-gate-preflight-only.tests.ps1` (new) shows a preflight-only sync repairing a Markdown file.
  Fix: in preflight-only mode the lint step reports and repairs nothing. Verify: the new suite, T011's suite. (Trace:
  FR-050; E44)

## Traceability (Both Ways)

| Requirement | Tasks |
| --- | --- |
| FR-001 | T007 |
| FR-002 | T006 |
| FR-003 | T007 |
| FR-004 | T008 |
| FR-005 | T009 |
| FR-006 | T010 |
| FR-007 | T010 |
| FR-009 | T011 |
| FR-013 | T004 |
| FR-014 | T005 |
| FR-015 | T005 |
| FR-027 | T002 |
| FR-044 | T001 |
| FR-045 | T003 |
| FR-050 | T012 |

- Every task traces to at least one requirement and one user story; every requirement in iteration 001's scope has
  at least one task. No orphan either way.
- Requirements of later iterations get their tasks at those iterations' tasks stage.

## Verification Commands

```powershell
# One suite:
Invoke-Pester -Path tests/unit/<suite>.Tests.ps1 -Output Detailed
# The iteration lane, as the review preflight runs it (after T003):
pwsh -NoProfile -File tools/maintenance/sweep/run-lane.ps1 -Dir . -LaneIds f207-i001-suites
# The governance check on the changed scope:
pwsh -NoProfile -File .specify/extensions/specrew-speckit/scripts/validate-governance.ps1 -ProjectPath . -ChangedOnly
```
