# Review: Iteration 002

**Schema**: v1
**Reviewed**: 2026-12-29
**Overall Verdict**: accepted

Two rounds by Codex. Round 1 found three major and two minor findings; the three major ones were fixed failing-test
first. Round 2 found nothing new, found two of the three resolved and left one open in a narrower form; the maintainer
deferred it to the release after beta45 by a typed line at a deferral stop (DRIFT-052). The two minor findings hold
nothing open and wait for the maintainer as follow-ups.

This record covers the review campaign of iteration 002. It was written after round 2, the last round, and after the
maintainer's typed deferral, as a records-only change before the sign-off.

## Independent review

This record carries no machine-derived block, on purpose (DRIFT-052). The governance check recomputes that block from
the review store, and the store is not part of the repository. A record that carries the block passes the check in
this project and fails it in any clean checkout, CI included, once the iteration is in review.

What the store derives in this project, as plain text: run `run-20261228-183657975-2e693bbe` (harness
`codex-cli-file-primary`); outcome findings, complete, current, valid, with 0 new findings; reviewed tree
`68ace3047873ca7c49e13abe9e92ba7f026dda34`; 32 source paths of 41 declared and checked against the frozen target. The
finding still open from round 1 is in the tables below.

The independence of this review rests on the two campaign runs in the table below: the reviewer was Codex, a
different host from the code writer.

Campaign `cmp-207-show-stopper-fixes-i002`, reviewer Codex (harness `codex-cli-file-primary`), code writer Claude, on
the whole tree at each round's head, launched from the pinned engine at `41b99bfc5`. Budget: four rounds (grant
`grant-80747f623af4b350d56c`), host order Codex then Copilot; two were used, and no allowance reset was asked. The
maintainer's typed line stored at 03:16:37 local on 2026-12-28 allowed two rounds without a further word and then the
stop (DRIFT-041). Home hook files were hashed before and after each round and each later step: 19 files, none changed.

| Round | Run | Head | Findings | Outcome |
| --- | --- | --- | --- | --- |
| 1, T001 to T026 | `run-20261228-100124716-7a8b6212` | `dcc32ef1f` | 3 major, 2 minor | The three major ones fixed, red first (DRIFT-049); the two minor ones recorded for the maintainer |
| 2, round 1's fixes and T027 to T030 | `run-20261228-183657975-2e693bbe` | `aa12c458f` | none new, 1 still open | Two of round 1's three major findings resolved; the third still open in a narrower form, deferred to the release after beta45 by the maintainer's typed line (DRIFT-052) |

## Round 1

Run `run-20261228-100124716-7a8b6212`, launched at 12:01:17 local on 2026-12-28 with
`--live --host codex --design-context-ref docs/review-scope/207-i002-round-1.md`, on `dcc32ef1f`, pushed and green on
Test (run 52269190355), Cross-Platform Validation (52269190341) and Specrew CI (52269190361). The preflight passed
all 22 lanes at 10,262.1 s, the reviewer ran from 14:53:35 to 15:05:38 local, and the run was terminal at
10,986.7 s: completion complete, currentness current, verdict findings, target digest `3be6a60d5`, 1 of 4 rounds
used.

| ID | Location | Finding | Outcome |
| --- | --- | --- | --- |
| `finding-61bb9816e5aade2e` (major) | `review-signoff-evidence-gate.ps1:1495` | A finding disposition written with no message from the human released the sign-off | Fixed, red first, as the review's own work on T006 (DRIFT-049) |
| `finding-c29032ccadd66368` (major) | `sync-boundary-state.ps1:1057` | The put-back of a refused sync overwrote an edit saved while the sync ran | Fixed for the whole run of the gates, red first, on T002 (DRIFT-049); still open in round 2 in a narrower form |
| `finding-26d63f117f511726` (major) | `review-signoff-evidence-gate.ps1:1143` | With every finding deferred and the files unchanged, the round's budget stop still held the sign-off | Fixed, red first, on T006 (DRIFT-049) |
| `finding-3694896f490a6f61` (minor) | `signoff-gate-wiring.ps1:199` | The sign-off's preflight-only run writes authority journal lines when a partial-coverage line exists | Not fixed; about 0.25 points; a follow-up for the maintainer |
| `finding-1d7e2fa15cfd81e3` (minor) | `HumanAuthorityStore.ps1:4188` | A conversation file that cannot be opened is read as one that is gone (T026) | Not fixed; about 0.5 points; a follow-up for the maintainer |

Each was read against the code and is real.

| Finding | Status | Red | Fix | Resolved by |
| --- | --- | --- | --- | --- |
| `finding-61bb9816e5aade2e` | fixed | `948eb58d0` (10 of 32) | `8f8212441` (32 of 32) | round 2 |
| `finding-26d63f117f511726` | fixed | `4a4821c5f` (3 of 39 and 5 of 34) | `d592466a6` (39 of 39 and 34 of 34) | round 2 |
| `finding-c29032ccadd66368` | fixed in part | `c0875e3dc` (4 of 40) | `32bc6d75c` (41 of 41) | still open in round 2; deferred (Gap Ledger) |

The round also showed that a typed stop line was applied by the review command and by nothing else. The maintainer
decided the same afternoon that the review stop says what applies a line and that the sign-off applies stored lines
itself; with two more decisions these became T027 to T030, built before round 2 and read by it (DRIFT-050,
DRIFT-051). The review's fixes are the review's own work, with no task and no points.

## Round 2

Run `run-20261228-183657975-2e693bbe`, launched at 20:36:57 local on 2026-12-28 with
`--live --host codex --design-context-ref docs/review-scope/207-i002-round-2.md --timeout-seconds 3600`, on
`aa12c458f`, pushed and green on Test (run 52347728408), Cross-Platform Validation (52347728337) and Specrew CI
(52347728411). The preflight passed all 23 lanes at 10,410.5 s, the reviewer ran from 23:31:26 to 23:38:30 local,
and the run was terminal at 10,835.4 s: completion complete, currentness current, validation valid, verdict
findings, target digest `68ace3047`, 2 of 4 rounds used. No typed line was asked at any point, and the round wrote no
stop of its own, because the budget was not spent.

| Finding | Round 2's reading |
| --- | --- |
| `finding-61bb9816e5aade2e` (major) | resolved |
| `finding-26d63f117f511726` (major) | resolved |
| `finding-c29032ccadd66368` (major) | still open, at `sync-boundary-state.ps1:1057` |
| New findings | none |

The reviewer traced seven points: the stored typed lines and the typed-disposition test, the verdict packet decision,
the put-back of a refused sync, the sign-off's typed lines with the question stop they answer (T028), the stop's two
sentences against the landing order (T027), the gap rule (T029) and the item deferral (T030). It raised nothing on
six of them. The two minor findings of round 1 are not in round 2's list of resolutions and stay as round 1 left them.

**The finding still open.** Round 1's fix learns what the sync wrote by reading both copies of a file before the
write and again after it, and takes every difference for the sync's own write. A save by something else that lands
between those two reads, in a file the sync did not write, is taken for the sync's write, and a later refusal of the
same sync puts the old content back over it. Before the fix the window was the whole run of the gates; it is now the
length of one mirror write. The crew read the reviewer's case against the code and it holds. A fix is prepared and
tested outside the branch (about 0.5 points) and is not part of this iteration.

## How the Review Ended

- Round 2 was stored complete and current on `aa12c458f`, with one major finding open and two rounds of the budget
  left. The crew fixed nothing and launched nothing after it, by the maintainer's line of 28 Dec: two rounds, then the
  stop.
- The maintainer chose to defer the open finding and typed that choice in this session shortly before 19:15 local on
  29 Dec. No review stop was open then, so nothing was recorded from that message.
- The crew raised a deferral stop with the review command (`--propose-defer`), which launches nothing and spends
  nothing. The first call, from the project's own copy of the command, was refused because this project runs its
  review engine from the pinned copy; the same call from the pinned copy recorded the stop at 19:16 local.
- The maintainer typed the deferral line in this session, and Specrew stored it from the typed text at 21:07:41 local
  on 29 Dec: finding `finding-c29032ccadd66368`, destination "the release after beta45".
- The review sign-off applies the stored line: it closes the finding in the campaign's ledger and writes the decision
  to `.squad\decisions.md`.
- Before anything was committed, the crew rehearsed the sign-off on a copy of the project. There the sync applied the
  line and then refused the ordinary sign-off: round 2's result lists no finding of its own, and the gate takes no
  such result as one that can sign off. The refusal offers the partial sign-off line (DRIFT-052). Which way the
  sign-off is reached is the maintainer's choice; it is recorded in the drift log when it has happened.
- After round 2, only records changed: this file, the drift log, the beta45 release notes and the changelog.

## What This Sign-off Claims, and What It Does Not

- **It claims** two of round 1's three major findings are fixed behind a test that failed first, and round 2 read
  each fix and found it resolved. The table under Round 1 gives the commits.
- **It claims** tasks T001 to T030 are done as the table below records, and the preflight's 23 lanes pass on
  `aa12c458f`, on which all three workflows passed.
- **It does not claim** `finding-c29032ccadd66368` is fixed. Its narrower form is open in beta45, deferred to the
  release after it, and listed in the release notes' known open issues with what to do.
- **It does not claim** the two minor findings are fixed. They are follow-ups for the maintainer's decision.
- **It does not claim** a second reading of T027 to T030 or of round 1's fixes: round 2 was the only round that read
  them.
- **It does not claim** a review of anything after `aa12c458f`. The commits after it change records only.
- **It does not claim** that the ordinary sign-off opens for a review that ends as this one did. It does not: the
  release notes' known open issues say so, and the fix is for the release after.
- **It does not claim** the walk on a real host for the record. The case files of T014 and T025 are committed and were
  walked on earlier heads; the walk on the final head is owed before any tag and is recorded when it has run.
- **It does not claim** that the last check of the ninth and the tenth real-host case passes as committed: both commit
  the review record before the last round and allow no commit after the approval, so their closing governance check
  fails on the record's block. DRIFT-052 gives the reason and the two trial walks that show the one commit which
  makes it pass.

## Follow-ups

Two minor findings of round 1 hold nothing open. Neither is fixed, and each waits for the maintainer's decision; the
reviewer session recommends the release after beta45 for both.

- `finding-3694896f490a6f61`: the sign-off's preflight-only run writes authority journal lines when a
  partial-coverage line exists. About 0.25 points.
- `finding-1d7e2fa15cfd81e3`: a conversation file that cannot be opened is read as one that is gone. About 0.5 points.

## Task Verdicts

| Task | Requirement | Verdict | Notes |
| ---- | ----------- | ------- | ----- |
| T001 | FR-059 | pass | A typed item deferral is recorded east of UTC; the capture and the landing run in each host's real hook order with the zone forced (E221). |
| T002 | FR-060 | pass | A review of an approved iteration starts when the step record names another one, and the refusal names the cause (E220). A refused sync puts back only what it wrote; round 1's finding is fixed and its narrower form is deferred (Gap Ledger). |
| T003 | FR-061 | pass | The hardening deferral line the closeout offers is accepted, and the check asks for no second approval after it (D-8, D-10). |
| T004 | FR-062 | pass | Closed iterations are left out of scoped governance runs; one named explicitly is reported as history (D-5). |
| T005 | FR-063 | pass | The line that ends the review is accepted after a round with a major finding (E219). |
| T006 | FR-064 | pass | With every open finding deferred by typed lines the sign-off is offered, and the preflight-only run reaches the gate (E216); round 1's two findings here are fixed and resolved in round 2. |
| T008 | FR-066 | pass | One decision that names several requirements satisfies the Gap Ledger line of each (D-1). |
| T010 | FR-068, FR-022 | pass | The retro scaffold writes no draft beside an accepted artifact; pending drafts and the seal are not changed source (D-6, E16). |
| T011 | FR-069 | pass | The override-block choice records nothing for a review of an iteration, and the guides say so (E218). |
| T012 | FR-048 | pass | Layer 1 of the walk runs the hook program in each host's order, in CI on every push, with one variant east of UTC. |
| T013 | FR-048 | pass | Each refusal fixed by T001 to T011 has a walk case that starts refused, does what the message says and reaches the next step. |
| T014 | FR-048 | pass | The case files for the real-host driver are committed and were walked (DRIFT-048); the walk for the record on the final head is owed before any tag. |
| T015 | FR-048 | pass | A stored project in an older beta's state is walked by layer 1. |
| T016 | FR-048 | pass | The release text says what beta45 fixes, what to do if beta44 stopped you, and what stays open. |
| T017 | FR-070 | pass | Stored times on the authority and hook path are read as UTC through each load domain's reader; the places are listed (DRIFT-019). |
| T019 | FR-070 | pass | The time tests and layer 1 run east and west of UTC on Windows and Linux; a guard fails a new zone-less parse. |
| T020 | FR-071 | pass | The closeout guidance no longer tells the agent to write a state the closeout gate refuses. |
| T021 | FR-072 | pass | An executing iteration is not failed for a state.md line that no writer writes; a mislabelled line still fails. |
| T022 | FR-073 | pass | `specrew init` goes on without the GitHub command-line tool; a missing required tool still stops it. |
| T023 | FR-074 | pass | On a second feature the line the specify refusal offers works when the spec is already written. |
| T024 | FR-075 | pass | The drift log Specrew scaffolds names no person. |
| T025 | FR-048 | pass | The upgrade walk's case file is committed and was rehearsed; its run for the record on the final head is owed before any tag. |
| T026 | FR-076 | pass | A review round starts when the approval's conversation file is gone, recorded as unverified; a file that is there without the message stays refused. One minor finding is a follow-up. |
| T027 | FR-077 | pass | The review stop says what applies a typed line. Joined after round 1; read by round 2. |
| T028 | FR-078 | pass | The sign-off sync applies the stored typed stop lines before its gate decides. Joined after round 1; read by round 2. |
| T029 | FR-079 | pass | A Gap Ledger line that names a requirement and a finding accepts the typed deferral of either. Joined after round 1; read by round 2. |
| T030 | FR-080 | pass | The typed requirement deferral is accepted when the requirement's tasks are done. Joined after round 1; read by round 2. |

<!--
  Review evidence marker (validator-enforced):
    The line below names the run(s) this record RESTS ON. Only what is named here - and the run named
    by the derived independent-review block - is checked against the review store. Run ids appearing
    anywhere else in this document are treated as NARRATIVE and are never checked, so a retraction may
    name a failed run freely without the record being refused for it.
    Leave it empty when the record rests on no campaign run. Do not name a run you are only discussing.
-->
<!-- SPECREW-REVIEW-EVIDENCE: run-20261228-183657975-2e693bbe -->

<!--
  Gap Ledger schema (validator-enforced):
    EVERY non-empty line MUST be a bullet entry classified with one of two tokens:

      - "fixed-now"  — the gap was repaired during this iteration
      - "deferred"   — the gap is parked with explicit human approval (the approval
                       reference must be recorded in .squad/decisions.md)
    Free-form intro prose between the heading and the bullets is REJECTED by the
    validator (it scans every non-empty line for a classification token).

  When there are no gaps, write ONE line:

    - "No requirement (FR/SC) gaps: all in-scope requirements verified: fixed-now."

-->

## Gap Ledger

- **Round 2, `finding-c29032ccadd66368`** (major, still open in a narrower form): deferred - the release after beta45; the put-back of a refused sync can undo an edit that something else saved during the moment the sync wrote its mirror copies. Deferred by the maintainer's typed line at the review stop of 29 Dec. Decision id `defer-finding-finding-c29032ccadd66368-c99211b9`. DRIFT-052.

## Independence

In plain words, this record's independence rests on:

- **The two Codex rounds, for the heads they read.** The table under Independent review gives each round's head.
  Round 2 is the only round that read round 1's fixes and T027 to T030.
- **The maintainer's typed lines.** The line that allowed two rounds and the deferral were typed by the maintainer and
  stored by Specrew from the typed text.
- **Not on the record itself.** The implementing session (Claude, the code writer) wrote this record, so it adds no
  independence of its own.
