# Hardening Gate: Iteration 003

**Schema**: v1
**Gate ID**: `pre-implementation-hardening`
**Feature Ref**: `specs/207-show-stopper-fixes/spec.md`
**Iteration Ref**: `specs/207-show-stopper-fixes/iterations/003`
**Requested Review Class**: `strongest-available`
**Effective Review Class**: `(pending hardening review)`
**Overall Verdict**: `ready`
**Approval Ref**: `—`
**Reviewed By**: Planner (Claude), planning-time analysis; the reviewer order codex, copilot covers the lenses at implement
**Reviewed At**: 2026-12-30T22:42:36Z

<!--
  Concern Review schema (validator-enforced):
  - Status MUST be one of: `addressed` | `not-applicable` | `deferred-with-approval`. The validator
    rejects placeholder values like `tbd`. Pick a real status per concern before implementation.
  - When Status is `addressed`: EvidenceBasis = `planning-time-analysis`, RuntimeEvidenceStatus =
    `pending-post-implementation`, ExpectedControls = concrete controls you will enforce.
  - When Status is `not-applicable`: EvidenceBasis = `not-applicable`, RuntimeEvidenceStatus =
    `not-needed`, ExpectedControls = `—`. Rationale must explain WHY this concern does not apply.
  - When Status is `deferred-with-approval`: same evidence fields as `addressed`, AND the Approval
    column must reference an approval record (decision or defer) with a recorded human approval.
  - Overall Verdict is computed: `ready` when every concern is addressed/not-applicable/deferred-
    with-approval; `blocked` otherwise. Update the metadata above when you change the table.
-->

## Concern Review

| Concern | Category | Status | Evidence Basis | Runtime Evidence Status | Expected Controls | Blocking | Rationale | Approval |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `security-surface` | `security` | `addressed` | `planning-time-analysis` | `pending-post-implementation` | The loosened sign-off opens only on facts the engine can check. T012: a gating finding with no deferral, drop or recorded fix still holds the sign-off, and before a release nothing opens over a changed tree. T013: a recorded fix is a crew fact and is labelled so everywhere; it is taken only when its commit is an ancestor of the head and changes a path at the finding's place; one negative case for a commit that touches no such path and one for a commit outside the branch. T007 and T008: an unknown earlier id is refused at intake, nothing is matched by text, and a changed path at the place reopens the finding. T015: a carried fix cannot pass the feature closeout or a before-release sign-off unreviewed. No task lets a crew fact stand in for the human's typed line: a deferral and a drop still come only from the human's own turn. | `true` | The iteration loosens the gate that decides whether a review may be signed off, and adds the first fact the crew itself can record toward it. | `—` |
| `error-handling-expectations` | `robustness` | `addressed` | `planning-time-analysis` | `pending-post-implementation` | T015: the one new refusal names the unreviewed fixes and the one way to clear it, and a case shows that a review round does clear it. T005: an empty list with no answers stays refused as an inconsistent review. T013: a recorded fix that is not taken says why. T010: a listing written by this engine is read by an older deployed retro scaffold without a stop. T004: a refused sync puts back only what its own writer reported and names a file somebody else wrote. T020: the exit code says what happened. | `true` | Iteration 2's review ended on refusals whose named way out did not work, and on a retro that said nothing was left behind when something was. | `—` |
| `retry-idempotency-requirements` | `resilience` | `addressed` | `planning-time-analysis` | `pending-post-implementation` | T013: recording the same fix for the same finding twice leaves one fact; a second fact for the finding with another commit is shown beside the first and the newer one is checked. T017: a carried finding is given to the next campaign once, also when that campaign's first launch is repeated after an interrupted run. T004: two writes to one file by one sync are undone together or not at all. | `true` | The recorded fix and the carried list are new stored facts written by a command that can be run again. | `—` |
| `test-integrity-targets` | `verification` | `addressed` | `planning-time-analysis` | `pending-post-implementation` | The eleven cases of FR-098 are suite cases, each named beside its task in the plan, and each fix has its red commit first. A last round in a test has the shape a real one has: a verdict of findings, an empty list and answers to the earlier findings. Every record a fix-forward case writes is checked in the project and in a clean clone of the same commit (T003). T001 and T021: tests that passed without judging anything judge again, and each is run with the switch. The three real-host cases assert on stored records and exit states, never on the agent's wording (T018). The structural set and the lanes are green before each push. | `true` | Iteration 2 reported a route as walked when its stand-in reviewer could not produce the shape that refuses, and fourteen release checks were red because their fixtures were no longer judged. | `—` |
| `operational-resilience-concerns` | `operability` | `addressed` | `planning-time-analysis` | `pending-post-implementation` | T011: a plan written before the upgrade does not say whether it is before a release and is treated as before a release, so an upgraded project behaves as today. T008: a decision made before the upgrade keeps, because the comparison uses the tree the finding was reported on. T010: an older deployed retro scaffold reads a new listing. T002: each lane's limit comes from a measured run. No task writes the home hook files; they are hashed before and after every suite that could. | `true` | Projects carried over from an earlier beta are where most hard stops came from, and this iteration changes records such a project already holds. | `—` |

## Lens Activation (Planning Baseline)

| Lens Ref | Activation | Planned Evidence Path |
| --- | --- | --- |
| `security-baseline@v1.0.0` | required | `specs/207-show-stopper-fixes/iterations/003/quality/lenses/security-baseline.md` |
| `robustness-baseline@v1.0.0` | required | `specs/207-show-stopper-fixes/iterations/003/quality/lenses/robustness-baseline.md` |
| `test-integrity@v1.0.0` | required | `specs/207-show-stopper-fixes/iterations/003/quality/lenses/test-integrity.md` |

## Notes

- Filled at planning time from the iteration plan (T001 to T021 as planned), as iteration 002's was (its DRIFT-004).
  The rows are checked again against the approved tasks at before-implement.
- Checked against the approved tasks on 2026-12-31, before the before-implement stop: every task a row names
  exists in the task list. Three controls go past the task entries and bind them all the same (the drift log's
  DRIFT-006): for T013 a fixing commit outside the branch and a second fact for the same finding; for T017 a
  repeated first launch; for T004 two writes to one file.
- Runtime evidence (lens execution, test counts, mechanical-findings results) is collected after implementation lands;
  the gate is a planning-time artifact and that deferral is intentional.
