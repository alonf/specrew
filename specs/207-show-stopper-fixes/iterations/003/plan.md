# Iteration Plan: 003

**Schema**: v1
**Spec**: [../../spec.md](../../spec.md)
**Status**: executing
**Capacity**: 23.5/23.5 story_points
**Started**: 2026-12-31
**Completed**:
**Before a Release**: yes

## Scope Summary

Beta46: a review that ends (proposal 224, `proposals/224-a-review-that-ends.md`), and the small items iteration 2
left (spec.md, Amendment 4, with the maintainer's words and the three decisions of 2026-12-30 and 2026-12-31).

**This iteration is before a release.** Beta46 is cut from it. So its own review runs as reviews run today: a
product change after its last round asks for another round. What it builds for an iteration that is not before a
release (fix forward) is proved by suite cases and by three real-host walk cases, not by this iteration's own
sign-off.

**One new refusal, and no other.** FR-088 refuses the feature closeout, and the sign-off of an iteration marked
before a release, while a fix is still unreviewed. The maintainer accepted it at 17:55:25 local on 2026-12-30, in
the reviewer session's window, relayed. Nothing else in this plan adds a refusal, a form or a typed line. If a task
turns out to need one, the crew stops and brings it to the reviewer session before building anything.

**The three real-host walk cases of FR-098 are built and walked by the CI speed crew**, as the reviewer session
arranged. The driver is theirs and is not on this branch. This crew writes the three case files: the human's lines
and what each case expects (T018).

Every fix task follows the two-commit rule: a commit with the failing test and its red count, then the fix. Every
commit that touches `extensions/specrew-speckit` updates the `.specify` copy and its hash record in the same commit.

| Requirement | Summary | Stories |
| ----------- | ------- | ------- |
| FR-081 | A review record's derived block passes the governance check in the project and in a clean checkout of the same commit (B5F-049) | US3 |
| FR-082 | A plan states once whether its iteration is before a release; a plan that does not say is before a release | US3 |
| FR-083 | Not before a release: the sign-off opens over a changed tree when every open gating finding is deferred, dropped or has a recorded fix | US3 |
| FR-084 | A fix is a stored crew fact naming its commit, recorded through the review command and checked by the engine | US3 |
| FR-085 | "Fixed by the crew, not reviewed" is a third state, named wherever the sign-off is shown; it stays out of the derived block | US3 |
| FR-086 | Before a release nothing changes: a product change after the last round asks for a round | US3 |
| FR-087 | A gating finding with no deferral, drop or recorded fix holds the sign-off, as today | US3 |
| FR-088 | While a fix is unreviewed, the feature closeout and a before-release sign-off are refused, naming the fixes and the one way out | US3 |
| FR-089 | In the middle of an iteration, a fixed, not reviewed finding stays in the list the next round answers | US3 |
| FR-090 | The next iteration's review is given the unreviewed fixes first and the findings deferred to it, by path name | US3 |
| FR-091 | The reviewer is given what the human closed, with the instruction not to report it again unless the code there got worse | US5 |
| FR-092 | A finding may name an earlier finding's id; an unknown id is refused; nothing is matched by text | US5 |
| FR-093 | A finding that names a closed earlier id stays closed while the paths at that place are unchanged | US5 |
| FR-094 | Such a finding is shown as "reported again; decided earlier", never as new | US5 |
| FR-095 | A last round with no new gating finding opens the ordinary sign-off once each earlier finding still open is deferred or dropped | US3 |
| FR-096, FR-032 | The packet, the listing and the retro name every finding the sign-off leaves behind, by state | US7 |
| FR-097 | No new typed line and no new form; every line that works on beta45 keeps working | US5 |
| FR-098 | Eleven suite cases; three of them also real-host walk cases, green before the release | US8 |
| FR-099 | The session start does not call the bare verdict word stale state while the sign-off is still to be recorded | US3 |
| FR-100 | The review command ends with exit code 0 when it applied typed lines, the review has ended and no round was to start | US3 |
| FR-101 | The lane of fourteen suites under one limit is split into lanes with measured limits | US8 |
| FR-060 | A refused sync undoes only the writes its own writer reported (the finding deferred at iteration 2's sign-off) | US3 |
| FR-062 | Tests that stopped judging closed fixtures judge them again | US8 |
| FR-102 | A typed line is acknowledged in the prompt step, written at the turn's end, and shown without a forced reply; the deployed hook command carries the host's visible field (Amendment 5) | US5 |
| FR-103 | Every hook run records how long each part took (Amendment 5) | US5 |
| FR-104 | The slow part of the turn-end hook is fixed, sized after a measurement (Amendment 5) | US5 |
| FR-105 | The stored proof of a checked typed answer holds when lines appear from which no reader can take a hook's record; one rule in the scan and the pin; a line that cannot be parsed still cancels it (Amendment 6) | US5 |
| FR-106 | An accepted proof is checked with one pass over the conversation file per process (Amendment 6) | US5 |
| FR-107 | The first proof comes sooner: no bookkeeping that no decision reads (Amendment 6) | US5 |
| FR-108 | The prompt step does not read the whole conversation file for a line just typed (Amendment 6) | US5 |

## Tasks

| Task | Title | Requirement | Story | Effort | Owner | Owner File Globs | Status | Agent | Actual | Verdict |
| ---- | ----- | ----------- | ----- | ------ | ----- | ---------------- | ------ | ----- | ------ | ------- |
| T001 | The release-check tests judge their closed fixtures again. The hardening test is taken as the release branch has it: two files and one support file, with the same names and content, and the support file's validator helper passes `-IncludeClosed`; the four validator calls of the boundary-discipline test pass it too. Fourteen checks that are red in the release check pass, and three cases that pass today without judging anything judge again. Tests only; the two entries of the release check's limit table travel with the two files | FR-062 | US8 | 0.25 | Implementer | tests/integration/validator-hardening-iteration2*.ps1, tests/support/validator-hardening-iteration2.ps1, tests/integration/substantive-interaction-model-boundary-discipline-test.ps1, tests/full-powershell-test-sweep.ps1, .specrew/release-gate-suites.txt, tests/unit/every-suite-is-named-by-a-lane.tests.ps1, tests/unit/overclaim-dirty-check-separator.tests.ps1 | done | Claude | 0.25 | |
| T002 | The lane `f203-i001-t008-suites` is split; each new lane is measured once in the review layout and its limit comes from that measurement. Done before this iteration's first review round | FR-101 | US8 | 0.5 | Implementer | .specrew/verification-plan*.json | done | Claude | 0.5 | |
| T003 | The derived block's check: where the checkout holds no review store that can speak for the record, a block in the record is not compared and is reported as not recomputed here, a warning; with a store nothing changes. One record with the block then passes in the project and in a clean clone (B5F-049). The prerequisite of fix forward | FR-081 | US3 | 0.5 | Implementer | extensions/specrew-speckit/scripts/validate-governance.ps1, .specify/extensions/specrew-speckit/**, tests/continuous-co-review/unit/review-derived-independence.Tests.ps1, tests/integration/review-record-survives-its-own-commit.tests.ps1, tests/** | done | Claude | 0.5 | |
| T004 | The four prepared commits for `finding-c29032ccadd66368` are brought in as they are: the red test, the fix (a refused sync undoes the writes its writer reported, and no longer compares before and after), the pins for the two line writers, and the pin for a free answer at the sign-off. Then their neighbour suites and the structural set | FR-060 | US3 | 0.5 | Implementer | extensions/specrew-speckit/scripts/shared-governance.ps1, .specify/extensions/specrew-speckit/**, scripts/internal/sync-boundary-state.ps1, tests/** | done | Claude | 0.5 | |
| T005 | The sign-off after a round with nothing new: a last round that answered the earlier findings and lists no new gating finding authorizes the ordinary sign-off once each finding still open is deferred or dropped, on the reviewed tree and after the record is committed; an empty list with no answers stays refused. Its first commit is a short design note for the gate lines it shares with T008 | FR-095, FR-097 | US3 | 0.5 | Implementer | scripts/internal/continuous-co-review/review-signoff-evidence-gate.ps1, tests/continuous-co-review/**, tests/unit/**, tests/integration/** | done | Claude | 0.5 | |
| T006 | The reviewer is told what the human closed in this campaign: id, title, place, what was decided and, for a deferral, where to, with the instruction not to report it again unless the code there got worse, and to name the earlier id if it does | FR-091 | US5 | 1.0 | Implementer | scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1, scripts/internal/continuous-co-review/reviewer-candidate-prompt.md, tests/continuous-co-review/**, tests/unit/** | done | Claude | 1.0 | |
| T007 | A candidate finding may carry `earlier_finding_id`: the contract, the intake that refuses an unknown id, and the stored finding that keeps it. Nothing is matched by text; `lineage_id` stays for display | FR-092 | US5 | 1.0 | Implementer | scripts/internal/continuous-co-review/**, tests/continuous-co-review/**, tests/unit/** | done | Claude | 1.0 | |
| T008 | A decision keeps while the place is unchanged: one shared reader gives the paths at a finding's place; a finding that names a closed earlier id does not open while each of those paths is the same in the tree the earlier finding was reported on and the tree now reviewed; if one differs it opens with the note that it was decided earlier | FR-093 | US5 | 1.5 | Implementer | scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1, scripts/internal/continuous-co-review/review-signoff-evidence-gate.ps1, scripts/internal/continuous-co-review/review-authority-core.ps1, tests/continuous-co-review/**, tests/unit/** | done | Claude | 1.5 | |
| T009 | Reports, the packet and the listing say "reported again; decided earlier" for such a finding and never show it as new; the round report counts re-reports kept closed against re-reports reopened | FR-094 | US5 | 0.5 | Implementer | scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1, scripts/internal/continuous-co-review/signoff-gate-wiring.ps1, tests/continuous-co-review/**, tests/unit/** | done | Claude | 0.5 | |
| T010 | What the sign-off leaves behind is named: the packet, the listing and the retro name each deferred finding with its destination and each dropped finding; the partial-line path fills the listing and its packet says the sign-off is partial; the retro no longer says the review left nothing behind when it did. An older deployed retro scaffold must still read the listing | FR-096, FR-032 | US7 | 0.75 | Implementer | scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1, scripts/internal/continuous-co-review/signoff-gate-wiring.ps1, scripts/internal/sync-boundary-state.ps1, extensions/specrew-speckit/scripts/scaffold-retro-artifact.ps1, .specify/extensions/specrew-speckit/**, tests/** | done | Claude | 0.75 | |
| T011 | A plan says whether its iteration is before a release: the plan scaffold and the plan template carry the statement, the planning step fills it in, the plan approval shows it, and one reader gives it to the gate; a plan that does not say is before a release | FR-082 | US3 | 0.75 | Implementer | extensions/specrew-speckit/scripts/scaffold-iteration-plan.ps1, extensions/specrew-speckit/scripts/shared-governance.ps1, .specify/extensions/specrew-speckit/**, templates/specify/templates/plan-template.md, .specify/templates/plan-template.md, scripts/internal/sync-boundary-state.ps1, tests/** | done | Claude | 0.75 | |
| T012 | Fix forward at the gate: when the iteration is not before a release, the last result is complete, valid and contained, and every open gating finding is deferred, dropped or has a recorded fix, the sign-off opens over the changed tree, also for a blocking finding; before a release it asks for a round as today; a gating finding with none of the three holds the sign-off | FR-083, FR-086, FR-087 | US3 | 1.5 | Implementer | scripts/internal/continuous-co-review/review-signoff-evidence-gate.ps1, scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1, tests/continuous-co-review/**, tests/unit/**, tests/integration/** | done | Claude | 1.5 | |
| T013 | The recorded fix: a stored crew fact for each finding that names the fixing commit, written through a switch of the review command; the engine takes it only when the commit is an ancestor of the head and its tree differs from the reviewed tree in a path at the finding's place; a place with no tracked path is shown as claimed by the crew, place not checkable | FR-084 | US3 | 0.5 | Implementer | scripts/specrew-review.ps1, scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1, scripts/internal/continuous-co-review/review-authority-core.ps1, tests/continuous-co-review/**, tests/unit/** | done | Claude | 0.5 | |
| T014 | The third state is shown: the round report, the sign-off packet, the listing, the review record (as plain text) and the retro name each finding fixed by the crew and not reviewed, and the product paths changed since the round; none of it enters the derived block | FR-085 | US3 | 1.0 | Implementer | scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1, scripts/internal/continuous-co-review/signoff-gate-wiring.ps1, scripts/internal/sync-boundary-state.ps1, extensions/specrew-speckit/scripts/scaffold-retro-artifact.ps1, extensions/specrew-speckit/scripts/scaffold-review-artifact.ps1, .specify/extensions/specrew-speckit/**, tests/** | done | Claude | 1.0 | |
| T015 | The one new refusal: while a fix is unreviewed, the feature closeout and the sign-off of an iteration marked before a release are refused; the refusal names the fixes and the one way to clear it, a review round, and that round does clear it | FR-088 | US3 | 0.75 | Implementer | scripts/internal/sync-boundary-state.ps1, scripts/internal/continuous-co-review/review-signoff-evidence-gate.ps1, tests/** | done | Claude | 1.0 | |
| T016 | A review in the middle of an iteration: a fixed, not reviewed finding stays in the list the same campaign's next round answers resolved or still open. Its first step confirms by run that a review launched during implementation is a campaign round | FR-089 | US3 | 0.5 | Implementer | scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1, tests/continuous-co-review/**, tests/unit/** | done | Claude | 0.5 | |
| T017 | The next iteration's review knows: the next campaign of the same feature is given the unreviewed fixes first and the findings deferred to it, the carried paths by name; the reviewer answers resolved or not on the files as they are; a fix found wrong becomes an open finding there; the carried findings join what T006 tells the reviewer | FR-090, FR-091 | US3 | 1.5 | Implementer | scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1, scripts/internal/continuous-co-review/review-authority-core.ps1, scripts/internal/continuous-co-review/reviewer-candidate-prompt.md, tests/continuous-co-review/**, tests/unit/** | done | Claude | 1.75 | |
| T018 | Three real-host walk cases, green before the release: a fix after the round opens the sign-off and is listed; a carried fix is resolved in the next campaign; a last round with nothing new opens the ordinary sign-off. The CI speed crew builds and walks them on its own driver; this crew writes the three case files, with the human's lines as they work on beta45 and what each case expects | FR-098, FR-097 | US8 | 0.5 | Implementer | tests/real-host/cases/207/** | done | CI speed crew (the cases), Claude | 0.5 | |
| T019 | The two rules about the verdict line agree: the session start stays quiet about a review record whose verdict is the bare word while the review sign-off is the step still to be recorded | FR-099 | US3 | 0.5 | Implementer | scripts/internal/session-recovery.ps1, tests/** | deferred | Claude | | Moved to the next beta by the maintainer's decision of 2026-12-31 (DRIFT-016); not built here |
| T020 | The review command ends with exit code 0 when it applied the typed lines, the review has ended and there was no round to start | FR-100 | US3 | 0.25 | Implementer | scripts/specrew-review.ps1, scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1, tests/** | done | Claude | 0.25 | |
| T021 | The cases that pass without judging anything get the switch and are run to see they stay green: test 11 of the parallelization suite, the three cases of the closed-check suite, and the two calls of the dashboard test that expect exit code 0. Tests only | FR-062 | US8 | 0.5 | Implementer | tests/integration/validator-parallelization.tests.ps1, tests/unit/closed-check-since-and-ruling.tests.ps1, tests/integration/feature-017-dashboard-core.ps1 | deferred | Claude | | Moved to the next beta by the maintainer's decision of 2026-12-31 (DRIFT-016); not built here |
| T022 | The hook dispatcher appends one line per hook run, for every event, to a runtime file: the event, the host, the session id, the whole run's time, the time before the providers, each provider's id with its time and how it ended, the budget and whether it was used up. Ids, event names and numbers only. Bounded; a failed write is a warning. Joined on 2026-12-31 (DRIFT-013) | FR-103 | US5 | 0.5 | Implementer | scripts/internal/specrew-hook-dispatcher.ps1, extensions/specrew-speckit/scripts/specrew-hook-dispatcher.ps1, .specify/extensions/specrew-speckit/**, tests/** | done | Claude | 0.5 | |
| T023 | A typed deferral, or a defer or drop line for a finding, is acknowledged in the prompt step in one sentence (captured, when it is written, nothing to look for); a line that was written does not stop the turn's end; a line that could not be written still does where the agent has not been given it (a fourth part, DRIFT-017). The deployed hook command carries the host's visible field, with a census test over the packed settings. No gate, form, typed line or refusal. Joined on 2026-12-31 (DRIFT-013) | FR-102 | US5 | 1.25 | Implementer | scripts/internal/deploy-refocus-hooks.ps1, scripts/internal/specrew-hook-dispatcher.ps1, scripts/internal/bootstrap/HandoverStore.ps1, scripts/internal/bootstrap/HumanAuthorityStore.ps1, extensions/specrew-speckit/scripts/**, .specify/extensions/specrew-speckit/**, tests/** | done | Claude | 1.25 | |
| T024 | The slow parts of the turn-end hook that need no rule change: the turn ledger read once per process (0.25); the review coverage check building the reviewed tree once per hook run, a packet's line never from a cached tree (0.5); the floor, where cheap, after T022's record from a real turn (at most 0.25). Not here: the stored proof of a checked typed answer, which waits for the maintainer's answer. Joined on 2026-12-31 (DRIFT-013) | FR-104 | US5 | 1.0 | Implementer | scripts/internal/bootstrap/HumanAuthorityStore.ps1, extensions/specrew-speckit/scripts/shared-governance.ps1, extensions/specrew-speckit/scripts/specrew-conformance-provider.ps1, scripts/internal/**, .specify/extensions/specrew-speckit/**, tests/** | done | Claude | 0.85 | The first part (the ledger read once in a process), about 0.35 against 0.25 (DRIFT-019); the second part (the coverage answer built once in a turn), 0.5 against 0.5, which saves time only at a turn end that is stopped; the third part is dropped, no cost was found that fits in it (DRIFT-032) |
| T025 | The stored proof holds again and an accepted proof is checked with one pass. First the other readers of a conversation file are read and listed for the reviewer session. Then one rule for which lines count, in both the scan and the pin, stated by what the full reader can take a hook's record from; a line that cannot be parsed still cancels the proof; the resolver version goes up (1.0). The conversation file read, turned to text and scanned once per process, kept as one object keyed by length and write time (0.5). Joined on 2026-12-31 (DRIFT-016) | FR-105, FR-106 | US5 | 1.5 | Implementer | scripts/internal/bootstrap/HumanAuthorityStore.ps1, tests/** | done | Claude | 1.5 | |
| T026 | The first proof comes sooner: the blank-line check by the line's own methods; no memo keyed by a whole line for a window larger than the memo's limit; the entries of a parsed window kept once per window, host and identity kind. What makes an entry is not touched. Joined on 2026-12-31 (DRIFT-016) | FR-107 | US5 | 0.5 | Implementer | scripts/internal/bootstrap/HumanAuthorityStore.ps1, tests/** | done | Claude | 0.5 | |
| T027 | The prompt step does not read the whole conversation file for a line just typed: a miss in the tail goes to the whole file only when the message could be older than the tail, by the records' own UTC timestamps, equal times counted as older; no time readable, the whole file as today. Joined on 2026-12-31 (DRIFT-016) | FR-108 | US5 | 0.5 | Implementer | scripts/internal/bootstrap/HumanAuthorityStore.ps1, tests/** | done | Claude | 1.0 | |
| T028 | The landing's look-up has its own time slice: when it cannot finish inside it the capture stays pending, the human is told once in plain words, and the rest of the hook run is never held by it. The size of the slice and the sentence go to the reviewer session before they are built. Joined on 2026-12-31 (DRIFT-020) | FR-109 | US5 | 0.75 | Implementer | scripts/internal/specrew-hook-dispatcher.ps1, scripts/internal/bootstrap/HumanAuthorityStore.ps1, extensions/specrew-speckit/scripts/**, tests/** | done | Claude | 0.75 | |
| T029 | A capture that can never be checked is set aside by Specrew itself, with one plain line to the human that nothing was deferred and to type the line again; no hand in the store, no hook that stalls for good. The number of tries or the time, and the sentence, go to the reviewer session before they are built. Joined on 2026-12-31 (DRIFT-020) | FR-110 | US5 | 0.5 | Implementer | scripts/internal/bootstrap/HumanAuthorityStore.ps1, extensions/specrew-speckit/scripts/**, tests/** | done | Claude | 0.5 | |
| T030 | The marker comes first: the provider prints the message's marker as soon as the event id is made, before the long work; the dispatcher, after it stops a provider, passes on from what had arrived only a line that is exactly that marker and drops the rest. Cases: a provider that hangs after its marker, and one queued line with its hook output intact. Joined on 2026-12-31 (DRIFT-020) | FR-111 | US5 | 0.5 | Implementer | scripts/internal/specrew-hook-dispatcher.ps1, scripts/internal/specrew-handover-provider.ps1, extensions/specrew-speckit/scripts/**, tests/** | done | Claude | 0.5 | |
| T031 | The session start says in one line when a project's deployed hook limit for an event is under the engine's budget for it: a warning, never a stop. Joined on 2026-12-31 (DRIFT-020) | FR-112 | US5 | 0.25 | Implementer | scripts/internal/specrew-hook-dispatcher.ps1, scripts/internal/specrew-hook-health.ps1, extensions/specrew-speckit/scripts/**, tests/** | done | Claude | 0.5 | |
| T032 | A turn end does not check a finished workshop's answers again once the work is in an iteration: when the start context can be read and names this feature with a recorded boundary and iteration, and the workshop file alone shows that the workshop cannot be active, the candidate look-up leaves the answers unread, since its result has no consumer there. Anything else gets the full check as before; before the first boundary nothing changes. Joined on 2027-01-01 (DRIFT-026) | FR-113 | US5 | 0.5 | Implementer | extensions/specrew-speckit/scripts/specrew-conformance-provider.ps1, .specify/extensions/specrew-speckit/**, tests/** | done | Claude | 0.5 | |
| T033 | A typed workshop answer with blanks or line breaks at its two ends is used: the receipt holds the hash of the reply without them, a receipt stored before this is matched with the exact text its cited message's transcript record holds, and any difference inside the text is refused as before. One typed message still answers one question. Joined on 2027-01-01 (DRIFT-029) | FR-114 | US5 | 0.5 | Implementer | extensions/specrew-speckit/scripts/workshop-authority-store.ps1, scripts/internal/bootstrap/HumanAuthorityStore.ps1, tests/** | done | Claude | 0.5 | |
| T034 | One boundary sync works in one iteration: the one given, else the newest folder, resolved before the plan gates. Its refusal names that iteration and the record's real last boundary; over a closed iteration it says that the files stay as they are and where the step belongs; and the design-analysis refusal names its iteration. Joined on 2027-01-02 (DRIFT-033) | FR-115 | US5 | 0.5 | Implementer | scripts/internal/sync-boundary-state.ps1, scripts/internal/design-analysis-gate.ps1, extensions/specrew-speckit/scripts/**, tests/** | done | Claude | 0.5 | |
| T035 | The before-implement approval is stored without reading an earlier approval's conversation: when the session already names the newest iteration folder, the step record is not read for the grant's iteration, since the answer cannot change. The new approval's own sender check is unchanged. Joined on 2027-01-02 (DRIFT-035) | FR-116 | US5 | 0.5 | Implementer | extensions/specrew-speckit/scripts/shared-governance.ps1, .specify/extensions/specrew-speckit/**, tests/** | done | Claude | 0.5 | |

**Totals.** The small items T001 to T004 and T019 to T021: 3.0. Proposal 224, T005 to T018: 12.25. Together 15.25 of
20 at the plan verdict. Joined on 2026-12-31 by the maintainer's decision: T022 at 0.5, T023 at 1.25 and T024 at
1.0, 2.75, which made 18.0. Later the same day, by the maintainer's decision: T025 at 1.5, T026 at 0.5 and T027
at 0.5 joined, 2.5, and T019 and T021 moved to the next beta, 1.0, which made 19.5 of 20. By the maintainer's decision
of 2026-12-31 (spec.md, Amendment 7; DRIFT-020): T028 at 0.75, T029 at 0.5, T030 at 0.5 and T031 at 0.25
joined, 2.0, and the cap was 21.5. By the maintainer's decision of 2027-01-01 (spec.md, Amendment 8; DRIFT-026):
T032 at 0.5 joined, and the cap was 22. By the maintainer's second decision of that day (spec.md, Amendment 9; DRIFT-029): T033 at 0.5 joined, and the cap was 22.5. By the maintainer's decision of 2027-01-02 (spec.md, Amendment 10; DRIFT-033): T034 at 0.5 joined, and the cap was 23. By the maintainer's second decision of that day (spec.md, Amendment 11; DRIFT-035): T035 at 0.5 joined, and the cap of this iteration is 23.5. The plan is now 23.5 of 23.5. Against the proposal's own lines: the sign-off after a round with nothing new 0.5 (T005); the reviewer is told
and a decision keeps 4.0 (T006 to T009); what is left behind is named 0.75 (T010); fix forward 4.5 (T011, T012, T014
to T016); the recorded fix 0.5 (T013); the slice into the next iteration's review 1.5 (T017); the walk cases 0.5
(T018).

**The eleven suite cases of FR-098, each written beside its task.**

- T005: a last round with nothing new and a deferred earlier finding opens the ordinary sign-off; an empty list
  with no answers is refused.
- T008: a closed finding reported again with its earlier id and an unchanged place stays closed; the same after a
  change at the place opens.
- T012: a fix after the round, not before a release, opens the sign-off (T014 adds that it is listed); the same
  before a release asks for a round; a gating finding with no recorded fix stays open.
- T013: a recorded fix that touches no path at the finding's place is not taken.
- T015: a feature closeout and a before-release sign-off are refused with a carried fix.
- T017: a carried fix is given to the next campaign and resolved there; a carried fix found wrong reopens there.

**Order and dependencies.**

- T001 and T002 first. T001 makes the release check's two files honest on this branch; T002 is owed before the
  first review round and changes no product file.
- T003 before any task of proposal 224: after a fix the derived block says that no run covers the current source,
  so without T003 no fix-forward case can pass both in the project and in a clean clone.
- T004 next. Its four commits are prepared and apply as they are: the six files they touch are unchanged since
  they were written.
- T005, then T006 and T007, then T008 and T009. The proposal places the sign-off rule (its FR-014) and the
  unchanged-place rule (its FR-012) together, because they change the same lines of the gate. They are designed
  together in T005's first commit. T008 is built after T007, because its cases need the field T007 adds.
- T020 directly after T005. It depends on nothing, and the first real-host walk case (a last round with nothing
  new) expects its exit code on the turn that applies the deferral; with both built, that case can turn green.
- T010 after T009 (the same listing and packet).
- Fix forward after that: T011, T012, T013, T014, T015, T016. T012 needs T011's reader and T003. T013's check uses
  the reader of T008. T014 extends what T010 made.
- T017 after T014 and T006. T018 depends on the CI speed crew and on T005, T012, T014 and T017.
- T019 and T021 last; neither depends on the other. They are the first to leave if the maintainer wants room:
  T019 first, then T021.

## Effort Model

| Setting | Value | Notes |
| ------- | ----- | ----- |
| Effort Unit | story_points | Unit used in task effort, capacity, and retro variance. |
| Capacity per Iteration | 23.5 | The cap in .specrew/iteration-config.yml: 20 at the plan verdict, 21.5 by the maintainer's decision of 2026-12-31 (spec.md, Amendment 7), 22 and then 22.5 by the maintainer's decisions of 2027-01-01 (spec.md, Amendments 8 and 9), 23 and then 23.5 by the maintainer's decisions of 2027-01-02 (spec.md, Amendments 10 and 11). |
| Iteration Bounding | scope | Scope fixed by the plan verdict. |
| Time Limit (hours) | n/a | Only applies when iteration bounding is `time`. |
| Overcommit Threshold | 1.0 | 15.25 planned against the cap of 20 at the plan verdict; the plan's own target was 16 (iteration 002's retro, action 1). 18.0 since 2026-12-31, with the three tasks the maintainer's decision added. |
| Defer Strategy | manual | Any deferral is the maintainer's decision. |
| Calibration Enabled | true | Iteration 002: 16 tasks at 20.0 in the plan, 27 tasks at 24.95 actual after eleven joined while it ran, and 2 review rounds of 4. |

## Concurrency Rationale

- **Roster:** Spec Steward, Planner, Implementer, Reviewer (codex, then copilot), Retro Facilitator; the CI speed
  crew for the three real-host walk cases.
- **Conflict risk:** high inside proposal 224. T005, T008, T012 and T015 change the sign-off gate; T006, T008 to
  T010, T012 to T014, T016 and T017 change the campaign orchestrator; T010 and T014 change the listing and the retro
  scaffold. T003, T004 and T011 change the deployed extension and its hash record.
- **Recommendation:** serial, in the order above.

## Phase Baseline

| Phase | Estimated Effort | Notes |
| ----- | ---------------- | ----- |
| Planning | done | Amendment 4 to the spec; no workshop lens is reopened and no design analysis is written (Notes) |
| Discovery/Spikes | outside this plan | The proposal was read against the code on 2026-12-30; nothing was run |
| Implementation | 18.0 | T001 to T024; 15.25 at the plan verdict, 2.75 joined on 2026-12-31 |
| Review | budget | 4 rounds, codex then copilot (feature plan, Review budget) |
| Rework | outside the cap | About 2 points per round, as feature 203's retro measured |

## Traceability Summary

- **Requirement scope:** FR-081 to FR-101 (Amendment 4; FR-082 to FR-098 are proposal 224's FR-001 to FR-017), and
  from the earlier text FR-060, FR-062 and FR-032.
- **User stories represented:** US3, US5, US7, US8.
- **Every requirement in scope has a task:** FR-081 T003; FR-082 T011; FR-083, FR-086 and FR-087 T012; FR-084 T013;
  FR-085 T014; FR-088 T015; FR-089 T016; FR-090 T017; FR-091 T006 and T017; FR-092 T007; FR-093 T008; FR-094 T009;
  FR-095 T005; FR-096 and FR-032 T010; FR-097 T005 and T018; FR-098 T018 with the eleven cases above; FR-099 T019;
  FR-100 T020; FR-101 T002; FR-060 T004; FR-062 T001 and T021.
- **Every task traces to a requirement and a story.**
- **After this iteration:** the second proposal (one free-form message for several decisions, and the group
  deferral) with the two major findings of round 17; the two minor findings of iteration 2's first round; the
  journal concurrency flake; the CI suite that reads this repository's own governance files; the pinned engine's
  missing switch; the refusal text that is stricter than the gate; FR-065, FR-067, FR-018, FR-021, and FR-070 for
  the rest of the code; E136, E132, E137 and E135.

## Notes

- **The condition that goes with the review budget**: an item that arrives after the first review round goes to the
  following iteration unless the maintainer says it blocks the release (iteration 002's retro, action 1).
- **The answers to proposal 224's open questions that this plan assumes**, each the maintainer's to confirm or
  change at the plan approval. Question 1, the new refusal, is answered.
  - Question 2, how strong the engine's check of a recorded fix is: the commit is an ancestor of the head and
    changes a path at the finding's place; a place that names no tracked path rests on the crew's claim and is
    labelled so (T013).
  - Question 3: a plan that does not say is before a release, so a project behaves after an upgrade as it does
    today (T011).
  - Question 4: a finding reported again at a higher severity than when it was decided opens (T008).
  - Question 5: the earlier tree compared is the one the finding was reported on, which every stored finding
    already carries. A decision made before the upgrade then works, and no field is added to a decision. The
    price: an edit at the place between the report and the decision reopens the finding once (T008). The fact's
    contract is still to be read; if it does not allow this, it is reported before T008 is built.
  - Question 6: the comparison is per path. An unrelated edit in the same file reopens the finding; the round
    report's two counts show how often (T009).
  - Question 7, a new listing read by an older deployed retro scaffold: the listing keeps its present field with
    the kinds an older scaffold knows, and the new states go in a field it does not read. So an older scaffold
    reads the listing as it does today, and no version is needed. This is the crew's suggestion; the proposal
    leaves the question open (T010).
- **Design**: no workshop lens is reopened and no design analysis is written. Proposal 224 is the design input, and
  its open questions are answered above. The one place where two requirements meet in the same lines of the gate
  gets a short design note as T005's first commit. If the plan boundary asks for a design analysis, that is
  reported, not worked around.
- **The sizes** come from reading the code at `e4738acce` on 2026-12-29 and 2026-12-30. Nothing was run. The least
  certain: whether the governance check accepts the new text in the review record (T014); the store change behind
  T008; and the suites that count the store's writers and readers, which the new fact of T013 will meet.
- **The list was 14.75 when the maintainer said yes to it** (17:55:25 local on 2026-12-30). The recorded fix (T013,
  0.5) was found the same evening as not counted, so the plan is 15.25. This plan's approval is where they see it.
- **Three tasks joined after the plan verdict**, T022 to T024, by the maintainer's decision of 15:01:51 local on
  2026-12-31, typed in the reviewer session's window and relayed with the words (spec.md, Amendment 5; DRIFT-013
  in this folder's drift log). The reviewer session accepted the crew's sizes the same day and set the order:
  T020, T022, T023, T024's first two parts, then T006 onward. The plan is 18.0 of 20. One more part, the stored
  proof of a checked typed answer (1.0), is asked of the maintainer by the reviewer session and is in no row here.
  No verdict is asked for the change: the total stays under the cap and no boundary is crossed again.
- **The rest of the slow turn end joined, and two tasks moved out**, by the maintainer's decision of 17:41:17
  local on 2026-12-31, typed in the reviewer session's window and relayed with the words (spec.md, Amendment 6;
  DRIFT-016). T025 to T027 are the stored proof with its cheaper check, the first proof sooner, and the prompt
  step's look-up. T019 and T021 are deferred to the next beta, not dropped; their rows stay, with the status
  deferred. The order is T023, T025, T026, T027, T024's first two parts, then T006 onward. The plan is 19.5 of 20.
  The review record will need the maintainer's typed deferral of task T019, task T021 and requirement FR-099;
  the reviewer session arranges with the maintainer when those are typed.
- **Four small fixes joined and the cap is 21.5**, by the maintainer's decision typed in the reviewer session's
  window at 23:44:01 UTC on 2026-12-31 and relayed with the words (spec.md, Amendment 7; DRIFT-020). T028 to T031
  are the landing's look-up inside its own time slice, the way out for a capture that can never be checked, the
  marker first, and the session-start line about a hook limit under the budget. T024's first part was brought
  forward to directly after T026 by the reviewer session on 2027-01-01. The order is T025, T026, T024's first
  part, T030, T028, T029, T031, T024's second part, then T006 onward. The plan is 21.5 of 21.5, so nothing more
  joins without a decision. The thresholds of T028 and T029 and the sentences the human reads go to the reviewer
  session before they are built.
- **The check of a finished workshop joined and the cap is 22**, by the maintainer's decision typed in the reviewer
  session's window on 2027-01-01 at about 10:30 UTC and relayed with the words (spec.md, Amendment 8; DRIFT-026).
  T032 comes before T031, of which nothing was committed. The plan is 22 of 22, so nothing more joins without a
  decision.
- **The answer with blanks at its ends joined and the cap is 22.5**, by the maintainer's decision typed in the
  reviewer session's window on 2027-01-01 shortly after 14:49 UTC and relayed with the words (spec.md, Amendment 9;
  DRIFT-029). T033 comes after T031 and before T024's second part, since the fault stops a workshop. The plan is
  22.5 of 22.5, so nothing more joins without a decision.
- **One boundary sync works in one iteration, and the cap is 23**, by the maintainer's decision typed in the reviewer
  session's window after 22:00 UTC on 2027-01-01 and relayed with the words (spec.md, Amendment 10; DRIFT-033). T034 comes
  before T018's third case, which walks over it. The plan is 23 of 23, so nothing more joins without a decision.
- **An approval is not lost to an earlier conversation, and the cap is 23.5**, by the maintainer's decision typed in the
  reviewer session's window on 2027-01-02 at about 15:30 UTC and relayed with the words (spec.md, Amendment 11;
  DRIFT-035). T035 comes after every other task and before the first review round. The plan is 23.5 of 23.5.
- **The partial sign-off still works before a release, with a warning**, by the maintainer's decision typed in the
  reviewer session's window on 2027-01-01 after 16:52 UTC and relayed with the words "yes, the partial sign-off still
  works before a release, with the warning" (spec.md, FR-088; DRIFT-030). The ordinary line stays refused there until
  a review round has answered the fixes, and so does the feature closeout.
- **T023 gained a fourth part and a corrected sentence** on 2026-12-31 (DRIFT-017), inside its 1.25. Its first
  part was pushed red in two lifecycle walks. The reviewer session then ruled that the turn's end is stopped for
  a line that recorded nothing only when the agent has not been given it, and FR-102's sentence was corrected to
  say so. The walk's plan stop now follows what the host shows.
- **T027 as built** on 2026-12-31 (DRIFT-018), by the reviewer session's rulings. The message's own step no longer
  tries to land the capture it has just made. Where the rule spared the whole file and the message ID then
  reaches a record, the whole file is read for the cited message first. The rule applies only to a first ledger
  row that the message's own prompt step wrote, and every other row reads the whole file as before; FR-108 has
  one sentence more that says so. The actual is 1.0 against the 0.5 planned, which stays as planned. T023's row
  in the table above is corrected: it carried its status and its actual one column too far to the right.
- **Task ids** start at T001 again, as iteration 002's did by the ruling in its DRIFT-009. In commits and records a
  task of this iteration is written with its iteration ("003 T001"). The entries in `tasks.md` carry no checkbox.
- **T001**, as the reviewer session ruled on 2026-12-31: the hardening test is taken in the shape the CI speed
  crew gave it on the release branch (read at `e026e6a4d`: split in two with a support file on 2026-12-16, and
  given the switch on 2026-12-30), with the same file names and the same content, so that a later merge meets no
  conflict in these files. With the two files travel their places in the release check's list, in the test that
  checks every suite is named by a lane, and in the limit table: there this branch gives the one file 1800
  seconds, and the release branch gives each of the two 2400 by the maintainer's word of 15:33:48 local on
  2026-12-30 ("yes", typed in the reviewer session's window, relayed). Exactly those two entries are taken and
  nothing else from that table; any other limit stays the maintainer's. On this machine the nine validator calls
  of the one file took 83 seconds as they are and 764 seconds with the switch.
- **Two files near the release check's limit, noted and not changed**: in the release run
  `tests/unit/crossing-presentation.tests.ps1` took 327 of 420 seconds and `tests/unit/presented-check.tests.ps1`
  321 of 420. A change of that limit needs the maintainer's word.
- **T003's limit, stated**: after it, a block edited by hand is refused only where a review store exists.
- **T004** closes the finding the maintainer deferred to "the release after beta45" at 21:07:41 local on
  2026-12-29. It changes two writers that every boundary crossing uses, so the review will trace it widely.
- **T018**, as the reviewer session ruled on 2026-12-31: the CI speed crew builds and walks the cases in its own
  work, outside this iteration's cap. This crew commits the three case files under `tests/real-host/cases/207/`,
  where the earlier cases of this feature are, and stays at 0.5. As T010, T011, T013, T014 and T017 land, this crew
  sends the CI speed crew the exact statement in the plan and its file, the switch and its arguments, how carried
  fixes appear in the reviewer's scope, and the listing's field names with the packet and retro wording. A name
  or a wording that changes after it was sent costs a walk, so each is settled before it is sent.
- **Before any route is reported as walked** (iteration 002's retro, action 2): a copy has walked it to its last
  gate with a last round shaped like the real one, and a clean clone of every commit on the route has passed the
  governance check and the stale-state check.
- **Host programs**: this crew runs no suite that starts a real host program on this machine, and no Codex test
  run of any kind (standing rules). Such suites are named as not run in each report.
- **Live hooks**: this worktree's hooks run the pinned engine. A fix of this iteration reaches them only when the
  maintainer advances the pin after a full sweep.
