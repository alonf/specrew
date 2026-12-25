# Retrospective: Iteration 001

**Schema**: v1
**Date**: 2026-12-25

Written from the commit history, the drift log, the review record and the CI run history, not from memory. The
iteration ran from 2026-12-06 (before-implement approved, `c06728c14`) to 2026-12-25 (review sign-off approved, on
`d3503f07e`). Over that span it had:

- 658 commits after before-implement, up to `1d7ad043c`: 262 test commits, 235 fix commits, 138 records commits;
- 12 tasks, 19 SP planned, 21.0 SP actual by the task table;
- 17 review rounds, 15 of which stored a review, with 31 findings: 29 fixed and 2 deferred to beta45;
- 95 drift entries, DRIFT-095 written with this retro;
- entries E47 to E217 filed while it ran, against E01 to E46 in the spec;
- two betas published from this branch on the way, beta42 and beta43.

Times are local (UTC+2) unless marked Z.

## Estimation Accuracy

The task table's actuals were recorded as each task closed.

| Task | Estimated | Actual | Delta |
| ---- | --------- | ------ | ----- |
| T001 (sealed-iteration test on its own fixture) | 2.0 | 2.0 | on estimate |
| T002 (lane commands keep their failure text) | 1.0 | 1.0 | on estimate; round 1 finding 2 as rework |
| T003 (governance command finds the active iteration; the lane) | 2.0 | 2.0 | on estimate |
| T004 (reading task progress writes nothing) | 2.0 | 2.0 | on estimate; round 1 findings 1 and 3 as rework |
| T005 (no invented phase; `plan` accepted) | 2.0 | 2.5 | over by 0.5; round 2 finding 1 as rework |
| T006 (the hook-command bound, measured) | 1.0 | 1.5 | over by 0.5 |
| T007 (released settings replayed; the health check) | 2.0 | 2.5 | over by 0.5: the update's hook step failed open (DRIFT-016) |
| T008 (release notes for Windows on Claude Code) | 0.5 | 0.5 | on estimate |
| T009 (the peer-session rule in the host setting) | 0.5 | 0.5 | on estimate |
| T010 (the lint step in batches) | 2.0 | 2.0 | on estimate as a task; rounds 3 to 7 as rework |
| T011 (the lint step's own repairs) | 2.0 | 2.0 | on estimate as a task; rounds 2 and 3 as rework |
| T012 (preflight-only repairs nothing) | 2.0 | 2.0 | on estimate |

**Average variance**: the twelve tasks came in at 21.0 SP against 19 planned, plus E35's spent point, under the cap the
maintainer raised to 22 (DRIFT-034). The tasks are not where the iteration went.

- The tasks were done by 7 Dec (round 2 read all twelve). The iteration ended on 25 Dec.
- The plan priced review rework at about 2 points a round, outside the cap, for a budget of 3 rounds. There were 17
  rounds and seven allowance resets.
- Rework was not tracked in points. By commits, the twelve tasks and their rework took about 80 of the 658; the rest is
  entries filed while the iteration ran (E47 to E217) and fixed here by the maintainer's and the reviewer session's
  rulings, most of them in the code that records what a human typed.

## Phase Variance

| Phase | Estimated | Actual | Notes |
| ----- | --------- | ------ | ----- |
| Discovery/Spikes | 1.0 | 1.5 | T006 |
| Implementation | 18.0 | 19.5 | T001 to T005, T007 to T012 |
| Review | 3 rounds | 17 rounds | Rounds 11 and 12 collected no review; round 9's could not be stored |
| Rework | about 2 points a round, outside the cap | not tracked in points | 235 fix commits, each behind a test commit |

## The Review Campaign

- **17 rounds on Codex**, the code written on Claude. The review record's tables give each round's head, findings and
  commits.
- **31 findings stored**: 29 fixed, each behind a test that failed first, and read by a later round. Two were deferred to
  beta45 by the maintainer's typed lines on 25 Dec (DRIFT-093, DRIFT-094).
- **Four rounds bought no review.** Round 8's first launch failed in its own checks (DRIFT-065). Round 9 finished and
  could not be stored (E192). Round 11's answer was refused as schema-invalid (E214). Round 12 was lost to a machine
  sleep (E215). Each was an engine defect, and each was fixed red first.
- **Rounds 14 to 17 turned on one finding.** `finding-9b4c3d28f313a987` (a stored review-stop line must be what the
  human typed) was fixed four times and came back three times in a narrower form: a rewritten finding id, a clause
  hidden in whitespace, letter case, and last a character that displays as nothing.
- **A round costs about two hours**, of which the reviewer is six or seven minutes. The rest is the preflight's 17
  lanes (6,029 s in round 17).
- **The sign-off was a partial one** (DRIFT-095): the sign-off gate does not count typed deferrals as an answer to a
  round's findings.

## Drift Summary

95 entries. By kind, read from their titles:

- 13 implementation records, one for each task and E54;
- about 30 rework entries for review findings and the sweeps they led to;
- about 35 entries for defects filed while the iteration ran, with their fixes;
- about 15 records of rulings, releases, CI sightings and measurements;
- two crew errors: a push that was red on a guard not run first (DRIFT-017), and a launch before the allowance reset
  was applied (DRIFT-093).

## CI

- Every push was followed by run id on Specrew CI, Test and Cross-Platform Validation. No push went on top of a red.
- Reds that were real: the T007 push (DRIFT-017) and `d49caac0b` (DRIFT-033, T010's regression and a macOS flake).
- The verification plan's suite lane for this feature outgrew its limit and was split in three (DRIFT-064).
- The lane `f203-i001-t008-suites` took 1,152 s of its 1,500 s in round 17, up from 758 s a round earlier (DRIFT-093).

## Engine Traps Met

- A captured allowance reset does not open the budget until the review command applies it (DRIFT-093).
- The reviewed-state digest covers the records, so the review command run after a record edit starts a round.
- With no stop waiting, a typed deferral line records nothing; the crew has to raise a deferral stop first.
- The sign-off gate over a records-only change does not read typed deferrals (E216, DRIFT-095).
- The preflight-only sync does not reach the sign-off gate, so it reports success before a refusal (E216).
- Once an iteration is at review sign-off, a Gap Ledger entry wrapped over several lines is read as several entries
  (E217, DRIFT-095).
- `.specrew/review/signoff-gate/latest.json` is tracked under a path the ignore rules ignore, so it shows as changed
  after every sign-off sync and cannot be added by name (the review-evidence ignore chore, already approved).

## What Went Well

- **Every fix was test-first, with the red count in the test commit**: 262 test commits and 235 fix commits, one bug
  to a fix.
- **The home hook files were hashed before and after every round, sweep and sync.** One change was seen and reported
  late (DRIFT-040); none came from this iteration's last sixteen days.
- **Findings were fixed as classes after round 3.** The git path readers (rounds 4 to 7) closed in four rounds and did
  not come back.
- **Defects the rounds could not see were found by probes.** DRIFT-092 was found by the crew reading the recognizers,
  and both round 17 findings were measured at beta43 and at two heads before anything was decided.
- **The release text was kept to what holds.** Each round that narrowed a claim narrowed the changelog and the notes in
  the same push, and the two deferred findings are in the known issues with what to do.
- **Two betas shipped from the branch while it ran**, each after a full sweep.

## What Didn't Go Well

- **The iteration had no working boundary.** It was planned as 12 tasks and 19 points and ran 19 days and 658 commits.
  Entries filed while it ran were fixed in it, each by a ruling, and the cap of 22 measured only the tasks.
- **One finding took four rounds and is still open.** Each fix for `finding-9b4c3d28f313a987` closed the form the round
  named, and the next round named the next one. The comparison was never moved to one place that compares exactly what
  was typed. That is the lesson feature 206's retro recorded for text rules, repeated here in authority code.
- **Four rounds bought no review**, at about two hours each, before the engine defects behind them were fixed.
- **The crew's route check for the deferral stopped one gate short.** The landing and the ended-clean state were proven
  in scratch checkouts, and the sign-off gate was not run over a result with deferred findings. It refused, and cost
  the maintainer one more typed line (DRIFT-095).
- **The crew launched round 17 before applying the reset** (DRIFT-093). Nothing was spent; three minutes were.
- **The typed-line route was hard for the human.** On 25 Dec the deferral lines were first typed in another session's
  window, then one finding's id was typed twice and the other's not at all. The engine was right each time and the
  person still had to send five messages for two decisions and a sign-off.

## Lessons Learned

1. **A check that binds a stored line to the typed turn compares in one place, exactly.**
   - Owner: the beta45 feature, with proposals 211 and 222.
   - Design the one comparison first (ordinal, the id pattern tightened, invisible characters refused at capture),
     then move every caller to it. Fixing the form a round names is what rounds 14 to 17 did.
2. **A route is proven to its last gate before the human is asked to walk it.**
   - Owner: crew, now.
   - A probe of a route that ends in a boundary runs that boundary's sync in the scratch checkout too.
3. **Apply a captured allowance reset, check it is stamped spent, then launch.**
   - Owner: crew, now (DRIFT-093).
4. **An entry filed during an iteration goes to a later one unless it blocks the release.**
   - Owner: the maintainer and the reviewer session, at the next feature's plan.
   - This iteration took in E47 to E217 one ruling at a time. Each ruling was sound; together they removed the
     iteration's end.
5. **A typed decision should not need a long id typed exactly, in one particular window.**
   - Owner: a proposal; the reviewer session places it (proposal 211's class, or its own).
   - The observation is the maintainer's, relayed on 25 Dec (DRIFT-093, item 4 of its list).
6. **The cost of a round is the preflight.**
   - Owner: the CI work item, and the beta45 feature for the split of `tests/unit/review-stop-answers.Tests.ps1`.
   - At about 100 minutes of lanes for a six-minute review, a lost round is a lost evening.

## Reviewer-Instruction Triage

- **PROMOTE**: when a finding returns still open, the brief asks for the class and every other form of it, with one
  place to fix, before the next round. Source: rounds 14 to 17. To proposal 140 (the reviewer instruction surface).
- **PROMOTE**: the brief names the release text's claims as review targets. Rounds 15 to 17 checked them and narrowed
  three. To proposal 140.
- **DEFER**: telling the campaign reviewer to check workshop decisions and the implementation rules. It needs the
  reviewer to be pointed at them first (DRIFT-091, item 1 of its beta45 list); proposals 140, 145 and 163.
- **KEEP**: a scope file per round that lists each fix by file, function and commit.

## Signals for the Next Iteration

- **Whether there is an iteration 002 of this feature is open.** The feature plan has five iterations and this is the
  first. The requirements the plan moved to iteration 002 (FR-008, FR-023, FR-025, FR-046, FR-047, FR-051, FR-052) and
  the entries the drift log files "for iteration 2" are not done. Where they go is the maintainer's decision and is
  asked at the feature-closeout packet; nothing here records one.
- **For beta45, by the maintainer's deferrals**: `finding-9b4c3d28f313a987` and `finding-09a99961e075ea9e`
  (DRIFT-093, DRIFT-094).
- **For beta45, filed**: E216 and E217 (DRIFT-095); the split of the stop-answer test file and the lane's growth
  (DRIFT-093); the campaign reviewer's missing pointers (DRIFT-091); E205.
- **Before any tag**: the CI crew's dry run of the release sweep on the final head.

## Improvement Actions

| # | Action | Owner | When | Expected effect | Kind |
| - | ------ | ----- | ---- | --------------- | ---- |
| 1 | One exact comparison for a stored line and its typed turn, then both deferred findings | the beta45 feature, proposals 211 and 222 | its plan | the class closes in one round | implementation |
| 2 | The sign-off gate counts typed deferrals of every finding as the human's answer; the preflight-only sync reaches that gate (E216) | the beta45 feature | its plan | no partial sign-off after deferrals | implementation |
| 3 | A Gap Ledger entry may wrap (E217) | the beta45 feature | its plan | the review record passes at sign-off as written | implementation |
| 4 | A route probe ends at the route's last gate | crew | now | no refusal the human pays for | practice |
| 5 | Reset applied and checked before launch | crew | now | no refused launch | practice |
| 6 | The two reviewer-brief promotions above | proposal 140 | at its triage | a returning finding is fixed as a class | reviewer instruction |
| 7 | The typed-line route's usability | a proposal, placed by the reviewer session | at triage | a decision costs one short message | proposal |
| 8 | Split `tests/unit/review-stop-answers.Tests.ps1`; watch `f203-i001-t008-suites` | the beta45 feature and the CI work item | its plan | a round's preflight keeps its margin | implementation |

## Calibration Suggestion

Keep the SP estimates for tasks: twelve tasks landed at 21.0 against 19. Two changes:

- **Do not price review rework per round for authority code.** The plan's 2 points a round assumed 3 rounds. Price the
  class instead: a change to how a typed line is recorded or compared gets its design first and a budget of rounds
  stated in the plan, and a finding that returns twice goes back to design, not to another fix.
- **Price the review sign-off crossing at about 0.5 SP** while E216 is open: the record, one refused sync, a partial
  sign-off and the verdict.

## Notes

- Counts were measured at `1d7ad043c`.
- The iteration's records name commits, runs and stored records for each claim; this retro adds none of its own.
