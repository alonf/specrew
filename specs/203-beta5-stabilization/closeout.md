# Feature Closeout: 203 Beta5 Stabilization

**Schema**: v1
**Feature**: 203-beta5-stabilization
**Branch**: 203-beta5-stabilization
**Closed**: 2026-12-02
**Status**: COMPLETE — merged into main as `52d8c3ef1` (pull request #4100, 2026-12-02); a release and a tag each
still need their own human authorization. Corrected in place by feature 207's first records commit: this line first
said "branch-ready evidence only" and listed the merge of main, the merge into main and the pull request as still
needing authorization; each was authorized and done on 2026-12-02 (After the Verdict)
**Closer**: Claude (code writer), authorized by the maintainer: iteration 002's review-signoff, retro and
iteration-closeout verdicts typed 2026-12-01 and 2026-12-02; the feature-closeout gate presented at this closeout

## Summary

Feature 203 stabilized the beta5 approval and review machinery: a verdict is recorded once from the human's typed turn
and never from a quoted, pasted, repeated or peer phrase; the review campaign runs on one granted budget with stops
the human answers; and the live hooks run a pinned, reviewed engine. It ran two iterations:

- **Iteration 001**: 12 tasks passed (T001 to T008, T011 to T014), reviewed in rounds A to E; signed off on the partial
  path with round E's two majors carried to iteration 002.
- **Iteration 002**: 16 tasks, 15 passed and one deferred (T027), reviewed in six rounds; signed off on the partial path
  with round 6's major deferred to the show-stopper fix feature after 203.

Fixes ran under the rule of a failing-test commit first, one bug per fix commit. The maintainer's home hook files were
hashed around every suite, lane, round, sync and dry run, and none changed.

## Delivered Scope

| Iteration | Closed | Scope | Review | Status |
| --- | --- | --- | --- | --- |
| 001 | 2026-11-16 | 12 tasks, 28.5/20 SP: host facts (T001); the live engine pin (T002); the typed act, its writer and verdict pairing (T003 to T005); the not-recorded reporter (T006); the round budget and the orchestrator loop with stops and the sign-off listing (T007, T008); the stop check on the reply's decision parts (T011); audit and correlation (T012); the test evidence suite (T013); the pin advance to `da78b600` and the Claude capture check (T014) | rounds A to E; partial sign-off (DRIFT-085), round E's two majors carried | complete |
| 002 | 2026-12-02 | 16 tasks (15 passed, T027 deferred), 21/20 SP plus rework: the invoker's exited-child output (T017); the supervisor wait (T015); HookRenderDedupe without the wall clock (T016); the second top-up fixture (T018); the tracked `.antigravitycli/` link removed (T019); round E's two majors (T020, T021); the sign-off gate's records-only rule (T022); phase lines (T023); the hook cost (T025, launcher half not redeployed); the t008 lane measured (T026); the capture walk on Copilot and Codex (T028); the spec amendment (T029); main merged in (T030); the feature-aware sync reader (T031); T027 deferred | six rounds; partial sign-off (2026-12-01 14:38:59 local), then `approved for review-signoff` (19:24) | complete |

## Tests and Validation

- **CI**: Specrew CI, Test and Cross-Platform Validation were followed to their end on every push.
  - `177fe5d6d` was red once on `journal-fault-injection.tests.ps1` case (e) on Linux (4,009 lines for 4,000
    appends); the maintainer's relayed word "203: rerun the failed job once" (22:06 local, 2026-12-01) and the rerun
    passed. The suite is on no rerun list; the sighting is in the hand-back, item 27.
  - The iteration-closeout head `04f989783`: green on all three, every job on its first attempt, no rerun: Specrew CI
    run 46763137735 (6 jobs), Test run 46763137837 (1 job), Cross-Platform Validation run 46763137885 (8 jobs),
    concluded by 01:31 local on 2026-12-02.
- **Full sweep**: `f4a218411`, 21:15 to 22:10 local on 2026-11-30: 339 of 339 suites and all eleven lanes, home hook
  files unchanged; the pin advanced to it at 22:57 local on the maintainer's typed `advance the pin` (DRIFT-062).
- **Capture walk (T028)**: Copilot (2026-12-01 01:14 to 02:17 local) and Codex (10:26 to 10:41 local) each recorded the
  typed verdict once and nothing from the quoted, pasted or repeated phrase (DRIFT-062).
- **Governance validator**: PASS on each pushed head, scoped to the changed iterations; both iteration seals in place.
- **Not run at this closeout**: a full sweep of the closing head. The code has not changed since `f4a218411`'s sweep;
  every commit after it is records only. The sweep on the combined tree belongs to the merge of main.

## Known Warnings, with Dispositions

- **No derived independent-review block in either review record**: the block is computed from the local review store
  and does not match CI's derivation (feature 205's DRIFT-012); each record says what its independence rests on.
- **The review-coverage line counts records as source**: `plan.md` and the hand-back note are counted as changed
  source since round 6 (B5F-075, T024, moved to the follow-up feature). No code changed after round 6.
- **The review allowance reset is recorded and unspent**: the maintainer typed `approved for allowance reset` at
  20:49:44 local on 2026-12-01 at the coverage block; on the reviewer session's recommendation after the maintainer's
  question it was never run (DRIFT-066). It has no expiry and no withdrawal path (hand-back).
- **The hook launcher is not redeployed**: T025's launcher half (DRIFT-041, the hardening gate's operational row).
  The live hooks run the pinned engine at `f4a218411`.
- **The feature closeout dashboard is a pre-verdict snapshot**: `closeout-dashboard.md` carries the "AWAITING YOUR
  VERDICT" banner for this closeout's crossing and was not redrawn at the verdict (hand-back). Corrected after the
  verdict: this line first said the sealed iteration 002 dashboard carried the banner and phase RETRO; that was the
  arrival render, which the iteration-closeout approval replaced (the sealed file was captured at
  2026-12-01T22:43:33Z, phase ITERATION-CLOSEOUT, no banner).
- **The coverage block is open at this closeout**: three files counted as changed source since round 6, none of them
  code: the hand-back note, iteration 002's `plan.md`, and the iteration seal the closeout approval wrote
  (`.specrew-iteration-seal.json`, not on the classifier's record list). This record is classified as a record
  (`closeout*` at the feature root) and moves no count. The answer is the maintainer's.

## Branch Hygiene

- The branch `203-beta5-stabilization` is pushed and in sync with `origin/203-beta5-stabilization`; the working tree is
  clean.
- The 13 sealed files of iteration 002 and iteration 001's sealed set were not edited after their seals.
- At the closeout the branch was 561 commits ahead of `origin/main` (`490760725`) and 9 behind, and `git merge-tree`
  showed main merging in without conflicts. Corrected in place by feature 207's first records commit (the line was
  written in the present tense): main was merged in as `a5aff5a69`, and the branch was merged into main as `52d8c3ef1`
  (After the Verdict).

## What This Closeout Does Not Authorize

Merging main into 203, a pull request, merging into main, a release, a tag, a publish, a pin move, a hook redeploy or
the allowance reset. Each needs its own typed authorization.

## Carried Items

- **The show-stopper fix feature after 203**: round 6's `finding-15dd36faa8e90cb6`, a review-stop answer lost after a
  successful recovery reservation gets no report (DRIFT-061); the maintainer's typed defer, 2026-11-30 21:13:25 local,
  and `approved for partial review signoff - round 6 major finding-15dd36faa8e90cb6 deferred to the show-stopper fix
  feature after 203; it fails closed` (2026-12-01 14:38:59 local); decision f203-i002-gap-ledger-deferrals.
- **The follow-up feature**:
  - US4 to US7, FR-012, FR-013 and FR-044, by the spec amendment (T029, TG-003); with them T009 (the scoped late-fix
    round) and T010 (host-reported token usage).
  - T027, the live `stop the review here`: "203 T027: check it live in the follow-up feature" (relayed, about 13:07
    local on 2026-11-26).
  - Round 6's `finding-feabee023d9ebef3`: "yes, move it to the follow-up feature" (relayed, 11:18 local on
    2026-12-01).
  - Round 5's `finding-2f9ca15060fe18b2`: "203 minor finding 2f9ca150: move it to the follow-up feature" (relayed,
    about 13:07 local on 2026-11-26).
  - T024 (B5F-075, the coverage line): "203 T022: 1" (2026-11-16 14:17 local); B5F-076, B5F-073, B5F-072, the rest of
    B5F-051's census, B5F-080 and B5F-092, by the maintainer's decisions cited in iteration 002's plan (Notes, Moved
    out).
  - All under decision f203-i002-gap-ledger-deferrals.
- **Bug bash 2**: round 3's `finding-9cc1155f2c83f5f7`, the host-tool-folder remainder (the maintainer's typed defer,
  2026-11-23 20:04:56 local; f203-i002-gap-ledger-deferrals), and every item in `handback-to-next-bug-bash.md`.
- **Iteration retro actions**: listed in each iteration's `retro.md`, owners named.

## After the Verdict

- **Verdict**: `approved for feature-closeout`, typed by the maintainer, recorded at 09:36:55 local on 2026-12-02
  (verdict 15, iteration-closeout -> feature-closeout, at `90efa85db`, `hook-captured-from-transcript`). The
  approval cleared `.specify/feature.json`'s feature directory; nothing is pending.
- **Coverage**: the maintainer's `continue without coverage until the review phase` was recorded at 01:36:27 local
  on 2026-12-02, with three files counted (none of them code). The hand-back edits in the post-verdict commit move
  counted source again.
- **The reviewer session's ruling, labelled theirs**: this record could be written and committed while the coverage
  block was open, because the engine classifies `closeout*` at the feature root as a record
  (`shared-governance.ps1:9271`) and it moved no count; every hand-back edit was held until after this verdict, so the
  maintainer's coverage answer would not be re-armed by the crew's own edit.
- **Main merged in after the closeout**: on the maintainer's word, typed in the reviewer session at 09:49 local on
  2026-12-02 and relayed, "203: merge main into 203, run the sweep, and push on green". Merge commit `a5aff5a69`
  (`9863870e5` with `origin/main` `490760725`, nine commits: the Squad CLI and SDK installed as a pair by init and
  update, its unit suite, the Ubuntu job that lets init install Squad itself, proposal 142's amendment), no conflicts;
  all 174 extension runtime hash entries match. By that word the push waits for a green full sweep of the head
  carrying this record, with the home hook files unchanged.
- **The sweep of the merged head was red, and two fixes followed**: the full sweep of `074b5be02` (10:15 to 11:11
  local, 1,500 s limit) ran 340 suites with one red and 9 of 11 lanes green; the home hook files were unchanged before,
  during and after. Nothing was pushed and nothing was rerun.
  - `tests/unit/test-home-isolation.Tests.ps1` (also lane `f203-i001-t008-suites`), a merge interaction: main's new
    `tests/unit/squad-install-pair.tests.ps1` names the updater and init with no private home. That suite runs no npm,
    no specrew command, no init and no update (its own header).
  - Lane `f203-i001-verdict-review`, on `tests/integration/self-repo-review-integrity.tests.ps1`: run alone in
    throwaway worktrees (the reviewer session's ruling, evidence only, home unchanged), it failed with the same
    `closed-iteration-edited` text at `9863870e5` and at `074b5be02`. The cause is iteration 002's closeout seal, not
    the merge; CI does not run it.
  - The maintainer's word, typed in the reviewer session at 11:26 local on 2026-12-02 and relayed: "fix both now on the
    203 branch, then a full sweep, then push". Changed: the guard's not-a-writer note in `squad-install-pair.tests.ps1`
    (`b6c09edd4`), and the suite taken out of that one command in `.specrew/verification-plan.json` (`d863aad55`). Not
    changed: product code, `self-repo-review-integrity.tests.ps1` itself (kept, unrun, for its rewrite as the first task
    of the show-stopper fix feature; hand-back), and every other suite and lane. The maintainer's coverage answer was
    recorded at 11:26:57 local, before the first edit. The push waits for a green full sweep of the head carrying this
    record.
- **The second sweep was red too, on a guard nobody checked**: the full sweep of `50e923173` (11:30 to 12:29 local)
  cleared both earlier reds and was red on one suite, `tests/unit/every-suite-is-named-by-a-lane.tests.ps1` (also lane
  `f199-class-guards-a`); the home hook files were unchanged. Taken out of the plan's command, the sealed-iteration
  suite was named by no lane, CI step or release manifest, and that guard requires each test to be named or excluded
  with its reason. Nothing was pushed and nothing was rerun.
  - Both misses are recorded: the crew checked only that nothing read the command's id, and the reviewer session
    recommended the plan change without checking the guard either (its own account).
  - The exclusion was proven first in a throwaway worktree at `50e923173` on the reviewer session's ruling (evidence
    only): the guard passed all 96 assertions, the sweep driver's own tests, `full-sweep-direct-exit.tests.ps1` and
    `test-home-isolation.Tests.ps1` passed, and lanes `f199-class-guards-a`, `f199-class-guards-b`,
    `f203-i001-verdict-review` and `f203-i001-t008-suites` passed; the home hook files were unchanged.
  - The maintainer's word, typed in the reviewer session at 12:44 local on 2026-12-02 and relayed: "203: add the census
    exclusion for the sealed-iteration test, full sweep, push on green". Changed: one entry in the test census's
    exclusions (`tests/support/test-census.ps1`, `9e2527ddc`), a red suite excluded by the maintainer's ruling (FR-012)
    with its reason. Not changed: product code, the suite itself, and every other suite, lane and support file. The
    push waits for a green full sweep of the head carrying this record.
- **Not authorized by this closeout**: merging main into 203, the pull request, the merge into main, a pin move, a hook
  redeploy and the allowance reset. Corrected in place by feature 207's first records commit: this line was written
  before the merge of main and still read as if none of these had happened (it cited a read-only `git merge-tree`
  against `490760725`, and that two of main's nine commits change `scripts/specrew-update.ps1`, a home writer). Since
  then the merge of main (above), and the pull request and the merge into main (below), were each done on the
  maintainer's own relayed word. The pin move, the hook redeploy and the allowance reset are still not authorized.
- **The third sweep was green, and the branch was pushed**: the full sweep of `ea58f1d96`, the head carrying the record
  above, ran 340 of 340 suites and 11 of 11 lanes green (the reviewer session's statement to the feature 207 crew on
  2026-12-02; the sweep's own output is not in the repository, and whether the home hook files were hashed around it
  is not in what that crew was given). The push followed, and its three workflows concluded success on `ea58f1d96`,
  each on its first attempt: Specrew CI run 46874952145, Test run 46874952130 and Cross-Platform Validation run
  46874952078, all started at 13:49:12 local (read from GitHub by run id by the feature 207 crew).
- **The pull request and the merge into main** (from the 203 crew's note of 2026-12-02, written for this commit and not
  itself in the repository; the state, the times, the head and the merge commit were checked on GitHub by the feature
  207 crew; times are local):
  - Pull request #4100, `203-beta5-stabilization` into `main`, opened at 17:22.
  - The maintainer's word, typed in the reviewer session at 17:21 and relayed, as the note records it: "203: open the
    pull request, and merge it with the admin bypass once its required checks are green". It covered this one pull
    request only.
  - All 30 check entries passed for head `ea58f1d96`, each check once on the push event and once on the pull_request
    event; none was red, cancelled or skipped. The four required checks (Lint, Deterministic gate, Contract lane, test)
    passed. The pull-request runs: Specrew CI 46913763395, Test 46913763084 and Cross-Platform Validation 46913763049.
  - Merged at 17:53:52 by the repository owner with `gh pr merge 4100 --merge --admin`, matched to head `ea58f1d96`: a
    normal merge commit, no squash and no rebase. The admin bypass passed over one thing: main's protection asks for
    one approving review, and GitHub does not let an author approve their own pull request. The earlier merges of the
    same kind are #4099, #4098 and #3918.
  - Merge commit on main: `52d8c3ef1f739f62ed48522c1b898bb30555e175`, parents `490760725` (main) and `ea58f1d96` (203).
    Its tree is the tree of `ea58f1d96` (`596d6e089df3`), so the tree that was swept is the tree on main.
  - The branch `203-beta5-stabilization` is kept, at `ea58f1d96` on origin.
- **CI on main for `52d8c3ef1`** (push event; from the same note, each run checked by id by the reviewer session and by
  the feature 207 crew): every run passed on its first attempt, with no job red, cancelled or skipped. Specrew CI
  46920207701 (six jobs, finished 18:26:20), Specrew Project Sync 46920207734 (one job, 18:10:01), Cross-Platform
  Validation 46920207912 (eight jobs, 18:00:52) and Test 46920207885 (one job, 17:58:52).
- **Not recorded here**: the note's open points, which are the 203 claim still in `.squad/active-features.yml`, the
  rules whose end condition was "until 203 merges", and the decisions on the pin and the hook launcher. They go to
  feature 207's own records (`specs/207-show-stopper-fixes/`).
