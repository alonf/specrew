# Implementation Plan: show-stopper fixes

**Feature**: 207-show-stopper-fixes
**Branch**: `207-show-stopper-fixes` (from main at `52d8c3ef1`) | **Date**: 2026-12-05
**Spec**: `specs/207-show-stopper-fixes/spec.md`
**Inputs**:

- spec.md, approved for specify (2026-12-03) and for clarify (2026-12-04) by the maintainer's typed verdicts, with
  Amendment 1 (2026-12-05, "take all seven"), which this plan's verdict approves;
- `iterations/001/design-analysis.md`: Option B, the maintainer's design decision of 2026-12-04 (decision
  `i001-design-option`, commit `1f9136202`), with the reviewer session's twelve answers;
- `workshop/` (the product grounding, nine lens records, the scope evidence with entries E01 to E46);
- `implementation-rules.yml` (feature 203's rules carried, ten custom rules, reviewer codex);
- the quality profile resolved at before-plan, with the reviewer session's additions (below).

## Summary

Feature 207 fixes the problems that stop or mislead a project on the released version and Specrew's own crews: hook
commands Windows refuses, a lint step that cannot start or refuses on files the project may not edit, session start
rewriting iteration state, validator deadlocks at sign-off, retro and closeout, refusals that cannot be acted on,
typed lines bound to the wrong record, notices about text the human never typed, and the absence of one line that
tells the human where they are and what to type next.

Every fix is made in the module that owns the behaviour (Option B), test first, one bug per fix commit. Three facts
several consumers read are held once: the paths the lint step leaves alone, the measured hook-command bound, and the
rule that reading task progress writes nothing. Nothing is migrated; stored records are read tolerantly.

**Capacity is the decision this plan asks for alongside the approval** (see Capacity and Iterations): the scope is
81 points against a cap of 20 per iteration, so it needs five iterations, not four, and iteration 1 must shrink from
27.5 to 20.0 points.

## Technical Context

- **Language/Version**: PowerShell 7.x on Windows, Linux and macOS; Markdown, YAML and JSON records; GitHub Actions
  YAML for CI.
- **Primary Dependencies**: none new (`use-existing-no-new-dependency`): git, Pester, the lint tool already used
  (markdownlint through Node), PSScriptAnalyzer in CI.
- **Storage**: the existing files: the task ledger and `plan.md`, `state.md`, the review campaign and sign-off
  stores, the decisions log, the feature-claims file. No database; no migration.
- **Testing**: Pester, red first through the shipped entry points; tests that reach the updater, init, start, the
  hooks command or the deployer run with a private home; npm is never called against the real cache.
- **Target Platform**: the Specrew module and its hooks on Claude Code, Codex, Copilot, Cursor and Antigravity.
- **Performance Goals**: none new; the lint step's batching keeps its run time within seconds of today's.
- **Constraints**: the maintainer's home hook files never change; the installed module's start, update and init are
  never run in this worktree; hooks here run the pinned engine at `52d8c3ef1`.
- **Scale/Scope**: 49 requirements before the amendment and 8 after it (FR-001 to FR-057), entries E01 to E46.

## Architecture

The existing structure is kept (architecture-core): host hooks, a dispatcher, providers and stores, governed
commands. Component-to-file anchors for iteration 1 (scripts under `extensions/specrew-speckit` change with their
`.specify` mirror and its hash record in the same commit):

| Component | Files | Entries |
| --- | --- | --- |
| Update path (hook deployer) | `scripts/internal/deploy-refocus-hooks.ps1` and its `extensions` and `.specify` copies (`Install-ProjectHookLauncher`, the entry replacement) | E01, E36 |
| Hook-command bound | `hosts/claude/host.psd1` (one recorded value: bound, measured version, date, margin) | E01 |
| Hook health check | `scripts/internal/specrew-hook-health.ps1` | E01, E32, E36 |
| Lint step | `extensions/specrew-speckit/scripts/shared-governance.ps1` (`Invoke-MarkdownLintAutoFix`, `Get-ChangedMarkdownFiles`), `scripts/internal/sync-boundary-state.ps1` (`Invoke-PreBoundaryMarkdownLintGate`) | E05, E20, E44 |
| Working-tree check | `scripts/internal/gate-preflight.ps1` | E20 |
| Task progress | `scripts/internal/task-progress.ps1`, `scripts/internal/coordinator-resume.ps1`, `scripts/internal/sync-boundary-state.ps1` (the progress check's exemptions, the reserved-name message) | E13 |
| Verification plan | `.specrew/verification-plan.json`, `.specrew/verification-plan.signoff-lanes.json` | E03, E04 |
| Sealed-iteration test | `tests/integration/self-repo-review-integrity.tests.ps1`, `tests/support/test-census.ps1` | E02 |

Iteration 2 adds the managed-path set (`shared-governance.ps1`, with a parity test against
`Get-ContinuousCoReviewMachineryPaths`), the workshop skill and templates, and the validator and refusal texts; their
anchors are written at iteration 2's design analysis.

## Capacity and Iterations

`.specrew/iteration-config.yml` sets `capacity_per_iteration: 20` story points with `overcommit_threshold: 1.0`, and
its header records the project's position: when a slice exceeds 20, split the iteration, do not raise the cap.

**The arithmetic.** The scope after Amendment 1 is 81.0 points (E35, 1 point, is already spent: the first records
commit). Against a cap of 20, that is at least 81 / 20 = 4.05, so **five iterations**. The split approved at specify
and amended on 2026-12-05 does not fit:

| Iteration | As amended | Cap | Over by |
| --- | --- | --- | --- |
| 1 | 27.5 | 20 | 7.5 |
| 2 | 21.0 | 20 | 1.0 |
| 3 | 22.5 | 20 | 2.5 |
| 4 | 10.0 | 20 | — |
| Total | 81.0 | 80 | 1.0 over four caps |

Feature 203's retro also prices review rework at about 2 points per round for authority code, outside the planned
tasks; at 2 to 3 rounds an iteration that is planned at 20.0 overruns to about 24 to 26 in practice.

**Proposed: five iterations, none over 20.** Each line lists its entries with their points.

- **Iteration 1, 20.0 — Windows limits, the lint step's launch, our own checks, session start.** E35 1 (spent), E02 2,
  E03 1, E04 2, E13 4, E01 3.5, E36 0.5, E05 2, E20 2, E44 2.
- **Iteration 2, 19.5 — task state, refusal texts, the workshop and templates.** E06 2, E12 1, E23 1, E37 1, E38 0.5,
  E45 1, E46 1, E47 1, E07 4, E16 1, E14 2, E22 2, E09 2. E47 joined by Amendment 2 (the maintainer's "add E47 to
  iteration 2", 00:57 local on 2026-12-06, relayed).
- **Iteration 3, 17.0 — the validator deadlocks and typed lines.** E08 3, E10 3, E11 2, E21 2, E15 2, E17 2, E18 1,
  E33 2.
- **Iteration 4, 18.0 — notices, the reviewer authorization, leading the human in a later iteration.** E19 2, E24 2,
  E26 1, E27 2, E28 1, E42 3, E40 2, E41 2, E43 3.
- **Iteration 5, 7.5 — the display items and the acceptance replay.** E34 3, E25 1, E29 1, E30 1, E31 1, E39 0.5.
- **Total**: 82.0 (Amendment 2).

E43 (the one line that says where the human is, what happens next and what to type) sits in iteration 4, beside E40
and E41, which are about the same moment: a later iteration starting. It answers the maintainer's own words on the
downstream project, "Something is wrong with the process, SPecrew should lead me and tell me what to do in each
stage". This ordering is the reviewer session's, under the maintainer's delegation, in its message of 23:29:50 local
on 2026-12-05; it moves no point.

What moves out of iteration 1 compared with the amended split: E06, E12, E23, E37, E38, E45 and E46 (7.5 points).
They are text and template fixes and one exclusion that do not block this feature's own work, and they stay under the
same design option (Option B), so the design decision is not reopened; iteration 1's design analysis keeps its
answers for them and iteration 2's design analysis takes them up. E44 stays with E20 because they change the same
function. The first task stays first (E02).

**The alternative** is the split as amended (27.5, 21.0, 22.5, 10.0), which exceeds the cap in three iterations and
needs a cap override recorded in `.specrew/iteration-config.yml`, as the project's history records four times before
(each reverted at closeout). The crew recommends the five-iteration split. The choice is the maintainer's, in their
verdict on this plan.

### Amendment 3 (2026-12-26): Iteration 2 Re-Sorted for Beta45

Iteration 1 closed on 2026-12-25 at 21.0 actual task points. By the maintainer's decisions of 2026-12-26 (spec.md,
Amendment 3), beta45 is a short release and iteration 2 is no longer the list above. It is:

- **Iteration 2, 21.25 of 21.25 — the blockers beta44 met on real projects, the walk, and the UTC rule on the authority
  path.** E221 0.5, E220 2, D-8 with D-10 1.5, D-5 1.5, E219 1, E216 1.5, D-1 0.5, D-6 with E16 1, E218 1 (nine fix
  tasks, 10.5), the closeout guidance text 0.25 (FR-071, shown for the maintainer's verdict with the plan), and
  the state-line fix 0.5 (FR-072, a stop the iteration's own work met, by the maintainer's decision of
  2026-12-27); the
  walk in two layers with its older-beta variant 7.0; the release text 0.5; the maintainer's UTC rule (FR-070) on
  the authority and hook path 1.5 and its proof 1.0. The tasks are in `iterations/002/plan.md`.
- **The real-host driver is not this feature's**: by the maintainer's words of 21:45 local on 2026-12-26 ("yes, CI
  speed crew builds the driver", relayed), the CI speed crew builds it as its own work item. This feature writes
  the human's lines and the expectations for its fixes and runs them on the release candidate. In beta45 the
  real-host layer is Claude Code on Windows with a scripted model.
- **Moved after iteration 2 to make room for the UTC rule**: E217 0.5, D-4 with E09 0.5, D-2 with E11 0.5, E33 0.5,
  and the UTC rule for the rest of the code 1.0.
- **The size is the maintainer's decision**: asked how large iteration 2 may be, they chose "21 points
  (Recommended)" over "Stay at 20" and "24 points, everything" (the reviewer session's question dialog, answer
  read at 14:20 local on 2026-12-26, relayed; the words are in spec.md, Amendment 3). It covers iteration 2 only.
  On 2026-12-27 they raised it to 21.25 for the state-line fix (spec.md, the seventh decision).
- **Only if the walk meets them, each by the maintainer's decision at that time**: E08, E10, E41, E42 and E134.
- **After iteration 2**: every other entry of the earlier iterations 2 to 5, the two major findings of round 17, and
  E136, E132, E137 and E135 (still before 0.40.0 stable). They belong to the release after beta45. Whether that is a
  later iteration of this feature or another feature is not decided, so this plan gives no point total for it.

The condition that goes with iteration 2's review budget: after its plan verdict nothing joins the iteration except
a stop the walk itself meets, each by the maintainer's decision.

### Amendment 4 (2026-12-31): Iteration 3 Is Beta46

Iteration 2 closed on 2026-12-30 at 24.95 actual task points of a cap of 25.5; the cap is back at 20. By the
maintainer's decisions of 2026-12-30 and 2026-12-31 (spec.md, Amendment 4), the release after beta45 is iteration 3
of this feature, and it is no longer the list in the table above. It is:

- **Iteration 3, 15.25 of 20 — a review that ends, and the small items iteration 2 left.** Proposal 224 at 12.25:
  the sign-off after a round with nothing new 0.5; the reviewer told what the human decided, and a decision that
  keeps while the place is unchanged 4.0; what the sign-off leaves behind named in the packet, the listing and the
  retro 0.75; fix forward 4.5 with the recorded fix 0.5; the slice that carries fixes and deferrals into the next
  iteration's review 1.5; three real-host walk cases 0.5. Around it: the release-check test repair 0.25, the lane
  split 0.5, the derived block's check (B5F-049) 0.5, the fix for the finding deferred at iteration 2's sign-off
  0.5, the two rules about the verdict line 0.5, the review command's exit code 0.25, and the tests that pass
  without judging anything 0.5. The tasks are in `iterations/003/plan.md`.
- **18.0 of 20 since 2026-12-31**: the maintainer added two fixes for the cost of a turn (spec.md, Amendment 5):
  the hook's record of its times 0.5, a typed line acknowledged at the prompt and shown without a forced reply
  1.25, and the slow parts of the turn-end hook that need no rule change 1.0.
- **19.5 of 20 since later on 2026-12-31**: the maintainer added the rest of the slow turn end (spec.md, Amendment
  6): the stored proof of a checked typed answer holding again, with its check in one pass, 1.5; the first proof
  sooner 0.5; the prompt step's look-up 0.5. The two rules about the verdict line (0.5) and the tests that pass
  without judging anything (0.5) moved to the next beta by the same decision.
- **Planned under the cap on purpose**: iteration 002's retro asked for 16 of the 20, so that what the maintainer
  adds while the iteration runs fits. 0.75 of that 16 is free.
- **Before a release**: yes. Beta46 is cut from this iteration, so its own review runs as reviews run today.
- **The three real-host walk cases** are built by the CI speed crew; this feature writes the human's lines and what
  each case expects.
- **After iteration 3**: the second proposal (one free-form message for several decisions, and the group
  deferral, about 10 points by reading), with the two major findings of round 17; the two minor findings of
  iteration 2's first round; the journal concurrency flake; and the other entries Amendment 3 placed after
  iteration 2. This plan gives no point total for them.

The condition that goes with iteration 3's review budget: an item that arrives after the first review round goes to
the following iteration unless the maintainer says it blocks the release.

## Review budget

```yaml
iteration-001:
  rounds: 3
  host_order: [codex, copilot]
  infra_failure_cap: 2
iteration-002:
  rounds: 4
  host_order: [codex, copilot]
  infra_failure_cap: 2
iteration-003:
  rounds: 4
  host_order: [codex, copilot]
  infra_failure_cap: 2
iteration-004:
  rounds: 4
  host_order: [codex, copilot]
  infra_failure_cap: 2
iteration-005:
  rounds: 3
  host_order: [codex, copilot]
  infra_failure_cap: 2
```

**Reasoning**:

- **Rounds.** Iterations 1, 2 and 5 change hook commands, the lint step, task state and texts: one review round, one
  verification round and one spare. Iterations 3 and 4 change authority code (the sign-off gate, typed lines,
  notices), where feature 203 needed six rounds; four is the configured ceiling, with a typed reset if it is spent.
- **Hosts.** The writer is Claude, so the reviewer is a different host. Codex is first, as the maintainer chose at the
  agenda ("confirm, codex"); Copilot is the fallback. Codex's delivery of its findings in a file with an empty console
  is not an infrastructure failure.
- **infra_failure_cap: 2.** Two consecutive failures to run on one host move to the next host.
- **Iteration 2 after Amendment 3: four rounds, not three.** As re-sorted it changes authority code (the deferral
  landing, the stop-here landing, the sign-off gate, and how the stores read a time), which this section gives the
  ceiling of four. Iteration 1 used
  17 rounds against 3 planned, most of them after entries taken in while it ran; iteration 2 takes nothing in after
  its plan verdict except a stop the walk itself meets. The entries for iterations 3 to 5 above stand until the work
  after iteration 2 is planned.
- **Iteration 3 after Amendment 4: four rounds, as configured.** It changes the sign-off gate, what counts as an
  open finding and what the reviewer is told. Iteration 2 used two rounds of its four and ended with the partial
  sign-off line. Iteration 3 is before a release, so the rules it builds do not shorten its own review: a product
  change after its last round still asks for a round. The entries for iterations 4 and 5 are not planned work.

## When 207's Changes Reach the Live Hooks

This worktree's hooks run a pinned copy of the engine at `52d8c3ef1`, created on the maintainer's typed line of
2026-12-02. Feature 203 lived with the same arrangement; this plan follows its record (`specs/203-beta5-stabilization/plan.md`,
"When 203's changes reach the live hooks"):

1. **During an iteration**, fixes are committed in the worktree, with every `extensions/specrew-speckit` change synced
   to its `.specify` mirror and hash record in the same commit. The hooks keep running the pin, so an unreviewed fix
   never judges the maintainer's approvals.
2. **The governed scripts the crew runs itself** (the boundary sync, the governance check, the turn-end script) run
   from this worktree, so they run the branch's code as soon as it is committed. If one breaks mid-iteration, the crew
   runs it from the pin instead and records it.
3. **Advancing the pin** happens after an iteration's review sign-off, only on the maintainer's typed line, and only
   after a full sweep of the exact target commit.
4. **This repository's tracked hook launcher and settings** are not regenerated in this feature (the reviewer
   session's decision 11); a fresh worktree of main classes a peer session's message as typed by the human until it is
   pinned or regenerated, which the maintainer decides separately.

## Work Breakdown, Effort and Requirement-to-Test Mapping (Iteration 1, as Proposed)

| Entry | Points | Requirements | Proven by (failing test first) |
| --- | --- | --- | --- |
| E02 the sealed-iteration test | 2 | FR-044 | the rewritten suite passes on a fixture feature whose newest iteration is sealed; the census guard passes with the exclusion removed |
| E03 plan commands keep failure text | 1 | FR-027 | a lane command with a failing suite keeps its last lines in the result; the four labels describe their suites |
| E04 the inherited verification plan | 2 | FR-045 | the governance command validates the active iteration found from the session state; the preflight measured in the review layout, timeout sized from it |
| E13 session start against iteration state | 4 | FR-013, FR-014, FR-015 | a session start on an active iteration changes no tracked file; a finished iteration with differing task ids stays finished; a plan sync's phase passes its own check; an iteration with no ledger reads as "no ledger yet" |
| E01 hook commands over the Windows limit | 3.5 | FR-001 to FR-004 | the bound measured and recorded; a released-form settings file replayed through this tree's update comes out short with a working launcher and the user's hooks kept; the health check names an over-long command and an unmeasured host version; release notes drafted |
| E36 the host setting's peer rule | 0.5 | FR-005 | in the same replay, the updated setting classes a peer session's message as not typed by the human; the health check names a setting without the rule |
| E05 the lint launch | 2 | FR-006, FR-007 | more than 8,000 characters of changed paths run in batches with the same findings as one run; a launch that cannot start is named with one step; an over-long single path is named and does not loop |
| E20 the lint step's own repairs | 2 | FR-009 | repaired files that were clean before the run do not make the working-tree check refuse, and are named |
| E44 preflight-only writes nothing | 2 | FR-050 | a preflight-only sync changes no file |
| E35 the first records commit | 1 | — | spent (`704fb6dad`) |
| **Total** | **20.0** | | |

## Test Strategy

- **Red first.** Each fix is two commits: the failing test, with its red count stated, then the fix; one bug per fix
  commit; a fix that adds a report on one branch lists every branch that reaches the same writer (feature 203's
  retro).
- **Through the real entry points.** The update replay runs the real update path against a temporary project with a
  private home; the lint step runs through the boundary sync; session start runs through the bootstrap provider.
- **Home safety.** Any test that reaches the updater, init, start, the hooks command or the deployer runs with a
  private home or carries the not-a-writer line the home-isolation guard reads; the maintainer's home hook files are
  hashed before and after every sweep, lane run, round and sync.
- **Census.** Every new test file is named in a lane in the commit that creates it; this feature's suites get one
  lane in the verification plan (E04).
- **Platforms.** Path, launch and line-ending changes (E05, E01) run the Linux subset in WSL before the push; CI runs
  Windows, Linux and macOS.
- **Before a review round**: every verification-plan lane green in the review layout, the preflight time measured and
  the round's timeout sized from it.

## Phase 1 Quality Planning

The resolver returned `quality-profile.custom-composition.v1` (a bounded custom composition: no preset matched this
repository's stack).

- **Required risk dimensions**: code quality, design quality and separation of concerns, verification confidence,
  maintainability, security, robustness.
- **Not applicable to iteration 1**: concurrency correctness, resiliency, retry, idempotency and recovery. The lint
  launch's failure path adds no retry.
- **Tools** (the resolver's open unknown, answered by the crew and accepted by the reviewer session):
  PSScriptAnalyzer on changed scripts, with CI's lint job as the reference for which settings apply; markdownlint;
  Pester; the governance check on the changed scope.
- **Gates**: dead-field, anti-pattern and test-integrity (mechanical findings), stack-tooling evidence and the quality
  lens review, recorded in `iterations/001/quality/`.
- **Deferred**: hardening-gate execution beyond planning, bug-hunter lenses, quality-drift logic.

## Phase 2 Hardening and Specialist Review Planning

The hardening gate for iteration 1 (`iterations/001/quality/hardening-gate.md`) is filled before the before-implement
boundary, with these focus areas:

- **Security surface**: the host setting's origin rules (E36); the measurement launches a host only in a throwaway
  folder with no login and no credential read; the lint batches pass paths as arguments, never through a shell
  string.
- **Error handling and failure semantics**: a lint launch that cannot start, an over-long path, a project whose
  iteration has no ledger, a health check on an unmeasured host version — each reported, never silent.
- **Retry and idempotency**: not applicable; recorded with its reason.
- **Test-integrity targets**: the table above; no test passes on a fixture that cannot fail.

Lenses pre-activated: security-baseline, robustness-baseline, test-integrity, requested at the strongest available
review class.

## Constitution Check

- **Spec Authority Gate**: every entry in this plan maps to the approved spec and Amendment 1 (the requirement column
  above and the spec's traceability table).
- **Layering Gate**: changes are in the Specrew engine and its tests (the Spec Kit extension layer and
  `scripts/internal`), the verification plan (team configuration), and the workshop skill and templates (deployed
  content). No Squad change.
- **Traceability Gate**: entries to requirements above; requirements to user stories in the spec; tasks to
  requirements at the tasks stage.
- **Ownership Gate**: the crew implements; codex reviews; the reviewer session drives under the maintainer's
  delegation; the maintainer approves each boundary, push word, pin advance, pull request and merge; the spec-steward
  role owns spec integrity.
- **Capacity Gate**: story points, 20 per iteration; see Capacity and Iterations.
- **Drift/Reconciliation Gate**: the iteration drift log from plan onward, the governance check on the changed scope,
  continuous co-review within the approved budget, and CI followed by run id after every push.
- **Verification Gate**: failing tests first, the lane run in the review layout before each round, a full sweep
  before any pin advance, and the acceptance replay (FR-048) in the last iteration.

## Risks and Watch Items

- **The hook-command bound** is measured on one Claude Code version; a later version can lower it. The health check
  names a host version it was not measured on.
- **The read-only progress read** changes what one function promises; every caller is listed and covered in the same
  commit.
- **CI runner faults**: one Specrew CI run went red on a runtime crash in a multi-process test on 2026-12-04 and
  passed on the next two heads. A recurrence of the same case goes to the maintainer.
- **Rework**: authority iterations (3 and 4) carry the largest rework risk; their budget is four rounds.
- **The claims file**: this feature's entry in `.squad/active-features.yml` stays uncommitted on the maintainer's
  answer; a sync that refuses on it goes to the maintainer.

## Project Structure

### Documentation (this feature)

```text
specs/207-show-stopper-fixes/
├── spec.md                  approved, with Amendment 1
├── plan.md                  this file
├── data-model.md            the records the fixes touch
├── quickstart.md            how to try the iteration 1 fixes
├── contracts/
│   └── 207-show-stopper-fixes.md   the public surface the fixes change
├── review-diagrams.md       component and flow diagrams
├── implementation-rules.yml
├── design-decisions.json
├── gates/design-analysis-001.md
├── workshop/                the design workshop records and the scope evidence
└── iterations/001/          design analysis, lens questionnaire, state, drift log, quality
```

### Source Code (repository root)

```text
scripts/internal/                     task-progress, gate-preflight, sync-boundary-state, specrew-hook-health,
                                      deploy-refocus-hooks
extensions/specrew-speckit/scripts/   shared-governance (and the deployer copy), with .specify mirrors
hosts/claude/host.psd1                the measured hook-command bound
.specrew/verification-plan*.json      lanes and the governance command
tests/                                unit and integration suites, each named in a lane
```

## Complexity Tracking

No new component, store, dependency or framework. The one contract change in iteration 1 is the task-progress read
becoming read-only (E13), covered by listing and testing every caller.
