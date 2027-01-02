# Drift Log: Iteration 003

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

**Total drift events**: 35
**Resolution rate**: 97% (34/35 resolved; DRIFT-001, DRIFT-003, DRIFT-006 to DRIFT-021 and DRIFT-023 to DRIFT-035, records; DRIFT-002 by the plan
approval, which showed the figure of 15.25; DRIFT-004 by the maintainer's word to push, typed in the crew's window;
DRIFT-022 by the maintainer's decision on the finished workshop, built as T032, its other lines being proposals;
DRIFT-005 open, an observation for the reviewer session)
**Specification drift**: Amendment 4 (2026-12-31), shown at this iteration's plan boundary and approved with the plan

## Events

### DRIFT-001 — The list for the release after beta45: where each item comes from, and what the crew's reading changed in proposal 224 (records, iteration 3)

- **Where the list comes from**: iteration 002's retro (actions 1, 4 and 5), the reviewer session's proposal 224
  ("A Review That Ends"), and the crew's reading of both against the code at `e4738acce` on 2026-12-29 and
  2026-12-30. Nothing was run for the sizes. The maintainer's three decisions are in spec.md, Amendment 4.
- **The items and their sizes**: the release-check test repair 0.25 (T001); the lane split 0.5 (T002); the derived
  block's check, B5F-049, 0.5 (T003); the four prepared commits for `finding-c29032ccadd66368` 0.5 (T004);
  proposal 224 at 12.25 (T005 to T018); the two rules about the verdict line 0.5 (T019); the review command's exit
  code 0.25 (T020); the tests that pass without judging anything 0.5 (T021). Together 15.25 of 20.
- **What the reading changed in the proposal before it was committed** (`4106338a6`): the coverage rule the first
  draft relied on is not reached on the campaign path, so the next iteration's review must be given carried paths
  by name; the lineage function is called at every intake and only its matching half is unused; a decision stores
  no reason; acceptance is for a whole result, not for one finding; the state with an empty list is refused under
  two names, on the reviewed tree and after the record is committed; and the packet names the open findings and
  only counts the deferred and dropped ones. The first of these was an error of the crew's own sizing.
- **Not on the list**: the two minor findings of iteration 2's first round, the journal concurrency flake, and the
  other items of the retro's action 4 that the plan names under "After this iteration".
- **Class closure**: NONE — records; each item's closure comes with its task.
- **Effort**: records; none.

### DRIFT-002 — Half a point the crew had not counted: the way a fix is recorded (the crew's sizing error, iteration 3)

- **What happened**: the crew sized fix forward at 4.5 on 2026-12-29, when how the engine learns of a fix was still
  open, and counted nothing for it. The proposal's revised text makes it a requirement of its own (its FR-003,
  here FR-084): a new kind of stored fact, a switch on the review command, and a check. The crew saw the gap when
  it read the revised draft, at 18:01 local on 2026-12-30.
- **Why it matters**: the maintainer had said yes to the list six minutes earlier, at about 14.75 points. With the
  half point the proposal is 12.25 and the list 15.25, of the 16 the retro asked for. 0.75 is left for what they
  add while the iteration runs.
- **What was done**: reported to the reviewer session the same evening; the committed proposal carries 12.25 and
  the plan carries 15.25. The plan approval is where the maintainer sees the figure.
- **If they want the room back**: T019 leaves first, then T021 (the plan's order of leaving out).
- **Resolved**: the plan packet showed 15.25 against 14.75, with the order of leaving out. The maintainer approved
  the plan as it stands at 01:54:00 local on 2026-12-31 (crossing `33549be2`, bound to `496c09b7e`).
- **Class closure**: NONE — a size given by reading before the mechanism was chosen. The plan's Notes name the
  three places where the remaining sizes are least certain.
- **Effort**: 0.5, in the plan as T013.

### DRIFT-003 — The plan stage of iteration 3: the scaffold's quality folder filled now, and two tasks in another order than the proposal's (records, iteration 3)

- **The scaffold**: the iteration scaffold wrote `state.md`, `drift-log.md` and the `quality` folder for iteration
  003 at about 00:42 local on 2026-12-31. The escalation line of the scaffolded drift log no longer names a person
  (FR-075, built in iteration 2, held). The scaffolded hardening gate still carries the verdict `blocked` and
  placeholder text.
- **What was done**: as in iteration 002 (its DRIFT-004), the hardening gate was filled at plan time with this
  iteration's five concerns and their controls and its verdict set to `ready`; the quality evidence names the
  profile the earlier iterations used and the measurements T001 and T002 owe. Some controls in the gate go a step
  past the proposal's text, and are the crew's: a recorded fix written twice leaves one fact, and a carried finding
  is given to the next campaign once.
- **The baseline in `state.md`** is `4106338a6`, the commit that added proposal 224. It holds records only on top
  of `e4738acce`, the head iteration 2 closed on.
- **The order**: the proposal builds its FR-014 and FR-012 together and its FR-010 and FR-011 after them. The plan
  designs the two together (T005's first commit) and builds the unchanged-place rule (T008) after the earlier-id
  field (T007), because T008's cases cannot be written without that field.
- **No design analysis**: none is written for this iteration (the iteration plan's Notes say why).
- **To check again at before-implement**: the gate's rows against the tasks as approved.
- **Class closure**: NONE — records of the plan stage.
- **Effort**: records; none.

### DRIFT-004 — The word to start arrived in the reviewer session's window: the work part is relayed, the push part waits (process, iteration 3)

- **What happened**: at 00:31:33 local on 2026-12-31 the maintainer typed one message in the reviewer session's
  window. Its first two sentences are a work decision (spec.md, Amendment 4, the third decision). Its last sentence
  is about pushing this iteration's commits.
- **How it was read**: by the standing rules a work decision may be relayed with its words and its time. A word to
  push counts only when the maintainer types it in the crew's own window. The reviewer session relayed the first
  and said the second gives the crew no permission.
- **What was done**: the proposal and the plan stage were committed locally. Nothing was pushed; the branch on the
  server stayed at `e4738acce`.
- **Open until**: the maintainer types their word to push in the crew's window. Until then no boundary sync that
  needs the commits on the server is run.
- **Resolved**: the maintainer typed the word in the crew's window at about 01:26 local on 2026-12-31: this
  iteration's commits may be pushed to the 207 branch under the conditions of iteration 002 (the previous push
  green, markdownlint and governance first, CI followed, never main, no pull request). The previous push was green;
  the six commits were pushed (`e4738acce..496c09b7e`); Test 52862110443, Cross-Platform Validation 52862110481
  and Specrew CI 52862110464 ended green, with no rerun. The plan sync ran after that. This entry was closed after
  the plan verdict, so that nothing was committed between the recorded stop and the answer to it.
- **Class closure**: NONE — the standing rule held; nothing to change.
- **Effort**: records; none.

### DRIFT-005 — The tasks stage, and what the plan stop of a new iteration showed about the last one (records and one observation, iteration 3)

- **The tasks stage**: the iteration 003 section of `tasks.md` was written after the plan verdict: 21 entries
  without checkbox lines, 15.25 points, the order, and the traceability both ways. The file's title now names
  three iterations. Two entries say more than the plan's row: T003 names one whole-repository run of the check
  with the switch for closed iterations, because the check's scope changes; T001 names the reading of both lane
  files, the CI registry, the workflow files and the census before its commit. Both are standing practice of this
  crew, not new scope.
- **The observation**: the plan stop of iteration 003 carried a coverage line about iteration 002's review ("2
  source file(s) and the iteration's plan.md changed since; 2 of 4 rounds remaining in campaign
  cmp-207-show-stopper-fixes-i002"), followed by the true statement that iteration 003 has no campaign yet. The
  line was shown to the maintainer word for word, as the stop asks. At the plan stop of a new iteration, the
  closed iteration's remaining rounds and changed files decide nothing. It is not a defect of this iteration's
  scope and nothing was changed; it is reported to the reviewer session for the list after beta46.
- **Also seen again**: the plan sync warned that it expected the feature closeout next and received a plan, as at
  iteration 002's plan stop. The feature is open and a later iteration's plan is the ordinary next step.
- **Class closure**: NONE — records, and an observation outside this iteration's scope.
- **Effort**: records; none.

### DRIFT-006 — Before implementation: the hardening gate's rows against the tasks as approved (records, iteration 3)

- **The tasks verdict**: the maintainer approved the tasks as they stand at 03:03:34 local on 2026-12-31 (crossing
  `cb22c970`, bound to `73b10f968`). CI on that commit was green: Test 52866788165, Cross-Platform Validation
  52866788139, Specrew CI 52866788177.
- **The check DRIFT-003 owed**: every task the gate names exists in the approved task list (T001 to T005, T007,
  T008, T010 to T013, T015, T017, T018, T020 and T021). The five concerns are all `addressed`, none carries a
  placeholder, and the verdict is `ready`.
- **Three controls in the gate that the task entries do not spell out**, and that bind the tasks all the same:
  for 003 T013, a negative case for a fixing commit outside the branch, and a second fact for the same finding
  with another commit shown beside the first with the newer one checked; for 003 T017, a carried finding given to
  the next campaign once also when that campaign's first launch is repeated after an interrupted run; for 003
  T004, two writes to one file by one sync undone together or not at all. Each is built as a case of its task.
  The task list is not edited after its approval; this entry and the gate carry them.
- **The reviewer session's ruling**, sent at about 03:10 local on 2026-12-31 after it read `258cb0e6d` and
  `9a55d8cd2`: the three controls stay as cases inside T013, T017 and T004, with no scope change and no points.
  Its three notes for the build: the fixing commit outside the branch is the ancestor check the plan already
  states for the recorded fix, shown by a negative case, and not a second refusal; if building it turns out to
  need a refusal with a name of its own, the crew stops and brings it to the reviewer session first. For a second
  fact for the same finding, the newer one is checked and the older one is shown beside it; nothing is deleted or
  rewritten in the store. For the repeated first launch, a carried finding appears once in the scope the reviewer
  receives, and the repeat must not lose it either. The maintainer saw the three controls and the ruling in the
  before-implement packet and approved implementation at 03:43:39 local on 2026-12-31 (crossing `3cf6dd9c`,
  bound to `9a55d8cd2`).
- **The readiness line before the approval**, as the readiness check printed it: blocked for implementation,
  because this iteration's cycle is authorized through the tasks step and the before-implement approval is the
  maintainer's typed line. That is the expected state at this stop.
- **Class closure**: NONE — records of the before-implement stage.
- **Effort**: records; none.

### DRIFT-007 — 003 T001: the release-check tests judge their closed fixtures again (records, iteration 3)

- **Before, on `7819ebe5d`**: `tests/integration/validator-hardening-iteration2.ps1` ended with exit code 1 and 13
  failed checks in 101 seconds, and `tests/integration/substantive-interaction-model-boundary-discipline-test.ps1`
  with exit code 1 and 1 failed check. Together the fourteen the plan names. The cause is iteration 2's change to
  the governance check: a closed iteration is not judged unless the caller passes the switch for closed iterations,
  so a case that expects a refusal on a closed fixture gets a pass.
- **The change, `9b819d616`, tests only**: five files are byte for byte those of the release branch (read at
  `e026e6a4d`): the two halves of the hardening test, their support file, the boundary-discipline test, and the
  unit test whose one comment names the new file. The old file is removed. Three files were edited by hand: the
  release check's list, the test that checks every suite is named by a lane, and the limit table of the sweep
  script, where the one entry of 1800 seconds became two of 2400.
- **Not taken from the release branch**, because they belong to that branch's own work: in the lane-naming test,
  the fixture sweep's own runner folder and the two census workflows in its list of workflows; in the release
  check's list, two census suites that do not exist here; in the sweep script, every limit other than the two.
- **The places read for the old file's name before the commit**: both lane files
  (`.specrew/verification-plan.json` and `.specrew/verification-plan.signoff-lanes.json`), the workflow files,
  the support folder and the release check's list. Only the three hand-edited files named it as a suite.
- **Left as it is, and reported**: `tools/maintenance/sweep/t008iii-list.txt`, the default list of a maintenance
  sweep tool, still names the removed file at its line 119, on this branch and on the release branch alike. It is
  outside this task's files, and changing it here and not there would make the two branches differ.
- **Fixed after all, by the reviewer session's ruling of 2026-12-31** (about 04:20 local): the line is T001's own
  leftover, since T001 removed the file it names, and with it the maintenance sweep would leave both halves out.
  The one line became the two new paths, in the list's own order, in a follow-up commit of T001; no points, no new
  task. Checked first: only `tools/maintenance/sweep/sweep-full.ps1` reads the list, as its default; it counts the
  lines for its report and compares the count with nothing; no test, lane or workflow reads the list. The release
  branch receives the line at the merge, and the reviewer session tells the CI speed crew.
- **After, on the committed tree at `9b819d616`, one suite at a time**: the approval-reuse half green in 409.9
  seconds; the over-claim half green in 400.3; the boundary-discipline test green in 17.9; the lane-naming suite
  green; `tests/unit/overclaim-dirty-check-separator.tests.ps1` 6 of 6. The structural set, all green:
  path-identity (17 passed, 1 skipped), twin-copy-parity, ProviderMirrorParity, deployed-extension-integrity (7 of
  7), no-automatic-variable-collisions (4 of 4), no-internal-ids-in-emitted-strings (5 of 5), test-home-isolation
  (5 of 5), host-coupling-firewall. In the entries that follow, "the structural set" means these eight.
- **The over-claim half runs the start script** inside a temporary project it builds, with the user profile path
  pointed at a temporary file. The home hook files were hashed before and after both runs and are unchanged.
- **Not run**: no suite that starts a real host program, and no Codex run.
- **The task record**: written through the product's task writer; the plan's row is done at 0.25.
- **Class closure**: the cases themselves. Each now passes the switch, so it judges the closed fixture it was
  written for, and a later change that stops closed iterations from being judged turns it red.
- **Effort**: 0.25, as planned.

### DRIFT-008 — 003 T002: the lane of fourteen suites is three lanes, each with a limit from its measured run (records, iteration 3)

- **The lane before**: `f203-i001-t008-suites` ran fourteen suites one after the other under one limit of 1500
  seconds. Its recorded runs in the review layout took 1152, 1241, 1248 and 1268 seconds, up to 85 % of the limit.
- **The suites timed one by one**, on the committed tree at `6df96533b` with a redirected home, all green, 1046
  seconds together: review-loop-stops 353.9; review-stop-answers 200.5; review-stop-here 104.9;
  review-preflight-home 84.5; review-stop-answers-launcher 69.3; review-crew-stops 66.3;
  review-signoff-lists-findings 65.8; turn-end-after-stop-block 35.8; review-navigator-stops 30.2;
  hook-git-optional-locks 12.2; retro-reads-signoff-listing 9.5; design-decision-dates-kept 5.4;
  review-decision-surface 4.7; test-home-isolation 3.3. Nothing was written to the redirected home.
- **The split, by subject** (`87c7ea34a`, `.specrew/verification-plan.json` only): the review loop and its stops,
  three suites, keeps the lane's name; the answers to a review stop and the stop writers, four suites, is
  `f203-i001-t008-suites-b`; the sign-off listing with the suites that joined the lane later, seven suites, is
  `f203-i001-t008-suites-c`. The same fourteen suites: none added, none dropped, none moved to another lane. Each
  lane keeps the command, the environment and the failure text of the one lane. The plan has 25 lanes.
- **The measurement**, once, in the review layout on `87c7ea34a`: the tree the review's digest would hold (906
  paths stripped from 6723, as the reference round's digest did), the engine's support restore, the repository's
  own lane runner, each lane with a fresh redirected home. Exit 0 in 392, 426 and 226 seconds; 1044 together.
- **The limits** (`2793af87d`): 810, 870 and 480 seconds, each twice the measured time rounded up to the next 30
  seconds, the margin iteration 2 used for its second lane. None is above the 1500 seconds of the lane they
  replace, which is the bound the reviewer session set on 2026-12-31; no other lane's limit is touched.
- **Checked on the committed tree, before and after the limits**: the suite that checks every suite is named by a
  lane, and the two suites that read this plan (`verification-plan-failure-text`, 154 checks;
  `verification-plan-active-iteration`, 26). All green. No product file changed, so the rest of the structural set
  was not run for this task.
- **The home hook files** were hashed before and after the timing run and the layout run: unchanged.
- **Left behind by the crew**: a first run of the layout script that built the layout and ran no lane left a second
  clone in the temp folder beside the one the lanes ran in. Nothing was removed; removal is the maintainer's.
- **Class closure**: NONE — a limit is a measured figure with a margin; the lane's label states the figure and the
  rule, so the next reader can redo it.
- **Effort**: 0.5, as planned.

### DRIFT-009 — 003 T003: a review record's derived block is compared only where a review store exists (B5F-049; records, iteration 3)

- **The defect**: the review store (`.specrew/review/authority/`) is never committed. In a clean checkout of the
  commit that holds a review record, the block check derived a block from no store, compared it with the
  record's and refused. A record with its block failed in CI; a record without it failed in the project, where
  its authorship was observed. No record passed both.
- **The red test** (`54a7fad2b`, tests only): eight new cases, four red before the fix. In
  `tests/integration/review-record-survives-its-own-commit.tests.ps1` six cases over a real sequence (the store
  ignored by git, the record committed, the commit cloned, both checkouts judge the same record); three red:
  the record passes in the project and in the clean clone; in the clone the block is reported as not recomputed
  here, one warning that names the store; without a store a block edited by hand is reported and not refused.
  Three green before and after: with a store an edited block is still refused; a store folder with no run in it
  is still a store; a record without a block warns as before in the clone. In
  `tests/continuous-co-review/unit/review-derived-independence.Tests.ps1` two cases, one red. On the committed
  tree before the fix: 13 passed and 3 failed; 22 passed and 1 failed.
- **The fix** (`dcd616086`): `extensions/specrew-speckit/scripts/validate-governance.ps1`, 19 lines added in one
  place in `Test-ReviewDerivedIndependenceBlock`; its deployed copy under `.specify`; that copy's hash record.
  Where the checkout holds no review store folder (`.specrew/review/authority/campaigns`), a block in the record
  is not compared, and one warning says it was not recomputed here and why. No gate, form or typed line is added.
- **The reading taken, the narrow one**: "no review store" is "no store folder in the checkout", the test the
  cited-run check already makes before it reads a run. A store folder that holds no run still compares. So a
  store on another machine that holds other runs still compares, and still refuses a record whose run it does
  not hold. The finding's first proposal (compare only when the store holds the run the block names) would cover
  that machine too; the requirement says "with a store nothing changes", so it was not taken. Named to the
  reviewer session with the report of this task.
- **The limit, stated**: a block edited by hand is refused only where a review store exists. A test pins it.
- **Verified at `dcd616086`**:
  - The two suites: 16 of 16 and 23 of 23. On Linux in WSL (a copy of the commit's tree, PowerShell 7.4.6,
    Pester 6.0.0): 16 of 16 and 23 of 23.
  - 33 more suites one at a time on the committed tree, with a redirected home, all green, nothing written to
    that home: the three other suites that hold a derived block or judge review authorship; the four unit suites
    of the check; its changed-only, closed-iteration, scope, index, memoization and parallel suites; the reviewer
    closeout suite; the three hardening suites of the check; and the structural set, sixteen suites.
  - The three lifecycle walk lanes in the review layout (a walk derives the block and the check judges the
    record): exit 0 in 1066, 882 and 965 seconds, of 1500, 1500 and 1320, while other runs loaded the machine.
  - The home hook files were hashed before and after the suite run and the lane run: unchanged.
  - Not run: the five suites that start real host programs; any Codex run.
- **The whole-repository run of the check with `-IncludeClosed`**:
  - In a clean clone (no store): 150 iterations, 124 pass, 26 fail, exit 1, at `0feab79c0` (before, 1282 s) and
    at `dcd616086` (after, 1275 s). The pass and fail lines are the same per iteration, and so are the messages.
    The 26 are old closed iterations with old gaps in their records; no line names the derived block.
  - In the project (store present), at `dcd616086`: 4902 s, 9 pass, 141 fail, exit 1. 139 of the 141 carry
    "review.md says the review was accepted, but the active review campaign has no completed, valid campaign
    result": this iteration's campaign folder exists since the before-implement boundary and has no round yet,
    so with the switch every accepted record in the repository meets that message. 115 carry only that message;
    24 carry it beside their old gaps; all 26 of the clone's failing iterations fail here too. The two without
    it are feature 198 iteration 009 (old gaps) and feature 207 iteration 002: its record has no block (the
    known local half of this finding) and its cited run reviewed a tree that 14 source files have left since.
    The changed-only run of the push checks names twelve iterations with the same campaign message; this run
    has the whole repository in scope, so it names 139. An observation for the reviewer session, outside this
    fix: the number, and the 82 minutes.
  - **That the fix changes no verdict here**, shown directly: the new function is the old one with one run of
    19 lines added after the return of the arm for a record without a block. Of the 164 review records under
    `specs/*/iterations/*`, none carries a derived block. The old and the new function, each called on every
    record, give the same errors, warnings and text on all 164, in the clone (no store) and in the project
    (store present; one record with an error before and after, iteration 002's). The run in the project took
    four hours, because each call derives the block from the whole store: a cost of the crew's own probe, not of
    the check, and a reason to bound such a probe next time.
- **What follows from the fix**: a review record can carry its derived block from here on and pass in the project
  and in CI. This feature's earlier records have none and are not changed.
- **Left behind by the crew, nothing removed**: a copy of the commit's tree in WSL
  (`/var/tmp/specrew-207-i003-t003`); the layout clone and lane home of the walk run in the temp folder; the
  scratch clone, now at the fix commit.
- **Class closure**: CLOSED for the three checks that read the review store for a record. The cited-run check
  already stands down without a store folder; the campaign-result check gave no message in the clone's 150
  iterations; the block comparison was the one that judged a record against a store that was not there.
- **Effort**: 0.5, as planned. The four hours of the probe are waiting time, not work.

### DRIFT-010 — 003 T004: the four prepared commits for `finding-c29032ccadd66368` are on the branch, and the reviewer session's rulings on T003 (records, iteration 3)

- **The reviewer session's rulings on T003**, received 2026-12-31 after its report:
  - The narrow reading of DRIFT-009 stands. A store on another machine that holds other runs, and not the run
    the record names, goes on the reviewer session's bug list as its own candidate. T003 is not widened.
  - The 139 records named in the project's whole-repository run are on that list too, as an observation outside
    this iteration. One thing is owed when T006 or T017 passes that code: two lines on which function resolves
    "the active campaign" for a record of another iteration. It is not looked for separately.
  - A cost rule to the end of this iteration, because T003 took six hours of wall time: no whole-repository run
    with `-IncludeClosed` in the project again, the clean-clone run being the one that counts for a push; no run
    expected to take more than 30 minutes beyond the standing set (the per-task suites, the structural set where
    product files change, the clean-clone run, the Linux subset, the lifecycle lanes where the lifecycle is
    touched) without two lines to the reviewer session first; an argument from the code with a targeted test is
    enough where it shows a change cannot alter a verdict; long runs are not put on top of each other, because
    a time taken under load is not a measurement.
- **The four commits**, brought in with `git cherry-pick` in their order, each message kept and one line added
  that names the prepared commit it came from:
  - `090f7672d`, the red test (prepared as `6d9c8dc96`): an edit saved while a sync writes the copies forward
    must survive its refusal.
  - `5e8fa08d1`, the fix (`4b95278a7`): a refused sync undoes the writes its own writer reported, and no longer
    compares before and after. `scripts/internal/sync-boundary-state.ps1`,
    `extensions/specrew-speckit/scripts/shared-governance.ps1`, its deployed copy and that copy's hash record.
  - `223ad3166`, pins for the two line writers (`054e09445`).
  - `fdefcd0f7`, a pin for a free answer at the sign-off (`6988db841`).
- **Whether the files had changed since the commits were written** (the task's condition): the six source and
  test files had not; each is now the same blob as at the prepared tip. The seventh file the fix touches, the
  hash record of the deployed copies, had changed in one other entry (T003's, for `validate-governance.ps1`);
  git merged the two entries, and the record now holds T003's hash for that file and the prepared hash for
  `shared-governance.ps1`. The deployed-extension-integrity suite passes on it.
- **Red, then green, on this branch**: `tests/integration/review-launch-stale-step-record.tests.ps1` on
  `090f7672d`: 48 pass, 5 fail (a file the sync did not write keeps the edit; the put-back does not touch that
  file; a file the sync wrote keeps an edit saved right after; it is left exactly as it is; the put-back says
  which file it kept). At the tip: 56 of 56, with the three cases for two writes to one file, which is the
  control DRIFT-006 named for this task. `signoff-applies-typed-lines` 34; `crossing-mirrors` 37.
- **Verified at `fdefcd0f7`**: the structural set, sixteen suites, on the committed tree with a redirected home.
  In the review layout, each lane alone: the three lanes of iteration 2's suites, which hold the sync's and the
  sign-off's neighbours (448, 313 and 197 seconds), and the three lifecycle walk lanes (767, 577 and 601
  seconds); all exit 0. The home hook files were hashed before and after: unchanged. Not run: the five suites
  that start real host programs; any Codex run.
- **On Linux in WSL**, a copy of the tip's tree: `signoff-applies-typed-lines` 34 of 34 and `crossing-mirrors` 37
  of 37. `review-launch-stale-step-record` does not run there: its line 170, written on 2026-12-27, uses
  `ConvertFrom-Json -DateKind`, which the PowerShell 7.4.6 of that WSL does not have. CI is the Linux evidence
  for that suite, as it was for iteration 2.
- **The finding**: `finding-c29032ccadd66368`, which the maintainer deferred to the release after beta45 at
  21:07:41 local on 2026-12-29, has its fix on the branch. It is closed in the review store by the review, not
  by this record.
- **Left behind by the crew, nothing removed**: the layout clone and lane home of this run in the temp folder;
  two lines added to the scratch clone's own exclude file so that its two old probe files do not stop a run.
- **Class closure**: CLOSED by the fix's own approach — the put-back acts only on what the writer reported, so a
  file the sync did not write is out of its reach by construction; the red test's five cases and the three
  cases for two writes to one file hold it.
- **Effort**: 0.5, as planned.

### DRIFT-011 — 003 T005: the sign-off after a round with nothing new, its design note, and the reviewer session's conditions (records, iteration 3)

- **The design note** (`design-note-signoff-gate.md` in this folder, `08f38ad9e`), written before any code, as the
  task's first commit: how the two refusals change, what "a round with nothing new" is in stored terms, what stays
  refused, and where 003 T008 and 003 T006 read the human's decisions. It departs from proposal 224 in nothing; in
  one place it is narrower than 224's words.
- **The reviewer session's answer**, received 2026-12-31: the note is accepted as written, and the strict side
  stands (a still-open answer on an id the campaign's ledger does not know is enough to refuse). Three conditions:
  - The known set grows with what the reviewer is shown: when 003 T017 gives a campaign its carried findings, their
    ids are known there. The sentence is in the note (`aa4b3e9d6`) and in the new function's comment.
  - Cases for the edge beside the unknown id: a still-open answer on a finding the human deferred opens the
    sign-off; one known and one unknown answer together are refused; a still-open answer on a finding an earlier
    round closed as resolved is refused. All three are suite cases.
  - No new sentence, and the human must be able to see which answer caused the refusal. Checked: the round's
    report lists such an answer as "unmatched: names no open finding exactly, so it closes nothing", for the
    unknown id and for the finding an earlier round closed. Three of the new cases assert that line.
  - For 003 T008's first step: where two trees cannot be compared path by path, the finding opens; what is found
    there is reported before the rest of T008 is built.
- **Red, then green**: `tests/unit/review-end-one-approval.Tests.ps1` gained ten cases. On the test commit
  (`366925a01`) 48 pass and 4 fail: the sign-off opens on the reviewed files; it stays open after the review
  record is committed; a dropped finding counts the same; a round whose named finding is still open is refused
  for that finding and no longer as an inconsistent review. On the fix (`6e89edda3`) 52 of 52.
- **The fix**, in `scripts/internal/continuous-co-review/review-signoff-evidence-gate.ps1` only: one new function,
  `Test-ReviewCampaignEmptyFindingsListIsExplained`, asked in both places that refused; the gate is handed the
  keys the human's typed lines closed, beside the open keys. No reason, route or sentence is added, and no typed
  line or form (FR-097).
- **One refusal reads differently, by the same rule**: a last round with nothing new whose named finding is still
  open was refused as an inconsistent review; it is now refused by the existing sentence for a finding still
  open, which names the finding and the two ways to close it.
- **Verified at `6e89edda3`**: the suite, fourteen neighbouring suites (the gate's, the records-only rule's, the
  stop's, the two sign-off integration suites) and the structural set, on the committed tree with a redirected
  home. In the review layout, each lane alone: the lane that holds the suite, 868 seconds of 1620; two lanes of
  iteration 2's suites (311 and 195 seconds); the three lifecycle walk lanes (765, 579 and 597 seconds); all exit
  0. The home hook files were hashed before and after: unchanged.
- **Not run locally**: `tests/continuous-co-review/unit/review-public-campaign-command.Tests.ps1`, which calls the
  changed resolver and builds a path under the real user profile, so CI is its evidence; the five suites that
  start real host programs; any Codex run. No Linux subset: the change handles no path, launch or line ending.
- **A fixture mistake, corrected before the red count was taken**: the first form of the new cases gave the round's
  report a stored result, which has no failure reason, where the intake gives it its own object; three cases
  failed on the fixture. The test commit was amended locally, before any push, and the count of 4 is from the
  amended commit.
- **Left behind by the crew, nothing removed**: the layout clone and lane home of this run in the temp folder.
- **Class closure**: CLOSED for the two places FR-095 names, by one function asked in both, so they cannot differ.
  The walk case on a real host is 003 T018's.
- **Effort**: 0.5, as planned.

### DRIFT-012 — 003 T020: the review command's exit code on the turn that ends the review, and one file fewer than the plan row names (records, iteration 3)

- **Red, then green**: `tests/unit/review-stop-answers-launcher.Tests.ps1` gained four cases. On the test commit
  (`4b37bf943`) 12 pass and 1 fails: the human's typed deferral of the last open finding is applied, the review
  has ended and no round starts, and the command ended with exit code 1. On the fix (`a11e1c032`) 13 of 13.
- **The fix**, in `scripts/specrew-review.ps1` only: the command counts the typed lines it applied in this run,
  and ends with exit code 0 when it applied at least one, no round started because the reviewed files have not
  moved, and the review has ended clean. It did what it was run for.
- **What still ends with exit code 1**, each a case in the suite: the same command run again, when there is no
  line left to apply; a command on an ended review with no typed line waiting; a command that applied a line
  while another finding is still open, which stops at the review stop as before.
- **One file fewer than the plan row names**: the row lists
  `scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1`. It was not changed. What the command
  needs to decide (not started, the files have not moved, ended clean) is already in what the orchestrator
  returns, so the decision sits where the exit code is set.
- **Verified at `a11e1c032`**: the suite, twelve neighbouring suites (the stops, the budget loop, the pinned
  launch, the flag list, the stop-here integration suite) and the structural set, on the committed tree with a
  redirected home. In the review layout, each lane alone: the lane that holds the suite, 559 seconds of 870;
  the three lanes of iteration 2's suites (498, 352 and 227 seconds); the three lifecycle walk lanes
  (877, 781 and 652 seconds); all exit 0. The home hook files were hashed before and after: unchanged.
- **Not run locally**: `tests/continuous-co-review/unit/review-public-campaign-command.Tests.ps1`, where CI is the
  evidence; the five suites that start real host programs; any Codex run. No Linux subset: the change decides an
  exit code and handles no path, launch or line ending.
- **A fixture mistake, corrected before the red count was taken**: the first form of the new cases granted a
  budget of one round, which the store refuses as out of range, so all four failed on the fixture. The fixture now
  has two rounds of a budget of two. The test commit was amended locally, before any push, and the count of 1 is
  from the amended commit.
- **Left behind by the crew, nothing removed**: the layout clone and lane home of this run in the temp folder.
- **Class closure**: CLOSED for FR-100. The walk on a real host (the deferral turn of case 3) is the CI speed
  crew's, on the commit that holds this fix and 003 T005.
- **Effort**: 0.25, as planned.

### DRIFT-013 — Two fixes for the cost of a turn join the iteration after its plan verdict, by the maintainer's decision (scope change, iteration 3)

- **The decision.** The maintainer's words, typed in the reviewer session's window at 15:01:51 local on 2026-12-31
  and relayed to this crew with the words and the time: "I'd like to fix both. I think we are now have no blockers on our projects, so we can have a better beta
  release. ANything that improve productivity has a priority".
  "Both" is: a typed line confirmed in the prompt step, and the slow part of the turn-end hook found and fixed,
  with the hook recording how long each part took.
- **What the reviewer session had read**, in a downstream project on beta45: one typed deferral of a requirement
  took 4 minutes and 4 seconds to the end of the turn (prompt step 39 seconds; the agent searching the store 105;
  the turn-end hook 49, ending in a line the agent had to repeat word for word; that reply 2; a second turn-end
  run 46). The turn-end hook took 46 to 50 seconds on most turns. In two other downstream projects the last
  provider in line was stopped at the shared limit of 45 seconds.
- **The crew's sizing**, from reading the code only, in about 25 minutes, with nothing built and nothing run, and
  the reviewer session's answer the same day:
  - 003 T022, the hook's record of its times, 0.5. The record covers every event, and each line carries the
    budget and whether it was used up; ids, event names and numbers only.
  - 003 T023, the typed line, 1.25. The line cannot be applied in the prompt step: the check of who sent the
    message reads the host's own record of it, which the host writes after the prompt step returns. The reviewer
    session ruled that the check stays where it is, so "confirmed in the prompt step" becomes "acknowledged in
    the prompt step, written at the turn's end, shown without a forced reply". One new sentence in the prompt
    step is allowed: it is a message, not a gate, form, typed line or refusal.
  - 003 T024, the slow part: 1.0 was reserved before any measurement. The CI speed crew's first table came the
    same day (a turn end of 18 seconds in a small project, 31 to 35 with a large transcript or a long ledger and
    several workshop answers). From it the crew named five parts at 2.75. The reviewer session accepted three
    inside the 1.0: the turn ledger read once per process 0.25, the coverage check once per hook run 0.5, the
    floor at most 0.25. It dropped one for this iteration (old workshop answers not checked at a turn end). The
    fifth, the stored proof written again (1.0), changes a rule that two review rounds shaped (E152), about the
    proof of a typed line; neither the crew nor the reviewer session finds a weakening in it, and it is still
    the maintainer's word. The reviewer session asks them; nothing of it is built before their answer.
  - The plan: 15.25 + 0.5 + 1.25 + 1.0 = 18.0 of 20. Order: T020, T022, T023, then T006 onward.
- **A defect found while sizing**, and placed inside 003 T023 by the reviewer session: the hook deployer packs a
  fixed list of the host's settings into the hook command, and the host's visible field is not in that list
  (`scripts/internal/deploy-refocus-hooks.ps1`, `Get-HostRuntimeBindingEncoded`). The dispatcher uses the packed
  settings whenever the command carries them and then does not read the host's description. So in every deployed
  project the field is empty, and on Claude every line meant for the human stopped the turn's end and cost a
  second hook run, since the field was added. The existing test starts the dispatcher without the packed
  settings, so it read the host's description and passed. The reviewer session's ruling: pack the field, with no
  fallback read in the dispatcher; projects receive it when they update. A census test over the packed settings
  is part of T023.
- **No verdict was asked for the change.** The total stays under the cap of 20 and no boundary is crossed again;
  the reviewer session said so and the crew agrees. Recorded in spec.md (Amendment 5, FR-102 to FR-104), tasks.md
  (the three entries, the order, the traceability rows), this iteration's plan (three rows, the totals) and the
  feature plan.
- **For the CI speed crew**, through the reviewer session: the hook's words on the deferral turn change with
  T023, so a walk case that quotes them is walked again after it; and after an update from beta45 the deployed
  hook command carries the field, and a written deferral on Claude ends the turn with no stop.
- **Class closure**: CLOSED for the scope change, which is recorded in the four places above. The three tasks
  close their own classes when they are done.
- **Effort**: none for the records. The three tasks carry their own.

### DRIFT-014 — 003 T022: every hook run records how long each part took (records, iteration 3)

- **Red, then green**: `tests/integration/skipped-provider-marker.tests.ps1` gained a third part with sixteen
  assertions, through the real dispatcher with stub providers of known duration. On the test commit (`04b960f8a`)
  12 pass and 15 fail: no record is written. The one new assertion that passed holds what must stay as it is, the
  record of a skipped provider. On the fix (`dc0cebe66`) 27 of 27.
- **The fix**, in the hook dispatcher, its copy in the extension and the deployed copy, with the hash record: each
  hook run that reaches its providers appends one line to `.specrew/runtime/hook-timings.jsonl`. The line holds
  the time, the event, the host, the session id, the whole run's milliseconds counted from the start of the
  process, the milliseconds before the first provider (process start, script load, state, the git snapshot and
  the transcript tail), each provider with its milliseconds and how it ended, the budget, and whether the budget
  was used up.
- **How a provider's end is written**: `completed`, `timed-out`, `budget-exhausted`, `launch-failed`,
  `exited-<code>`. These are the words the record of a skipped provider already uses, so the two records can be
  read together. The crew's sizing note had said "skipped for the budget"; the existing word was kept instead.
- **Ids, event names and numbers only**, as the reviewer session asked: no path and no text from the
  conversation. A value that is not shaped like an id is written as `other`. Two assertions hold it: the line
  has the named fields and no other, and holds neither a path separator nor the typed text.
- **Every event the dispatcher handles**, as the reviewer session asked: the prompt step writes its line as the
  turn end does (a case holds the prompt step). A run that stands down before its providers (another host's
  payload, a sub-agent's stop, a folder that is not a Specrew project) writes nothing, as it writes nothing else.
- **Bounded and fail-open**: the file keeps its last 300 lines. A record that cannot be written is one warning
  on standard error, and the hook ends with exit code 0 as before; a case with a folder in the file's place holds
  it.
- **Verified at `dc0cebe66`**: the suite; twenty-six neighbouring suites that drive the dispatcher (the stop
  block, the turn end, the hand-off of the transcript tail and the git snapshot, the output journal, the session
  start policy, the large event and large output cases) and the structural set, 42 green of 42, on the committed
  tree. In the review layout with a redirected home, each lane alone: the lane that holds the suite, 719
  seconds of 1260; the three lanes that hold the suites running the hook deployer, 267, 301 and 922
  seconds; all exit 0. The home hook files were hashed before and after: unchanged.
- **Not run locally**: the five suites that start real host programs (two of them drive the dispatcher:
  `tests/bootstrap/HookCommandCwdResolution.Tests.ps1` and
  `tests/continuous-co-review/unit/reviewer-hook-suppression.Tests.ps1`), where CI is the evidence; any Codex
  run. No Linux subset: the file is written with the calls the hand-off record beside it already uses, and no
  path, launch or line ending handling changed.
- **A fixture mistake, corrected before the red count was taken**: two helper lines of the new part read an empty
  list where the record is missing, which stopped the script after six assertions. The test commit was amended
  locally, before any push, and the count of 15 is from the amended commit.
- **Left behind by the crew, nothing removed**: the layout clone and lane home of this run in the temp folder.
- **Class closure**: CLOSED for FR-103. The first use of the record is the CI speed crew's measurement and
  003 T024's third part.
- **Effort**: 0.5, as planned.

### DRIFT-015 — 003 T018: the first real-host case is committed early, and in a version that was not the red one (records, iteration 3)

- **What happened**: the crew that owns the real-host driver walked the first of T018's three cases, a last round
  with nothing new, on a pack of this branch at `77e7097ba`: all 21 turns held, with exit code 0 on the turn of
  the deferral and the ordinary sign-off opening after it. That is 003 T005 and T020 seen on a real host. The
  walked file is committed unchanged as `tests/real-host/cases/207/signoff-after-nothing-new.json`, with its
  section and its hash in that folder's README.
- **Departure 1, the order**: T018 comes late in the plan's order. The reviewer session ruled on 2026-12-31 that
  this file is committed now, in its own records commit. T018 stays open: two cases are still to come, and its
  row in the plan is not changed by this commit.
- **Departure 2, "red on beta45 first"**: the task says each case is red on beta45 first and each walked file is
  committed unchanged. The case was walked red on the published beta45 in an earlier version of the file. The
  committed version adds one expectation, exit code 0 for the review command on the turn of the deferral, and was
  walked green only. The reviewer session ruled on 2026-12-31 that one red control was enough. The README gives
  both hashes and says which version was walked where.
- **Departure 3, the driver**: the walk needs a driver commit that was on the walking machine only when this was
  written. The README says so, and is corrected when the commit can be fetched. Corrected on 31 Dec 2026: the
  commit is on the remote, on the branch `devops/real-host-walk`.
- **Checked by this crew**: the file's hash against the one the walking crew sent; that it differs from the
  earlier version by that one line; that it holds no person's name, machine name or local path. Not checked by
  this crew: the walk itself, which is that crew's evidence.
- **Still owed for this case**: one more walk after 003 T023, which changes what the hook says on the turn of a
  typed deferral.
- **Class closure**: NONE — these are three stated departures of one case file, each by a ruling and each written in
  the README beside the file. Nothing checks a case file against the driver or against the release it was red on;
  the walk for the record before the tag is where every file is walked again as committed.
- **Effort**: none booked; it is part of T018's 0.5.

### DRIFT-016 — The rest of the slow turn end joins, and T019 and T021 move to the next beta (scope, iteration 3)

- **The decision**: the maintainer's words, typed in the reviewer session's window at 17:41:17 local on
  2026-12-31 and relayed: "OK, lets do as you say, postpond these two and fix the rest". Just before, at 17:39:20, they had asked: "What is T19 and T021 that you want
  to move?", and the reviewer session described both and what waiting costs. "As you say" answers the reviewer
  session's recommendation: all four parts of the slow turn end join, and T019 and T021 move to the next beta,
  19.5 of 20. The relayed words give no push word and no approval line.
- **What joined**: T025 (the stored proof holding again 1.0, with an accepted proof checked in one pass 0.5),
  T026 (the first proof sooner, 0.5) and T027 (the prompt step's look-up, 0.5). Requirements FR-105 to FR-108,
  spec.md Amendment 6.
- **What moved**: T019 (FR-099) and T021 (further tests for FR-062, which T001 delivered). Deferred to the next
  beta, not dropped. Their rows in the plan stay, with the status deferred.
- **What the maintainer was told about the proof**, as the reviewer session relayed it: a line cancels the proof
  only if Specrew could ever read a hook's record from it, and lines that no part of Specrew can read that way
  are ignored; a forged message line or a forged hook record still cancels the proof, as does any line that cannot
  be parsed; who typed a line is still read again from the line itself on every check; and one assumption was
  open, that no other reader in Specrew takes hook records from other kinds of lines. Checking it is T025's first
  step. If it fails, the change stops and the reviewer session goes back to the maintainer.
- **Where the sizes came from**: the crew's reading of the proof code on 2026-12-31, and one read-only timing of
  the product's own readers on an 80 MB conversation file in the crew's scratch area (about three minutes). In
  that timing the JSON parse was about a tenth of the time before the first answer; the rest was bookkeeping
  around it and the building of entries. The CI speed crew's measurements on the published beta45 are in spec.md,
  Amendment 6.
- **The reviewer session's conditions**, unchanged from its earlier messages: for the proof, one rule in both the
  scan and the pin, stated by what the full reader can take a hook's record from; an unparseable line stays a
  refusal; the resolver version goes up; four rows of case 24 and the property over all rows; the reading of the
  other readers first. For the check, once per process only, and no form that reads only the bytes added since
  the proof was written. For the look-up, UTC from the records' own timestamps, equal times as older, the whole
  file where no time can be read, and two named tests. For the first proof, the three pieces of bookkeeping only.
- **Accepted by** the CI speed crew's measurement at the real budget, idle and under its load of six loops
  (spec.md, Amendment 6). This crew does not run it.
- **Typed lines still to come**: the review record needs a deferred row for T019 and for T021, and each such row
  must name a decision that only the maintainer's typed deferral writes; the gap ledger will name FR-099, which
  needs its own. Three lines, typed by the maintainer in the crew's window at a moment the reviewer session
  arranges. Nothing is recorded for them until they are typed.
- **No verdict is asked** for this change: the total stays under the cap and no boundary is crossed again.
- **Class closure**: NONE — a scope decision by the maintainer, recorded in the specification, the tasks, the two
  plans and here. That a decision given in plain words still needs one typed line per moved item is noted by the
  reviewer session for the next beta's proposal.
- **Effort**: none for the records. The three tasks carry their own.

### DRIFT-017 — 003 T023: a typed line is acknowledged at the message and shown without a forced reply; a red push on the way, and a ruling that changed (records, iteration 3)

- **What was built**, in four parts, each red first. (1) The deployed hook command carries the field a host shows
  to the human (`ebaac32de`, `40b4ca68d`). (2) When a deferral, or a defer or drop line for a finding, is
  captured, the agent is told at the message in one sentence that it was captured, when it is written, and that
  there is nothing to look for or check in the store (`8ceada80a`, `0cdf62a3d`). (3) A line that reports
  something written no longer stops the turn's end (`9105de2ec`, `9aa5fc1d9`). (4) On a host that shows
  Specrew's lines, a line that recorded nothing and first arises at the turn's end is shown and still stops it
  once (`9fdc6a1f4`, `a58212464`). The counts are in this folder's quality evidence.
- **The red push**: part 1 was pushed at `40b4ca68d` and Specrew CI was red on it (run 52998809205; Test and
  Cross-Platform Validation were green). Two lifecycle walks failed on Claude Code's record shape at the plan
  stage, with "the turn-end hook has the agent tell the human that the choice's words approved nothing, and that
  nothing is lost (blocked 0 time(s))". Both run `tests/integration/lifecycle-walk-layer1.tests.ps1`. The walk
  held one stop there on every host. That stop existed on Claude only because the deployed command lacked the
  field: the line waited for the turn's end and the agent repeated it. With the field packed, the same line is
  shown at the message.
- **The crew's miss**: three lanes were run before that push and the lifecycle lanes were judged untouched. They
  run the deployed command, so they were touched. From here on a change to the hook dispatcher, the hook deployer
  or the handover provider runs the three lifecycle lanes before a push. The reviewer session adopted the same
  rule for its own reading.
- **The ruling, and how it changed**: the reviewer session had ruled for T023 that a refusal keeps its stop, and
  after the red run it first ruled that a line that recorded nothing is shown and still stops the turn's end
  once, on every host. The crew then named one fact: on a host with the field, a line said at a message is
  shown to the human and is in the model's context in the same output (case 8 of
  `tests/unit/not-recorded-report.Tests.ps1` held it). A stop at that turn's end would carry no news and would
  cost a forced reply and a second turn-end run. The reviewer session changed its ruling on that fact, on
  2026-12-31: **the turn's end is stopped for a line that recorded nothing only when the agent has not been given
  it.** A line said at a message on a host with the field stops nothing. A line that first arises at the turn's
  end stops once on any host, and on a host with the field it is also shown. A host with no field is unchanged. A
  line that was written never stops. FR-102's sentence in spec.md is corrected to this.
- **Tests that held the old behaviour, with the old and the new expectation**. The walk's Claude leg at the plan
  stage: before, one stop whose words say that no crossing is pending and nothing is lost; now, that line in the
  field at the choice's message, the same line word for word in the context the model gets, and no stop. The
  Codex leg keeps its one stop. The number of stops is read from the host's own file, never from its name. No
  other suite held a stop for a line refused at a message. Part 1's own case, "a line for the human raises no
  block at the turn end", split in two: a line that was written ends the turn with no stop; a line that was not
  written stops it, with the line in the field.
- **A case the ruling rests on**, added at the reviewer session's request: through the deployed command with
  its packed settings, a line refused at a message is the field's text and is in the model's context, in one
  output, and that turn's end is neither stopped for it nor shows it again.
- **Which notices change on Claude Code**, from the published 0.40.0-beta45 to this tip. Every notice that a
  typed line recorded nothing, said at a message: before, held for the turn's end, where the agent was stopped
  and repeated it; now, shown to the human at the message and given to the agent there, with no stop. The
  sentence that a deferral is recorded: before, a stop at the turn's end; now, shown at the turn's end with no
  stop. A deferral refused at the turn's end: before, a stop that said the host cannot show the line and asked
  the agent to repeat it word for word; now, shown to the human, and one stop that tells the agent the human has
  been shown it and that it recorded nothing. New at the message: the one sentence to the agent for a captured
  line. On a host with no field, one thing changes: the recorded sentence no longer stops the turn's end and is
  given with the next message.
- **The sentence follows the host** (the reviewer session's correction): where the host shows Specrew's lines it
  says Specrew tells the human the outcome; where it shows none it says the outcome is given to the agent, who
  tells the human. The dispatcher tells the handover provider which it is, from the host's binding. The agent is
  never told something about the host that is not so.
- **Where a waiting note is kept, and when it is cleared**: in the project's runtime folder, in a file keyed by
  the host alone, not by the session. A session that ends or is compacted before the next message does not lose
  it; the next message of that host in the project gets it once, in whichever session it comes, under a lead line
  that asks the agent to tell the human, and the file is removed then. The decision itself is in the decisions
  ledger either way. The list of lines that count as written starts with one sentence, the landed deferral; the
  code's comment says that each addition is a decision of its own.
- **A named weakness, covered**: on a tree before part 3 the new "turn end is not stopped" assertions for a
  written line pass, because that tree does not know the new marker. The old behaviour is shown by the real-order
  suite together with the existing case 9. The test file's comment says so.
- **Approval lines do not take the late route** (read from the code, nothing changed): a boundary approval, a
  partial sign-off, an allowance reset and a decision to stop are stored at the message, and who typed them is
  checked where they are used, inside the agent's own command, never at the turn's end with a forced reply. A
  boundary approval is acknowledged at the message; the other three are stored without a word there. The reviewer
  session keeps that for the next beta's proposal.
- **The push on top of the red one**: the maintainer's words, typed in the crew's window at about 19:14 local on
  2026-12-31: "You may push the correction of T023 on top of the red push 40b4ca68d, once the lifecycle lanes are
  green locally". The reviewer session had asked for one push that brings the branch back to green, holding the
  walk correction, parts 2 to 4, the scope-change records and these records. The word covers that push and
  nothing after it.
- **Not yet shown on a real host**: the task is accepted when one typed deferral on Claude Code costs one
  message step, one short reply and one turn-end run, and the human sees the recorded sentence without the agent
  repeating it. The suites hold each piece through the dispatcher and the deployed command. The whole on a real
  host is the CI speed crew's walk, which gets this tip.
- **Not run locally**: the five suites that start real host programs, the public review command's suite, and any
  Codex run. No Linux subset: no path, launch or line ending handling changed.
- **Left behind by the crew, nothing removed**: the temporary homes and the layout clone of these runs in the
  temp folder, and the scratch commits in the crew's scratch clone.
- **Class closure**: CLOSED for FR-102 as corrected. The walk now reads what a host shows from the host's own
  file, so a host that gains or loses a visible field changes the walk's expectation with it, and the
  deployed-command case fails if a line refused at a message stops reaching the model. The practice that closes
  the crew's miss is the lifecycle lanes before any push that touches the dispatcher, the deployer or the
  handover provider.
- **Effort**: 1.25, as planned; the fourth part and the walk correction are inside it.

### DRIFT-018 — 003 T027: a line just typed no longer sends the look-up to the whole conversation file; three typed deferrals that did not land, and what the crew's own neighbour suites caught before a push (records, iteration 3)

- **What happened first**: on 2026-12-31 the maintainer typed three deferral lines in the crew's window, for task
  T019 (18:50 UTC, while a turn was running), task T021 (19:09 UTC) and requirement FR-099 (20:04 UTC). Each was
  captured and none was written to the decisions ledger. From the first one on, every hook run in this project
  ran into its time limit: the landing looked for the message in the whole conversation file, 525 MB, at about a
  minute for each read. The maintainer moved the three captures out of the project himself at about 20:15 UTC and
  the hooks came back. He typed the first line again at 20:18 UTC at an idle moment, on the crew's word that it
  would then be written at the turn's end. It was captured, it was not written, and the hooks stalled again.
  That capture was still in the store when this entry was written. The crew changed nothing in the store. The three lines wait for this fix and for
  an advance of the pinned engine, which is the maintainer's, and are needed before the review record. While a
  capture waits in the store the crew launches no review round and crosses no boundary.
- **A finding about the host, not a slip** (the reviewer session's ruling): Claude Code stops a prompt hook after
  30 seconds where the hook's settings name no limit, and throws its output away. The session's own file shows
  it, as cancelled-hook records with a limit of 30000 milliseconds. With the output goes the line that ties the
  message to its prompt event, and from then on the message can be proven only from the whole file. The crew had
  told the reviewer session that a deferral typed at an idle moment would cost one stopped step and be written at
  the turn's end from the tail. That was said from reading and was wrong; the reviewer session had accepted it
  from reading too.
- **This worktree's hook settings are old**: written on 2 Dec, they name no limit, so the host's 30 seconds
  apply. The product has named 90 seconds for all four events since `1eddaaf7b` (13 Dec), and the module installed
  for this worktree is 0.40.0-beta41, from before that. Bringing the settings up to date is the maintainer's
  item, in one step with the pin advance; the reviewer session carries it.
- **The pinned engine cannot write a typed deferral east of UTC**: the pin is at `41b99bfc5` (24 Dec) and lacks
  `eebc63752` (27 Dec), which reads the capture's time as an instant. On the pin a fresh capture looks two hours
  old at UTC+2, in any session. So a new, short session would not have helped either.
- **A read-only probe of the four lines**: one process, the pinned engine's look-up with nothing stored, on a copy
  of the authority folder in the crew's scratch area. The copy was unchanged afterwards, and so were the home
  hook files. The line typed again: found in the tail in 1.3 seconds, but only through its reservation, which a
  part of the file may not accept; from the whole file it is accepted as typed by the human in 62.2 seconds. The
  lines for T021 and FR-099: not in the tail; accepted from the whole file in 65.6 and 59.4 seconds, matched by
  the message id alone. The first line, typed while a turn was running: not found at all, after 130.3 seconds and
  two whole reads. One whole read of that file is about 0.12 seconds for each megabyte on this machine.
- **The queued line, a finding of its own for the bug list**: a message typed while a turn runs has no user record
  in Claude Code's file. Its record is an attachment of the type `queued_command`, with no prompt id. The pinned
  engine does not find such a message, in the tail or in the whole file. On this tip, case 27 of
  `tests/unit/cited-turn-proof.tests.ps1` finds one in the tail when the hook's output is recorded under it. Not
  shown: one whose hook output was lost, and one that lies before the tail.
- **What was built**, in five parts, each red first; the counts are in this folder's quality evidence.
  (1) After a miss in the tail the look-up reads the whole file only when the message could lie before the tail:
  the time its first ledger row reserved it at is not later than the time of the tail's first record, in UTC,
  equal counted as older (`a7e2a6ba9`, `990637ce7`). (2) The message's own step does not try to land the capture
  it has just made; the turn's end lands it (`04466d163`, `9f7747e40`). (3) Where the rule spared the whole file
  for the cited message and the message ID then reaches any record, the whole file is read for the cited message
  after all and its answer comes first (`d78498ad0`, `55b08a9bc`). (4) The stored proof's version covers the new
  deciding function and the time reader it uses (`5e89b770b`, `e8c333617`). (5) The rule applies only to a first
  ledger row that the message's own prompt step wrote, with a census case that holds who may write such a row
  (`4b0dca8b8`, `7c5bd3d9c`, the guard's comment in `684aca539`).
- **Two choices in part 1**, accepted by the reviewer session: the tail's first time is taken from the first
  record that is not an attachment, because an attachment carries the time of what it reports; and a tail that
  holds a candidate it may not accept from a part of the file is not a miss, so the whole file is still read for
  it. A line whose hook output was lost is therefore still looked for in the whole file, as before T027.
- **The crew's miss, caught by its own neighbour suites before a push**: after the first four commits
  `tests/unit/authorization-consumers.Tests.ps1` was red in 3 of 65, in the cases of feature 203 T020 (the exact
  cited message is looked for in the whole file before a record found through the message ID is taken). The rule
  as first built went on to the message ID where it had spared the whole file, and a later message typed under
  the same prompt ID in the tail was taken for the cited one. The crew had called the rule's limit "on the safe
  side" to the reviewer session from reading, and the reviewer session had accepted it from reading. From here
  on, for the sender check, "safe side" is accepted only with the case that holds it. Part 3 closes the hole;
  cases 25g and 25h hold the property as the reviewer session worded it: the look-up's answer is the answer of
  the look-up before T027, or "not found", never another record.
- **Who writes a turn's ledger row**, read from the code for the reviewer session. One function appends every
  row that carries a turn. Its callers: the typed-authority capture, which reserves a message before anything is
  recorded for it and then adds a row for what was recorded, at a prompt step with the prompt event's id and at
  a turn's end without it; the turn end's recovery of a typed act; and the boundary verdict capture, which
  registers a verdict it read from a transcript entry under the event of the hook run that read it. One
  observation writer adds a row with the turn and no transcript path.
- **A row written later for an older message, a finding of its own**: the boundary verdict capture also runs at a
  prompt step. There it reads the transcript, where the message being submitted is not written yet, so an entry
  it finds is an older message, and its row carries a prompt-step event and a time later than that message's.
  The rule as first built would have trusted that time. Part 5 excludes the row by a field, not by a clock. Not
  checked: whether that row's turn identity always equals the key the message's own prompt step reserved, in
  which case the row is a turn's first row only for a message whose own step reserved nothing.
- **The rule's form now** (the reviewer session's ruling of 2026-12-31): it applies only to a first row that has
  one of the six prompt-step event names and carries a prompt event id. The id is made in the hook run of the
  message being submitted, so only a row that carries it is known to have been written in the message's own
  step. Every other first row, known or not, reads the whole file as before. No test fixture was changed: the
  three red cases of the consumers suite are green as they stand, which shows that rows of the older shape keep
  the old behaviour. FR-108 in spec.md has one sentence more that says so; it narrows what the requirement saves
  and widens nothing.
- **Where T027 saves, and where it does not**: it saves where the hook is given a prompt event id, which today is
  Claude Code. It does not save on a host whose hook is given no such id, nor for rows written before the id
  existed; both read the whole file as before. It also does not save a line whose hook output was lost.
- **The limit that stands**, held by case 25h: the message lies before the tail, its own row was written after
  the tail's first record, and nothing under its prompt ID is in the tail. In a real conversation that needs the
  tail to begin in the seconds between the host's stamp on the message and the hook's reservation of it. The
  message is then not found and nothing else is taken for it. What the human sees: the line waits, and after 30
  minutes it is refused with the words that ask them to type it again. The crew made no guess at how long the
  hook's delay is.
- **The guard and what it cannot see**: case 29 reads the product's code and holds that the ledger's one row
  writer is handed a prompt event id only by the typed-authority capture, and that the capture is handed one only
  by the prompt step's call. With the id added to a third call on a scratch branch the case went red. It does
  not see a row appended by code that names neither the ledger's path function nor the file.
- **An older message with the same words, found by the real-order suite**: before part 2, in a conversation
  longer than the tail, with an older message of the same words before the tail and no time readable in the
  tail, the message's own step wrote the new line on the strength of the older record, before the host had
  recorded the new message. Part 2 closes that at the message step. What stands open, from the crew's reading of
  the code and not run: at a turn's end or a later run the newest reservation is claimed first, so the new
  message's own record takes it when that record exists; an older record with the same words can take it only
  when the host never wrote the new message and the look-up reads the whole file. The reviewer session has it;
  the crew does not fix it on its own.
- **No stored proof is written by the landing**: it looks the message up with nothing stored. The reviewer
  session accepted that and nothing was changed.
- **Seen in the look-up's row filter, at rest**: it takes any line with the turn, whatever the line's kind. The
  observation row carries no transcript path, so it is never the row the message is read from; it can be the
  turn's last row, which is used only for the host when a caller names none, and it names the same host.
- **An approval typed while a capture waits** (read from the code for the reviewer session, not run): it is
  stored at the message, before the step that stalls. It is checked where it is used. A message with a ledger
  row and no hook output is looked for in the whole file, so its use is delayed where a script uses it, and it is
  not usable from inside a hook at that size. T027 does not change this case.
- **Four additions wait for the maintainer's word, and none is built**: a time bound on the look-up; a way out,
  without the human's hand in the store, for a capture that can never be checked; the prompt step printing its
  event line first, so that a stopped step still ties the message; and a line at session start when a project's
  deployed hook limit is under the engine's own budget. The CI speed crew's run on `434bb9a95`, with a 400 MB
  conversation and the 90-second limit, showed the engine's own 45-second budget cutting every step, with
  nothing visible to the human in eight hook runs.
- **Two real-host cases for T023** were offered by the crew that owns the driver and are committed unchanged with
  their rows in `tests/real-host/cases/207/README.md`. They are not among T018's three cases; the reviewer
  session rules what they count as.
- **A wrong row in the pushed plan, corrected here**: T023's row in the plan table carried its "done" in the
  agent column and its 1.25 in the verdict column since `434bb9a95`. The row now reads done, by Claude, at 1.25.
- **Checks**: on the committed tree at `7c5bd3d9c`, 24 neighbour suites and the 16 of the structural set, 40 green of
  40; on `684aca539`, a comment-only commit, the proof suite and the structural set again, 17 green of 17; in the
  review layout at `684aca539` the three lifecycle lanes, each alone and one after the other, all exit 0. The
  home hook files were hashed before and after every run and were unchanged. The counts for each part are in
  this folder's quality evidence.
- **Not run locally**: the five suites that start real host programs, the public review command's suite, and any
  Codex run. No Linux subset: no path, launch or line ending handling changed.
- **Left behind by the crew, nothing removed**: the temporary homes and the layout clone of these runs in the
  temp folder, the probe's copy of the authority folder in the scratch area, and the scratch commits in the
  crew's scratch clone.
- **Class closure**: CLOSED for a line typed in a conversation longer than the tail whose prompt step was given a
  prompt event id: cases 25b and 26 fail if that step reads the whole file again, case 29 fails if another
  writer copies the id into a row written at another time, and cases 25g to 25k fail if the rule answers with
  another record or trusts a row that is not the prompt step's own. NOT closed, and named above: a line whose
  hook output was lost, the queued line, and a capture that can never be checked; the four additions cover
  those and wait for the maintainer.
- **Effort**: 1.0 against 0.5 planned. The planned half point is left as it is in the plan row. The second half
  is part 3, part 5 and the guard, which the plan did not foresee.

### DRIFT-019 — 003 T025, T026 and T024's first part: the stored proof holds again, and the conversation file and the ledger are read once in a process (records, iteration 3)

- **T025's first step, the other readers**: every reader of a conversation file in Specrew was read for the
  lines it takes a hook's record or a prompt event from. Two do: the full reader and the proof's own context,
  both in `scripts/internal/bootstrap/HumanAuthorityStore.ps1`. The list went to the reviewer session, which
  checked by search that the four words a hook's record is known by are read in that file only. The stop
  condition of the task was not met.
- **What real files hold**, counts only, read with scripts that print numbers: Claude Code writes one line of a
  request kind for about every message, which repeats that message's hook text. One real conversation file of
  506 MB holds 1842 of them, none with the words an assistant record starts with. The two generated files of
  76 MB used for measuring hold none. None of the seven shapes below occurs in any of the three files, and the
  new scan, simulated for every typed message in them, refuses none of 1036, 1876 and 1876.
- **The line rule**, as the reviewer session ruled it on 2027-01-01: one function says of a raw line whether the
  full reader could take a hook's record from it (it parses; it does not hold the assistant literal; it is an
  attachment of that type and hook event). The chain scan, the scan for the message's prompt events and the
  pinned positions all use it. A line that cannot be parsed and holds the event's id still cancels the proof.
  The request lines above no longer cancel one.
- **Seven shapes in which the proof read a message's hook chain differently from the full reader**, found by
  reading the two side by side, each built as a generated fixture under one property: the proof answers as the
  whole-file reader, or it is refused. Where the proof took more, it is now refused: a hook record or a link of
  the chain on a line that holds the assistant literal (closed by the line rule); a chain deeper than 32; an
  attachment with two different parents; an attachment whose id is also a message's id. Where it took less, it is
  refused too: a hook record with no id of its own under the chain; a line read before its parent joined the
  chain. The seventh, a hook record that lies before the tail of the file, the proof answers as the whole-file
  reader does; the look-up's tail window reads that shape differently from the whole file with or without a
  proof, and it is not changed here.
- **A corner the crew reported wrongly first**: the two shapes where the proof took less were reported green.
  A probe in the scratch area, with the event's ledger row under another key and another session, showed the
  proof answering "not recorded by the hook" where the whole-file reader says bound. It was reported before
  anything was built; the reviewer session ruled both closed by refusal, with the two fixtures red first.
- **One refusal more**: a prompt event that equals an id of its own chain or the message ID gets no proof. One
  case holds it.
- **Read once in a process** (T025's second part): the conversation file's bytes, its text and the set of
  characters it writes as real escapes are one object, kept for the process, one file at a time, under the
  file's full path, length and write time, and only when the bytes read have the length the key names. Nothing
  is kept on disk and nothing is read incrementally.
- **T026, three pieces of bookkeeping**: the entries of a parsed window are kept with the window, once per
  caller host and identity kind, each read still making its own entry and turn objects; no memo is keyed by a
  whole line for a window larger than that memo's limit, which has a name now and the same value; the blank-line
  check uses the line's own length and Trim. The first of the three was the cost: the memo keyed by a whole line
  forgets everything at 64 million characters, so on a larger file every answer built the entry of every user
  record again.
- **T024's first part, brought forward** by the reviewer session on 2027-01-01 after the timing below: the turn
  ledger's text, lines and parsed rows are one object of the same form. Four readers take it: the sender
  look-up, the identity resolver of the full reader, the full reader's prompt-text branch and the proof's
  context. The context now finds the rows that hold one of its keys by searching the text for each key and
  taking the line a hit lies wholly inside. The ledger's other readers are the writers' own checks of what is
  already recorded; they run once for a message and are not changed.
- **Timings**, in the scratch area, on a built conversation file of 75.5 MB with 1000 typed messages, 1000 ledger
  rows and a tool result of 78 KB between the messages, twelve answers spread over the file, one process, idle
  machine. With no proof yet: 39 s before T026 (7.2 s the first answer, 2.9 s each of the others), 15.6 s with
  T026 (5.7 s, then 0.9 s), 11.7 s with the ledger read once (5.8 s, then 0.52 s). Through stored proofs, with
  the file that defines the coverage phrase loaded as the turn-end provider loads it: 0.28 s each before the
  ledger part and 0.13 s after. The once-per-process read of the conversation file saved 0.04 s a proof on this
  file, which has almost no escapes; on a generated 76 MB file with 47616 of them the pieces it removes, timed
  alone, are about 0.5 s a proof.
- **What a process without that file pays**: a process that reads the approval form of a typed text without the
  file that defines the coverage phrase loaded pays 0.13 s for each new text, in a command look-up that fails.
  The turn-end provider loads the file. Named to the reviewer session, not changed.
- **Three traps in the crew's own probes**, each corrected before a number was reported: a built file whose
  records carried one fixed old time, so that the look-up rightly did not read the whole file for them; wrappers
  around product functions that changed the proof's version, which is a hash of function text, and sent every
  check to the full path; and a measuring fixture of another crew whose ledger names messages that are not in
  its conversation file, which that crew was told.
- **A red that belonged to the scratch clone**: on the scratch clone one structural suite,
  `tests/unit/every-suite-is-named-by-a-lane.tests.ps1`, was red in 1 of 97. It named two old probe files that
  lie on that clone's disk, ignored and in no commit. On the project's committed tree it is 99 of 99.
- **Commits**: T025 `51e4f1c26` and `3c4f9671b` (tests, red 23 of 145 and 27 of 159), `bfb8991ba` (the line
  rule, 14 red left), `1587e7fd9` (the chain, 159 of 159), `b2e72a542` (test, red 2 of 165), `1d04aad60` (read
  once, 165 of 165); T026 `453aa32ed` (test, red 3 of 176), `2cb5f6993` (176 of 176); T024's first part
  `7268f37dd` (test, red 4 of 183), `04809562e` (183 of 183).
- **Accepted by** the CI speed crew's measuring kit, on its fixture with one request line for each message, at
  the real budget (spec.md, Amendment 6). This crew does not run it. From the timings the crew expects every
  proof to be written in the first run; whether a completed turn end is under 30 seconds is not claimed.
- **Class closure**: CLOSED for the proof and the full reader reading a message's hook chain differently, on the
  sixteen generated fixtures of case 30 and the rows of case 24b, by the property that the proof answers as the
  whole-file reader or is refused; and for the three costs, by counts that a test reads (windows read and escape
  scans in case 31, entries built and whole-line keys held in case 32, ledger rows parsed in case 33). NONE for a
  shape nobody has generated: the property is held for the fixtures, not proved for every file.
- **Effort**: T025 1.5 against 1.5 planned; T026 0.5 against 0.5; T024's first part about 0.35 against 0.25.

### DRIFT-020 — Four small fixes join for a typed line whose hook output is lost, and the cap of iteration 3 is 21.5 (scope, iteration 3)

- **The decision**: the reviewer session put four fixes to the maintainer as one decision, to add them to
  beta46 and raise the cap of iteration 3 from 20 to 21.5 points, and named the line to type for it ("yes, cap
  21.5"). The maintainer's words, typed in the reviewer session's window and relayed with their times: at
  23:43:37 UTC on 2026-12-31, "What should I agree for 207?", and at 23:44:01 UTC, "Yes". The reading that "Yes"
  is yes to all four fixes and to the cap of 21.5 is the reviewer session's; the crew records it as relayed. The
  relayed words give no push word and no approval line.
- **What joined**: T028 (the landing's look-up inside its own time slice, 0.75), T029 (a capture that can never
  be checked is set aside by Specrew itself, 0.5), T030 (the marker first, 0.5) and T031 (the session-start line
  about a deployed hook limit under the engine's budget, 0.25). Requirements FR-109 to FR-112, spec.md
  Amendment 7. The reviewer session sized T029 at 0.25 to 0.5; the plan carries 0.5.
- **The cap**: 21.5 for this iteration, in `.specrew/iteration-config.yml` with the obligation to restore 20
  when the iteration closes. The plan is 21.5 of 21.5, so nothing more joins without a decision.
- **Why**: three typed deferrals of 2026-12-31 did not land (DRIFT-018), and the CI speed crew then measured a
  line whose hook output is lost on a 400 MB conversation file: after it every turn end and the next three
  message steps stop at the budget with no output at all, and no line reaches the human (spec.md, Amendment 7).
- **The reviewer session's bounds**: no new typed form, no gate and no limit change; the budget and the hosts'
  limits are not touched. The size of T028's time slice, T029's number of tries or time, and the sentences the
  human reads in both go to the reviewer session before they are built. Each of the four is red first; the
  lifecycle lanes run before a push where the dispatcher, the deployer or the handover provider is touched; for
  the marker, the cases are a provider that hangs after its marker and one queued line with its hook output
  intact.
- **The order** the reviewer session set: T025 and T026, then T024's first part, then T030, T028, T029 and T031,
  then T024's second part, then T006 onward.
- **Accepted by** the CI speed crew's case of a typed deferral whose hook output is lost, on its 80 MB and
  400 MB files. Its measurement of 2027-01-01 is the picture before. This crew does not run it.
- **Nothing is built for the four in the commit that records this.**
- **Class closure**: NONE — a scope decision by the maintainer, recorded in the specification, the tasks, the
  plan, the iteration configuration and here.
- **Effort**: none for the records. The four tasks carry their own.

### DRIFT-021 — 003 T030: the message's marker comes first, and the marker of a stopped provider still reaches the host (records, iteration 3)

- **What was wrong**: the handover provider printed the message's marker as its last line, after its long work.
  The dispatcher drops the whole output of a provider it stops at the budget, so on a long conversation the
  marker never reached the host's record of the hook output. A message with no hook record is read as one whose
  hook output is still awaited, and the look-up for it goes to the whole conversation file (DRIFT-018; spec.md,
  Amendment 7).
- **The fix** (`436eb1514`; the test first in `bbdc70ae4`, red in 2 of 36): the provider prints the marker as
  soon as the event id is made, before the long work. The dispatcher, after it has stopped a provider, reads what
  that provider had written and passes on one thing from it: a line that is exactly the marker. Everything else
  the stopped provider wrote is dropped as before. Both copies of each of the two files and the deployed mirror
  carry the same text.
- **Two choices, each accepted by the reviewer session and each with its case**: a marker is passed on only
  from a provider the dispatcher stopped, never from one that ended with an error, whose output is dropped whole
  as before (case 4d); two different exact markers from one stopped provider are passed on as none (case 4c).
  Lines that only resemble the marker are dropped (case 4b).
- **The wait**: after the stop the dispatcher waits for the stopped process's output pipe to close, at most
  `$script:DispatcherStoppedProviderPipeWaitMs`, one named value of 2000 milliseconds. When the wait runs out,
  nothing of that provider is passed on, the marker neither, and the hook run goes on as it did before this
  change. It adds at most two seconds to a run that was already cut at the budget. In the crew's probe the
  output a provider had written before the stop arrived 68 milliseconds after it.
- **The queued line**: a message typed while the crew is working is found and is the human's with its hook
  record in the order the provider now writes it (the marker, then other lines) and with the marker alone. The
  case is in `tests/unit/authorization-sender.Tests.ps1` and was green before the fix as well as after, since
  the reader takes the marker from anywhere in the hook record; it holds the side the reviewer session asked
  for, that nothing about a queued line changes.
- **What it does not do**: the ledger row that names the marker's event is still written inside the long work.
  A provider stopped before that row exists leaves a marker no row names; it binds the message to no row, and
  the message is then read from the tail as one the prompt step missed, not as one still awaited. A provider
  stopped before the event id is made prints nothing. The bounded look-up and the way out are T028 and T029.
- **A figure to read with care**: the elapsed milliseconds in a `skipped-providers` record are the whole hook
  run's time at the moment a provider was stopped or skipped, not that provider's own time. The time of each
  provider is in `hook-timings.jsonl` (T022).
- **Checks**: in the quality evidence. The lifecycle lanes ran before the push, as the standing practice asks for
  a change to the dispatcher or the handover provider.
- **Class closure**: CLOSED for a marker lost because the provider that printed it was stopped afterwards: the
  provider's marker is its first line (case 4e fails if a line is printed ahead of it), and the dispatcher's rule
  for a stopped provider is one function with its cases. Not closed: a stop before the marker is printed.
- **Effort**: 0.5 against 0.5 planned.

### DRIFT-022 — A long conversation read cold: what the block measured, where the old answers are read, and what stays open (decided, iteration 3)

- **The measurement**: the CI speed crew ran its cases on `15e71efca` (T025, T026 and T024's first part) with the
  real budget of 45 seconds. At 80 MB, idle, twice: all 11 old answers proven in the first turn end, which took
  43.3 and 42.1 seconds, and later turn ends 20.7 and 20.6. At 80 MB under load: all 11 in the first run, which
  was stopped at 48.1 seconds; the second completed in 30.2. At 400 MB with the proofs stored: 31.3 and 30.1
  seconds. At 400 MB cold: six turn ends of 46.6 to 47.3 seconds, the conformance provider stopped each time
  after 34 to 35 seconds, the navigator never started, and no old answer was ever proven. Cold, 160 MB recovers
  in the second run and 240 MB never does; by lines through those points the cold limit is near 220 MB idle and
  145 MB under load.
- **The reviewer session's ruling on acceptance**: the target of under 30 seconds is for the steady state; the run
  that writes the proofs must complete inside the budget. Met at 80 MB, not met at 400 MB.
- **Where the time goes**: the first whole read of the file, 11.9, 21.9, 32.5 and 54.2 seconds at 80, 160, 240
  and 400 MB, of which the parse is 4.8, 7.7, 10.3 and 16.4. The rest is one walk over every record that is not
  an assistant record, an attachment or a turn context. The resolution of identities is the small part, 0.58
  seconds at 80 MB and 3.2 at 400 MB. The crew had said the repeated resolution was the larger part; the crew's
  counts showed that wrong, and keeping it once does not move the cold limit.
- **A count by this crew, numbers only**: of the records the walk hands to the entry builder, 1,939 of 20,548
  make an entry in a copy of an 80 MB fixture file, and 1,053 of 180,543 in one real conversation file of
  540 MB. The builder finds "no message ID" as its fourth step, after it has read the role and the text.
- **Where the old answers are read, corrected**: the crew first told the reviewer session that the turn-end check
  reads the old workshop answers only while a workshop file is the one in view. That was wrong. The feature the
  project's feature record names is offered as a candidate whenever it has a feature-level workshop file,
  spec written or not (iteration 002, T023, FR-074), and every candidate is read by the strict reader, which
  verifies the sender of the agenda answer and of every completed lens answer, before the iteration is looked
  at. So the old answers are checked at every turn end of every stage, except while a boundary verdict is
  pending. The CI speed crew found the route in its marked runs; this crew confirmed it from the code. A new
  session does not help: the look-up reads the file that the answer's own ledger row names.
- **Seen beside it, open, no action in this iteration without a decision**:
  - A complete workshop has every answer's sender verified at every turn end, and the candidate loop then drops
    the result, since only an active workshop counts there. Read through: no line, stop or record at a turn end
    depends on it, and the specify gate verifies the same answers by its own route
    (`Test-SpecrewLensWorkshopRecords`), so the check is nobody's only cover. A workshop file rewritten after the
    specify boundary is caught by nothing today, with the check or without it. The change that would stop the
    check for a workshop that cannot be active is a proposal item of about 0.5, the maintainer's decision, not
    built.
  - The stored proof's version is a hash of the text of the functions that decide it, so any change to one of
    them makes every proof cold once, in every project, after the update.
  - What happens to a lens answer typed for the first time in a conversation already above the limit: not
    measured.
  - A process that checks typed answers without shared-governance loaded pays about 0.13 seconds for each new
    text. Seen in the crew's probe only.
  - A session already above the cold limit when beta46 arrives stays cut until a step outside the budget
    exists.
- **What the reviewer session puts to the maintainer**, none of it decided and none of it built: the cheapest
  test first in the walk together with keeping the resolution once (0.5) and a faster escape scan (0.25), for
  beta46, over a plan that is full; as proposals, a rule version raised by hand with a guard, a step in
  `specrew update` that writes the proofs and a second drop of lines before the parse; and, ahead of the speed
  changes, the complete-workshop check above.
- **Decided since**: the maintainer chose the complete-workshop change for beta46 (DRIFT-026), and it is built as
  T032 (DRIFT-027). The other lines above are not in this iteration.
- **A prototype for the number, on hold**: the reviewer session asked for the first read's time before and
  after "the message ID first", from a prototype in the crew's scratch clone only, bounded to about an hour, and
  counted it as the preparation of a decision. It then put the prototype on hold until the maintainer has
  answered on the complete-workshop check, since without that check the first read no longer happens at a turn
  end for a project past its workshop. Nothing was built.
- **Class closure**: NONE — open. The cold limit is a measured fact of this block, and what is done about it is
  the maintainer's decision.
- **Effort**: none against a task; reading and one count.

### DRIFT-023 — 003 T028: the landing looks a typed deferral's message up inside a time slice of its own, and a look-up that runs out is not finished (records, iteration 3)

- **What was wrong**: a typed item deferral is landed by looking its message up in the conversation file. Where
  the message has no hook record the look-up reads the whole file. On a very long conversation that took the
  hook run's whole budget: the run was stopped with nothing said, the capture stayed, and every later run did
  the same (DRIFT-018; spec.md, Amendment 7).
- **The fix** (`79e902540`; the test first in `c42cf8993`, red in 15 of 115; a comment on one case in
  `db419cace`): the landing starts one clock for all its captures, and the look-up asks it in three places:
  before a window of the file is read, between the lines of a window's parse, and between the records of its
  walk. The slice is one named value of 15 seconds, fixed and not derived from the budget. The dispatcher, the
  45-second budget and the hosts' limits are not touched. Only `scripts/internal/bootstrap/HumanAuthorityStore.ps1`
  changed.
- **"Not finished" is a third answer** (the reviewer session's ruling, 2027-01-01), each part with its case in
  `tests/unit/item-deferral-real-order.tests.ps1`: it is not an acceptance; it is not a refusal, so the capture
  keeps its name; it is not "turn not found", so the 30 minutes a missing record is waited for cannot turn it
  into a refusal (a capture two hours old still waits); nothing is remembered from it, so the next look-up in
  the same process finds the message; no proof is stored from it. A parse that is cut keeps no window and a walk
  that is cut is not kept. The journal of the landing gets one row with the outcome `not-finished` for each run
  that ran out, which is what T029 will count.
- **What the human is told**: once for a capture, however many runs run out, in the sentence the reviewer
  session ruled (as first ruled; the quotes around the typed line became single quotes by DRIFT-024): "Specrew
  has not yet checked your line "<the typed line>": this conversation is long and the
  check did not finish in time. Nothing is deferred yet, and nothing you wrote is lost. Specrew tries again by
  itself; there is nothing for you to do now." It is a note and never stops a turn (the reviewer session's
  decision, 2027-01-01, written with its date in the comment of the list of recorded lines).
- **The writer's own check**: the writer of the deferral checks the sender again, inside the same slice. A
  refusal by the writer that came with a cut of that check is treated as not finished, and nothing is written.
  The two are told apart by a count of cuts taken before and after the writer runs, not by the writer's words,
  which are the same for a sender it could not accept whatever the reason. A refusal in a run with no cut stays
  a refusal, with its case. The case for the cut clears the sender memo before the writer runs, and that is the
  test's doing: run once without the clearing (2027-01-01), the writer's check was answered from the landing's
  own finished look-up and the entry was written, rightly, since a look-up did finish. No way was seen for an
  entry to be written with no finished look-up.
- **What this does not bound**: the turn-end check's own reading of a very large conversation file (DRIFT-022)
  is not bounded by this; only the landing sets the clock. The read of the file's lines itself cannot be
  interrupted. Measured alone, one run each: 0.31 seconds for a file of 76.2 MB (32,595 lines) and 1.23 seconds
  for one of 518.8 MB (232,881 lines). The parse of one line and the step for one record are not interrupted
  either; a single very large line was not measured.
- **Seen beside it, and not changed** (the reviewer session recorded it for the bug list, 2027-01-01): when the
  previous turn's end completed and the message step is then cut, no new turn token exists. A declaration with
  the older token is refused with a sentence that points at a line the agent was never given, and a turn end
  with changes blocks once in that turn (up to three times on a host without the continued-stop signal) until a
  message step runs the check again. It is not a loop. From the code only and not tried: a declaration with no
  token, while exactly one other session is live, is stored under that other session. In the crew's own session
  the other branch applied: the token issued at 2026-12-31T20:31:32Z was never used up, because no turn end of
  that session completed the turn-end check after 2026-12-31T20:18:30Z, so no turn end of it was judged in the
  hours in which T030 and T028 were built. Each push of those hours was held by the suites, the lanes, the
  linters, governance, the clean clone and CI; no review round was launched and no boundary crossed.
- **Class closure**: CLOSED for a landing whose look-up holds the hook run past its slice, by the cases above.
  Open beside it and named where they live: a capture that can never be checked is set aside by T029; the
  turn-end check's own reading is DRIFT-022; the turn token after a cut message step is on the bug list.

### DRIFT-024 — 003 T028: the not-yet-checked note was said again at every hook run, because its sentence quoted the typed line in double quotes (records, iteration 3)

- **What was wrong**: found by the CI speed crew on `9d089ca27`, on a project of about 400 MB with the hook
  output of one turn lost: the note T028 added, ruled to be said once for a capture, was shown at a turn end, at
  the next message and at the next turn end. The store marks a line as said when it composes it; the dispatcher
  then decides whether the line reached the human by looking, in what it delivered, for the typed phrase in
  single quotes, and puts a line it does not find back, to be said again. Every other sentence of the store's
  function quotes the phrase so. The new one quoted it in double quotes, so it was put back after each showing.
  A capture that never landed would have had the note at every message and every turn end.
- **How it got through**: the root is the wording: the reviewer session ruled the sentence with the typed line in
  double quotes (its own account, 2027-01-01), and the crew built it so without reading the dispatcher's test.
  The cause it was not caught is the missing case: no case passed a sentence through that test, and T028's
  cases read the sentence from the store's function alone.
- **The fix** (`ce82d9471`; the test first in `7b1ddd97d`, red in 3 of 65 and 1 of 115): the sentence has the typed
  line in single quotes (the reviewer session's ruling, 2027-01-01); its words are otherwise the same. The
  dispatcher's rule is not changed.
- **The case that was missing** (`tests/unit/not-recorded-report.Tests.ps1`, case 13): a census. The list of
  sentences is held against the store's own function, read as a syntax tree: every reason the function names
  has a sentence in the list, and the list has one sentence for each branch of the function. Each is composed
  by the store and handed to the dispatcher's own function as delivered, and none may be put back; with nothing
  delivered all are put back, so the case can fail. A sentence added to the function without a row in the list
  turns the case red, and so does one that quotes the phrase another way. Case 13b: the note across three hook
  runs is said in the first and not in the two after it.
- **Seen beside it, and not changed**: the dispatcher looks for the phrase anywhere in what it delivered, so
  one delivered line stands for another row with the same phrase. A typed line that itself holds a single quote
  does not break the search, by the code; no case was built for that. Several sentences quote the typed text
  and not the phrase the dispatcher looks for; where the crew opened the writer the two are the same or the
  sentence holds both, and the other writers were not opened.
- **Class closure**: CLOSED for a sentence of the not-recorded journal that the dispatcher cannot recognise as
  delivered, by the census, which holds the next sentence too.

### DRIFT-025 — 003 T029: a typed deferral whose look-up ran out of its slice in three hook runs is set aside, and the human is told how to defer it after all (records, iteration 3)

- **What was wrong**: after T028 (DRIFT-023) a look-up that runs out leaves the capture waiting. A capture on a
  conversation too long to read inside the slice would wait for ever and use the slice at every hook run.
- **The fix** (`d189cfc1a`; the test first in `1b9299ca0`, red in 8 of 126 and 1 of 65): the landing counts,
  from the rows of its own journal, the runs in which a capture's look-up ran out. On the third it sets the
  capture aside as a refused capture is: the file is renamed, the journal gets a `refused` row, nothing is
  deferred, and a later run does not try it again. The number is one named value of three (the reviewer
  session's ruling, 2027-01-01). Only `scripts/internal/bootstrap/HumanAuthorityStore.ps1` changed.
- **Only runs in which the capture's own look-up ran out count** (the crew's choice, accepted by the reviewer
  session, 2027-01-01): a run that left the capture for another reason writes no such row. The clock is one for
  all the captures of a run, so a capture reached after an earlier one had used the slice was cut without
  having been tried. It now waits with no row and is told the not-yet-checked note, so a line is never set
  aside without having been tried. T028's own case cuts one capture in three runs, each for a point of its own;
  it lifts the number inside its own process, with a comment, and its 18 assertions are as they were.
- **What the human is told**: once, as an ordinary line and not a note, in the sentence the reviewer session
  ruled: "Specrew could not check your line '<the typed line>' in this long conversation, so nothing was
  deferred. Nothing you wrote is lost. To defer it, type the line again; if that also fails, start a fresh
  session in this project (not a resumed one) and type it there." The census of DRIFT-024 holds it.
- **When the set-aside is reached** (read from the code by the CI speed crew, whose run on `9d089ca27` shows
  it): a line whose hook output was lost once normally lands by the end of the next turn, while it is still in
  the last two megabytes of the conversation file, because a later marker in the file lets the look-up accept
  it from the tail. Three runs that run out need later outputs lost too, or more than two megabytes written
  after the line. Measured on `ae787e1a5` by the CI speed crew at 400 MB, one run: two lost outputs in a row were
  enough (the turn end, the next message step, the turn end after it).
- **A limit, recorded and not changed** (the reviewer session, 2027-01-01): with several captures waiting on
  the same long conversation, the one in front takes the slice for three runs before the next is tried, so N
  such captures take up to three times N hook runs to clear, each with up to 15 seconds more in the handover
  step. In front is the first by file name, which is a hash, and not the one typed first: in the CI speed crew's
  run the newer one went first. The bound is the same either way. If a project shows it, the cure is an order in
  which the capture that ran out goes to the back.
- **Class closure**: CLOSED for a capture that waits for ever on a look-up that cannot finish, by the cases in
  `tests/unit/item-deferral-real-order.tests.ps1`. The limit above is open and named.

### DRIFT-026 — A finished workshop is not checked again at every turn end of an iteration, and the cap of iteration 3 is 22 (scope, iteration 3)

- **The decision**: the reviewer session asked the maintainer whether beta46 should stop checking a finished
  workshop's answers again at every turn end, at 0.5 points and with the cap from 21.5 to 22. The maintainer
  asked "What do we loose?", was told the costs, and typed "yes, cap 22" in the reviewer session's window on
  2027-01-01 at about 10:30 UTC. The time is approximate. The relayed words give no push word and no approval
  line.
- **What joined**: T032 at 0.5, requirement FR-113, spec.md Amendment 8. It goes before T031, of which nothing
  was committed.
- **The cap**: 22 for this iteration, in `.specrew/iteration-config.yml` as OVERRIDE 14, with the obligation to
  restore 20 when the iteration closes unchanged. The plan is 22 of 22.
- **Why**: DRIFT-022. The candidate look-up verifies every stored answer of a finished workshop at every turn
  end and then drops the result, since only an active workshop counts there.
- **A limit added before anything was built**: the CI speed crew read that before the first boundary the strict
  reader's result is not dropped. There a workshop that claims to be complete with an answer nobody typed gets
  the repair message at the turn end, through the start-context path. The reviewer session corrected its own build
  line: before the first boundary nothing changes, and a state that is missing or unreadable means the full
  check.
- **Seen beside it, for the bug list, not changed here**: that repair message names the wrong cause. The reason
  `workshop-completed-human-turn-receipt-invalid` has no text of its own and gets the one about the agreed
  coding rules. It is the same in beta45. T032 leaves the message as it is.
- **Nothing is built in the commit that records this.**
- **Class closure**: NONE — a scope decision by the maintainer, recorded in the specification, the tasks, the
  plan, the iteration configuration and here.
- **Effort**: none for the records. T032 carries its own.

### DRIFT-027 — T032 as built: when a finished workshop's answers are left unread at a turn end (records, iteration 3)

- **What is left out**: in the candidate look-up of the turn-end check, the strict reader is not asked about one
  candidate. The strict reader verifies who typed every stored answer, and the loop keeps its result only when it
  is "active".
- **The condition, and the state it is read from**: `.specrew/start-context.json` was read, and its session state
  holds a boundary and an iteration number; the candidate is the feature that file names; and the candidate's
  `lens-applicability.json` alone says that the agenda is confirmed and that every selected lens is done. Then the
  start-context path reads the iteration's workshop, and the feature-level result has no consumer.
- **Everything else is the full check, as before**: before the first boundary; another feature; a start context
  that is missing, unreadable, without a boundary or without an iteration; a workshop file that is missing, too
  large, not readable or unclear in any field.
- **The two conditions of the decision, each with its cases** in
  `tests/integration/workshop-candidates-name-the-created-feature.tests.ps1`: over 27 forms of the workshop file,
  where the file says that the workshop cannot be active the strict reader never says that it is; and the specify
  gate still refuses an answer nobody typed in a file that claims to be complete. The repair message before the
  first boundary is held by case 16a5 of `tests/integration/conformance-detection.tests.ps1`, green before and
  after the change.
- **Not touched**: the strict reader, the start-context path, the intake, the nudge after a tool call, the repair
  texts and the gates.
- **What is given up**, as the maintainer was told: nothing that a turn end says, stops or records. A workshop file
  rewritten after the specify boundary was caught by nothing before this change and is caught by nothing after it.
- **Not measured by this crew**: the time it saves on a long conversation. The CI speed crew measures it at the
  real budget.
- **Class closure**: NONE — one wasted reading removed under a named condition; the cases above hold the condition.
- **Effort**: 0.5, as planned.

### DRIFT-028 — T031 as built: the session start says when a deployed hook limit is missing or too low (records, iteration 3)

- **What was added to the requirement**: FR-112 spoke of a limit under the budget. The case that lost the human's
  output had no limit in the deployed entry at all, so the host's own default applied. By the reviewer session's
  ruling of 2027-01-01 that is said too, where the host's manifest names a limit for the event. FR-112 has one
  sentence more.
- **As built**: at every session start the dispatcher asks `Get-SpecrewHookLimitWarning` in
  `scripts/internal/specrew-hook-health.ps1`, with the budget it was started with. The reader takes the key and the
  events from the host's manifest and looks at Specrew's own entries only, never at a hook of the user's. One line
  names all the events concerned. It is a note: shown where the host has a field for the human, context only where
  it has none, never a stop. A file that cannot be read, a missing helper or an older one says nothing.
- **The remedy was proven first**: the line sends the human to `specrew update`. In a temporary project with a
  private home the update's hook step writes the manifest's limit into every Specrew entry, from no limit and
  from 5 seconds, on the four hosts whose manifest names limits
  (`tests/integration/update-replaces-released-hooks.tests.ps1`, case 7b).
- **Found on the way and fixed in the same change**: on a host whose session start is plain text, a line for the
  human turned the output into an object that held that line alone, so the orientation would have been lost. The
  text now travels in the same output as the model's context; case 15 holds it. No earlier line was said at a
  session start, so nothing released did this.
- **The crew's own worktree** has deployed entries with no limit, so its next session starts on this code say the
  line. Nobody runs the update there; that redeploy is the maintainer's. No special case was written for it.
- **Cost**: one call took 0.34 seconds in a new process and 0.03 to 0.05 after that, measured alone.
- **A slip of the crew's while building it**: the new session-start case first ran twice without keeping the host
  programs off the PATH, so the dispatcher's version probe probably started the real claude and codex programs,
  with `--version` at most; the output was not captured. The case now runs on a PATH without any host program,
  proven before the run, and asserts that the recorded version is "unknown"; the crew's own suite runner does the
  same for every suite and stops when one still resolves. Reported to the reviewer session at once.
- **Two gaps seen by reading, for the bug list, nothing built**: (1) a message Codex wraps in its
  `codex_delegation` tag has no sender rule in the Codex manifest or in the dispatcher's own fallback table; a gap in
  the rules, not a proven fault. (2) After a resume Codex on Windows can name its transcript with the `\\?\` prefix,
  which the location check for stored transcripts would read as outside the host's folder. The one mode that makes
  that check has no caller in the product today.
- **Class closure**: case 15 fails when a session start loses its text to a line for the human; case 7b fails when
  the update no longer writes the limits.
- **Effort**: 0.5 against the 0.25 planned, which stays as planned. The reviewer session accepted it beforehand.

### DRIFT-029 — T033: a workshop answer with blanks at its ends was recorded and then refused, and the cap of iteration 3 is 22.5 (fault and scope, iteration 3)

- **The fault**: the receipt of a typed workshop answer held the hash of the reply exactly as the hook received it.
  When the receipt is used, the message it cites is read from the transcript without blanks and line breaks at its
  two ends, so the two hashes differed. The human read that the answer was recorded, and the next step refused it.
  It is in the released beta45.
- **Where it shows**: on a downstream project, in the Codex desktop app. The reviewer session counted the endings in
  Codex session files: 251 typed messages in ten terminal sessions, none with a blank at the end; in the affected
  session all three replies after it was opened again in the desktop app end with a line feed. One message in
  another desktop session has none, so it is not proven to be always.
- **Reach**: every receipt of that writer: the product-domain answer, the agenda, each lens, a delegation and the
  skip. The workshop repair already stored the trimmed hash; boundary verdicts, stop answers and deferrals compare
  their text in another way.
- **The decision**: both parts in beta46 at 0.5, the cap from 22 to 22.5 (spec.md, Amendment 9; OVERRIDE 15 in
  `.specrew/iteration-config.yml`). The obligation to restore 20 when the iteration closes is unchanged.
- **As built**: the receipt's hash and the skip's text are made from the trimmed reply. The turn built from a
  transcript record also carries that record's own text, and only when it differs from the turn's text at the two
  ends; the match tries its exact hash last. Nothing under the project is read for it, and the sender check and the
  shared reader of transcript text are not touched.
- **Claude**: its transcript keeps the ends too; 9 of 71 typed messages of the crew's own session have them. That the
  hook receives the same ends was not shown, so where they differ an older receipt does not match and the human
  answers again.
- **An edge closed on the way**: one typed message answers one question (E84b), and that check compared hashes
  first. With an older receipt and an update between two deliveries of one message, the second could have been
  recorded for the next question. The check now takes the trimmed and the untrimmed hash of the same reply; the
  message's id or turn must still be the same. With that guard switched off its cases fail. The question-on-screen
  check also refuses this on a host whose conversation can be read, and was not relied on.
- **Cost**: the code that builds a cited turn is part of the version of a stored proof, so every stored proof is
  made again once. T025 to T027 already have that effect in beta46.
- **For the bug list, seen once by the reviewer session and not checked**: a turn that starts with a message from
  another Codex thread gets no turn token, and its turn-end declaration then failed with several sessions active.
- **Class closure**: the suite now types every answer of a whole workshop with blanks at its ends, and again with one
  line feed, through the shipped scripts; a receipt that is recorded and not usable fails there.
- **Effort**: 0.5 of the 0.5 planned.

### DRIFT-030 — T006 to T017 as built: a review that ends, with the rulings taken on the way and one known limit (records, iteration 3)

- **Built** in the order T007, T006, T008, T009, T010, T011, T013, T012, T016, T014, T015, T017, each red first, in
  a scratch clone, and then brought to the branch as one pair of commits for each task and a second pair for T015.
- **Changed from the plan by the reviewer session's rulings of 2027-01-01** (spec.md, the clarified requirements): an
  unknown earlier id costs neither the finding nor the round (FR-092); both places must be unchanged (FR-093);
  dropped findings are carried like deferred ones (FR-090).
- **The maintainer's decision on the partial sign-off** before a release is in FR-088 and in the plan. They were told
  that a beta can be released while the feature is open, so that by their decision a fix nobody reviewed can reach a
  release.
- **Known limit, accepted**: a crew that says nothing about an unreviewed fix, and suggests the partial line without
  trying the ordinary one, is not stopped. The warning stands in the answer to `--record-fix`, in the refusal of the
  ordinary line and in the text of the sign-off command; no further refusal was added.
- **Found on the way**: a round's output named no finding ids, so a crew could not name the finding it had fixed
  (T013). The brief has a fixed limit of 16000 characters, and a long list of findings would have stopped the launch;
  the list is now shortened with a count (T006). A fix of an earlier iteration recorded after this iteration's last
  round would have met a refusal that asks for a round which the launch then refused on unchanged files (T017).
- **The new cases have suites and a lane of their own**: they would have taken review-loop-stops past the limit of its
  lane, so its project moved to one shared file and the cases went into three suites. With T011's suite they are in the
  new lane f207-i003-suites, side by side: 357 seconds measured, limit 720. No limit was raised.
- **The landing's full run found three faults, each named to its task before anything was changed**: `specrew review
  --record-fix` was refused at the front door as an unsupported argument (T013), the two new flags were in no table of
  what carries the human's authority (T013; they carry none), and the sign-off gate could not print its sentence where
  the orchestrator is not loaded (T012). Each is fixed in a commit of its own after the pairs.
- **For the next beta, not built**: there is no way to reopen a finding the human decided; a typed fix line on one is
  skipped as not open, and the stop text says so.
- **Found by the CI speed crew on `0712893b8`, not built here**: the plan sync without an iteration number is refused
  in a project whose iteration 001 is closed. It was sized by reading at 0.5 and waits for the maintainer.
- **Class closure**: the eleven cases of the proposal that these tasks hold are suite cases, and each refusal is
  tested from the refused state to the next step; the store's facts have one writer and one reader each.
- **Effort**: 11.75 against the 11.25 planned; T015 and T017 took 0.25 more each for what the rulings added.

### DRIFT-031 — Two CI workflows red on `47217458e`: the project was guessed from the place of its review store (fault, iteration 3)

- **What happened**: after the landing of T006 to T017, Cross-Platform Validation and Specrew CI were red on Linux, in
  `review-public-campaign-command` (8 cases) and `campaign-pause-core` (12 cases). Test was green.
- **The cause**: T008 and T014 took the project's folder as three folders above the review store, in four places. Those
  suites keep a store directly under `/tmp`; there is no third folder above it, and the path command throws on an empty
  path. In a real project the store is always at `.specrew/review/authority`, so no project met this.
- **The repair**: one function answers which project a store belongs to, and answers only when the store stands in the
  project's own place; the four places use it. The sign-off gate passes its own project folder to the listing. Test text
  `ce647577b`, red `953591240`, fix `1ae230a5f`.
- **A recorded fix that cannot be checked is an error**, `finding-fix-project-unreadable`, never "no fix recorded". By
  reading, a real project meets it only when Git itself does not answer and a fix is recorded. The sign-off stops earlier
  there, at the reviewed tree. The feature closeout refuses there today as well, and now gives the existing reason
  `fixes-unreadable`. The reviewer session agreed on 2027-01-01 that this is no new refusal.
- **Found before the push**: the fix first asked Git with a form that `git-path-reads-sweep` forbids. The line was
  changed and the guard's list was not.
- **Why it was not seen before the push**: on Windows the temporary folder is deep enough; the one suite is left out of
  local runs; and the Linux subset was chosen from memory and had neither.
- **Rule for the later pushes of this iteration**: the Linux subset is chosen from the two workflows, not from memory:
  every suite that Specrew CI or Cross-Platform Validation runs on Linux and that loads a changed file.
- **Four suites are in no workflow**: `plan-before-release`, `review-earlier-findings`, `review-next-iteration` and
  `review-recorded-fixes` run only in the lane f207-i003-suites and in the release's Windows census. Reported; whether
  a workflow names them is the maintainer's decision (taken on 2027-01-02, DRIFT-033).
- **For the next beta**: `git-path-reads-sweep` stops on Linux with "Get-ManifestEcosystem is not recognized", on
  `bbc8ffe0a` too, and no workflow runs it; the two cases of `plan-sync-target-iteration` that look for a sentence
  which PowerShell 7.4.6 cuts; `boundary-authorization-prompt-truth` should check the exit code of its init and show
  the text; two suites use a `ConvertFrom-Json` switch that PowerShell 7.4.6 does not have.
- **Class closure**: one function in place of four guesses, with cases for a store outside the project, at the top of the
  disk, and in five spellings of the project's own place.

### DRIFT-032 — T024 as it ends: the second part helps only a turn end that is stopped, and the third part is dropped (records, iteration 3)

- **Measured by the CI speed crew on 2027-01-01** on `1ae230a5f` with its kit: six small projects, 100 and 400 MB of
  conversation, one run each, not a real turn. Every part of the hook completed in every row. Against `4e7e391d6`, 13
  of 14 turn ends are within 1.4 seconds.
- **One turn end was 3.4 seconds longer**, 16.7 to 20.1, the first one of a project that is being implemented. The crew
  found no work that the landing added there, by reading; more programs were running at that moment. One run does not
  settle it.
- **The second part is correct and saves one build of the reviewed tree at a turn end that is stopped**, when a review
  has delivered, files changed, and the turn's end was not declared or the coverage decision is asked. Ordinary turn ends
  are unchanged. The rows do not reach that state and the saving was not measured, so nothing calls it a speed gain.
- **The third part, at most 0.25, is dropped** by the reviewer session's ruling: no row and no reading named one cost of
  1.5 seconds that fits in it.
- **For the next beta's hook items**: in the steady state at 100 MB about 4.7 seconds are the handover, 6.4 the
  conformance check, 3.0 the review navigator and 2 the dispatcher itself, not split further; and the handover's first
  turn end grows with the conversation, 5.4 seconds at 100 MB and 9.3 at 400.
- **Class closure**: NONE — a measurement record; the hook's own record of its times (T022) shows each part of every run.
- **Effort**: T024 0.85 against 1.0.

### DRIFT-033 — T034: a plan sync without an iteration number judged the closed iteration, and the cap of iteration 3 is 23 (fault and scope, iteration 3)

- **The fault**: with iteration 001 closed, the plan sync of 002 was refused over the files of 001, and its message told the
  agent to correct a closed record by hand. The sync-plan command gives no number. The check of the copies then read the
  iteration the session still named; every other step took the newest folder. Found by the CI speed crew on
  `0712893b8` while it walked T018's third case; it is in the released beta45 too.
- **Reach**: every step the check runs for, when the number is left out. Of Specrew's own command texts only sync-plan
  leaves it out. E201 (iteration 001) had repaired it for one case only, a stale crossing record.
- **The decision**: fixed in beta46 at 0.5, the cap from 22.5 to 23 (spec.md, Amendment 10; OVERRIDE 16 in
  `.specrew/iteration-config.yml`). The obligation to restore 20 when the iteration closes is unchanged.
- **As built**: red `37aebceb6`, fix `6e9b78b11`; for the two texts red `20ae10b58`, fix `cdbe20977`. The iteration is
  resolved once, before the plan gates: the one given, else the newest folder.
- **A visible effect**: without a number the design-analysis gate now reads the newest iteration's analysis, where it read
  that of iteration 001. With the number it already did. Its refusal names the iteration.
- **The refusal over a closed iteration**: the reviewer session asked what an agent reads when there is no folder 002 yet.
  Measured: it was sent to edit the closed iteration. Same refusal, other words now: the files stay as they are, and the
  message names the newest iteration or the command that creates the next one. The scaffold takes its number from the
  caller, so the message makes none up.
- **The record's real last boundary**: the message gave the step being synced as the last authorized one. It now gives the
  real one and says how far the copies were compared.
- **The two Linux reds of `plan-sync-target-iteration`** (DRIFT-031) were the error line that PowerShell cuts to the width
  of the console. The suite reads a message as one line now.
- **The four suites that no workflow named** (DRIFT-031) joined the sharded registry in a commit of their own, by the
  maintainer's decision, typed in the reviewer session's window on 2027-01-02 at about 02:31 UTC and relayed with the
  words "yes, add the four new test files to CI". No existing limit, job or exclusion changed. Their prices are estimates
  until a CI run has measured them. The other test files that no push workflow names stay as they are: for the next beta.
- **Class closure**: one resolution in front of every step in place of one fallback in each; the cases run the real sync
  without a number at two steps, and fail when any step works in another iteration.
- **Effort**: 0.5 of the 0.5 planned.

### DRIFT-034 — A sentence on the way this iteration opens, a second one built and taken back, and what stays for the next beta (fault and records, iteration 3)

- **How they were found**: the reviewer session asked for a run, not a reading, of the two states in which the line that
  ends a review is refused, before the release notes name them. The second came from a walk by the CI speed crew.
- **The refused ending line**: after a round with a blocking finding whose fix is recorded, in an iteration that is not
  before a release, the refusal named another round and not the ordinary sign-off, which opens. Red `355bcf725`, fix
  `4810c5882`: same refusal, and the sign-off's own function is asked whether it opens. One finding without a recorded fix
  is named, and nothing is promised.
- **The review record's block, built and taken back**: by reading, a fix recorded after the review record leaves the
  record's block out of date. A reminder in the answer to `--record-fix` was built (`f0b2bfa90`, `7a7badb0f`) and reverted
  before any push. Two faults, each found by running the real check where the first cases had called its rule alone: the
  check does not look at the record before the review boundary, so the command the reminder named printed nothing; and
  in a project that uses Specrew the check cannot read the files as they are now, because it looks for that reader in the
  project's own `scripts/internal`. There it goes on accepting the block that names the round, and refuses the one the
  reminder printed. Only in Specrew's own repository is it the other way round.
- **What remains true**: when another round runs after the record was written, the block is out of date, the sign-off does
  not say so, and the check refuses the record afterwards with the right block in its message. The same in beta45; a
  known issue in the release notes.
- **Not changed, by ruling**: the ending line stays refused at a stop the crew raised with a question, and after a round
  with a blocking finding that was deferred. Both are in the release notes.
- **For the next beta, not built, the first one high**: the governance check reads the current files the same way in every
  project. Today a record in a user's project can show a round as covering files that changed after it, which is a wrong
  statement to the human. It is no way through the gate: in a walk on a real host the sign-off itself refused there
  and asked for a round. Then: the sign-off step judges the block itself, before the human approves; the two states of
  the ending line; a typed line captured on one release and applied on the next has no case of its own;
  `design-analysis-gate` gives the product a Windows drive path on Linux and is red there, and no workflow names it.
- **Class closure**: for the ending line, the cases compare the text with what the sign-off itself answers, so the two
  cannot part. For the block, NONE — it needs the sign-off step and the check's reader, which is the next beta's work.
- **Effort**: about 0.3, taken inside T013 and T018; no task and no requirement was added.

### DRIFT-035 — T035: a typed approval lost to the reading of an earlier conversation, the cap of iteration 3 is 23.5, and a review round that did not start (fault, scope and records, iteration 3)

- **How it was found**: in a downstream project with an earlier conversation of about 130 MB, a typed "approved for
  before-implement" was not recorded: the hook's handover step was stopped at its limit of 45 seconds.
- **The cause**: before an approval is stored, the iteration its review budget belongs to is decided, with a correction
  for a step record that is out of date (E220). To know whether it is, the sender of the earlier approvals was looked
  up, five times in the test, each in the older conversation. The correction can only name the newest iteration folder.
  Where the session names that folder already, the answer cannot change, and the reading was for nothing.
- **Fix**: the newest folder is looked up first, and a session that names it by its exact name ends the question. Red
  `4fca63783` (2 of 4 cases), fix `19b42c99e` (4 of 4; five look-ups, now none). The new approval's own sender check is
  unchanged.
- **Measured** through the real hook program, one run each, an earlier conversation of 100 MB: 24.6 seconds before, 8.0
  after; at 3 MB, 10.1 and 7.7. The approval was stored in all four runs: **the row shows the time saved, not the
  loss**, which depends on the machine.
- **Not covered**: a step record that is out of date is still read in full.
- **A neighbour, measured and not changed**: in an open design workshop, the turn end checks the earlier answers again
  before it stores the question on screen. In a new conversation with three answers in the older one: 10.5 seconds at 7
  MB, 24.7 at 105 MB, 29.2 at 133 MB, of 45. The question and the next answer were stored each time. A slower machine can
  pass the limit at that size. A known limit in the release notes.
- **Scope**: the maintainer's decision of 2027-01-02, about 15:30 UTC, relayed with the words (spec.md, Amendment 11).
  T035 at 0.5 joined; the cap of this iteration is 23.5.
- **The first review round did not start**: launched on `6484ec5fc` on 2027-01-02 at 12:49 UTC; after 11,692 seconds,
  with 25 lanes passed, the preflight ended on `f207-i003-suites`. The reviewer never ran, no round was used, and the
  start is not charged. The engine's printed answer gives neither the lane's time nor its output. **The cause is
  unknown.** Two readings: the lane reached its 720 seconds, which its files' times suggest, or a case failed. Alone,
  on the same commit, in the review's layout, it is green in 330 and 312 seconds. Looked at and ruled out as far as it
  could be: the host programs on the PATH (stand-ins were called 0 times); the large temporary folder (nothing lists it,
  and making files there is not slower).
- **The lane is split in two**: `review-earlier-findings`, the longest suite, has a lane of its own. Quiet times, twice
  each: 216 and 243 seconds, 283 and 290. Each has 720 seconds, by the maintainer's word of 2027-01-02, about 16:54
  UTC: "yes, 720 seconds for each of the two groups". No other limit changed.
- **For the next beta**: an earlier approval that can be read without a full read; the reason and the time of a failed
  lane in the record and in the printed answer; passed lanes that need not run again.
- **Class closure**: for the approval, the case asserts that no earlier approval is looked up, not a time. For the two
  neighbours and the preflight, NONE — next beta's work.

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
- **human-decision**: Escalate to the project's human owner for resolution

### Notes

- This artifact was scaffolded before review starts so drift can be logged immediately when detected.
- The summary above carries the real counts from the first entry on.
