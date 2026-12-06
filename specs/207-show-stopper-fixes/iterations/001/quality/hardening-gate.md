# Hardening Gate: Iteration 001

**Schema**: v1
**Gate ID**: `pre-implementation-hardening`
**Feature Ref**: `specs/207-show-stopper-fixes/spec.md`
**Iteration Ref**: `specs/207-show-stopper-fixes/iterations/001`
**Requested Review Class**: `strongest-available`
**Effective Review Class**: `(pending hardening review)`
**Overall Verdict**: `ready`
**Approval Ref**: `—`
**Reviewed By**: Planner (Claude), planning-time analysis; the reviewer order codex, copilot covers the lenses at implement
**Reviewed At**: 2026-12-06T08:05:00Z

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

Each control names where it was decided. "203 plan" is `specs/203-beta5-stabilization/plan.md`, decided there and
carried unchanged; "new" is decided by this feature's plan (`specs/207-show-stopper-fixes/plan.md`) and was not a
203 decision.

| Concern | Category | Status | Evidence Basis | Runtime Evidence Status | Expected Controls | Blocking | Rationale | Approval |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `security-surface` | `security` | `addressed` | `planning-time-analysis` | `pending-post-implementation` | T009: the health check names a host setting that lacks the cross-session origin rule, and a case classes a peer session's message through the updated project's setting as not typed by the human (new; E36). T006: Claude Code is started only in a throwaway folder with a private configuration folder, no login, no credential copied or read; the real home's hook files are hashed before and after, and the folder is removed by exact path (agent CLI probes in scratch folders only: 203 plan, Test strategy; the rest new). T010: lint batches pass paths as arguments, relative to the project root, never through a shell string (new). T007: the update replay runs this tree's update path with a private home (new; 207 plan, Test Strategy). No new approval path: no script or `!` approval path (203 plan, Constraints). No new dependency (203 plan, Technical Context; 207 plan, Technical Context). | `true` | The trust boundary stays between the human's typed turn and the authority stores; iteration 001 changes no authority code. Its security surface is the host setting the update writes (a setting without the origin rule classes a peer session's message as the human's, E36), the one host launch for the measurement, and the lint launcher's argument passing. The maintainer's home hook files are outside every test's reach: hashed before and after every sweep, lane run, round and sync (decided in 203's iteration 002 hardening gate, operational row; 207 plan, Test Strategy). | `—` |
| `error-handling-expectations` | `robustness` | `addressed` | `planning-time-analysis` | `pending-post-implementation` | T010: a lint launch that cannot start is named with one step, and a single path over the limit is named and not looped (new; FR-006, FR-007). T004: an iteration with no ledger reads as "no ledger yet", never as "not started" (new; FR-013). T005: a refusal over a reserved evidence file name says the name is the cause (new; FR-015). T007: the health check names each command over the recorded bound and a host version the bound was not measured on, with the update as its fix (new; FR-001, FR-003). T002: a failing lane command keeps its suite's last lines (new; FR-027). T011: files the lint step repaired, clean before the run, are named and exempted, never a silent pass (new; FR-009). Each fix lands behind a test committed red with its count, positive and negative (203 plan, Work breakdown: every work item lands RED-first; two commits and one bug per fix commit from 203's retro, carried by the 207 plan, Test Strategy). | `true` | Every failure is reported where the human or the crew sees it, never silent, and never written as a different state (E13: an absent ledger rewritten as "not started"). The lint step's run time stays within seconds of today's (207 plan, Performance Goals). | `—` |
| `retry-idempotency-requirements` | `resilience` | `not-applicable` | `not-applicable` | `not-needed` | `—` | `false` | Iteration 001 adds no retry, no idempotency key and no transactional state (207 plan, Phase 1 Quality Planning: "The lint launch's failure path adds no retry"). The one property close to it is that a read writes nothing: T004 makes the task-progress read write nothing and T012 makes a preflight-only sync change no file; both are tested as error-handling and test-integrity targets, not as retries. | `—` |
| `test-integrity-targets` | `verification` | `addressed` | `planning-time-analysis` | `pending-post-implementation` | Named tests, each failing first: T001 `self-repo-review-integrity` on its own fixture, with the census exclusion removed and the census guard green; T002 `verification-plan-failure-text`; T003 `verification-plan-active-iteration`; T004 `task-progress-read-only`; T005 `task-progress-phase`; T006 `hook-command-bound`; T007 and T009 `update-replaces-released-hooks`; T010 `lint-gate-batching`; T011 `lint-gate-repaired-files`; T012 `lint-gate-preflight-only`. T008 is documentation, checked by markdownlint and review. Every new test file is named in a lane of `.specrew/verification-plan.json` in the commit that creates it (new; 203 plan, Test strategy, had census selection by name only). Through the shipped entry points (203 plan, Test strategy). Path, launch and line-ending changes (T010, T007) run the Linux subset in WSL before the push (203's iteration 002 DRIFT-048, a Linux-only red; 207 plan, Test Strategy). Before a review round, every lane green in the review layout, the preflight measured and the round's timeout sized from it (new; T003). | `true` | Positive and negative per fix; no test passes on a fixture that cannot fail (207 plan, Phase 2). A test that passes only on a rerun is a defect of the test or the code (203's iteration 002 hardening gate, test-integrity row). Runtime evidence (red counts, lane results, the measured preflight and the hook-command bound) goes to `iterations/001/quality/quality-evidence.md` and the drift log. | `—` |
| `operational-resilience-concerns` | `operability` | `addressed` | `planning-time-analysis` | `pending-post-implementation` | The hooks run the pinned engine at `52d8c3ef1`; this iteration's fixes do not reach them before review (203 plan, "When 203's changes reach the live hooks", items 1 and 3). Every `extensions/specrew-speckit` change syncs its `.specify` mirror in the same commit (203 plan, item 3, the inherited provider-mirror-parity rule) and its hash record in the same commit (new). The governed scripts the crew runs itself run from this worktree; if one breaks, the crew runs it from the pin and records it (203 plan, item 4). The pin advances only after the review sign-off, on the maintainer's typed line, after a full sweep of the exact target commit (203 plan, item 5; full sweep from 203's iteration 001 DRIFT-057). The tracked hook launcher and settings are not regenerated (new; the reviewer session's decision 11). | `false` | Specrew ships no server; its operability surface is which engine code the live hooks run and the maintainer's home hook files. CI is followed by run id after every push; a red, cancelled or skipped job stops the work, and a rerun needs the maintainer's word (207 plan, Constitution Check, Drift/Reconciliation Gate; the runner-fault watch item in Risks). | `—` |

## Lens Activation (Planning Baseline)

| Lens Ref | Activation | Planned Evidence Path |
| --- | --- | --- |
| `security-baseline@v1.0.0` | required | `specs/207-show-stopper-fixes/iterations/001/quality/lenses/security-baseline.md` |
| `robustness-baseline@v1.0.0` | required | `specs/207-show-stopper-fixes/iterations/001/quality/lenses/robustness-baseline.md` |
| `test-integrity@v1.0.0` | required | `specs/207-show-stopper-fixes/iterations/001/quality/lenses/test-integrity.md` |

## Notes

- Filled at planning time from the 207 plan's Phase 2 focus areas and `tasks.md` (T001 to T012); every control
  says whether 203 decided it or it is new here.
- Runtime evidence (lens execution, test counts, mechanical-findings results) is collected after implementation lands;
  the gate is a planning-time artifact and that deferral is intentional.
