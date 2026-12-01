# Retrospective: Iteration 002

**Schema**: v1
**Date**: 2026-12-01

Written from the drift log (DRIFT-001 to DRIFT-064), the review record, the stored round results, the CI runs named in
the drift log, the hand-back note and the commit history, not from memory. The iteration ran from 2026-11-16
(before-implement approved at 17:31 local, `fa5694435`) to 2026-12-01 (review sign-off approved at 19:24 local,
`cf883ac0a`). Each item says whether it is **measured** (with its source) or the crew's **judgment**.

Measured over `fa5694435..cf883ac0a`: 619 commits; 16 task rows at 21.0 points against a 20-point baseline, plus a
2.0-point review buffer stated in the plan's text; 6 review rounds delivered and 2 launches failed in preflight; 64
drift entries. Product scripts changed by 2,855 lines added and 292 removed (39 files); tests by 11,079 added and 197
removed (76 files). Both counts include main's changes merged in by T030 (`git diff --shortstat`).

## Estimation Accuracy

Per-task time was not tracked; the plan's Actual column is empty except for T029. The stand-in is the rework and scope
the drift log records, with the ruling for each.

| Task | Estimated | Actual | Delta |
| ---- | --------- | ------ | ----- |
| T017 (the invoker waits for both reads after exit) | 0.5 | done first, as the maintainer asked (DRIFT-016, DRIFT-019) | on estimate (judgment) |
| T015 (site 13 and the per-suite time limit) | 1.5 | plus about 0.5 for two defects CI found after the push (DRIFT-025) | about +0.5 (measured) |
| T016 (HookRenderDedupe without the wall clock) | 1.0 | I4b's cause shown, I3a unconfirmed and filed (DRIFT-020) | on estimate (judgment) |
| T018 (the second top-up fixture) | 0.5 | with its mutation check (DRIFT-021) | on estimate (judgment) |
| T019 (the tracked link removed) | 0.25 | done (DRIFT-021) | on estimate (judgment) |
| T020 (the exact cited turn across every window) | 1.5 | plus rounds 1 and 3's lookup findings (DRIFT-052, DRIFT-053) | over, inside the campaign's rework (measured) |
| T021 (a lost review-stop answer is reported) | 1.0 | done on Claude (DRIFT-029); round 6 found a later branch it does not reach (DRIFT-061) | the gap deferred (measured) |
| T022 (the sign-off gate covers a records-only difference) | 4.5 | narrowed by the maintainer (DRIFT-013); the packet's coverage statement deferred (DRIFT-032); rounds 1, 3 and 4 findings on it | over, inside the campaign's rework (measured) |
| T023 (phase lines) | 0.75 | 206 had fixed the governance-check half (DRIFT-011) | on estimate (judgment) |
| T025 (the hook cost) | 5.0 | plus about 0.5 for the navigator reorder (DRIFT-041, DRIFT-044); one process deferred | about +0.5 (measured) |
| T026 (the t008 lane and the slow suites, measured) | 0.5 | about 0.25 for the widening and 0.25 as run (DRIFT-023, DRIFT-026) | about +0.5 (measured) |
| T030 (main merged in before the campaign) | 1.5 | plus about 0.5 for the Linux rework of FR-046's reader (DRIFT-048) | about +0.5 (measured) |
| T031 (the feature-aware sync reader) | 1.0 | added by the maintainer and built inside T030 (DRIFT-044) | on estimate (judgment) |
| T027 (the live `stop the review here`) | 0.25 | not done; moved to the follow-up feature by the maintainer | deferred (measured) |
| T028 (the capture walk on Copilot and Codex) | 1.0 | walked on both hosts (DRIFT-062) | on estimate (judgment) |
| T029 (the spec amendment) | 0.25 | 0.25 | on estimate (measured) |

**Average variance** (measured where the log records points): before the campaign the 2.0-point buffer was spent and
overrun by about 0.7 (the Phase 8 sweep's fixes, T015, T026, T025, T030). The campaign's rework then took about 8.0
more (rounds 1 to 4, with the stop-line loader), then fix 5, not sized on record (the plan's Rework row). The overrun
stands at about 8.7 points plus fix 5, on 21.0 planned: over 40%.

## Phase Variance

| Phase | Estimated | Actual | Delta | Notes |
| ----- | --------- | ------ | ----- | ----- |
| Planning | one day | plan, tasks and before-implement all approved on 2026-11-16 | on estimate | Measured: the verdict history. |
| Implementation | 21.0 points | 2026-11-16 to 2026-11-22 | about +0.7 on the buffer | Measured: DRIFT-018 to DRIFT-051. |
| Iteration review | 4 rounds (the feature plan's budget) | 6 rounds and 2 failed launches, 2026-11-23 to 2026-11-30 | +2 rounds, by the maintainer's `approved for allowance reset` (2026-11-23 22:56) | Measured: review.md. |
| Review end | one approval | the pin advance, the walk on two hosts, the partial line, two syncs and the sign-off, 2026-11-30 to 2026-12-01 | about a day and a half | Measured: DRIFT-062 to DRIFT-064. |

## Drift Summary

- **Total drift events**: 64 (DRIFT-001 to DRIFT-064). Measured. The drift log's own summary line said 4 until this
  retro's commit corrected it: iteration 001's action 6 (keep it current) did not hold.
- **Review outcomes**: 6 rounds delivered (1 to 4, the verification round 5, and round 6), plus 2 launches failed in
  preflight that used no round.
- **Entries that carry a maintainer ruling, decision or input**: 20 name the maintainer in their titles
  (measured); others carry decisions in their body, each with its quote and time.
- **Crew errors and incidents**: a round launched before the lanes ran in the review layout (DRIFT-052); a diagnosis
  run whose lane filter matched nothing and printed "all lanes: exit 0" (DRIFT-061); temp folders blamed on another crew
  without evidence (DRIFT-061); the maintainer told that a line typed before the sync "won't be recorded", which was
  recorded (DRIFT-063); the Visual Studio Installer replacing Git under a sweep, both starts stopped (DRIFT-034); new
  suites added with no lane (DRIFT-035). Real home hook files: 0 changed in every round, sweep and sync.
- **Specification drift**: 1 (T029, US4 to US7, FR-012, FR-013 and FR-044 moved to the follow-up feature).

## The Review

### Six rounds

Measured, from the review record and DRIFT-052 to DRIFT-061. Reviewer Codex on the whole tree at each round's head,
launched from the pin (`da78b600`, then `f0578d86d`), each round started by the maintainer's own typed approval.

| Round | Findings | What the rework closed |
| --- | --- | --- |
| 1 | 2 major | the cited-turn lookup taking a pending reservation for the exact turn; a case-sensitive path falling through the gate (DRIFT-052) |
| 2 | 1 major | the same class closed by kind and by named place (DRIFT-052) |
| 3 | 2 major, 1 minor | the cited-turn lookup closed by signal; the POSIX file URL; finding 2 decided by the maintainer as a scope change, fixed in the parts that work, the remainder deferred to bug bash 2 (DRIFT-053 to DRIFT-055) |
| 4 | 2 major, 1 minor | all fixed test first; the typed stop-line landing found dead on the real path and fixed by the maintainer's words (DRIFT-056) |
| 5, verification | 1 minor | round 4's majors resolved; the minor moved to the follow-up feature (DRIFT-057) |
| 6, last | 1 major, 1 minor | none fixed: the major deferred to the show-stopper fix feature, the minor to the follow-up feature (DRIFT-061) |

Between rounds 5 and 6, fix 5 made a capture's outcome come from the record after a Codex hook said "Verdict captured"
with nothing recorded (DRIFT-059, DRIFT-060); round 6 reviewed it.

**Judgment**: every finding was real, the counts fell (2, 1, 3, 3, 1, 2), and round 6's major is an unreached branch of
T021's own fix: the sibling-path lesson of iteration 001 (its lesson 3) did not hold for T021.

### The defer and the partial path

Measured (DRIFT-061, DRIFT-064). At round 6's budget stop the maintainer typed a defer for the major. The landing said
"the review of these files has ended clean ... nothing is open". The sign-off gate's release routes never read a defer,
so the sign-off sync refused and the sign-off took the partial path: the first sync wrote the request, the
maintainer's `approved for partial review signoff - <reason>` bound to it, the second sync opened the crossing, and the
sign-off took a second approval. The reviewer session recommended the defer without knowing it would leave the
sign-off on the partial path (its own account). A scratch sync found it before the real one, so nothing was spent.

- **The sign-off's listing leaves out the deferred major**: the gate's decision and `review-signoff-listing.json` name
  only round 6's minor as a follow-up; the major the partial line named is carried by the Gap Ledger and the defer
  entry only (measured: DRIFT-064).

**Judgment**: the stop's own lines say a defer closes the finding; a human cannot tell from them that the sign-off will
still need the partial line. Iteration 001's requirement (the ordinary review end takes one approval) holds only when
no finding is deferred.

### The early lines of 2026-12-01

Measured (DRIFT-063). At 10:54 local the maintainer typed `approved for review-signoff` with no crossing open: refused
and told. At about 10:56 they typed the partial line before the records commit and before the first sync, after the
crew had said it would not be recorded. It bound to iteration 001's 16-day-old request, replaced 001's authorization
file in place, and no notice said so. The reviewer session had seen the stale request at 10:52 and read it as harmless
(its own account). A throwaway copy showed iteration 002's sign-off could not be falsified by it; the real first sync
wrote a fresh request, and the maintainer's line typed after it was recorded there (DRIFT-064).

- **Iteration 001's original override now survives only in git history and an ignored file**: both sign-off syncs
  rewrote the tracked `latest.json`, so the authorization replaced on 2026-12-01 is in that file's history at
  `cf883ac0a` and earlier, and in the untracked `signoff-gate/history/20261115T153131Z-6a01c95f.json` on this machine
  (measured: DRIFT-064).
**Judgment**: two misses, one cause: both of us described what the hook would do without reading the pending state it
reads.

### The preflight nobody could read

Measured (DRIFT-052, DRIFT-061). Two launches failed in preflight (3,002 s and 4,759 s) and said only a lane's name.
Round 6's diagnosis took four attempts: the first run's lane filter took two lanes as one string, matched nothing and
printed "all lanes: exit 0"; the second and third were cut by session restarts; the fourth showed both lanes pass alone.
The original cause cannot be read from the record. The filter now prints its selection and throws unless every lane
matched.

**Judgment**: about a working day lost to a failure the engine had diagnosed and did not show (the hand-back's entry U,
three sightings), and a run that reported success over nothing.

### The capture walk (T028)

Measured (DRIFT-062). On Copilot and on Codex the maintainer typed every line in a scratch copy at `f4a218411`: the
quoted and pasted phrases were refused and reported, the verdict after `/compact` was recorded once, and the repeated
phrase recorded nothing. The real project was untouched. Four findings, none a capture defect: G1 (a host-injected turn
judged as a reply, its stale refusal delivered after the approval, Copilot), G2 (the capture turn told to start the retro
against the approval's own "no retro work", both hosts), G3 (a packet built from iteration 001, Copilot), G4 (one Stop
block with two instructions that cannot both be followed, Codex).

## What Went Well

- **Every finding was real, and every fix landed behind a test committed red first** (measured: DRIFT-052 to DRIFT-060;
  review.md).
- **The pin held**: the live hooks ran reviewed code only, and each advance followed a full sweep and the maintainer's
  typed `advance the pin` (measured: DRIFT-059, DRIFT-062).
- **Scratch copies found every end-of-review problem before the real tree moved**: the defer gap (DRIFT-061), the
  coverage block over a mirror write (the hand-back), the stale-request reach (DRIFT-063).
- **The capture held on both non-Claude hosts** (measured: DRIFT-062), and the partial line typed after the first sync
  was recorded against the right request (DRIFT-064).
- **The full sweep of `f4a218411`**: 339 of 339 suites and all eleven lanes, no rerun (measured: DRIFT-062).
- **CI followed to its end after each push**, all three workflows, under the standing rule (judgment, from the CI runs
  the drift log names).
- **Home hook files: 0 changed** across every round, sweep, pin advance, walk and sync (measured).

## What Didn't Go Well

- **The review took two more rounds than planned and about 8 points of rework** (measured: the plan's Rework row).
- **Two preflights failed with nothing readable**, and the diagnosis cost four attempts (above).
- **Round 6's major is the sibling path iteration 001's lesson 3 named** (measured: DRIFT-061).
- **The sign-off took the partial path** because a defer is not an answer to the gate (above).
- **The crew told the maintainer something false about the hook** (DRIFT-063).
- **The drift log's summary line went stale again** (measured: 4 against 64).
- **Records rewritten by hooks**: a session start rewrote state.md and tasks-progress.yml and blocked a round and a
  sweep until restored by hand (the hand-back); the sign-off's own mirror write made the coverage block fire at the
  post-approval turn ("2 source file(s) changed since", measured at that Stop).
- **T027 was not done**: no stop was open at the first round, and the maintainer moved it to the follow-up feature.

## Lessons Learned

1. **Read the pending state before saying what a hook will do.** Judgment, from DRIFT-063. Owner: crew, now: any claim
   to the maintainer about whether a typed line will be recorded cites the pending files it was read from.
2. **Trace a stop answer to the sign-off before recommending it.** Judgment, from the defer. Owner: crew and the
   reviewer session, now: a recommended stop answer is dry-run through the sign-off sync on a scratch copy first, as
   iteration 001's lesson 1 asks for boundaries.
3. **A runner that can select nothing must say so.** Measured, from the empty filter. Owner: crew, now: every runner
   prints its selection and fails on zero matches (done for the lane filter, DRIFT-061).
4. **The sibling-path lesson did not stick.** Measured: round 6's major. Owner: crew, now: a fix that adds a report on
   one branch lists every branch that reaches the same writer in its commit and covers each; and the reviewer brief
   (below).
5. **A record a hook writes is not a change the human made.** Judgment, from the resume writes and the coverage block.
   Owner: the next bug bash, through the hand-back entries.
6. **A habit that did not hold becomes a check.** Measured: the summary line. Owner: crew, now: the summary line is
   updated in the same commit as each drift entry, and checked before each records push.

## Iteration 001's Actions, Checked

| Action | Held? | Evidence |
| --- | --- | --- |
| 1. A dry run of the boundary's own sync on a scratch copy | yes | the sign-off sync on the walk copy found the defer gap (DRIFT-061); the stale-request test (DRIFT-063) |
| 2. One owner for the phase checks; the review end takes one approval | partly | T022, T023 and 206's T034 removed the deadlocks met here; the end still took two approvals because of the defer (DRIFT-061) |
| 3. A fix to one reader or reporter covers its siblings | no | round 6's major (DRIFT-061) |
| 4. Every lane green in the review layout before a round | no, then yes | round 1's first launch without it (DRIFT-052); a condition of every round word after |
| 5. The t008 lane and slow suites measured before any limit changes | yes | T026 (DRIFT-023 to DRIFT-026), then the maintainer's limit (DRIFT-027) |
| 6. The drift log's summary line kept current | no | 4 against 64 until this commit |

## Reviewer-Instruction Triage

- **PROMOTE**: for a fix that adds a report or fallback to one branch, the brief names every branch that reaches the same
  writer as in scope. Round 6 found its major this way, one round later than it could have.
- **PROMOTE**: the brief asks the reviewer to check each stop line's stated consequence against what the sign-off gate
  reads.
- **DEFER**: a reviewer check of the preflight's diagnosis on the live path, to the next bug bash (entry U).
- **DROP**: nothing.

## Signals for the Next Iteration

- **No next iteration in 203**: iteration 002 is the last; the retro, the closeouts and the merge to main follow on the
  maintainer's word.
- **The show-stopper fix feature after 203** (the maintainer's decision of 2026-11-24, relayed): round 6's major; the
  hand-back's T (the command-line length), and the entries the reviewer session recommends for it (A, the bare-marker
  early phrase); the set is the maintainer's at that feature's scope approval.
- **The follow-up feature**: T027, round 6's and round 5's minors, T024, the packet's coverage statement and the
  plan's moved-out items (review.md Gap Ledger; `f203-i002-gap-ledger-deferrals`).
- **Bug bash 2**: round 3's host-tool-folder remainder, and the hand-back note's new section for the next bug bash.
- **The hook launcher** was not redeployed (DRIFT-041); the redeploy stays the maintainer's decision.

## Improvement Actions

1. Owner: crew | Phase: now | Type: process | Expected effect: no statement about what a hook will record without the
   pending state it reads (lesson 1).
2. Owner: crew and the reviewer session | Phase: now | Type: process | Expected effect: a recommended stop answer is
   dry-run through the sign-off sync on a scratch copy first (lesson 2).
3. Owner: crew | Phase: now | Type: tooling | Expected effect: runners print their selection and fail on zero matches
   (lesson 3).
4. Owner: crew | Phase: now | Type: process | Expected effect: a fix to one branch lists and covers every branch reaching
   the same writer (lesson 4).
5. Owner: crew | Phase: now | Type: records | Expected effect: the drift summary line updated with each entry and checked
   before each records push (lesson 6).
6. Owner: maintainer | Phase: the show-stopper feature's scope approval | Type: design | Expected effect: a defer at a
   budget stop either releases the sign-off or says it will not (the hand-back's defer gap).

## Calibration Suggestion

- **Capacity**: 21.0 points planned against 20, and about 8.7 points of rework plus fix 5 (measured: the plan's Rework
  row). Keep the 20-point baseline.
- **Price the campaign's rework**: rounds 1 to 4 took about 1.0, 1.25, 4.0 and 1.7 points (measured: DRIFT-052 to
  DRIFT-056; round 3's includes the maintainer's scope change). For authority code, plan about 2 points of rework per
  round in the budget, not a flat buffer (judgment).
- **Price the review end**: it took about a day and a half (measured: DRIFT-062 to DRIFT-064). Until a defer releases the
  sign-off, plan a partial sign-off whenever a gating finding may be deferred (judgment).

## Notes

- Counts of commits and lines are from `git rev-list` and `git diff --shortstat` over `fa5694435..cf883ac0a`. Product
  lines are `scripts/` and `extensions/` without Markdown; they include main's merged changes.
- Round findings and counts are from the stored results and the review record, not from summaries.
- The coverage-decision block fired at the Stop of the post-approval turn (2026-12-01, "2 source file(s) changed
  since"); the maintainer's answer to it, if any, is recorded where it lands.
