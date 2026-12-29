# Hardening Gate: Iteration 002

**Schema**: v1
**Gate ID**: `pre-implementation-hardening`
**Feature Ref**: `specs/207-show-stopper-fixes/spec.md`
**Iteration Ref**: `specs/207-show-stopper-fixes/iterations/002`
**Requested Review Class**: `strongest-available`
**Effective Review Class**: `(pending hardening review)`
**Overall Verdict**: `ready`
**Approval Ref**: `—`
**Reviewed By**: Planner (Claude), planning-time analysis; the reviewer order codex, copilot covers the lenses at implement
**Reviewed At**: 2026-12-26T11:50:31Z
**Post-Implementation Verification**: review accepted by a partial sign-off (the maintainer's verdict of 2026-12-30 after 2 rounds, recorded in `b59691b62`); the five concerns have runtime evidence in the tests of the tasks their rows name, which CI runs on every push; one major review finding stays open in a narrower form, deferred to the release after beta45 by the maintainer's typed line (review.md, Gap Ledger); all three workflows green on `aa12c458f`, the head round 2 read, and on `46714aa45`, the head the sign-off is bound to
**Verified At**: `2026-12-29T22:38:29Z`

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
| `security-surface` | `security` | `addressed` | `runtime-evidence` | `recorded` | T001, T003, T005 and T006: each loosened path still records only on the human's own typed line. One negative case for each task: the same line from a turn the human did not type records nothing, and a deferral of another concern, finding or campaign does not satisfy the gate. T002: the repair adds and removes no approval (counted before and after). T003: the gate-level reference is not asked for only when every deferred row names a decision that carries the human's approval; a row without one still fails. T011: the command records no disposition for a campaign review, and the typed stop line still does. T017: a line that was refused for a reason other than the frame of a stored time is still refused after the sweep. | `true` | Four tasks loosen checks that stand in front of the human's authority and one removes a write; the risk is loosening past that authority. | `—` |
| `error-handling-expectations` | `robustness` | `addressed` | `runtime-evidence` | `recorded` | Every refusal touched by the fix tasks names its cause and one step, and T013 proves the step works from the refused state. T002: a refused sync changes no file. T017: a stored time that cannot be read is treated as unreadable, never as local time. | `true` | The stops beta44 met were refusals whose named remedy did not work. | `—` |
| `retry-idempotency-requirements` | `resilience` | `addressed` | `runtime-evidence` | `recorded` | T001: a pending deferral lands once; the same line typed again is answered as already deferred and writes no second entry. T002: running the repair a second time changes nothing. | `true` | T001 makes a pending capture land at a later hook, so it must land exactly once. | `—` |
| `test-integrity-targets` | `verification` | `addressed` | `runtime-evidence` | `recorded` | Tests run in the hosts' real hook order with the hook's own clock form, never with the message written first. The time-handling tests and layer 1 of the walk run east and west of UTC (T019). T013's cases start from the refused state. Each fix has its red commit. The structural set and the lanes are green before each push. Layer 2 asserts on stored records, not on the agent's wording. | `true` | E221 and E219 passed their suites because the fixtures did what no host does. | `—` |
| `operational-resilience-concerns` | `operability` | `addressed` | `runtime-evidence` | `recorded` | T015: a project in an older beta's state is walked from that state, with the case of an installed module older than the project. T004: a long-lived unmerged branch with closed iterations passes the validator from the project root. No task writes the home hook files; they are hashed before and after every suite that could. | `true` | Projects carried over from an earlier beta are where three of the six hard stops came from. | `—` |

## Lens Activation (Planning Baseline)

| Lens Ref | Activation | Planned Evidence Path |
| --- | --- | --- |
| `security-baseline@v1.0.0` | required | `specs/207-show-stopper-fixes/iterations/002/quality/lenses/security-baseline.md` |
| `robustness-baseline@v1.0.0` | required | `specs/207-show-stopper-fixes/iterations/002/quality/lenses/robustness-baseline.md` |
| `test-integrity@v1.0.0` | required | `specs/207-show-stopper-fixes/iterations/002/quality/lenses/test-integrity.md` |

## Notes

- Filled at planning time from the iteration plan (T001 to T019 as planned) instead of being held outside the
  repository until before-implement (`drift-log.md`, DRIFT-004). The rows are checked again against the
  approved tasks at before-implement.
- Runtime evidence (lens execution, test counts, mechanical-findings results) is collected after implementation lands;
  the gate is a planning-time artifact and that deferral is intentional.
