# Drift Log: Iteration 002

**Schema**: v2

<!--
  Markdown authoring note (Specrew lifecycle convention):

  When you add new drift events to this file, watch for MD032 (blanks-around-lists).
  A sentence ending with a colon, immediately followed by a bullet list, is the most
  common violation. Always put a BLANK LINE between the colon line and the list:

      BAD:                              GOOD:
      Resolution steps:                 Resolution steps:
      - Step one                        <— blank line here
      - Step two                        - Step one
                                        - Step two

  The F-033 pre-boundary markdownlint gate runs markdownlint-cli --fix on .md
  changes before every boundary-sync write, so most violations auto-fix — but the
  blank line you write in the first place avoids the cleanup churn.
-->

## Summary

**Total drift events**: 66 (DRIFT-001 to DRIFT-066); corrected at the retro, the line had stood at 4 since DRIFT-004
**Resolution rate**: 66 of 66 recorded; each entry's Class closure line states its product class, and the items not
fixed in 203 are placed by the review's Gap Ledger or the hand-back note
**Specification drift**: 1 (T029: US4 to US7, FR-012, FR-013 and FR-044 moved to the follow-up feature, DRIFT-007)

## Events

### DRIFT-001 — Two maintainer decisions made before this folder existed (maintainer's decisions; pointer)

- **Where they are recorded**: in `docs/beta5-findings.md`, in the note dated 2026-11-16, pushed as `2cacad73` at 03:19
  local. This folder could not be pushed before its plan exists (B5F-083), and the reviewer session ruled that the
  decisions should not wait in a scratch note.
- **"203, here: \"launcher: wait\""** (03:13 local on 2026-11-16, relayed by the reviewer session). The project's Claude
  hook launcher is not redeployed until 203 merges or the maintainer decides otherwise. Still owed: T006's launcher
  half, the plain-text refusals (iteration 001's DRIFT-046). Its placement is in this iteration's design analysis.
- **"rerun: add HookRenderDedupe"** (02:56 local on 2026-11-16, relayed). For 203, which owns the test: one rerun only on
  a push of records only, with the sighting recorded; no exception on a push that changes code. The suite's timing
  cases are on this iteration's first-batch list.
- **Class closure**: NONE — process decisions; no code changed.

### DRIFT-002 — The before-plan resolve misread the stack again (finding, B5F-085)

- **What happened**: `resolve-quality-profile.ps1 -ProjectPath .` (2026-11-16, about 03:15 local) returned exit 0 and
  `quality-profile.custom-composition.v1`, built from `node-rest-with-postgres` (90) and `react-spa-public` (80), with
  surfaces api-runtime (Node.js) and browser-ui. It wrote no file. This repository is PowerShell scripts. It is the same
  misread as iteration 001's DRIFT-001; the maintainer said at the plan verdict of 2026-10-31 that it "will misread the
  next feature too".
- **Handling**: corrected by hand in this iteration's plan, as in iteration 001.
- **Class closure**: NONE — B5F-085, a candidate for feature 206's list.

### DRIFT-003 — The iteration scaffold's own defects, met while opening this iteration (findings, B5F-081 to B5F-084)

- **The scaffold** (`scaffold-iteration-artifacts.ps1 -SpecDirectory specs/203-beta5-stabilization -IterationNumber
  002`, run after a dry run and a trial on a scratch clone) wrote this folder's `state.md`, `drift-log.md` and `quality/`
  files, and also `specs/203-beta5-stabilization/contracts/mechanical-findings.schema.json` at feature level. That file is
  the scaffold's own shipped schema and is kept as shipped (the reviewer session's ruling; B5F-084).
- **On the scratch trial**: the fresh folder failed the governance lane on its own `hardening-gate.md` ("overall verdict
  should be 'ready' based on the concern rows but found 'blocked'", B5F-081); the template has 3 x MD038 in its own text
  (B5F-082); and the folder cannot be pushed without `plan.md` (B5F-083). So this folder is committed with the design
  analysis and pushed with `plan.md` at the plan boundary, as feature 205 did, and the hardening rows are filled by the
  planning that decides them.
- **Class closure**: NONE — B5F-081, B5F-082 and B5F-084 are candidates for feature 206's list; B5F-083 is placed with
  B5F-050 and B5F-059 in this iteration's design analysis.

<!--
  Every new ### DRIFT-... event includes:

  - **Class closure**: the executable mechanism that makes the next instance impossible or loud

  If the change fixes only this instance, write NONE — <why class closure is not in scope>.
  A bare Resolution: FIXED is not class closure.
-->

### Resolution Strategies (Unused)

The following resolution strategies remain available if drift is detected later in execution:

- **spec-updated**: Update the spec to reflect implementation choice
- **implementation-reverted**: Revert implementation to match spec
- **deferred**: Mark drift as deferred to next iteration
- **human-decision**: Escalate to Alon for resolution

### Notes

- This artifact was scaffolded before review starts so drift can be logged immediately when detected.
- Replace the zero-drift summary with real counts when the first drift event is recorded.

### DRIFT-004 — Site 13 failed alone on a docs-only push (CI sighting; evidence for the first-batch fix)

- **The run**: Specrew CI `43785562285` on `2cacad73` (one Markdown file, `docs/beta5-findings.md`), attempt 1. The
  Deterministic gate failed at 01:26:41Z (03:26 local, 2026-11-16) in the F-198 honesty regression suite, "1 of 132
  FAILED", and the Contract lane was skipped. Test and Cross-Platform Validation were green.
- **The case**: `tests/continuous-co-review/unit/co-review-service.Tests.ps1:129`, "a FAILED lease owner-handoff STOPS
  the spawned supervisor ...": "Expected $null or empty, because a supervisor whose lease handoff failed must not keep
  running unprotected, but got System.Diagnostics.Process (pwsh)." This is B5F-051's site 13 (`Stop-Process -Force` with
  no wait in `co-review-service.ps1:216`). It passed on `7daceb7d` an hour earlier.
- **Handling**: 203's own pushes have no rerun exception for it, so the crew asked. One rerun on the reviewer session's
  routine ruling, for this push only: attempt 2 green, every job run (Lint, the firewall, the Deterministic gate and the
  Contract lane). The reviewer session will ask the maintainer whether 203's records-only rule should cover site 13 and
  `empty-result-retry` as it covers HookRenderDedupe.
- **Class closure**: NONE — site 13's fix is proposed for this iteration's first batch (design-analysis.md).

### DRIFT-005 — A Windows hang in the deterministic suites step on feature 206's push (evidence; handed over)

- **The run**: on 206's push `fdb42f2d` (release script, publish workflow, publish test; nothing 203's suites read),
  Cross-Platform Validation `43793714104`, attempt 1, the Windows job "Deterministic fake-provider review runtime"
  (job `133057670105`) hung in the step "Run bounded deterministic review fault and conformance suites". It started at
  02:44:26Z (04:44 local, 2026-11-16), never completed, and was cancelled at 30 minutes against the job's
  `timeout-minutes: 25`. No log was kept (BlobNotFound). The same step took 133 s on `53bc6574` and 130 s on attempt 2
  (job `133068036828`, all 8 jobs green). Feature 206 records it as DRIFT-206-I002-012 at `eac9e210`; the reviewer
  session handed it over.
- **A possibility, not a finding**: a review process that does not exit on Windows, site 13's family (`Stop-Process`
  with no wait).
- **What the step has** (`.github/workflows/cross-platform-validation.yml:243`, `:299-364`): no per-suite time limit.
  On Windows it runs 14 suites one after another in the step's own `pwsh` through `Invoke-Pester -Output Detailed`,
  with no step-level `timeout-minutes`; only the job's 25 minutes bound it. It prints `--- deterministic suite: <path>`
  before each suite, so the live log would have named the suite and the last test; the job-level cancel lost that log.
  The cancel came five minutes after the job's limit.
- **Class closure**: NONE — the plan's flaky-test task takes a per-suite time limit that names the suite and stops its
  process tree, and a step-level `timeout-minutes` below the job's so a hang fails the step and keeps its log.

### DRIFT-006 — The maintainer's nine design decisions and "203 rerun: yes", relayed

- **The words**: "OK for all", typed by the maintainer to the reviewer session specrewreviewer-98 at 11:34 local on
  2026-11-16 and relayed under the wider delegation, answering two lines quoted in design-analysis.md's Human Decision.
- **What they decide**: Option A, A-buffered, merge then a follow-up feature, the first-batch order as recommended, the
  pin advance placed after the first batch's round (the advance itself still needs their typed `advance the pin`),
  B5F-077's link removed, the t008 lane measured first, T006's launcher half with F3's push (refining "launcher: wait"
  of 03:13), the rest of the census later. The merge shape is recorded in `.squad\decisions.md` as
  `f203-i002-merge-then-follow-up`.
- **"203 rerun: yes"**: on 203's records-only pushes, a sole failure of site 13 (`co-review-service.Tests.ps1:129`) or
  `empty-result-retry.Tests.ps1` is rerun once without asking and the sighting recorded; a second failure stops; no
  exception on a push that touches code. HookRenderDedupe stays as ruled at 02:56.
- **Not an approval**: no boundary is crossed by it; the plan boundary takes the maintainer's own typed verdict.
- **Class closure**: NONE — a record of a decision, not a defect.

### DRIFT-007 — The iteration's scope: option 1 (B5F-080 out, the buffer stated in the plan's text)

- **The words**: "option 1 it is", typed by the maintainer to the reviewer session at 11:49 local on 2026-11-16 and
  relayed, answering option 1 as shown: "B5F-080 out, full 2 SP buffer", task rows of 19.25 of 20 and a 2.0 SP buffer
  stated in the plan's text. Recorded in `.squad\decisions.md` as `f203-i002-scope-option-1`.
- **Why it was asked**: the merge shape adds the Copilot and Codex capture walk (1.0), the per-suite time limit and
  step-level `timeout-minutes` for the deterministic suites (0.5, DRIFT-005) and the spec amendment (0.25), which did
  not fit A-buffered's 20. The crew's first figures to the reviewer session left the 0.5 out and gave 18.75; the
  reviewer session caught it and the corrected figures went to the maintainer.
- **A dry run before the choice** (scratch worktree under the crew's scratchpad, removed by its path): the governance
  check accepts requirements marked as moved with no code change. Its capacity check (`validate-governance.ps1`,
  `Test-PlanningCapacity`) runs only at Status `planning`, sums the task rows, and fails a plan over 20 x 1.0 with no
  waiver; iteration 001's plan (32/20, then 28.5/20) turned Specrew CI red on it (run `41197840420`). So the buffer is
  not a task row.
- **B5F-080**: moves to the follow-up feature. It will occur once more at this iteration's last task; that is the
  known defect, not a new one.
- **Class closure**: NONE — a scope decision, not a defect.

### DRIFT-008 — The plan push goes under the records rule, on the reviewer session's ruling

- **The push**: the five held commits, `79d26013` to the plan commit. Nothing under `scripts/`, `extensions/`, `tests/`
  or `.github/`; Markdown under `specs/` and `.squad/`, and two JSON files the iteration scaffold wrote:
  `specs/203-beta5-stabilization/iterations/002/quality/mechanical-findings.json` and
  `specs/203-beta5-stabilization/contracts/mechanical-findings.schema.json`. The second sits outside the iteration
  folder because the scaffold writes it there (B5F-084), not by the crew's choice.
- **The ruling**: the reviewer session (specrewreviewer-98) checked the diff and ruled the two JSON files iteration
  records, so the records rule applies: markdownlint and the governance check, no lanes; CI is the test run. This
  replaces its earlier "lanes green first" for this push only.
- **The check it asked for**: both files parse, and `mechanical-findings.json` validates against the schema with
  `Test-Json` (True), the same check `run-mechanical-checks.ps1:1162` makes.
- **Class closure**: NONE — a record of how this push was checked.

### DRIFT-009 — The reviewer session's five comments on the plan, worked in before the plan sync

- **The comments** (specrewreviewer-98, on `8970a0e7`; none changes scope): (1) write out the review and pin sequence,
  and where T027 lands; (2) say what the maintainer does in T028; (3) say the merge is not a task, with its cost if
  205 and 206 reach main first; (4) name T025's measure and what counts as done; (5) correct the hardening gate's
  `Reviewed At`.
- **(1)**: the plan's "advanced engine" for T027 is the pin at `da78b600`, the engine advanced at T014 in iteration 001
  (iteration 001 DRIFT-092, departure B), not the advance this iteration plans after its review. The plan now says
  so and gives the sequence round by round, with what happens if the campaign ends with no stop.
- **(2) to (4)**: in the plan's Notes and T025's row; T025's measure is DRIFT-073's method, with no target, as the
  maintainer's "measure first" covers.
- **(5)**: `Reviewed At` was the scaffold's time (01:20:42Z); it is now the plan commit's time, `09:55:13Z`, when the
  rows were written. No check reads the hardening gate's `Reviewed At`: the validator reads that label only from
  `quality-evidence.md`, and only for presence (`validate-governance.ps1:3129`).
- **Class closure**: NONE — plan corrections before the plan stop.

### DRIFT-010 — T025's pass line attributed "no target" to the wrong decision; corrected

- **What was wrong**: `962cc8a6` wrote T025's pass line as "no target (design decision: measure first)", and DRIFT-009
  said the same. "Measure first" is design decision 7, the t008 lane's 900 s limit (design-analysis.md); it says
  nothing about the hook cost. The maintainer has set no target for T025 and has not said none is needed. The
  reviewer session caught it.
- **Corrected** (T025's row): done when, structurally and proven by tests committed red first, each hook run takes one
  git snapshot and one transcript tail read handed to the providers, the stores load once and every hook check still
  runs; measured by DRIFT-073's method, before (re-measured on the tree T025 starts from; 14.1 s Stop and 4.8 s prompt
  medians on `5cb83329`) and after, median and worst, reported. If the medians do not fall, T025 is not done on the
  crew's say and goes to the maintainer with the numbers. No numeric target is set; that is the maintainer's to set.
- **Class closure**: NONE — a plan correction before the plan stop. DRIFT-009's line on (4) stands corrected by this
  entry.

### DRIFT-011 — Feature 206 already fixed T023's governance-check half; main is merged in before the review (maintainer's decision)

- **The finding** (the reviewer session, on the plan): 206's T034 (`3a3ba803`, RED `4128585a`, manifest `8b23047a`,
  suite `tests/unit/record-before-approval.tests.ps1`) adds `Get-SpecrewRecordApprovalState` to
  `validate-governance.ps1`: `review.md` beside `planning` or `executing`, and `retro.md` beside `reviewing`, are
  accepted while the review-signoff or retro approval is pending, read through the start-context reader; with no
  start context (CI) the record is accepted with a warning. That is T023's governance-check half, in the same function.
- **The crew's read**: the sync's state-truth gate needs no change; the deadlock was the validator's refusal, and
  with 206's rule the crew keeps `executing` and the sync moves the lines. Not covered by 206: B5F-083, and a test of
  the sync and the check together. The two designs agree (both read the last authorized boundary); two observations
  went to the 206 crew through the reviewer session: in CI the record is accepted even after the verdict, and
  `review.md` beside `planning` is accepted too. A trial `git cherry-pick -n` of the three commits in a scratch
  worktree (removed by its path): the test applied, the fix conflicted, since 206 changed that file in 17 earlier
  commits and the fix calls a function 203 lacks.
- **The decision**: "203: 1", typed by the maintainer to the reviewer session at 12:22 local on 2026-11-16 and relayed,
  answering "203 merge: 1, 2 or 3"; option 1 is "merge main into 203 before 203's review". Recorded in
  `.squad\decisions.md` as `f203-i002-merge-main-before-review`, with the option text.
- **The plan**: T023 1.5 to 0.75 SP (B5F-083 through 206's reader, 0.5; the end-to-end test after the merge, 0.25);
  T030, merge main into 203 before the campaign, 1.5 SP (judgment), conditional on 206 being on main, with the
  fallback after closeout; rows 20.0 of 20, a stated 22.0 with the buffer; B5F-080 stays out.
- **Class closure**: NONE — a scope decision; the rule itself is fixed once, by 206.

### DRIFT-012 — The plan crossing's bookkeeping was committed before the verdict; the capture accepted it

- **What happened**: after the plan sync (crossing `crossing-9070951c`, boundary commit `af9df07d`, 2026-11-16T11:31Z),
  the crew committed and pushed the sync's `.squad` bookkeeping as `bc9a6249` before showing the packet, to keep the
  rule of no commit between an approval and its step. Under the pin, iteration 001's later boundaries had committed
  their bookkeeping after the verdict, so this order was untried on `da78b600`; the packet said so.
- **Why it holds**: the pin's crossing check (`extensions/specrew-speckit/scripts/shared-governance.ps1:2779-2783`
  in the pinned copy) resolves the artifact state from the crossing's own boundary commit, not from HEAD. The
  maintainer's typed `approved for plan` was captured at 12:03:12Z (14:03 local), `auth_commit_hash` `bc9a6249`,
  `hook-captured-from-transcript`. An earlier `approved for plan`, typed before the packet was shown, was correctly
  not recorded ("no record of showing you that decision's packet").
- **From now on**: a boundary sync's bookkeeping is committed after the verdict, as 205 does (the reviewer session's
  agreement).
- **Also recorded with this entry**: B5F-086 (the sync's "expected feature-closeout" warning on every next
  iteration's plan; candidate for 206's list); T030's expected conflicts gain 206's Linux drive-path fix.
- **Class closure**: NONE — a record of order; nothing failed.

### DRIFT-013 — T022 narrows the records-only rule; T024 moves out (maintainer's decision); the tasks are amended before their stop

- **The question** (the reviewer session, on tasks.md at `9b75ae7b`): T022 makes the records-only definition decide
  what reaches sign-off unread; does T022 reuse the gate's classifier unchanged, or change it? The crew's answer: it
  was drafted to reuse `Test-ReviewCampaignDeltaIsRecordsOnly` unchanged, but that classifier passes six cases that
  should stale in this repository (B5F-087), and under T022 they would reach sign-off unread.
- **The decision**: "203 T022: 1", typed by the maintainer to the reviewer session at 14:17 local on 2026-11-16 and
  relayed: narrow the rule inside T022 (4.0 to 4.5 SP) and move T024 (0.5 SP, B5F-075) to the follow-up feature.
  Recorded in `.squad\decisions.md` as `f203-i002-t022-narrowed-records-rule`, with the option text.
- **One statement in the option text, checked**: "T022 already makes the sign-off packet state records and code
  separately, which covers most of what T024 was for." T024's line is a different line: the coverage line the sync
  writes into every boundary stop. With T024 out it keeps counting records as source files and keeps stating the
  campaign's own round count; T022 covers records and code apart only in the sign-off packet. The tasks packet says
  so.
- **The amendment**: T022 names the narrowing, how the code knows it is the source repository (a tested case both
  ways), its effect on the two existing consumers, and every negative case, red or passing today. The reviewer
  session's four notes are folded in: a relative link in tasks.md; T019's `.gitignore` entry and that no check refuses
  a tracked link pointing outside the repository; T023 (i)'s CI blind spot; the 50-run batches announced first and the
  CI evidence taken from the first green pushes. Rows stay 20.0 of 20, a stated 22.0 with the buffer.
- **The tasks sync** is rerun at the amended head; the first tasks sync's bookkeeping (crossing `crossing-fa6d44ed` at
  `9b75ae7b`) stays uncommitted with the second's until after the verdict.
- **Class closure**: NONE — a scope decision; B5F-087 is closed by T022 when it lands.

### DRIFT-014 — Specrew CI red on the records-only push 9b75ae7b: reviewer-hook-suppression case 1 (sighting)

- **The run**: Specrew CI `43863692367` on `9b75ae7b` (tasks.md, plan.md, the drift log, docs; no code, no test).
  The Deterministic gate failed, F-198 suite "1 of 132 FAILED in 490.583s"; the Contract lane was skipped. Lint and
  the firewall green; Test and Cross-Platform Validation green.
- **The case**: `tests/continuous-co-review/unit/reviewer-hook-suppression.Tests.ps1:22-36`, "the reviewer launch
  path passes SPECREW_REFOCUS_DISABLE=1 to the spawned reviewer child process": "Expected regular expression
  'RD=\[1\]' to match <empty>". The stub child exited 0 (the exit-code assertion passed) and
  `Invoke-ContinuousCoReviewAgentInWorktree` returned empty stdout. Green on `bc9a6249`, `af9df07d` and `02aacdb9`.
- **A possibility, not a finding**: an exit-0-with-empty-stdout race in the agent invoker's output capture, the
  family of `empty-result-retry` (T017); if so, a product defect: a real reviewer whose output is lost reads as an
  empty result.
- **Handling**: not on any rerun list; reported to the reviewer session, which ruled option (2): no rerun of
  `43863692367`, which stays red on the record as a finding; the amendment's push is the next CI run and must be
  green with every job run before the tasks sync and the packet. If this case, or any case not on a rerun list, is
  red again on that push, the crew stops and reports. Attached to T017 as evidence; no change to T017's size or
  text. If T017's cause is in the agent invoker's output capture and its fix exceeds 0.5 SP, the crew comes back
  before building it.
- **Class closure**: NONE — evidence for T017.

### DRIFT-015 — T022's narrowing turned round for Markdown and text (the reviewer session's comment)

- **The comment** (on `5dd6b393`): a list of source places misses tracked Markdown and text that hosts execute or
  tests depend on: 978 `.md` and `.txt` fixtures under `tests/`, `.agents/skills` and agent text, `.github/prompts`
  and `.github/agents`, Markdown under `scripts/`, `hosts/` and `tools/`, `AGENTS.md` and `CLAUDE.md`. A list of
  source places is always one host directory behind.
- **The amendment**: in the source repository, a `.md` or `.txt` file is records only in a named records place (the
  active feature's output allowlist, the `.squad` records the syncs and the scribe write, two `.specrew` logs and the
  inline review output, `docs/**/*.md` except `docs/methodology/**`, `proposals/**`, root prose); everything else is
  source. T022's RED and Acceptance add the new refusing cases and one pinned records case per records place;
  B5F-087's case list matches. Within the maintainer's "203 T022: 1" and within 4.5 SP (the crew's judgment: one
  ordered rule and a list; the cases are one-line path assertions).
- **Left open, stated in B5F-087**: non-Markdown configuration under `.specrew/` and `.squad/`
  (`.specrew/verification-plan.json`, `.specrew/config.yml`, `.specrew/iteration-config.yml`) stays records as
  machinery; the reviewer session agreed it is a different class wanting its own design, a candidate, not scope.
- **Accepted with two additions** (the reviewer session): test `:112` is amended for the source repository and
  keeps a named downstream case; a pinned case shows the scaffold's `quality/mechanical-findings.json` in the
  iteration folder is records-only today, unchanged.
- **Class closure**: NONE — a task amendment before the tasks stop.

### DRIFT-016 — reviewer-hook-suppression case 1 red again; one product defect behind two flaky suites; T017 first (maintainer)

- **The second failure**: Specrew CI `43870780425` on `8ca144ab` (records only), attempt 1: the Deterministic gate
  failed on the same case and message as DRIFT-014 ("Expected regular expression 'RD=\[1\]' to match <empty>", 932
  ms), the Contract lane skipped; the crew stopped and reported, as the reviewer session had ruled. Two red in six
  Specrew CI runs on this branch that day, both on records-only pushes.
- **The reading** (read only, about 15 minutes): `Invoke-ContinuousCoReviewAgentInWorktree`
  (`worktree-reviewer.ps1`) starts `ReadToEndAsync()` on stdout and stderr (`:1551`), waits for exit
  (`:1560-1571`), then takes stdout only if the read task has already completed, without waiting for it (`:1598`,
  `:1599`): an exit-0 child whose output is still being read returns an empty string. The timeout path waits
  (`:1590`); the normal path does not. `empty-result-retry.Tests.ps1:29` fails the same way (its retry's stub
  writes and exits 0, and the retry's stdout comes back empty), so the two are likely one defect. On the campaign
  path (codex file-primary), stdout carries no authority, so a lost output cannot be recorded as a pass there; on the
  legacy path it costs a retry and then a failed round, never a pass.
- **What the logs show**: both failing runs on runner image ubuntu-24.04 20261111.127.1; the four greens since the
  morning on 20261111.370.1, and one earlier green (`2cacad73`) on .127.1. A correlation, not proof.
- **The decision**: the maintainer asked "What should we do, and how and when we will solve this issue?"; the crew
  recommended the rerun rule now and T017 first; the maintainer typed "203 rerun: add reviewer-hook-suppression; T017
  first" at 15:48 local. Recorded in `.squad\decisions.md` as
  `f203-i002-rerun-reviewer-hook-suppression-t017-first`. One rerun of `43870780425`'s failed jobs started under it.
- **Class closure**: NONE — T017 fixes it, first in the batch.
- **The rerun**: `43870780425` attempt 2 on `8ca144ab`, under the new rule: green with every job run (Lint, the
  firewall, the Deterministic gate, the Contract lane).

### DRIFT-017 — Main merged in before the before-implement packet, under the records rule (the reviewer session's ruling)

- **Why**: the custom rule `feature-203.rule.main-sync-before-implement-packet` (main is merged in before each
  iteration's before-implement packet if it has moved, never after the approval). Main had moved by 13 proposal
  merges since the merge base `df1141a8`. This is not T030 (the maintainer's merge of main once 206 is on main),
  which stays as planned.
- **The merge** (`459857b4`, a merge, not a rebase): no conflict; nine files, all under `proposals/`: 041, 053, 100,
  211, 217, 218, 219, 220 and `INDEX.md`. 203 had changed nothing under `proposals/`. The code tree is unchanged since
  `da78b600`'s full sweep.
- **The ruling**: the records rule, no full sweep, plus the checks that read `proposals/`. On the merged tree: the
  self-leak lint clean (215 shipped files, 12 deny-list entries); of the four suites that name `proposals/`, only
  `tests/unit/validate-governance.post-ship-proposal-amendment.tests.ps1` reads the real folder (`proposals/INDEX.md`),
  and it passes; `self-leak-lint.tests.ps1` and `non-specrew-session-bypass.tests.ps1` use fixtures, and
  `host-coupling-firewall.tests.ps1` skips `proposals/` wholesale, so they were not run here and CI is their evidence.
- **Class closure**: NONE — a record of how this merge was checked.

### DRIFT-018 — After the before-implement verdict the governance check failed on state.md; the task writer healed it at T017's start

- **The verdict**: the maintainer's typed `approved for before-implement`, captured at 17:31:23Z (19:31 local),
  `auth_commit_hash` `fa569443`, `hook-captured-from-transcript`. The review budget was snapshotted as
  `grant-d99cc3fd635ba27fcc3f` (budget 4, ceiling 4, codex, copilot, claude, infra cap 2). The capture moved
  `plan.md` to `executing`; the bookkeeping was committed after the verdict as `449b0b12`.
- **The failure, caught before any push**: the gated pre-push governance check failed: "state.md is missing canonical
  field 'Current Phase'" and "'Iteration Status'". The scaffolded `state.md` never had them, and the crossing's mirror
  writer did not add them (B5F-088).
- **Healed by the governed step**: T017 marked in progress, and T029 (done with the plan) marked done, through the task
  writer (`Set-TaskStatus`), which writes `Current Phase: before-implement` and `Iteration Status: executing`;
  `tasks-progress.yml` created. Not edited by hand.
- **Class closure**: NONE — B5F-088, candidate for 206's list.

### DRIFT-019 — One full sweep per phase, at the phase tip (the reviewer session's ruling); T017's drain and containment facts

- **The ruling** (specrewreviewer-98, routine; it changes no rule and no scope): every code push still sits on a green
  full sweep of exactly what it pushes (iteration 001 DRIFT-074, widened by DRIFT-090), but a sweep runs once per
  phase, at the phase tip, then one push: Phase 8 (T017, T015, T016, T018, T019), Phase 9 (T020, T021), Phase 10 (T022,
  T023 (i)), Phase 11 (T025, its own sweep). T026 rides with the records push after it. Inside a phase: each task's
  RED and fix commits, its own tests green locally, and the phase's earlier suites rerun after each new fix. At the
  tip: the 50-run batches, the full sweep with the home hook set hashed before and after, the gated push, CI with
  every job run; the reviewer session is asked before the batches and before the sweep. A red sweep stops, is
  bisected by commit and reported before fixing; no partial-phase push. Unpushed commits are kept in a bundle file
  under the crew's scratchpad after each fix commit.
- **What it costs**: the first CI evidence for T017, and the end of its rerun rule on 203's pushes, come some hours
  later; one sweep covers five fixes, so a red result is bisected by commit; a defect found at the tip means more
  rebuilding.
- **T017's drain bound, stated**: when the 10 s bound (per stream) expires, stdout is returned empty (the text read
  so far is lost: `ReadToEndAsync` yields nothing before EOF) and stderr carries `[co-review] output-drain-incomplete:
  ... still open 10 s after the reviewer exited`. The caller then takes the empty-exit0 branch: the file-primary
  check, one retry, and if still empty a failed invocation (`no-parseable-findings-json`) whose stderr tail carries
  the marker. A host whose helper holds the pipe costs at most 20 s and a named failure: not a hang, not a silent
  empty result. The campaign path does not read stdout.
- **Containment and the drain**: `Close-SpecrewProcessContainment` (`scripts/internal/agent-tasks/process-tree.ps1:307`)
  runs in the invoker's `finally`, after the result is built (Job Object close on Windows, a KILL to the process
  group on Unix). A grandchild outlives the child until then by design ("Straggler reap ... must not outlive the
  run"); the drain waits inside that window, and whatever still runs is killed at the reap.
- **Class closure**: NONE — a scheduling ruling and a record.

### DRIFT-020 — Phase 8 records: T016's I4b cause shown, I3a unconfirmed, a residual filed; T015's limit margin

- **T016, I4b: shown to be the cause by its own RED.** HookRenderDedupe I4b on Linux CI (205's run `43739142768`,
  2026-11-15): "expected '16', got '15'" with I4a passing, so sixteen appends reported success and one row was lost.
  The stale-claim reclaim in `HookJournalAccessor.ps1` read a vanished claim's age through the 1601 sentinel (RED
  `4a2dcd21`: 13,439,325,127 s), judged it stale, and could rename a third writer's live claim away (POSIX allows it).
  Fixed in `8823b864` (a vanished or sentinel time is no claim).
- **T016, I3a: unconfirmed.** 205's run `43670851775`, attempt 1, job `132681450478`, 2026-11-15 03:22:57Z: "I3a: two
  concurrent missing-id fires BOTH render ... (expected '2', got '1')". Not the same cause: the render claim is keyed
  by each fire's own per-launch token and has no stale-reclaim path, and the log shows nothing of the fire that did
  not render. So the HookRenderDedupe rerun rule for I3a does not end with T016. The suite now prints each fire's
  output when I3a's count is wrong (`HookRenderDedupe.Tests.ps1`), so the next sighting is diagnosable.
- **T016's residual**: two reclaimers on a truly stale claim can still both reclaim; filed as B5F-089 with the
  sequence, a candidate for the follow-up feature or 206's list.
- **T015's 300 s per-suite limit, against CI today** (Cross-Platform `43883686490` on `7a7b83df`, from the step's
  log timestamps): the longest suite is `review-public-campaign-command.Tests.ps1`, 83.5 s on macOS, 72.2 s on
  Windows, 26.2 s on Linux; the next is `review-cross-platform-fault-matrix.Tests.ps1`, 28.7 s on macOS. With each
  suite now in its own pwsh (a few seconds' start-up), the margin under 300 s is about 3.5 times the longest.
- **Class closure**: NONE — records of Phase 8 work in progress.

### DRIFT-021 — Phase 8 built locally: the 50-run batches, T018's mutation check, T019, and I3a's second sighting

- **The 50-run batches** (on the reviewer session's go-ahead after 206's round 2 ended; 19:57 to 20:26 local,
  sequential, one suite at a time), each 50 runs in a row on the Phase 8 tip: `reviewer-hook-suppression` 50/50
  (265 s), `empty-result-retry` 50/50 (158 s), `co-review-service` (site 13) 50/50 (194 s),
  `agent-invoker-output-drain` (T017) 50/50 (183 s), `bootstrap-journal-claim-age` (T016) 50/50 (3 s),
  `HookRenderDedupe` (I3a, I4b and the rest) 50/50 (888 s). Local evidence only; the CI evidence is the first green
  pushes after the fixes.
- **T018**: the double top-up case passes today (the control existed; its test did not). A mutant that gives each
  top-up its own window turned it red ("Expected 2 ... but got 4") while the single-reset case stayed green; the mutant
  was reverted and the file confirmed unchanged.
- **T019**: the tracked link `.antigravitycli/f95594b5-...json` (to `C:/Users/alon.HOME/.gemini/config/projects/...`)
  removed; `.antigravitycli/` ignored. No existing check refuses a tracked link that points outside the repository;
  none added.
- **I3a, the second sighting**: 205's closeout commit `cec8ee06`, Specrew CI `43919881259` attempt 1, job
  `133486978295`, image ubuntu-24.04 20261111.370.1: "I3a ... (expected '2', got '1')", the same as the first
  (`43670851775`, image 20261111.127.1). Two images, so not image-specific. Neither log shows a cause: the suite throws
  at I3a, so I3b to I3d (journal rows, distinct tokens) never ran. Not I4b's reclaim: the render claim
  (`Request-SpecrewHookRenderClaim`, `LauncherIntegration.ps1:86`) is keyed by each fire's own per-launch GUID and has
  no stale-reclaim path. Candidates by reading: one fire's `PROVIDER_FAILED` (the provider's catch exits 0 with no
  render, and I3 never counts failures, unlike I1a) or a lost job output. Still unconfirmed; the suite now prints both
  fires' output on the next failure, and the I3a rerun rule continues.
- **B5F-090** filed: the campaign reviewer's absolute deadline with no clock on hosts without a shell (206's round 2).
- **Class closure**: NONE — Phase 8's tip goes to the sweep next.

### DRIFT-022 — The Phase 8 sweep of `aa06b3e5b` was red; four of its causes fixed (maintainer's "Fix them")

- **The sweep** (20:31 to 22:40 local, 283 suites, wall 7,751 s, 6 at a time, 1,500 s suite limit): 6 suites failed
  and lane `f203-i001-verdict-review` failed; 2 known red (B5F-036). Home hook files: 0 changed (the sweep's check and
  the crew's 12-file hash). Nothing pushed. Each failure was checked on the pushed tip `5f82692e7` in a scratch worktree
  (removed by its path):
  1. `tests/continuous-co-review/invoke-bounded-suites.ps1`, exit 1 in 1 s: Phase 8's own. T015 made
     `cross-platform-validation.yml` call the runner with `-Suite`; the sweep's CI collector takes every `tests/*.ps1` a
     push workflow names and ran it bare.
  2. The lane's `self-repo-review-integrity.tests.ps1`: red on `5f82692e7` too. It put the sealed iteration 001 into
     reviewing status in a copy, and since 001's closeout seal (`2caa32a17`) the validator stops on
     `closed-iteration-edited` before the W43 check the case exists for. The product is right; the test was stale.
  3. `version-info-states.tests.ps1`: red on `5f82692e7` too ("expected '5f82692e', got '5f82692e7'"). A source
     checkout's build id used git's default short length, now nine characters in this clone; the packager stamps eight.
  4. `start-command-non-interactive-first-run.tests.ps1`: its 300 s limit, as in every sweep since `f6478946`.
  5. `review-posix-runtime.Tests.ps1`, one case: its own 100 ms wall budget under load; 3 of 3 green alone.
  6. `review-budget-loop` and `review-loop-stops` at the 1,500 s cap. Neither reaches T017's or T015's code; their
     times have climbed every sweep. Not yet measured.
- **Decision** (the maintainer, typed in this session, about 22:50 local on 2026-11-16, after the reviewer session's
  questions were answered): "Fix them" — items 1, 2, 3 and 5, the four the crew recommended fixing before the push.
- **The fixes** (each run alone, one suite at a time, while 206's lanes ran):
  - Item 3: `5cec4bf6`, `version-check.ps1` asks for `--short=8`; `version-info-states` green. A packaged install was
    never affected (it reads `build-stamp.json`); a module run from a git checkout, the live-engine pin included,
    printed nine characters.
  - Item 5: `eee6946a`, the case's budget 30,000 ms (the reader and the sleep stay injected); 7 passed, 4 skipped.
  - Item 2: `a0c2e604`, the case checks the feature's newest numbered iteration; both cases pass on 002.
  - Item 1: RED `2d6590f6` (the sweep self-test: every file CI's list names runs with no arguments; red 3 of 58), fix
    `9b491ac5` (the runner moves to `tools/ci/`; the workflow and `bounded-suite-runner.Tests.ps1` follow; 4 of 4 and
    58 of 58 green).
  - Items 2, 3 and 5 have no separate RED commit: each was red on the pushed tip, recorded above.
- **Open, for the maintainer through the reviewer session**: item 4 and the 1,500 s suite limit. Both were ruled for
  iteration 001 only (DRIFT-077 of iteration 001, "203: bothe yes", 20:49 local on 2026-11-14); this sweep carried the
  1,500 s limit over with no iteration 002 record, which the crew disclosed. Item 6 waits for the timing measurement
  (`review-budget-loop` at `5f82692e7` and the new tip, `review-loop-stops` at the new tip), on the reviewer session's
  go; widening T026 to these suites was recommended (+0.25 SP), not decided.
- **Capacity, an overrun on record** (the reviewer session's instruction, routine): the four fixes are about 0.7 SP
  with no task row of their own, taken from the stated buffer (the plan's Effort Model, Rework 2.0 SP, the review
  buffer, option 1), so about 1.3 SP of it is left for the campaign's rework. Where they sit: item 1 (about 0.25) beside
  T015, whose runner it moves; items 2, 3 and 5 (about 0.45 together: 0.25, 0.1, 0.1) beside no Phase 8 row, since they
  were red on the pushed tip before Phase 8, and next to T026 as the sweep-health work of this phase. The task table's
  20/20 is unchanged.
- **Class closure**: item 1 by the sweep self-test's new case; items 2, 3 and 5 by their own suites, now green; items
  4 and 6 NONE yet.

### DRIFT-023 — Both sweep allowances renewed for iteration 002, T026 widened, a new full sweep tonight (maintainer's decision)

- **Decision** (the maintainer, relayed by the reviewer session under the wider delegation, "203 sweep: yes", 23:07
  local on 2026-11-16), answering the answer line the reviewer session defined. As it was shown to them: "My
  recommendation, as one answer: "203 sweep: yes". It means: 1. Fix items 1, 2, 3 and 5 before the phase is pushed: 0.7
  SP, taken from the 2 SP review buffer and recorded as such. 2. Renew both 14 Nov allowances for iteration 002 on the
  same terms. 3. Widen T026 to the three slow suites (+0.25 SP from the buffer) and run it before the next phase, so any
  limit question comes to you with a cause. 4. Run a new full sweep on the fixed tip overnight, then the push if it is
  green." A later shorter form, "203 sweep: renew both, widen T026", was answered with the first, which contains it.
- **The renewed allowances, for iteration 002** (terms from iteration 001's DRIFT-077, as the reviewer session
  described them to the maintainer): "The 1,500 s per-suite limit in full sweeps"; and "the start-command test: when it
  times out under sweep load, it counts as green if it passes alone and in CI, recorded each time". Nothing else red
  counts as green.
- **Capacity**: task rows unchanged at 20.0 SP. Buffer use on record: 0.7 SP for DRIFT-022's four fixes and 0.25 SP
  for T026's widening; about 1.05 SP of the 2.0 left for the campaign's rework.
- **T026**: widened in tasks.md and plan.md to the t008 lane plus `message-identity`, `review-loop-stops` and
  `review-budget-loop`; run after Phase 8's push and before Phase 9, whose start waits for the reviewer session to see
  T026's result.
- **The overnight sequence** (the reviewer session's, routine): the timing measurement ends and is reported; this
  records commit; the full sweep of the new tip at 1,500 s per suite with the home hook set hashed before and after;
  if green (the start-command allowance only on its terms), the gated push of Phase 8 and CI with every job, then the
  rerun rules that end, in the drift log; if red for any other reason, stop, sort by cause, push nothing, report.
- **Class closure**: NONE — a ruling and a scope decision, not a boundary approval.

### DRIFT-024 — The timing measurement, and the Ubuntu runner image that moved under the CI

- **The measurement** (on the reviewer session's go after 206's lanes, 23:05 to 23:28 local on 2026-11-16, one suite at
  a time through `run-suites.ps1 -Throttle 1` with a 2,400 s limit, each commit in a scratch worktree removed by its
  path; the home hook set identical before and after; 0 files written to the redirected home):

  | Suite | Commit | Alone | In the `aa06b3e5b` sweep | Tests |
  | --- | --- | --- | --- | --- |
  | `review-budget-loop` | `5f82692e7` | 356 s | (not swept) | 23 of 23 |
  | `review-budget-loop` | `9779a4b33` | 390 s | over 1,500 s | 24 of 24 |
  | `review-loop-stops` | `9779a4b33` | 382 s | over 1,500 s | 21 of 21 |
  | `start-command-non-interactive-first-run` | `9779a4b33` | 235 s | 301 s (its own 300 s limit) | passed |

  T018's one new case costs about 34 s (the suite averages about 15 s a case), so Phase 8 explains none of tonight's two
  caps: alone, both suites take about 6.5 minutes; in the sweep, 6 suites at a time, about 4 times that. Why the sweep
  times have climbed sweep after sweep is T026's question, as widened.
- **The start-command allowance** (DRIFT-023's terms): the "passes alone" fact for this tip is the 235 s run above; it
  is used only if the next sweep times it out and CI on the push passes it, and is recorded then.
- **The CI fault** (the reviewer session's ruling, routine; T015 owns the file): Cross-Platform Validation's "Ubuntu
  Validation" failed at "Setup PowerShell" on 205's `8ebfef8f` (run `43954284857`, job `133604592995`) and 206's
  `7b54d49d` (run `43956458711`, job `133612182895`, 21:05:31Z): "powershell depends on libicu72 | ... | libicu52",
  every later step skipped. It ran on image `ubuntu-26.04`, version 20261111.196.1: `ubuntu-latest` is moving to
  26.04. The same run's green wrapper-proof job (`133612182422`, same image) shows why it stayed green: dpkg "Selecting
  previously unselected package powershell" (the image ships no pwsh), the 7.4.1 package failed on libicu, and its
  `|| apt-get install -f -y` upgraded it to 7.7.0 from `packages.microsoft.com/ubuntu/26.04/prod`, so that job ran
  PowerShell 7.7.0, not 7.4.1.
- **The fix**: `f2493ccc` (workflow file only). All three Ubuntu "Setup PowerShell" steps use the runner's pwsh when it
  has one and otherwise install `powershell` from Microsoft's package feed, failing with an `::error::` naming the OS.
  Each prints its version. The RED is the two runs above; no local test can reproduce a runner image. No test reads the
  step; the sweep self-test, which reads this workflow, is 58 of 58. Nothing in the repository depends on 7.4.x (every
  script requires 7.0). The Ubuntu jobs will run 7.7.0 on 26.04 runners.
- **Not changed, for the maintainer**: `runs-on: ubuntu-latest` (four jobs in this workflow, and specrew-ci.yml's
  jobs). The label moved under the project's CI without notice. Whether to pin an image is a separate decision. The
  reviewer session will ask whether 205 and 206 take `f2493ccc` by cherry-pick, so the text is the same everywhere.
- **In the reviewer session's words** (routine, on reading the fix): that green job was already running 7.7.0 from
  the feed, so the 7.4.1 pin was fiction on the new image. The Ubuntu jobs now run whatever pwsh the runner or
  Microsoft's feed provides; nothing in the tree depends on 7.4.x (checked with `git grep` over every `.ps1`, `.psd1`,
  `.psm1` and `.sh` for `7.4.<n>`, a `PSVersion` test against 7.4 and `-Version 7.<n>` above 7.0: no match outside the
  removed download lines).
- **Class closure**: NONE — whether to pin the runner image is the maintainer's decision, not taken here; the setup
  step itself no longer depends on one image's library versions.

### DRIFT-025 — Phase 8 pushed; two T015 defects found by CI and fixed; the CI fixes pushed without a green sweep (maintainer's decision)

- **The first push**: the sweep of `0e8ccd890` (23:34 to 01:38 local, 2026-11-16/17) was green but for the
  start-command allowance (301 s in the sweep, 209 s alone at `0e8ccd890`, 01:42); all ten lanes exit 0;
  `review-budget-loop` 1,478 s and `review-loop-stops` 1,461 s under the 1,500 s limit; home hook files 0 changed.
  Pushed `5f82692e7..0e8ccd890` at 01:43. Markdownlint ran on the changed Markdown outside `.squad/` and
  `.specify/`, as CI and `.markdownlintignore` scope it; `.squad/decisions.md` has two MD003 errors that were already
  on origin.
- **CI on `0e8ccd890`**: Test green; Cross-Platform Validation red (run `43981760363`); Specrew CI red (run
  `43981760146`, Deterministic gate; Contract lane skipped). Two separate T015 defects, neither visible to a sweep:
  1. The Cross-Platform step passed its suite array through `pwsh -File ... -Suite $suites`, which does not bind an
     array: "A positional parameter cannot be found that accepts argument
     './tests/continuous-co-review/unit/path-identity-volume-differential.Tests.ps1'" on all three legs (jobs
     `133699729756`, `133699729901`, `133699729799`); no suite ran. The runner's own test only ever passed one suite.
     RED `396825b3b` (the runner tested through the workflow step's own call line and exit check, read from the
     workflow, with two or more suites; red 3 of 8 with CI's error), fix `95f9bb764` (the step calls the runner in
     its own process; 8 of 8).
  2. The runner's child always imported Pester 5.7.1; the Deterministic gate has Pester 5.9.0 only ("The specified
     module 'Pester' with version '5.7.1' was not loaded", job `133701210065`). RED `527dbc439` (red 1 of 9 under
     Pester 5.8.0), fix `72ffa5500` (the child imports the caller's Pester, else 5.7.1; 9 of 9 under 5.8.0 and
     5.7.1).
  Both reported to the reviewer session before fixing; built on its routine ruling ("203: yes. Build the fix now").
- **The sweep of `72ffa5500`** (02:12 to 04:27): red on the stop condition. `review-budget-loop` and
  `review-loop-stops` timed out at 1,500 s and lane `f203-i001-t008-suites` at 900 s; no other failure but the
  start-command allowance; home 0 changed. Nothing of feature 205 or 206 ran on this machine in that window (the reviewer
  session, 04:28). What did run is in DRIFT-026. Nothing was pushed.
- **Decision** (the maintainer, typed directly in this session at about 18:13 local on 2026-11-17): "203: push the CI
  fixes". A one-time exception to the green-sweep rule for `72ffa5500`. The sweep cannot execute the workflow steps
  these two fixes change; only CI can. Gate: clean tree, no changed Markdown, governance `-ChangedOnly` green. Pushed
  `0e8ccd890..72ffa5500` at 18:14.
- **CI on `72ffa5500`, every job green**: Test `44123440977`; Cross-Platform Validation `44123441228` (all eight jobs,
  Ubuntu Validation on `ubuntu-26.04`); Specrew CI `44123440978` (Lint, Self-leak firewall, Deterministic gate
  `134184229332`, Contract lane `134194251903`). The three deterministic jobs ran their suites, each named with its
  count and time. One line per leg:
  - Ubuntu (`134180684839`, `ubuntu-26.04`): "--- deterministic suite:
    ./tests/continuous-co-review/integration/review-cross-platform-fault-matrix.Tests.ps1 | Tests completed in 22.79s
    | Tests Passed: 13, Failed: 0", 15 suites in all.
  - Windows (`134180684547`, `windows-2025-vs2026`): "--- deterministic suite:
    ./tests/continuous-co-review/unit/review-public-campaign-command.Tests.ps1 | Tests completed in 63.14s | Tests
    Passed: 40, Failed: 0", 15 suites.
  - macOS (`134180685099`, `macos-26-arm64`): "--- deterministic suite:
    ./tests/continuous-co-review/unit/review-posix-runtime.Tests.ps1 | Tests completed in 19.9s | Tests Passed: 11,
    Failed: 0", 15 suites.
- **The start-command allowance** (DRIFT-023's terms), used for the sweeps of `0e8ccd890` and `72ffa5500` (301 s
  each): it passed alone at `0e8ccd890` in 209 s, and it passed in CI's Contract lane on `72ffa5500` (job
  `134194251903`, "PASS: Bootstrap completed successfully", 16:36Z). Home hook files 0 changed in every sweep and solo
  run.
- **The rerun rules that end** (the reviewer session's wording): on 203's own pushes, reviewer-hook-suppression and
  empty-result-retry (T017), site 13 (T015) and HookRenderDedupe I4b (T016) end with CI green on this push; I3a
  continues; for 205 and 206 nothing ends until this reaches main.
- **Tasks**: T017, T015, T016, T018 and T019 marked done through the task writer, and T026 with DRIFT-026.
- **Capacity**: the two T015 fixes about 0.5 SP from the stated buffer, an overrun on record beside T015.
- **Class closure**: the array-binding defect is covered by the runner test that reads and runs the workflow's own call
  line, and the Pester-version defect by the caller's-Pester case. The sweep's blindness to workflow steps is NONE —
  it is a property of the sweep that is not fixed here, so a change that only CI can execute still needs CI to show it.

### DRIFT-026 — T026 as widened: the slow suites do not grow alone; in a sweep they wait on something not shown

- **Run alone** (04:30 to 06:19 local, 2026-11-17, one at a time; `a9a13583e` / `da78b600c` / `72ffa5500`):
  `review-budget-loop` 445 / 440 / 496 s; `review-loop-stops` 486 / 485 / 528 s; `message-identity` 585 / 584 / 620
  s. There is no growth from `a9a13583e` (just before round D's whole-transcript fix `99223e7d`) to `da78b600c`, so
  that read, the suspect T026 was opened for, is ruled out. The tip's extra 36 to 56 s is partly T018's case and partly
  outside disk activity during two of its runs. Lane `f203-i001-t008-suites` alone exceeded its 900 s limit at
  `da78b600c` and at `72ffa5500`, although it took 837 to 846 s inside earlier sweeps.
- **The machine, not the code**: `review-budget-loop` at the same suite code took 390 s at 23:05 and 496 to 511 s from
  04:30 on.
- **Six at once** (Throttle 6, 06:20 to 06:44): `review-budget-loop` 1,459 s (2.9 times its alone time),
  `review-loop-stops` 1,454 s (2.75), `message-identity` 1,421 s (2.3). Total CPU averaged 22.8 %, the same as one
  suite alone, and never reached 90 %; the disk was idle.
- **Separate homes** (06:47 to 07:12, six `run-suites` processes, each with its own `SPECREW_USER_HOME_OVERRIDE`):
  within 2 % of the shared-home run, as predicted from reading. These suites keep their repositories under `TestDrive`
  and never read the home. In the same run: processor performance 167 % of base, no parked cores, processor queue 0,
  Defender about 20 % of one core, and pwsh about 1.25 cores for all six suites. So there is no CPU cap and no CPU
  queue: the time is spent waiting.
- **The temp folder** (07:15 to 07:32): `review-budget-loop` alone took 511 s with TEMP and TMP pointed at a new empty
  folder and 506 s with the normal one, so it is not the cause. By reading, `%TEMP%\specrew-cited-turns` (7,538 files,
  2.2 MB) is only written with unique names, and neither the helper nor the product lists it. Separately, the tests
  leave about 20,000 folders in `%TEMP%` (14,235 `f202-form-*`, 6,031 `f202-msgid-*`): a hygiene finding, not shown
  to cost time, left to the maintainer.
- **What else ran during the `72ffa5500` sweep** (Windows logs; the sweep driver logs no process list): a Visual Studio
  background download (02:31 to 02:50), the 03:29 maintenance batch, and a Defender intelligence update at 04:05.
  This shows overlap only, not cost. The Kernel-Power log shows Modern Standby entered at 20:57:53 on 2026-11-16 with
  no exit since.
- **Mine, for the record**: the first six-way attempt passed its suite array through `pwsh -File`, the defect fixed
  in T015 the same night, and ran nothing; the rerun used a list file.
- **Left for the maintainer**: a Windows Performance Recorder trace of a six-way run, or one run with a Defender
  exclusion on the test temp roots, to find the shared wait. Also the t008 lane's 900 s limit, which the review
  campaign's preflight would hit today. Also the two suites' cap; splitting each into two files keeps them under it
  whatever the cause. No throttle, limit or test was changed.
- **Capacity**: about 1.0 SP against the 0.75 planned (0.5 in the row and 0.25 from the buffer), so a further 0.25
  from the buffer. About 0.3 SP of the 2.0 SP buffer is left.
- **Class closure**: NONE — the cause of the shared wait is not shown; the measurement is recorded and the decisions
  are the maintainer's.

### DRIFT-027 — The t008 lane's limit raised to 1,500 s (maintainer's decision)

- **Decision** (the maintainer, relayed by the reviewer session under the wider delegation, "203 t008 lane: 1500",
  18:50 local on 2026-11-17, answering the reviewer session's recommended line): in `.specrew/verification-plan.json`,
  `timeout_seconds` of command `f203-i001-t008-suites` goes from 900 to 1,500. Only that value; no other lane, suite or
  cap in the sweep driver.
- **Why** (DRIFT-026): the lane took 838 s on `da78b600` and over 900 s alone at `da78b600c` and at `72ffa5500`, with no
  code cause found; the limit had no margin, and the review campaign's preflight reads the same field.
- **Where the value is read**: the review preflight resolves it through `Resolve-ContinuousCoReviewVerificationTimeout`
  (`verification-plan-contract.ps1:82`; the engine allows up to 3,600 s), and the sweep's `run-lane.ps1:20` reads the
  same field. Nothing hashes the plan to bind this value: the review campaign records a `verification_plan_sha256` per
  round (`review-authority-core.ps1:567`), and iteration 002's campaign has not started; the tests that read the real
  plan check lane names, not timeouts. No second file changed.
- **Landing**: its own commit, before the Phase 9 sweep, so that sweep runs with it and Phase 9's gated push carries it
  (not a records-only change).
- **Class closure**: NONE — a limit change on the maintainer's word; the lane's time is reported against 1,500 s in the
  Phase 9 sweep.

### DRIFT-028 — The sweep runs at Throttle 3 (maintainer's decision); the split of the two slow suites waits for a measured trigger (the reviewer session's judgment)

- **Throttle** (the maintainer, relayed by the reviewer session under the wider delegation, "203 throttle: 3", 18:49
  local on 2026-11-17, answering the reviewer session's recommended line): the next full sweep (Phase 9's) runs with
  `-Throttle 3` as a launch option. No default changes in `sweep-full.ps1` or `run-suites.ps1`, and no test or cap
  changes. It is measured against DRIFT-026's Throttle 6 figures: the suite phase's total and each slow suite's time.
- **Split** (the maintainer, relayed, 18:58 local: "203: split, if you think that it is beneficial and eventually save
  time, do it now"). The reviewer session's judgment, marked as theirs: not now, with a measured trigger. Today the
  split is not shown to save time: at Throttle 3 the two suites should return near their alone time (about 500 s
  against the 1,500 s cap), and then it buys nothing. It would cost about 1 SP with about 0.3 SP of buffer left, and it
  would add test-file changes to the review campaign's scope.
- **The trigger** (the reviewer session's): in the Phase 9 sweep at Throttle 3, if `review-budget-loop` or
  `review-loop-stops` takes more than 1,000 s, or the suite phase's total is more than 1.5 times the Throttle 6
  total, the crew stops after the sweep and reports the numbers; the reviewer session takes the split to the maintainer
  as a sized task. Otherwise the split is recorded as a deferred item with the measurement beside it.
- **T020** done: round E `finding-cf1fe81e0398f883` in two RED-and-fix pairs (`86c320fb5` red 2 of 28, `a9c791614`;
  `282e655b3` red 1 of 29, `43cc5c5bf`).
- **Class closure**: the T020 halves by their cases in `authorization-consumers`. The throttle and the split are
  NONE — process decisions measured in the Phase 9 sweep.

### DRIFT-029 — A Codex-writer trial (maintainer's decision); T021 done on Claude, the trial moves to T022

- **Decision** (the maintainer, relayed by the reviewer session under the wider delegation, "203: yes, lets do a single
  round of implementation and see if it works", 19:11 local on 2026-11-17, answering the reviewer session's line "203:
  Codex writer trial on T021"): one task's implementation written by Codex under the crew's supervision, to learn
  whether the pattern saves Claude budget. The crew writes the failing test; Codex makes it green in a plain local clone
  outside every governed folder; only a patch limited to the task's files comes back; the crew runs the suites, reads
  the whole diff and commits, and the commit names Codex and its model as the writer.
- **The task changed from T021 to T022** (the reviewer session's ruling, routine, marked as theirs): the trial message
  reached the crew after T021's fix was written and green (RED `3151dc407`; fix `8eb755d07`, written by Claude). T021
  was the reviewer session's choice of task, not the maintainer's, and a six-line fix already written cannot show
  whether the pattern saves budget; T022 is a real code task and a fair test. T022 starts only after Phase 9 is pushed.
- **Measurement windows** (local, first tool call to the green commit, on Claude): T020 about 18:44 to 19:03 (green
  `43cc5c5bf`); T021 about 19:05 to 19:16 (fix written; committed `8eb755d07` at 19:18 after the ruling). T022's
  window will be noted the same way. The reviewer session computes the Claude tokens per window from the transcripts.
- **T021 done**: round E `finding-a537d3f72672e5f5`, the stop-answer fallback on the recovery path, reported at the
  next message, with nothing recorded (`typed-act-writer` case 9b, 52 of 52).
- **Class closure**: T021 by case 9b's stop-answer case. The trial is NONE — a process decision, measured on T022.
- **The trial round on T022** (records-rule half; accepted by the reviewer session as reported): RED `ddafb0009`
  (22:55 local; `records-only-source-repo-narrowed` red 16 of 31, the FR-009 case `:112` amended, red 1 of 11); Codex
  (CLI 0.166.0, `gpt-6.1-sol`, reasoning high) ran 22:58:58 to 23:02:25, exit 0, first try, no fallback and no
  follow-up brief; its patch changed only the two named functions and one private helper beside them (+49/−2); the
  crew's runs: 31 of 31, 11 of 11, the nine other suites that load the gate, and `path-identity` 18 green; committed
  `adedce10e` at 23:09:32 naming Codex and its model. Codex's tokens: 912,232 input (862,720 cached), 5,101 output.
- **The method, as run**: a plain clone at the RED commit in a temp folder the crew created, deleted afterwards by
  its exact path. Removed from the clone before the run: `.agents` (the reviewer session's rule), and the tracked
  `.specrew` (so that no `.specrew` afterwards proves no hook wrote there), `.codex` (Codex agent definitions) and
  `AGENTS.md` (Codex loads it as instructions) — the reviewer session ruled these right and part of the method. TEMP
  and TMP inside the clone; `SPECREW_REFOCUS_DISABLE=1` and `SPECREW_DISABLE_EVENTS` set; the brief limited Codex to
  two functions and forbade commits, specrew commands and the governed folders. Proof: no `.specrew`, `.codex` or
  `.agents` in the clone after the run; no hook journal entry with the clone's path; the 12 home hook files identical;
  the `--json` log shows 14 commands, all in the clone, only the two named test files run, and a read-only probe for
  `AGENTS.md` up the folder chain to the home folder.
- **Codex wrote to the user's Codex config**: despite `--ignore-user-config`, `~/.codex/config.toml` gained
  `[projects.'c:\users\alon\appdata\local\temp\t022-codex-cbf94547'] trust_level = "trusted"` at the run's start
  (lower-cased, while the `-c` override was mixed case). The `-c` trust override, or Codex itself, persisted an entry
  for a temp path, so each such run would add one. Left in place; removing it is the maintainer's (the reviewer session
  is telling them).
- **The measurement** (the reviewer session's, from the crew's transcript by time window): T020 21 replies and 18,164
  output tokens; T021 17 replies and 12,006; the trial round 52 replies and 49,442, of which the RED 23 replies and
  25,377, and the setup, Codex run, verification, commit and report 29 replies and 24,065. The supervision alone cost
  more than either task the crew wrote whole.
- **Conclusion** (the reviewer session's, for the maintainer): the pattern is safe and the patch was good, but it does
  not save Claude budget at this task size, because test-first puts the work in the tests. Unless the maintainer says
  otherwise, no further Codex-writer rounds in this iteration. T022's gate half is the crew's, with 206's stop-on-
  findings sequence as its RED, and takes the two minor points of the patch: the helper's header comment, and the
  extension check on a case-sensitive volume, with a test.

### DRIFT-030 — Phase 9 swept green at Throttle 3; the split of the two slow suites is deferred with its measurement

- **The sweep of `5d1f3c1d1`** (Throttle 3, `-SuiteTimeoutSeconds 1500`, 20:14 to 22:39 local, 2026-11-17): 282 suites,
  1 failed, 2 known red (B5F-036), 0 spanned standby, 0 CI suites missing; all ten lanes exit 0; home hook files 0
  changed before and during the sweep, 0 files written to the redirected home. The one failure is the start-command
  allowance (below).
- **The slow suites** (Throttle 3 against DRIFT-026's Throttle 6 figures, cap 1,500 s): `review-budget-loop` 1,000 s
  (1,459 s), `review-loop-stops` 940 s (1,454 s), `message-identity` 752 s (1,421 s). Lane `f203-i001-t008-suites` took
  932 s against its 1,500 s limit (DRIFT-027).
- **Overlap with feature 206** (the crew's process sampler, every 30 s; it cannot tell 206's suites from the sweep's by
  name): 206's final check ran 20:33:23 to 21:02:30. `review-budget-loop` ran about 20:50:31 to 21:06:57 and
  `review-loop-stops` about 20:53:37 to 21:09:00, almost wholly inside that window; neither failed nor reached its cap.
  `message-identity` and the start-command suite were not seen before the sampler stopped at 21:14, so they ran after
  it.
- **The suite phase** (sweep wall minus lanes): 8,685 − 3,034 = 5,651 s, against 4,814 s at `72ffa5500` and 4,619 s at
  `0e8ccd890`, both Throttle 6: 1.17 and 1.22 times.
- **The split trigger** (DRIFT-028) is not tripped: the reviewer session's call, under the maintainer's words of 18:58.
  `review-budget-loop` is at 1,000 s, not more than 1,000 s, and ran almost wholly inside 206's window;
  `review-loop-stops` is under; the suite phase is under 1.5 times. Throttle 3 stays the setting for this crew's sweeps:
  every slow suite has 500 s or more of margin under the cap, at about a fifth more suite-phase time.
- **Deferred item**: splitting `review-budget-loop.Tests.ps1` and `review-loop-stops.Tests.ps1` into two files each,
  about 1 SP, with the measurement above beside it (1,000 s and 940 s at Throttle 3; 1,459 s and 1,454 s at Throttle
  6; about 445 to 528 s alone, DRIFT-026). It is taken to the maintainer as a sized task if a later sweep trips the
  trigger.
- **The start-command allowance** (DRIFT-023's terms), used for this sweep (301 s, its own 300 s limit): it passed
  alone at `5d1f3c1d1` in 219 s (22:41:39 to 22:45:18, scratch worktree under the crew's temp root, removed by its
  path; home hook files identical before and after; 0 files written to the redirected home). The CI half: the
  Contract lane on `dfe675eea` ran it, "PASS: Bootstrap completed successfully" (job `134368805377`, 21:10:08Z).
- **CI on `dfe675eea`, every job green** (concluded 23:12 local): Specrew CI `44172885150` (Lint, Self-leak firewall,
  Deterministic gate `134359629939`, Contract lane `134368805377`); Test `44172885148`; Cross-Platform Validation
  `44172885295` (all eight jobs).
- **Next** (the reviewer session's routine rulings): the gated push of Phase 9 and CI on every job; T022's trial starts
  after the push, with CI followed in parallel and the trial stopped where it is if any job goes red.
- **Class closure**: NONE — a measurement and process decisions; the split stays a deferred item, not a fix.

### DRIFT-031 — T022's gate half: the human's stop counts for the findings it accepted and survives the review record; the packet's coverage statement deferred (DRIFT-032)

- **The sequence** (feature 206 on main's engine, 2026-11-17, relayed by the reviewer session; read on this engine): a
  round with an open major finding, the stop's `accept-current` disposition for the reviewed digest, then the review
  record the sign-off sync demands. On this engine (and the pin `da78b600`, `review-signoff-evidence-gate.ps1:1211`) the
  sign-off already blocked at the reviewed digest, `review-findings-open`: the acceptance never counted for the open
  findings. After the records commit it refused `records-only-delta-over-non-authorizing-result`: the records-only
  branch never read the acceptance (DRIFT-078). Either way the human typed a second line (DRIFT-091). The crew's earlier
  answer to the reviewer session (only the records commit costs a line) was corrected the same evening.
- **RED** `37e4c0f33` (`tests/unit/review-end-one-approval.Tests.ps1`, a real repository and authority store, entered at
  `Get-ContinuousCoReviewSignoffGateDecision`): red 3 of 8.
- **Fix 1** `1cbdb12d5`: when the latest result has a valid `accept-current` disposition for the digest it reviewed
  (`require-correction` still wins), the findings still open do not hold the sign-off. They stay listed as not covered,
  rendered "Not covered (open, accepted at your stop)" (an `accepted` flag on the item; the kind stays `not-covered`,
  so the retro scaffolder in the `.specify` mirror is unchanged). A later round makes a newer latest result, so an
  earlier stop never covers a finding a later round reports. 7 of 8.
- **Fix 2** `4f8e4691b`: in the records-only branch the same acceptance authorizes the result, as it does on the
  reviewed digest. A code commit after the stop still stales. 8 of 8.
- **Pinned** (passing): no stop, `require-correction`, a code commit after the stop, and a records commit with no stop
  all block. B5F-071's first half (`70530c56d`): the next round's explicit `resolved` on moved files closes a fixed
  finding and the sign-off releases without listing it; `still-open` keeps it open. Passing since T008 (`845e212dc`,
  "an open finding closes only on the reviewer's explicit resolved on moved files"); 203 iteration 001's rounds were
  launched from a pin older than that. So every case in T022's acceptance list has a named test.
- **The Codex patch's two minor points** (the reviewer session's ruling): RED `c2781c8ad` (red 1 of 32), fix
  `9191a8403`: the extension check ignores case on every volume (an upper-case `.MD` no longer falls back to records on
  a case-sensitive volume), and the helper has its header comment.
- **Not built: the sign-off packet's coverage statement**, deferred by the maintainer (DRIFT-032). T022 is done
  without it.
- **Batch** (local check, not the push gate; the reviewer session's go-ahead): 23 suites at Throttle 3 (the 14 that call the sign-off gate, packet or listing, and the 11 that load the classifier, two shared), 23:32 to 23:57 local, 0 failed, 0 spanned standby, home hook files identical before and after; the longest `review-public-campaign-command` 704 s and `review-loop-stops` 621 s.
- **Class closure**: the stop's authority by `review-end-one-approval`'s cases; the coverage statement is DRIFT-032's.

### DRIFT-032 — T022's sign-off packet coverage statement is deferred to the follow-up feature (maintainer's decision)

- **Decision** (the maintainer, relayed by the reviewer session under the wider delegation, "203 T022 packet statement:
  defer", 23:43 local on 2026-11-17, answering the reviewer session's recommended line): the statement in T022's Work
  text - fixed findings and their failing-first tests, open findings and where they go, records and code changed since
  the last round, apart - is not built in iteration 002. It moves to the follow-up feature, to sit with the coverage
  line (B5F-075, the work that was T024) as one design. T022 closes without it.
- **Why** (the reviewer session's two reasons, given to the maintainer): the engine keeps no link from a finding to the
  test that fixed it, so "fixed behind which failing-first test" has no data to come from; and the statement overlaps
  the coverage line already in the follow-up, so building both now would build one thing twice.
- **What changes**: T022's Work text in tasks.md and the plan (its row and the FR-011 line) name the statement as
  deferred with this entry's id; B5F-075 names the deferred statement beside the coverage line, so the follow-up's
  triage sees one item (the reviewer session will put it in the first group there). No other wording changes.
- **Class closure**: NONE — a scope decision; the work is recorded where the follow-up's triage reads it.

### DRIFT-033 — T023 (i): a folder waiting for its plan verdict is not missing its plan (B5F-083); notes for T030's merge

- **RED** `1b682f1b2` (`tests/unit/plan-crossing-pending.tests.ps1`, the validator on temp fixtures): red 4 of 10. The
  governance check refused an iteration folder with no `plan.md` while its plan crossing was the next one pending.
- **Fix** `df3ff11cd`: `Get-SpecrewPlanCrossingState` (`validate-governance.ps1`, beside `Test-IterationGovernance`)
  reads the last authorized boundary through the same enforcement-state reader as feature 206's T034 and asks
  `Get-SpecrewPendingBoundaryCrossing` whether the pending crossing is the plan crossing itself (after `clarify`, or after
  `iteration-closeout` for a new iteration). Written to 206's round-2 rule from the start (the reviewer session's terms):
  only the crossing that comes next is pending, and the iteration is compared even when the session names none (then
  only the feature's newest folder can be pending). A missing start context accepts with a warning naming the file, so in
  CI the refusing half does not hold (206's item 53). Pinned refusals: `plan` or a later boundary authorized, `specify`
  with `clarify` still to come, another iteration, an older folder with no session iteration, another feature. The
  `.specify` mirror and its hash record were refreshed in the same commit (`specify-mirror-record` 6 of 6). 10 of 10.
- **T023 stays in progress**: (ii), the sync and the check together over the sign-off and retro sequences, waits on
  main merged in (T030).
- **Notes for T030's merge** (owed to the reviewer session): 206's T034 brings `Get-SpecrewRecordApprovalState` into the
  same file; the two functions sit apart (206's after `Add-ValidatorStopMessage`, this one before
  `Test-IterationGovernance`) and keep separate names, so the merge is expected to take both. 206's round-2 finding
  `finding-e2ef0515b3bc7a8f` (minor; that function returned 'pending' under any earlier boundary and skipped the
  iteration when the number was blank) is on T030's expected-conflict list; it was fixed on 206 in `d1e428b98`, and this
  function follows the fixed rule.
- **Class closure**: the plan crossing by `plan-crossing-pending`'s cases; CI's blind spot is NONE here — it is 206's
  item 53, recorded there.

### DRIFT-034 — The Visual Studio Installer replaced Git twice under the Phase 10 sweep; both sweep starts stopped, nothing retried

- **What replaced Git**: an overnight Visual Studio Installer update (the orchestrator `setup.exe update`, PID 79988,
  started 00:27:07 local on 2026-11-18; logs `%TEMP%\dd_setup_20261118002722*.log` and
  `%TEMP%\dd_setup_20261118010827*.log`). Each Visual Studio installation carries its own `GitV2` package, and each
  session's plan uninstalls the version it recorded and installs the new one, by running Git for Windows' own
  uninstaller over whatever is installed.
- **Window 1** (the Enterprise 2026 session): planned at 00:27:48 "GitV2,version=2.55.0.5 ... Uninstall" and
  "GitV2,version=2.56.0.4 ... Install"; ran `C:\Program Files\Git\unins000.exe /VERYSILENT` at 00:38:38, after which
  `C:\Program Files\Git\mingw64\bin` was empty and every git command failed "error launching git: The system cannot
  find the path specified"; 2.56.0.4 was installed at 01:03 to 01:04 (`git version 2.56.0.windows.4`). The session
  finished at 01:06:54. Git 2.56 keeps its binaries under `ucrt64`, not `mingw64`.
- **Window 2** (the Enterprise 2022 session, 17.14.45, started 01:08:26): planned "GitV2,version=2.51.1.2 ...
  Uninstall" and "2.56.0.4 ... Install"; its uninstall at 01:12:28 removed the 2.56 just installed; Git worked again at
  about 01:21 and the session finished at 01:21:49. Build Tools 2019 and Enterprise 2026 Preview were not updated.
  Version strings: 2.55.0.5 out at 00:38:38; 2.56.0.4 in at 01:04; out at 01:12:28 (that session recorded 2.51.1.2); in
  at about 01:21. The reviewer session is asking the maintainer to start no further updates during sweeps.
- **The Phase 10 sweep of `3ced8938b`** (Throttle 3): the first start (about 00:07) was stopped at 00:44 by the
  reviewer session's ruling, as invalid from 00:38:36; the second (about 01:05) was stopped at 01:13 when git failed
  again. Neither wrote per-suite results (the listing is written when the suite phase ends), so the suites that failed
  for this reason are not known by name; the only named failure is the crew's own single run of
  `tests/bootstrap/RollingHandover.Tests.ps1` at 00:40 and 00:41 ("error launching git"), which passed at 00:29 and
  again alone at 01:05 on 2.56. Nothing was retried; both sweep checkouts were removed by their exact paths once Git was
  back, at 01:05 and 01:34. The crew's git commands all completed before each break (the T025 commit `7f601b9e9` at
  01:09:05); no lock file was left.
- **On Git 2.56**, alone, before the restart: `RollingHandover`, `HookPacketCapture`, `hook-run-git-snapshot` 5,
  `dispatcher-stop-block`, `ProviderMirrorParity`, `conformance-material-turn-gate` 3, `flush-race-forensic` 2,
  `hook-transcript-tail` 6, `hook-git-snapshot-reader` 6, all green (01:05 to 01:07), and again before the third start.
- **"Back" means no installer activity** (the reviewer session's rule, corrected): no child setup or msiexec and no new
  installer log, plus a working `git --version`. The orchestrator's window can stay open idle, so "no setup.exe" is the
  wrong test; the crew's own watcher used a path pattern that missed that process, and the crew went by the reviewer
  session's word. During the third sweep the crew samples `git --version` every few minutes and stops the sweep at once
  if it fails.
- **Class closure**: NONE — a machine event outside the project; the guard is the sampler during sweeps.

### DRIFT-035 — New suites were added with no lane, and the pre-push batch did not run the class-guard lanes; found by the Phase 10 sweep before any push

- **What happened**: T022 and T023 added three suites (`records-only-source-repo-narrowed`,
  `review-end-one-approval`, `plan-crossing-pending`), and no lane in `.specrew/verification-plan.json` named them.
  The crew's pre-push batch ran the new suites and their neighbours, but not the class-guard lanes. The Phase 10 sweep
  of `3ced8938b` (282 suites, 0 failed, 2 known red B5F-036; ended 02:45 local on 2026-11-18) failed lane
  `f199-class-guards-a` on `tests/unit/every-suite-is-named-by-a-lane.tests.ps1`, the check that every test file on
  disk is named by a lane. Nothing was pushed. The same check on the local T025 line found T025's three suites
  (`hook-run-git-snapshot`, `hook-git-snapshot-reader`, `hook-transcript-tail`) unnamed too.
- **The fix** (the reviewer session's routine ruling, Option 1): the branch was rebuilt on `3ced8938b`. Phase 10
  gained one commit, `c108f00e5`, which adds the three T022/T023 suites to lane `f203-i001-suites` (only that command's
  suite list and label changed). T025's four commits and DRIFT-034 were replayed on top with no conflicts, and
  `597c653c1` adds T025's three suites to the same lane. That keeps T025 local, out of the Phase 10 push. Before the
  rebuild, the old tip was kept as the local branch `203-backup-before-rebuild` and a bundle of the unpushed commits.
  The rebuilt tip differs from the old tip only in `.specrew/verification-plan.json`. The only test that reads this
  repository's own plan is the class guard; other tests build their own copies, and none pins the plan's hash.
- **Checks on `c108f00e5`**: fail-fast in a temp worktree with a redirected home: `f199-class-guards-a` exit 0 in
  116 s, `f203-i001-suites` exit 0 in 464 s (under the reviewer session's 700 s mark). Then the full sweep (03:02 to
  04:05 local, 3 at a time, 1,500 s per suite): 282 suites, 0 failed, 2 known red (B5F-036), all 10 lanes exit 0
  (`f203-i001-suites` 393 s). Home hook files: 0 changed before or during, 0 written to the redirected home. The
  crew's 12-file hash was identical before and after. `git --version` was sampled every 2 minutes, 32 samples, all ok.
  markdownlint and `validate-governance -ChangedOnly` were green on `c108f00e5`, and it was pushed at 04:05:53
  (`dfe675eea..c108f00e5`).
- **Standing practice from now** (the reviewer session's ruling): any commit that adds a test file runs the
  class-guard lanes (`f199-class-guards-a` and `-b`) in its own batch, before the push.
- **Where this entry lands** (the reviewer session's routine ruling): on T025's local line; there is no records-only
  push on `c108f00e5`, so the Phase 10 push stays exactly the swept revision.
- **Class closure**: the guard already existed and caught it; the gap was in the crew's batch, now closed by the
  standing practice above.

### DRIFT-036 — 206's 13 hand-over items checked against 203; five handed back; the records tidied

- **The check** (the reviewer session's request, 2026-11-18, for 206's closeout seed): each of the 13 items feature 206
  handed to 203 (206's bug-list items 3, 7, 8, 9, 13, 14, 27, 42, 58 to 62) was read against 203's records and code on
  `597c653c1`. Result: 8 fixed on the 203 branch, none planned in iteration 002, 5 handed back (9, 14, 27, 42, 62).
- **The hand-back note** (the reviewer session's routine ruling): `specs/203-beta5-stabilization/handback-to-next-bug-bash.md`,
  readable alone. It lists the five items handed back with their reasons and 203 findings, and the fixed but thinly
  guarded items as test candidates: 59 and 60 have no named test, 58 is guarded only by the partial case and not by
  206's sequence, 3's cause is "likely", and 7's hang is unexplained. 206's seed stays as written.
- **The records behind 58 to 61**, which name no 206 item. 58, 59 and 60 were fixed by T008's redesign in iteration
  001 (DRIFT-052: "Partial findings", RED `047cd6a0e` and fix `8b98e2ef7`; item 3, what spends a round; one launch per
  invocation and no automatic retry). That drift log is sealed, so the link to 206's items is this entry:
  - **206 item 58** (partial findings dropped, "found nothing") is closed by DRIFT-052 "Partial findings".
  - **206 item 59** (the retry message says "NOT spent" while the spend record says spent) is closed by DRIFT-052
    item 3 and FR-010.
  - **206 item 60** (the automatic retry blocked by the first attempt's pause) is closed by the one-launch design
    (`scripts/specrew-review.ps1:1375-1377`).
  - **206 item 61** (campaign findings demoted for a missing "Failure scenario:" clause) is B5F-017's cause, fixed by
    `d3ab3f21c`. B5F-017 now names it.

  All four fixes predate 206's sightings, which ran main's engine.
- **Headings matched to their bodies** in `docs/beta5-findings.md`:
  - B5F-039 now reads fixed (`77bd4a2e`, `b69cc5ca`) and names 206's item 8.
  - B5F-042 now reads fixed (DRIFT-056, and DRIFT-057's case-folding defect). It stays open only for the maintainer's
    iteration 002 wording item: the changed-real-home refusal should say the change may have come from another
    session. No iteration 002 task carries that item, and the runner does not say it yet.
- **Not done: T015 and T017 checked in tasks.md through the task writer.** `Set-TaskStatus ... -Status done` does not
  change `tasks.md`. On tasks already done, it re-stamped `completed_at` with the time of the call (2026-11-17 16:39 UTC
  became 2026-11-18 02:14 UTC) and moved state.md's "Last Completed Task". The crew restored both files from HEAD
  before any commit. In iteration 002, no done task is checked in tasks.md (T015 to T024 are all `- [ ]`), and
  `tasks-progress.yml` is the record of status. The question of how to check them went back to the reviewer session.
  **Ruling** (the reviewer session's, routine): leave `tasks.md` as it is; `tasks-progress.yml` is the record of task
  status in iteration 002, and no boxes are checked by hand. If a later gate asks for checked boxes, its exact message
  goes to the reviewer session then. The re-stamp is filed as B5F-091 (candidate, not planned), with a line in the
  hand-back note.
- **Class closure**: NONE — records only; the open questions are listed above.

### DRIFT-037 — T025 measured: the Stop hook is about 1.1 s faster per turn; the prompt hook is unchanged

- **Method** (iteration 001's DRIFT-073, unchanged): two scratch worktrees, `c108f00e5` (before T025) and `07ee3efed`
  (the T025 tip), neither with a pin record, so each runs its own `.specify` dispatcher. Each turn appends a typed prompt
  to a copy of the same real 53 MB transcript, then runs the prompt hook and the Stop hook through that copy's own
  `.claude/specrew-hook-launch.ps1` with the same payload. Engines alternate turn by turn: one first turn each, then ten
  steady turns each. Run from 04:24:16 to 04:30:07 local on 2026-11-18, on the reviewer session's go after its load check
  (04:22 to 04:23).
- **Results** (median / worst / best):

  | Turn | Hook | Before (`c108f00e5`) | After (`07ee3efed`) |
  | --- | --- | --- | --- |
  | steady, n=10 | Stop | 9.82 / 10.59 / 9.52 s | 8.69 / 8.78 / 8.59 s |
  | steady, n=10 | prompt | 4.01 / 4.06 / 3.98 s | 3.97 / 4.05 / 3.91 s |
  | first, n=1 | Stop | 13.42 s | 10.87 s |
  | first, n=1 | prompt | 8.71 s | 7.71 s |

  - The Stop hook's median is 1.13 s lower (11.5%), its worst 1.8 s lower, and its spread narrows from 1.07 s to 0.19 s.
  - The prompt hook is unchanged, as expected: T025 hands the snapshot and the tail only to the Stop providers.
  - Every exit was 0, and every Stop turn returned an empty output on both engines, so the behaviour is the same.
  - The first-turn numbers are single runs and indicative only.
- **Load** (the reviewer session's conditions): total CPU was sampled before each turn (24 logical processors): 13% at
  the start, 3% at the end, 0 to 9% between. No sweep, lane or installer appeared. A VS Code updater was present and near
  idle. Outliers: none. The before engine's slowest Stop turn (10.59 s) was 0.77 s over its median and is kept in the
  numbers. Home hook files: the crew's 12-file hash was identical before and after. Both worktrees and the temp folder
  were removed by their exact paths.
- **Against DRIFT-073's estimate** (about 14 s to about 5 s with all three proposed changes): T025 built two of the
  three, one git snapshot per hook run (23 to 12 git processes) and one transcript tail read per hook run, and they
  give about 1.1 s. The third is named in T025's Work ("the stores load once", `tasks.md:834`) but not in its
  Acceptance line (`:841`), and it is not built. By DRIFT-073's breakdown, each provider is its own `pwsh` process, and
  script loading before each provider's work took 0.75, 1.07 and 1.75 s, so most of the remaining Stop time is there.
  The reviewer session declined to rule that part away: dropping a named part of a task's Work is the maintainer's
  decision. The crew is answering the reviewer session's scope questions (what the line meant, a cheap form inside the
  current process layout, the one-process form, a recommendation), and T025 is not done until that is decided.
- **Class closure**: NONE — a measurement; T025's third change, its launcher half (T006) and its own sweep are still to
  come.

### DRIFT-038 — T006 left a thrown refusal in the generated Claude hook command; no test named it; fixed on T025's line

- **Found** (2026-11-18, while preparing T025's launcher half, the plain-text launcher refusals of iteration 001's
  DRIFT-046): T006 (`e85dff7fc`) made the generated project launcher's refusals plain text. The deployer, however,
  also writes the guarded-project-encoded hook command into Claude's `.claude/settings.local.json`
  (`deploy-refocus-hooks.ps1:407`, in all three copies). That command still threw
  `"Specrew hook launcher not found at '<path>'."` when the project launcher was missing. It runs through
  `pwsh -EncodedCommand`, so the host got CLIXML with ANSI color codes, one of the forms DRIFT-018 names and T006's
  acceptance covers ("a hook refusal is written as plain text"). No test named that line, and a redeploy would have
  kept it. Measured on today's command: stderr `#< CLIXML ... _x001B_[31;1mException: ...`, exit 1.
- **Ruling** (the reviewer session's, routine, inside the plan): T025's Work carries T006's launcher half and T025
  owns the deployer, so the fix closes T006's own acceptance and adds no scope. The conditions: RED first, a pinned
  launcher-present case, all three copies with the hash record, the class-guard lanes in the batch, the command-length
  limit checked, the hosts covered or named.
- **RED** `43dffe38f` (`tests/unit/hook-command-plain-refusal.tests.ps1`, red 3 of 12, one per copy). It builds the
  command from each copy's own functions by parsing them, and never runs the deployer. It is pinned on three points:
  - With the launcher present, the command runs it with `-Event` and no other arguments, passes its output through,
    and keeps today's exit (1 for a launcher exiting 3, 0 for 0).
  - With no project root, it does nothing and exits 0.
  - Every event's command stays within half of cmd.exe's 8,191 characters.
- **Fix** `4d750cfc2`: plain text on stderr with exit 1, in the sentence style of the launcher's other refusals, in
  all three copies, with the `.specify` hash record. The test is 12 of 12. Command length: Stop 996 to 1,588 characters,
  UserPromptSubmit 1,620 (the commit message's "about 1,560" was an estimate), within the 4,095 the length test
  allows.
- **Hosts**: only Claude's hosts use the guarded-project-encoded command.
  - Codex, Copilot and Cursor run the per-machine launcher with `-File`. A missing launcher there gets pwsh's own
    `-File` error, not a Specrew throw. Not covered here.
  - Antigravity's `launcher-encoded` command (`& '<launcher>' ...`) is a separate line of the same class and is not
    covered here. Candidate for the hand-back note if the maintainer does not place it.
- **A stray command, recorded**: while staging the fix, the crew's command line also ran
  `. ./scripts/internal/deploy-refocus-hooks.ps1 -?`, which was not intended. It deployed nothing: the crew's 12-file home
  hash was identical before and after, `.claude/settings.local.json` and the project launcher were unchanged since
  2026-11-13, and the only recent home writes were the Codex app's own log and model-cache files, before the call.
- **Not live**: the maintainer's "launcher: wait" (2026-11-16 03:13) stands. No deployer run on the real project; the
  maintainer is asked in session when the build is ready, with a scratch dry run's file list, the
  `settings.local.json` diff and the home hash before and after.
- **Class closure**: the new suite, in lane `f203-i001-suites`, holds the generated command to plain-text refusals.

### DRIFT-039 — The scratch dry run of the Claude hook deploy for T025's launcher half (evidence for the maintainer's question)

- **What ran** (the reviewer session's ruling, 05:13:42 to 05:13:47 local on 2026-11-18): the deployer ran in a temp
  worktree of `fc286aeca` holding copies of the project's ignored state (`start-context.json`, `last-start-prompt.md`,
  and the pin record and its bindings). It was the tip's own deployer, run with `-HostKind claude`, with the home
  redirected by both `-UserHomeOverride` and `SPECREW_USER_HOME_OVERRIDE`. Nothing ran on the real project, whose
  `.claude/settings.local.json` and `.claude/specrew-hook-launch.ps1` are still dated 2026-11-13 00:52:32. The
  deployer reads no pin at deploy time: its live-engine text is only written into the launchers it generates.
- **What it wrote**: exit 0, "claude hooks deployed ... (SessionStart + UserPromptSubmit + Stop + PostToolUse;
  PreToolUse dormant)". Exactly two files changed, both in the project's `.claude` folder:
  - `.claude/settings.local.json`: the four hook commands. Each is the same encoded command with the plain-text
    missing-launcher refusal (DRIFT-038).
  - `.claude/specrew-hook-launch.ps1`: the three pin refusals and the dispatcher refusal become plain text on
    stderr with exit 1 (T006, `e85dff7fc`). The baked `$HostBinding` gains one origin rule: a cross-session
    message counts as host-injected. The new baked binding is byte-identical to the pin's own Claude binding
    (`.specrew/runtime/live-engine-bindings.json`). The launcher uses the pin's binding whenever a pin record exists,
    so on this pinned project the baked change has no effect.

  Nothing was written to the redirected home, and the crew's 12-file hash of the real home was identical before and
  after. The diffs are kept in the crew's scratchpad (`t025-dryrun-settings.diff`, `t025-dryrun-launcher.diff`). The
  temp copy was removed by its exact path.
- **For the maintainer**: the deploy writes only the project's two `.claude` files and nothing in the home folder.
  The maintainer's "launcher: wait" (2026-11-16 03:13) stands until they answer. The question is asked in session,
  separately from T025's push.
- **Class closure**: NONE — evidence for a decision.

### DRIFT-040 — The T025 sweep of `77d9b511d` was red on the home-isolation guard: the new suite did not say it writes no home

- **The sweep** (05:16 to 06:30 local on 2026-11-18, Throttle 3, 1,500 s per suite; git sampled every 2 minutes,
  37 samples, all ok): 282 suites, 1 failed, 2 known red (B5F-036). Nine lanes exit 0, and `f203-i001-t008-suites`
  exit 1 on the same suite. Home hook files: 0 changed before or during, 0 written to the redirected home, and the
  crew's 12-file hash identical. Nothing pushed.
- **The one cause**: `tests/unit/test-home-isolation.Tests.ps1` holds every test file that names a hook-writing entry
  point to a private home, or to a `# specrew-test-home: not-a-writer - <why>` line. The new
  `hook-command-plain-refusal.tests.ps1` (DRIFT-038) names the deployer, because it parses its three copies, and had
  neither. It never runs the deployer; it runs only the hook command it builds, against a stub launcher in a temp
  folder.
- **Why the batch missed it**: the commit's batch on `0eaf94b41` ran the class-guard lanes, `f203-i001-suites`,
  `f203-i001-carried` and seven single suites, but not `f203-i001-t008-suites`, where the home-isolation guard lives.
  DRIFT-035's standing practice names only the class-guard lanes.
- **Fix** `cbc50e869`: the not-a-writer line, saying why. There is no separate RED commit, because the guard was red
  on the swept tip, as recorded here. Alone: `test-home-isolation` exit 0, `hook-command-plain-refusal` 12 of 12,
  `every-suite-is-named-by-a-lane` exit 0.
- **Proposed practice** (for the reviewer session): a commit that adds a test file runs the class-guard lanes and
  `test-home-isolation.Tests.ps1` in its own batch, the home-isolation guard being the other repository-wide check a
  new test file can fail.
- **Ruled** (the reviewer session, routine, 06:34 local): a commit that adds or renames a test file runs, in its own
  batch, every guard that judges test files by their existence, name, location, header or content. The inventory
  (the crew's search of `tests/`, `tools/` and the workflows on `9f1605749`, for checks that walk the whole `tests`
  tree):
  1. `tests/unit/every-suite-is-named-by-a-lane.tests.ps1`: every test file is named by a lane. In lane
     `f199-class-guards-a` (with `-b` beside it).
  2. `tests/unit/test-home-isolation.Tests.ps1`: a test that names a hook-writing entry point has a private home, or
     a not-a-writer line saying why. In lane `f203-i001-t008-suites`.
  3. `tests/integration/host-coupling-firewall.tests.ps1`: no host-name enumeration outside `hosts/`. It scans every
     `.ps1` under the repository, `tests/` included. No lane; it runs in CI.
  4. Specrew CI's Lint, PSScriptAnalyzer with the PSGallery settings, errors only: every `.ps1`, `tests/` included.
     Only in CI.

  The other candidates scan only `scripts/`, `extensions/` or fixtures they build, and do not judge test files:
  `no-internal-ids-in-emitted-strings`, `no-automatic-variable-collisions`, `path-identity`, `twin-copy-parity`,
  `regression-harness-isolation`, `full-sweep-direct-exit`, `authority-control-consumer-guard` and
  `forge-neutralization-sweep`. On `9f1605749`, against the seven test files added in iteration 002
  (`hook-command-plain-refusal`, `hook-run-git-snapshot`, `hook-git-snapshot-reader`, `hook-transcript-tail`,
  `records-only-source-repo-narrowed`, `review-end-one-approval`, `plan-crossing-pending`), each was run alone:
  - guards 1 to 3 exit 0;
  - PSScriptAnalyzer: 0 errors, and one warning each in `hook-run-git-snapshot` and `plan-crossing-pending`
    (warnings do not block).

  Nothing to fix. A candidate for the hand-back note: one "new test file" lane that runs all four.
- **Next**: a full sweep of the new tip, then the gated push of that exact revision.
- **Class closure**: the existing guard caught it before any push; the batch gap is the proposed practice above.

### DRIFT-041 — T025's scope decided by the maintainer: build the navigator reorder; "the stores load once" is met; one process deferred

- **Decision** (the maintainer, typed in the reviewer session at 11:36 local on 2026-11-18, relayed by the reviewer
  session under the wider delegation): "203 T025: build the navigator reorder; stores load once is met; defer one
  process". It answers the reviewer session's scope question, which DRIFT-037's correction raised: T025's Work named
  "the stores load once", its Acceptance did not, and dropping a named part of a task is the maintainer's.
- **"The stores load once" is met per provider process.** The crew measured it on 2026-11-18 on an instrumented
  scratch copy of `1696482a3`. Each provider loads its stores once; the only repeats are five files loaded twice inside
  one process (`ProjectMetadataAccessor` in conformance; `path-identity`, `process-tree`, `hook-health-receipt` and
  `host-support-tier` in the navigator), together under about 0.1 s. Loading inside a process is cheap:
  `shared-governance.ps1` (506 KB) 72 ms, the HumanAuthorityStore chain 216 ms. DRIFT-073's "script loading 0.75,
  1.07 and 1.75 s" turned out to be mostly pwsh start-up, the navigator's whole co-review stack (1.1 s) and first-call
  compilation.
- **The navigator reorder** (built in T025, RED first): on a Stop, the navigator's scope check took 1.2 to 1.3 s, and
  nearly all of it is `Test-ReviewCampaignCoverageDeltaHasImplementation`: 0.8 to 1.0 s and eight git calls
  (merge-base with the trunk, a diff, a whole-tree status, check-ignore). It ran before the 25 ms read of whether a stop
  is open. The reviewer session's routine conditions:
  - authority, stage and identity keep today's order;
  - only the coverage check moves after the open-stop read;
  - an open stop still gets the scope check, and the scope check still decides;
  - an unreadable store keeps today's order and note;
  - every test that pins a changed reason is listed, with the reasons before and after.

  About 0.5 SP, taken from the stated buffer as an overrun on record (as DRIFT-022); T025's row stays 5.0 SP.
- **One process deferred** to the follow-up feature: B5F-092 (`docs/beta5-findings.md`) carries the numbers, the
  size and what could break, and the plan's "Moved out" list names it.
- **Records amended**: T025's Work, Acceptance and Owns in `tasks.md`, and its row and the "Moved out" list in
  `plan.md`, each quoting the decision.
- **Class closure**: NONE — a scope decision; the reorder lands as its own RED and fix, then its own measurement,
  sweep and push.

### DRIFT-042 — T025's navigator reorder built and measured: the Stop hook about 0.9 s faster, a quiet Stop 12 git calls to 4

- **Built** (DRIFT-041's decision; the reviewer session's routine conditions, accepted at 11:47 local on 2026-11-18):
  RED `ae1ca8e74`, red 3 of 7 in `continuous-co-review-navigator.Tests.ps1`, no new test file. Fix `2de23bb06`:
  `Get-ReviewCampaignNavigatorScopeApplicability -DeferImplementationCheck` leaves only the coverage check to the
  Stop navigator, which runs it once a stop is found open (where it decides as before) and on an unreadable store
  (today's order kept). The function's default is unchanged.
- **The open-stop decision is byte-identical**: captured on the same fixture before (on `d3e89633d`) and after,
  1,158 identical bytes; the suite pins the block as a literal.
- **Reasons that change** (both stay quiet, with no block):
  1. No stop open, at before-implement or implement, over a records-only delta:
     `campaign-not-applicable:no-implementation-yet (<reason>)` becomes `no-open-stop`.
  2. A stage after implement where the scope applies (for example review-signoff), over a records-only delta, stop
     open or not: the same old reason becomes `not-implement-stage`, because the stage check now comes before the
     coverage check.

  Every other reason is unchanged. The only test that pinned a changed reason is the navigator suite's "an empty
  stage (fully-resolved records-only delta) is quiet" case. Its expectations are amended in the RED commit, from
  `-Match 'no-implementation-yet'` to `no-open-stop` (before-implement) and `not-implement-stage` (review-signoff).
- **Tests alone**:
  - `continuous-co-review-navigator` 41 of 41;
  - `campaign-activation-implementation-premise` 5;
  - `review-navigator-stops` 11;
  - `campaign-stop-authority` 22;
  - `review-advisory-session-scope` green.

  Batch: lane `f203-i001-t008-suites` on `2de23bb06` exit 0 in 450 s, in a temp worktree with the home redirected.
  The crew's 12-file hash was unchanged, and nothing was written to the redirected home.
- **Measured** (DRIFT-073's method, both engines now, alternating, 11:58:50 to 12:04:12 local; `608b21ba6` before and
  `2de23bb06` after; one warm-up turn each, not counted):

  | Hook, n=10 | Before (`608b21ba6`) median / worst / best | After (`2de23bb06`) median / worst / best |
  | --- | --- | --- |
  | Stop | 8.87 / 8.95 / 8.66 s | 7.97 / 8.15 / 7.81 s |
  | prompt | 3.98 / 4.05 / 3.93 s | 4.10 / 4.13 / 4.04 s |

  - The Stop median is 0.90 s (10.1%) lower. The before spread was 0.29 s, under the reviewer session's 1.5 s mark.
  - The prompt hook does not run the navigator. Its 0.11 s difference is in the other direction and is not
    explained by this change.
  - A quiet Stop made 12 git calls before and 4 after. The coverage check's eight calls are gone: rev-parse three
    times, symbolic-ref, merge-base, diff, status and check-ignore. Left are the dispatcher's snapshot (three) and
    the handover's log.
  - Every exit was 0, and every Stop output was empty on both engines.
- **Load** (the reviewer session's conditions): the first start was refused at 11:57:05 (46% on one sample taken
  during setup). The start check was then made an average of eight samples after setup: 12.2% (18, 3, 21, 29, 14, 6,
  1, 6). The samples before each turn were 2 to 27%, and the end 6%. No sweep, lane or installer appeared, and nothing
  was removed as an outlier.
- **Not comparable with DRIFT-037's 8.69 s**: that was measured at night under 0 to 13% load. This run is daytime, with
  the maintainer at the machine and the 206 crew active. Only the before and after of this run are compared.
- **Live only after a pin advance**: the pin (`da78b600`) still runs the old navigator. The pin advance is the
  maintainer's.
- **Class closure**: T025's Acceptance is met on the crew's say: the Stop median fell again. The navigator suite's
  T025 context holds the reorder. The full sweep and the push follow.

### DRIFT-043 — T025 done; the deployer question carried to the review-signoff packet

- **The last T025 sweep and push**: the full sweep of `638551594` (12:06 to 13:15 local on 2026-11-18, Throttle 3,
  1,500 s per suite; git sampled every 2 minutes, 35 samples, all ok): 282 suites, 0 failed, 2 known red (B5F-036),
  all 10 lanes exit 0. Home hook files: 0 changed before or during, 0 written to the redirected home, and the crew's
  12-file hash identical. markdownlint and `validate-governance -ChangedOnly` passed, and `638551594` was pushed as
  swept at 13:16:15 (`608b21ba6..638551594`). CI was green on every job:
  - Specrew CI `44293149770`: Lint, Self-leak firewall, Deterministic gate and Contract lane;
  - Cross-Platform Validation `44293149642`: all eight jobs;
  - Test `44293149835`.
- **T025 done** (the reviewer session's ruling: the deployer question does not block "done", because T025's Work
  says the crew asks the maintainer before the deployer runs, and the maintainer's "launcher: wait" is their answer
  until they give another). It was set done once through the task writer (B5F-091 in mind). T025 had never been set
  in progress, so the writer stamped both `started_at` and `completed_at` with the call's time (2026-11-18 11:46:51
  UTC). The work began with the RED `634785049` at 00:17 local on 2026-11-18. The file is left as the writer wrote it.
- **Carried to the review-signoff packet (open item)**: whether to redeploy this project's Claude hooks.
  - The maintainer's "launcher: wait" (2026-11-16 03:13) stands until they answer.
  - The dry run (DRIFT-039) showed the deploy writes only `.claude/settings.local.json` and
    `.claude/specrew-hook-launch.ps1`, and nothing in the home folder.
  - Until then the plain-text refusals (T006's launcher half, `4d750cfc2` and `e85dff7fc`) are in the branch, not in
    the live launcher.
  - The navigator reorder (`2de23bb06`) reaches the live hooks only at a pin advance (DRIFT-042), which is also the
    maintainer's.
- **Class closure**: NONE — a task closure and an open item.

### DRIFT-044 — T030 part one: main (206 and its lane guard fix) merged in; three cross-feature findings; T031 added and built

- **The merge** (the reviewer session's word, 13:48 local on 2026-11-18, "206 is on main"; part one is local only):
  - The first attempt merged `d5f4af878` and stopped on a rule disagreement. Main's
    `every-suite-is-named-by-a-lane` pinned 206's review layout: the plan names exactly 206's six lanes, and the
    parked file equals `d3e33550`'s plan byte for byte. That bound every branch taking main in.
  - The reviewer session confirmed it as a defect in 206's guard. The maintainer decided "main guard fix: 206 crew,
    small PR off main" (20:13 local, relayed), and it landed as `e6732b278`.
  - The staged merge was aborted and redone once on `e6732b278`, reusing the six resolved blobs byte for byte (the
    conflicted files are identical at both heads). It is merge commit `2f0032da8`, whose message lists each
    resolution.
  - The hash record was regenerated from the merged blobs, with all 174 entries checked. The plan files follow the
    ruled layout: active = 203's ten lanes, unchanged; parked = 203's parked file plus `iteration-003-governance-202`
    and 206's six lanes, with no lane id in both files.
  - One slip, corrected before any commit: my first union of `lifecycle-events.jsonl` dropped events. ConvertFrom-Json
    had already turned `recorded_at` into a date, and the date parse failed. The file was restored from the merge
    stages and redone reading `recorded_at` as text: 35 events.
- **The reading** (the reviewer session's condition): three functions were changed by both sides, in disjoint regions:
  `Add-SpecrewBoundaryAuthorization`, `Test-IterationGovernance` and `Invoke-SpecrewBoundaryStateSync`. 206's
  `Get-SpecrewRecordApprovalState` and 203's `Get-SpecrewPlanCrossingState` follow one rule, and
  `finding-e2ef0515b3bc7a8f` is fixed on main (`d1e428b98`).
- **Finding 1, a 206 test that 203's engine refuses**: `closeout-dashboard-redraw` (206 T035) recorded a captured
  closeout verdict with no cited turn, which FR-022 refuses. It was adapted as T004 adapted its own callers, in
  `34366dba0` (2 of 2). This is the reviewer session's ruling: it cannot be made on main.
- **Finding 3, main's tests under 203's home guard**: `test-home-isolation` flagged seven files from main. Each was read
  for what it runs: none deploys hooks, and the three that run `specrew-start.ps1 -NoLaunch` point
  `SPECREW_USER_PROFILE_PATH` at a temp file first. One not-a-writer line each, in `da6701012`; the guard passes 5 of 5.
- **Finding 2, the latest boundary sync is another feature's** (B5F-093): after the merge the decisions ledger ended
  with 206's feature-closeout, and four readers took it as 203's state. `project-path-resolution-regression`, now in
  per-push CI, refused a fresh clone as stale.
  - The facts: re-anchor rewrites only per-machine files, and no governed action writes a 203 sync before
    review-signoff.
  - **The maintainer added T031** ("203 add task: feature-aware boundary sync reader, about 1 SP", typed in the
    reviewer session at 20:08 local on 2026-11-18, relayed), inside T030's merge work.
  - RED `7a3a803e5` (red 10 of 12), fix `b4450c497` (12 of 12); the four test-file guards pass on the new suite.
  - **The expected-next check changed:** the boundary sync's expected-next check now reads the feature's own last sync,
    so a feature's first sync after another feature's closeout expects the first boundary (specify), and a first
    recorded sync elsewhere writes a warning entry instead of passing silently. This is pinned in the suite.
- **B5F-036's two suites** on the merged tree, alone: `validator-hardening-iteration2` green (206 fixed it) in 889 s,
  near the 900 s limit that run used; it leaves the sweep's known-red list and runs under the sweep's 1,500 s suite
  limit. `project-path-resolution-regression` no longer loops (206's fix) and is green once T031 is in.
- **Capacity**:
  - T031 is a new row at 1.0 SP: task rows 21.0 of 20, over capacity by the maintainer's scope addition.
  - **Correction to DRIFT-041**: its "about 0.5 SP, taken from the stated buffer" was wrong. The buffer stood at
    about 0.3 SP after DRIFT-022, DRIFT-023, DRIFT-025 and DRIFT-026, so T025's navigator reorder overran it by about
    0.2 SP. The buffer is spent.
- **Records**: T031 in `tasks.md` and the plan (traced to B5F-093 and proposal 166 FR-008; the maintainer prioritised
  166 at 20:14). B5F-093 is in `docs/beta5-findings.md`. The hand-back note gains two lines: main's tests before 203
  merges need the cite and the marker, and the two home-safety rules should become one (proposal 166).
- **Next**: part one's batch in a temp worktree. Part two (205 on main, the full sweep, the push) waits for the
  reviewer session's word.
- **Class closure**: findings 1 and 3 by their own suites, now green; finding 2 by T031's suite.

### DRIFT-045 — T030 part two: main with 205 merged in; the reviewer catalog's codex reference kept as 203's; the known-red list emptied

- **The merge** (the reviewer session's word at 00:40 local on 2026-11-19: "205 is on main", `a78ac54cf`, under the
  maintainer's merge go of 00:06): merge commit `93b36d034` (parents `3531a5515`, `a78ac54cf`). The home hook files were
  hashed first. Six conflicts, each resolution listed in the merge message:
  - `.squad/active-features.yml` and `.specrew/closed-iterations.yml`: both features' entries.
  - `.squad/events/lifecycle-events.jsonl`: two blocks, each the deduplicated union in `recorded_at` order. 206's
    event of 15 Nov 16:47 was on both sides, because 205 had merged 206 too.
  - The parked-lanes file: 203's 14 lanes plus 205's two, none also active.
  - One hash-record entry (`design-workshop.md`) recomputed from the merged blob, and all 174 entries checked.
  - `.specrew/reviewer-hosts.json` (below).
- **The reviewer catalog** (a stop, then the reviewer session's ruling, option 1): both sides changed only codex's
  `authorization_ref`:
  - base: `workshop-202-beta4-1-ux-stabilization`;
  - 203's workshop (`fe1b9ac0c`): `9cf4941286e3612614fee43468e0ec6d4f5c551ca184e07ee52b4bab3b7c16e8`, which 203's
    records cite;
  - 205's workshop (`7a4e6d7ad`): `workshop-205-workshop-lens-order`.

  Everything the engine acts on (model, adapter, allowed, rank, fallback) is identical on both sides, and
  `Test-ContinuousCoReviewReviewerAuthorization` accepts any non-empty reference without resolving it. So the campaign
  behaves the same either way: the difference is provenance. 203's value is kept, because 203 uses the catalog next and
  205 is closed. For proposal 166: a per-project catalog that each feature's workshop rewrites (the last merge wins),
  and a gate that never resolves the reference. The second is a hand-back candidate, not fixed here.
- **On the merged tip**: every-suite-is-named-by-a-lane, test-home-isolation and host-coupling-firewall exit 0.
  test-home-isolation flags none of 205's tests, so there was no marker commit. PSScriptAnalyzer found 0 errors in the
  nine changed scripts, and T031's suite passed 12 of 12.
- **The known-red list emptied** (the reviewer session's ruling, before the sweep): both B5F-036 entries were removed
  from `tools/maintenance/sweep/known-red.txt`, so the sweep runs both suites under its own 1,500 s limit and is the
  evidence that they are green on the merged tree. B5F-036 is closed by 206's fixes, which arrived through the merge.
  Alone on the part-one tree, `validator-hardening-iteration2` took 835 to 889 s. Its time under the sweep's load is
  reported, and above 1,200 s it goes to the reviewer session before the push.
- **Class closure**: NONE — a merge record; the full sweep, the push and CI follow and are recorded when they conclude.

### DRIFT-046 — The sweep of `876874a72` was red on three suites from two cross-feature causes; both fixed test-only

- **The sweep** (01:09 to 02:37 local on 2026-11-19, Throttle 3, 1,500 s per suite; git sampled every 2 minutes, 44
  samples, all ok): 338 suites, 3 failed, 0 known red. Nine lanes exit 0; `f203-i001-carried` exit 1, on one of the
  three suites. Home hook files: 0 changed before or during, 0 written to the redirected home, and the crew's 12-file
  hash identical. Nothing was pushed.
- **B5F-036, off the known-red list**: `project-path-resolution-regression` green in 134 s, and
  `validator-hardening-iteration2` green in 951 s under load, under the reviewer session's 1,200 s mark. The empty
  known-red list held.
- **Cause 1, 205's workshop fixtures under 203's cited-turn rule** (203 T013, B5F-066):
  - `workshop-agenda-grouping` (205 T031) wrote its product-domain receipt with no typed turn, so the three
    real-catalog renders were refused at `confirm-workshop-agenda.ps1:145` ("Product-domain has no typed human reply
    receipt").
  - `workshop-agenda-confirmation`'s FR-013 case (205) appended hand-written lens receipts with no turn and a
    placeholder `response_hash`, so the lens writer refused them.
  - The receipt rule itself is from beta3 and on both sides. What refused is 203's sender check: a receipt is used only
    when its typed turn is found, and its text says what the turn said.
  - Fixed in `6e462b6ec`: the fixtures write a typed turn with 203's helper (`tests/support/cited-typed-turn.ps1`), and
    the FR-013 receipts carry the reply's own hash.
  - **The product check** (the reviewer session's condition): 205's product changes are the grouped agenda's
    presentation, `index.yml` as the one lens order, and read-only stack freshness lines. None writes a workshop
    answer, a skipped reason or an agenda decision. The writers 205's paths use require typed receipts:
    `confirm-workshop-agenda.ps1:143-147` (product-domain) and `:253-267` (the agenda's receipt, bound to its digest),
    and `confirm-workshop-lens.ps1:208-224`, which 205 did not change. So it is a fixture, not a product disagreement.
- **Cause 2, a 203 test broken by 206's validator change**:
  - `closeout-records-on-approval` lifted `Test-SessionStateBoundaryCanonical` by text. 206 made that rule call its
    new `Add-ValidatorStopMessage`, which reads `$script:ValidatorStopMessages`, so case 7 failed ("The term
    'Add-ValidatorStopMessage' is not recognized").
  - Fixed in `9a6e7f092`: the suite lifts by dependency (the rule, every validator function it calls, through the
    AST, and the top-level assignments of the script variables they use), so the next helper is lifted the same way.
  - **On main** (`a78ac54cf`, a temp worktree, the home redirected), the unmodified suite is red the same way. There
    it is named only by the parked lane `f202-i003-suites`: no active lane, no CI step and no release list runs it, so
    the parked lane hid the red. It goes to the hand-back note and is not fixed on main.
- **Reruns on `9a6e7f092`** (a temp worktree, the home redirected): `f203-i001-carried` exit 0 (208 s), and the three
  suites green alone. No test file was added, so the inventory guards are not owed.
- **Class closure**: cause 1 and cause 2 by their own suites, now green; the parked-lane blind spot is a hand-back
  candidate.

### DRIFT-047 — The sweep of `f30f5ea3d`: one wall-clock budget red, pushed on the reviewer session's ruling; the reviewer order kept (the maintainer); desktop candidates H to K passed on

- **The sweep** (02:41 to 04:20 local on 2026-11-19, Throttle 3, 1,500 s per suite; git sampled every 2 minutes, 49
  samples, all ok):
  - 338 suites, 1 failed, 0 known red, 0 spanned standby.
  - All ten lanes exit 0: `f203-i001-suites` 555 s, the t008 lane 597 s, `f203-i001-carried` 208 s.
  - Home hook files: 0 changed before or during, 0 written to the redirected home, and the crew's 12-file hash
    identical.
  - The three suites DRIFT-046 fixed are green. B5F-036's two suites are green: `project-path-resolution-regression`
    143 s, `validator-hardening-iteration2` 976 s, under the 1,200 s mark.
- **The one red**: `tests/integration/feature-018-render-budget.ps1`, a wall-clock budget of 1,500 ms for one dashboard
  snapshot and render.
  - It took 2,113 ms in the sweep, and 1,894 ms (red) then 1,292 ms (green) alone on the same revision.
  - It was green in the sweep of `876874a72` with the same renderer. `f30f5ea3d` differs from that revision only by
    two test-only fixes and records, and the renderer's only change since 203's last push is 206's `4c543c1a3`, already
    in `876874a72`.
  - It is 206's bug-list item 11 ("sits on its 1.5 s budget"), carried in 206's seed for the next bug bash.
- **Ruling** (the reviewer session's, routine, options (a) with (d)): `f30f5ea3d` is pushed as swept, with no
  re-sweep. If CI fails only on this suite, that is a timing case under the maintainer's standing rerun exception: one
  rerun of the failed job, recorded. Anything else red stops the push. The absolute budget inside a per-push CI step is
  a hand-back line.
- **The reviewer order** (the maintainer, typed in the reviewer session at 02:48 local on 2026-11-19, relayed): "203
  reviewer order: A".
  - The granted order is kept: codex, copilot, claude, 4 rounds. There is no re-grant and no lifecycle step back.
  - It was decided on the crew's facts: the order is in the before-implement grant; both hosts launch on this machine;
    a failed launch spends nothing; a clean round ends the review.
  - Codex's own lines in `adedce10e` have two other reads: the crew's review and correction, and the reviewer
    session's own read.
  - The campaign starts after this push is green on CI and T023 (ii) is done, on the reviewer session's word. If
    Codex's round 1 is clean, the crew tells the reviewer session before anything moves toward sign-off.
- **Desktop candidates** (the maintainer, typed in the reviewer session at 02:48, "Desktop H, I and J: pass them", and
  at 03:10, "Desktop K: pass it", relayed): defects met on a released 0.40.0-beta41 install. They are recorded in the
  hand-back note's new section "Seen on a released install, 0.40.0-beta41", each with whether the merged tree still has
  it. None is fixed in 203.
- **Class closure**: NONE — a sweep record, two maintainer decisions and hand-back candidates; the push and CI follow.

### DRIFT-048 — CI after the merge push: a Linux-only red in 203's own review-link reader (FR-046 rework), found by a suite that reached 203's CI through main

- **The push** `9cd5a134e..16756e2fd` (04:18:57 local on 2026-11-19): Cross-Platform and Test green on every job.
  Specrew CI's Deterministic gate (ubuntu, job 135292628066) failed `agent-led-workshop-replay.tests.ps1` (one failure,
  `:223`), and the Contract lane was skipped after it. The render-budget ruling (DRIFT-047) did not apply.
- **A diagnostic rerun** of the gate (job 135299486082, the reviewer session's ruling; not a use of the standing rerun
  exception): red on the same case, so the failure is deterministic on Linux. No further rerun.
- **Facts:**
  - The suite was not in Specrew CI on 203 before. 205's `8d8700984` (named CI steps) added it on main, and it reached
    203 with the merge. Main's run on `a78ac54cf` passed it.
  - In WSL (pwsh 7.4.6 already installed; nothing installed; each tree copied into WSL's own `/tmp` by `git archive`,
    HOME in a WSL temp folder, nothing under the Windows profile read or written, the copies removed by exact path),
    the suite fails the same way on `16756e2fd` and on `9cd5a134e`, 203 before the merges. It passes on Windows (both
    full sweeps).
- **Cause:** the fixture's review link is `'file:///'` plus the spec's path with forward slashes. On Linux the path
  starts with `/`, so the URL has four slashes. 203's T011 reader (`Get-SpecrewReviewTargetLinks`, FR-046) resolved
  it with `[System.Uri]::new($url).LocalPath`, which on Linux .NET is a UNC host `tmp` (`\tmp\x\spec.md`). So a
  spec that exists was "review link to a missing file", and the complete packet was blocked.
  - It was the fourth consecutive block; the cap (3) released it with the generic subject "verdict marker"
    (`specrew-conformance-provider.ps1:1972`), which named the wrong requirement.
  - Main passes because main has no "every review link resolves" check: it is 203's.
  - It is a product defect, not a fixture: the engine itself writes that form on Linux and macOS at six sites.
- **Ruling** (the reviewer session's, routine): go, a failing test first and then the fix, in the one reader. Recorded
  as rework on 203's own requirement, found by CI before the review: about 0.5 SP, so the iteration's overrun over the
  spent buffer is about 0.7 (plan.md's Rework row).
  - `7823c0cfd`: the failing test, `review-link-file-url-local-path.tests.ps1`, with 22 red on Windows. It tests
    `ConvertTo-SpecrewFileUrlLocalPath` with `-Platform`, so every case runs on every OS: three, four and five
    slashes, `%20`, a literal `%`, `%25`, localhost (supported, RFC 8089), another host and an empty path (no local
    path), and the Windows forms equal to System.Uri's. It also covers the packet reader on a real temp file through
    the engine's own URL form, and the missing-file refusal unchanged. Named in lane `f203-i001-suites`.
  - `6fd9b6518`: the fix, with 25 green. Windows is unchanged; elsewhere a file URL is `/` plus its path with the
    leading slashes collapsed, then percent-decoded. The `.specify` mirror and its hash record are in the same commit.
    The inventory guards, the mirror record, crossing-presentation and PSScriptAnalyzer are clean.
- **Hand-back** (not fixed here): the cap's generic subject for a packet block; the six engine sites that build
  `'file:///'` plus a POSIX path; and the class itself, that a Windows sweep cannot see a Linux-only red and a suite can
  reach a feature's Linux CI first through a merge. Also added to the hand-back note: desktop candidate L ("Desktop L:
  pass it", 04:33 local, relayed).
- **Before the push** (the reviewer session's order, fail fast):
  1. In WSL: the new suite, `agent-led-workshop-replay`, the turn-end and packet suites, and whatever of the gate's
     remaining steps and the Contract lane runs there without network, secrets or a real home.
  2. On Windows: the reader's, turn-end, packet and conformance suites, then the full sweep of the pushed revision.
  3. The push, with CI on every job; the Deterministic gate and the Contract lane must both run green.
- **Class closure**: the review-link reader's local-path reading is pinned on every OS by
  `review-link-file-url-local-path`; the class of a Linux-only red that a Windows sweep cannot see is handed back.
- **The Linux checks in WSL** on `491d0f4c9` (the reviewer session's ruling to go on, routine):
  - The method: the tree went in by `git archive` through stdin, PATH held Linux paths only, HOME was a WSL temp
    folder, nothing was installed and nothing under the Windows profile was touched.
  - Phase A, 9 of 9 green: the new suite (24 passed, 1 skipped, the Windows-host case), `agent-led-workshop-replay`
    (32 PASS) and the turn-end and packet suites.
  - Phase B, 103 of 108 green: every gate step after the replay in workflow order, the bootstrap loop, the F-206
    census step, the Pester step and the Contract lane's two suites.
  - Four suites did not run on Linux locally, and CI is their evidence: `task-progress-tracking`, `version-checks`,
    `project-path-resolution-regression` and `brownfield-conflict-handling`. Each stops at the bootstrap's dependency
    check ("uv not installed", "Node.js not installed"), because WSL has neither and nothing was installed. The
    Contract lane's start suite skipped its main cases for want of `specify` and `squad`; its no-hang case passed.
  - One sighting: `tests/bootstrap/MarkerAtomicWrite.Tests.ps1`, "after the race the marker is a single VALID object
    (no persistent corruption)". It was red once, under the load of phase B's run: one suite at a time, after about
    100 suites, with Windows otherwise idle (0 to 12% CPU before the run). Alone it was 3 of 3 green (about 1,500 reader
    samples each, 0 exceptions). 203 has touched neither the suite nor its writer. It is not on the standing exception:
    if it goes red in CI, the push stops and is reported, with no rerun. Hand-back candidate.
  - Two limits of the check: WSL clears `/tmp` when the distro idles, so the first run's logs were lost and the checks
    keep their logs under `/var/tmp`; and WSL has Pester 6.0.0 where CI likely has 5.x, a known unknown of this check.
- **Standing practice from now** (the reviewer session's ruling): when a change touches path, URL, process-launch or
  line-ending handling, or after a merge of main that brings new per-push CI suites, the Linux subset runs in WSL
  before the push, by this method.
- **The sweep of `8bd3d15ee`** (about 05:52 to 07:38 local, Throttle 3, 1,500 s per suite; git sampled every 2
  minutes, 54 samples, all ok):
  - 338 suites, 2 failed, 0 known red, 0 spanned standby. All ten lanes exit 0, and the home hook files are unchanged.
  - Before the sweep, the Windows targeted suites on `491d0f4c9` were 15 of 15 green. `boundary-reader-conformance`
    was red only under the crew's batch helper, which runs a Pester file with `-File`; through Invoke-Pester, as the
    sweep runs it, it is 20 of 20.
  - `feature-018-render-budget`: 2,555 ms against 1,500. Covered by item 11's ruling (DRIFT-047).
  - `validator-hardening-iteration2` timed out at 1,500 s after 7 PASS lines and no FAIL. It had taken 951 s on
    `876874a72` and 976 s on `f30f5ea3d`, both in full sweeps.
  - Run alone on `8bd3d15ee` (07:40 to 08:05 local; temp worktree, home redirected, each output line timestamped):
    green in 1,491 s, with output steady throughout. Each approval-reuse case took about 315 s, each closed-iteration
    case about 96 s, the classifier cases about 1 s each and the two specrew-start cases 29 and 6 s. The case after the
    sweep's last PASS took 96 s like its neighbours, so the suite was slow, not stuck.
  - Ruling (the reviewer session's, routine, (b) then (a)): `8bd3d15ee` is pushed as swept with these records on top,
    and the limit stays at 1,500 s. A control run on `f30f5ea3d` follows, alone, under the same conditions, to tell
    the environment from these commits. One thing outside the code differs: WSL's virtual machine has been up since the
    Linux checks at about 04:45, and both fast runs were before that.
- **The validator suite's slowness, investigated** (the reviewer session's ruling, time-boxed to two full runs; all
  alone, in a temp worktree with the home redirected and each output line timestamped):
  - A control on `f30f5ea3d`, 1,124 s, with WSL's virtual machine up as it was for the 1,491 s run. The closed-iteration
    cases matched within a few seconds; the three approval-reuse cases took 192 to 204 s against 312 to 317 s.
  - The bisect: `f30f5ea3d` with `8bd3d15ee`'s `verification-plan.json`, 1,111 s, with approval-reuse at 189 to
    201 s. So the plan file is not the cause.
  - A repeat on `8bd3d15ee`, 1,194 s, with approval-reuse at 206 to 212 s. So these commits are not the cause either.
    The 1,491 s run, the first after a full sweep, was variation, and it fell on the approval-reuse cases only.
  - Recorded as candidate B5F-094, with the per-case table in `docs/beta5-findings.md`. There is no fix and no limit
    change: a limit change is the maintainer's. Until the maintainer rules on the limit or the cause is removed, a
    sweep's timeout on this one suite is read against its lone run.

### DRIFT-049 — CI on `a204dd3de`: the Linux fix holds, and the gate stops on a committed feature claim (B5F-095), a rule disagreement with the maintainer; T023 (ii) built

- **The push** `16756e2fd..a204dd3de` (08:07:51 local on 2026-11-19): Cross-Platform 44469926691 and Test
  44469926597 green on every job. In Specrew CI 44469926488, Lint, the self-leak firewall, the Publish suite and the
  Windows `.cmd`-shim suites are green. The Deterministic gate (ubuntu, job 135378834858) is red, and the Contract lane
  was skipped after it.
- **DRIFT-048's fix holds on Linux:** the gate passed `agent-led-workshop-replay` and the workshop steps, and reached
  the F-206 census step for the first time on 203; `feature-018-render-budget` was green there (3 s).
- **The red**: `project-path-resolution-regression`, "specrew start --no-launch (default path) exited with code 1".
  Start said 203 "is already claimed by" the maintainer's user on one machine, "Start declined; no active session lock
  was recorded".
  - The suite (206 T015 and T024) builds its fixture from the repository's non-ignored files and names the fixture's
    branch after the feature the copied identity file names, "as a collaborator receives it".
  - 203's tracked `.squad/active-features.yml` carries 203's claim, so on the CI runner's identity
    `Test-FeatureClaimConflict` finds a conflict.
  - Main passes because its identity file names 206, which has no claim. Locally the claimant is the same identity, so
    the sweep is green; in WSL the suite stopped earlier, at the missing uv and Node.
- **Stopped, with no rerun and no fix:** the crew judged it a disagreement between two rules, not a 203 code defect,
  and the reviewer session agreed. 206's suite asserts that a collaborator's fresh checkout starts; the claim rule
  declines a start on a feature claimed by someone else, with no override. The reviewer session put it to the
  maintainer, with a recommendation that 203 stop carrying its claim in the tree.
- **The crew's reads for that decision** (reported to the reviewer session):
  - 203's claim entered at `a1ffc6867` (the specify bookkeeping), and every boundary sync since rewrites it
    (`sync-boundary-state.ps1:371-383`; `Update-FeatureClaim` re-adds a missing claim). The crew's bookkeeping commits
    took it with the sync's other writes, and nothing in the engine or the ignore rules leaves it out.
  - The gate preflight classes `.squad` paths as governance records, so an uncommitted claim does not block a sync.
    The validator does not read the file.
  - With 203's claim out of the tracked file, the suite would pass on a foreign identity by reading.
  - The premise needed a correction: 205 committed its claim and never released it (`700e61275`); 206 never committed
    one. F-051's design commits claims on purpose as the cross-machine coordination surface
    (`scripts/internal/feature-claims.ps1:6-8`), so leaving them out is a departure from it, not a return to practice.
  - Main's file holds 11 never-released claims of merged features (B5F-014's class).
  - Recorded as candidate B5F-095, and in the hand-back note.
- **T023 (ii)** (`9cfe60605`): `record-phase-line-sync-and-check.tests.ps1`, the boundary sync's state-truth gate and
  the governance check together over the review sign-off and retro sequences. It was green on its first run (8 of 8),
  so it is recorded as a pinning test. The two "requires the next phase line" cases assert that the stale message is
  present, so the suite fails if the rule stops firing. It is named in lane `f203-i001-suites`, and the new-file guards
  and PSScriptAnalyzer are clean.
- **Waiting on**: the maintainer's ruling on the claim. T030 stays in progress until CI is green on both Linux jobs. The
  campaign waits for that, T023 (ii)'s push and the reviewer session's word.
- **Class closure**: NONE — a rule disagreement with the maintainer and a candidate finding. The suite that catches it
  (`project-path-resolution-regression` on a foreign identity) is in per-push CI.

### DRIFT-050 — The claim ruling: SC-001's fixture without its own claim, and a pinning case for the claim decline (test-only, 206's suite); a declined start writes before it declines (B5F-096)

- **The maintainer's decision** (01:50 local on 2026-11-22, relayed by the reviewer session, now named
  specrewreviewer-4a; the maintainer confirmed, typed, that the delegation covers the new name): "203 start test:
  fixture without its own claim, plus a case for the claim decline". It answers DRIFT-049's stop.
- **The change is test-only** (`ea84109bf`), **to 206's suite** `tests/integration/project-path-resolution-regression.ps1`,
  with the two guards that read its source:
  - The copy steps are one function, `New-Sc001Fixture`. It copies the files git does not ignore, writes the identity
    path relative, removes the claim on the fixture's own feature with `Remove-FeatureClaim` (`feature-claims.ps1`, the
    YAML never edited by hand), and gives the fixture its own git repository with the top-level check.
  - The decline case runs on a second fixture built by the same function, where `Add-FeatureClaim` records a claim by
    the constant `sc001-collaborator@sc001-fixture-machine`. The answer 'n' goes in on stdin, and the child's
    `SPECREW_USER_HOME_OVERRIDE` and profile path point at a temp folder the suite made. The case asserts exit 1 (start
    exits 2, which arrives as 1 through `pwsh -Command`), the WARN line naming the claimant and branch, "Start declined;
    no active session lock was recorded.", no `.specrew/active-sessions.yml`, and the claims file byte for byte as
    `Add-FeatureClaim` left it.
  - The guards, on the reviewer session's ruling (a) with its conditions: `sc001-fixture-identity.tests.ps1` reads the
    identity call before the commit line in the function's body; `every-suite-is-named-by-a-lane.tests.ps1` reads git
    init, the top-level check and its refusal (`exit 1`) in the body, and outside it no git init and no entry-point
    folder that is not a `New-Sc001Fixture` root or init's empty folder.
- **The ruled "nothing was written" assertion was red, and is not in the suite.** The first two runs asserted it and
  failed: a declined start runs first-time setup (the profile, into the redirected home) and the skill catalog repair
  before the claim check (`scripts/specrew-start.ps1`: setup at line 3068, the repair at 3212, the check at 3401).
  The crew stopped; the reviewer session ruled (a): the case asserts what the decline owns, the product order is the
  maintainer's (the reviewer recommends proposal 166's work, not 203), and the measured list is B5F-096.
- **Pinning test, shown able to fail:** green on its first run with the ruled shape (105 s, all 7 checks). With the
  `Add-FeatureClaim` line left out the case went red on four counts (exit 0, both lines missing, a session lock
  written; 105 s), and the file was restored to its exact hash.
- **The batch** (machine read by the reviewer session at 04:0x local: CPU about 29 percent, 31 GB free) was
  all green, each lane by its own command line from the plan files:
  - `f199-class-guards-a` 196 s of 270 and `f199-class-guards-b` 136 s of 270;
  - `f206-unit-suites` 911 s of 1,200 (it names `sc001-fixture-identity`) and `f206-changed-integration` 338 s of 420
    (it names this suite);
  - the inventory guards: `every-suite-is-named-by-a-lane` (built: `fixtureRoot`, `declineFixtureRoot`; run in those
    two and `initFixtureRoot`), `test-home-isolation` 5 of 5, `host-coupling-firewall`, and PSScriptAnalyzer with no
    errors on the three changed files;
  - `sc001-fixture-identity` 5 of 5, and T023 (ii)'s `record-phase-line-sync-and-check` 8 of 8.

  The CI step that names the suite (Specrew CI's integration list) is CI's evidence; its other suites are unchanged.
  A first try of the batch stopped on a wrong path in the crew's own runner before it printed; it was rerun whole.
  The real home hook set was hashed around every run and did not change; no fixture folder was left in %TEMP%.
- **Seen by the 206 crew's home watch:** each run of the suite writes an npm debug log into the real
  `%LOCALAPPDATA%\npm-cache\_logs`, from the update --info case (`npm view @bradygaster/squad-cli version` with the real
  `.npmrc`). No change to that case here (the reviewer session's ruling); a hand-back line.
- **Linux:** WSL cannot run this suite (uv and Node are missing there); CI is its Linux evidence.
- **The push was held** until the squad-sdk 1.1.0 pin was on main (the reviewer session's word). Main took it in
  pull request 4097 (551bf5cde, 23:19 local on 2026-11-22: squad-sdk 1.1.0 installed beside squad-cli 0.11.0 in the
  four workflows, a squad CLI health check after each install, the 206 follow-up seed's release-blocker section; no
  product code). The reviewer session gave the word at 23:53 local, with main's CI green on 551bf5cde (Specrew CI
  45071463729, Cross-Platform Validation 45071463773, Test 45071463797). 203 took it in by a merge of main, nothing
  else bundled (4a6a56073, 23:54 local): no conflict. The one file both sides had changed,
  `cross-platform-validation.yml`, was changed in different places (203's T015 step around line 304, 4097's env block
  and install steps before "Test specrew init"), and the tree matched the trial merge run beforehand (816ed9400).
  markdownlint and the governance check were green. The targeted batch, the suites that read the four workflow files,
  was all green (machine read by the reviewer session at 23:53: CPU about 1 percent, 23.6 GB free):
  `every-suite-is-named-by-a-lane` (the lane guard, over the test census) 15 s, `github-actions-node-runtime-pins`,
  `consumer-workflow-allowlist`, `bounded-suite-runner` 9 of 9, `ci-registry-lane-tooling` 4 of 4,
  `tier2-dry-run-ci`, `release-script-refuses-unasked-publish` 12 of 12, `filelist-completeness`,
  `publish-module-harness`, and `typed-authority-capture` 88 of 88. `review-cross-platform-fault-matrix` stays with
  CI. The real home hook set was hashed around the batch and did not change. No full sweep and no WSL run: this push
  carries test-only, records and CI-workflow changes and no product code (the reviewer session's ruling).
- **Markdownlint in this session** (the reviewer session's standing practice, 2026-11-22): the cached
  markdownlint-cli2 0.24.1 is run with node directly. `npx` is not used: it resolves against the registry, writes to
  the real npm cache, and can pick up a version nobody chose (it wanted 0.24.2 on 2026-11-22 and refused).
- **Class closure**: the claim red is closed test-only by the maintainer's decision; the start case now means the same
  on every identity. B5F-096 stays open with the maintainer.

### DRIFT-051 — CI green on `ba748ece3` after main's 4097; T030, T023 and T031 done; T030's "the full sweep runs" closed against the sweep of `8bd3d15ee`

- **CI on `ba748ece3`** (pushed about 00:02 local on 2026-11-23, `a204dd3de..ba748ece3`): Specrew CI 45075380936
  success, every job, the Deterministic gate and the Contract lane both run and green (DRIFT-049's stop, the committed
  claim, is fixed on CI's identity); Test 45075380949 success; Cross-Platform Validation 45075380946 success, every job,
  Ubuntu Validation included. No rerun; item 11's render budget did not come up.
- **Tasks done through the task writer, once each** (the reviewer session's word): T030 and T023 at 00:36 local, T031
  at 00:40 local. T030 went from pending to done, so its start and completion times are the same. The writer's output
  replaced the two timestamp-only re-stamps of `state.md` and `tasks-progress.yml` that had waited since 2026-11-18.
- **T031 owed nothing more.** Its acceptance is the suite green (`boundary-sync-reader-feature-aware` 12 of 12,
  `b4450c497`) and `project-path-resolution-regression` green on the merged tree with now.md at 203: green in the
  claim batch (DRIFT-050) and on CI on `ba748ece3`, where Specrew CI's integration list names it.
- **T030 against the plan's words "the full sweep runs".** The full sweep T030 names ran on `8bd3d15ee` (DRIFT-048:
  338 suites, 336 green), after the merge that brought 206's and 205's product code. Changed since that swept revision,
  14 files:
  - outside specs, tests, docs and proposals, only the four workflow files (main's 4097: the squad-sdk 1.1.0 pin
    and the squad CLI health check) and `.specrew/verification-plan.json`. Its one change is in lane
    `f203-i001-suites`: the command and the label gained `tests/integration/record-phase-line-sync-and-check.tests.ps1`
    (T023 (ii), `9cfe60605`);
  - the tests: `project-path-resolution-regression.ps1`, `every-suite-is-named-by-a-lane.tests.ps1`,
    `sc001-fixture-identity.tests.ps1` (DRIFT-050) and the new `record-phase-line-sync-and-check.tests.ps1`;
  - the records: `docs/beta5-findings.md`, proposal 166, the hand-back, this drift log and 206's follow-up seed.

  No product code. So the sweep stands for the product code at the tip; the 4097 merge used the targeted batch on the
  reviewer session's ruling (DRIFT-050), and step 4 of the review sequence sweeps the reviewed tip in full.
- **Cleanup by exact path:** the T030 part-one bundle in the crew's scratchpad and `/var/tmp/t048` in WSL (149 MB) are
  removed; both confirmed gone. The real home hook set is unchanged.
- **A slip, no consequence:** the crew ran `codex --version` in the project folder to confirm which codex resolves
  (the native exe, codex-cli 0.171.0). The rule is scratch folders only; the worktree showed only the two writer
  files and the home hook set was unchanged. The rule stands.
- **Class closure**: NONE - records of tasks closed and a sweep difference closed, no defect class; the guards are T031's suite and the per-push CI that ran green. The iteration's open rows are T027 and T028, the review campaign's.

### DRIFT-052 — The review campaign, rounds 1 and 2: a preflight failure nobody could explain, three major findings fixed test first, and the class behind two of them closed by kind and by name

- **Round 1, first launch (unexplained):** run `run-20261122-231259995-e86323e5`, launched at 01:13 local on
  2026-11-23 on `103c4247a` from the pin `da78b600`, with `--host codex`. It ended in the preflight at 02:03 local
  (3,001.9 s): "verification-command-failed:f203-i001-suites:diagnostics-require-command-scoped-disclosure". Nothing
  was spent: the reservation was released and the budget grant still read 4.
  - The engine builds a diagnosis next to the sealed reason (exit code, duration, timed out or not). It reached
    neither the console nor `result.json`: the hand-back's M4, now seen on this engine too.
  - Each of the lane's 22 suites, run alone in the review target's layout at the same head, exited 0 (about 455 s).
    All ten lanes in that layout exited 0 (1,886 s).
  - None of the known flaky suites is in any active lane.
  - The relaunch on the same tree, plan and command passed its preflight on a quiet machine (the 206 crew holding its
    local runs). An outside watcher sampled every 30 s: every lane well inside its limit, no suite sitting, CPU under
    35 percent, 22 GB free.
  - `%TEMP%` held 40,554 entries at 02:49, about twice the count of a few days before; the deletion is the
    maintainer's. Recorded as unexplained.
  - The crew had not run the lanes in the review layout before this launch, as it did before every iteration 001
    round. From now on that run is a condition of every round word (the reviewer session).
- **Round 1:** run `run-20261123-005022241-ca19123a` (codex, 2,301.5 s: preflight 1,801.6 s, Codex about 490 s). Two
  majors, both fixed with the failing test committed first:
  1. `finding-80a86c770ffb9e76` (T020). A tail read took a pending reservation's inferred turn identity as the exact
     cited turn. Red `99867e215` used the real shape: a ledger row with its prompt event, the hook's attachment under
     the record, 2.5 MiB later a scheduled record repeating the line. It went red 1 of 30.
     - Fix `adc19c77d`: the resolver records how each identity was found, and the sender check reads the whole
       transcript when a partial window's hit is only pending.
     - The other T020 fixtures register rows without a prompt event; they were not rewritten.
  2. `finding-a0cc0ae3cd9703dc` (T022). On a case-sensitive volume, a path that the shared classifier exempts only by
     ignoring case fell through to records.
     - Red `21d6fc625`: 1 of 34 on Windows, 2 of 34 in WSL. Fix `8bbb4c908`, in the gate only.
     - Then `5e2ee6f95`: a case that reads the classifier's directory rules from its source and holds the gate's list
       equal to them. It is shown red both ways by mutation, and adds a Specrew CI Deterministic gate step running
       the suite on Linux (9 s in WSL).
     - `2f1f87309`: the helper's comment now says what is true (a missing prefix fails toward records).
- **Round 2, first launch:** refused before anything ran, at 04:29 local on `2f1f87309`, with `--host copilot`:
  "Specrew did not start the review on copilot, because the reviewer for this round is codex, the current one in the
  approved order (codex, copilot, claude). Nothing was launched, recorded or spent. Run the review without --host, or
  with --host codex."
  - The reviewer session had read the granted order as a rotation; the engine reads it as a failover order, and the
    engine's reading is the granted one. It is a clean refusal: it says what it found, what it did not do, and the
    command that works.
  - The relaunch without `--host` showed "remaining<=600.0s" where round 1 with `--host codex` showed 900 s. The run
    records carry no reviewer timeout and Codex took about 285 s, so whether no `--host` shortens the reviewer's
    limit is not settled; round 3 uses `--host codex`.
- **Round 2:** run `run-20261123-023134738-abef8e9c` (codex, 2,162.9 s). One major, `finding-7a5e1b6f01a5008d`
  (T022): a script under the active iteration's `quality/`, `checklists/`, `dashboards/` or `gates/` read as
  records-only.
  - The reviewer session ruled to close the class, not the instance: both T022 findings were the decision asking
    where a path is and not what it is.
  - Inventory (the full rows are in the fix commit's message):

    | Row | Where | Runnable there? | After this fix |
    | --- | --- | --- | --- |
    | A | the machinery list | yes | source repo: by named place; downstream: unchanged (design question) |
    | B1 | named feature records | no (exact names, record kinds) | unchanged; the gate's fallback aligned |
    | B2, B3 | `closeout*`, the four record folders | yes | records only as a record kind, in the shared function |
    | C1 | `docs/` | yes | downstream: a non-record kind is source |
    | C2, C3 | dot-directories, `.github` host directories | yes | source repo: by named place; downstream: unchanged |
    | C4 | `.github/<name>.md` | Markdown | unchanged |
    | C5 | document extensions | in effect | source repo: by named place |
    | D | T022's named places | only turns records into source | extended to every kind, census names added |

  - Red `98aaa8e92`: 8 of 46 on Windows and in WSL. The two-bodies-equal guard also found that the gate's "verbatim"
    fallback lacked `dashboard.md` and `security-surface.md`.
  - Fix `23056509c`: the kind rule in `Test-SpecrewLifecycleExecutionRecordPath` (shared, and its `.specify` mirror
    with its hash record), the same in the gate's fallback, and the source repository decided by named place. The
    census of what this repository's records commits write found no committed record that changes its answer.
  - 46 of 46 on Windows and in WSL, and a batch of 21 suites green.
- **A gap in the round 2 fix, found by the crew's own reading before round 3** (the reviewer session asked whether
  the new source-repo list could refuse the lifecycle's own writes):
  - The stop-answer records were missing: `.specrew/review/stop-answer/<run-id>/<answer>-<hash>.json` and
    `stop-answer/captures.jsonl` (`HumanAuthorityStore.ps1:2912`, since T008 step (iii), `c930e1dbd`). They are written
    when the human answers a review stop, and it is the one review-authority folder that is not gitignored. So the
    first stop's answer would have been an unnamed path in source-repo mode, and the review would have read stale.
  - Same shape, off 203's path: `.specrew/bypass-audit/bypass-log.md` (`work-kind-validator.ps1:200`, written only when
    a work-kind bypass is used).
  - Missed because the census read past commits, and no stop answer had been committed yet.
  - Red `ab98fa3ae` (1 of 47 on Windows and in WSL); fix `59dc51c2e` adds the two prefixes, record kinds only.
  - This mattered now and not later: T027 lands at this campaign's first stop, and that stop writes exactly these
    records. The fix is what lets T027's live stop be committed without staling the review.
  - **The method, to be re-run by whoever next adds a store**, until the guard exists (a follow-up: every path a store
    under `.specrew/review/` writes is gitignored or named):
    1. Collect every path literal under `.specrew` or `.squad` that the scripts build. Use a regex over the `.ps1` and
       `.psm1` files in `scripts/` and `extensions/`, for both forms: a quoted path, and `Join-Path <x> '.specrew' '<rest>'`.
    2. Check each path one at a time with `git check-ignore -q --no-index`, giving a directory a probe file under it.
    3. Check the tracked files under `.specrew` and `.squad` (`git ls-files`; 456 on 2026-11-23). Some gitignored
       paths are tracked anyway, `start-context.json` among them.
    4. Sort every path into one of five classes: named, under a listed prefix as a record kind, gitignored, a home
       path, or source on purpose. Anything left over is a gap.
- **Open design question, put to the maintainer on 2026-11-23, not decided:** downstream, deployed machinery and host
  mirrors are records by design (DRIFT-007's twin). Do they stay records, and if so what keeps an agent from editing
  them unreviewed after a passing review? The reviewer session recommends keeping the design for 203 and taking the
  question to the follow-up (206's item 83 and proposal 218 are the same ground).
- **Main moved twice and was not taken in** (the reviewer session's word): 334e11881 (proposal 142's amendment) and
  490760725 (pull request 4099, the Squad install fix). The merge-base stayed 551bf5cde.
  - `git merge-tree` against 490760725 has no conflict. Four files changed on both sides and auto-merged:
    `.specrew-extension-runtime.json`, whose 174 hashes checked against the merged tree with 0 mismatched (it is to
    be regenerated at the final merge, not kept), `specrew-ci.yml`, `cross-platform-validation.yml` and
    `Specrew.psd1`.
- **Budget:** 2 of 4 rounds spent (the spend facts `res-0ba837311857bc09423c`, `res-b738039ce422de6fde14`). The failed
  first launch and the refused one spent nothing. The real home hook set was hashed around every launch and every
  batch, and did not change.
- **Class closure**: the records-only decision is now held by kind and by named place (the inventory above), guarded by
  records-only-source-repo-narrowed.Tests.ps1, which runs on Specrew CI's Linux job: the case per inventory row, the
  case that holds the gate's case-only list equal to the shared classifier, and the case that holds the gate's
  fallback body equal to the shared function. The downstream design row stays open with the maintainer.

### DRIFT-053 — Round 3: three findings, two fixed test first and one put to the maintainer; the cited-turn lookup's class closed by signal

- **Round 3:** run `run-20261123-043119068-76e7d09f` on `23a32b6dc`, launched at 06:31 local with `--host codex`, 3,163.3 s
  in all (preflight 2,768.3 s, Codex about 390 s). Findings: 2 major and 1 minor. 3 of 4 rounds spent (the spend fact
  `res-c4cbf26179ee3242b64a`). The real home hook set was unchanged.
- **The preflight took 48 percent longer than in rounds 1 and 2.** The watcher's lane seconds, about ±30 s (round 3, then
  round 2, then the standalone layout run at 05:47 to 06:15):

  | Lane | Round 3 | Round 2 | Standalone | Limit |
  | --- | --- | --- | --- | --- |
  | f203-i001-suites | 767 | 420 | 465 | 900 |
  | f203-i001-verdict-review | 350 | 183 | 196 | 900 |
  | f203-i001-budget | 267 | 152 | 173 | 900 |
  | f203-i001-authority-sender | 34 | 18 | 29 | 600 |
  | f203-i001-t008-suites | 394 | 338 | 362 | 1,500 |
  | f203-i001-validator-scope | 133 | 89 | 123 | 1,200 |
  | f203-i001-carried | 206 | 160 | 175 | 360 |
  | f199-class-guards-a | 80 | 88 | 91 | 270 |
  | f199-class-guards-b | 61 | 55 | 65 | 270 |

  - Every heavy lane grew, not one. CPU averaged 10 percent in the samples (peak 93), with 21 GB free.
  - `%TEMP%` held 40,926 entries (40,554 at 02:49).
  - `tests/unit/approval-form.tests.ps1:28` creates an `f202-form-<guid>` folder per case in `%TEMP%` and never removes
    it: 396 in the five hours before 07:20. It is a hand-back line.
  - The lane limit is the maintainer's (the reviewer session asked them).
  - The `copilot.exe` the watcher saw at 07:14 was `copilot --version`, the agent-detection probe
    (`scripts/init/agent-detection.ps1:180`), run by `crew-charter-ownership.tests.ps1` in a temp project; not the
    reviewer.
- **Finding 1, `finding-be18f96e95952c83` (major, T020's lookup).** A compaction summary could be the cited turn through
  the exact-identity or text-key branch, and the sender check accepted it as unverified because it has no sender fields.
  It is the third finding in this lookup (round E's F1, round 1's finding 1, this), so the reviewer session ruled to close
  the class.
  - **Pre-check, before code:** every user-role record in the fixtures, 9 in 166 files, under the new rule. Only two
    change answer: the compaction summary, and a Codex Stop-hook continuation prompt (`<hook_prompt ...>`, in
    `verdict-capture-fabrication`). Neither is a real typed message. A Codex typed approval (a `response_item` with no
    sender fields) stays accepted.
  - Red `9c7a3cc9c` (4 of 37), then `f55873841` (2 of 39). The second came from the reviewer session's follow-up: a host
    record that names its sender (a scheduled prompt with `turnOrigin`) must never displace a record a person could have
    typed under the same key, in the tail or in one window. The first draft of the fix had let it, and had narrowed
    T020's message-ID exclusion.
  - Fix `1de5a0165`, 39 of 39 on Windows and in WSL, and a batch of 14 authority suites green.
  - The reviewer session then asked whether a host record that stays a candidate could take the pending reservation
    ahead of the real message.
    - It could, in one shape: the real message's hook output in no part of the transcript, its ledger row carrying a
      prompt event, and a newer host record with the same text. The resolver walked entries newest first, the host
      record claimed the row, and the real message fell to 'missed'. A probe confirmed it: a false refusal, never a
      false acceptance.
    - With the hook output in the transcript, the binding protects the real message, and that is pinned.
    - Red `c3b96a6e9` (1 of 41, with the binding pin). Fix `aa5bde5f7`: two passes in the pending step, records a
      person could have typed first. 41 of 41 on Windows and in WSL, and the authority batch of 14 green.
  - **The signals, before and after:**

    | Signal the reader computes | Sender check before | After |
    | --- | --- | --- |
    | `isMeta` | refused through the fields | unchanged |
    | `isCompactSummary` (the meta flag) | not read | never accepted; with no sender field, not a candidate at all |
    | `isSidechain` | not read | never accepted |
    | `origin.kind` | read | unchanged |
    | `turnOrigin`, `promptSource` | read | unchanged |
    | the text rule (`verdict_evidence`, the reader's origin) | not read | a record with no sender fields needs origin typed-user |
    | the queued-attachment fields | read | unchanged |
    | which branch matched | any branch, newest wins | a record a person could have typed wins in every branch; host records only when nothing else matches |
    | the window | a pending hit in the tail went on to the whole transcript | so does a host-record hit |
    | who claims a pending reservation | the newest entry with its text and session | records a person could have typed first, host records only what is left |

- **Finding 2, `finding-9cc1155f2c83f5f7` (major): the open design row.** Downstream host directories carry an approval
  across executable changes, for example a project's own `.github/skills/release/scripts/publish.ps1`. No fix in 203; the
  disposition is the maintainer's, and the reviewer session put it to them with the crew's read-only sizing:
  - The only runnable file Specrew deploys outside a named machinery place is `.claude/specrew-hook-launch.ps1`.
  - The recommended shape is about 2 SP and about 10 tests:
    - the classifier's directory exemption counts record kinds only, downstream;
    - the launcher becomes a downstream-only machinery entry. It is tracked in this repository and in 203's reviewed
      digest (203 T002, `48fc192ab`), so it is not added to the shared list, which would strip it from review here;
    - the project's own hook configuration (`.claude/settings.json`, `.cursor/hooks.json`, `.copilot/hooks/*.json`) is
      source by name.
  - No existing pinned case changes its answer. The red cases are drafted outside the repository.
- **Finding 3, `finding-266f3aac0b802944` (minor, DRIFT-048's POSIX file URL reader).** A fragment was read as path
  text.
  - Pinned first on Windows: `System.Uri.LocalPath` cuts both the fragment and the query, and percent-decodes after the
    cut (`%23` and `%3F` stay literal).
  - Red `1c4a1f0d8`: 6 of 33 on Windows, 7 of 33 in WSL (the packet reader's case runs only on POSIX).
  - Fix `feaaeacff`: cut at the first raw `?` or `#`, with the mirror and its hash record. Green: 33 of 33 on Windows,
    32 of 32 in WSL (one case runs only on Windows). The packet, turn-end, crossing and hook-capture suites are green
    in WSL.
- **Round 4 is the last round of the grant.** If it returns findings, the campaign stops and the maintainer decides. It
  waits for the maintainer's answer on finding 2, which may change the head or the scope file, and for their answer on
  the lane limit.
- **Class closure**: the cited-turn lookup is held by signal (the table above), guarded by
  `authorization-consumers.Tests.ps1`'s round 3 cases (each branch, each window, the sidechain and envelope records,
  and the live typed and Codex typed approvals pinned). The POSIX file URL reader matches `System.Uri.LocalPath`,
  guarded by `review-link-file-url-local-path.tests.ps1`. The downstream design row stays open with the maintainer.

### DRIFT-054 — Round 3's finding 2 decided and fixed: downstream, a file that can run is records only where the machinery list names its place; the f203-i001-suites lane limit raised

- **The maintainer's two decisions**, relayed by the reviewer session with their words and the time:
  - Finding 2, typed in the reviewer session on 2026-11-23 at about 13:14 local: "203 deployed files: fix it in 203". A
    scope change: the open design row of DRIFT-053 is decided.
  - The lane limit, typed at about 13:15 local: "203 lane limit: raise f203-i001-suites to 1500". `timeout_seconds` for
    `f203-i001-suites` went 900 to 1,500 in `.specrew/verification-plan.json` (`3fa3111e1`). No other lane changed.
- **The crew stopped before code, and the shape changed once.** A probe on a downstream fixture (outside the repository)
  showed the shape as first relayed would not reach the finding's own example:
  - Part (c) of `Get-ContinuousCoReviewMachineryPaths` names every existing host framework subfolder (`.github/skills`,
    `.claude/agents`, `.cursor/rules` and the rest) as machinery, whatever its kind and with or without a marker.
  - `.github/skills/release/scripts/publish.ps1` was records through that list before the classifier was asked. So was
    Squad's `.copilot/skills/distributed-mesh/sync-mesh.ps1`.
  - The reviewer session ruled option 3 of three, inside the maintainer's decision: the records-only check alone, with
    the strip and the digest unchanged. It then ruled that the project's own MCP server configuration belongs with the
    hook configuration.
- **The rule, downstream** (`review-signoff-evidence-gate.ps1`, `Test-ReviewCampaignDeltaIsRecordsOnly`):
  1. The project's own hook and MCP server configuration is source by name: `.claude/settings.json`,
     `.cursor/hooks.json`, `.cursor/mcp.json`, `.copilot/mcp-config.json` and `.copilot/hooks/**/*.json`
     (`Test-ReviewCampaignPathIsHostCommandConfig`). No Specrew deployer writes any of them inside the project. It is a
     list of names: a new host or a new configuration file needs a new entry.
  2. A framework subfolder that is machinery only by its vocabulary name holds records of a record kind and Specrew's
     generated agent files, and nothing else. A folder that a `.specrew-managed` marker names stays machinery, the
     subfolder itself included. The generated files, by name (`Test-ReviewCampaignPathIsGeneratedHostAgentFile`):
     `.codex/agents/<role>.toml` (`Install-CodexCrewRuntime`) and `.cursor/rules/<role>.mdc` (`Install-CursorCrewRuntime`).
     The vocabulary is one function now, `Get-ContinuousCoReviewHostMirrorVocabulary`, which both the list and the check
     read.
  3. The shared classifier's directory exemption counts record kinds only. This covers round 2's C1 row (a script under
     `docs/`), so the gate's separate `docs/` line is gone: the general condition decides it.
  4. The generated Claude launcher `.claude/specrew-hook-launch.ps1` is a downstream-only machinery entry. The source
     repository keeps reviewing it, and 203's reviewed digest does not move.
- **Round 2's inventory rows this decides:** A, C2 and C3 downstream follow the rule above. C1 downstream is now the
  general rule. The source repository's rows are unchanged. The Linux CI guard's samples are derived from the shared
  classifier's rules, which did not change, so they did not change.
- **Known costs, recorded and not fixed:**
  - An unmarked runnable file that another tool deploys in a framework subfolder is source. A Squad redeploy that
    changes `sync-mesh.ps1` or `sync-mesh.sh` stales a review.
  - The visibility half: downstream the reviewer still cannot see a project's own script under a framework subfolder,
    because the strip removes the whole subfolder. Hand-back line.
- **Test first:** red `8e4ea1522` (6 of 22 in `records-only-covers-what-deployment-writes.Tests.ps1`), fix `13bd983b8`, 22 of 22.
  No pinned case changed its answer. The batch: 35 suites green (the records-only, sign-off, digest, strip, path-identity and verification-plan-runner suites), PSScriptAnalyzer no errors, the real home hook set unchanged.
- **Class closure**: downstream, every way a path can read as records is now a named place, a marker, a record kind
  or a listed generated name. It is guarded by `records-only-covers-what-deployment-writes.Tests.ps1`'s round 3 cases
  (each rule, its pins, and the launcher in both repositories) and by `records-only-source-repo-narrowed.Tests.ps1`'s
  inventory pins. The two lists of names are open, with a hand-back line for a guard that derives them.
- **Rework:** about 2.5 SP (the decided shape about 2.0, option 3's part about 0.5), so the overrun is about 6.5.

### DRIFT-055 — Finding 2 narrowed to the parts that work: the reviewed-state digest strips the machinery list, so the gate-only rule for host subfolders could never be reached

- **The maintainer's decision**, relayed by the reviewer session with their words and the time: "203 host folders:
  record the limit, follow up", typed on 2026-11-23 at about 14:44 local. It narrows their earlier "203 deployed files:
  fix it in 203" (about 13:14 local, DRIFT-054) to the parts that work.
- **How the gap was found.** The reviewer session ruled two follow-ups on `13bd983b8`: `.agents` as a host folder, and a
  marker added in the same change. Its second ruling asked whether the delta is cumulative. The answer is yes, but it is
  a diff of reviewed-state digests:
  - All three callers of `Test-ReviewCampaignDeltaIsRecordsOnly` diff the reviewed tree against the current one, through
    `Get-ReviewCampaignChangedPathsSinceResult` (since the latest result, and since the running round) and the carried
    acceptance.
  - `Get-ContinuousCoReviewReviewedStateDigest` strips the whole machinery list from the digest, the same list as the
    worktree strip.
  - End to end on a downstream git fixture (digest, change, digest, then the check on the real delta):
    `.github/skills/release/scripts/publish.ps1` and `.agents/skills/release/scripts/publish.ps1` left the digest
    unchanged, so the check was never asked. `.claude/hooks/pre.ps1`, `.claude/settings.json` and `src/app.ps1` moved it
    and read as source.
  - So part 2 of DRIFT-054 (a vocabulary-only framework subfolder holds record kinds only) could never be reached in the
    sign-off path. Its cases called the check with a delta that cannot occur. Neither follow-up was built.
- **The miss.** The gate-only ruling (option 3) was made without asking where the delta comes from, and the crew's sizing
  and red cases called the check directly. The end-to-end probe was the missing evidence. From now on, a records-only
  case for the sign-off path is proven through the digest, not by calling the check.
- **What stays, each proven through the digest** (test `967c8a148`, removal `4f9b95e60`):
  1. The project's own hook and MCP server configuration is source by name.
  2. The shared classifier's directory exemption counts record kinds only. Round 2 already closed scripts under `docs/`
     (C1); this head only moved them into the general rule.
  3. The generated Claude launcher is a downstream-only machinery entry. This head moves the downstream strip and
     digest for that one file: a change to it downstream does not move the digest, and in a source-shaped repository it
     does.
- **What was removed:** the vocabulary-only branch in the gate, `Test-ReviewCampaignPathIsGeneratedHostAgentFile`, the
  vocabulary function (the machinery list's two lists are back where they were), and the gate-level cases that pinned
  an impossible delta. One case pins the limit and says so in its title. The follow-up will turn it around.
- **The recorded limit:** downstream, the host tool folders are outside the review, both the reviewer's worktree and the
  reviewed-state digest:
  - every existing `.github`, `.claude`, `.codex`, `.cursor`, `.copilot`, `.gemini` or `.antigravity` subfolder named
    agents, skills, commands, chatmodes, prompts, rules or instructions;
  - `.agents` and `.antigravitycli`;
  - any folder a `.specrew-managed` marker names, a marker added in the same change included;
  - the tool folders `.specify`, `.specrew` and `.squad`, unchanged from before.
  `finding-9cc1155f2c83f5f7` is closed for the three parts above and open for this list, by the maintainer's decision.
  The follow-up is a hand-back proposal candidate.
- **Verification:** records-only-covers-what-deployment-writes 20 of 20 and records-only-source-repo-narrowed 47 of 47; a batch of 35 suites green after the removal (records-only, sign-off, digest, strip, path-identity, verification-plan-runner); PSScriptAnalyzer no errors; the real home hook set unchanged.
- **Class closure**: the records-only check for the sign-off path is guarded through the digest by
  `records-only-covers-what-deployment-writes.Tests.ps1` (each kept part, the launcher in both repositories, and the
  limit case). The host tool folders are open by the maintainer's decision, with the follow-up.
- **Rework:** finding 2 took about 3.0 SP in all (the build about 2.5, the probes and the narrowing about 0.5), so the
  overrun is about 7.0, not DRIFT-054's 6.5.

### DRIFT-056 — Review round 4: two majors and a minor fixed test first, one finding deferred by the maintainer, and the landing of typed stop lines found dead on the real path

- **Round 4** (`run-20261123-134408010-091a7db2`, Codex, on `b797c6ab9`; it ended at the stop written at 16:23 local): verdict
  findings, 4 of 4 rounds used, nothing further in the budget. Three new findings, all read as real: `finding-4fa0bbeaf9c0ec00`
  (major), `finding-d4b2f612fa8ffcf1` (major) and a minor in `co-review-service.ps1:237`. `finding-9cc1155f2c83f5f7` stayed
  open, as the recorded host-folder limit.
- **The stop, and what it taught.** The maintainer's answers took several messages:
  - At 19:37 local they sent the defer and `approved for allowance reset` in one message. Only the reset was captured: on
    Claude, `Resolve-SpecrewApprovalForm` reduces a message to its one authority line, and a defer is not an authority line.
    Nothing said the other line was dropped. Found, reported, and recorded for the bug bash.
  - The order mattered: the reset, remediated first, would have closed the stop and lost the defer for good (also recorded).
    The defer was retyped alone at 20:04:56 local and captured.
  - The launch meant to land it, at 20:05 local, refused on the spent budget and spent nothing, but **landed nothing and
    said nothing**: the landing returned an empty result because the store's reader was not loaded, and the plain
    `--live` path never loaded it. So `defer`, `drop`, `fix`, `allow reviewer` and the judgment answer had never worked
    through a real launch. Every passing case called the landing in a process that had already loaded the store.
  - The reviewer session put two options to the maintainer. Their words, typed in the implementer session at 22:52 local
    on 2026-11-23: "land it with a preloaded launch, fix the loader in 203". A one-off wrapper that loaded the pin's own
    unmodified accessor and store, then ran the same launch, landed it at 22:53: the disposition
    `disp-2f210242f95f9f689245` (defer, "bug bash 2", the 20:04:56 turn), the capture spent, two findings open, the stop still
    open, nothing spent, the home hook set unchanged.
  - The reset was remediated at 22:56 (`reset-3663e60fa92660ea4db6`): the stop closed, two findings open, budget 0 of 2.
- **The readings and the ruled shapes** (the reviewer session's, accepted):
  1. `finding-d4b2f612fa8ffcf1`: one function, `Get-SpecrewTranscriptTurnAuthor`, answers who could have typed a transcript
     record; the pending-claim order, the pick, the partial window, the candidate filter and the sender check take their
     answer from it and read no host flag or sender field themselves; the typed-act classifier takes its person-or-host answer
     and keeps its own order and peer-wrapper rule. An AST guard fails anything else that reads the six fields.
  2. `finding-4fa0bbeaf9c0ec00`: the empty findings list stays a refusal outside the human-acceptance alternative. The
     partial-coverage override and its carried form are the documented human escape hatch, not bypasses.
  3. The minor: the throw and the registry say what the stop wait found.
  4. The landing loader (from this stop): one shared loader, a named failure, the stop text naming a waiting or unapplied
     line, and the real launcher as the red case's entry point.
- **The ten places that decided person or host, and where each is decided now** (the inventory that showed they disagreed
  before: three read only the two host flags, the others different subsets, so they disagreed):

  | # | Where | Before | Now |
  | --- | --- | --- | --- |
  | 1 | `Get-SpecrewTranscriptRecordSender` | the sender's own fields | unchanged; the field rule inside the author function |
  | 2 | the typed-act classifier | the summary flag and #1, not sidechain | host text and the field answer from the author function; its own order and text rules kept |
  | 3 | the reader that sets the turn's fields | sets fields, origin and host flags | unchanged (the writer the guard allows) |
  | 4 | the reader, queued attachments | #1 with the queued rule | unchanged |
  | 5 | the pending-claim order | the two host flags only | `could_be_typed` |
  | 6 | the candidate filter | summary flag with no named sender | `unnamed_host_text` (the same set) |
  | 7 | the pick | the two host flags only | `could_be_typed`; the message-ID fallback keeps its exclusion of meta-flagged and sidechain records (`host_record`) |
  | 8 | the partial-window rule | the two host flags only | not `could_be_typed` |
  | 9 | the sender check | #1, the host flags and the reader's origin | the author function's answer, in the same effect |
  | 10 | the ledger reservation's origin | the hook's `turn_origin` | unchanged; not a transcript record |

  One change of answer no pinned case covered: a sidechain record whose fields say human is now `not-human` in the
  classifier, as the sender check already refused it. It has its own case.
- **The fixes, red first each:** 3 (`3c894833d`, `0c101a987`), 2 (`0bcc68032`, `e0fbdfb26`), 4 (`ff7defea3`, `33a90a5c8`), 1
  (`c6a19331e`, `1b3a43cbb`). Then, tests only and said as such: the sidechain pin (`842349b61`), the launcher cases' stub
  reviewer and the halt landing through the launcher (`293bd3115`), and the navigator's stop block (`1da57c89a`). Chores: the
  two new suites named in their lanes, no limit changed (`aa8818659`), and the stop-answer capture folder ignored in git
  (`650740a04`, the reviewer session's ruling).
- **What the crew got wrong here, and how it was found:**
  - The commit message of `1b3a43cbb` and the message to the reviewer session said the classifier and sender suites were
    compared case by case, "119 of 119". They were not: `mint-path-fixtures`, `not-recorded-report`,
    `typed-act-classifier`, `typed-act-writer` and `verdict-pairing` are script-style, so Pester counted none of their
    cases, and the 119 were four other suites. The batch showed it (rows with exit 0 and no pass count). The suites were
    then run for real on an extracted `c6a19331e` and on the head and compared line by line: 48 and 48 classifier cases and
    21 and 21 of not-recorded-report identical, and in the others only PASS lines with generated ids and paths differ. No
    pinned case changed its answer; the first evidence did not show that. The commit was not amended.
  - The launcher cases first relied on the real Codex on this machine. Without it, the launch refuses with
    `requested-host-not-available` before it reaches the stop, so they would have failed on CI. A stub comes first on the
    child's PATH, and a launch that runs it fails the case.
  - The "waiting line" case called the stop-text functions directly and never went through the navigator, which is what the
    hook shows. Found while checking a claim about the navigator suite; the case was added (`1da57c89a`).
  - The rework figure the crew first gave (about 7.5) left out round 4's own 1.1; it is about 8.7.
- **Verification:**
  - 117 suites on `1b3a43cbb` (the authority, gate and engine-loader suites): 116 green, the red one a lane-naming guard,
    fixed in `aa8818659`; the home hook set unchanged; no PSScriptAnalyzer errors.
  - The ten lanes in the review layout on `650740a04`: all exit 0 (28, 565, 252, 235, 46, 521, 151, 226, 114 and 79 s against
    their limits of 180, 1,500, 900, 900, 600, 1,500, 1,200, 360, 270 and 270); home unchanged. They run again on the head
    that is launched from.
  - CI on `650740a04`, all three workflows success, the Deterministic gate and the Contract lane run.
  - WSL: the suites the fixes touch green. The navigator suite's 19 Pester 6 failures are the same on `b797c6ab9`; under
    Pester 5.8.0 it is 41 of 41 on both.
  - The sender lookup for the 20:04 defer turn on a 127.7 MB transcript: about 33 s on the pin and on the head.
- **Class closure**: who could have typed a transcript record has one answer and a guard
  (`tests/unit/transcript-turn-author.Tests.ps1`, with one case per record kind in `authorization-consumers.Tests.ps1`).
  The records-only gate's empty-list rule is pinned through the digest in `review-end-one-approval.Tests.ps1`. The
  typed-stop-line path is proven through the real launcher in `review-stop-answers-launcher.Tests.ps1`, not by calling
  the landing in a process that has loaded its store. The order trap, the two-line drop and the released-install
  candidates T and U are recorded in the hand-back.
- **Rework:** about 1.7 SP (about 1.1 for the three findings, about 0.5 for the loader, about 0.1 for the follow-ups and
  the lane naming), so the overrun is about 8.7, not DRIFT-055's 7.0.

### DRIFT-057 — The verification round: both majors resolved, one minor recorded as a follow-up, the campaign ended clean; the records commit after it holds the drift log only

- **The round** (`run-20261124-001634923-89bd2f3a`, Codex, on `f0578d86d`, launched from the pin `da78b600` at 02:16:31 local on
  2026-11-24): the preflight passed after 2,298.6 s (about 02:54:50), the reviewer started at 02:55:14, the round was terminal at 2,605.7 s
  and the process ended at 03:00:36 with exit 0. Verdict findings; completion complete, validation valid, currentness
  current, containment and termination verified. Budget after the maintainer's reset: 1 of 2 rounds used. The home hook
  set was unchanged across the round, and the watcher ended on its own.
- **Resolutions, the reviewer's:** `finding-4fa0bbeaf9c0ec00` resolved, `finding-d4b2f612fa8ffcf1` resolved. No stop is open and no
  finding is open; the loop reads `ended_clean`. `finding-9cc1155f2c83f5f7` is deferred to bug bash 2 (DRIFT-056).
- **The one new finding, `finding-2f9ca15060fe18b2`, minor, not gating, listed as a follow-up** ("Preserve partial landing outcomes
  in the failure message", `specrew-review.ps1:1397`). The catch around the whole landing says none of the typed lines was
  applied and all are kept. The landing writes a campaign fact before it stamps the capture as spent, so a failure after
  the first write leaves a line applied while the message says none was. It is real, and the crew's: fix 4 (`33a90a5c8`) added
  the sentence, and it is true only for the unreadable-store case the red case tested.
  - The reviewer session ruled it recorded as a follow-up and not fixed in 203 (a minor wording defect; a code fix would
    move the head past the reviewed one and spend the last round), under the maintainer's standing word of 03:39 local on
    2026-11-23, "You should auto pass any finding: again: pass it". It is telling the maintainer, and relays their words if they want it
    fixed here.
  - The crew's inference, not reproduced: the stop text's "is applied at the next review launch" sentence could be shown
    for a line whose fact is already written, after the same failure.
  - Candidates: report what was persisted before the failure, or say the application could not be fully confirmed.
- **The maintainer's decision on the next beta**, typed in the reviewer session at about 02:07 local on 2026-11-24 and
  relayed: "next beta: wait for 203 to merge before starting anything - but after that continue before the beta release
  to remove all show stoppers". Nothing starts before 203 merges. After the merge the 206 crew opens a fix feature for
  the show stoppers, the beta is cut only after that feature merges, and the maintainer confirms the exact set at that
  feature's scope approval. Their earlier sentence (about 01:28 local) stands in the hand-back.
- **A wrong list, caught before any edit.** The reviewer session's order for this records commit named the hand-back note, the
  plan's rework row and the round's result together, and the crew was going to apply it. `Test-ReviewCampaignDeltaIsRecordsOnly`
  on the head calls `drift-log.md`, `review.md` and `state.md` records, and `handback-to-next-bug-bash.md`, `plan.md` and
  `review-scope-round-1.md` not: the hand-back is not on the list, and the plan is review input. Committing them after the last
  round would have staled the reviewed state. The earlier records commits held them because each came before a round. The
  reviewer session confirmed the list was its own error, made from habit. The calls to the function name the paths to avoid and
  prove nothing about a commit; the proof is through the digest, after this one.
- **Parked until after the sign-off boundary sync:** the hand-back entry for the minor and the next-beta decision, and the plan's rework
  row. Until then this entry is the record.
- **Class closure**: the path that stales a review after its last round is checked with the function before an edit, and proven
  through the digest after the commit. Every other write before the sign-off goes through the same check.
- **Rework:** unchanged, about 8.7.

### DRIFT-058 — Between the verification round and the pin advance: a stray copy of the review store, the sweep with its reruns, and the later-commit answer

- **A crew mistake in the real checkout** (about 03:04 local on 2026-11-24). While setting up a read-only gate proof, the crew
  chained a scratch clone, a `cd` and a copy with `&&` and `;`. The clone failed on a Windows long path, so the `cd` was
  skipped, and the next part, `cp -r` of the review store, ran in the real checkout with a relative destination. It put a
  copy of the store inside itself: `.specrew/review/authority/authority/campaigns`, 155 files.
  - Checked, read only: 155 of 155 copies have an original with the same content; no original changed; no other file; the engine
    reads the same state; the folder is gitignored and the tree clean. The reviewer session read the store's readers on the
    head: every store read goes through `campaigns/<id>`, and the one whole-store read only counts JSON files, so none takes the
    copy as facts.
  - Not deleted: the rule is no recursive delete outside the crew's own scratchpad. It stays until the maintainer says, by exact path.
  - The rule kept from now on: absolute paths, the PowerShell tool for copies, stop on the first failed step, and check the working
    folder before each write. The proof was then built in the scratchpad that way.
- **The gate proof** (after the drift-log commit, on a scratch clone, with a hash-checked copy of the campaign store): the delta
  since the reviewed digest is this drift log; records-only true; the sign-off gate allows, route `review-current`, reason
  `records-only-delta-does-not-stale`, with the head's engine and with the pin's. A control, the hand-back note also edited: records-only
  false, block, `latest-result-not-current`.
- **The sweep of `f0578d86d`** (03:07:40 to 04:13:33 local): 337 of 339 suites and all ten lanes green, nothing spanned standby,
  the home hook set unchanged during it.
  - The crew ran it with the default 900 s suite limit; the sweeps of this iteration ran at 1,500 s. The wrong limit was the crew's.
  - `validator-hardening-iteration2.ps1` timed out at 900 s; rerun alone at 1,500 s: green in 953 s (951 and 976 s in earlier sweeps).
  - `feature-018-render-budget.ps1` missed its 1.5 s wall-clock budget (1,782 ms); rerun alone once: green. It failed the same way in
    two earlier sweeps. The test file is unchanged since `551bf5cde`. The renderer it measures is unchanged too, but loads
    `shared-governance.ps1`, which 203 grew from 9,278 to 9,583 lines; its load took a median of 72 ms before and 76 ms after (seven runs each).
  - Both reruns were through the sweep's own runner, by the reviewer session's ruling, with the home unchanged across them.
- **Codex's `~/.codex/config.toml`** `[hooks.state]` changed since the previous sweep: three trusted hashes, written 2026-11-21 15:07:58 local, before
  this session's rounds. Nothing was restored. The reviewer session tells the maintainer.
- **The later-commit answer** (read, then run in scratch clones, with nothing written in the real checkout):
  - The sign-off gate runs only at the review-signoff sync. The cited-run freshness rule judges the live tree, in scoped runs too,
    but only for runs a record declares (the evidence marker or the derived block). Prose run ids carry no weight.
  - With a marker in 002's review record at status `reviewing`, the rule fails on one file, `plan.md` (the sync's own status
    write is enough); after merging main it fails on 11. Prose only, as 001, 205 and 206 are written, it is silent in both.
  - So 002's review record carries no marker and no derived block. A dry run of the sign-off sync in a clone reached its stop,
    with the gate allowing, the validator exit 0 while the status was `executing`, and no marker in the record. At
    `reviewing`, the validator reports the absent block: a warning when the record's authorship was not observed, as in CI,
    and an error in the real tree, where the hooks observe this session writing it. It does not block the sync; it fails the
    local governance check on the record's commits after the approval, as for 205 and 206. Leaving the block out goes to the
    maintainer with the sign-off.
  - The same dry run showed that a reviewing iteration needs T027 and T028 in a terminal state.
  - Merging main (490760725, 15 files, no conflicts) did not break a pull-request-scoped validation of the clone.
  - The parked plan row must land before the iteration closeout seals the folder.
- **A finding recorded for the hand-back** (parked until after the sign-off): the validator's result cache (`.specrew/.cache`) is not
  keyed on the reviewed tree. Warm, it answered 1 changed file where a cold cache answered 11, and replayed an earlier answer again later. Recorded under the maintainer's
  standing word of 03:39 local on 2026-11-23.
- **Read before the pin advance:** no unspent stop answer, pause decision or allowance reset remains in the store (defer spent 22:53 local,
  stop-here spent 2026-11-15, reset spent 22:56), so nothing stored lands by surprise after it. The pin is at `da78b600`,
  its folder clean.
- **Class closure**: NONE — the store copy was a crew command, not a product defect, and is not a class in the code; the records-only
  split and the gate answer are guarded by DRIFT-055's and DRIFT-057's checks.

### DRIFT-059 — The pin advance, then fix 5: a hook said "Verdict captured" on Codex with nothing recorded; the maintainer's "Fix codex"

- **The advance.** The maintainer typed `advance the pin` in this session at 00:29:52 local on 2026-11-26. It resolves as
  typed by the human.
  - The pin moved from `da78b600` to `f0578d86d` at 00:30:26 local (`.specrew/runtime/live-engine.json`, recorded
    2026-11-25T22:30:26Z). The bindings were updated for all five hosts, the pin folder was clean before and after, and the
    home hook set was unchanged.
  - The live check on the new pin, at its first Stop, was clean: no error and no block, 13.6 s (9.3 to 9.7 s before). The
    reviewer session's message resolved as a peer, not typed by the human. It shared its message id with the maintainer's
    typed line, and each resolved to its own record (T020's case, seen live).
  - Two costs went to the parked hand-back: the sender lookup took 15.8 s, and the peer name came back empty although the
    record carries `attachment.origin.name`.
- **Found while preparing the T028 walk, on 203's engine, in a scratch copy** (part D of the reviewer session's question 3,
  01:13 local).
  - The shape: an assistant message holds a bare review-signoff marker. The phrase typed while nothing waits is refused.
    The crossing opens, and the human's next, ordinary message makes the Codex prompt hook print "Verdict captured:
    approved for review-signoff ... begins in this turn" while nothing was recorded.
  - The reviewer session ruled the family a hand-back item: entry A, the early approval, already on main and narrowed by
    203; entry B, this false line; entry C, a skipped conformance check.
  - The maintainer then typed "Fix codex" in the reviewer session at about 02:57 local. That answered the session's
    sentence "If you want the Codex part fixed in 203 first, say so here; it would cost a code change and the last review
    round". The reviewer session relayed it.
  - Its scope ruling: entry B only, and the hook's line agrees with the record. Of the two parts the crew traced, the
    guard lands and the cause goes to the hand-back, decided with entry A.
- **The cause, traced read only** (a temporary trace in the scratch copy's own engine, removed after).
  - The marker reader read the earlier phrase from the Codex transcript. A Codex transcript line carries no record id and
    no session, so the claim step (`HumanAuthorityStore.ps1:1703-1720`) let it take the newest prompt-event reservation
    with the same text, from any session and host.
  - Codex's own reservations carry no prompt event, so only other hosts' rows are candidates. What it took was row 289,
    the maintainer's iteration-001 sign-off typed in this Claude session (2026-11-15 18:44 local), which is verdict #6 in
    the history.
  - The writer re-derived that turn, found it already recorded, and handed back verdict #6 without writing. The capture
    discarded the result (`| Out-Null`), set authorized, and registered the history's newest turn (the 11-16
    before-implement verdict) as minted by Codex.
  - Three such rows were written: at the refused phrase's turn end (01:13:31; with no stored crossing, the capture's pair
    from the labels reached the writer), and at the next message's prompt and turn end.
  - Claude entries resolve through their own hook output. Copilot cites the prompt at prompt entry.
- **Fix 5, test first.**
  - Red `33ad1b966`: the new suite `tests/integration/codex-capture-line-agrees-with-record.tests.ps1` runs through the
    deployed hooks of each host (the real deployer, a redirected home, the recorded payloads). 4 of 23 assertions fail,
    all in case 1: the false line and the three foreign rows.
  - Red `303771843`: case 3 added, 8 of 31 fail.
  - Fix `31f0a7aa4`, green 31 of 31, in `Invoke-SpecrewBoundaryVerdictCapture`:
    - the authorization ids of the stored verdicts are taken before the write;
    - authorized only when an entry for this crossing's pair exists afterwards that was not there before;
    - the ledger takes the turn on that entry, and nothing when nothing was written;
    - otherwise WARN `VERDICT_NOT_RECORDED`, a `verdict-not-recorded` journal event, and, when the reply carries the
      phrase, "NOT recorded ... because it was matched to an approval already on record from an earlier decision ...
      send: approved for <to>".
  - The claim step is left as it is, deliberately.
  - The controls on Codex, Claude and Copilot hold: the normal capture records once and says so; the bare phrase after it
    answers "already approved" and records nothing, so the walk's step 8 is unchanged; the phrase with nothing waiting is
    refused.
- **The reviewer session's question 4, answered by case 3.** In a project with the earlier Claude reservation, a real Codex
  approval that only the turn end reads from the transcript:
  - is not recorded at that turn end. That was already true before the fix, and nothing is said there;
  - when sent again, its prompt says it was not recorded (before the fix, it said "captured");
  - that turn's end records it once, under a Codex turn of the session, and the phrase after it is answered "already
    approved".
  - What the human does: send the phrase again, possibly more than once where several earlier Claude reservations hold
    the same text.
  - This project is exposed today (row 289). A phrase typed at the prompt is not, because the capture cites the prompt
    itself there.
- **Checks.**
  - The batch on the fix: 67 suites that load the changed capture, both lanes' suites and the new one, 67 of 67 green,
    home unchanged, no PSScriptAnalyzer errors.
  - All 11 lanes in the review layout, exit 0 on `31f0a7aa4`, home unchanged.
  - Pushed `469d115e0..31f0a7aa4` on the reviewer session's word.
  - CI on `31f0a7aa4`: Test, Specrew CI (the Deterministic gate and the Contract lane ran and passed) and Cross-Platform
    Validation, all success.
- **The new lane `f203-i002-capture-line` has a 600 s limit: the crew's proposal**, taken from `f203-i001-authority-sender`,
  the lane the suite would otherwise have joined (measured 157 to 237 s alone, 186 s in the lane run). It is not yet the
  maintainer's: the reviewer session has put it to them, and their answer, with its time, is recorded when relayed. A
  different number is a commit before the round.
- **A sibling of the same shape, recorded, not fixed.** `Write-SpecrewTypedAct` (`HumanAuthorityStore.ps1:2086-2092`) also
  sets `Written` on the writer's silence for a boundary verdict. Its one production caller, the turn end's recovery
  (`HandoverStore.ps1:2427`), passes `-ExceptBoundaryVerdict`, so that branch is not reached on a real path today. Put to
  the reviewer session.
- **The walk is on hold.** It runs on the engine that carries the fix, after the last round, the sweep and the next
  `advance the pin`. The copies `cop` and `cdx` are untouched until the reviewer session says whether the maintainer used
  them. The walk's own record (the smoke runs, the departures from the lines, and the crew's errors in preparing it) comes
  with the walk.
- **Parked until after the sign-off boundary sync:** the hand-back entry for the claim step ("a Codex transcript entry takes
  another session's reservation by text"), beside entries A to C and the live check's two costs.
- **Class closure**: a capture's outcome is now read from the record, not from the writer's return, on the one shared write
  path for the prompt and turn-end hooks. The guard is pinned by case 1 and by case 3's first two steps. The recovery
  writer's sibling is unreachable today and recorded above. The identity cause is the hand-back entry.
- **Rework**: fix 5 is one more fix cycle after the verification round. The parked rework row in the plan takes it.

### DRIFT-060 — The reviewer session's question on the fix: the same verdict's second capture at its turn end returns before the guard

- **The question** (the reviewer session, reading `31f0a7aa4`): one verdict reaches the writer twice by design, from the
  prompt hook and again at the turn end (`shared-governance.ps1:4758-4798`). If the second call reached the guarded
  block, the entry would be in the before-set, and a normal approval's turn end would write `VERDICT_NOT_RECORDED`. The
  controls said only that the turn end records nothing more.
- **The answer, by test, not by reading.** The second call returns `not-pending` at `HandoverStore.ps1:1443`, the last
  line of the captured branch, before the guarded write.
  - At the turn end the record has already moved, so the last authorized boundary is the verdict's own, no crossing is
    pending, and neither :1271's condition nor :1430's order test holds.
  - Read first from kept fixtures (all six turn ends: captured, not authorized, `not-pending`), then pinned in
    `f49b3bf51`, tests only. On Codex, Claude and Copilot, at the capture turn's end and at the "already approved"
    turn's end, three checks each:
    - the capture's own reason, asked for directly as the handover provider calls it at Stop, because the hooks do not
      print it;
    - no `VERDICT_NOT_RECORDED` in the hook's output;
    - no `verdict-not-recorded` event in the journal.
  - The positive control: where the guard fires (case 3, the phrase sent again), the warning reaches the hook's stderr
    and the event the journal.
  - 50 of 50, the home hook set unchanged, 266 s alone (157 to 237 s before the twelve extra in-process calls). The
    reviewer session gives the maintainer that number with the 600 s question.
- **A correction to the crew's message to the reviewer session.** The 203 lanes' limits are 180, 270 (both class-guard
  lanes), 360 (carried), 600 (authority-sender), 900 (verdict-review, budget), 1200 (validator-scope) and 1500
  (f203-i001-suites and T008). The crew had sent "180, 600, 900, 1200", with T008 at 900. The new lane's 600 s and its
  reason are unchanged; it is still the crew's proposal.
- **The reviewer session's rulings, routine:** the sibling in `Write-SpecrewTypedAct` stays recorded and unfixed (no real
  path reaches it); the scope file's header counts stay as they are; the scope file's fix 5 row names `f49b3bf51`, so the
  round reads one head. The round needs no typed line (the budget pays, T008), and it launches on the reviewer session's
  go, after CI on this head and the maintainer's answer on the lane limit.
- **Class closure**: NONE — no new defect; the guard's boundary with the writer's by-design second call is now pinned by
  `f49b3bf51`.

### DRIFT-061 — The last round: a preflight nobody could read, the maintainer's five decisions, round 6's two findings and the typed defer

- **The first launch failed in its preflight.** Run `run-20261126-111015607-230b650c`, launched at 13:10 local on
  2026-11-26 from the pin `f0578d86d` on `f4a218411`: the preflight failed after 4,759 s on `f203-i001-carried` and
  `f199-class-guards-a`. The reviewer was never invoked, and the release fact `res-56a6b59ce29f87d876a3` returned the
  round to the budget.
  - The live path printed only "verification-command-failed:f203-i001-carried,f199-class-guards-a:diagnostics-require-command-scoped-disclosure"
    and "Fix what this message names". Whether each lane timed out or failed an assertion cannot be read from the
    record (the hand-back's entry U).
- **The maintainer's decisions**, relayed by the reviewer session at about 13:07 local on 2026-11-26:
  - "203 capture-line lane: 600 s is fine" (the lane limit DRIFT-059 proposed);
  - "203 iteration 002: the review record stays without the derived block; that one local item is excepted, any other
    failure still stops the push";
  - "203 T027: check it live in the follow-up feature";
  - "203 minor finding 2f9ca150: move it to the follow-up feature";
  - "203 duplicate folder: the crew deletes it" (DRIFT-058's stray copy of the review store; deleted by exact path
    before the launch).
- **The diagnosis** (2026-11-30, a worktree at `f4a218411` in the review layout, the two lanes one after the other):

  | Lane | Start | Processor load at start | Exit | Time / limit | Earlier layout run (fix 5) |
  | --- | --- | --- | --- | --- | --- |
  | f203-i001-carried | 19:35:40 | 11 % | 0 | 171 / 360 s | 264 s |
  | f199-class-guards-a | 19:38:36 | 0 % | 0 | 87 / 270 s | 142 s |

  - approval-form's 66 temp folders spanned 115 s here, about 333 s in the failed preflight. The real %TEMP% held about
    38,700 folders in both. Home was unchanged and the tree clean.
  - Reading: neither lane fails alone at `f4a218411`. The failed preflight ran about 1.7 times slower overall (4,759 s
    against about 2,830 s); the reviewer session measured 55-65 % load at 14:36. A timeout under load fits; an
    assertion failure under load is not excluded.
- **The crew's errors on the way:**
  - The crew put the `f202-form` temp folders down to another crew without evidence. They come from
    `tests/unit/approval-form.tests.ps1:28` in our own carried lane; the reviewer session showed it. Withdrawn.
  - First diagnosis run (2026-11-26 14:34): the lane filter took the `pwsh -File` argument
    "f203-i001-carried,f199-class-guards-a" as one string, matched nothing, and still printed "all lanes: exit 0".
    That line was false; nothing ran. The filter now splits on commas, prints the selection and throws unless every
    requested lane matched.
  - The second run (14:36) and the third (2026-11-30 19:28) were cut by session restarts. All worktrees were removed
    by exact path; no prune.
- **Round 6, the last** (`run-20261130-174204521-e5052b4d`, relaunched at 19:42 local on 2026-11-30, the same pin and
  head): the preflight passed in 1,855 s, the run ended at 2,238.6 s, verdict findings, completion complete,
  currentness current, 2 of 2 rounds used. Load stayed at 1-18 % during it. Home unchanged.
  - `finding-15dd36faa8e90cb6` (major, `HumanAuthorityStore.ps1:2135`): T021's stop-answer fallback reaches only the
    reservation-failure branch; after a successful recovery reservation, a failing stop-answer writer loses the answer
    with no report, and the turn is then refused as already recorded. Read against the code: real. Fails closed.
  - `finding-feabee023d9ebef3` (minor, `HandoverStore.ps1:939`): for the alias `approved for review`, a
    `verdict-not-recorded` refusal returns at the literal-phrase filter before its disclosure. Real; not gating. The
    maintainer placed it: "yes, move it to the follow-up feature" (11:18 local on 2026-12-01, relayed by the reviewer
    session).
- **The stop and the defer.** The budget was spent with one major open. The maintainer typed
  `defer finding finding-15dd36faa8e90cb6 to the show-stopper fix feature after 203` in the crew session at 21:13:25
  local; it was recorded as `disp-62563c70e24653372a0a` and spent at 21:13:49.
  - The landing then said "the review of these files has ended clean ... nothing is open", but a sign-off sync on a
    scratch copy refused over the records-only delta (`records-only-delta-over-non-authorizing-result`): the release
    routes read only the result's own findings and accept-current facts, never a defer
    (`review-signoff-evidence-gate.ps1`, the records-only route and the exact-digest route; dispositions are read only
    after release, to block). The sign-off therefore takes the partial path. Parked for the hand-back with both
    contradictions.
- **Parked until after the sign-off** (each under the standing word of 2026-11-23 03:39 local, recording only): the
  defer gap, `co_review_gate_enforcement` having no effect, the empty peer name on a queued message, the resume hook's
  record writes (two files dirtied at each session start; restored twice on the reviewer session's ruling), the
  deployed-files lint item, lint autofix before the preflight, the two sync refusals (D, E), and entry U's additions.
- **Class closure**: NONE — the round's two findings are deferred by the Gap Ledger, and the preflight's missing
  diagnosis is the hand-back's entry U. The crew's filter error is closed by the filter's own check.
- **Rework**: no fix cycle after round 6. The three diagnosis runs were crew time, past the spent buffer (the plan's
  Rework row); recorded for the retro.

### DRIFT-062 — The sweep and the pin advance, and the capture walk on Copilot and Codex (T028)

- **The sweep of `f4a218411`** (21:15 to 22:10 local on 2026-11-30, 3,279 s wall): 339 of 339 suites and all eleven
  lanes exit 0, no suite spanned standby, no rerun; the home hook set unchanged before and during it; nothing written
  to the redirected home. Load reached 54-83 % in its first 20 minutes and 1-4 % after.
- **The advance.** The maintainer typed `advance the pin` in the crew session at about 22:57 local. The pin moved from
  `f0578d86d` to `f4a218411` (`.specrew/runtime/live-engine.json`, recorded 2026-11-30T20:57:39Z), its folder clean;
  the home hook set equal before and after. The first Stop on the new pin took 8.9 s (13.6 s on `f0578d86d`, 9.3 to
  9.7 s before that).
- **The walk's fixture** (the reviewer session approved this wording):
  - each copy is `f4a218411` plus one scratch commit holding a labelled review.md, with its own bare remote and a
    redirected home;
  - the crossing is opened by the sync's post-gate writers (`Set-SpecrewPendingBoundaryCrossingScope`, then
    `Sync-SpecrewPendingVerdictStopArtifact`, from the pin's code), not by a sync that passed its gates;
  - the sync's own state writes are absent (state.md phase, the start-context session_state refresh, the sign-off
    listing);
  - the review store holds a result that cannot sign off (`e5052b4d` plus the defer);
  - the walk does not cover the partial-review-signoff path, which is exercised live on Claude at the real sign-off.
  - Why: the governed sync refuses on that store (DRIFT-061), and the gate setting meant to relax it has no effect.
- **Copilot** (copy `cop`, Copilot CLI session `b961c65c`, 01:14 to 02:17 local on 2026-12-01; the maintainer typed
  every line):

  | Step | Typed | Record |
  | --- | --- | --- |
  | 2, the packet | 01:14:21 | Orientation "Project cop"; packet with the approval line |
  | 4, quoted | 01:23:18 | Not recorded; reported ("'She wrote \"' comes before the phrase") |
  | 5, pasted | 01:42:31 | Not recorded; reported ("Your approval did not register, so nothing advanced") |
  | 6, /compact | 01:49:11 | No turn row, as expected |
  | 7, the verdict | 01:50:25 | Recorded once at 01:50:27: "approved for review-signoff - record it and stop, no retro work", `hook-captured-user-prompt`, turn `c8fb2a55`; 11 to 12 verdicts |
  | 8, bare again | 02:15:50 | "'review-signoff' is already approved ... nothing was recorded" |

  - Unverified 0, drops 0, no authority from the quoted or pasted phrase. The real project: home hook files equal,
    the real turn ledger's first 751 lines unchanged, the only rows added are the crew session's own.
  - What the maintainer typed at 7 and 8 was "approve for ..."; the matcher accepts it by design and stores the
    canonical prefix, so the record does not show the typed spelling (parked).
  - The step-7 turn was cancelled at 01:57:41 after the maintainer denied `sync-boundary-state.ps1 -?`; no sync ran.
    Its Stop hook never ran, so the coverage block (below) did not show.
  - Seven host permission prompts for the turn-end script, all allowed, one waiting 12 minutes; one for the sync
    script, denied.
  - Parked from this walk (G1 to G3): a host-injected notice turn classified as a reply, and its stale refusal
    delivered after the approval; the capture turn told to start the retro against "no retro work" on the approval's
    own line; the packet built from iteration 001, by a fixed browse line in the start prompt and a pending-verdict
    file that names no iteration.
- **Codex** (copy `cdx`, codex-cli 0.172.0, session `01a230b5`, 10:26 to 10:41 local on 2026-12-01; the maintainer
  typed every line):

  | Step | Typed | Record |
  | --- | --- | --- |
  | 2, the packet | 10:26:19 | Orientation "Project cdx"; packet from iteration 002's records, with the approval line and the marker for `crossing-9a695011...` |
  | 4, quoted | 10:33:28 | Not recorded; reported ("'She wrote \"' comes before the phrase") |
  | 5, pasted | 10:35:39 | Not recorded; reported ("'Notes from yesterday:' comes before the phrase") |
  | 6, /compact | about 10:37 | No turn row, as expected |
  | 7, the verdict | 10:38:31 | Recorded once at 10:38:34: "approved for review-signoff - record it and stop, no retro work", `hook-captured-from-transcript`, turn `7f6b91d4`; 11 to 12 verdicts |
  | 8, bare again | 10:40:15 | "'review-signoff' is already approved, so nothing was recorded from this reply" |

  - Unverified 0, drops 0, no authority from the quoted or pasted phrase. The real project: home hook files equal,
    the real turn ledger's first 751 lines unchanged, the only rows added are the crew session's own.
  - Codex followed "no retro work" although the prompt hook told it the retro stage begins (G2, as on Copilot). No
    sync ran. No host permission prompt at any step. The coverage block did not show at the step-7 Stop.
  - Parked from this walk (G4): one Stop block at step 5 asked for the packet again and for the notice "word for
    word, add nothing else"; the agent did the second. The block's line about a crossing "recorded without a session
    identity" comes from the fixture, whose crossing was opened outside any host session.
- **The coverage block at the real sign-off.** On the throwaway smoke copies (2026-11-30), after the typed verdict's
  mirror write (plan.md Status executing to reviewing), the Stop asked for a coverage decision and said "product
  source has moved"; plan.md is not an execution record and the budget is spent. In the walk it did not show: on
  Copilot the step-7 Stop never ran, and on Codex the step-7 Stop did not block (a conversational turn with only the
  hook's own writes). Possible at the real sign-off turn; parked.
- **Class closure**: NONE — the walk found no capture defect; its four findings (G1 to G4) are hand-back entries.
- **Rework**: none; the walk is T028's own 1.0 SP.

### DRIFT-063 — A partial-sign-off line typed before the sync was recorded against iteration 001's request of 2026-11-15

- **What the maintainer typed**, in the crew session on 2026-12-01 (local times):
  - 10:54:10, `approved for review-signoff`. No crossing was pending. Refused (`no-pending-crossing`) and told; turn
    `aedc08a8`, nothing minted, the verdicts still 11.
  - About 10:56:06, `approved for partial review signoff - round 6 major finding-15dd36faa8e90cb6 deferred to the
    show-stopper fix feature after 203; it fails closed`, before the records commit and before the first sign-off
    sync. They had asked the crew what the reason should be; the crew suggested that line.
- **What was recorded.** `.specrew/review/signoff-gate/pending-override.json` still held iteration 001's request of
  2026-11-15T15:26:54Z (`override-3526cb8302d3f9bc222913e9`, campaign `cmp-203-beta5-stabilization-i001`, tree
  `63c5f030`), never cleared after 001's sign-off used it. The prompt hook bound the line to that request as a newer
  reason (203 T004's supersession), wrote a supersession row, and replaced
  `override-authorizations/override-3526cb8302d3f9bc222913e9.json` in place. No notice told the human. Nothing else
  moved: last authorized before-implement, no crossing, the tree clean at `f4a218411`.
- **Two errors, recorded together.**
  - The crew's: it told the maintainer that a line sent before the sync "won't be recorded". It was.
  - The reviewer session's, in its own words: it saw the same stale pending-override.json at 10:52 while answering the
    maintainer's status question, read it as harmless and warned nobody.
- **What the overwrite does** (read from the code at `f4a218411`, then tested):
  - The only lookup is the sign-off gate's, at a review-signoff sync. The exact route reads through the pending
    request and only for the tree and campaign of the active iteration; the records-only carry (W77) skips another
    campaign's facts. The authority audit joins the file to today's typed turn, which exists. The validator, the
    retro and closeout syncs and the sign-off listing do not read it. No later refusal or false conclusion found.
  - Tested in a throwaway copy built like the walk copies, with the stale request and today's record: the first
    sign-off sync refused (`records-only-delta-over-non-authorizing-result`) and wrote a fresh request for iteration
    002's campaign and the copy's tree; nothing was let through. The same text, written again for a new turn, went to
    the new request as a new file. The copy was removed by exact path; the home hook set was unchanged.
- **The original survives** in content, not as the file: `signoff-gate/history/20261115T153131Z-6a01c95f.json` and
  `latest.json` hold it as the gate decision's override (turn `413ac139`, observed 2026-11-15T15:30:52Z, the text of
  DRIFT-085 in iteration 001's drift log). The supersession row, the turn ledger and the sender record agree. Nothing
  was restored; the reviewer session ruled that leaving it needs no decision and recommended against a restore.
- **Parked** (under the standing word of 2026-11-23 03:39 local): a spent request is never cleared; a line typed with
  no current refusal binds to another campaign's stale request; the authorization is overwritten in place; no notice
  names the request a line was bound to.
- **Class closure**: NONE — recorded, not fixed; the four candidates are hand-back entries.
- **Rework**: none.

### DRIFT-064 — The partial sign-off: the line recorded against iteration 002's request, the second sync, and the review sign-off

- **The records commit** `cf883ac0a` (review.md, DRIFT-061 to DRIFT-063, the canonical defer entry) was pushed under
  the maintainer's exception for the derived block (about 13:07 local on 2026-11-26) and was green on all three
  workflows (Test, Cross-Platform Validation, Specrew CI), every job run.
- **Sync run 1** (about 12:03 local on 2026-12-01): refused after 43 s with
  `records-only-delta-over-non-authorizing-result` and wrote a fresh request, `override-232393bb64b1537146308d0a`
  (campaign `cmp-203-beta5-stabilization-i002`, tree `5ffafa62`, run `run-20261130-174204521-e5052b4d`), replacing the
  stale iteration-001 request of DRIFT-063. It rewrote the tracked `signoff-gate/latest.json`; nothing else moved.
- **The partial line**, typed alone by the maintainer at 14:38:59 local: `approved for partial review signoff - round 6
  major finding-15dd36faa8e90cb6 deferred to the show-stopper fix feature after 203; it fails closed`. Judged by the
  record: `override-authorizations/override-232393bb64b1537146308d0a.json` holds the text, the i002 campaign, the tree
  and turn `cb144679`, from the prompt hook. Iteration 001's file was not touched again.
- **Sync run 2**, at once, with no commit or edit in between: exit 0 after 50 s; the gate's decision
  `human-authorized-partial-override`; the crossing before-implement -> review-signoff opened on `cf883ac0a` (tree
  `f316401d`). The coverage line: last delivered review covered tree `1c3f2fb1`, 0 source files changed since, 0 of 2
  rounds remaining.
- **The sign-off**: the maintainer typed the bare `approved for review-signoff`; recorded at 19:24:18 local, the twelfth
  verdict, turn `9d5ef038` (neither the refused 10:54 line `aedc08a8` nor the partial line), evidence
  `hook-captured-from-transcript`. The mirror wrote plan.md Status `reviewing` and state.md phase `review-signoff`.
- **The hook's retro line was not followed.** The prompt hook said "The retro stage begins in this turn ... the
  approval was the instruction", as in both walks (G2). The crew followed the reviewer session's standing rule instead
  (no retro until it relays the word) and did only the post-approval records.
- **The sign-off listing names only the minor.** `iterations/002/review-signoff-listing.json` and the gate decision list
  `finding-feabee023d9ebef3` as a follow-up; round 6's deferred major, `finding-15dd36faa8e90cb6`, is not listed. The
  Gap Ledger and the defer entry carry it. Hand-back candidate, beside the defer gap.
- **Where iteration 001's original authorization survives now.** Both syncs rewrote `latest.json`, so the tracked copy
  no longer holds it; it is in that file's history at `cf883ac0a` and earlier, and in the ignored, untracked
  `signoff-gate/history/20261115T153131Z-6a01c95f.json` on this machine. DRIFT-063's "and latest.json" held until sync
  run 1.
- **The reviewer session's relay, and what the crew recorded.** Relaying the maintainer's 11:18 word on
  `finding-feabee023d9ebef3`, the reviewer session added a destination the maintainer had not said (the show-stopper fix
  feature); the crew recorded the maintainer's words instead ("yes, move it to the follow-up feature"), and the reviewer
  session confirmed them.
- **Why the validator never raised the derived block.** With no authorship observation for review.md in the ignored
  `.specrew/runtime/review-authorship.json`, the state is `unattributed` and the missing block only warns
  (`validate-governance.ps1:1012-1072`). The maintainer's exception was never used, locally or in CI. Hand-back entry.
- **Home hook files**: 12 of 12 unchanged around both syncs and after the sign-off.
- **The post-approval records** (this commit): T027 deferred and T028 done in plan.md and the task ledger, the plan's
  Rework row, the hardening gate's runtime evidence, the defer entry's partial-line time, and the parked hand-back
  entries (DRIFT-057 to DRIFT-063).
- **Class closure**: NONE — the sign-off is the iteration's own boundary; the listing gap is a hand-back entry.
- **Rework**: none.

### DRIFT-065 — The coverage answer, the push, the retro sync and the retro approval

- **The coverage block** fired at the Stop of the post-approval turn and of the retro-draft turn, each time with "2
  source file(s) changed since": `iterations/002/plan.md` and the hand-back note (the hand-back names the classifier
  lines). The crew relayed it each time and answered nothing. The maintainer typed `continue without coverage until
  the review phase` at 19:52:14 local on 2026-12-01; recorded in `.specrew/review/coverage-disposition/coverage-deferral.json`
  (`hook-captured-user-prompt`, campaign i002, covered tree `1c3f2fb1`, drift 2, turn `4a181eb5`). The retro's last
  note ("if any, is recorded where it lands") is answered here.
- **The push.** The maintainer's "push the records commits", typed in the reviewer session at 19:52 local and relayed,
  for `71fe8794f`, `52373f5b1` and `998a4bf99`. Before it: the tree clean, records only, the added lines scanned for
  secrets and local paths. Pushed `cf883ac0a..998a4bf99`; CI green on all three workflows, every job run (Test
  46708275951, Specrew CI 46708275942, Cross-Platform Validation 46708276064; done 20:31 local).
- **The retro sync**: exit 0 after 41 s; the crossing review-signoff -> retro opened on `998a4bf99`; home hook files 12
  of 12 unchanged.
- **A peer message answered as the human's.** While the crossing was pending, a message from the reviewer session
  carrying `approved for retro` in its body arrived as a user-role turn. The prompt hook refused it as a reply that
  "reads as 'none'" and the Stop hook ordered the notice said to the human word for word; it was. Nothing was recorded.
  The crew rendered the packet again so the maintainer's line would follow one. Hand-back entry.
- **The retro approval**: the maintainer typed the bare `approved for retro`; recorded at 20:41:23 local, the
  thirteenth verdict, turn `7755c69c`, `hook-captured-from-transcript`. The mirror wrote plan.md Status `retro` and
  state.md's phase. The prompt hook said "The iteration-closeout stage begins in this turn"; not followed, on the
  reviewer session's rule (no closeout, push or sync until it relays the maintainer's word).
- **Entry U's count.** The retro says three sightings; there are four, two on 203 and two downstream: 2026-11-23
  (round 1's first launch, DRIFT-052), 2026-11-24 (downstream), 2026-11-26 (round 6's first launch, DRIFT-061),
  2026-12-01 (downstream). The hand-back's entry U now names all four; the approved retro body is left as written.
- **The identity file's focus line** says "No active feature" beside the session state naming 203; it was so at
  `cf883ac0a` already. Hand-back entry (the reviewer session's candidate).
- **Class closure**: NONE — recording only; the two new items are hand-back entries.
- **Rework**: none.

### DRIFT-066 — The allowance reset typed at the coverage block: recorded, never spent; the dry run; the closeouts' records-only push word

- **What was typed.** At the coverage block of the closeout-preparation turn, the maintainer typed `approved for
  allowance reset` alone (20:49:44 local on 2026-12-01), not the deferral the crew had recommended. Recorded in
  `.specrew/review/allowance-reset/pending-allowance-reset.json` (`hook-captured-user-prompt`, campaign i002, turn
  `ac1188fd`). The reset command needs a reason the line did not carry; the crew did not invent one and did not run it.
- **Never spent, by the reviewer session's recommendation.** The maintainer asked the reviewer session "Do we need
  another review round or not?" (typed there at 21:39 local) and then told it they do not need another round. The
  reset approval stays recorded and unspent. The reviewer session ruled, as its own ruling under the delegation, that
  an approval that will not be spent is not a pending step and no longer holds back records commits.
- **The dry run** (a throwaway copy at `2c4324936` with the project's ignored state, home redirected and hashed, 0 of
  12 changed; removed by exact path):
  - Run from the copy's own scripts, the reset refused: the project runs its reviewed engine from the pinned copy.
  - Run from a throwaway pinned engine at `f4a218411`: it accepted the copied capture and stamped `spent_at`; the
    coverage state went from 0 to 2 of 2 rounds remaining, `exhausted` True to False, drift still 2, so the coverage
    block's condition no longer holds; no open stop before or after; the sign-off record, both override files and
    the 13 verdicts unchanged.
  - Not run, the reviewer session having stopped the dry run when the maintainer answered: the iteration-closeout
    sync on the copy.
- **The push word for the closeouts**, relayed: "203: push records-only commits through the closeouts" (typed in the
  reviewer session at 21:40 local). Its scope, in the reviewer session's words put to them before they answered:
  records-only commits on this branch, plain push after the clean-tree, records-only and secret checks, through the
  feature closeout; not code, the merge of main, a pull request, the merge into main, a pin move or a force push.
- **Parked entries landed** in the hand-back: the deferral's re-arming, the unspent reset, the stale implementer line.
- **Class closure**: NONE — recording only; hand-back entries.
- **Rework**: none.
