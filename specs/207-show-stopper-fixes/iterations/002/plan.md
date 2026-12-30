# Iteration Plan: 002

**Schema**: v1
**Spec**: [../../spec.md](../../spec.md)
**Status**: complete
**Capacity**: 25.5/25.5 story_points
**Started**: 2026-12-26
**Completed**: 2026-12-30

## Scope Summary

Beta45 as a short release: the blockers 0.40.0-beta44 met on its first night on real projects, and an automated
end-to-end walk as the release test (spec.md, Amendment 3, with the maintainer's words and the four decisions of
2026-12-26), and the maintainer's UTC rule of the same day on the path that decides whether a human's line counts.
No new gate, form or typed line is added in this iteration. Where a defect has two fixes, the one that removes or
loosens a rule is taken.

Every fix task follows the two-commit rule: a commit with the failing test and its red count, then the fix. Every
fix's test starts from the refused state, does what the refusal says, and must then pass. Five of the defects are
read or relayed and not yet reproduced (Notes); each task's first commit is its reproduction.

The entries are recorded in `drift-log.md` (DRIFT-001) and, for E216 and E217, in iteration 001's DRIFT-095.

| Requirement | Summary | Stories |
| ----------- | ------- | ------- |
| FR-059 | A typed deferral of a task, requirement or hardening concern is recorded by the end of its turn in every time zone; stored times are compared as instants | US5 |
| FR-060 | A review of an iteration whose before-implement approval is on record starts when the step record names another iteration, or its refusal names the cause and one step that works; the budget lands on that iteration's campaign; a refused sync changes no file | US3 |
| FR-061 | The typed hardening deferral and the iteration closeout use one definition of an open hardening concern; after a recorded deferral the governance check asks for no second copy of the approval and no hand-edited verdict | US5 |
| FR-062 | A governance check does not fail on a closed iteration's records, whatever its scope | US3 |
| FR-063 | The line a review stop offers for ending the review works when the round found a major finding | US5 |
| FR-064 | When every open finding of the last round is deferred by typed lines, the sign-off is offered with no further line; the preflight-only run reaches the sign-off gate | US5 |
| FR-066 | A deferral decision that names several requirements satisfies each of them | US3 |
| FR-068 | The retro scaffold writes no draft beside an accepted artifact; a pending draft is not counted as changed source | US3 |
| FR-022 | The iteration seal is an execution record, not changed source | US3 |
| FR-069 | The review command's override-block choice no longer records the human's acceptance of a campaign review's findings; a removal | US5 |
| FR-070 | Every time Specrew stores, reads back, parses or compares is UTC; in this iteration the authority and hook path, and the proof by tests east and west of UTC | US5 |
| FR-048 | Acceptance by an automated walk in two layers, with a stored older-beta project, on the release candidate as packed; in beta45 the real-host layer is Claude Code on Windows with a scripted model, on the CI speed crew's driver | US3 |
| FR-071 | The closeout guidance does not tell the agent to write a state the closeout gate refuses | US3 |
| FR-072 | The governance check does not fail an iteration for a state.md line that no Specrew writer writes; a mislabelled line still fails | US3 |

## Tasks

| Task | Title | Requirement | Story | Effort | Owner | Owner File Globs | Status | Agent | Actual | Verdict |
| ---- | ----- | ----------- | ----- | ------ | ----- | ---------------- | ------ | ----- | ------ | ------- |
| T001 | The item-deferral landing reads the capture's time as an instant; a test drives the capture and the landing in real hook order (the prompt hook, then the message, then the turn end) for Claude Code and Codex record shapes, in a child process with the zone forced east of UTC (E221) | FR-059 | US5 | 0.5 | Implementer | scripts/internal/bootstrap/HumanAuthorityStore.ps1, tests/unit/**, tests/support/** | done | Claude | 0.5 | |
| T002 | The review launch's no-approval refusal names the real cause when the step record names another iteration, and the review command runs the stale-record repair itself before its budget check; the budget snapshot records the grant on the approved iteration's campaign; a refused sync leaves plan.md unchanged (E220) | FR-060 | US3 | 2.0 | Implementer | scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1, scripts/internal/sync-boundary-state.ps1, scripts/specrew-review.ps1, extensions/specrew-speckit/scripts/shared-governance.ps1, .specify/extensions/specrew-speckit/**, tests/** | done | Claude | 2.0 | |
| T003 | The hardening deferral decides "open" from the closeout's own evaluation, so the line the closeout refusal offers works; after it is recorded, the governance check asks for no gate-level reference when every deferred row names a decision with the human's approval, and accepts the gate's header verdict as computed or as the stale `ready` (D-8, D-10) | FR-061 | US5 | 1.5 | Implementer | extensions/specrew-speckit/scripts/shared-governance.ps1, extensions/specrew-speckit/scripts/validate-governance.ps1, .specify/extensions/specrew-speckit/**, tests/** | done | Claude | 1.75 | |
| T004 | Closed iterations are filtered from scoped validator runs as they are from full runs; one named explicitly is reported as history (D-5, three instances) | FR-062 | US3 | 1.5 | Implementer | extensions/specrew-speckit/scripts/validate-governance.ps1, .specify/extensions/specrew-speckit/**, tests/** | done | Claude | 2.0 | |
| T005 | The stop-here landing no longer compares against a count the stop record does not carry; a round with one major ends on the offered line (E219) | FR-063 | US5 | 1.0 | Implementer | scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1, scripts/internal/continuous-co-review/review-authority-core.ps1, tests/continuous-co-review/**, tests/unit/** | done | Claude | 1.1 | |
| T006 | The sign-off gate's records-only rule reads the typed deferrals in the campaign's finding ledger; the preflight-only sync reaches that gate (E216) | FR-064 | US5 | 1.5 | Implementer | scripts/internal/continuous-co-review/review-signoff-evidence-gate.ps1, scripts/internal/sync-boundary-state.ps1, tests/** | done | Claude | 1.75 | |
| T008 | A decision naming several requirements satisfies the Gap Ledger line of each (D-1) | FR-066 | US3 | 0.5 | Implementer | extensions/specrew-speckit/scripts/validate-governance.ps1, .specify/extensions/specrew-speckit/**, tests/** | done | Claude | 0.6 | |
| T010 | The retro scaffold writes no draft where the accepted artifact exists; pending drafts and the iteration seal are not counted as changed source (D-6, E16) | FR-068, FR-022 | US3 | 1.0 | Implementer | extensions/specrew-speckit/scripts/scaffold-retro-artifact.ps1, extensions/specrew-speckit/scripts/scaffold-reviewer-artifacts.ps1, extensions/specrew-speckit/scripts/validate-governance.ps1, .specify/extensions/specrew-speckit/**, tests/** | done | Claude | 1.0 | |
| T011 | The campaign branch of the review command's override-block choice no longer records a human disposition; the degraded-run branch is unchanged; the menu entry and the three guides say what the choice now does (E218) | FR-069 | US5 | 1.0 | Implementer | scripts/specrew-review.ps1, scripts/internal/continuous-co-review/continuous-co-review-navigator.ps1, docs/user-guide.md, docs/api-reference.md, docs/troubleshooting.md, tests/continuous-co-review/**, tests/unit/** | done | Claude | 1.0 | |
| T012 | Walk, layer 1: a test driver that runs the product's hook program in each host's real order with records in that host's shape, in CI on every push, with one variant in a zone east of UTC; named in a lane | FR-048 | US3 | 2.0 | Implementer | tests/support/**, tests/integration/**, .specrew/verification-plan*.json | done | Claude | 2.0 | |
| T013 | Walk, layer 1 cases: for each refusal fixed by T001 to T011, start from the refused state, do what the message says, and reach the next step | FR-048 | US3 | 1.5 | Implementer | tests/integration/** | done | Claude | 0.25 | |
| T014 | Walk, layer 2, this crew's part: the human's lines and the expectations for this iteration's fixes, written as case files in the format the CI speed crew defines for its real-host driver; and the run on the release candidate as packed, before the tag, with its transcript and timings kept. Claude Code on Windows with a scripted model. Expectations read stored records and exit states only | FR-048 | US3 | 2.0 | Implementer | tests/real-host/** | done | Claude | 2.0 | |
| T015 | Walk, older-beta variant: a stored snapshot of a project in an older beta's state (the stale step record, closed iterations on an unmerged branch, an installed module older than the project, an old open iteration with a changed project-wide file) walked by layer 1 | FR-048 | US3 | 1.5 | Implementer | tests/fixtures/**, tests/integration/** | done | Claude | 1.5 | |
| T016 | Release text: what beta45 fixes for a user stopped on beta44, the known issues it closes and the ones that stay open | FR-048 | US3 | 0.5 | Implementer | CHANGELOG.md, docs/release-notes-*.md | done | Claude | 0.5 | |
| T017 | The UTC rule on the authority and hook path: every place there that parses or compares a stored time is read, reproduced where its behaviour changes, and fixed through that load domain's existing time reader; the places and their classes are listed in the drift log | FR-070 | US5 | 1.5 | Implementer | scripts/internal/bootstrap/HumanAuthorityStore.ps1, scripts/internal/bootstrap/HandoverStore.ps1, scripts/internal/specrew-hook-dispatcher.ps1, extensions/specrew-speckit/scripts/workshop-authority-store.ps1, extensions/specrew-speckit/scripts/turn-end-store.ps1, extensions/specrew-speckit/scripts/specrew-conformance-provider.ps1, extensions/specrew-speckit/scripts/specrew-hook-dispatcher.ps1, .specify/extensions/specrew-speckit/**, tests/** | done | Claude | 1.0 | |
| T019 | The proof of the UTC rule: the time-handling tests and layer 1 of the walk run east and west of UTC on Windows and Linux; a test in the repository's own suite fails on a new zone-less parse outside the readers, with a short list of the reviewed safe places | FR-070 | US5 | 1.0 | Implementer | tests/**, .specrew/verification-plan*.json, .github/workflows/** (only on the maintainer's word, Notes) | done | Claude | 1.0 | |
| T020 | The closeout guidance no longer tells the agent to set the state file to complete before the closeout sync, which the closeout gate refuses; a text change only, found first and reproduced in the task's first commit (the scratch walk's finding 4) | FR-071 | US3 | 0.25 | Implementer | extensions/specrew-speckit/**, .specify/extensions/specrew-speckit/**, tests/** | done | Claude | 0.25 | |
| T021 | The validator no longer fails an executing iteration for a missing phase line or iteration status line in state.md, which no writer writes; a mislabelled line and a missing scaffold field still fail; the one older case that asserts the removed rule is changed (iteration 002's DRIFT-013; joined on 2026-12-27 by the maintainer's decision) | FR-072 | US3 | 0.5 | Implementer | extensions/specrew-speckit/**, .specify/extensions/specrew-speckit/**, tests/**, .specrew/verification-plan.json | done | Claude | 0.5 | |
| T022 | `specrew init` no longer stops when the GitHub command-line tool (gh) is not installed: the decision moves into a function beside the dependency check, a missing gh is printed as optional and not under the required heading, a missing or outdated required tool still stops init; a suite calls the function without running init (iteration 002's DRIFT-033; joined on 2026-12-27 by the maintainer's decision) | FR-073 | US3 | 0.5 | Implementer | scripts/specrew-init.ps1, scripts/init/preflight.ps1, tests/**, .specrew/verification-plan.json | done | Claude | 0.5 | |
| T023 | On a second feature the line the specify refusal offers works when the spec is already written: the features a workshop question may belong to are built by one function in the conformance provider, which also offers the feature the project's feature record names; a suite calls the function and the resolve, and the walk on the stored older project takes the spec-first order (iteration 002's DRIFT-036; joined on 2026-12-27 by the maintainer's decision) | FR-074 | US3 | 0.5 | Implementer | extensions/specrew-speckit/**, .specify/extensions/specrew-speckit/**, tests/**, .specrew/verification-plan.json | done | Claude | 0.5 | |
| T024 | The drift log that Specrew scaffolds for an iteration names no person: its line about a decision for a human names the project's human owner by role; one assertion that a scaffolded log names no person (iteration 002's DRIFT-038; joined on 2026-12-28 by the maintainer's decision) | FR-075 | US3 | 0.25 | Implementer | extensions/specrew-speckit/**, .specify/extensions/specrew-speckit/**, tests/**, .specrew/verification-plan.json | done | Claude | 0.25 | |
| T025 | Walk, layer 2, the upgrade walk's case file: the published 0.40.0-beta44 takes a project to its feature closeout, the candidate's update command runs on it, and a second feature goes through all nine stages under the candidate; written in the CI speed crew's case format for its driver, and run once on the release candidate with T014's run (joined on 2026-12-28 by the maintainer's decision) | FR-048 | US3 | 0.25 | Implementer | tests/real-host/** | done | Claude | 0.25 | |
| T026 | A review round still starts when the conversation file of the before-implement approval is gone: the launch accepts the approval its budget comes from when the approval's turn has its ledger row and the file that row names is not at its path, journaled as unverified; a file that is there without the message stays refused; function cases and one walk of the stored project with the file moved before the first round (joined on 2026-12-28 by the maintainer's decision) | FR-076 | US3 | 0.5 | Implementer | scripts/internal/**, extensions/specrew-speckit/**, .specify/**, tests/**, .specrew/verification-plan.json | done | Claude | 0.5 | |
| T027 | The review stop says what applies a typed line: the agent's note says that the human's typed lines are applied by the next review command or by the sign-off sync, whichever runs first, and that the review command starts a round only if one is due; the stop's sentence for a stored line says it is applied at the next review launch or at the sign-off, whichever comes first (joined on 2026-12-28 by the maintainer's decision) | FR-077 | US3 | 0.25 | Implementer | scripts/internal/**, tests/** | done | Claude | 0.25 | |
| T028 | The review sign-off sync applies the human's stored typed stop lines itself, by the landing the review command uses, before the sign-off gate decides; a question the crew asked about the findings counts as answered, for the sign-off, once typed lines have left no blocking or major finding open; the preflight-only run writes nothing and names the lines the sync will apply (joined on 2026-12-28 by the maintainer's decision) | FR-078 | US3 | 1.0 | Implementer | scripts/internal/**, tests/**, .specrew/verification-plan.json | done | Claude | 1.0 | |
| T029 | A Gap Ledger line that names a requirement and a finding accepts the human's typed deferral of either: the governance check passes the line when the finding's own deferral, typed at the review stop, is in the decision log, and with neither it names the requirement line and says that the finding's deferral also answers; a line that names one of the two keeps its rule and its message (joined on 2026-12-28 by the maintainer's decision) | FR-079 | US3 | 0.5 | Implementer | extensions/specrew-speckit/scripts/validate-governance.ps1, .specify/extensions/specrew-speckit/**, tests/**, .specrew/verification-plan.json | done | Claude | 0.5 | |
| T030 | The typed requirement deferral is accepted when every task that traces the requirement is done: the decision says that the tasks were done and that a gap is deferred; with the tasks done only in an earlier iteration the decision is for the active iteration, whose review found the gap; a done task and an addressed hardening concern are still refused (joined on 2026-12-28 by the maintainer's decision) | FR-080 | US3 | 0.5 | Implementer | extensions/specrew-speckit/scripts/shared-governance.ps1, .specify/extensions/specrew-speckit/**, scripts/internal/bootstrap/HumanAuthorityStore.ps1, tests/** | done | Claude | 0.5 | |

**Totals.** The fixes T001 to T006, T008, T010, T011, T020, T021, T022, T023, T024 and T026 to T030: 15.25. The walk and the release
text T012 to T016 and T025: 7.75. The UTC rule T017 and T019: 2.5. Together 25.5 of 25.5. The numbers T007, T009 and T018 are not in
this iteration (below).

**The size of this iteration is the maintainer's decision.** The reviewer session asked in its question dialog and
read the answer at 14:20 local on 2026-12-26 (relayed with the words; a downstream project's name is left out in
both, marked in brackets):

- The question: "The 207 plan for beta45 is pushed (CI running) at 20 of 20 points. Two things want room: your UTC rule (I
  split it: the 20 time-reads that decide whether your typed line counts now, the other 75 later) and the
  gate-header stop you just hit in [a downstream project] (0.5 point, it belongs with the hardening-deferral fix).
  How large may iteration 002 be?"
- The option chosen: "21 points (Recommended)" - "The UTC split as I ruled it, plus the gate-header fix. Nothing more moves out;
  the multi-requirement deferral fix that hit [a downstream project] stays in. 20.5 of 21. Four small items with
  easy workarounds wait for the release after."
- The two options not chosen were "Stay at 20" and "24 points, everything".

**Moved to the release after beta45, confirmed by that answer.** The UTC rule arrived after the plan was drafted at
19.5 and adds 3.5 in full; the gate-header stop (D-10, in T003) adds 0.5. Four small items with an easy way through
today, none of them a hard stop, and the second part of the UTC sweep come after this iteration:

- T007 (E217, FR-065, 0.5): a wrapped Gap Ledger entry read as several. The way through: write the entry on one line.
- T009 (D-4 with E09, FR-067 and FR-018, 0.5): the retro scaffold's error on a Phase Baseline table with another
  column name. It is met only on a plan whose column was renamed.
- The backslash-link half of T008 (D-2 with E11, FR-021, 0.5). The way through: spell the link with a backslash.
- The sign-off listing half of T006 (E33, FR-032, 0.5): a display item.
- T018 (FR-070, second part, 1.0): the same sweep outside the authority and hook path, about 75 places in the
  review engine, the task launcher, the dashboard and the doctor, and the date stamps the scaffolds write.

The multi-requirement deferral fix (T008, D-1) stays in, by the same answer.

**Two changes of the evening of 2026-12-26, shown with this plan for the maintainer's verdict.**

- **Who builds the real-host driver.** The CI speed crew sized the driver it had tried in a spike at about 9 points
  for its smallest slice that is still a release test, against the 2.0 this plan gave T014. The reviewer session
  put it to the maintainer, who typed in the reviewer session's window at 21:45 local: "yes, CI speed crew builds
  the driver" (relayed with the words). As relayed, it settles:
  - The driver is the CI speed crew's own work item in its own worktree, outside this branch and outside this
    iteration's capacity. Its first slice is Claude Code on Windows with a scripted model in place of the real one.
  - Not in beta45: Codex, Linux, a CI job for the real-host layer, and a real model.
  - T014 is this crew's part only (the task table). T015 keeps the stored snapshot walked by layer 1; a real-host
    run of that snapshot is the driver's next slice, not this iteration's.
  - The two crews agree the case-file format directly; everything else between them goes through the reviewer
    session.
- **One stop of the scratch walk joins, at 0.25.** The CI speed crew's scripted walk of beta44 on Claude Code met
  nine things (drift log, DRIFT-008). Three were stops with a way through. The reviewer session ruled that one
  joins, T020, a text change, and that the plan shows it here for the maintainer to approve or strike with the plan
  verdict. The other two go to the release after, beside T009.
- **One stop the iteration's own work met joins, at 0.5, and the cap is 21.25.** After T001, governance on this
  iteration's folder failed on two `state.md` lines that no writer writes (drift log, DRIFT-013). The maintainer's
  words, typed in the crew's window at about 00:40 local on 2026-12-27:
  "The owner approves fixing DRIFT-013 now as recommended by the red review session, at 0.5 points, raising the
  iteration cap to 21.25. Verify the product fix, then push the approved 207 work to its intended branch. Stop
  afterward; no later tasks, merge, release, or deployment."
  It is T021 (FR-072), done next after T001.
- **One stop the real-host walk met at the first command joins, at 0.5, and the cap is 21.75.** `specrew init`
  ends with exit 4 for a person who does not have the GitHub command-line tool installed (drift log, DRIFT-033).
  The reviewer session put it to the maintainer in its own window at 21:44 local on 2026-12-27 ("1. Init without
  `gh` into beta45 (half a point, outside the plan). I recommend yes."), together with a second question ("2. Two
  short test suites added to the push job, the long one to the CI speed work item. I recommend yes."). The
  maintainer's words, typed there at 21:50:43 local and relayed with that time:
  "1. without gh you mean with no remote repo? I agree"
  "2. yes"
  The first answer carries a question, which the reviewer session answered at 21:51 (the program is not
  installed); no objection had come when it relayed the words (spec.md, the ninth decision). It is T022
  (FR-073), test first. The second answer adds no task: two suites that only a lane named get rows in the CI
  registry, as a follow-up of T019 (drift log, DRIFT-034).
- **One stop the walk on a stored older project met at the specify step joins, at 0.5, and the cap is 22.25.** On
  a second feature the one line the specify refusal offers did nothing when the spec was already written (drift
  log, DRIFT-036). The reviewer session put it to the maintainer in its own window at 23:04 local on 2026-12-27
  ("Decision for you: add this fix to beta45 at half a point (plan becomes 22.25)? Yes (I recommend): it loosens
  a rule and adds none ... No: it goes to the release after, and beta45 ships with the dead end known.") and
  again at about 23:32. The maintainer's words, typed there at 23:34:47 local and relayed with that time:
  "207: add it"
  A first form of the line, 29 seconds earlier, had a typing slip; the reviewer session relayed both (spec.md,
  the tenth decision). It is T023 (FR-074), test first. It covers that one fix only.
- **The upgrade walk is required before the release.** The reviewer session asked the maintainer whether the
  walk of the real upgrade path must pass before beta45 is released ("Decision for you: should the upgrade walk
  be required before beta45 is released? ..."). The maintainer's word, typed in the reviewer session's window
  at 00:47:57 local on 2026-12-28 and relayed with that time:
  "Yes"
  It is one more required run in T014 and its result in T016's release text (spec.md, the eleventh decision;
  DRIFT-040). It adds no product requirement. What it adds to T014's size is not decided; this plan's numbers
  are unchanged until it is.
- **Two small items join, at 0.25 each, and the cap is 22.75.** The reviewer session put four items to the
  maintainer in its own window at 03:14 local on 2026-12-28 (the question is quoted in spec.md, the twelfth
  decision). The maintainer's word, typed there at 03:16:49 local and relayed with that time:
  "yes"
  It is T024 (FR-075: the scaffolded drift log names no person), test first, and T025 (the upgrade walk's case
  file, under FR-048), its own row so that T014 keeps the 2.0 it was sized at. The ledger of typed turns in the
  ignore list is placed after beta45. The records that depend on the conversation file are not decided.
- **The word to start the review.** The maintainer's words, typed in the crew's window at 03:16:37 local on
  2026-12-28 (2026-12-28T01:16:37Z):
  "When the remaining iteration 002 tasks are done and CI is green, you may start the review of iteration 002
  without waiting for me. Run the first round, fix its blocking and major findings that concern this iteration's
  own changes, and run the second round. Then stop at the review stop and wait for me. No allowance reset, no
  sign-off, no merge, tag, release or deployment. The push conditions stay as they are."
  The crew's reading: it replaces "stopping at the review boundary" of the word of 2026-12-27 for the first two
  rounds only. It is not a typed approval line; if a launch needs a line the maintainer has not typed, the crew
  stops there. Findings that do not concern this iteration's own changes are recorded, not fixed.
- **One part of the conversation-file fix joins, at 0.5, and the cap is 23.25.** The reviewer session put three
  choices to the maintainer in its own window on 2026-12-28 (the question is quoted in spec.md, the thirteenth
  decision), with one condition: the lighter fix is built only if it takes a stuck project to its closeout. The
  maintainer's word, typed there at 03:50:28 local and relayed with that time:
  "1"
  The lighter fix had two parts. The review part meets the condition (drift log, DRIFT-043) and is T026 (FR-076),
  test first. The workshop part does not meet what the maintainer was told (three readers, 0.75 to 1.0 instead
  of 0.5) and is not built; the reviewer session takes it back to the maintainer. This reading of the decision
  is the reviewer session's, relayed at 04:15 local on 2026-12-28.
- **Two items join after the first review round, at 0.25 and 1.0, and the cap is 24.5.** A downstream project
  on 0.40.0-beta44 met a review stop the crew raised by asking, the human typed a deferral for each finding, no
  review command ran, and the sign-off was refused because only a review launch applied typed lines. The
  reviewer session put two questions to the maintainer in its own window on 2026-12-28 (quoted in spec.md, the
  fourteenth decision). The maintainer's word, typed there at 16:14:49 local and relayed with that time:
  "1. yes" and, on its next line, "2. in beta45"
  The text fix is T027 (FR-077) and the behaviour fix is T028 (FR-078), each test first, both before the second
  review round and named in its scope file as changes outside the first round's findings (drift log,
  DRIFT-050).
- **Two more join the same evening, at 0.5 each, and the cap is 25.5.** A downstream project on 0.40.0-beta44
  could not close its retro: the governance check asked for the human's requirement deferral of a gap the
  review had found, and the capture refused that line because the requirement's tasks were done. The reviewer
  session put the question to the maintainer in its own window (quoted in spec.md, the fifteenth decision). The
  maintainer's word, the first line of a message typed there at 17:03:36 local on 2026-12-28 and relayed with
  that time: "yes for adding to beta45"
  The check's side is T029 (FR-079) and the capture's side is T030 (FR-080), test first, both before the second
  review round and named in its scope file as changes outside the first round's findings (drift log,
  DRIFT-051). The reviewer session had told the maintainer it expected about half a point; its ruling sized the
  two at 1.0 together, and it told the maintainer so.
- **The word to continue, and the size.** The maintainer's words, typed in the crew's window at 02:20 local on
  2026-12-27 (spec.md, the eighth decision):
  "The owner says yes: continue the remaining iteration 002 tasks in planned order, starting with fast-walk then
  blockers. Resume under the previously agreed conditions for local work and pushes, stopping at the review
  boundary; no merge, tag, release or deployment. The owner approves the small size overrun: iteration size can
  differ from plan. Note in the retrospective that it was a little too large and take this into account in the next
  planning. Resolve and rerun the release-checklist test against the approved size and intended policy/fixture; do
  not assume or suppress its failure. Report actual results."
  The crew's reading: the remaining tasks run in this plan's order (T012; T017; T002 to T011 with their walk cases;
  T019; T015; T020; T014; T016) under the push conditions of 2026-12-26, up to the review boundary, where the crew
  stops. The size of 21.25 against the default of 20 is accepted, and a small difference between planned and actual
  size needs no further decision; no task joins by it. The retrospective owes the note that the iteration was a
  little too large, for the next planning (drift log, DRIFT-016).

**Order and dependencies.**

- T001 first: one changed product line and one new test file, with no dependency on any other task. It is not
  released on its own (the maintainer's fourth decision of 2026-12-26: one release, with the walk).
- T012 second, so that every later fix has its walk case; T013's case is written beside each fix.
- T003 after T001 (its test uses the same landing path). T017 after T001 and T012 (the same store, and its
  reproductions use the layer 1 driver). T006 and T011 after T005 (the typed stop line must work before the sign-off
  reads deferrals and before the command's write is removed). T008 and T010 after T004 (the same file).
- T019 after T012 and T017. T014's cases are written beside the fixes; its run on the release candidate needs the
  CI speed crew's driver to exist (Notes, with the fallback). T020 and T016 last.
- T021 directly after T001, by the maintainer's decision of 2026-12-27 (Notes): it unblocks this iteration's own
  governance check.
- T022 beside T015, whose runs are long, by the maintainer's decision of 2026-12-27 (Notes); it shares no file
  with another open task.
- T023 directly after T015, by the maintainer's decision of 2026-12-27 (Notes): its failing case is the walk on
  the stored project T015 adds.
- T024 before T020 (both are text changes), and T025 with T014, by the maintainer's decision of 2026-12-28
  (Notes).
- T026 after T024 and before T020, by the reviewer session's order of 04:15 local on 2026-12-28.
- T028 and then T027, after the first review round's fixes and before the second round, by the reviewer
  session's order of 16:14 local on 2026-12-28: T027's sentences describe the behaviour T028 builds.
- T029 and T030 after T028 and T027, with one test file for both, by the reviewer session's order of 17:04
  local on 2026-12-28.

## Effort Model

| Setting | Value | Notes |
| ------- | ----- | ----- |
| Effort Unit | story_points | Unit used in task effort, capacity, and retro variance. |
| Capacity per Iteration | 25.5 | The cap in .specrew/iteration-config.yml, raised from 20 for this iteration, in eight steps (Notes). |
| Iteration Bounding | scope | Scope fixed by the plan verdict. |
| Time Limit (hours) | n/a | Only applies when iteration bounding is `time`. |
| Overcommit Threshold | 1.0 | 25.5 planned against this iteration's 25.5 (Notes). |
| Defer Strategy | manual | Any deferral is the maintainer's decision. |
| Calibration Enabled | true | Iteration 001: 19 planned, 21.0 actual on tasks, and 17 review rounds against 3 planned. |

## Concurrency Rationale

- **Roster:** Spec Steward, Planner, Implementer, Reviewer (codex, then copilot), Retro Facilitator. The CI speed
  crew builds the real-host driver as its own work item, outside this plan.
- **Conflict risk:** medium. T004, T008 and T010 change the validator; T002 and T006 change the boundary sync; T005,
  T006 and T011 change how a review ends; T001, T003 and T017 change the authority stores.
- **Recommendation:** serial, in the order above: T001; T012; T017; T002 to T011 with T013's and T014's cases beside
  each; T019; T015; T020; T014's run when the driver and the candidate exist; T016.

## Phase Baseline

| Phase | Estimated Effort | Notes |
| ----- | ---------------- | ----- |
| Planning | done | Amendment 3 to the spec; no workshop lens is reopened and no design analysis is written (Notes) |
| Discovery/Spikes | outside this plan | The walk spike is the CI speed crew's, done on 2026-12-26 |
| Implementation | 25.5 | T001 to T006, T008, T010 to T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 |
| Review | budget | 4 rounds, codex then copilot (feature plan, Review budget) |
| Rework | outside the cap | About 2 points per round, as feature 203's retro measured |

## Traceability Summary

- **Requirement scope:** FR-059 to FR-064, FR-066, FR-068 to FR-072 (Amendment 3; FR-070 for the authority and hook
  path and its proof; FR-071 joined on the evening of 2026-12-26, FR-072 on 2026-12-27), FR-022, FR-048 (reworded).
- **User stories represented:** US3, US5.
- **Retired by Amendment 3:** FR-031.
- **In only if the walk meets them, each by the maintainer's decision at that time:** FR-016, FR-019, FR-020,
  FR-054, FR-055, FR-056, and entry E134 (the reviewer cannot start Codex from the command file npm wrote).
- **Moved after this iteration, confirmed by the maintainer's answer read at 14:20 local on 2026-12-26:** FR-065,
  FR-067, FR-018, FR-021, FR-032, and FR-070 outside the authority and hook path.
- **After this iteration:** every other requirement of the earlier iterations 2 to 5, entry E109 (a warning at
  every boundary) among them; the two major findings of round 17 (DRIFT-002); E136, E132, E137 and E135
  (DRIFT-003); D-3, D-7, D-9 and D-11 (D-9 moves in if the walk's project lints its own Markdown, by the same
  rule); and the scratch walk's findings other than its fourth (DRIFT-008), two of them beside T009.
- Every task traces to a requirement and a story; every requirement in scope has at least one task.

## Notes

- **The condition that goes with the review budget**: after the plan verdict nothing joins this iteration except a
  stop the walk itself meets, each by the maintainer's decision. Iteration 001's 17 rounds mostly followed entries
  taken in while it ran.
- **Capacity**: 21 for this iteration, by the maintainer's answer above, 21.25 by their decision of
  2026-12-27 at about 00:40 local, 21.75 with T022 by their decision of 21:50 local the same day, 22.25
  with T023 by their decision of 23:34 local, 22.75 with T024 and T025 by their decision of 03:16 local on
  2026-12-28, 23.25 with T026 by their decision of 03:50 local on 2026-12-28, 24.5 with T027 and T028 by
  their decision of 16:14 local on 2026-12-28, and 25.5 with T029 and T030 by their decision of 17:03 local on
  2026-12-28; 25.5 planned. The project
  default in `.specrew/iteration-config.yml` is set to 25.5 with dated
  override notes that name the eight decisions and the obligation to restore 20 when this iteration closes. The
  validator refuses 20.5 planned under a default of 20
  ("plan.md is over capacity") and refuses a plan capacity that differs from the configured value ("does not match
  iteration-config"), so the decision could not be recorded in the plan alone, as iteration 001's raise was.
- **A side effect of the cap change** (drift log, D-11 in DRIFT-001 and DRIFT-007): while the configured capacity
  differs from main's, every changed-only validator run on this branch covers the whole repository, and in a
  checkout that has run a review it fails twelve old iterations that are neither closed nor frozen. The committed
  tree passes in a clean clone. Pushes of this iteration go by the reviewer session's ruling of 2026-12-26 (a
  whole-repository pass in a clean clone of the commit, and a pass on this iteration's folder), which the maintainer
  can overrule. The defect is placed after this iteration; T015's snapshot carries the case.
- **Not reproduced yet**: D-1, D-5, D-6, D-8 and D-10 are read in the code or relayed from a downstream project.
  A task whose defect does not reproduce is reported and dropped, not fixed blind. E219 was entered at the landing,
  not through a typed line and the hook; E221 was run through the product's hook program with host-shaped records,
  not on the real hosts.
- **The sizes** are estimates made without a design analysis.
- **Design**: no design analysis is written for this iteration. Every fix follows iteration 001's design (Option B)
  and none adds a gate, a form or a typed line; the one choice with alternatives, E218, was put to the maintainer
  and decided (a removal). If the plan boundary asks for a design analysis, that is reported, not worked around.
- **The UTC rule (FR-070)**: about 94 places in 34 files parse or cast a time with no explicit zone, about 20 of
  them on the authority and hook path (T017); counted by a search, each still to be read, none reproduced. Three
  time readers exist, one for each load domain (the project's deployed scripts, the module's stores, the review
  engine); they stay three and none is added. T019's list of reviewed safe places stays short; if it would pass
  about twenty entries, that is reported before it is written.
- **Needs the maintainer's word, not given by this plan's approval**: .NET on Windows does not take a zone from the
  environment, so proving east and west of UTC on Windows needs a CI job step that sets the runner's zone. That is
  a workflow change. Until the word, T019 proves both directions on Linux and east only on this Windows machine,
  whose zone is not changed.
- **T011 takes a route away**: a human in a plain terminal can today record the acceptance of a campaign review's
  findings with the command; after T011 only their typed stop line does. The maintainer chose this knowing it.
- **What beta45's release test proves, and what it does not** (T014). It proves that on Claude Code on Windows,
  with the release candidate as packed, a human's typed lines are recorded and the lifecycle advances through its
  stages and through this iteration's fixed refusals, read from stored records and exit states. The agent's steps
  are scripted, so it does not prove that a real model finds its way; and it does not cover Codex, Linux or a CI
  run of the real-host layer. Layer 1 (T012, T013) covers both hosts' record shapes in CI on every push.
- **T014's size** stays 2.0: about 1.0 for the case files and 1.0 for the run on the candidate and the reading of
  what it shows. The crew does not own the format or the scripted agent's steps. A case that needs an agent step
  the driver does not have stays a layer 1 case only, and is named in the task's record.
- **T014 depends on the CI speed crew's driver.** If the driver is late, the fallback for beta45 is layer 1 plus
  that crew's scratch walk repeated on the candidate, and the maintainer decides at that point whether that is
  enough to tag.
- **The walk's scripted agent does what the guidance says** at review sign-off (it pastes the independent-review
  block and classifies each Gap Ledger entry), so that the walk's last expectation, the project passing its own
  governance check after closeout, can hold. Whether sign-off should refuse without them is not decided here.
- **Two expectations written into T012 at no cost**, from the scratch walk: a preflight-only success is never read
  as proof that the sync will pass; and whether an approval was opened is read from the pending-verdict artifact,
  not from the sync's "success" field.
- **E134** (the reviewer cannot start Codex from the command file npm wrote) was to come in only if the walk's Codex
  reviewer on Windows met it. Beta45's walk has no Codex reviewer, so the walk cannot meet it; it stays after this
  iteration unless a user reports it.
- **A rule for every driven host run** (the reviewer session, 2026-12-26, after a driven Codex test answered a
  first-run screen that changed the machine): the driver types only on a screen it recognises; an unknown screen
  ends the run with no keystroke. A host's first-run screen that acts on the machine outside the private home
  (Codex's sandbox setup on Windows is one) is answered with the choice that changes nothing on the machine. A
  Codex walk is not in beta45; where one may run at all is decided later, with the maintainer's word.
- **Three findings of the spike, recorded in DRIFT-001 and not planned as fixes**: a project's hook can load its
  core code from an older installed module of the same version number (a case in T015; a fix only if the walk
  meets it); a program can mark its own message as the human's on Claude Code (a hole, for the release after); a
  line typed while the crew is busy reaches the prompt hook with the previous turn's id (a case in T014 if the
  driver can type while the agent works; otherwise for its next slice).
- **Live hooks**: this worktree's hooks run the pinned engine. T001's fix reaches them only when the maintainer
  advances the pin after a full sweep. Until then this machine, east of UTC, may refuse its own item deferrals; the
  pinned copy was not checked for the line.
