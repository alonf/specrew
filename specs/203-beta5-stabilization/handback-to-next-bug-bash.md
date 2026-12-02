# Hand-back from Feature 203 to the Next Bug Bash

**Written**: 2026-11-18, feature 203 iteration 002, on the reviewer session's routine ruling. **Source of the items**:
feature 206 handed 13 bug-list items to 203 by name (206's `specs/206-bug-bash/follow-up-seed.md`, "With feature 203
(13)", and `specs/206-bug-bash/iterations/001/handover-to-203.md`, HO-206-1 to HO-206-10). 206's seed is at its
closeout gate and stays as written, so this note is where the next bug bash finds what 203 gives back.

**State checked**: on 203's local tip `597c653c1` (2026-11-18). "Fixed" means fixed on the 203 branch: it reaches main
only with 203's merge.

## Handed Back (5)

None of these is fixed or planned in 203. Each line gives 206's item number and hand-over id, the reason, and its 203
finding where one exists.

- **Item 9 (HO-206-6), the macOS review-runtime fault-matrix case: the process-group membership probe failed.**
  B5F-052 (`docs/beta5-findings.md`) proposes a task for it, but no iteration 002 task covers it.
- **Item 14 (HO-206-9), `review-posix-runtime.Tests.ps1:126`: two stream drains took 360 ms against a 250 ms budget
  on macOS.** B5F-051 site 2, recorded by B5F-061. Iteration 002 puts the rest of B5F-051's timing census out of scope.
  Commit `eee6946a6` loosened another case of the same suite (lines 103 and 113), not line 126.
- **Item 27 (HO-206-10), `journal-fault-injection.tests.ps1` on macOS: concurrent Stop dispatchers exited non-zero and
  journaled nothing.** 203 records only the suite's timing sites (B5F-051 site 1, and a 1,500 ms sleep used as a
  barrier); the dispatcher failure itself has no 203 record. Its home in 203's spec (US7, SC-007) moved to the follow-up
  feature (203 T029).
  - **Sighting on Linux, 203, 2026-12-01** (recorded after iteration 002's closeout, whose drift log is sealed):
    Cross-Platform Validation run 46729461698, job 142936487943 ("Deterministic fake-provider review runtime
    (ubuntu-latest)"), on the records-only commit `177fe5d6d`; the same job passed on `998a4bf99` the same evening.
    Case (e), four writers of 1,000 appends each: every writer recorded all 1,000, no line torn, no hash missing,
    nothing in the outage buffer, no `.unhealthy` marker, and all four dispatcher pairs exited 0; but the journal held
    4,009 lines for 4,000 appends, and the health record went to `degraded` three times ("the journal lock stayed held
    past this hook fire's 1000 ms wait budget (The process cannot access the file '.../hook-output-authority.jsonl.lock'
    because it is being used by another process.)"), each followed by `recovered` within about 1 s. What the 9 extra
    lines are: not determined from the job log (they are not torn lines and not missing appends; whether they are
    repeated appends after a wait-budget failure was not shown). The suite is on no rerun-exception list; the
    maintainer's word, relayed by the reviewer session, was "203: rerun the failed job once" (22:06 local). Attempt 2,
    job 142952958318, passed: 4,000 lines for 4,000 appends, no `degraded` transition; all three workflows then
    concluded green on `177fe5d6d`.
  - **Frequency** (Cross-Platform Validation, the last 200 runs on every branch, 2026-11-12 to 2026-12-01, read from the
    job logs): case (e) failed twice. 2026-11-12, 206, `103a5e3b0`, run 43315180135, macOS: dispatcher pairs 2 to 4 did
    not exit 0 (the sighting behind this item). 2026-12-01, 203, run 46729461698, Linux: the line count and the degraded
    transitions above. The other failed fake-provider runs in that window were other suites (43981760363: the
    privileged Linux review-fault suite and the review-fault suite; 43752912089: the path-identity structural guard).
    Two sightings in 200 runs, on two platforms, with two different assertions.
- **Item 42, a one-line approval with instructions (`approved for <to> - <instructions>`) is not captured, while the
  bare phrase is.** B5F-044 fixed approvals whose instructions run onto a second line or sit inside a paste; 206's
  one-line case, journaled with an empty `leading_text`, has no 203 record and no 203 test.
- **Item 62, the campaign reviewer is told an absolute deadline but has no way to read the time.** B5F-090 says
  "candidate, not planned"; no task covers it.

## Fixed in 203 but Thinly Guarded (Test Candidates)

These are fixed on the 203 branch, but the guard is weaker than the finding. Each is a candidate for a test in the
next bug bash.

- **Item 59, the retry message says the approval is "NOT spent" while the spend record says spent.** Fixed by 203
  T008's redesign (iteration 001 DRIFT-052, item 3: per-round approvals removed, FR-010), so the two records cannot
  disagree. No test names this case.
- **Item 60, the automatic retry after a partial result is blocked by the first attempt's own pause.** Fixed by the same
  redesign: one launch per invocation and no automatic retry (`scripts/specrew-review.ps1:1375-1377`). No test names
  this case.
- **Item 58, a partial review's findings are dropped from the pause record and the packet says it "found nothing".**
  Fixed by T008 step (iii) (RED `047cd6a0e`, fix `8b98e2ef7`; iteration 001 DRIFT-052, "Partial findings"): they stay
  open until a later complete round or the human's typed defer or drop. Guarded only by the partial case of
  `tests/unit/review-loop-stops.Tests.ps1`, not by 206's sequence.
- **Item 3 (HO-206-1), `empty-result-retry.Tests.ps1` fails intermittently.** Fixed by 203 T017 (RED `7ddafa6d6`, fix
  `56ec80966`: the agent invoker waits for the child's output after it exits), guarded by
  `agent-invoker-output-drain.Tests.ps1` and 50 green runs. The cause is "likely", not proven, and no CI recurrence
  check is recorded since the fix.
- **Item 7 (HO-206-2), the Windows review-runtime job hung past its timeout and left no log.** 203 T015 made it
  diagnosable (each suite has a named 300 s limit, and the CI step its own timeout below the job's; guard
  `bounded-suite-runner.Tests.ps1`). Why the job hung is still unexplained.

## Found in 203, Candidate (Not Planned)

- **B5F-091, the task writer re-stamps a done task.** `Set-TaskStatus -Status done` on a task already done rewrites
  its `completed_at` to the time of the call and moves state.md's "Last Completed Task" back to it (iteration 002
  DRIFT-036). A done-to-done call should be a no-op, or keep the time and say so. Not a 206 item; found by 203 on
  2026-11-18.
- **Hook commands of other hosts whose missing-launcher refusal is not plain Specrew text (not covered).** 203 fixed
  Claude's generated command (guarded-project-encoded; iteration 002 DRIFT-038, `4d750cfc2`). Not covered, by host:
  - **Codex, Copilot and Cursor** (`launcher-file`) run the per-machine launcher with `pwsh -File`, so a missing
    launcher gets pwsh's own `-File` error.
  - **Antigravity's** `launcher-encoded` command (`& '<launcher>' ...` through `-EncodedCommand`) has no
    missing-launcher guard, so pwsh's error reaches the host the way Claude's throw did. Same class, separate line
    (`deploy-refocus-hooks.ps1`, the `launcher-encoded` case).

  Placement is the maintainer's, through the reviewer session; not built in 203.
- **One "new test file" lane.** Twice on 2026-11-18 a new test file passed its own batch and was then caught by a
  repository-wide guard the batch did not run: the lane-naming guard (DRIFT-035), then the home-isolation guard
  (DRIFT-040). The guards that judge test files are listed in iteration 002's DRIFT-040: lane naming, home isolation,
  the host-coupling firewall, and CI's PSScriptAnalyzer errors. A single lane that runs all four makes the miss
  impossible. Not built in 203.
- **Tests added on main before 203 merges.** Any test that calls `Add-SpecrewBoundaryAuthorization` directly with a
  captured evidence source needs a cited typed turn (`tests/support/cited-typed-turn.ps1`), because 203's FR-022
  refuses a captured verdict without one. Any test that names a hook-writing entry point (the updater, init, start, the
  hooks command or the deployer) needs a private home or a `# specrew-test-home: not-a-writer - <why>` line, because
  203's `test-home-isolation` guard requires it. Both were added to main's tests at 203's merge of main (T030, DRIFT-044).
- **For proposal 166: two home-safety rules for start-running tests.** 206's lane guard
  (`every-suite-is-named-by-a-lane.tests.ps1`: each start-running script points `SPECREW_USER_PROFILE_PATH` at a temp
  file) and 203's `test-home-isolation` (a private home or the not-a-writer line) both guard tests that run Specrew's
  entry points. They should become one rule.
- **A reviewer's authorization reference is never checked against a record (bug-bash candidate).**
  `Test-ContinuousCoReviewReviewerAuthorization` (`reviewer-authorization-gate.ps1`) treats any non-empty
  `authorization_ref` in `.specrew/reviewer-hosts.json` as an explicit authorization and never resolves it. At 203's
  second merge of main, 203's workshop hash and 205's `workshop-205-workshop-lens-order` both satisfied it (iteration
  002 DRIFT-045). Not fixed in 203. For proposal 166, the same catalog is per project and each feature's workshop
  rewrites it, so the last merge wins.
- **Main's workshop tests need a findable typed turn before 203 merges.** A workshop receipt is used only when it names
  a typed turn that can be found, whose text it matches (203 T013, B5F-066). Fixtures that write a receipt with no turn
  (`Write-SpecrewWorkshopAuthorityReceipt` without `-TurnIdentity`, or a hand-written row) are refused on 203. Two of
  205's were adapted at 203's second merge of main (iteration 002 DRIFT-046).
- **A test named only by a parked lane is never run, so a parked lane can hide a red.** On main,
  `tests/unit/closeout-records-on-approval.tests.ps1` is red (it lifts a validator rule by text, and 206's
  `Add-ValidatorStopMessage` is missing from the lift), and only the parked lane `f202-i003-suites` names it. No CI
  job, active lane or release list runs it. 203 fixed it on its branch (DRIFT-046); main keeps the red until 203 merges.
  Candidate: a guard that every parked lane's suites also run somewhere, or a CI step that runs the parked lanes.
- **An absolute wall-clock budget inside a per-push CI step.** `tests/integration/feature-018-render-budget.ps1` gives
  one dashboard render 1,500 ms. It took 2,113 ms in 203's sweep of `f30f5ea3d`, and 1,894 then 1,292 ms alone on the
  same revision; it was green in the sweep before, with the same renderer. 206 put it in Specrew CI's per-push step
  for the script suites (F-206 T015), so a slow runner can fail a push on the margin. It is already 206's bug-list item
  11 ("sits on its 1.5 s budget"). Wanted: a relative budget, a retry with the median, or its own non-blocking job
  (iteration 002 DRIFT-047).
- **The cap's refusal names the wrong requirement for a packet block.** When a boundary packet is refused three times
  in a row, the fourth Stop is released with "verdict marker still absent or wrong", whatever the packet's actual
  problem: the cap's subject falls through to that label (`specrew-conformance-provider.ps1:1972`). In 203's Linux red
  the problem was a review link, and the message pointed at the marker. Wanted: the cap names the requirement that
  blocked (iteration 002 DRIFT-048).
- **The engine writes four-slash file URLs on Linux and macOS.** Six sites build `'file:///' +` an absolute path
  (`refocus.ps1:141` and `:240`, `design-analysis-gate.ps1:1373`, `lens-applicability.ps1:490` and `:505`,
  `validate-governance.ps1:5220`), which on a POSIX path gives `file:////tmp/...`. 203's review-link reader now reads
  that form (DRIFT-048); other readers, a host's link handling and a human's click may not. Wanted: one URL writer that
  gives `file:///tmp/...` on POSIX and `file:///C:/...` on Windows.
- **A Windows sweep cannot see a Linux-only red, and a suite can reach a feature's Linux CI for the first time only
  through a merge.** `agent-led-workshop-replay` entered Specrew CI's per-push gate with 205's named steps; 203's own
  pushes never ran it on Linux, and the merge of main ran it against 203's engine there first, red (DRIFT-048). Wanted:
  a Linux run of the gate's suites before a feature's merge push, or a way to run them locally (203 used a WSL copy of
  the tree).
- **`specrew init` checks dependencies before it checks for a non-empty workspace** (`specrew-init.ps1:338`, then
  `:430`). So a machine without uv or Node never hears the more useful message, that the target folder is not empty;
  `brownfield-conflict-handling` fails that way on such a machine (iteration 002 DRIFT-048). Wanted: the workspace
  check first, or both reported together.
- **`MarkerAtomicWrite.Tests.ps1` red once on Linux under load** ("after the race the marker is a single VALID object
  (no persistent corruption)"), 3 of 3 green alone (iteration 002 DRIFT-048, WSL). If it is real and not the test, a
  marker written by concurrent writers on Linux can be left corrupt. That is session-state damage a later hook would
  read. Wanted: a run of the race under load on Linux to tell the two apart.
- **`validator-hardening-iteration2` runs 16 to 25 minutes against a 1,500 s limit.** It took 951 and 976 s in full
  sweeps, timed out at 1,500 s in the sweep of `8bd3d15ee`, and took 1,491 s alone. Each approval-reuse case takes about
  315 s and each closed-iteration case about 96 s (iteration 002 DRIFT-048). It sits in the release list only, in no
  per-push CI step. Wanted: split it by case family, or share the validator fixture runs, so that it sits well inside
  its limit. The investigation found variation, not a regression: alone, the approval-reuse cases took 189 to 317 s each
  across four runs while the closed-iteration cases held at about 95 s (B5F-094, with the per-case table).
- **A committed feature claim declines a collaborator's `specrew start`, and per-push CI meets it** (B5F-095,
  iteration 002 DRIFT-049). `project-path-resolution-regression` builds a fresh checkout as a collaborator receives it.
  On a branch whose tracked `.squad/active-features.yml` claims the feature for someone else, start declines with no
  override, so Specrew CI's Linux gate is red on 203 and would be on any feature with a committed claim. F-051 commits
  claims on purpose, 205 left its claim committed and unreleased, 206 never committed one, and main's file holds 11
  never-released claims of merged features. Wanted: the maintainer's rule on whether claims belong in the tree, and on
  whether a collaborator may start or take over a claimed feature; proposal 166's ground.
  The maintainer's decision (2026-11-22): 203's change is test-only. The suite's fixture drops its own claim, and a
  decline case pins the decline (iteration 002 DRIFT-050); the rule questions stay open.
- **A `specrew start` declined on someone else's claim writes before it declines** (B5F-096, iteration 002
  DRIFT-050). First-time setup and the skill catalog repair run before the claim check, so the decline leaves the
  checkout dirty and the profile written. The failing test for the fix, to add to `project-path-resolution-regression`'s
  decline case: snapshot every file under the claimed fixture (its `.git` folder excepted, ignored files included) and
  under the redirected home, by path and SHA-256, before the start; after the decline, assert that no path was added,
  removed or changed in either. Today it is red on 179 fixture files and the profile; on a full checkout, not measured,
  the profile, `.specrew/runtime`, the version-check cache and 12 tracked files in `.squad` and `.github` would
  plausibly remain. The message "Start declined; no active session lock was recorded." is true and reads as "nothing
  happened": proposal 166 (a declined start on someone else's claim leaves the checkout dirty) and proposal 142's
  amendment (a refusal says what state it left).
- **`project-path-resolution-regression`'s decline case reads the records, not only the code** (iteration 002
  DRIFT-050). The case claims the feature the copied `.squad/identity/now.md` names, and goes red with "the copied
  identity file names no feature, so there is nothing to claim" when it names none. It holds today: the file names
  203 on 203's branch and 206 on main. If a closeout ever leaves the identity with no feature, this per-push suite
  turns red on that state of the records, with no code change; that is the cause to look for first.
- **`project-path-resolution-regression`'s update --info case writes to the real npm cache on every run**
  (iteration 002 DRIFT-050). It runs `specrew-update.ps1 -InfoMode` with the real home, which runs
  `npm view @bradygaster/squad-cli version` with the real `.npmrc` and leaves a debug log in
  `%LOCALAPPDATA%\npm-cache\_logs`. npm's rotation then drops the oldest log. The decline case in the same suite
  redirects the home. `test-home-isolation.Tests.ps1` cannot see it: it looks for hook-writing entry points without
  `SPECREW_USER_HOME_OVERRIDE`, and never for npm, `.npmrc` or `LOCALAPPDATA`. It also passes this file twice, on its
  `not-a-writer` line and, since this change, on the decline case's own `SPECREW_USER_HOME_OVERRIDE`, which covers
  that one case and not the file. Wanted: the case's npm calls given a private cache and user config, and a guard that
  sees npm calls.

## Seen on a released install, 0.40.0-beta41

**The maintainer's decision on the next beta**, typed in the reviewer session at about 02:07 local on 2026-11-24 and
relayed: "next beta: wait for 203 to merge before starting anything - but after that continue before the beta release
to remove all show stoppers". Nothing starts before 203 merges. After the merge the 206 crew opens a fix feature for
the show stoppers; the beta is cut only after that feature merges; the maintainer confirms the exact set at that
feature's scope approval. Their earlier sentence stands (about 01:28 local): "OK, but the next beta must address the
anoying bugs we have found". 203 takes no more fixes for these.

Defects the maintainer met on a downstream project running the released 0.40.0-beta41, passed to the next bug bash
("Desktop H, I and J: pass them" and "Desktop K: pass it", typed in the reviewer session at 02:48 and 03:10 local on
2026-11-19, relayed). Each line says whether 203's merged tree (`f30f5ea3d`) still has it, from a short read; none is
fixed in 203.

- **H1. A reviewer host whose command on PATH is only an npm shim is refused at launch, after the preflight passed.**
  `Resolve-ReviewWindowsProcessLaunch` throws `runtime-command-shim-unsupported:<command>` for a `.cmd` that is not the
  one accepted PowerShell form. Two projects hit it with codex. Wanted: the preflight checks launchability, and the
  refusal names the fix (a native executable first on PATH). **Still in the merged tree: yes.** The Windows port's
  preflight checks only the job-object capability and the snapshot; the resolver runs at launch
  (`review-windows-runtime-port.ps1:164`).
- **H2. A validator message that misleads.** "plan.md status is stale: retro.md exists" reads as "the Status must be
  retro" where the engine itself advances plan.md's Status at each approval and the agent may not edit it. **Still in
  the merged tree: yes.** The text is unchanged (`validate-governance.ps1:5380`); 206's T034 exempts the pending-approval
  case but not the wording.
- **H3. The cited-run freshness rule judges a closed, sealed iteration against the live tree,** so a later commit makes
  a sealed iteration fail. The review preflight skips the rule (`SPECREW_REVIEW_PREFLIGHT`); a hand run of the validator
  does not. **Still in the merged tree: probably yes.** By a short read, the rule's only exemption is the preflight
  marker (`validate-governance.ps1:1315-1349`); not run.
- **I. A completed design workshop cannot be reopened for a scope revision.** `confirm-workshop-agenda` refuses unless
  the agenda is pending confirmation, and `repair-workshop-controller-state` throws the bare code
  `workshop-repair-only-pending-state-supported`; the only route is a new feature record. Wanted: a governed
  scope-revision path, and a refusal in plain words. **Still in the merged tree: yes**
  (`confirm-workshop-agenda.ps1:130`, `repair-workshop-controller-state.ps1:106`).
- **J1. `specrew start` crashes in a fresh worktree of a governed project.** With no start context and no saved start
  prompt, the session state comes from the identity file or the decisions log; the decisions log's state has no
  `feature_path`, and `Get-SpecrewLateBoundaryIssues` reads `$SessionState.feature_path` under strict mode ("The
  property 'feature_path' cannot be found on this object"). **Still in the merged tree: yes, by reading**
  (`session-recovery.ps1`, strict mode at :1; the decisions state, T031's reader included, carries no `feature_path`).
- **J2. A feature created in a second worktree cannot receive typed-reply receipts from the session that created
  it,** because the session's captured turns belong to the first folder; the workshop then refuses "no typed human
  reply receipt" and nothing says why. **Still in the merged tree: not checked** (it needs two worktrees).
- **K. A second feature cannot begin while another feature is open in the same folder.** The most serious of the set:
  with I and J1 it leaves no governed route for a mid-feature scope revision on the release. Wanted: `--resume-feature`
  switches the session's feature (or refuses and says why); the workshop hook resolves the feature of the open workshop
  question, not the last synced feature; a governed "park this feature, start another" step. The same assumption as
  203's T031 reader (one current feature per folder); proposal 166's ground.
  - **K1.** `specrew start --resume-feature <other>` keeps the session's old feature_ref, boundary and iteration and
    replaces only feature_path, so the start context names feature A with feature B's path; it exits 0 and says
    nothing. **Still in the merged tree: yes** (`specrew-start.ps1:3376-3386`).
  - **K2.** The prompt hook takes the open workshop question's feature from the session's feature_ref and falls back to
    the branch only when it is blank, so feature B's pre-specify question is never registered and the agenda refuses
    "Product-domain has no typed human reply receipt" with nothing naming the cause. **Still in the merged tree: yes**
    (`HandoverStore.ps1:1874`, `specrew-bootstrap-provider.ps1:707`).
  - **K3.** Only the new feature's first boundary sync moves the anchor, and it comes after the workshop that needs it.
    **Still in the merged tree: not checked separately** (it follows from K1 and K2).
  - **K4.** On the recovery prompt after a branch switch: option A re-anchors to the old feature over the
    `--resume-feature` given, option B drops the resume, and only `--recover` keeps the named feature, which then gives
    K1's mixed state. **Still in the merged tree: yes, by reading** (`Resolve-SpecrewRecoverySelection`); the no-console
    loop of the sighting is 206's fix, merged into 203.
- **L. The boundary gate's working-tree refusal** ("Desktop L: pass it", typed in the reviewer session at 04:33 local on
  2026-11-19, relayed).
  - **L1.** The refusal gives a count and no paths: "The boundary tree has 8 uncommitted product/methodology path(s);
    commit or dispose them before rendering a packet". The check classifies every path but prints none, and saves no
    per-path report. Wanted: the paths in the message, each with its class. **Still in the merged tree: yes**
    (`gate-preflight.ps1:208`; the check's evidence holds the classified records, the message does not print them).
  - **L2.** `specrew start` writes the selected host's agent files (for codex, five `.codex/agents/*.toml`, "Crew
    runtime synced") into the project, untracked and unignored, and the gate counts each as a product path, so a start
    run alone makes the next boundary sync refuse. Wanted: the start's runtime files are ignored by the project or
    classed as runtime by the gate; the Claude and Copilot hosts checked for the same. Proposal 166's ground.
    **Still in the merged tree: yes, by reading** (`specrew-start.ps1` runs `Invoke-CrewBootstrap` for the selected host
    on every launch; no ignore rule; the gate does not class host agent folders as runtime). It does not show in this
    repository only because its `.codex/agents`, `.claude/agents` and `.github/agents` are tracked.
  - **L3.** The rule that phase work is committed before a boundary sync is one line each in the coordinator
    governance text and the implementer charter, and nowhere near the sync command; the opposite rule (the engine's
    bookkeeping stays uncommitted until the verdict) is easier to remember and gets over-applied. Wanted: the sync's
    refusal says which paths are the agent's to commit and which are the engine's to leave. **Still in the merged tree:
    not checked.**
- **M. The review command** ("Desktop M: pass it", typed in the reviewer session at 21:18 local on 2026-11-19,
  relayed). M2 to M4 are the class that proposal 142's amendment addresses (every refusal names its governed repair).
  - **M1. Reviewer majors cannot gate.** The release does not ask the reviewer for a failure scenario, and the engine
    demotes any major without one ("[demoted to minor: no concrete failure scenario, so it cannot gate; reported as
    major by the reviewer]"). On two downstream projects over two weeks this was most findings of most rounds: 14 of 18
    and 12 of 14 in the latest rounds. Among them were a revoked membership's refresh token working again after the
    member was re-added, a public service identity able to read another site's sign-in secret, and a required denial
    audit that production never reaches. They were fixed because the humans read the reports, not because a gate held.
    This is the strongest downstream sighting of 206's bug-list item 61, and a reason for 203's fix to reach a release
    soon. **Still in the merged tree: no.** `d3ab3f21c` (203 T008) is in it: the prompt asks for the literal
    `Failure scenario:` clause (`reviewer-candidate-prompt.md:51`, `worktree-reviewer.ps1:1171`), and a stated scenario
    keeps its severity. The demotion of a major *without* one remains (`review-result-ingestor.ps1:193`). A question of
    its own for the next bug bash: should such a major be demoted silently at all, or returned to the reviewer?
  - **M2. `specrew review --iteration 003` from PowerShell is refused with the bare code
    `review-campaign-active-iteration-unresolved`.** PowerShell binds the bare argument as the number 3, and the
    identity check wants a string of three or more digits. Leaving the argument out, or `--iteration=003`, works. The
    same function gives a plain message for a missing feature and none for the iteration. **Still in the merged tree:
    yes** (`specrew-review.ps1:332` keeps the argument as passed; `review-authority-core.ps1:316` requires a
    `[string]` matching `^[0-9]{3,}$`; `review-campaign-orchestrator.ps1:2673` throws the bare code).
  - **M3. "allowance-exhausted" with a typed round approval captured and unspent: the output does not say that
    `--approve-round` turns it into a round.** **Still in the merged tree: no, not in this form.** 203's T008 removed
    `--approve-round` (the budget approved with the implementation pays for the rounds; `specrew-review.ps1:340`
    refuses the flag in plain words), and the allowance-exhausted text now names the typed reset reply
    (`specrew-review.ps1:1597-1604`).
  - **M4. "verification-command-failed:<id>:diagnostics-require-command-scoped-disclosure" without the derived
    diagnosis on the console** (exit code, duration, timed out or not, the environment names the plan allowed). The
    cause in that run was a test that failed only in a clean Windows checkout (a line-ending assumption), found only by
    running the command by hand. **Still in the merged tree: not checked in full.** The orchestrator builds the
    diagnosis beside the sealed reason (`review-campaign-orchestrator.ps1:495-501`) and carries it into the round's
    outcome (`:2265`, `:2437-2480`); whether it reaches the console on this path was not traced. **Seen on 203's pin
    too** (`da78b600`, 2026-11-23, round 1's first launch, iteration 002 DRIFT-052): the diagnosis reached neither the
    console nor the run's `result.json`; the failing suite was never named, and the relaunch passed.

- **N. The workshop checkpoint and the workshop repair in a later iteration** ("Desktop N: pass it", typed in the
  reviewer session at 02:28 local on 2026-11-23, relayed). In a downstream project's third iteration, the agent
  asked the human a design question and tried to save the answer with the feature-level lens checkpoint
  (`confirm-workshop-lens.ps1 -FeatureRef`). The checkpoint refused at its transition check: "The workshop plan is not
  in a state where the '<lens>' discussion can be closed. Confirm the workshop agenda first (or ask for the plan to be
  repaired) ...". The agent followed that to the repair command, which stopped on a missing version field. That
  project's feature-level `lens-applicability.json` has `workshop_intake`, `confirmation_required`, `selected`,
  `agenda`, `product_domain_record` and `workshop`, and none of `schema_version`, `agenda_contract`,
  `human_turn_contract`, `agenda_status` or `agenda_confirmation`. Nothing in the project changed, and the human's
  decision was intact. N1 to N4 are the class proposal 142's amendment (A1) addresses: a refusal names its repair and
  the state it found, and a repair says what it will discard. N5 is proposal 177's ground (the workshop skill and what
  its results feed), not proposal 140's (the reviewer's instructions). Neither script has changed on 203's branch or
  on main since feature 202, so 205's reordering of the workshop lenses did not reach them.
  - **N1. The repair crashes where it should refuse.** It runs under `Set-StrictMode -Version Latest` and reads
    `$state.schema_version` before its own contract check, so a state file without that property throws the
    language's property error, not the script's token `workshop-repair-state-contract-invalid`. A one-line check under
    the same strict mode, on an object without the property, throws `PropertyNotFoundStrict` ("The property
    'schema_version' cannot be found on this object"). The console text from the downstream run was not seen.
    **Still present on main** (`repair-workshop-controller-state.ps1:11` and `:100`).
  - **N2. Nothing says the repair is feature-wide and resets everything.** Applied, it overwrites the feature's
    `lens-applicability.json` with the canonical empty pending state (`selected`, `agenda` and `workshop` empty), and
    `discarded_workshop` lists every workshop key. Its message says "I can return only the unfinished technical agenda
    to its pre-confirmation state". It supports only schema 1.1 with `agenda_status` `pending-confirmation`, takes no
    iteration (its parameters are `-ProjectRoot` and `-FeatureRef`), and keeps only files under
    `specs/<feature>/workshop` as preserved records, so an iteration's workshop notes are outside its list. **Still
    present on main** (`:3-8`, `:56-70`, `:100-106`, `:136-154`, `:210`, `:271-273`).
  - **N3. The checkpoint's refusal recommends that repair.** For a technical lens, "Confirm the workshop agenda first
    (or ask for the plan to be repaired)" sends an agent in a later iteration to a command that would reset the
    feature's workshop state or crash. The refusal does not say which state it found or that the scope is the feature.
    A related branch already avoids this for a confirmed agenda (B4F-030, `:175-180`). This transition branch does not.
    **Still present on main** (`confirm-workshop-lens.ps1:113-125`).
  - **N4. No path for a controller file in the older shape.** A feature whose `lens-applicability.json` predates schema
    1.1 can use neither the checkpoint nor the repair, and nothing migrates it or names the cause. **Still present on
    main, by search:** the only `schema_version` check over this file in the workshop scripts is the repair's, and
    no migration of the older shape was found. Not traced in full.
  - **N5. The skill does not say plainly that the lens checkpoint is not the tool in a later iteration.** It gives the
    authority per scope (the feature-level file at intake, the iteration's at design analysis) and the Co-Design
    Record in `design-analysis.md` with `co_design: true`. Its step 7 says to close a lens with
    `confirm-workshop-lens.ps1`, which takes only `-FeatureRef` and no iteration. **Still present on main**
    (`squad-templates/skills/design-workshop.md:301-305`, `:486-488`, `:495-503`; 203's only change to this file is the
    turn-end paragraph).
- **P. Host parity: Codex as the writer reaches the gates less prepared than Claude** ("Desktop P: pass it", typed in
  the reviewer session at 02:45 local on 2026-11-23, relayed). It was seen on two downstream projects with Codex as the
  writer. The maintainer's question behind it, typed just before: "With Claude I don't have the problems we are having
  with codex, it looks like we are not enforcing the process on codex, is this a prblems of wrong hooks, oe something
  else?"
  - **The hooks are not the cause**, read by the reviewer session. The user-level Codex hook file binds SessionStart,
    UserPromptSubmit and Stop to the Specrew launcher with `-HostKind codex`. The project's runtime records show all
    three firing from Codex up to minutes before the read: hook-health markers for Codex's session start and stop,
    turn-end records, and hook-output-authority entries.
  - **The gates held on Codex every time that night:** the boundary gate's preflight (uncommitted paths, then
    `verdict-commit-durable`), the lens checkpoint's transition check, and the design-analysis pre-plan gate.
  - **Caution:** the comparison is not like for like. The crews on the maintainer's laptop run a newer pinned engine
    and have a reviewer session ruling at every step, while the downstream sessions have only the human. The fairest
    data point is the maintainer's own: one downstream project had fewer issues while Claude was its writer, on the
    same release.
  - **P1. Codex's Stop hook can only block or say nothing.** Codex's manifest lists Stop among its decision-only
    events ("Codex Stop expects JSON and only permits decision:"block"; non-blocking Stop nudges must be suppressed as
    `{}`"). Claude's output shape is `plain-or-hookSpecificOutput`, with no decision-only events. In one project's
    last 400 hook-output-authority records, Stop gave 123 "envelope" and 2 "payload". The same ratio was not counted
    for a Claude session, so this is a capability difference read in the manifest, not a measured effect. **Still
    present on main** (`hosts/codex/host.psd1:57-60`, `hosts/claude/host.psd1:72-73`; 203 does not change Codex's
    manifest).
  - **P2. The agent reads skills in parts.** The Codex sessions' own command logs show the first 85 or 90 lines of a
    skill or command file read (`Get-Content ... -TotalCount 85`), or a phrase searched with the first 13 hits taken.
    The rule missed that night, where a design agreement is recorded in a later iteration (the Co-Design Record), sits
    far past that point in the workshop skill. Claude Code loads a skill whole through its skill tool. The reviewer
    session weighs this part most. **Seen in the session logs the maintainer pasted; not traced** (this is agent
    behaviour, and the transcripts were not read).
  - **P3. No slash commands on Codex.** A skill runs only when the agent or the human calls it with the `$` prefix,
    which `specrew start --host codex` prints on the released install. **Not traced** in this tree.
  - **P4. Nothing intercepts a tool call between gates, on any host.** The deployer reports "PreToolUse dormant" for
    every host, and Claude's manifest keeps the seat empty "until the first gate-kind provider row exists".
    Enforcement is at the gates, and on Codex the agent reaches them less prepared, so the human sees more refusals.
    **Still present on main** (`scripts/internal/deploy-refocus-hooks.ps1:926` and `:996`, `hosts/claude/host.psd1:37-38`).
  - **What it suggests**, as a question for planning and not a decision: per-phase "what this phase requires next"
    text delivered by the prompt hook, which every host receives whole; and stop-time reminders carried to the next
    prompt on hosts whose Stop hook cannot carry them.
  - **Proposals.** No open proposal is about host parity.
    - Proposal 146 (refocus hooks, the Claude and Codex triad, shipped) owns the delivery channels P1 to P3 are
      about. P belongs in an amendment of it: the prompt hook carries each phase's next requirement whole, and a
      stop-time reminder that a decision-only Stop cannot show is carried to the next prompt.
    - Proposal 065 (launch-mode boundary enforcement, shipped) enforces inside the boundary skills, which refuse to
      advance. It is not what the dormant PreToolUse seat implements.
    - The tool-call intercept is proposal 180 (the PreToolUse lifecycle-entry gate), still a candidate and scoped to
      Claude Code. P4 belongs there, as a note that the seat is dormant on every host.
- **Passing findings from now on** (the maintainer, typed in the reviewer session at 03:39 local on 2026-11-23,
  relayed): "You should auto pass any finding: again: pass it". The reviewer session reads this as follows: from now on
  it passes every Specrew finding to the list that holds it, quoting these words and this time, without asking the
  maintainer per candidate. That covers recording a finding. It does not cover fixing one, a scope change, a merge or
  any approval line. F again and O below are the first two passed this way.
- **F again. A plan sync in a later iteration writes a phase label that its own state check then refuses** (a second
  sighting of 206's bug-list item 73, candidate F of 2026-11-17; passed under the 03:39 decision above).
  - What was seen: the iteration-state-truth gate refused the plan sync twice.
    - The first refusal: a file named `review-diagrams.md` sat in the iteration folder at plan time, because the agent
      had put its planning diagrams under that name.
    - After the rename, the second: "still says 'Execution has not started yet.' even though metadata says Current
      Phase='plan', Iteration Status='planning', Last Completed Task='(none)', In Progress='(none)'".
    - The repair used, on the maintainer's word in that session: delete that one sentence, with a drift entry. The
      refusal names no repair (206's item 68).
  - Why, read by the reviewer session: the store's last authorization was the previous iteration's
    iteration-closeout. So `Invoke-SpecrewIterationStateTruthGate` caps the mirror replay at `plan`, and
    `Sync-SpecrewCrossingMirrors` writes Current Phase `plan` before the check runs. The page before the sync read
    `planning`, which is exempt.
  - How this differs from the first sighting: no session-start writer was involved. The sentence was a plain bullet
    under Execution Summary, outside any managed block, and the `plan` label came from the sync itself.
  - The progress check's phase exemption lists `tasks`, `before-implement`, `planning` and `not-started`, and not `plan`.
    **Still present on main** (`scripts/internal/sync-boundary-state.ps1:953`, read by the crew; `:837` on the
    release). 203's branch changes the file elsewhere, not this line. The cap and the mirror write ahead of the check
    are **not traced** by the crew.
  - **F2. A planning diagram under a reserved file name reads as "execution has started".** The gate lists
    `review-diagrams.md` with `code-map.md`, `coverage-evidence.md`, `dashboard.md`, `dependency-report.md`,
    `reviewer-index.md` and `review.md` as evidence, and tests only that the file is present. Its refusal names the
    files ("evidence artifacts exist: ..."), but does not say that the name alone is the cause or that the name is
    reserved. **Still present on main** (`sync-boundary-state.ps1:915-923`, `:962-969`).
- **O. Specrew's deployed consumer workflows hard-code the hosted runner** (passed under the 03:39 decision above).
  - What was seen: `specrew-methodology-gate.yml` and `specrew-work-kind.yml`, as deployed into a project, say
    `runs-on: ubuntu-latest`. A private project that had used up its hosted Actions minutes for the month had both jobs
    refused before their first step ("The job was not started because recent account payments have failed or your
    spending limit needs to be increased"). Its own workflows ran on a self-hosted runner chosen through a repository
    variable.
  - The files are Specrew-deployed, so the project may not edit them, and an update would overwrite an edit. There is
    no variable or setting to choose the runner. **Still present on main** (`templates/github/workflows/
    specrew-methodology-gate.yml:20`, `specrew-work-kind.yml:22`; neither reads a variable). That an update overwrites
    an edit is **not traced** by the crew.
  - Both jobs call provider-neutral scripts already deployed in the project, so the checks could be run locally, but
    nothing tells the user that. A job that never started shows red, which reads as a failed check.
  - **Placement:** feature 182's ground. The work-kind workflow's header says GitHub Actions is the v1 wiring of a
    provider-neutral validator, and that other CI systems wire the same script. No proposal covers a configurable
    runner: the proposals that mention runners (031, 042, 087, 089, 092, 173, 205) are about other things. It is a
    candidate for the next bug bash. `tests/unit/consumer-workflow-allowlist.tests.ps1` guards these templates and
    would have to accept the change.
- **Q. The governance validator's output at a readiness check** (passed under the maintainer's 03:39 decision of
  2026-11-23). Seen at a before-implement readiness check on a downstream project.
  - **Q1. The class-closure refusal says the field is missing when only its form is wrong.** The drift entry carried
    the label as "**Class closure**" with its text after it, and named a recurrence guard, but with no colon after the
    label. The validator refused with "drift-log.md event '<id>' is missing required Class closure (name the executable
    recurrence guard, or write 'NONE — <why>')". The message does not show the form it wants,
    "**Class closure**: <text>".
    - The second sighting, on two engines: 203's own DRIFT-051 met it on this branch on 2026-11-23, where
      "**Class closure:**" with the colon inside the bold was refused.
    - **Still present on main** (`extensions/specrew-speckit/scripts/validate-governance.ps1:413`, which matches only
      `^\s*[-*]\s+\*\*Class closure\*\*:`, and `:420`, the message).
    - Proposal 142's amendment A1: a refusal names what it found and its repair.
  - **Q2. One failure under seventeen warnings.** The same run printed 17 lines of "WARN [trust-hardening]
    handoff-block-missing: Boundary commit <sha> at <boundary> has no preceding handoff evidence", one for every boundary
    commit of the feature back to its specify boundary, two closed iterations included, before the single FAIL. They
    repeat on every run and cannot be acted on for commits already made, and the one line that mattered came last.
    - The same here: every governance run on 203's branch prints three of them, for boundary commits at tasks and
      before-implement.
    - **Still present on main.** `Test-HandoffEvidenceGovernance` warns for every event in
      `.specrew/handoff-evidence.json`, with no filter for a closed or frozen iteration and no limit to the active one
      (`validate-governance.ps1:1874-2002`, the warning at `:1998`).
    - Placement: proposal 120 introduced the check (Pillar 1, FR-018), and no proposal covers warnings on closed
      history, so this is a plain item against proposal 120's check. 206's T008 rule that a frozen legacy iteration is
      judged by no check is the nearest precedent, and this check does not use it. Wanted: warn only for the active
      iteration's boundaries, and print failures before warnings, or summarise the warnings in one line.
- **R. The review pause** (passed under the maintainer's 03:39 decision of 2026-11-23). Seen in a downstream project's
  second review round. The maintainer's words about it, typed in the reviewer session at about 04:42 local: "why does
  it behave like this? I mean the stop message should tell it what to do, not to stop and ask me".
  - **R1. One human decision needs two commands, and the message names the wrong one first.** A round ended without a
    complete review, and the campaign paused ("review-round-paused:pause-decision-pending"). The pause text's
    Recommendation says to ask the human to type "approved for review round", and "Once they have typed it, run:
    specrew review --live --approve-round".
    - The human typed it, and the agent ran that command.
    - The engine answered "Round approved by the human's typed phrase ... recorded it as cmp-<...>-round-2", then
      stopped again, exit 1, with the same waiting text: round 1's pause decision was still pending.
    - Only the footer names the command that moves it, `specrew review --live --pause-choice <1|2|3>`. So the typed
      approval, which the text itself calls "the answer", does not answer the pause. A second command carrying the same
      decision is needed, and the first command the message recommends ends in a refusal-shaped stop. The agent
      stopped and went back to the human.
    - **Still present on main:** `continuous-co-review-navigator.ps1:1523-1524` ("Once they have typed it, run:
      specrew review --live --approve-round"), and `:1553-1559`, the three-way `--pause-choice` mapping.
    - **Changed on 203's branch** (T008, iteration 001; the pin `da78b600` this campaign runs on has it):
      - Review rounds take no approval of their own: the budget approved at before-implement pays for them, and
        `--approve-round` is refused in plain words (`specrew-review.ps1:340`).
      - The only pause answer left is the human's typed `stop the review here`, relayed as `--pause-choice stop-here`.
        `--pause-choice` 1 to 3 is refused (`:1193`).
      - Every review stop (a) to (d) shows one layout (`Format-ReviewCampaignStopSurface`,
        `review-campaign-orchestrator.ps1:1684`): why it stopped, what happened, the one decision, and the lines the
        human can send, each stating its consequence. No line asks for a round.
      - A typed stop answer is landed by the next launch (`specrew-review.ps1:1376-1385`).
      - T027 meets this live at the campaign's first stop.
    - Proposal 142's amendment A1: a stop names the one next action.
  - **R2. A round that "did not finish, so it found nothing and cleared nothing" still counts as used.** The release
    reads "You have used 1 of 4 review rounds" after such a round. **Still present on main**: the round count line is
    `continuous-co-review-navigator.ps1:1207`, and main does not have the rule below. **Changed on 203's branch**: a
    run that brings back no complete review spends nothing (DRIFT-052 item 3, `specrew-review.ps1:1375`). This campaign
    shows it: round 1's first launch, failed in preflight, left budget_total 4 with its reservation released and no
    spend fact.

- **S. A review launch that refuses or does nothing without saying what to do** (passed under the maintainer's 03:39
  decision of 2026-11-23). Seen on beta41 in a downstream trial on 2026-11-23, and narrowed by a retry the same day.
  - **S1. `--iteration 003` is lost, and the refusal names no cause.**
    - `specrew review --live --feature <id> --iteration 003 --host claude --code-writer-host codex --baseline-ref <sha>
      --checkpoint-id <id> --timeout-seconds 1200` ended with only `review-campaign-active-iteration-unresolved`,
      printed through `Write-Error` at `specrew-review.ps1:1988`.
    - The token has one source: `Resolve-ReviewCampaignPublicIdentity`, `review-campaign-orchestrator.ps1:1342`, when
      the iteration value is not three or more digits.
    - The same command with `--iteration=003` resolved the iteration and selected the campaign. So the space-separated
      form loses or changes the value on the way in, and the `=` form does not.
    - A plain copy of the argument chain (a function with remaining arguments, then the script, then `pwsh -File`) did
      not reproduce the loss, so the exact step is open. One lead: a bare `003` that passes through an array expression
      becomes the number 3.
    - The refusal gives no sentence and no next command. The feature refusal a few lines above it (`:1327`) was
      rewritten into a full sentence for exactly this reason; the iteration refusal was not. The agent stopped and asked
      the human, because the refusal gave it nothing to act on.
  - **S2. The "SPECREW CO-REVIEW DID NOT RUN" banner prints the reason token only.** After the `=` retry, the campaign
    refused with `allowance-exhausted`, and the banner gave no sentence and no next command. `specrew-review.ps1` has
    the sentence on another path (`:2032-2038`: the typed `approved for allowance reset` and the reset command), but the
    banner path does not print it. The comment at `:1113` describes this same gap as already measured three times.
  - **S3. Exit code 0 for a run that did not start.** The shell returned 0 although the run's status was not-started
    and nothing was invoked.

- **The review stop answers are the one review-authority folder that is tracked** (203 iteration 002 DRIFT-052).
  `.specrew/review/stop-answer/` (`HumanAuthorityStore.ps1:2912`) is not in `.gitignore`. Beside it, round-approval/,
  allowance-reset/, coverage-disposition/, signoff-gate/, pause-decision/, review/authority/ and authority/ are all
  ignored.
  - In 203 the records-only gate names it, so an answer committed after a review does not stale it.
  - Whether it should be ignored like the others was its own question; it is ignored since `650740a04` (2026-11-24, the
    reviewer session's ruling: captures are per-machine; see the last entries of this section).
  - The same reading wants a guard: every path a store under `.specrew/review/` writes is gitignored or named.

- **A unit suite leaves a folder in `%TEMP%` for every case** (203 iteration 002 DRIFT-053; passed under the
  maintainer's standing word, 03:39 local on 2026-11-23).
  - `tests/unit/approval-form.tests.ps1:28` creates `f202-form-<guid>` for each case and never removes it. 396 were
    left in the five hours before 07:20 local on 2026-11-23, by the lanes and the review preflights that run it.
  - `%TEMP%` held 40,926 entries that morning, about twice the count of a few days before. Round 3's preflight took 48
    percent longer than rounds 1 and 2 with the processor mostly idle. The link is not shown, but it is the one machine
    condition that keeps growing.
  - **Still present on main.**

- **Proposal candidate: bring a project's own runnable files in host tool folders into the downstream review** (203
  iteration 002 DRIFT-055; the maintainer's "203 host folders: record the limit, follow up", 2026-11-23 about 14:44
  local; round 3's `finding-9cc1155f2c83f5f7`, open for this part).
  - Today `Get-ContinuousCoReviewMachineryPaths` (`worktree-reviewer.ps1`) names every existing host framework subfolder
    (`.github`, `.claude`, `.codex`, `.cursor`, `.copilot`, `.gemini`, `.antigravity` x agents, skills, commands,
    chatmodes, prompts, rules, instructions), `.agents`, `.antigravitycli` and every marked folder as machinery. The
    worktree strip and the reviewed-state digest remove all of it, so a project's own script there, such as a custom
    skill's `scripts/publish.ps1`, is never reviewed and never stales a review.
  - It must cover:
    - the strip and the digest together, since a records-only rule alone is never reached;
    - the one-time staling on upgrade, when every downstream project that holds such a file gets a new digest identity;
    - marker authenticity: a `.specrew-managed` marker is self-declared, in the strip and in a delta that adds the
      marker together with a script, so it could be checked, for example, against the deployed skill names;
    - `.agents` and `.antigravitycli` as host folders (Codex reads a project's skills from `.agents/skills`), while
      `.specify`, `.specrew` and `.squad` stay whole as tool folders;
    - Specrew's generated unmarked files there, kept by name (`.codex/agents/<role>.toml` from
      `Install-CodexCrewRuntime`, `.cursor/rules/<role>.mdc` from `Install-CursorCrewRuntime`);
    - Squad's unmarked files (`.copilot/skills/distributed-mesh/sync-mesh.ps1`, `sync-mesh.sh`, `mesh.json.example`),
      which would be reviewed and would stale on a Squad redeploy;
    - the cases parked in 203 (`.agents/skills` with and without a marker, `.antigravitycli`, the same-change marker),
      and the limit case in `records-only-covers-what-deployment-writes.Tests.ps1` turned around.
- **The hook and MCP server configuration names are a list** (203 iteration 002 DRIFT-054; passed under the
  maintainer's 03:39 decision of 2026-11-23).
  - `Test-ReviewCampaignPathIsHostCommandConfig` in `review-signoff-evidence-gate.ps1` names the files. A new host, or a
    new configuration file of this class, needs a new entry.
  - A guard could derive them from each host manifest's settings files and MCP configuration, so that a host added
    without an entry fails a test.

- **At a budget stop, a typed defer is lost if the allowance reset is remediated before the next `--live` launch**
  (203 iteration 002, round 4's stop; passed under the maintainer's 03:39 decision of 2026-11-23).
  - A `defer finding <id> to <destination>` line is captured bound to the open stop and applied only by the next
    `--live` launch (`specrew-review.ps1:1378-1391`, `Invoke-ReviewCampaignStopAnswerLanding`), and only while that stop is
    open (`Get-ReviewCampaignOpenStop`).
  - An a-budget-spent stop closes as soon as a budget reset is recorded after it (`review-campaign-orchestrator.ps1:1674`),
    and `specrew review --remediate allowance-reset` records one. Run before any `--live` launch, it closes the stop, the
    landing finds none, and the defer stays unspent for good: retyping binds it to the same closed stop.
  - The stop's text offers both lines side by side and does not say the order matters. In 203 the two were typed apart,
    with one `--live` launch between them to land the defer.

- **A message carrying a typed authority line and a stop-answer line records the first and drops the second, with no
  word to the human** (203 iteration 002, round 4's stop, 19:37 local; passed under the maintainer's 03:39 decision of
  2026-11-23).
  - The maintainer sent `defer finding finding-9cc1155f2c83f5f7 to bug bash 2` and `approved for allowance reset` in one
    message. The reset was captured (UserPromptSubmit) and the turn marked used. No defer was stored, and nothing said so.
  - The cause: `Resolve-SpecrewApprovalForm` (`HumanAuthorityStore.ps1:400-452`) counts authority lines with
    `Get-SpecrewTypedAuthorityShape` only (:424). A stop-answer line (defer, drop) is not one, so it counts as other typed
    text. On Claude, which marks pastes, the message reduces to the one authority line (:446). A probe on the pin:
    the defer line's shape is null; Claude reduces the two-line message to `approved for allowance reset`; Codex
    leaves it whole, so the one-line rule decides there.
  - The stop's text lists the reset line and the defer line side by side, which invites one message with both.
  - Candidates: record each line in its own slot, or refuse the message by name and ask for one line per message. In
    either case the stop's text says one line per message and that a defer has to land before a reset (the entry above).

- **A typed stop line other than the reset and `stop the review here` never lands through a plain `--live` launch**
  (203 iteration 002, round 4's stop, 20:05 local; passed under the maintainer's 03:39 decision of 2026-11-23).
  - The maintainer's `defer finding finding-9cc1155f2c83f5f7 to bug bash 2` was captured alone (20:04:56) and bound to
    the open stop. The next `--live` launch from the pin refused on the spent budget, with nothing spent, and did not
    apply it. Nothing said so: no recorded line, no `STOP_ANSWER_NOT_LANDED`, no `STOP_ANSWER_LANDING_FAILED`. The stop
    text still listed the finding as open.
  - The cause: `Invoke-ReviewCampaignStopAnswerLanding` returns an empty result, with no word, when
    `Get-SpecrewStopAnswerAuthorizations` is not loaded (`review-campaign-orchestrator.ps1:1783-1784`).
    `specrew-review.ps1` loads `HumanAuthorityStore.ps1` only for `--remediate allowance-reset` (:979-982) and
    `--pause-choice stop-here` (:1281-1284). The engine's own load on the live path (`Test-ReviewCampaignVerdictSender`)
    runs after the landing.
  - A read-only probe confirmed it: after the launcher's own loads, the reader is absent; once the store is loaded, it
    returns the one stored defer for the open stop.
  - So `defer`, `drop`, `fix finding`, `allow reviewer <host>` and the judgment answer are dead on the real path. The
    cases that pass call the landing in a process that already loaded the store. This is DRIFT-055's lesson: a path is
    proven through the real entry point, not by calling the function.
  - Why it matters: a recorded limit no round will resolve can close only on a landed defer or drop, so without one a
    campaign cannot end clean.
  - Candidates: one loader that the landing and the sender check share; a missing reader is a named warning; the stop
    text names a stored line that waits or was not applied. A red case runs the real launcher in a child process against
    a fixture with a stored answer and no preloading.
  - **Fixed in 203**, by the maintainer's decision, typed in the implementer session at 22:52 local on 2026-11-23: "land it
    with a preloaded launch, fix the loader in 203". The stored defer itself was landed at 22:53 by a one-off wrapper (not
    in the repository) that loaded the pin's own accessor and store before running the same `--live` launch. The fix is
    `33a90a5c8` (red `ff7defea3`): the landing loads its own store through one shared loader, a store that cannot be
    loaded is a named failure said to the human too, and the stop text names a typed line that waits or was not applied.
    `tests/unit/review-stop-answers-launcher.Tests.ps1` runs the real launcher in a child process with nothing preloaded.
    The **pin at da78b600 does not have it**, so a stop in the verification round that needs a defer or a drop still
    cannot land one through a plain launch. The halt landing (a typed `stop the review here` with no stop open) became
    reachable on the same path, and is tested there.

- **T. The boundary sync dies when the lint launcher cannot start** (release 0.40.0-beta41, Codex
  host, Windows, about 21:40 local on 2026-11-23; passed under the maintainer's 03:39 decision of 2026-11-23).
  - What ran: `sync-boundary-state.ps1 -BoundaryType before-implement` in a governed project, from the agent's shell.
  - What happened: exit 1, with a raw PowerShell error from the lint step and no recovery command: "Program 'node.exe'
    failed to run: StandardOutputEncoding is only supported when standard output is redirected". It was raised inside
    npm's `npx.ps1` shim, at its `& "node$exe" ...` line.
  - The cause, as read on the release and on 203's head (b797c6ab9, which still has it):
    - `Invoke-PreBoundaryMarkdownLintGate` promises that an unavailable markdownlint is a warning and the sync
      proceeds. On the head: `scripts/internal/sync-boundary-state.ps1:1497-1530`, called at :1895 with no catch, under
      `$ErrorActionPreference = 'Stop'` (:2).
    - `Invoke-MarkdownLintAutoFix` (`extensions/specrew-speckit/scripts/shared-governance.ps1:5257` on, the same lines
      in the `.specify` copy) checks only that `npx` resolves (:5287). It then runs `& npx @fixArgs 2>&1` (:5303) and
      decides "unavailable" only by matching the output text (:5307: ENOENT, command not found, is not recognized,
      cannot find). The second pass (:5325) has the same shape.
    - A launch failure is a terminating error, not output text, so the match never runs and the error ends the sync.
      In PowerShell, `npx` resolves to the `.ps1` shim, and that shim is what fails to start node in a shell with no
      console.
  - Why it matters: every boundary sync with changed Markdown files stops in that shell, with nothing that tells the
    human or the agent what to do.
  - Candidates: catch a launch failure and treat it as unavailable, with a named warning; call node with the lint
    tool's entry script, or `npx.cmd`, instead of the `.ps1` shim; give the refusal a recovery line.
  - Open: why earlier syncs in the same project passed. A downstream session is reproducing it read-only.
  - **Correction (2026-11-30, the reviewer session; passed under the same decision): the cause above is wrong.** It
    is the length of the command line, not the shim.
    - `Invoke-MarkdownLintAutoFix` passes every changed Markdown file as a full path on one command line (`$fixArgs`
      and `$checkArgs`, `shared-governance.ps1:5302-5303` and :5324-5325 on 203's head; :4787-4788 and :4809-4810 on
      main and release 0.40.0). `Get-ChangedMarkdownFiles` returns all of the branch's changed Markdown since the base
      ref, as absolute paths, so the list grows with every iteration.
    - Over 32,767 characters `CreateProcess` refuses, and PowerShell's fallback reports the `StandardOutputEncoding`
      message, which hides the real refusal. The reviewer's proof (PowerShell 7.6.10): `& node -e ... @a 2>&1`
      returns with 29,891 characters of file arguments and throws that exact message with 90,092.
    - Downstream, at review-signoff on release 0.40.0 (2026-11-30): it failed in the agent's shell and in the
      maintainer's own terminal, and again with `npx` aliased to `npx.cmd`; a short `--version` call through the same
      launcher passed. The project had 502 Markdown paths, 46,446 characters as full paths. Handed to the linter 40
      paths at a time, the lint step ran to its end. This answers the open point: earlier syncs passed because the
      list was shorter.
    - The candidates above do not cure it (`npx.cmd` and node directly still pass the full list; through `cmd.exe` the
      limit is 8,191). Candidates that do: batches sized by length; paths relative to the project root; catch a failed
      launch and name the real reason with a recovery line.
    - Weight: every Windows feature reaches it once its changed Markdown paths pass the limit, and from then on no
      boundary sync runs. The reviewer session recommends it for the show-stopper set.

- **U. A failed preflight names nothing and shows no diagnosis on the live path** (release
  0.40.0-beta41, Codex host, about 00:35 local on 2026-11-24; passed under the maintainer's 03:39 decision of
  2026-11-23). The same class as candidate S2: a token where a sentence is owed.
  - What ran: `specrew review --live` on a checkpoint. The round was approved and the preflight failed after 316 s.
  - What the human saw: "Failure: verification-command-failed:specrew-governance:diagnostics-require-command-scoped-disclosure",
    then "Fix what this message names and run the review again". The message names nothing, and no command leads to the
    diagnosis. The agent stopped and asked the human for permission to read the run's saved records.
  - The cause, as read on the release and on 203's head (aa8818659, which still has it):
    - The verification step builds a plain diagnosis from facts the engine owns (command id, exit code, duration, timed
      out or not, classification, the allowed environment names): `Get-ContinuousCoReviewVerificationFailureDiagnosis`
      (`verification-plan-runner.ps1:243`), attached at `review-campaign-orchestrator.ps1:501`.
    - Only the stop-here landing reads and prints it (`review-campaign-orchestrator.ps1:2367`, :2539 and :2579-2582,
      "What the check reported:"). No other code under `scripts/` or `extensions/` reads the field.
    - On the live path, `specrew-review.ps1` prints `failure_reason` only (:1430) and reads no `diagnosis`. The note that
      says "Fix what this message names" is added whenever a slot came back, with no condition on something being named
      (`review-campaign-orchestrator.ps1:683`).
  - Candidates: print the diagnosis section on the live path wherever a failed run carries one; make "fix what this
    message names" conditional on something being named.
  - **On 203 itself** (passed 2026-11-30 under the same decision): round 6's first launch
    (`run-20261126-111015607-230b650c`, 13:10 local on 2026-11-26, pin `f0578d86d`, target `f4a218411`) failed in
    preflight after 4,759 s with `verification-command-failed:f203-i001-carried,f199-class-guards-a:diagnostics-require-command-scoped-disclosure`
    and the same note. Not even the exit-versus-timeout fact per lane was shown, though the controller owns it. It
    took four attempts to rerun the lanes by hand in the review layout (one lost to a crew filter bug, two to session
    restarts); on 2026-11-30 both lanes passed alone (171 of 360 s, 87 of 270 s). The original cause cannot be read
    from the record.
  - **Downstream again** (passed 2026-12-01): release 0.40.0, Codex host, about 01:00 local, `specrew review --live` on
    a seven-finding rework, the round approved by the typed phrase. The preflight failed after 415.3 s with
    `verification-command-failed:specrew-governance:diagnostics-require-command-scoped-disclosure`, in the same
    project and on the same command as on 2026-11-24 (316 s then); a round ran there on 2026-11-29 in between. The
    human cannot tell a timeout from a named governance finding without rerunning the command by hand. The same
    candidate: show the controller's exit-versus-timeout fact per command on the live path.
  - **Four sightings of the shape** (counted 2026-12-01; iteration 002 DRIFT-065): (1) 2026-11-23, round 1's first
    launch on 203 (`run-20261122-231259995-e86323e5`, 3,002 s, `f203-i001-suites`; iteration 002 DRIFT-052, the
    hand-back's M4 seen on this engine); (2) 2026-11-24 downstream, this entry's own text (316 s); (3) 2026-11-26, round
    6's first launch on 203 (4,759 s, above); (4) 2026-12-01 downstream (415.3 s, above). Two on 203, two downstream.

- **B. The boundary sync's lint step lints and auto-fixes deployed files, then refuses on them** (release 0.40.0,
  Windows, 2026-11-30; passed by the reviewer session under the maintainer's 03:39 decision of 2026-11-23).
  - The lint step auto-fixed 214 files and stopped on seven violations, five in deployed files: four lines of a host
    skill file under `.copilot/skills`, and MD046 at line 1518 of `.github/agents/squad.agent.md`, inside a block marked
    specrew-managed. The project may not edit those files, and the refusal names no recovery.
  - As read on the release: `Get-ChangedMarkdownFiles` (`shared-governance.ps1:4650-4740`) excludes only `.squad/`;
    `scaffold-governance.ps1:313-344` writes `.markdownlint.json` to a project but no `.markdownlintignore` (Specrew's
    own repository has one). An ignore-file entry removes a file from the run even when it is named by full path
    (markdownlint-cli 0.47.0, project root as working folder).
  - Candidates: exclude deployed and managed paths; scaffold an ignore file; never auto-fix a managed file; keep
    Specrew's own deployed Markdown clean under the config it scaffolds; a recovery line in the refusal. Not known:
    which of the 214 auto-fixed files were deployed files.

- **C. The lint gate's own auto-fix makes the same sync refuse at the next gate** (release 0.40.0, at review-signoff,
  2026-11-30; passed under the same decision; the reviewer session rates it below T and B, because it is recoverable).
  - Once lint passed, it had auto-fixed 21 of the project's own Markdown files. The sync then stopped at
    `gate-preflight.ps1:298`: "[working-tree] The boundary tree has 49 uncommitted product/methodology path(s); commit or
    dispose them before rendering a packet". The lint message had said the opposite: "the boundary commit carries the
    repaired files" (B4F-083 removed the halt after a successful auto-fix). The preflight counts every uncommitted path
    whose writer is not `governance-record`, so it counts the sync's own repairs.
  - On 203's head (`f4a218411`, read only) both halves are present: `sync-boundary-state.ps1:1536` and
    `gate-preflight.ps1:206-208`.
  - Candidates: class the gate's own repairs so the preflight does not count them, or say in the lint message that a
    commit is owed before the packet. The reviewer session's first instruction downstream (that the edits ride in the
    boundary commit) was wrong, by its own account, and was corrected.

- **D. The state-truth refusal names a path the release gives no command for** (release 0.40.0, at review-signoff,
  2026-11-30; passed under the same decision).
  - An iteration whose 13 tasks were done by hand was refused: "state.md still says 'Execution has not started yet.'
    even though evidence artifacts exist ... Repair state.md through the normal task-progress/resume/gate path or record
    an explicit send-back". The only writers are internal (`task-progress.ps1`: `Set-TaskStatus` :751,
    `Set-TaskComplete` :821, `Sync-IterationTaskProgress` :648). The extension ships no command for an agent to record
    a task as started or done, and the refusal names no command and no send-back syntax. On 203's head: unchanged
    (refusal text at `sync-boundary-state.ps1:969` and :1049; no caller of either writer under
    `extensions/specrew-speckit`).
  - The checkbox route exists for iteration 001 only: `Get-TaskProgressDerivedStatusHints` reads the feature-root
    `tasks.md` only when the iteration number is 1 or lower (:252-255); later iterations take their ids from the plan's
    Tasks table, and only `Set-TaskStatus` changes a status. Downstream the plan ids and the `tasks.md` ids are
    different sets, so ticking boxes cannot move the ledger. The reviewer session first gave the checkbox route and
    corrected it, by its own account.
  - The resume path the refusal names did not run on a fresh Codex start downstream (both files kept their 2026-11-25
    stamps); why was not checked.
  - Candidates: an agent-facing task-status command, named in the refusal; or the before-implement packet saying how
    progress is recorded.

- **E. One boundary, five refusals, one at a time** (the same downstream sync; passed under the same decision). In
  order, each found only after the one before was cleared, several needing a commit and a push: the lint launch (T),
  lint findings in deployed files (B), a dirty tree plus review.md missing, the verdict commit not on the remote, and
  state.md not started (D). The last three are legitimate and independent. Candidate: collect every preflight and
  truth-gate failure before refusing, as `gate-preflight` already does for its own checks. A usability item, below T
  and B.

- **F. A review record written before the rework wedges the governance check, and so the review itself** (release
  0.40.0, 2026-12-01; passed under the same decision).
  - Downstream: the first sign-off attempt demanded review.md as an owed artifact; it was written; the findings were
    then accepted for rework and the rework committed. The governance command in the review preflight now fails, so the
    round that would cover the rework cannot start, and the preflight shows only entry U's token.
  - The three rules, release against 203's head (read only):
    - stale plan status beside review.md: unconditional on the release (:5075-5077); on the head an error only when
      the review-signoff approval is `decided` (:5372-5376, 206 T034, `3a3ba8031`);
    - a reviewing iteration requires every task terminal: the same on both (:5133-5134; head :5434-5435);
    - an evidence run must cover the current tree: the same on both, and skipped inside the review preflight on both.
  - On the release the wedge is the first two rules (`executing` fails the first, `reviewing` fails the second while
    rework tasks are open). On the head the first stays quiet while the sign-off is pending, so the state is consistent
    there; it still fires if a sign-off verdict was recorded before the rework. Not measured. Neither version names the
    way back.
  - Candidates: a named "returned to execution" state (the sync's truth-gate text mentions a send-back that has no
    command); the validator naming the way back; the owed-artifact refusal saying review.md belongs after the last
    round.
  - **A second face, downstream on the 0.40.0 release (2026-12-02, relayed by the reviewer session; its line refs are
    its reading of the installed module).** With review.md restored and plan.md's Status set to `reviewing` to satisfy
    the validator (`validate-governance.ps1:5075-5077` in 0.40.0), the review-signoff sync's truth gate refused:
    `Get-SpecrewCrossingMirrorIssues` (`shared-governance.ps1:4130-4137` in 0.40.0) allows the pending boundary's plan
    status only once a pending crossing exists, and the first sign-off sync is what creates it. The refusal's first
    advice, to rerun the sync for the last authorized boundary (before-implement), is wrong for this case; the route
    taken was its second clause: the Status set back to `executing` by hand, with a drift entry.
    - On 203's tree (read, not run, at `9863870e5`): the validator half is closed, as the first rule above says; before
      the first sign-off sync the Status can stay `executing` and nothing asks for `reviewing`. The mirror check keeps
      the same shape: `Get-SpecrewCrossingMirrorIssues` (`shared-governance.ps1:4473-4480`) still allows the pending
      boundary's plan status only when a pending crossing exists (:4443-4454), and its advice (:4456) still leads with
      "Re-run the boundary sync for '<last authorized>'" and speaks of state.md being ahead when the line it names is
      plan.md. The plan-status check is unchanged since `7ba073df2` (2026-08-29, beta3 T021; `git log -S allowedPlan`
      and `git log -L 4473,4480` both return only that commit), so 203's T022 and T023 did not touch it. A hand-set
      `reviewing` before the first sign-off sync would still be refused with the same first advice; on 203 nothing
      prompts that edit any more.
    - Candidates: when plan.md is one step ahead with no crossing open, advise setting it back (or running the
      sign-off sync) rather than the earlier boundary's sync; name the file the line is in.

- **The review stop answers folder is ignored in git since 2026-11-24** (`650740a04`, the reviewer session's ruling; the entry
  above that asked is answered). Captures are per-machine and stay out of git, as `7ebd9dbab` decided for the sibling
  folders. It had been left out because nothing had been captured there before 2026-11-23. The records-only gate keeps
  its `.specrew/review/stop-answer/` prefix for a project whose ignore file predates this. The guard wanted there, that
  every path a store under `.specrew/review/` writes is gitignored or named, is still wanted.

- **A governed project's managed ignore list names only some of the typed-authority capture folders** (found while checking
  the stop-answer line; passed under the maintainer's 03:39 decision of 2026-11-23).
  - `specrew init` writes a per-session section into the project's `.gitignore` (`Update-GitignoreForSession`, called from
    `specrew-init.ps1:885`; the list is `$script:SpecrewPerSessionPatterns`, `scripts/internal/file-classification.ps1:23-49`).
    It names `.specrew/review/authority/` and `signoff-gate/`, with the run and evidence folders.
  - It does not name `.specrew/authority/`, `.specrew/review/round-approval/`, `allowance-reset/`, `coverage-disposition/`,
    `pause-decision/` or `stop-answer/`. This repository's own `.gitignore` names all of them. So a plain `git add -A` in a
    governed project commits those captures. No other code was seen that adds lines to a project's `.gitignore`.
  - The question for the next bug bash: should the list gain these folders, or are the captures meant to be committed
    downstream? A change here also needs a decision for projects whose `.gitignore` already has the section.

- **The ReviewResult contract accepts `verdict: findings` with an empty findings list at ingest** (203 iteration 002,
  round 4's finding 1; passed under the maintainer's 03:39 decision of 2026-11-23). The gate refuses it at the exact
  digest (`findings-verdict-without-findings`) and, since `e0fbdfb26`, after a records-only change. Nothing refuses it
  where it enters: `Publish-ReviewRunResultFact` stores it.

- **The sender lookup takes about 30 s on a 128 MB transcript when the turn is outside the 2 MiB tail** (203 iteration 002,
  DRIFT-056; passed under the maintainer's 03:39 decision of 2026-11-23). `Resolve-SpecrewAuthorizationSender` then reads
  the whole transcript. Measured on the maintainer's 20:04 defer turn, on the pin and on the head alike (32.9, 33.1 and
  29.7 s; 33.0, 33.4 and 18.4 s), so round 4's change did not slow it. Every consumer of an older typed line pays it.
  Live, on the pin `f0578d86d` (2026-11-26, read only): resolving one peer message took 15.8 s, and the maintainer's
  typed line after it, in the same process, 0.3 s. One sample. As read, not profiled: a tail match a person could not
  have typed sends the lookup on to the whole transcript.

- **The navigator suite fails 19 cases under Pester 6, because `Assert-MockCalled` is gone there** (found 2026-11-24 in
  WSL, where Pester 6.0.0 is installed beside 5.8.0 and loads first; the same 19 on `b797c6ab9` and on the head; passed
  under the maintainer's 03:39 decision of 2026-11-23). Under Pester 5.8.0 in WSL the suite is 41 of 41 on both commits.
  CI's Cross-Platform lane pins Pester 5.7.1. Specrew CI's Deterministic gate runs the suite through the F-198 regression
  suite, and prints Pester 5.9.0 in two of its other steps; that step does not print its version. Three other suites call `Assert-MockCalled` (`review-campaign-verification`,
  `review-public-campaign-command`, `review-target-port`).

## Parked in 203 Iteration 002 Until the Sign-off

Found from the verification round to the sign-off (2026-11-24 to 2026-12-01) and kept out of the tree until the
review was signed off, so that the reviewed state did not move. Each was passed by the reviewer session under the
maintainer's standing word of 2026-11-23 03:39 local, "You should auto pass any finding: again: pass it", unless a
line says otherwise. Recording only; none is fixed in 203 unless it says so.

- **Round 6's major, `finding-15dd36faa8e90cb6`** (`HumanAuthorityStore.ps1:2135`): a review-stop answer the prompt
  hook missed is reserved by the recovery path, then lost without a report when the stop-answer writer fails; T021's
  report reaches only the earlier reservation-failure branch. Fails closed. Deferred by the maintainer's typed line to
  the show-stopper fix feature after 203 (iteration 002 DRIFT-061, review.md Gap Ledger).

- **Round 5's minor, `finding-2f9ca15060fe18b2`** (`specrew-review.ps1:1397`, "Preserve partial landing outcomes in the
  failure message"): the catch around the whole stop-answer landing says none of the typed lines was applied, but the
  landing writes a campaign fact before it stamps the capture as spent, so a failure after the first write leaves a
  line applied while the message says none was. The crew's: fix 4 (`33a90a5c8`) added the sentence, true only for the
  unreadable-store case its red case tested. Inferred, not reproduced: the stop text's "is applied at the next review
  launch" could be shown for a line already written. Candidates: report what was persisted before the failure, or say
  the application could not be fully confirmed. Placed in the follow-up feature by the maintainer ("203 minor finding
  2f9ca150: move it to the follow-up feature", about 13:07 local on 2026-11-26, relayed; DRIFT-057).

- **A Codex transcript entry takes another session's reservation by text** (the claim step; the reviewer session's
  ruling on the maintainer's "Fix codex", about 02:57 local on 2026-11-26: the guard lands in 203, the cause comes
  here, decided with entry A below).
  - Where: the claim step (`$claimPending`) of `Resolve-SpecrewTranscriptEntryActIdentity`
    (`HumanAuthorityStore.ps1:1703-1720`), read by `Read-SpecrewCitedTypedTurn` (:1909). A transcript entry with no
    record of its own hook output claims the newest prompt-event reservation on the ledger with the same text. The
    session guard (:1715) applies only when both sides name a session.
  - Why only Codex: a Codex rollout line carries no record uuid and no per-line session, so the guard is skipped and the
    entry can claim a row of any session and host; Codex's own reservations carry no prompt event, so only other
    hosts' rows are candidates; the claim runs before the history branch (:1751) that would find the entry's own row.
  - What it caused before 203's guard (fix 5, `31f0a7aa4`): in a scratch copy, the earlier phrase took the
    maintainer's iteration-001 sign-off reservation (row 289, typed in Claude on 2026-11-15), the writer handed back
    that verdict, and the hook said "Verdict captured" with nothing recorded.
  - What remains (the safe direction), pinned by `codex-capture-line-agrees-with-record.tests.ps1` case 3: a Codex
    approval that only the turn end reads from the transcript is not recorded there and nothing is said; sent again,
    its prompt says it was matched to an approval already on record and asks for the phrase again; that turn's end
    records it once. With several earlier Claude reservations of the same text, it can take more than one re-send.
    This project's ledger holds one (row 289), so a Codex session here that reads `approved for review-signoff` from
    its transcript takes it. A phrase typed at the prompt is not exposed.
  - Why decided with entry A: with the claim fixed, the earlier phrase resolves to its own row and, once a crossing
    opens, is recorded the way Claude does today. Neither change is safe alone. Candidate: a row is claimed only by an
    entry of its own host (`host_kind` in the row list at :1681, one condition at :1715), with entry A's rule.

- **Round 6's minor, `finding-feabee023d9ebef3`** (`HandoverStore.ps1:939`), beside the claim step: for the alias
  `approved for review`, a `verdict-not-recorded` refusal returns before its disclosure, so the human gets no retype
  line. Fails closed: nothing is recorded; the explanation is missing. Placed in the follow-up feature by the
  maintainer: "yes, move it to the follow-up feature" (11:18 local on 2026-12-01, relayed; DRIFT-061). Which feature
  takes it up is decided at that feature's scope approval.

- **A. A typed approval phrase with no crossing open is recorded later** (the live check of 2026-11-26 on the pin
  `f0578d86d`; the reviewer session's ruling that day recommends it for the show-stopper set). Precondition: an
  assistant message holds a marker for the crossing without a crossing id (the accepted gap DRIFT-199-I002-016,
  `bare-marker-bypasses-identity`; the gate-stop skill's text still shows the bare form). Order: that message; the
  phrase alone, with no crossing open; the sync opens the crossing; "Thank you, carry on."

  | Host | `551bf5cde` (main's engine) | 203 (`f0578d86d`) |
  | --- | --- | --- |
  | Claude | recorded at the phrase, no crossing open | refused at the phrase ("nothing was recorded"); recorded at "Thank you", crediting the earlier phrase |
  | Codex | recorded at the phrase, no crossing open | refused at the phrase; nothing recorded (B) |
  | Copilot | prompt hook "nothing was recorded"; the same turn's Stop records it | refused at both; nothing recorded |

  The new shape on 203 turns a phrase the human was told was not recorded into an approval without another approving
  message. With a crossing id in the marker it is refused. Candidates: refuse a bare marker when the pending state
  carries a crossing id; never credit a phrase older than the crossing's `recorded_at`.

- **B. On Codex, "Verdict captured" was printed with nothing recorded** (same corner, 203's engine at `f0578d86d`): at
  "Thank you, carry on." the prompt hook printed "Verdict captured: approved for review-signoff ... The retro stage
  begins in this turn" while the crossing was still pending. **Fixed in 203**: fix 5 (`31f0a7aa4`, test first; DRIFT-059)
  reads a capture's outcome from the record, not from the writer's return; `f49b3bf51` pins the second capture.

- **C. A conformance timeout at Stop skips that turn's check** (Copilot and Codex, after a captured verdict, 22 s of
  30): fail-open, no block, no stop-block or journal row; the turn-history row is still written; the next turn blocked
  on what looks like its leftover. The navigator was skipped for the budget in the same Stops.

- **The peer name is empty for a peer message delivered mid-turn.** A message from the reviewer session that arrived as
  a queued command (`record_kind` `queued_command`) was classed peer, `could_be_typed` false, with an empty `peer_name`;
  the same session's non-queued message named it. Today a refusal reads "it came from another Claude session, not from
  you typing it"; it should name the session. The message text carries the name; whether the record's origin does was
  not checked. Seen on the pin `f0578d86d` (2026-11-26) and on `f4a218411` (2026-11-30).

- **A Codex SessionStart hook in a copy of a project wrote into the other copy** (seen building the T028 copies,
  00:40 local on 2026-11-26): it rewrote the other copy's `iterations/002/state.md` Updated line, because
  `start-context.json`'s `session_state.feature_path` is absolute and named it. The same run's bootstrap journal called
  the anchor "non-portable (different worktree)" and cleared it, and the write still happened. Not traced to a line.
  Reach: a copied or moved project's hooks can write into the original.

- **Hook payload and time, one cold sample each** (2026-11-26): SessionStart payload 65,810 characters on Copilot and
  12,415 on Codex against a host cap of 10,000 (the hook warns); SessionStart 18.2 s on Copilot and 11.3 s on Codex
  (host limit 30 s); the prompt hook 5.6 to 7.5 s.

- **A window that inherits `CLAUDE_PROJECT_DIR` sends Copilot's hooks to that project**, not the one it runs in (shown
  in the scratch copies: working folder one copy, the variable naming another; the hooks wrote to the other).

- **The pin script checks no approval of its own.** `scripts/internal/live-engine-pin.ps1 -Action Advance -Commit <sha>`
  moves this project's live engine with no captured approval; the rule that the maintainer types `advance the pin`
  lives with the crew. It enforces (:119-135) a readable pin, a commit that resolves, a clean pin folder before and
  after, HEAD equal to the target, then the bindings file and, last, the record. Candidate: check a captured
  `advance the pin` for the target commit before moving, and write it into the record.

- **A session start alone rewrites two governed records and leaves the tree dirty.** A resume with no boundary event
  rewrites the active iteration's `state.md` (Updated) and `tasks-progress.yml` (`updated_at`); only the stamps change,
  and git warns that both now carry CRLF. On 203 the dirty tree blocked a review round and a sweep until the two files
  were restored by hand (19:06 and 19:30 local on 2026-11-30, on the reviewer session's ruling); the T028 walk saw it at
  the first prompt on Copilot and on Codex. As read: `coordinator-resume.ps1:165` calls `Get-TaskProgressSummary` (a GET
  verb), which calls `Sync-IterationTaskProgress` (`task-progress.ps1:858`); its content always differs by the fresh
  `updated_at` (:352), so the file is always rewritten, and `Update-IterationStateFromTaskProgress` stamps `state.md`
  unconditionally (:618). The guard at :659-676 (B4F-063) stops it only on a sealed iteration. Candidates: write and
  stamp only when a task entry changed; the same for `state.md`; or keep the GET path read-only.

- **A human defer at a budget stop does not let the sign-off release** (found in the T028 copy `cop` at `f4a218411`,
  2026-11-30; it is why 203's own iteration 002 sign-off was a partial one).
  - The maintainer typed `defer finding finding-15dd36faa8e90cb6 to the show-stopper fix feature after 203` at round
    6's budget stop; the landing recorded the disposition and the engine printed "the review of these files has ended
    clean ... nothing is open". The sign-off sync then refused (`records-only-delta-over-non-authorizing-result`); on the
    exact digest it would refuse as `complete-current-actionable-findings`. The only route without a reset is
    `approved for partial review signoff - <reason>`.
  - Why (`review-signoff-evidence-gate.ps1`): `Resolve-ReviewCampaignVerdictPacketDecision` decides from the latest
    result's own findings (:1086-1088, :1105-1108, :1183-1185) and from accept-current or require-correction facts
    (:851-871, :1089-1099, :1173-1182), which the stop-here landing writes and a defer does not. Finding dispositions are
    read only at :1385, after a route has released, and only to block it. A fresh review is not reachable on that tree
    (`review-tree-unchanged`, then `review-round-budget-exhausted` at 2 of 2).
  - Nothing states it was intended. FR-011 gives a defer no consequence beyond its destination; the open-findings
    comment (ruling of 2026-11-09) and the gate's own text (:1387-1388) say a typed defer or drop closes a finding. The
    defer line said it "closes it here"; neither stop line says a defer leaves the sign-off on the partial path; the
    refusal says "Run a fresh review", which that tree refuses.
  - Candidates: count a human defer or drop of every gating finding as an answer on the release routes, as
    accept-current is; or say on the defer line that the sign-off will still need the partial line; make "Run a fresh
    review" conditional on a round being reachable.
  - At 203's own partial sign-off (2026-12-01, DRIFT-064) the gate's decision and `review-signoff-listing.json` listed
    only round 6's minor as a follow-up; the deferred major, which the partial line named, is not in the listing.
  - Same gate: `co_review_gate_enforcement` is parsed and has no effect (`signoff-gate-wiring.ps1:26-50` returns true in
    every case); a reader of the setting's name would expect a switch.

- **"Product source has moved" over a status line the engine wrote** (measured on a throwaway copy at `f4a218411`,
  2026-11-30). The coverage-decision Stop block (`specrew-conformance-provider.ps1:2130-2143`, selected at :1726-1746)
  fires at a material stop when implementation is authorized, coverage is exhausted, source drift is above 0 and no
  deferral is current. Drift counts a path under the active feature unless it is an execution record
  (`shared-governance.ps1:9255-9258`): review.md, state.md and tasks-progress.yml are; plan.md is not. The typed verdict's
  own mirror step (`Sync-SpecrewCrossingMirrors`, :4322) rewrote plan.md's Status `executing` to `reviewing` in the same
  second, so drift became 1 and the block fired at that turn's Stop, telling the agent to offer `approved for allowance
  reset`, `continue without coverage until the review phase` and `hold implementation here`. A records-only delta was
  quiet before the verdict. The T028 Codex walk's sign-off turn did not show it (a conversational turn with only the
  hook's writes). At 203's own sign-off (2026-12-01) it fired at the post-approval turn's Stop and at the next, with "2
  source file(s) changed since". Read, not run: since the reviewed head `f4a218411` the digest differs only under
  `specs/203-beta5-stabilization/`, and the classifier (`Test-SpecrewLifecycleExecutionRecordPath`,
  `shared-governance.ps1:9215-9280`, called from `Get-SpecrewReviewedTreeSourceDrift` at :9346-9354) calls every
  changed path there a record except two: `iterations/002/plan.md` (the mirror's Status line, then the post-approval
  task statuses and Rework row) and `handback-to-next-bug-bash.md` (the parked entries). The hardening gate counts as a
  record under `quality/`; the retro draft added nothing.
  - Why it returned after the maintainer's deferral (19:52:14 local; the reviewer session's reading):
    `Test-SpecrewCoverageDeferralCurrent` (`shared-governance.ps1:8628-8654`) holds a deferral only while no source
    path has moved past the deferral's `current_tree_at_deferral` (`b87cfa5c`). plan.md and the hand-back count as
    source, so each approval's mirror write to plan.md Status and each hand-back edit re-arms the block. Seen after the
    retro approval and after the closeout preparation; expected after each closeout approval. Measured on a throwaway
    copy: after an allowance reset the coverage state reads `exhausted=False`, 2 of 2 rounds, drift still 2, so the
    block's condition (which needs exhausted) no longer holds. Candidates: class the mirror-owned lines as records or diff them out; do not count the mirror
  writer's own change; word the block by what moved.
  - The iteration seal counts as source (203, 2026-12-02, read from the classifier, not run). The iteration-closeout
    approval writes `iterations/<NNN>/.specrew-iteration-seal.json`; its name is not on the record list
    (`shared-governance.ps1:9254-9259`) and does not start with `closeout` (:9271), so the approval's own write raised
    the count from 2 to 3 and the block returned at that turn's Stop. By the same rule `closeout.md` and
    `closeout-dashboard.md` at the feature root are records (:9271) and move no count: the feature closeout record was
    committed with the block open (count still 3, recomputed on the staged tree), and the feature closeout sync's
    writes left it at 3. The maintainer's answer, `continue without coverage until the review phase`, was recorded at
    01:36:27 local on 2026-12-02 with `source_drift_at_deferral` 3. Candidate: add the seal to the record list, next
    to B5F-075.
  - After the feature closeout (2026-12-02): the hand-back edits in the post-verdict commit re-armed the block, and the
    maintainer's answer was recorded again at 09:49:40 local (drift 3). The local merge of main (`a5aff5a69`) then
    brought main's source in, and the block returned with "13 source file(s) changed since"; the maintainer's answer
    was recorded a third time at 11:26:57 local (`source_drift_at_deferral` 13). Each later records commit re-arms it
    by the same rule.

- **G1. A host-injected turn is classified as a human reply, and its stale refusal arrives after the approval** (the
  T028 Copilot walk, copy `cop`, 2026-12-01). Copilot cannot show a Stop-hook message, so the host sends it back as a
  user-role turn. The ledger labels those turns `host-injected`, but the prompt hook's verdict classifier judged two as
  replies and wrote `verdict-not-captured-disclosed` rows. One of those refusals was delivered 26 minutes after the
  crossing was approved, in one block with "'review-signoff' is already approved ... Nothing is waiting for your
  approval now", so the human was told on one screen to send the phrase and that nothing was waiting. Candidates: skip
  classification for a turn the ledger marks host-injected; drop a pending not-recorded notice once its crossing is
  approved. Not seen on Codex, where hook prompts arrive as `hook_prompt` items.

- **G2. The capture turn tells the agent to start the retro, against the instruction on the approval's own line.** In
  both walks the maintainer typed `approved for review-signoff - record it and stop, no retro work` (on Copilot
  "approve for", stored as "approved for"), and the prompt hook said: "Verdict captured: approved for review-signoff. The retro
  stage begins in this turn ... Do not ask the human to start it; the approval was the instruction." The refocus core
  says the same. On Copilot the agent went for the retro sync and was stopped by a denied permission; on Codex the agent
  followed the human. The gate-stop skill offers the instruction-bearing line as the way to approve with instructions.
  Candidate: when the captured verdict carries instructions, the hook says to follow them and does not order the next
  stage. The real sign-off of 203 iteration 002 (bare phrase, 2026-12-01) got the same line; the crew followed the
  reviewer session's standing rule (no retro until relayed) instead.

- **G3. A packet on a non-Claude host can describe the wrong iteration** (Copilot walk). Step 2's packet described
  iteration 001's review. Product causes, present in the real project too: the start prompt's fixed browse line
  (`coordinator-prompt-surgery.ps1:143`) names `iterations/001/`; the pending-verdict artifact names the crossing, commit
  and tree but no iteration; the start prompt's Next Actions line names iteration 001. The copy's own stub review.md
  added to it. Candidates: the browse line names the active iteration; the pending-verdict artifact names the iteration
  and its review record.

- **G4. One Stop block carries two instructions that cannot both be followed** (Codex walk, the pasted phrase). The
  block held first "Tell the human in one sentence that their approval did not register ... then present the packet
  again" with the turn-end demand and the marker, then "----- AND ALSO -----" and "Say it to them in your reply, word for
  word, and add nothing else to it:" with the not-recorded notice. The agent did only the second; the re-block was
  capped. The quoted phrase got only the notice. The block's "recorded without a session identity" line came from the
  walk's fixture. Candidate: when the reply is a disclosed not-recorded notice, do not also demand the packet in the same
  block, or order the two and drop "add nothing else".

- **Smaller observations from the walk.** The stored `verdict_text` is normalized (typed "approve for", stored "approved
  for"; by design, `ConversationCaptureAccessor.ps1:399-406` and :425-445), so a reader of the verdict history cannot
  see what was typed. On Copilot every turn end needed a host permission prompt for `declare-turn-end.ps1` (7 prompts,
  one wait of 12 minutes); Codex asked none. On Codex the human was told "already approved" twice in one turn (the
  agent from the prompt hook's context, then the Stop block word for word). After `/compact`, Codex reused the earlier
  turn token, kept because it had not been consumed; by design as far as the record shows.

- **A partial-sign-off line was recorded against another iteration's 16-day-old request** (203, 2026-12-01; iteration
  002 DRIFT-063). At about 10:56 local the maintainer typed the partial line before the records commit and before the
  first sign-off sync; the crew had just told them it would not be recorded, and it was. The prompt hook found
  `pending-override.json` from 2026-11-15 (iteration 001's campaign and tree), treated the line as a newer reason for
  that request, wrote a supersession row and replaced iteration 001's authorization file in place. The original survives
  in the gate's history decision, in `latest.json`, in the turn ledger and in iteration 001's DRIFT-085. The reviewer
  session saw the stale file at 10:52 and warned nobody, by its own account. Candidates: (1) clear a spent pending
  request once its sign-off uses it; (2) bind a partial line only to a request of the active campaign and current tree;
  (3) keep a superseded authorization instead of overwriting it (the supersession row keeps the old turn and time, not
  the text); (4) say so when a line is bound to another iteration's request.

- **The derived independent-review block is required only when the record's authorship was observed.** With no
  observation in the git-ignored `.specrew/runtime/review-authorship.json`, `Test-ReviewDerivedIndependenceBlock`
  (`validate-governance.ps1:1012-1072`) reads the state as `unattributed` and only warns. 203 iteration 002's review.md
  has none, so the maintainer's exception for the missing block (about 13:07 local on 2026-11-26) was never used,
  locally or in CI. The rule's comment says records written after the block existed "meet the full standard
  immediately"; that holds only on the machine that observed the writing. The question for the next bug bash: should
  the observation travel with the record, or should a fresh checkout read absence differently?

- **The identity file says "No active feature" while it names the active feature** (seen after 203's retro sync,
  2026-12-01; passed by the reviewer session). `.squad/identity/now.md` has `focus_area: "No active feature"` and a body
  that begins "No active feature. Last completed: Feature 206 (206-bug-bash)...", while its own
  `session_state_feature` is `203-beta5-stabilization` at boundary `retro`. Not new from the retro sync: the same focus
  line and body were there at `cf883ac0a` (and the `updated_at` of 2026-11-16), beside the session-state lines the
  boundary syncs rewrite. So the syncs refresh the session-state lines and never the focus line or the body. A reader
  of the focus line, a human or a session start, is told no feature is active. Related: the
  `project-path-resolution-regression` decline case reads the feature this file names (the entry after B5F-096 above);
  it reads the session-state line today. Candidate: the boundary sync writes the focus line and body from the same
  session state, or drops them.

- **A peer session's message is answered as the human's unrecorded verdict** (203, 2026-12-01, at the retro stop;
  iteration 002 DRIFT-065). A message from the reviewer session arrived in the crew's Claude session as a user-role
  turn while the retro crossing was pending. It contained `approved for retro` in its body. The prompt hook classified
  it as a reply and wrote "your reply was received but NOT recorded as a verdict for 'review-signoff -> retro'. It
  reads as 'none' because '<cross-session-message from=...' comes before the phrase ... send a message whose FIRST
  characters are: approved for retro"; the Stop hook then ordered the agent to say it to the human word for word.
  Nothing was recorded and the crossing stayed pending, which is right; the notice told the human their reply was
  refused when they had typed nothing. The same family as G1 (a non-human turn classified as a reply). Candidate: a
  turn the ledger or the host marks as a peer message is not classified as a verdict reply and gets no notice.

- **An unspent reset approval is silent and has no way back** (203, 2026-12-01; iteration 002 DRIFT-066). At the
  coverage block the maintainer typed `approved for allowance reset` (20:49:44 local). It was recorded as
  `.specrew/review/allowance-reset/pending-allowance-reset.json` (`hook-captured-user-prompt`, `spent_at` null), and
  the prompt hook said nothing at that turn.
  - It changes nothing until an agent runs `specrew review --remediate allowance-reset --ack-reason "<why>"`
    (`specrew-review.ps1:978-1050`), which needs a reason the bare line does not carry. The only notice that a step
    and a reason were owed came from the crew's reply: "I haven't run the reset: the reset command needs your reason,
    and you didn't give one."
  - The reviewer session's reading: the approval has no withdrawal and no expiry (`Get-SpecrewAllowanceResetAuthorization`,
    `HumanAuthorityStore.ps1:3507-3526`, returns it until `spent_at` is set); the block's condition
    (`specrew-conformance-provider.ps1:1726-1747`) does not read it, so typing the line does not quiet the block; the
    phrase recognizer (`Test-SpecrewAllowanceResetPhrase`, `HumanAuthorityStore.ps1:3372-3384`) accepts a tail after a
    dash and stores the whole line, so a reason could ride on the typed line, while the block's menu
    (`specrew-conformance-provider.ps1:2138`) offers the bare phrase only and never says a reason is owed.
  - Measured on a throwaway copy (2026-12-01): the reset run from a project copy refused, naming the pinned engine
    ("this project runs its reviewed engine from the pinned copy ... Run the same review from the pinned copy"); run
    from a pinned engine at `f4a218411`, it accepted the copied capture, printed "Your review rounds are topped up ...
    The reset grants one fix round and one verification round", stamped `spent_at`, and left the sign-off records, the
    override files and the verdict history unchanged.
  - Candidates: say at capture what the reset still needs (the reason, the run); offer the line with its reason in the
    block's menu; let a pending reset be withdrawn or expire.

- **A stale line in the implementer agent's file.** `.claude/agents/implementer.md:62` says the feature-closeout sync
  clears `.specify/feature.json` and sets the session inactive; since 202 T032 that happens only at the feature-closeout
  approval (`shared-governance.ps1:4908-4925`, then :9079-9153).

- **The feature closeout dashboard keeps the pre-verdict banner** (203, 2026-12-02; passed under the maintainer's
  03:39 decision of 2026-11-23). The feature's `closeout-dashboard.md`, auto-rendered by the feature closeout sync
  (captured 2026-12-02T00:08:02Z), carries "AWAITING YOUR VERDICT ... is NOT human-authorized" for the
  iteration-closeout -> feature-closeout crossing and "Last authorized boundary: iteration-closeout". The verdict was
  recorded at 09:36:55 local and the file was not redrawn (last written 02:08 local). The iteration-level dashboard is
  redrawn after its verdict: the sealed `iterations/002/dashboard.md` was captured at 2026-12-01T22:43:33Z, three
  seconds after the iteration-closeout verdict, with phase ITERATION-CLOSEOUT and no banner; the banner and phase RETRO
  the reviewer session read were in the arrival render that the approval replaced. Candidate: redraw the feature
  closeout dashboard at its verdict, as the iteration one is.

- **The first task of the show-stopper fix feature: rewrite `self-repo-review-integrity.tests.ps1`** (203, 2026-12-02,
  after the merge of main). The full sweep of `074b5be02` was red on lane `f203-i001-verdict-review`. The suite takes
  the newest numbered iteration under `specs/203-beta5-stabilization/iterations` (lines 18-25), sets it to reviewing in
  a copy of the tree, and expects the validator to reach W43. Since iteration 002's closeout seal (`04f989783`) the
  newest iteration is sealed, and the validator stops first on `closed-iteration-edited` ("Closed iteration
  specs/203-beta5-stabilization/iterations/002 was edited after its closeout seal: plan.md, state.md"). Run alone in
  throwaway worktrees, it failed with that text at `9863870e5` (before the merge) and at `074b5be02`: the seal is the
  cause, not the merge. Its own header records the same failure for iteration 001. CI does not run it, so every push
  after the seal was green.
  - On the maintainer's word, relayed: "fix both now on the 203 branch, then a full sweep, then push" (11:26 local,
    2026-12-02). The suite was taken out of the `f203-i001-verdict-review` command in `.specrew/verification-plan.json`
    (`d863aad55`). The test file stays in the tree, unrun, for its rewrite; nothing else in the plan changed.
  - Unnamed, it turned `tests/unit/every-suite-is-named-by-a-lane.tests.ps1` red in the next full sweep (`50e923173`),
    so on the maintainer's second word, relayed ("203: add the census exclusion for the sealed-iteration test, full
    sweep, push on green", 12:44 local), it is excluded from the test census with its reason (`9e2527ddc`,
    `tests/support/test-census.ps1`, the T014/T015 rulings block). The rewrite removes that exclusion entry and names
    the suite in a lane again, or the census guard will not see it.
  - Why it could not wait: the review preflight runs every command of the plan the reviewed tree carries.
    `Invoke-ReviewCampaignFrozenVerification` (`review-campaign-orchestrator.ps1:338`) reads the plan with
    `Get-ContinuousCoReviewSelectedVerificationPlan` (`verification-plan-runner.ps1:321-325`, from the snapshot, at
    :354), runs it (:398), and on a failed command returns `verification-command-failed` before evidence injection,
    claim or spend (:482-502). So every review round on this plan would have stopped there, the next feature's first
    one included.
  - The failure text was hidden: the plan's command runs each suite with `*> $null` and prints only "f203 i001 verdict
    review suite FAILED: <file>", so the sweep had no reason to show, and the lane's worktree is removed after the run.
    Candidate: keep each failed suite's output tail in the lane result.
  - A stale label in the same plan: `iteration-001-governance-203` reads "Explicit governance validation of the ACTIVE
    iteration - feature 203 iteration 001", and iteration 001 has been sealed since 2026-11-16. It is green (the check
    passes while the sealed files are untouched); its label carries three earlier re-points of the same class.
    Candidates: the rewrite takes the active iteration from the session state, or builds its own fixture iteration, so
    no closeout can turn it red; plan commands name the active iteration instead of a number.
  - The same sweep's other red was a merge interaction, not this class: main's new
    `tests/unit/squad-install-pair.tests.ps1` names `specrew-update.ps1` and `specrew-init.ps1` with no private home,
    so `test-home-isolation.Tests.ps1` named it an offender. Fixed with the guard's own not-a-writer note (`b6c09edd4`).
    Tied to 203 by path and green: `iteration-001-governance-203`, and `hook-run-git-snapshot.tests.ps1:27` (a start
    context naming 203 iteration 002 as active, in a clone).

## Fixed in 203, for Completeness

- **Item 8 (HO-206-5), suites that rewrite the real home's hook files**: B5F-039, test first (`77bd4a2e2`, `b69cc5caf`),
  guard `tests/unit/test-home-isolation.Tests.ps1`.
- **Item 13 (HO-206-8), a supervisor still running after a failed lease handoff**: 203 T015 part 1 (RED `5388a5f13`,
  fix `fcafd224f`), guard `co-review-service.Tests.ps1`.
- **Item 61, campaign findings demoted for a missing "Failure scenario:" clause**: B5F-017, `d3ab3f21c`, guard
  `reviewer-prompt-contract.Tests.ps1` (its context at line 119 renders the campaign prompt).
