# Retrospective: Iteration 002

**Schema**: v1
**Date**: 2026-12-30

Written from the commit history, the drift log, the review record and the CI run history, not from memory. The
iteration ran from 2026-12-27 (before-implement approved at 00:08:54, bound to `66fd2ac70`) to 2026-12-30 (review
sign-off approved at 00:05:10, bound to `46714aa45`). Over that span it had:

- 140 commits after before-implement, up to `220bec62a`: 52 test commits, 38 fix commits, 35 docs commits, 8 records
  commits and 7 others;
- 27 tasks, 20.0 points planned at the plan, 25.5 at the end, 24.95 actual by the task table;
- 2 review rounds of a budget of 4, with 5 findings: 3 major and 2 minor;
- 52 drift entries;
- 29 pushes, with 2 red CI runs that needed a fix and 2 that the journal allowance reran green.

Times are local (UTC+2) unless marked Z.

## Estimation Accuracy

The task table's actuals were recorded as each task closed.

| Task | Estimated | Actual | Delta |
| ---- | --------- | ------ | ----- |
| T001 (a typed item deferral is recorded east of UTC) | 0.5 | 0.5 | 0 |
| T002 (a review starts when the step record names another iteration) | 2 | 2 | 0 |
| T003 (the hardening deferral and the closeout agree on what is open) | 1.5 | 1.75 | +0.25 |
| T004 (closed iterations are left out of every governance scope) | 1.5 | 2 | +0.5 |
| T005 (the review-ending line works with a major finding) | 1 | 1.1 | +0.1 |
| T006 (the sign-off reads the typed deferrals) | 1.5 | 1.75 | +0.25 |
| T008 (one decision satisfies several Gap Ledger lines) | 0.5 | 0.6 | +0.1 |
| T010 (the retro scaffold writes no draft beside an accepted file) | 1 | 1 | 0 |
| T011 (the override-block choice records nothing for a campaign review) | 1 | 1 | 0 |
| T012 (the automated walk, layer 1, on every push) | 2 | 2 | 0 |
| T013 (a walk case for each refusal fixed here) | 1.5 | 0.25 | -1.25 |
| T014 (the real-host case files, this crew's part) | 2 | 2 | 0 |
| T015 (the walk on a stored project of an older beta) | 1.5 | 1.5 | 0 |
| T016 (the release text) | 0.5 | 0.5 | 0 |
| T017 (the UTC rule on the authority and hook path) | 1.5 | 1 | -0.5 |
| T019 (the proof of the UTC rule, east and west) | 1 | 1 | 0 |
| T020 (the closeout guidance, a text change) | 0.25 | 0.25 | 0 |
| T021 (the validator stops demanding a line no writer writes) | 0.5 | 0.5 | 0 |
| T022 (`specrew init` without the GitHub tool) | 0.5 | 0.5 | 0 |
| T023 (the specify refusal's line on a second feature) | 0.5 | 0.5 | 0 |
| T024 (the scaffolded drift log names no person) | 0.25 | 0.25 | 0 |
| T025 (the upgrade walk's case file) | 0.25 | 0.25 | 0 |
| T026 (a review round starts when the approval's conversation file is gone) | 0.5 | 0.5 | 0 |
| T027 (the review stop says what applies a typed line) | 0.25 | 0.25 | 0 |
| T028 (the sign-off applies the stored stop lines itself) | 1 | 1 | 0 |
| T029 (a Gap Ledger line accepts the deferral of its finding) | 0.5 | 0.5 | 0 |
| T030 (a requirement deferral is accepted when its tasks are done) | 0.5 | 0.5 | 0 |

**Average variance**: +/- 0.11

The 27 tasks came in at 24.95 points against 25.5. Two estimates were far off, both downwards: T013, because most of
its cases had already been written with the fixes they belong to, and T017, where one stored time of the many read
was not UTC. The task estimates are not where this iteration's lesson is. Its size is.

- The plan held 16 tasks at 20.0 of 20. Eleven tasks, T020 to T030, joined while it ran, each by the maintainer's
  decision, and the cap went from 20 to 25.5 in eight steps. Four of the eleven joined after review round 1.
- **The iteration was a little too large.** The maintainer approved the overrun on 27 Dec and asked for this note and
  for the next planning to take it into account (DRIFT-016).
- Each joined task was small, 0.25 to 1.0. Together they were a quarter of the iteration, and none of them had been
  through the plan's analysis.

## Phase Variance

| Phase | Estimated | Actual | Delta | Notes |
| ----- | --------- | ------ | ----- | ----- |
| Planning | not estimated | not tracked | none | Plan, tasks and before-implement were approved within two hours on 26 and 27 Dec. |
| Discovery/Spikes | 0 | 0 | 0 | None planned. The walk spike's findings arrived with DRIFT-001. |
| Implementation | 25.5 | 24.95 | -0.55 | 27 tasks; 118 commits before round 1. |
| Review | 4 rounds | 2 rounds | -2 rounds | No allowance reset. Iteration 001 had 17 rounds. |
| Rework | about 2 points a round, outside the cap | not tracked in points | none | 17 commits between the two rounds' heads: 6 test, 7 fix, 4 docs. They hold round 1's three fixes and T027 to T030. |

## Drift Summary

- Total drift events: 52
- Resolved via spec update: 0
- Resolved via revert: 0
- Deferred: 0
- Escalated to human decision: 0

The scaffold's counts read a field the entries of this log do not carry. By reading the 52 entries:

- 23 are implementation records of a task.
- 15 record a decision or an answer of the maintainer, a ruling of the reviewer session, or a stage of the work
  such as the plan and the two review rounds.
- 8 record something found: by CI, by a walk, or relayed from a downstream project.
- 6 record an error or a stop of the crew's own (DRIFT-007, DRIFT-009, DRIFT-010, DRIFT-013, DRIFT-015, DRIFT-024).

## What the Review Left Behind

The scaffold wrote here that the review left nothing behind. It reads the sign-off listing, and the listing is empty
because round 2 listed no finding of its own. That is not what the review left:

- **One major finding, deferred by the maintainer to the release after beta45** (`finding-c29032ccadd66368`): a
  refused boundary sync can undo an edit that something else saved in the moment the sync wrote its own lines. It is
  in the known open issues of the beta45 release notes. A fix with its test is written and kept on a scratch branch.
- **Two minor findings, as follow-ups for the maintainer**: the sign-off's preflight-only run writes authority
  journal lines when a partial-coverage line exists (`finding-3694896f490a6f61`, about 0.25 points), and a
  conversation file that cannot be opened is read as one that is gone (`finding-1d7e2fa15cfd81e3`, about 0.5
  points). The reviewer session recommends the release after beta45 for both.
- **Two real-host cases end red at beta45**, the ninth and the tenth, one commit short by their own design
  (DRIFT-052).

## What Went Well

- Review verdict recorded as **accepted** before retrospective started.
- **The review ended in two rounds.** Iteration 001 took 17. Round 1 found three major findings, each fixed behind a
  failing test. Round 2 found nothing new and left one of the three open in a narrower form. No allowance reset was
  asked.
- **Failing test first held.** 52 test commits stand before 38 fix commits; one fault per fix commit was the rule.
- **The automated walk exists and runs on every push** (T012, T013). Its first layer met six faults in the product
  when it was built (DRIFT-018).
- **The walk on a stored project of the published beta44** (T015) and the real-host cases written with the CI speed
  crew (T014, T025) met what a user of the older beta meets, before the release.
- **The UTC rule is proven on both sides of UTC**, on Windows and Linux (T017, T019). The fault that refused a typed
  line east of UTC is gone, and a new zone-less time parse now fails a suite.
- **Rehearsals on copies met the sign-off's refusal before the governed project did.** On 29 Dec the first rehearsal
  showed that the ordinary sign-off would not open after the deferral. The maintainer could choose the way with the
  facts in front of them, and the real sign-off took exactly the steps the rehearsal had shown.
- **The home hook files did not change** at any reading: 19 files, hashed before and after every risky step.

## What Didn't Go Well

- **The iteration grew by a quarter while it ran.** See Estimation Accuracy. Four tasks joined after the first
  review round, so round 2 reviewed code that round 1 had not seen.
- **The sign-off met three pairs of rules that cannot both be satisfied**, all on the night of 29 to 30 Dec, all
  recorded in DRIFT-052:
  - A last round that lists no finding never opens the ordinary sign-off, also after the one open finding is
    deferred. It cost the maintainer the partial sign-off line, one more typed line than planned.
  - The retrospective scaffold takes only the bare verdict word, and `specrew start` calls the bare word stale state
    before the sign-off is recorded. The crew's fix for the first turned Specrew CI red through the second
    (`015d97553`).
  - The derived block in the review record must be there for the check in the project and must not be there for the
    check in a clean checkout. The sign-off's records commit could not be pushed as it was.
- **Two of those three the crew could have known.** The block's fault was ruled on for feature 205 (B5F-049), and
  the crew added the block all the same. And the crew had reported the deferral route as walked to its last gate
  when its stand-in reviewer could not produce the shape that refuses.
- **The crew's rehearsals checked the copy and not a clean clone.** A clean clone is what CI sees. The fourth
  rehearsal was the first to check one after every commit on the route.
- **A CI suite reads this repository's own governance files**, so a records commit of the feature in flight turned
  CI red with no product change.
- **Crew errors on the way**: the task ids restarted at T001 against the task list (DRIFT-009); the full sweep ran
  once on an uncommitted tree and started the real host programs (DRIFT-024); and two reports on 27 Dec said where a
  suite runs without the registry having been read.
- **CI was red four times.** Twice in the journal concurrency case, rerun green under the allowance (DRIFT-006,
  DRIFT-021); once for tracked paths that were too long (DRIFT-038); once for the verdict line. Two of the pushes
  that followed needed the maintainer's word to go on top of a red push.
- **The typed-line protocol was heavy for the maintainer again.** Ending this review took the deferral line, the
  partial sign-off line and the approval. The deferral was given twice: first as a sentence before a stop was open,
  which records nothing, and then in the line's own form at the stop.

## Improvement Actions

1. Owner: Implementer | Phase: next planning | Type: process | Expected effect: the next iteration is planned at 16
   of 20 points, so that small items the maintainer adds while it runs fit under the cap; an item that arrives after
   the first review round goes to the following iteration unless the maintainer says it blocks the release.
2. Owner: Implementer | Phase: next iteration, before its first review round | Type: process | Expected effect: no
   route is reported as walked until a copy has walked it to its last gate with a last round shaped like the real
   one, and a clean clone of every commit on the route has passed the governance check and the stale-state check.
3. Owner: Maintainer, on the reviewer session's proposal "a review that ends" | Phase: the release after beta45 |
   Type: product | Expected effect: a review ends without the partial sign-off line in the usual case. The proposal
   is sized by reading at about 20 points in two iterations: the gate rule for a round that lists nothing, the
   reviewer told which findings the human closed, fixes that need no further round when no release follows, and
   several decisions in one typed message.
4. Owner: Implementer | Phase: the release after beta45 | Type: implementation | Expected effect: the list from this
   iteration is fixed or placed: the two rules about the verdict line; the derived block's check (B5F-049); the CI
   suite that reads this repository's own state; the pinned engine's missing switch; the refusal text that is
   stricter than the gate; the journal concurrency flake; the deferred finding's fix; the two minor findings.
5. Owner: Implementer | Phase: before the next iteration's first review round | Type: process | Expected effect:
   the `f203-i001-t008-suites` lane is split, as owed before that round.

Reviewer-instruction candidates, triaged:

- **Promote**: a push of records after a sign-off is checked on a clean clone, not only in the project. It is the
  crew's standing practice from 30 Dec on.
- **Defer**, to the proposal in action 3: the reviewer is told which findings the human closed and does not report
  them again under a new id.
- **Drop**: none.

## Calibration Suggestion

- Suggested capacity adjustment: 25.5 -> 20
- Rationale: 25.5 was this iteration's cap by the maintainer's decisions, not a new baseline; the configuration goes
  back to 20 at the closeout. The task estimates held (24.95 of 25.5). What did not hold was the plan's size, so the
  next plan should fill 16 of the 20 and leave the rest for what arrives.

## Notes

- This artifact was scaffolded from plan.md, state.md, drift-log.md, and review.md for Squad's built-in Retrospective ceremony.
- The review record carries no derived independent-review block, on purpose; until the iteration is closed, the
  governance check in this project fails on that one item and a clean checkout passes (DRIFT-052).
- Not done in this iteration and owed before any tag: the upgrade walk for the record on the final head, and the
  changelog's date.
