# Iteration Plan: 001

**Schema**: v1
**Spec**: [../../spec.md](../../spec.md)
**Status**: complete
**Capacity**: 19/20 story_points
**Started**: 2026-12-06
**Completed**: 2026-12-25

## Scope Summary

Iteration 001, as proposed in the feature plan's Capacity and Iterations section: the Windows limits, the lint step's
launch, session start against iteration state, and Specrew's own checks. Design: Option B (design decision
`i001-design-option`, 2026-12-04). The entries moved to iteration 002 by the five-iteration proposal (E06, E12, E23,
E37, E38, E45, E46) are not in this iteration; their requirements are listed under Traceability Summary.

| Requirement | Summary | Stories |
| ----------- | ------- | ------- |
| FR-001 | After the update, Specrew's hook commands are short with a working launcher; the user's hooks unchanged | US1 |
| FR-002 | The hook-command bound is measured on the current Claude Code on Windows, with a margin, and used by the test and the health check | US1 |
| FR-003 | The health check names an over-long command and a host version the bound was not measured on; the fix it names is the update | US1 |
| FR-004 | The release notes: every Windows project on Claude Code updates; the previous release is not a recovery; the real one | US1 |
| FR-005 | An updated project's host setting carries the peer-session rule; the health check names one without it | US6 |
| FR-006 | The lint step runs in batches under the launch limit, on relative paths, with the same findings | US1 |
| FR-007 | A lint launch that cannot start is reported with its reason and one step | US1 |
| FR-009 | Files the lint step repaired, clean before the run, do not make that run's working-tree check refuse, and are named | US1 |
| FR-013 | Reading task progress writes no file | US2 |
| FR-014 | A session start does not change a finished iteration's state and invents no phase | US2 |
| FR-015 | A plan sync's phase passes its own check; a reserved evidence file name is named as the cause | US2 |
| FR-027 | A failed lane command keeps its suite's last lines; each label describes its suites | US4 |
| FR-044 | The sealed-iteration test builds its own fixture, is named in a lane, its census exclusion removed | US8 |
| FR-045 | The governance command validates the active iteration; one lane for this feature; the preflight measured | US8 |
| FR-050 | A preflight-only sync changes no file | US1 |

## Tasks

| Task | Title | Requirement | Story | Effort | Owner | Owner File Globs | Status | Agent | Actual | Verdict |
| ---- | ----- | ----------- | ----- | ------ | ----- | ---------------- | ------ | ----- | ------ | ------- |
| T001 | Rewrite the sealed-iteration test on its own fixture feature; remove its census exclusion; name it in a lane (E02, first by the maintainer's ruling) | FR-044 | US8 | 2.0 | Implementer | tests/integration/self-repo-review-integrity.tests.ps1, tests/support/test-census.ps1, .specrew/verification-plan*.json | done | Claude | 2.0 | |
| T002 | Plan commands keep the failed suite's last lines; the four stale labels describe their suites (E03) | FR-027 | US4 | 1.0 | Implementer | .specrew/verification-plan*.json, tools/maintenance/sweep/** | done | Claude | 1.0 | |
| T003 | The governance command finds the active iteration from the session state; one lane for this feature's suites; the preflight measured in the review layout and its timeout sized (E04) | FR-045 | US8 | 2.0 | Implementer | .specrew/verification-plan*.json, tests/unit/every-suite-is-named-by-a-lane.tests.ps1 | done | Claude | 2.0 | |
| T004 | The task-progress read writes nothing; an iteration with no ledger reads as "no ledger yet"; every caller listed and covered (E13) | FR-013 | US2 | 2.0 | Implementer | scripts/internal/task-progress.ps1, scripts/internal/coordinator-resume.ps1, tests/** | done | Claude | 2.0 | |
| T005 | The writer invents no phase; the progress check accepts `plan`; a reserved evidence file name is named as the cause (E13) | FR-014, FR-015 | US2 | 2.0 | Implementer | scripts/internal/task-progress.ps1, scripts/internal/sync-boundary-state.ps1, tests/** | done | Claude | 2.5 | |
| T006 | Measure the Claude Code hook-command bound in a throwaway folder with a private configuration and no login; record bound, version, date and margin in the host manifest (E01) | FR-002 | US1 | 1.0 | Implementer | hosts/claude/host.psd1, specs/207-show-stopper-fixes/iterations/001/** | done | Claude | 1.5 | |
| T007 | Replay a released-form settings file through this tree's update with a private home; the hook health check names over-long commands and an unmeasured host version, with the update as its fix (E01, E32) | FR-001, FR-003 | US1 | 2.0 | Implementer | scripts/internal/deploy-refocus-hooks.ps1, scripts/internal/specrew-hook-health.ps1, extensions/specrew-speckit/scripts/deploy-refocus-hooks.ps1, .specify/extensions/specrew-speckit/scripts/deploy-refocus-hooks.ps1, tests/** | done | Claude | 2.5 | |
| T008 | Release notes for Windows projects on Claude Code: update; the previous release is not a recovery; stay on the beta and report, or the hook disable switch with its cost (E01) | FR-004 | US1 | 0.5 | Implementer | CHANGELOG.md, docs/** | done | Claude | 0.5 | |
| T009 | After the update the host setting carries the peer-session rule; the health check names a setting without it (E36) | FR-005 | US6 | 0.5 | Implementer | scripts/internal/specrew-hook-health.ps1, tests/** | done | Claude | 0.5 | |
| T010 | The lint step batches under 8,000 characters on relative paths; a launch that cannot start and an over-long path are named (E05) | FR-006, FR-007 | US1 | 2.0 | Implementer | extensions/specrew-speckit/scripts/shared-governance.ps1, .specify/extensions/specrew-speckit/scripts/shared-governance.ps1, scripts/internal/sync-boundary-state.ps1, tests/** | done | Claude | 2.0 | |
| T011 | The lint step returns the files it repaired; the working-tree check exempts those clean before the run and names them (E20) | FR-009 | US1 | 2.0 | Implementer | extensions/specrew-speckit/scripts/shared-governance.ps1, .specify/extensions/specrew-speckit/scripts/shared-governance.ps1, scripts/internal/sync-boundary-state.ps1, scripts/internal/gate-preflight.ps1, tests/** | done | Claude | 2.0 | |
| T012 | In preflight-only mode the lint step reports and repairs nothing (E44) | FR-050 | US1 | 2.0 | Implementer | scripts/internal/sync-boundary-state.ps1, extensions/specrew-speckit/scripts/shared-governance.ps1, .specify/extensions/specrew-speckit/scripts/shared-governance.ps1, tests/** | done | Claude | 2.0 | |

## Effort Model

| Setting | Value | Notes |
| ------- | ----- | ----- |
| Effort Unit | story_points | Unit used in task effort, capacity, and retro variance. |
| Capacity per Iteration | 20 | The cap in .specrew/iteration-config.yml. Iteration 001 runs under a cap of 22 by the maintainer's decision; see Notes. |
| Iteration Bounding | scope | Scope fixed by the plan verdict. |
| Time Limit (hours) | n/a | Only applies when iteration bounding is `time`. |
| Overcommit Threshold | 1.0 | 19 planned plus E35's spent point is 20, at the cap. |
| Defer Strategy | manual | Any deferral is the maintainer's decision. |
| Calibration Enabled | true | Retro compares actuals to these estimates. |

## Concurrency Rationale

- **Roster:** Spec Steward, Planner, Implementer, Reviewer (codex, then copilot), Retro Facilitator.
- **Conflict risk:** medium. T010, T011 and T012 change the same lint function and land together; T004 and T005
  change the same task-progress writer.
- **Recommendation:** serial. T001 first (the maintainer's ruling), then T002 and T003 (our own checks green before
  any engine edit), then T004 and T005, then T006 to T009, then T010 to T012.

## Phase Baseline

| Phase | Estimated Effort | Notes |
| ----- | ---------------- | ----- |
| Planning | done | Workshop, spec, clarify, amendment, design analysis |
| Discovery/Spikes | 1.0 | T006, the measurement |
| Implementation | 18.0 | T001 to T005, T007 to T012 |
| Review | budget | 3 rounds, codex then copilot (feature plan, Review budget) |
| Rework | outside the cap | About 2 points per round, as feature 203's retro measured |

## Traceability Summary

- **Requirement scope:** FR-001 to FR-007, FR-009, FR-013 to FR-015, FR-027, FR-044, FR-045, FR-050.
- **User stories represented:** US1, US2, US4, US6 (FR-005 only), US8.
- **Moved to iteration 002 by the five-iteration proposal:** FR-008 (E06), FR-023 (E12), FR-025 (E23), FR-046 (E37),
  FR-047 (E38), FR-051 (E45), FR-052 (E46).
- Every task traces to a requirement and a story; every requirement in scope has at least one task.

## Notes

- **Capacity**: 19 planned. E35 (the first records commit, 1 point) was spent before this plan (`704fb6dad`), so the
  iteration totals 20 against the cap of 20. Actual: 21.0 (the task overrun 2.0, `drift-log.md`). The maintainer
  raised this iteration's cap to 22: "207: raise iteration 1's cap to 22" (14:00 local, 2026-12-07, relayed by the
  reviewer session; DRIFT-034). The Effort Model keeps 20, the project default in `.specrew/iteration-config.yml`,
  which the validator requires that field to match. Review rework stays outside the cap.
- **Before 0.40.0 stable, found after this plan** (DRIFT-059, DRIFT-062; estimates in story points): E136 0.5, E134 0.5, E132 2.0,
  E137 1.0, E135 1.0, together 5.0. With 21.0 of 22 used they do not fit in this iteration. The maintainer decided on 17 Dec:
  they are the first work of the next iteration, and the cap stays at 22 (DRIFT-062). They are not tasks of this plan.
- **The split is the maintainer's choice at the plan verdict** (feature plan, Capacity and Iterations). If they keep
  the amended four-iteration split instead, this plan is redrawn at 26.5 planned with a recorded cap override.
- **Design**: Option B, `design-analysis.md` in this folder; the reviewer session's twelve answers are its decisions.
- **Live hooks**: the pin at `52d8c3ef1`; this iteration's fixes reach the live hooks only when the maintainer
  advances the pin after the sign-off and a full sweep.
