# Tasks: show-stopper fixes (iterations 001, 002 and 003)

**Feature**: 207-show-stopper-fixes
**Plan**: [plan.md](plan.md)
**Iteration plan**: [iterations/001/plan.md](iterations/001/plan.md)
**Date**: 2026-12-06
**Effort unit**: story points. Iteration 001 plans 19 points; with E35's spent point (`704fb6dad`) it is 20 against the
cap of 20, as approved at the plan verdict (five iterations). Review is governed by the review budget, not by points.

The task ids here are the iteration plan's ids, T001 to T012, and the task ledger uses the same ids: one set, so a
session start cannot misread the iteration (entry E13 is this feature's own defect). Iterations 002 to 005 get their
tasks at their own tasks stage, continuing the numbering. (Iteration 002 did not continue it: its plan was approved
with ids that start again at T001. See the note at the head of the iteration 002 section below.)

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
- [x] T003 [US8] [Owner: Implementer] [Capacity: 2.0] **The inherited verification plan (E04).** Failing test first:
  `tests/unit/verification-plan-active-iteration.tests.ps1` (new) finds that the governance command names a sealed
  feature-203 iteration. Fix: the governance command finds the active iteration from the session state, and validates
  the changed scope when none is active; one lane `f207-i001-suites` names this feature's suites; the preflight is
  measured once in the review layout and the plan's timeout is sized from it, recorded in the iteration's quality
  evidence. Verify: the new suite, the lane guard, the measured run. (Trace: FR-045; E04)

## Phase 2: Session Start Against Iteration State

**Goal**: reading task progress writes nothing, and a session start leaves the iteration as it was.

- [x] T004 [US2] [Owner: Implementer] [Capacity: 2.0] **The task-progress read writes nothing (E13).** Failing test
  first: `tests/unit/task-progress-read-only.tests.ps1` (new) shows that `Get-TaskProgressSummary` rewrites the ledger
  and stamps `state.md` on every call. Fix: the summary computes in memory and writes nothing; the sync path writes only
  when a task entry changed; an iteration with no ledger reads as "no ledger yet" and the next status change or sync
  creates it. Every caller of the summary is listed in the commit and covered. Files: `scripts/internal/task-progress.ps1`,
  `scripts/internal/coordinator-resume.ps1`. Verify: the new suite, `tests/unit/task-progress-no-demotion.tests.ps1`,
  `tests/integration/task-progress-tracking.tests.ps1` in a private home, `tests/integration/sealed-iteration-writers.tests.ps1`.
  (Trace: FR-013; E13)
- [x] T005 [US2] [Owner: Implementer] [Capacity: 2.0] **No invented phase; the plan phase accepted; a reserved name
  named (E13).** Failing test first: `tests/unit/task-progress-phase.tests.ps1` (new) shows an absent phase written as
  `before-implement`, a finished iteration with differing task ids rewritten to "not started", a plan sync's `plan`
  phase refused by its own check, and a refusal over a reserved evidence file name that does not say the name is the
  cause. Fix: in `scripts/internal/task-progress.ps1` and `scripts/internal/sync-boundary-state.ps1`. Verify: the new
  suite, `tests/integration/iteration-state-truth.tests.ps1`, `tests/unit/crossing-mirrors.tests.ps1`. (Trace: FR-014,
  FR-015; E13)

## Phase 3: A Project on the Release Takes Input After the Update

**Goal**: the hook-command bound is measured; the update and the health check prove a released-form project works.

- [x] T006 [US1] [Owner: Implementer] [Capacity: 1.0] **Measure the hook-command bound (E01).** Failing test first:
  `tests/unit/hook-command-bound.tests.ps1` (new) finds no recorded bound in `hosts/claude/host.psd1`. Measurement:
  Claude Code started in a throwaway folder with a private configuration folder and no login, no credential copied or
  read, a dummy hook command of growing length, binary search on the refusal text; the real home's hook files hashed
  before and after; the throwaway folder removed by exact path. Record the Claude Code version, the date, the largest
  accepted and smallest refused lengths, and the bound at 20% under the largest accepted, in the manifest and in
  `iterations/001/quality/quality-evidence.md`. Verify: the new suite, `tests/unit/hook-command-length.tests.ps1` reading
  the recorded bound. (Trace: FR-002; E01)
- [x] T007 [US1] [Owner: Implementer] [Capacity: 2.0] **The update replaces released hook commands; the health check
  names what is wrong (E01, E32).** Failing test first: `tests/integration/update-replaces-released-hooks.tests.ps1`
  (new) writes a released-form settings file (four long Specrew commands and one user hook) into a temporary project,
  runs this tree's update path with a private home, and runs the health check: today the check names no over-long
  command and gives the hooks-install advice. Fix: the health check (`scripts/internal/specrew-hook-health.ps1`) names
  each command over the recorded bound and a host version the bound was not measured on, with the update as its fix;
  the deployer's entry replacement is changed only if the replay shows a released entry it does not recognise (all
  three copies of `deploy-refocus-hooks.ps1`). Verify: the new suite, `tests/integration/refocus-deploy.tests.ps1`, the
  home-isolation guard. (Trace: FR-001, FR-003; E01, E32)
- [x] T008 [US1] [Owner: Implementer] [Capacity: 0.5] **Release notes for Windows projects on Claude Code (E01).** No
  failing test (documentation): the next beta's notes in `CHANGELOG.md` say that every Windows project hosted on Claude
  Code must update; that returning to the previous release is not a recovery; and what to do instead (stay on the beta
  and report; if the hooks stop the session, set the hook disable switch, with nothing recorded while it is set).
  Verify: markdownlint; review. (Trace: FR-004; E01)
- [x] T009 [US6] [Owner: Implementer] [Capacity: 0.5] **The host setting carries the peer-session rule after the update
  (E36).** Failing test first: a case in T007's suite classes a peer session's message through the updated project's
  host setting, and a case runs the health check on a setting without the rule: today it says nothing. Fix: in the
  health check. Verify: T007's suite. (Trace: FR-005; E36)

## Phase 4: The Lint Step of a Boundary Sync

**Goal**: the lint step runs within the launch limits, its own repairs do not trip the next check, and a preflight run
changes nothing.

- [x] T010 [US1] [Owner: Implementer] [Capacity: 2.0] **Batches, relative paths, a named launch failure (E05).**
  Failing test first: `tests/unit/lint-gate-batching.tests.ps1` (new), with a recording stand-in for the lint launcher,
  shows one launch carrying every path as an absolute path, and a launch failure that escapes as a raw error. Fix:
  batches under 8,000 characters, relative paths from the project root, a launch that cannot start named with one
  step, a single path over the limit named and not looped; in both copies of `shared-governance.ps1` and in
  `scripts/internal/sync-boundary-state.ps1`. Verify: the new suite, `tests/integration/boundary-sync-markdownlint-gate.tests.ps1`,
  the Linux subset in WSL. (Trace: FR-006, FR-007; E05)
- [x] T011 [US1] [Owner: Implementer] [Capacity: 2.0] **The lint step's own repairs do not trip the working-tree check
  (E20).** Failing test first: `tests/unit/lint-gate-repaired-files.tests.ps1` (new) repairs one clean file in a fixture
  and shows the same sync's working-tree check refusing on it. Fix: the lint step returns the files it repaired; the
  check in `scripts/internal/gate-preflight.ps1` exempts those that were clean before the run and names them. Verify:
  the new suite, `tests/unit/gate-preflight.Tests.ps1`, `tests/unit/lint-gate-autofix-proceeds.tests.ps1`. (Trace:
  FR-009; E20)
- [x] T012 [US1] [Owner: Implementer] [Capacity: 2.0] **A preflight-only sync changes no file (E44).** Failing test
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

## Iteration 002: the beta45 blockers, the walk and the UTC rule (plan verdict, 2026-12-26)

**Iteration plan**: [iterations/002/plan.md](iterations/002/plan.md), approved on 2026-12-26 at 22:16 local.
**Effort**: 27 tasks, 25.5 story points against this iteration's 25.5. Review is governed by the review budget
(four rounds), not by points. T021, T022 and T023 joined on 2026-12-27 by the maintainer's decisions (spec.md,
the seventh, the ninth and the tenth decision), and T024 and T025 on 2026-12-28 (the twelfth decision), and T026 on 2026-12-28 (the thirteenth decision), and T027 and T028 on
2026-12-28 (the fourteenth decision), and T029 and T030 on 2026-12-28 (the fifteenth decision); the plan verdict
covered the other seventeen.

**The task ids start again at T001.** The iteration plan was drafted and approved with the ids T001 to T006, T008,
T010 to T017, T019 and T020, not with ids that continue iteration 001's T001 to T012 as the head of this file said
they would (iteration 002 DRIFT-009). They are kept, because the approved plan is the authority for the ids and the
task ledger is one file for each iteration. Two consequences:

- The entries below are not checkbox lines. The product reads this file's checkbox lines as iteration 001's task
  state, so a second unchecked T001 here could read as iteration 001's. The state of iteration 002's tasks is in the
  plan's task table and in `iterations/002/tasks-progress.yml`.
- In commit subjects and records a task of this iteration is written with its iteration, as "002 T001".

**Every task lands red first**, as in iteration 001: the failing test with its red count, then the fix, one bug for
each fix commit. Each fix's test starts from the refused state, does what the refusal says, and must then pass. A
defect that does not reproduce is reported and its task dropped, not fixed blind. On every commit that touches
`extensions/specrew-speckit`, the `.specify` mirror and its hash record change in the same commit. Every new test
file is named in a lane in the commit that creates it. Tests that reach the updater, init, start, the hooks command
or the deployer run with a private home, and the home hook files are hashed before and after. No task adds a gate, a
form or a typed line.

### Execution order (iteration 002)

002 T001; T012; T017; then T002, T003, T004, T005, T006, T008, T010 and T011, each with its T013 case in the same
pair of commits and its T014 case where the real-host driver has the agent part; T019; T015; T020; T014's run on the
release candidate when the driver and the candidate exist; T016 last. T021 was done directly after T001, by the
maintainer's decision of 2026-12-27. T022 is done beside T015, by the maintainer's decision of the same day.
T023 is done directly after T015, by the maintainer's decision of the same day. T024 is done before T020, and
T025 with T014, by the maintainer's decision of 2026-12-28. T026 is done after T024 and before T020.
T028 and then T027 are done after the first review round's fixes and before the second round.
T029 and T030 follow them, with one test file for both.

- T003 after T001 (the same landing path). T017 after T001 and T012 (the same store; its reproductions use the layer
  1 driver). T006 and T011 after T005. T008 and T010 after T004 (the same file).
- T014's run depends on the CI speed crew's driver. If it is late, the fallback is layer 1 plus that crew's scratch
  walk repeated on the candidate, and the maintainer decides then whether that is enough to tag.

### The blocker fixes

- **002 T001** [US5] [Owner: Implementer] [Capacity: 0.5] **A typed item deferral is recorded east of UTC (E221).**
  Failing test first: a new suite under `tests/unit/` drives the capture and the landing in the hosts' real order
  (the prompt hook, then the host's record of the message, then the turn end) with Claude Code and Codex record
  shapes, in a child process whose zone is east of UTC, and shows the deferral refused at once. Where the platform
  takes the zone from the environment (Linux, macOS) the test forces it; on Windows it reads the machine's offset
  and says so when the machine is not east of UTC. Fix: the item-deferral landing in
  `scripts/internal/bootstrap/HumanAuthorityStore.ps1` reads the capture's time through the store's own time reader,
  as an instant. Verify: the new suite, the existing item-deferral suites, the structural set. (Trace: FR-059; E221)
- **002 T002** [US3] [Owner: Implementer] [Capacity: 2.0] **A carried-over project can start its review (E220).**
  Failing test first: a fixture whose before-implement approval is on record while the step record names another
  iteration; the review launch refuses with "no before-implement approval", and a refused sync leaves `plan.md`
  changed. Fix: the review command runs the stale-record repair itself before its budget check; the refusal names
  the real cause and one step that works; the budget snapshot records the grant on the approved iteration's
  campaign; a refused sync changes no file. In `scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1`,
  `scripts/internal/sync-boundary-state.ps1`, `scripts/specrew-review.ps1` and both copies of
  `shared-governance.ps1`. Verify: the new suite with a message test for the refusal, the review-campaign suites.
  (Trace: FR-060; E220; SC-005)
- **002 T003** [US5] [Owner: Implementer] [Capacity: 1.5] **One definition of an open hardening concern, and no
  second copy of the approval (D-8, D-10).** Failing test first: the closeout refuses and names a concern as open;
  the deferral line it offers is answered with "nothing to defer"; after a recorded deferral the governance check
  refuses the gate file's header twice. Fix: the hardening deferral decides "open" from the closeout's own
  evaluation; the check asks for no gate-level reference when every deferred row names a decision with the human's
  approval, and accepts the header verdict as computed or as the stale `ready`. The negative case stays: a deferred
  row with no approved decision is still refused. In both copies of `shared-governance.ps1` and of
  `validate-governance.ps1`. Verify: the new suite, the hardening-gate suites. (Trace: FR-061; D-8, D-10)
- **002 T004** [US3] [Owner: Implementer] [Capacity: 1.5] **Scoped validator runs do not judge closed iterations
  (D-5).** Failing test first: three fixtures, one for each reported instance (a retro wording rule on a sealed
  iteration; a review launch refused on a closed iteration's hardening rows; a closed iteration's review evidence
  read as stale once the next iteration is implemented). Fix: closed iterations are filtered from scoped runs as
  they are from full runs; one named explicitly is reported as history. Verify: the new suite, the validator scope
  suites, a long-lived branch fixture validated from the project root. (Trace: FR-062; D-5)
- **002 T005** [US5] [Owner: Implementer] [Capacity: 1.0] **The line a review stop offers works after a major
  finding (E219).** Failing test first: a round with one major finding; the offered stop line, typed and taken
  through the hook, is refused because the stop record carries no count. Fix: the stop-here landing no longer
  compares against a count the stop record does not carry. In `review-campaign-orchestrator.ps1` and
  `review-authority-core.ps1`. Verify: the new suite, the stop-answer suites. (Trace: FR-063; E219)
- **002 T006** [US5] [Owner: Implementer] [Capacity: 1.5] **Sign-off after every finding is deferred (E216).**
  Failing test first: every open finding of the last round deferred by typed lines; the sign-off sync refuses over a
  records-only change, and the preflight-only run reports success without reaching that gate. Fix: the sign-off
  gate's records-only rule reads the typed deferrals in the campaign's finding ledger; the preflight-only sync
  reaches the gate. In `review-signoff-evidence-gate.ps1` and `scripts/internal/sync-boundary-state.ps1`. Verify:
  the new suite, the sign-off gate suites. (Trace: FR-064; E216)
- **002 T008** [US3] [Owner: Implementer] [Capacity: 0.5] **A deferral naming several requirements satisfies each
  (D-1).** Failing test first: one decision that names two requirements; the governance check finds it for neither
  Gap Ledger line. Fix: the check matches each listed requirement. In both copies of `validate-governance.ps1`.
  Verify: the new suite, the Gap Ledger suites. (Trace: FR-066; D-1)
- **002 T010** [US3] [Owner: Implementer] [Capacity: 1.0] **The retro scaffold's drafts and the seal are not changed
  source (D-6, E16).** Failing test first: after the product's own retro scaffold the governance check says source
  files changed since the review. Fix: the scaffold writes no draft where the accepted artifact exists; a pending
  draft and the iteration seal are not counted as changed source. In `scaffold-retro-artifact.ps1`,
  `scaffold-reviewer-artifacts.ps1` and `validate-governance.ps1`, both copies. Verify: the new suite, the retro
  scaffold suites. (Trace: FR-068, FR-022; D-6, E16)
- **002 T011** [US5] [Owner: Implementer] [Capacity: 1.0] **The override-block choice no longer records the human's
  acceptance (E218). A removal.** Failing test first: the review command's override-block choice, run for a campaign
  review with a run id and a reason, writes a human disposition and the sign-off gate then allows. Fix: the campaign
  branch writes no disposition; the branch for a degraded run is unchanged; the menu entry and the three guides say
  what the choice now does. In `scripts/specrew-review.ps1`, `continuous-co-review-navigator.ps1`,
  `docs/user-guide.md`, `docs/api-reference.md`, `docs/troubleshooting.md`. Verify: the new suite, the review
  command suites. (Trace: FR-069; E218)
- **002 T020** [US3] [Owner: Implementer] [Capacity: 0.25] **The closeout guidance does not tell the agent to write
  a state the gate refuses (the scratch walk's fourth finding).** First commit: find the guidance text and reproduce
  the refusal in a fixture (follow the guidance, run the closeout sync, see it refuse). If it does not reproduce, the
  task is reported and dropped. Fix: a change of text only, with the mirror; no check is added. Verify: the
  reproduction passes; the text-parity suites. (Trace: FR-071)
- **002 T021** [US3] [Owner: Implementer] [Capacity: 0.5] **The validator does not demand a state line that no
  writer writes (iteration 002's DRIFT-013).** Failing test first: a new suite under `tests/unit/` builds an
  executing iteration of a feature numbered 13, lets the product's own scaffold write `state.md` and the product's
  own task writer mark a task, and shows the validator failing on the missing phase line and iteration status
  line. Fix: in the validator's state check a missing phase line or iteration status line is not a failure; a
  line under a wrong label still fails and the six fields the scaffold writes stay required; with the mirror and
  its hash record. The one older case that asserts the removed rule is changed. Verify: the new suite,
  governance on iteration 002's own folder, the validator's neighbours, the structural set. (Trace: FR-072)
- **002 T022** [US3] [Owner: Implementer] [Capacity: 0.5] **`specrew init` does not stop for a missing GitHub
  command-line tool (iteration 002's DRIFT-033).** Failing test first: a new suite under `tests/unit/` loads
  `scripts/init/preflight.ps1` and asks which results of the dependency check stop init, without running init. A
  missing gh alone does not stop and is printed as optional; a missing or outdated required tool stops; with
  nothing outdated nothing throws under strict mode. Fix: the decision and its printed report move into a
  function in `scripts/init/preflight.ps1`, and `scripts/specrew-init.ps1` calls it. Verify: the new suite on
  Windows and on Linux, the structural set. That init as a whole still passes is shown by CI's init steps, not
  on the crew's machine. (Trace: FR-073)
- **002 T023** [US3] [Owner: Implementer] [Capacity: 0.5] **On a second feature the line the specify refusal
  offers works when the spec is already written (iteration 002's DRIFT-036).** Failing tests first: a new suite
  under `tests/integration/` takes the provider's two functions by its syntax tree and asks which features are
  offered for an open workshop question and which one the resolve picks; and the walk on the stored older project
  takes the spec-first order, where it stops at specify. Fix: the list is built by one function in
  `extensions/specrew-speckit/scripts/specrew-conformance-provider.ps1`, which also offers the feature the
  project's feature record names; the mirror and its hash record in the same commit. Verify: both suites on
  Windows, the new suite and the walk on Linux, the provider's neighbours, the structural set. (Trace: FR-074)
- **002 T024** [US3] [Owner: Implementer] [Capacity: 0.25] **The drift log that Specrew scaffolds for an iteration
  names no person (iteration 002's DRIFT-038).** Failing test first: a suite under `tests/integration/` runs the
  scaffold in a temporary project and asserts that the drift log it writes names the project's human owner by role
  and holds no person's name. Fix: the one line in
  `extensions/specrew-speckit/scripts/scaffold-iteration-artifacts.ps1`; the mirror and its hash record in the
  same commit. Verify: the suite on Windows and Linux, the scaffold's neighbours, the structural set.
  (Trace: FR-075)
- **002 T025** [US3] [Owner: Implementer] [Capacity: 0.25] **Walk, layer 2: the upgrade walk's case file.** The
  published 0.40.0-beta44 takes a project to its feature closeout; the candidate's update command runs on that
  project inside the walk's private home; a second feature then goes through all nine stages under the candidate.
  The case file is written under `tests/real-host/cases/207/` in the CI speed crew's case format, for the driver
  that crew builds, and is run once on the release candidate with T014's run; the result names the driver's
  commit. It is required before the release, by the maintainer's decision of 2026-12-28. (Trace: FR-048)
- **002 T026** [US3] [Owner: Implementer] [Capacity: 0.5] **A review round still starts when the conversation
  file of the before-implement approval is gone (iteration 002's DRIFT-036, the second thing).** Failing tests
  first. A suite under `tests/unit/` calls the launch's authority check on both of its paths (a stored budget
  grant, and the floor with no grant yet): the approval's turn has its ledger row and the file is not at its
  path, accepted and journaled as unverified; the file is at its path and does not hold the message, refused as
  today; the turn has no ledger row, refused as today; the shared sender check that the boundary matcher and the
  stop lines call still refuses the approval. A suite under `tests/integration/` walks the stored older project
  with the conversation file moved away before the first review round, through the round and the four crossings
  after it to the feature closeout. Fix: the launch's authority check in
  `scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1` and one reader and one journal writer
  in `scripts/internal/bootstrap/HumanAuthorityStore.ps1`. Verify: both suites on Windows and Linux, the launch's
  neighbours, the structural set. (Trace: FR-076)
- **002 T027** [US3] [Owner: Implementer] [Capacity: 0.25] **The review stop says what applies a typed line (the
  fourteenth decision).** Failing tests first: the suite that reads the agent's note at a review stop expects the
  sentence that the human's typed lines are applied by the next review command or by the sign-off sync,
  whichever runs first, and that the review command starts a round only if one is due; the suite that pins the
  stop's sentence for a stored line expects "applied at the next review launch or at the sign-off, whichever
  comes first". Fix: one sentence in `scripts/internal/continuous-co-review/continuous-co-review-navigator.ps1`
  and one in `scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1`. Done after T028, whose
  behaviour the sentences describe. Verify: both suites, the suites that check the wording of stops, the
  structural set. (Trace: FR-077)
- **002 T028** [US3] [Owner: Implementer] [Capacity: 1.0] **The review sign-off sync applies the human's stored
  typed stop lines itself (the fourteenth decision).** Failing tests first. A suite under `tests/integration/`
  asks the sign-off of the boundary sync in its own process with no review command after the typed lines: a
  question the crew asked, a typed deferral for each of three major findings and no answer in the human's own
  words, each line recorded and the sign-off offered with no partial sign-off line; the same with the question
  also answered; a stop the engine raised because the reviewer changed its frozen copy holds with every finding
  deferred; the crew's question holds with one finding still open, the refusal naming it; a line of another
  review, a stored line that no typed message stands behind and lines typed at a stop that has since been closed
  are not applied; the preflight-only run names the lines, says that the sync's answer can differ and writes
  nothing. Function cases under `tests/unit/` for the sign-off gate's reading of the crew's question. Fix: the
  sign-off gate's entry in `scripts/internal/continuous-co-review/signoff-gate-wiring.ps1`, the gate's reading
  of a pending stop in `scripts/internal/continuous-co-review/review-signoff-evidence-gate.ps1`, two readers in
  `scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1`, and a read-only switch on the store
  reader in `scripts/internal/bootstrap/HumanAuthorityStore.ps1`. Verify: the suites, the review loop's and the
  sign-off's neighbours, the structural set; a lane of its own in the review's preflight. (Trace: FR-078)
- **002 T029** [US3] [Owner: Implementer] [Capacity: 0.5] **A Gap Ledger line that names a requirement and a
  finding accepts the human's deferral of either (the fifteenth decision).** Failing tests first, in a suite
  under `tests/integration/` shared with T030 that runs the no-gap closure rule of the governance check in its
  own process: the finding's deferral alone passes the line; the requirement's deferral passes it as before;
  with neither the line is refused once, and the refusal names the requirement line and says that the finding's
  deferral typed at the review stop also answers; a deferral of another finding and an entry that names no item
  do not answer by the finding; a line that names a requirement alone keeps its message. Fix: the gap loop of
  `extensions/specrew-speckit/scripts/validate-governance.ps1`, with its deployed copy and the copy's record.
  Verify: the suite, the governance check's neighbours with one whole-repository run that includes closed
  iterations, the structural set. (Trace: FR-079)
- **002 T030** [US3] [Owner: Implementer] [Capacity: 0.5] **The typed requirement deferral is accepted when
  every tracing task is done (the fifteenth decision).** Failing tests first, in the suite shared with T029,
  typing the line as the prompt hook captures it and landing it as the turn end does, each in its own process:
  one decision is recorded for the requirement, the human is not told there is nothing to defer, the decision
  says that the tasks were done and that a gap is deferred, and the governance check then passes the line; with
  the tasks done only in an earlier iteration the decision is for the active iteration and its check passes;
  open tasks in an earlier iteration are deferred there and a done task is still refused. The case that pinned
  the refusal, in `tests/unit/review-stop-answers.Tests.ps1`, leaves that file's list of refused lines. Fix: the
  target rule and the captured fact in `extensions/specrew-speckit/scripts/shared-governance.ps1`, with its
  deployed copy and the copy's record, and the decision's rationale in
  `scripts/internal/bootstrap/HumanAuthorityStore.ps1`. Verify: both suites, the typed deferral's neighbours,
  the structural set. (Trace: FR-080)

### The UTC rule

- **002 T017** [US5] [Owner: Implementer] [Capacity: 1.5] **Stored times on the authority and hook path are read as
  UTC.** Each place on that path that parses or compares a stored time (about 20, found by a search and not yet
  read) is read; where its behaviour changes with the machine's zone a failing test comes first, driven through the
  layer 1 driver; the fix goes through that load domain's existing time reader. The three readers stay three and
  none is added. The places and their classes are listed in the drift log, with the `first_seen` field of the hook
  journal's health record. Verify: the new cases, the store suites, the structural set. (Trace: FR-070)
- **002 T019** [US5] [Owner: Implementer] [Capacity: 1.0] **The proof east and west of UTC.** The time-handling
  tests and layer 1 of the walk run with the zone east and west of UTC on Linux, and east on this Windows machine. A
  test in the repository's own suite fails on a new zone-less parse outside the readers, with a short list of the
  reviewed safe places; if that list would pass about twenty entries it is reported before it is written. The CI
  job step that sets the Windows runner's zone is a workflow change and is made only on the maintainer's word.
  Verify: the suites in both zones; the new test fails on a planted zone-less parse. (Trace: FR-070)

### The walk and the release text

- **002 T012** [US3] [Owner: Implementer] [Capacity: 2.0] **Walk, layer 1: the driver.** A test driver under
  `tests/support/` builds a temporary project with a private home and runs the product's own hook program in each
  host's real order, with records in that host's shape (Claude Code and Codex), through the lifecycle's stages; one
  variant runs east of UTC. It asserts on stored records: whether an approval was opened is read from the
  pending-verdict artifact, never from a sync's "success" field, and a preflight-only success is never read as proof.
  It records hook times. Its suite is named in a new lane for this iteration in `.specrew/verification-plan.json`
  and runs in CI on every push through the existing jobs; if that needs a workflow change, it is reported for the
  maintainer's word. First commit: the driver's own test, red, on one stage. (Trace: FR-048; SC-003)
- **002 T013** [US3] [Owner: Implementer] [Capacity: 1.5] **Walk, layer 1 cases.** For each refusal fixed by T001
  to T011: start from the refused state, do what the message says, and reach the next step. Each case is written in
  the same pair of commits as its fix, so it is red at the test commit and green at the fix. (Trace: FR-048; SC-003,
  SC-005)
- **002 T014** [US3] [Owner: Implementer] [Capacity: 2.0] **Walk, layer 2, this crew's part.** Case files in the CI
  speed crew's format under `tests/real-host/cases/207/`: the human's lines (typed as the line the product itself
  offered, where the line carries authority) and expectations on stored records and exit states, for the fixes whose
  effect is in records (E220, E219, E216, D-8 with D-10, D-5, D-6, E218 and the deferral records of E221). A case
  whose agent part the driver does not have stays a layer 1 case only and is named in the task's record. Then the
  run on the release candidate as packed, before the tag, with its transcript and timings kept. Claude Code on
  Windows with a scripted model; Codex, Linux, a CI run of this layer and a real model are not in beta45. The walk's
  scripted agent pastes the independent-review block and classifies each Gap Ledger entry at sign-off, as the
  guidance says. (Trace: FR-048; SC-003)
- **002 T015** [US3] [Owner: Implementer] [Capacity: 1.5] **Walk, older-beta variant.** A stored snapshot of a
  project in an older beta's state under `tests/fixtures/`, walked by layer 1: the stale step record; closed
  iterations on an unmerged branch; an installed module older than the project (S-1); an old open iteration with a
  changed project-wide file (D-11). A real-host run of the snapshot is the driver's next slice, not this
  iteration's. (Trace: FR-048; SC-003)
- **002 T016** [US3] [Owner: Implementer] [Capacity: 0.5] **Release text.** What beta45 fixes for a user stopped on
  beta44, the known issues it closes and the ones that stay open, and what the release test proves and does not
  prove. In `CHANGELOG.md` and the release notes. A line that reports a decision of the maintainer goes to the
  reviewer session first. (Trace: FR-048)

### Traceability, iteration 002 (both ways)

| Requirement | Tasks (iteration 002) |
| --- | --- |
| FR-059 | T001 |
| FR-060 | T002 |
| FR-061 | T003 |
| FR-062 | T004 |
| FR-063 | T005 |
| FR-064 | T006 |
| FR-066 | T008 |
| FR-068 | T010 |
| FR-022 | T010 |
| FR-069 | T011 |
| FR-070 | T017, T019 |
| FR-048 | T012, T013, T014, T015, T016, T025 |
| FR-071 | T020 |
| FR-072 | T021 |
| FR-073 | T022 |
| FR-074 | T023 |
| FR-075 | T024 |
| FR-076 | T026 |
| FR-077 | T027 |
| FR-078 | T028 |
| FR-079 | T029 |
| FR-080 | T030 |

| Success criterion | Tasks (iteration 002) |
| --- | --- |
| SC-003 (the replay needs no hand edit, no internal script and no reading of engine source) | T012 to T015 |
| SC-005 (each changed refusal names what it found and one next step, shown by a message test) | T002, T013 |
| SC-009 (the home hook files are unchanged) | every task, by the rule above |
| SC-010 (the full sweep and the three CI workflows green on the closing head) | the iteration's closing head |

- Every task of iteration 002 traces to at least one requirement and one user story (US3 or US5); every requirement
  in iteration 002's scope has at least one task. No orphan either way.
- SC-001, SC-002, SC-004 and SC-006 to SC-008 belong to requirements outside iteration 002.
- FR-070 is in iteration 002 for the authority and hook path and its proof; the rest of the code comes after it.

### Verification commands, iteration 002

```powershell
# The iteration's own folder:
pwsh -NoProfile -File .specify/extensions/specrew-speckit/scripts/validate-governance.ps1 -ProjectPath . -IterationPath specs/207-show-stopper-fixes/iterations/002
# One suite:
Invoke-Pester -Path tests/unit/<suite>.Tests.ps1 -Output Detailed
```

## Iteration 003: beta46, a review that ends (plan verdict, 2026-12-31)

**Iteration plan**: [iterations/003/plan.md](iterations/003/plan.md), approved on 2026-12-31 at 01:54 local.
**Effort**: 24 tasks, 18.0 story points against the cap of 20: 21 tasks at 15.25 at the plan verdict, and T022 to
T024 at 2.75, joined on 2026-12-31 by the maintainer's decision (spec.md, Amendment 5; iteration 003's DRIFT-013).
T024 was sized the same day, from the CI speed crew's first table. Later the same day the maintainer added the
rest of the slow turn end, T025 to T027 at 2.5, and moved T019 and T021 (1.0) to the next beta (spec.md, Amendment
6; DRIFT-016): 27 tasks, of which 25 are built here, at 19.5 of 20. Review is governed by the review budget (four
rounds), not by points. An item that arrives after the first review round goes to the following iteration unless
the maintainer says it blocks the release.

**The task ids start again at T001**, as iteration 002's did (its DRIFT-009). The entries below are not checkbox
lines, for the reason given at the head of the iteration 002 section. The state of iteration 003's tasks is in the
plan's task table and, once implementation starts, in `iterations/003/tasks-progress.yml`. In commit subjects and
records a task of this iteration is written with its iteration, as "003 T001".

**This iteration is before a release.** Beta46 is cut from it, so its own review runs as reviews run today: a
product change after its last round asks for another round. What it builds for an iteration that is not before a
release is proved by suite cases and by three real-host walk cases, not by this iteration's own sign-off.

**One new refusal, and no other** (FR-088, 003 T015). No other task adds a refusal, a form or a typed line. A task
that turns out to need one stops, and goes to the reviewer session before anything is built.

**Every fix task lands red first**: the failing test with its red count, then the fix, one bug for each fix commit.
A defect that does not reproduce is reported and its task dropped, not fixed blind. T001, T002 and T021 change
tests or the verification plan only, so they have no product fix to pair; each records the run before and the run
after. On every commit that touches `extensions/specrew-speckit`, the `.specify` mirror and its hash record change
in the same commit. Every new test file is named in a lane in the commit that creates it. Every fix commit's
neighbours include the structural set. No suite that starts a real host program is run on this machine, and no
Codex run of any kind; such suites are named as not run in each report. The home hook files are hashed before and
after anything that could reach them.

### Execution order (iteration 003)

003 T001; T002; T003; T004; T005; T020; T022; T023; T025; T026; T027; T024's first part; T030; T028; T029; T032;
T031; T033; T024's second part; T006; T007; T008; T009; T010; T011; T012; T013; T014; T015; T016; T017; T034;
T018; T035. T024's third part when T022's record from a real turn exists. T019 and T021 are not built in this iteration.

- T001 and T002 first: T001 makes the release check's two files honest on this branch, and T002 is owed before the
  first review round and changes no product file.
- T003 before any task of proposal 224: after a fix the derived block says that no run covers the current source,
  so without T003 no fix-forward case can pass both in the project and in a clean clone.
- T005 before T008 (the same lines of the gate, designed together in T005's first commit). T008 after T007 (its
  cases need the field T007 adds). T020 directly after T005, so that the first real-host walk case can turn green.
- T010 after T009 (the same listing and packet). T012 needs T011's reader and T003. T013's check uses T008's
  reader. T014 extends what T010 made. T017 after T014 and T006.
- T018 depends on the CI speed crew and on T005, T012, T014 and T017.
- T019 and T021 last. They are the first to leave if the maintainer wants room: T019 first, then T021.
- T022 and T023 directly after T020 and ahead of T006, as the reviewer session set the order on 2026-12-31: T022
  first, because it is the smallest and every later turn on a real machine then shows its times. They work in the
  hook dispatcher, the hook deployer and the two bootstrap stores; proposal 224's tasks work in the review
  orchestrator, the sign-off gate, the intake and the reviewer's prompt, so the chain from T006 is not disturbed.
- T025, T026 and T027 after T023 and ahead of T024, as the reviewer session set the order on 2026-12-31. T025's
  first step is the reading of the other readers of a conversation file, with the list sent to the reviewer
  session before any fix. T025 and T026 are built together and measured together: the proof written again does not
  reach the acceptance without the cheaper check and the sooner first proof.
- T024's first part directly after T026, as the reviewer session set it on 2027-01-01 after the crew's timing: a
  stored proof still paid for two passes over the ledger, so the three are pushed and measured as one block.
- T030, T028, T029 and T031 after that block and ahead of T024's second part, as the reviewer session set the
  order with the maintainer's decision of 2026-12-31 (spec.md, Amendment 7). Each is red first. The lifecycle
  lanes run before a push where the dispatcher, the deployer or the handover provider is touched.
- T032 before T031, as the reviewer session set the order with the maintainer's decision of 2027-01-01 (spec.md,
  Amendment 8): no commit of T031 was in progress.

### The small items first

- **003 T001** [US8] [Owner: Implementer] [Capacity: 0.25] **The release-check tests judge their closed fixtures
  again.** The hardening test is taken as the release branch has it, with the same names and the same content, so
  that a later merge meets no conflict: `tests/integration/validator-hardening-iteration2-approval-reuse.ps1`,
  `tests/integration/validator-hardening-iteration2-over-claim.ps1` and
  `tests/support/validator-hardening-iteration2.ps1`, the one old file removed, and the support file's validator
  helper passing `-IncludeClosed`. The four validator calls of
  `tests/integration/substantive-interaction-model-boundary-discipline-test.ps1` pass it too. With the two files
  travel their places in `.specrew/release-gate-suites.txt`, in
  `tests/unit/every-suite-is-named-by-a-lane.tests.ps1`, in `tests/unit/overclaim-dirty-check-separator.tests.ps1`
  and in the limit table of `tests/full-powershell-test-sweep.ps1`: exactly the two entries of 2400 seconds, and
  nothing else from that table. Before the commit, both lane files, the CI registry, the workflow files and the
  census are read for the old file's name. Tests only. Verify: the two files and the boundary-discipline test, run
  and judged, with their measured times written in the quality evidence; the lane-naming suite; the structural
  set. (Trace: FR-062; SC-010)
- **003 T002** [US8] [Owner: Implementer] [Capacity: 0.5] **The slow lane is split.** The lane
  `f203-i001-t008-suites` holds fourteen suites under one limit of 1500 seconds, and its recorded times are 1152
  to 1268 seconds. It is split in `.specrew/verification-plan.json`. Each new lane is measured once in the review
  layout with the real environment, and its limit comes from that measurement and is stated. No product file
  changes. Done before this iteration's first review round. Verify: each new lane green in the review layout; no
  suite lost and none named twice; the lane-naming suite. (Trace: FR-101)
- **003 T003** [US3] [Owner: Implementer] [Capacity: 0.5] **A review record's derived block passes in the project
  and in a clean checkout (B5F-049).** Failing test first: one review record with its derived block is judged by
  the governance check in a project that holds the review store and in a clean clone of the same commit that holds
  none; today it cannot pass in both. Fix, in `extensions/specrew-speckit/scripts/validate-governance.ps1`: where
  the checkout holds no review store that can speak for the record, a block in the record is not compared and is
  reported as not recomputed here, a warning; with a store nothing changes. The limit, stated: after this a block
  edited by hand is refused only where a review store exists. Verify:
  `tests/continuous-co-review/unit/review-derived-independence.Tests.ps1`,
  `tests/integration/review-record-survives-its-own-commit.tests.ps1`, one whole-repository run of the check with
  `-IncludeClosed` (the check's scope changes), the structural set. (Trace: FR-081; B5F-049)
- **003 T004** [US3] [Owner: Implementer] [Capacity: 0.5] **A refused sync undoes only the writes its own writer
  reported.** The four prepared commits are brought in as they are and in their order: the red test; the fix (a
  refused sync undoes the writes its writer reported, and no longer compares before and after); the pins for the
  two line writers; the pin for a free answer at the sign-off. The six files they touch are unchanged since the
  commits were written; if one has changed by then, the task stops and reports. Verify: the first commit's red
  count on this branch, then green; the neighbour suites of `shared-governance.ps1` and
  `scripts/internal/sync-boundary-state.ps1`; the structural set. Closes `finding-c29032ccadd66368`, which the
  maintainer deferred to the release after beta45 at 21:07:41 local on 2026-12-29. (Trace: FR-060)

### A review that ends, and a decision that keeps

- **003 T005** [US3] [Owner: Implementer] [Capacity: 0.5] **The sign-off after a round with nothing new.** First
  commit: a short design note in the iteration folder for the gate lines this task shares with 003 T008. Failing
  test first, two of the eleven cases: a last round that answered the earlier findings and lists no new gating
  finding, with an earlier finding deferred, is refused the ordinary sign-off today; and an empty list with no
  answers, which must stay refused. Fix, in
  `scripts/internal/continuous-co-review/review-signoff-evidence-gate.ps1`: such a round authorizes the ordinary
  sign-off once each finding still open is deferred or dropped, on the reviewed tree and after the record is
  committed. No new typed line and no new form: every line that works on beta45 keeps working. Verify: the two
  cases, the sign-off gate's suites, the structural set. (Trace: FR-095, FR-097; SC-003)
- **003 T020** [US3] [Owner: Implementer] [Capacity: 0.25] **The review command's exit code.** Failing test first:
  the review command, run when typed lines are waiting, the review has ended and no round is to start, applies the
  lines and ends with exit code 1, as the CI speed crew's walk on beta45 showed. Fix, in
  `scripts/specrew-review.ps1` and the orchestrator: exit code 0 in that case, and every other exit code as it is.
  Verify: the new case, the review command's suites, the structural set. (Trace: FR-100)
- **003 T006** [US5] [Owner: Implementer] [Capacity: 1.0] **The reviewer is told what the human closed.** Failing
  test first: a campaign with one finding the human deferred and one they dropped; the next round's scope names
  neither. Fix, in the campaign orchestrator and `reviewer-candidate-prompt.md`: under a heading of their own the
  scope gives each closed finding's id, title, place, what was decided and, for a deferral, where to, with the
  instruction not to report it again unless the code there got worse, and to name the earlier id if it does. The
  heading "Open findings from earlier rounds." and its lines stay exactly as they are. Verify: the new cases, the
  orchestrator's suites, the structural set. (Trace: FR-091)
  **As built** (2027-01-01): The decided findings stand in the brief under "Findings the human already decided",
  after the open ones. Past 10000 characters of brief a finding is named by id and decision only, past 13000 the
  rest are counted; the brief and a warning to the crew say how many.
- **003 T007** [US5] [Owner: Implementer] [Capacity: 1.0] **A finding may name an earlier finding.** Failing test
  first: a candidate finding that carries `earlier_finding_id`; today the contract has no such field. Fix: the
  contract takes the field, the intake refuses an id that no finding of the feature carries and says which, and
  the stored finding keeps it. A finding without the field behaves as today. Nothing is matched by text;
  `lineage_id` stays for display. Verify: the three cases (a known id, an unknown id, no id), the intake's and the
  contract's suites, the structural set. (Trace: FR-092; SC-005)
  **As built** (2027-01-01): The unknown id alone is refused, and the finding opens as new (the ruling in FR-092);
  the round report has a section "Earlier Findings Named".
- **003 T008** [US5] [Owner: Implementer] [Capacity: 1.5] **A decision keeps while the place is unchanged.** First
  step: the stored fact's contract is read; if it does not allow the comparison against the tree the earlier
  finding was reported on, that is reported before anything is built. Failing test first, two of the eleven cases:
  a closed finding reported again with its earlier id and an unchanged place opens today; the same after a change
  at the place must open, with the note that it was decided earlier. Fix: one shared reader gives the paths at a
  finding's place; a finding that names a closed earlier id does not open while each of those paths is the same in
  the tree the earlier finding was reported on and in the tree now reviewed. The comparison is per path. A finding
  reported again at a higher severity than when it was decided opens. Verify: the two cases, the gate's, the
  orchestrator's and the core's suites, the structural set. (Trace: FR-093)
  **As built** (2027-01-01): `Test-ReviewFindingPlaceUnchanged` compares both places with the files the decided
  finding was reported on. The stored fact's contract allowed it, so nothing was changed in it.
- **003 T009** [US5] [Owner: Implementer] [Capacity: 0.5] **"Reported again; decided earlier".** Failing test
  first: the round report, the packet and the listing show such a finding as new. Fix: they say "reported again;
  decided earlier" and never show it as new; the round report counts re-reports kept closed against re-reports
  reopened. Verify: the message cases, the report's and the packet's suites, the structural set. (Trace: FR-094)
  **As built** (2027-01-01): The line names the decided finding and, where they differ, the earlier place and
  severity; the report says "Reported again: N kept closed, M reopened."
- **003 T010** [US7] [Owner: Implementer] [Capacity: 0.75] **What the sign-off leaves behind is named.** Failing
  test first: after a sign-off with one finding deferred and one dropped, the packet only counts them, the
  partial-line path leaves the listing empty, and the retro says the review left nothing behind. Fix: the packet,
  the listing and the retro name each deferred finding with its destination and each dropped finding; the
  partial-line path fills the listing, and its packet says the sign-off is partial. The listing keeps its present
  field with the kinds an older deployed retro scaffold knows, and the new states go in a field that scaffold does
  not read; one case reads the new listing with the older scaffold. When it lands, the listing's field names and
  the packet and retro wording go to the CI speed crew, with a copy to the reviewer session. Verify: the cases,
  the retro scaffold's suites, the mirror and its hash record, the structural set. (Trace: FR-096, FR-032)
  **As built** (2027-01-01): The listing has the new states in the field `decided`; the packet file has "Left
  behind by this sign-off" with one line for each finding.

### Fix forward

- **003 T011** [US3] [Owner: Implementer] [Capacity: 0.75] **A plan says whether its iteration is before a
  release.** Failing test first: a plan that states it is not before a release; today nothing reads the statement.
  Fix: the plan scaffold and the plan template carry the statement, the planning step fills it in, the plan
  approval shows it, and one reader in `shared-governance.ps1` gives it to the gate. A plan that does not say is
  before a release, so a project behaves after an upgrade as it does today. When it lands, the exact statement and
  its file go to the CI speed crew. Verify: the reader's cases (says yes, says no, does not say), the scaffold's
  and the template's suites, the mirror and its hash record, the structural set. (Trace: FR-082)
  **As built** (2027-01-01): The statement is `**Before a Release**: yes` or `no` in the iteration's plan, or
  `**Before a Release (iteration NNN)**` in the feature's plan; if any says yes, or none can be read, it is before
  a release.
- **003 T012** [US3] [Owner: Implementer] [Capacity: 1.5] **Fix forward at the gate.** Failing test first, three of
  the eleven cases: a fix after the round in an iteration that is not before a release is refused the sign-off
  today; the same before a release must ask for a round, as today; a gating finding with no deferral, drop or
  recorded fix must hold the sign-off, as today. Fix, in the sign-off gate: when the iteration is not before a
  release, the last result is complete, valid and contained, and every open gating finding is deferred, dropped or
  has a recorded fix, the sign-off opens over the changed tree, also for a blocking finding. Verify: the three
  cases in the project and in a clean clone, the gate's suites, the structural set. (Trace: FR-083, FR-086,
  FR-087; SC-003)
  **As built** (2027-01-01): The reason is `fixed-after-the-round`. The review command tells the crew how to
  record a fix when a finding is open and the iteration is not before a release. Since T015, the reason before a
  release is `fixes-not-reviewed`.
- **003 T013** [US3] [Owner: Implementer] [Capacity: 0.5] **The recorded fix.** Failing test first, one of the
  eleven cases: a recorded fix whose commit touches no path at the finding's place must not be taken; today there
  is no such record. Fix: a stored crew fact for each finding that names the fixing commit, written through a
  switch of the review command. The engine takes it only when the commit is an ancestor of the head and its tree
  differs from the reviewed tree in a path at the finding's place. A place with no tracked path is shown as
  claimed by the crew, place not checkable. A recorded fix written twice leaves one fact. When it lands, the
  switch and its arguments go to the CI speed crew. Verify: the cases, the suites that count the store's writers
  and readers, the structural set. (Trace: FR-084)
  **As built** (2027-01-01): `specrew review --record-fix <finding-id> --commit <commit>`. A later round that
  reviewed the files ends the record. The round's own lines now print each finding's id, without which the crew
  had no id to name.
- **003 T014** [US3] [Owner: Implementer] [Capacity: 1.0] **The third state is shown.** Failing test first: after
  a fix-forward sign-off, the round report, the packet, the listing, the review record and the retro do not name
  the finding as fixed by the crew and not reviewed. Fix: each of them names every such finding and the product
  paths changed since the round; in the review record as plain text. None of it enters the derived block. This
  adds "it is listed" to 003 T012's first case. Verify: the cases; the governance check on a record with the new
  text, in the project and in a clean clone; the scaffolds' suites; the mirror and its hash record; the structural
  set. (Trace: FR-085)
  **As built** (2027-01-01): The listing's item has the state `fixed-not-reviewed`. The review record gets the
  section "Fixed After the Last Review Round" from the sign-off sync, outside the derived block, so that file
  changes after its commit.
- **003 T015** [US3] [Owner: Implementer] [Capacity: 0.75] **The one new refusal.** Failing test first, one of the
  eleven cases: with a fix still unreviewed, the feature closeout and the sign-off of an iteration marked before a
  release must be refused; today no step knows of such a fix. Fix: both are refused; the refusal names the fixes and the one way to clear it, a
  review round, and a case shows that the round does clear it. The message is tested from the refused state to the
  next step. Verify: the cases, the closeout's and the gate's suites, the structural set. (Trace: FR-088; SC-005)
  **As built** (2027-01-01): In two parts. The second gives the warning its place before any line is typed: the
  answer to `--record-fix`, and the text of the review sign-off command, which asks the crew to name each such
  fix. The known limit is in DRIFT-030.
- **003 T016** [US3] [Owner: Implementer] [Capacity: 0.5] **A review in the middle of an iteration.** First step:
  a run confirms that a review launched during implementation is a campaign round. Failing test first: a finding
  with a recorded fix must be in the list the same campaign's next round answers. Fix: it stays in that list, to
  be answered resolved or still open. Verify: the case, the orchestrator's suites, the structural set.
  (Trace: FR-089)
  **As built** (2027-01-01): Confirmed by the case: a review launched during implementation is a round of the
  iteration's own review. The round report has the section "Fixes Recorded Before This Round" with the reviewer's
  answer to each.
- **003 T017** [US3] [Owner: Implementer] [Capacity: 1.5] **The next iteration's review knows.** Failing test
  first, two of the eleven cases: a carried fix is not given to the next campaign of the same feature today; and a
  carried fix found wrong must become an open finding there. Fix: the next campaign is given the unreviewed fixes
  first and the findings deferred to it, the carried paths by name; the reviewer answers resolved or not on the
  files as they are; the carried findings join what 003 T006 tells the reviewer. A carried finding is given to the
  next campaign once. When it lands, how carried fixes appear in the reviewer's scope, and whether they are
  answered with the same ids, goes to the CI speed crew. Verify: the two cases, the orchestrator's and the core's
  suites, the structural set. (Trace: FR-090, FR-091)
  **As built** (2027-01-01): One stored fact for each carried finding, written at a launch. A carried fix is an
  open finding of the new review, with the same id. Deferred and dropped findings go to every later iteration,
  once to each. A round on unchanged files is allowed when a carried fix waits. The active review's id comes from
  `Get-ReviewCampaignIdForIteration`.

### The walk cases and the last two

- **003 T018** [US8] [Owner: Implementer, with the CI speed crew] [Capacity: 0.5] **Three real-host walk cases,
  green before the release.** A fix after the round opens the sign-off and is listed; a carried fix is resolved in
  the next campaign; a last round with nothing new opens the ordinary sign-off. The CI speed crew builds and walks
  them on its own driver, outside this iteration's cap. This crew writes the three case files, with the human's
  lines as they work on beta45 and what each case expects, and commits each walked file unchanged under
  `tests/real-host/cases/207/` with its row in that folder's README. Each case is red on beta45 first. Before a
  case is reported as walked, a copy has walked it to its last gate, and a clean clone of every commit on the
  route has passed the governance check and the stale-state check. (Trace: FR-098, FR-097; SC-003)
  **As built** (2027-01-02): all three walked green, the last two on `a00edbf36`. The CI speed crew wrote the files; this
  crew read each against the product's own texts and committed it unchanged. Only the first was red on beta45 before; the
  command the other two rest on does not exist there.
- **003 T019** [US3] [Owner: Implementer] [Capacity: 0.5] **The two rules about the verdict line agree.** Failing
  test first: a session start, while the review sign-off is the step still to be recorded, calls a review record
  whose verdict is the bare word stale state. Fix, in `scripts/internal/session-recovery.ps1`: the session start
  stays quiet about it in that state, and in no other. Verify: the case, the session start's suites, the
  structural set. First to leave if the maintainer wants room. (Trace: FR-099) **Moved to the next beta** by the
  maintainer's decision of 2026-12-31 (spec.md, Amendment 6; DRIFT-016): deferred, not dropped, and not built in
  this iteration.
- **003 T021** [US8] [Owner: Implementer] [Capacity: 0.5] **The tests that pass without judging anything.** Test
  11 of `tests/integration/validator-parallelization.tests.ps1`, the three cases of
  `tests/unit/closed-check-since-and-ruling.tests.ps1` and the two calls of
  `tests/integration/feature-017-dashboard-core.ps1` that expect exit code 0 get the switch, and are run to see
  that they judge and stay green. Tests only. A case that turns red with the switch is reported with its output,
  not adjusted. Second to leave if the maintainer wants room. (Trace: FR-062) **Moved to the next beta** by the
  maintainer's decision of 2026-12-31 (spec.md, Amendment 6; DRIFT-016): deferred, not dropped, and not built in
  this iteration. FR-062 stays delivered by T001.

### The cost of a turn (joined on 2026-12-31)

- **003 T022** [US5] [Owner: Implementer] [Capacity: 0.5] **The hook records how long each part took.** Failing
  test first, with two fixture providers of known duration: a hook run leaves no record of its times. Fix, in the
  hook dispatcher (its three copies and the hash record): one line appended per hook run, for every event the
  dispatcher handles, to `.specrew/runtime/hook-timings.jsonl`: the event, the host, the session id, the whole
  run's time, the time before the providers, each provider's id with its time and how it ended (completed, timed
  out, exited with a code, skipped for the budget), the budget, and whether it was used up. Ids, event names and
  numbers only: no path and no text from the conversation. The file keeps its last lines only. A write that fails
  is one warning and never fails the hook. The record of a skipped provider stays as it is. Verify: the new
  cases, the dispatcher's suites, the structural set. (Trace: FR-103)
- **003 T023** [US5] [Owner: Implementer] [Capacity: 1.25] **A typed line is acknowledged at the prompt and shown
  without a forced reply.** Three parts, each red first. (1) The deployed hook command carries the host's visible
  field: the failing test goes through the deployed command with its packed settings, where today the field is
  missing; the fix adds it to the deployer's packed list, and a census test then holds every setting the
  dispatcher reads to be either packed or on a short named list of settings meant to stay out. Any other setting
  the census finds missing is named to the reviewer session with what it costs the human. (2) When a deferral of
  a task, a requirement or a hardening concern, or a defer or drop line for a finding, is captured, the prompt
  step tells the agent in one sentence that the line was captured, when it is written, and that there is nothing
  to look for or check in the store; the test reads the wording, not only that a sentence is there. Nothing is
  applied in the prompt step, and the check of who sent the message stays where it is. (3) A line that was
  written does not stop the turn's end: shown in the visible field where the host has one, carried to the next
  message's context where it has none. A line that could not be written still stops it where the agent has not
  been given it. (Corrected on 2026-12-31, iteration 3 DRIFT-017: on a host that shows the line, one said at a
  message stops nothing, and one that first arises at the turn's end is shown and stops once. This became a
  fourth part, red first, inside the task's size.) No gate, form, typed line or refusal is added. The report names every notice this changes on Claude, and says whether approval lines take
  the same late route; they are not changed here. Projects receive the corrected command when they update,
  because an update deploys the hooks again. Accepted when one typed deferral on Claude costs one prompt step,
  one short reply and one turn-end run, the agent is given no reason to search, and the human sees the recorded
  sentence without the agent repeating it. Verify: the new cases, the handover, authority and dispatcher suites,
  the item-deferral suite in the real order, the structural set. (Trace: FR-102)
- **003 T024** [US5] [Owner: Implementer] [Capacity: 1.0] **The slow parts of the turn-end hook that need no rule
  change.** Three parts, as the reviewer session accepted them on 2026-12-31 from the CI speed crew's first table,
  each red first. (1) The turn ledger is read and parsed once per process, 0.25: today it is read whole for every
  typed answer checked, so the cost is answers times ledger lines. (2) The review coverage check builds the
  reviewed tree once per hook run, 0.5: the second call, made when the stop blocks, takes the first call's result
  when that result was built in this process and not read from the cache, so a packet's line never comes from a
  cached tree. (3) The floor, at most 0.25, when T022's record from a real turn exists: a script loaded twice in
  one process, a provider started with nothing to do; no restructuring of the providers. Not in this task: the
  stored proof of an already checked typed answer (1.0 by the crew's reading), which waits for the maintainer's
  answer; and skipping old workshop answers at a turn end, dropped for this iteration. Verify: the new cases, the
  authority, conformance and coverage suites, the structural set. (Trace: FR-104) **As built, the first part**
  (DRIFT-019; brought forward to directly after T026 by the reviewer session on 2027-01-01): the ledger's text,
  lines and parsed rows are one object, kept for the process under the file's full path, length and write time;
  the sender look-up, the identity resolver, the full reader's prompt-text branch and the proof's context take
  it. **As built, the second part** (2027-01-01): the turn-end decision keeps the review-coverage state it has just
  built, and its two lines take it. They take only a state that this very call built for the tree as it is now; one
  read from the stored cache, or built for other files, is built again for the lines, as before. The third part is
  sized from the CI speed crew's rows after T006 to T018, and is dropped if they show nothing worth it. **The third
  part is dropped** (2027-01-02, DRIFT-032): no row and no reading named a cost that fits in 0.25.
- **003 T025** [US5] [Owner: Implementer] [Capacity: 1.5] **The stored proof holds again, and an accepted proof
  is checked with one pass.** First step, before any fix: every other reader of a conversation file in Specrew is
  read and listed with the lines it takes a hook's record or a prompt event from; the list goes to the reviewer
  session; if a reader takes one from a line the full reader does not, the task stops there. Then, each red
  first. (1) The proof, 1.0: one rule for which lines count, stated by what the full reader can take a hook's
  record from, used by both the scan for a competing record and the proof's pinned positions; a line that cannot
  be parsed still cancels the proof; the resolver version goes up. The failing tests are four rows of case 24 in
  `tests/unit/cited-turn-proof.tests.ps1` and, over all rows of that suite, the property that the proof's answer
  equals the full reader's answer or the proof is refused. (2) The check, 0.5: the conversation file is read,
  turned to text and scanned for escaped characters once per process, and the three are kept as one object keyed
  by the file's length and write time; nothing on disk; no form that believes a proof about the bytes before it.
  Verify: the new cases, the proof and authority suites, the workshop sender-check suite, the structural set.
  (Trace: FR-105, FR-106) **As built** (DRIFT-019, the reviewer session's rulings of 2027-01-01): the reading of
  the other readers found none that takes a hook's record from another kind of line; the line rule is one
  function used by the chain scan, the event scan and the pins; six of seven shapes in which the proof read a
  message's hook chain differently from the full reader are closed by refusal, and the seventh answers as the
  whole-file reader; a prompt event that equals an id of its own chain or the message ID gets no proof.
- **003 T026** [US5] [Owner: Implementer] [Capacity: 0.5] **The first proof comes sooner.** Three pieces of
  bookkeeping, each red first where a count can show it: the blank-line check by the line's own methods; no memo
  keyed by a whole line for a window larger than the memo's limit; the entries of a parsed window kept once per
  window, host and identity kind, with each read still making its own turn objects. What makes an entry is not
  touched. Verify: the answers of the cited-turn and proof suites unchanged, one case each that the whole-file
  window is walked with no whole-line key, the structural set. (Trace: FR-107) **As built** (DRIFT-019): the
  entries of a parsed window are kept with the window, each read still making its own entry and turn objects; the
  limit of the two line memos has a name and the same value.
- **003 T027** [US5] [Owner: Implementer] [Capacity: 0.5] **The prompt step does not read the whole conversation
  file for a line just typed.** Failing tests first: an old approval that lies before the tail is still found;
  a capture whose record arrives one run later is then found in the tail, and the whole file was not read for
  it. Fix, in the sender look-up: a miss in the tail goes to the whole file only when the capture's own time is
  not later than the time of the first record in the tail, in UTC from the records' own timestamps, equal times
  counted as older; where no time can be read from the tail, the whole file is read as today. The report says
  whether a landed deferral's later checks are cheap after this, or whether the landing should write a proof once
  the line has landed; that is not changed without the reviewer session. Verify: the new cases, the authority and
  handover suites, the item-deferral suite in the real order, the structural set. (Trace: FR-108) **As built**
  (DRIFT-018, the reviewer session's rulings of 2026-12-31): the message's own step does not try to land the
  capture it has just made; where the rule spared the whole file and the message ID then reaches a record, the
  whole file is read for the cited message first; and the rule applies only to a first ledger row that the
  message's own prompt step wrote, every other row reading the whole file as before.
- **003 T028** [US5] [Owner: Implementer] [Capacity: 0.75] **The landing's look-up has its own time slice.**
  Failing test first: a look-up that cannot finish leaves the capture pending, tells the human once, and does not
  hold the rest of the hook run. The size of the slice, with its reason, and the sentence the human reads go to
  the reviewer session before they are built. No new typed form, no gate, no limit change. Verify: the new cases,
  the authority and handover suites, the item-deferral suite in the real order, the lifecycle lanes where the
  dispatcher or the handover provider is touched, the structural set. (Trace: FR-109) **As built** (DRIFT-023):
  one named slice of 15 seconds for all the captures of a hook run, asked before a window is read, between the
  lines of its parse and between the records of its walk; a look-up that runs out is not finished, a third
  answer that is never an acceptance, a refusal or "turn not found", with nothing remembered and no proof
  stored; the human is told once, as a note. The turn-end check's own reading of a very large file is not
  bounded by this, and the read of the file's lines itself cannot be interrupted. The sentence first quoted the
  typed line in double quotes and was said again at every hook run; corrected to single quotes, with a census
  of the sentences through the dispatcher's own delivery test (DRIFT-024).
- **003 T029** [US5] [Owner: Implementer] [Capacity: 0.5] **A capture that can never be checked is set aside by
  Specrew itself.** Failing test first: such a capture is set aside after the agreed number of tries or time, the
  human gets one plain line that nothing was deferred and to type the line again, and no later hook run stalls on
  it. The threshold, with its reason, and the sentence go to the reviewer session before they are built. Verify:
  the new cases, the authority and handover suites, the structural set. (Trace: FR-110) **As built**
  (DRIFT-025): three hook runs in which the capture's own look-up ran out of the slice, counted from the rows
  of the landing's journal, one named value; then the capture is set aside as a refused one is, and the human
  is told once, in an ordinary line, to type the line again and, if that also fails, to start a fresh session
  and type it there. A capture reached after an earlier one had used the slice is not counted. Several
  captures waiting on one long conversation clear one after the other, which is recorded as a limit.
- **003 T030** [US5] [Owner: Implementer] [Capacity: 0.5] **The marker comes first.** Failing tests first: a
  provider that hangs after printing its marker, stopped by the dispatcher, still gets that marker to the host
  and nothing else of its output; one queued line keeps its hook output intact. Fix: the provider prints the
  marker as soon as the event id is made; the dispatcher passes on from a stopped provider only a line that is
  exactly that marker. Verify: the new cases, the hook and handover suites, the three lifecycle lanes, the
  structural set. (Trace: FR-111) **As built** (DRIFT-021): a marker is passed on only from a provider the
  dispatcher stopped, and two different markers from one stopped provider as none; the wait for the stopped
  process's pipe is one named value of two seconds, and when it runs out nothing is passed on and the run goes
  on; the queued line's case is green before and after.
- **003 T031** [US5] [Owner: Implementer] [Capacity: 0.25] **The session start says when a deployed hook limit
  is under the engine's budget.** Failing test first: a project whose deployed limit for an event is under the
  budget gets one line at session start, and the session starts; a project at or over the budget gets none.
  Verify: the new cases, the hook suites, the lifecycle lanes where the dispatcher or the deployer is touched, the
  structural set. (Trace: FR-112) **As built** (DRIFT-028): the dispatcher asks at every session start, through a
  new reader in the hook-health module that reads Specrew's own entries only; a limit that is missing where the
  host's manifest names one is said too; one line for all the events concerned, shown to the human where the host
  has a field for it and given as context where it has none. Whatever cannot be read says nothing.
- **003 T032** [US5] [Owner: Implementer] [Capacity: 0.5] **A turn end does not check a finished workshop's
  answers again once the work is in an iteration.** Failing tests first: in the implementing position a finished
  workshop's answers are not verified; the same file before the first boundary is verified and an answer nobody
  typed gets the repair message as today; an open workshop is verified and stays the active one; a start context
  that is missing, unreadable, without a boundary or an iteration, or that names another feature gets the full
  check; where the file says that a workshop cannot be active the strict reader never says that it is; the
  specify gate still refuses an answer nobody typed in a file that claims to be complete. The gates, the intake,
  the start-context path and the repair texts are not touched. Verify: the new cases, the workshop, conformance
  and authority suites, the lifecycle lanes, the structural set. (Trace: FR-113) **As built** (DRIFT-027): the
  candidate look-up leaves one candidate's answers unread, and only when three things hold together: the start
  context was read and holds a boundary and an iteration number; the candidate is the feature it names; and the
  workshop file alone says the agenda is confirmed and every selected lens is done. Any doubt in any of the three
  is the full check. The strict reader, the start-context path, the repair texts and the gates are as they were.
- **003 T033** [US5] [Owner: Implementer] [Capacity: 0.5] **A workshop answer with blanks or line breaks at its ends
  is used.** Failing tests first: a blank and a line break before, after and on both sides; a line break inside the
  text kept; the product-domain answer, the agenda, a lens, a delegation of all remaining lenses and the skip; a
  receipt stored before this with the hash of the untrimmed reply, used from its transcript and refused when the
  transcript holds another text or is missing; another text refused. Fix: the receipt's hash and the skip's stored
  text are made from the reply without them, and the cited turn carries its record's own text when only the ends
  differ. Verify: the new cases, the workshop, authority and capture suites, the lifecycle lanes, the structural set.
  (Trace: FR-114) **As built** (DRIFT-029): as above, with the rule that one typed message answers one question
  held also for a receipt stored before this. The shared reader of transcript text is not touched.
- **003 T034** [US5] [Owner: Implementer] [Capacity: 0.5] **One boundary sync works in one iteration.** Failing tests
  first: the plan sync for 002 without a number while 001 is closed; a later step without one; a first iteration, the
  same with the number and without it; a number that is given wins, also for an older iteration; the newest folder with no
  plan.md; no folder for the next iteration; a closed iteration whose copies do not match its closeout. Fix: the
  iteration is resolved once, before the plan gates, and the condition that it be done only after a stale crossing record
  (E201) is gone. Verify: the new cases, every suite that reaches the sync and the two gates, the Linux subset, the
  lifecycle lanes, the structural set. (Trace: FR-115) **As built** (DRIFT-033): as above. No command text changed.
- **003 T035** [US5] [Owner: Implementer] [Capacity: 0.5] **An approval is not lost to an earlier conversation.** Failing
  tests first: the session names the newest iteration, and no earlier approval is looked up; the step record is out of
  date, and the grant still goes to the newest iteration; the session rightly names an older iteration; a number written
  differently from the folder. Fix: the newest folder is looked up first, and a session that names it needs no reading of
  the step record. Verify: the new cases, one measured row with an earlier conversation of 100 MB before and after, every
  suite that reaches the function, the Linux subset, the lifecycle lanes, the structural set. (Trace: FR-116) **As
  built** (DRIFT-035): as above.

T025 to T027 are accepted together by the CI speed crew's measurement at the real budget (spec.md, Amendment 6).
This crew does not run that measurement.

### Traceability, iteration 003 (both ways)

| Requirement | Tasks (iteration 003) |
| --- | --- |
| FR-081 | T003 |
| FR-082 | T011 |
| FR-083 | T012 |
| FR-084 | T013 |
| FR-085 | T014 |
| FR-086 | T012 |
| FR-087 | T012 |
| FR-088 | T015 |
| FR-089 | T016 |
| FR-090 | T017 |
| FR-091 | T006, T017 |
| FR-092 | T007 |
| FR-093 | T008 |
| FR-094 | T009 |
| FR-095 | T005 |
| FR-096 | T010 |
| FR-032 | T010 |
| FR-097 | T005, T018 |
| FR-098 | T018, with the eleven suite cases in T005, T008, T012, T013, T015 and T017 |
| FR-099 | T019 |
| FR-100 | T020 |
| FR-101 | T002 |
| FR-060 | T004 |
| FR-062 | T001, T021 |
| FR-102 | T023 |
| FR-103 | T022 |
| FR-104 | T024 |
| FR-105 | T025 |
| FR-106 | T025 |
| FR-107 | T026 |
| FR-108 | T027 |
| FR-109 | T028 |
| FR-110 | T029 |
| FR-111 | T030 |
| FR-112 | T031 |
| FR-113 | T032 |
| FR-114 | T033 |
| FR-115 | T034 |
| FR-116 | T035 |

| Success criterion | Tasks (iteration 003) |
| --- | --- |
| SC-003 (the replay of a sign-off with a deferred finding needs no hand edit, no internal script and no reading of engine source) | T005, T012, T018 |
| SC-005 (each changed refusal names what it found and one next step, shown by a message test) | T007, T015 |
| SC-009 (the home hook files are unchanged) | every task, by the rule above |
| SC-010 (the full sweep and the three CI workflows green on the closing head) | T001, and the iteration's closing head |

- Every task of iteration 003 traces to at least one requirement and one user story (US3, US5, US7 or US8); every
  requirement in iteration 003's scope has at least one task. No orphan either way.
- The eleven suite cases of FR-098: T005 two, T008 two, T012 three, T013 one, T015 one, T017 two.
- SC-001, SC-002, SC-004 and SC-006 to SC-008 belong to requirements outside iteration 003.

### Verification commands, iteration 003

```powershell
# The iteration's own folder:
pwsh -NoProfile -File .specify/extensions/specrew-speckit/scripts/validate-governance.ps1 -ProjectPath . -IterationPath specs/207-show-stopper-fixes/iterations/003
# One suite:
Invoke-Pester -Path tests/unit/<suite>.Tests.ps1 -Output Detailed
```
