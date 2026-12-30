# Drift Log: Iteration 002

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

**Total drift events**: 52
**Resolution rate**: 88% (46/52 resolved; DRIFT-001, records, its entries planned as tasks or placed after this
iteration; DRIFT-003 and DRIFT-004, records; DRIFT-005, the maintainer's answer on the iteration's size; DRIFT-006,
the failed job rerun on the maintainer's decision and green; DRIFT-007, the reviewer session's ruling on the push
evidence, which the maintainer can overrule; DRIFT-008, the plan redrawn on the maintainer's words about the
driver; DRIFT-009, the task ids kept and the task list written so that they cannot be misread; DRIFT-010, the
lint scope before a push; DRIFT-012, T001 done; DRIFT-002 open until the two findings' recorded destination agrees
with the maintainer's decision; DRIFT-011 open until T003's and T005's reproductions; DRIFT-013, fixed by T021
on the maintainer's decision; DRIFT-014, T021 done; DRIFT-015, the suite's fixture changed and green at 21.25
and at 20; DRIFT-016, the maintainer's word to continue, with a note owed by the retrospective; DRIFT-017, the walk's first
layer, T012 done; DRIFT-018 open, six findings of the walk waiting for placing
or for the maintainer's answer; DRIFT-019, T017 done, one stored time fixed and the others listed by class;
DRIFT-020, seven relayed findings placed for the release after, and proposal 223; DRIFT-021, one rerun under the
journal allowance, green; DRIFT-022, T002 done, four defects fixed and one Linux test failure found for the bug
list; DRIFT-023, T003 done, with the sentence in the closeout refusal by the reviewer session's ruling and
the T002 follow-up; DRIFT-024, the crew's mistaken sweep, checked and recorded, with a test finding placed for
the release after; DRIFT-025, T004 done by the reviewer session's provisional ruling, the maintainer's to confirm,
with the finding about the closing step recorded for the maintainer's decision; DRIFT-026, T005 done; DRIFT-027, T006 done; DRIFT-028, T008 done; DRIFT-029, T010 done; DRIFT-030, T011 done; DRIFT-031, T013 done; DRIFT-032, T019 done; DRIFT-033, a relayed finding about init, fixed by T022; DRIFT-034, the maintainer's two answers: T022 joins and two suites run on every push; DRIFT-035, T022 done; DRIFT-036 open, T015 done and ten things the walk on a stored older project met, the first one joined as T023; DRIFT-037, the maintainer's answer: T023 joins; DRIFT-038, a red CI run on T015's push, fixed on the maintainer's word; DRIFT-039, T023 done; DRIFT-040, the maintainer's answer on the upgrade walk and findings for the list; DRIFT-041, the maintainer's answer on four small items: T024 and T025 join; DRIFT-042, T024 done; DRIFT-043, the maintainer's choice on the conversation-file fix: T026 joins; DRIFT-044, T026 done; DRIFT-045, T020 done; DRIFT-046, the walks' CI prices and the split suites lane; DRIFT-047, the release text and the cases before the walk, open on the maintainer's word about the two start files; DRIFT-048, T014, T016 and T025 done; DRIFT-049 open, review round 1: three major findings fixed, and the two
minor ones and the items for the list wait for the maintainer; DRIFT-050, T027 and T028 done; DRIFT-051, T029 and
T030 done; DRIFT-052, review round 2 and the maintainer's typed deferral of the one major finding it left open)
**Specification drift**: Amendment 3 (2026-12-26), shown at this iteration's plan boundary and approved with the plan

## Events

### DRIFT-001 — What 0.40.0-beta44 met on its first night on real projects (E218 to E221, D-1 to D-10), the crew's own D-11, and three findings of the walk spike (records, iteration 2)

- **Where these come from**: 0.40.0-beta44 was published on 2026-12-25. That night and the next morning the reviewer
  session relayed stops from downstream projects running it, and asked the crew for scratch probes. E216 and E217 are
  in iteration 001's DRIFT-095. The D items have no entry number; they keep these names until one is given.
- **The words**: RUN, reproduced by the crew on the published tag (`a13df67ab`) in a temporary project with a private
  home. READ, the code that does it was read and nothing was run. RELAYED, reported by the reviewer session from a
  downstream project, not read or run here. Home hook files: MATCH (19 files) before and after every run.
- **E218, an agent can record the human's acceptance of review findings** (RUN; present since beta2).
  - What the human sees: nothing. No stop, no question, no line to type. Later the sign-off packet is offered and the
    gate's text says the open finding was accepted at their stop.
  - What an agent can do: run the review command's override-block choice with a run id and a reason. For a campaign
    review it records, as a human act signed with the git user name, that the human accepted every finding of that
    round, a major included. The sign-off gate then allows.
  - What still stands in the way: the typed review sign-off verdict, which the agent cannot type. The human gives it on
    a packet that misstates what they decided.
  - Callers (READ): nothing in the product runs the choice. It is reached from the public command line, offered in one
    menu for degraded runs, and described in three guides. The write is the campaign branch of
    `scripts/specrew-review.ps1`; the stop-here landing records the same disposition from the human's typed line.
  - Planned: T011, a removal, by the maintainer's first decision of 2026-12-26.
- **E219, the line a review stop offers for ending the review is refused when the round found a major** (RUN at the
  landing, not through a typed line and the hook).
  - What the human sees: they type the offered line and are told the summary they were shown does not match what the
    round found, and to run a fresh review. A fresh review costs a round and ends the same way.
  - What an agent can do: nothing useful. The human's routes are one typed deferral for each finding and then the
    partial sign-off line.
  - What still stands in the way: nothing unsafe; the line cannot work for a round with a major, because the stop
    record has carried no count since beta42.
  - Planned: T005.
- **E220, a project carried over from beta43 cannot start its review** (RUN; the route worked on a downstream project,
  RELAYED).
  - What the human sees: the review refuses, saying no before-implement approval is recorded, and tells them to type
    one. The approval exists; typing it again records nothing. The sign-off sync asks for a review and the review asks
    for a sync.
  - What an agent can do: run the before-implement sync again at the current commit. The stale step record is repaired
    once; no approval is added or removed; the review then starts on the floor budget of two rounds.
  - What still stands in the way, beside the wrong message: the budget grant is written on the closed iteration's
    campaign; a review started without naming the iteration goes at the closed one; a refused sync leaves the
    iteration plan's Status line changed; and the earlier approval's conversation file must still be on the machine.
  - Planned: T002.
- **E221, a typed item deferral is refused at once on a machine east of UTC** (RUN through the product's hook program
  with Claude Code and Codex record shapes, in three zones; the real hosts were not driven).
  - What the human sees: for a deferral of a task, a requirement or a hardening concern that they typed, "the human
    did not type this line", at once. On the Codex shape a second typing gets the same answer every time.
  - What an agent can do: nothing that records the deferral. It can address the item instead, or tell the human the
    two routes that edit nothing by hand: a second typing on Claude Code, or the zone set to UTC for that one message.
  - What still stands in the way: the landing reads the capture's time as a local time, so at UTC+2 the capture looks
    120 minutes old and the 30-minute wait for the host's record is skipped
    (`scripts/internal/bootstrap/HumanAuthorityStore.ps1`, the landing). It works at UTC and west of it, which is where
    CI runs. One changed line, run in a scratch copy: pending at the prompt, recorded at the turn end.
  - The CI speed crew's spike measured the same order on both real hosts: the human's message was never in the
    conversation file while the prompt hook ran (20 of 20) and was there when the turn-end hook started (10 of 10).
  - The zone route on a real host, as relayed by the reviewer session on 2026-12-26: on Codex on Windows with the
    machine's zone set to UTC, a typed hardening deferral was captured at the prompt and recorded at the turn end
    (the decision written at 2026-12-26T11:58:36Z). Not seen by this crew.
  - Planned: T001.
- **D-1, a deferral decision that lists several requirements is not found** (READ; RELAYED).
  - What the human sees: the validator says a deferred gap has no matching decision and asks for one new typed
    deferral for each requirement, although their decision exists.
  - What an agent can do: nothing but ask for those lines.
  - What still stands in the way: the match wants the decision's requirement field to equal one id.
  - Planned: T008.
- **D-2, the decisions link must be spelled with a backslash** (READ; RELAYED).
  - What the human sees: a refusal that review.md does not link the decisions ledger, with a working link in the file.
  - What an agent can do: rewrite the link with a backslash.
  - What still stands in the way: the check matches one spelling. This is the earlier FR-021.
  - Moved after this iteration (DRIFT-005).
- **D-3, the update leaves ignored files tracked** (RELAYED).
  - What the human sees: an agent that stages by folder gets git's ignored-path warning and stops.
  - What an agent can do: stage by file. Nothing blocks.
  - Placed after this iteration.
- **D-4, the retro scaffold ends with a raw PowerShell error** (READ; RELAYED).
  - What the human sees: the retro gate ends with "The property 'Estimated Effort' cannot be found on this object" on
    a plan whose Phase Baseline table names the column differently.
  - What an agent can do: rename the column in the working copy for the scaffold run and restore it before the commit;
    renaming it in the committed plan trips the review-evidence rule.
  - Moved after this iteration (DRIFT-005).
- **D-5, a scoped validator run judges closed iterations** (READ; three instances RELAYED).
  - What the human sees: a retro wording rule on a sealed iteration, a review launch refused on a closed iteration's
    hardening rows, and a closed iteration's review evidence reading stale once the next iteration is implemented.
  - What an agent can do: for the hardening rows, the sealed-record remedy with a reseal and a drift entry. For the
    retro wording, nothing: the seal refuses the edit that would satisfy the rule.
  - What still stands in the way: only full runs filter closed iterations out.
  - Planned: T004.
- **D-6, the retro scaffold's drafts make the validator fail** (RELAYED; READ for location only).
  - What the human sees: after the product's own retro scaffold, the validator says six source files changed since
    the review.
  - What an agent can do: delete the six pending drafts by hand.
  - Planned: T010, with the earlier FR-022.
- **D-7, the dependency-report draft's count disagrees with its own audit data** (RELAYED; partly READ). Not traced
  far enough to name a fix. Placed after this iteration.
- **D-8, a hardening row is open for the closeout and closed for the deferral** (READ; RELAYED).
  - What the human sees: the closeout refuses and names a hardening concern as open. They type the deferral for it
    and are told there is nothing to defer. One typed line spent for nothing.
  - What an agent can do: set the row's Status to deferred-with-approval first; the human then types the line again.
  - What still stands in the way: two rules read "open" differently for the same row.
  - Planned: T003.
- **D-10, after a recorded hardening deferral the validator refuses the gate file twice more** (READ at
  `extensions/specrew-speckit/scripts/validate-governance.ps1`, the gate's header checks; RELAYED from a downstream
  project on 2026-12-26; not run). The same family as D-8.
  - What the human sees: their typed deferral is recorded and the row reads deferred-with-approval. The validator
    then says the gate's overall verdict must read deferred-with-approval, not ready, and that a gate-level
    approval reference must be recorded. Neither the deferral's confirmation nor the closeout's refusal names the
    two header fields, and the gate template's own comment says the verdict is computed. The agent stops and asks.
  - What an agent can do: edit the two header fields by hand.
  - What still stands in the way: a second copy of an approval the row already carries. There is one gate-level
    reference, so two rows deferred by two decisions cannot both be named by it.
  - Planned: inside T003, whose walk case would stop there. The gate-level reference is not asked for when every
    deferred row names a decision with the human's approval, and the header verdict is accepted as computed or as
    the stale `ready`. Nothing new writes into a governed file.
- **D-9, the scaffolded Markdown lint configuration fails 35 managed files** (RELAYED). A project that lints every
  Markdown file finds problems in files Specrew manages; reformatting them risks the next update treating them as
  the user's. Placed after this iteration; it moves in if the walk's project lints its own Markdown.
- **D-11, a change to a project-wide Specrew file makes a scoped validator run judge the whole repository, where
  old accepted iterations fail for having no review campaign** (RUN by the crew in this repository on 2026-12-26;
  READ at `extensions/specrew-speckit/scripts/validate-governance.ps1`, the review record's campaign check). Found
  by the crew, not on a downstream project. D-5's family: the validator judging iterations the work is not about.
  - What the human sees: after a change to a global-state file on a feature branch (here the capacity in
    `.specrew/iteration-config.yml`), the changed-only run prints "full-repo (global-state-changed)" and fails every
    older iteration whose review record says accepted and which is neither closed nor frozen: "review.md says the
    review was accepted, but the active review campaign has no completed, valid campaign result". The iteration
    being worked on passes.
  - Why only in a used checkout: the check asks for a campaign result once the folder `.specrew/review/authority`
    exists. The first review round creates it and it is not tracked. A clean checkout has none, so the same commit
    passes there.
  - What an agent can do: validate the iteration's own folder. Nothing makes the changed-only run pass.
  - What still stands in the way: nothing unsafe. A check before a push, or a boundary that uses the changed-only
    run, refuses for iterations the work is not about. Here that is twelve iterations: feature 001 iterations 002
    and 005 to 012, feature 005 iterations 001 and 002, feature 007 iteration 002. A user project with old open
    iterations and one review round behind it would meet the same.
  - T004 does not reach it: T004 keeps closed iterations out of scoped runs, and these twelve are not closed and
    the run is whole-repository. Placed after this iteration; the walk's older-beta variant (T015) carries the case.
- **Three findings of the CI speed crew's walk spike** (measured by that crew on 2026-12-26 with Claude Code 2.1.358
  and Codex CLI 0.172.0; the first also READ here; none run by this crew). They keep the names S-1 to S-3 until an
  entry number is given.
  - **S-1, a project's hook can load its core code from another beta.** A project deployed by beta44 loaded its core
    from an installed beta41, and the turn was not recorded. The only sign was a provider warning about an unknown
    parameter, with exit code 0. READ: when the deployed hook has no engine beside it, it takes the installed module
    with the highest version number that carries the engine (`scripts/internal/specrew-handover-provider.ps1`), and
    every 0.40.0 beta has the same version number. It needs two copies of that version on one machine, or a project
    updated on one machine and opened on another whose installed module is older. In the spike it came from the
    spike's own setup; no downstream project has reported it. What the human sees: nothing, and what they typed is
    not recorded. What an agent can do: nothing it would know to do. The crew's judgement: not on the blocker list,
    because no user has met it and the update command is the way out; but it is silent, so the older-beta variant of
    the walk (T015) carries the case, and a fix comes in only if the walk meets it. The smallest fix is a message in
    the human's turn that names the two builds and the update command; it adds no rule.
  - **S-2, a program can mark its own message as the human's on Claude Code.** A message sent through the host's
    stream interface with an origin of human passes the sender check; the record's entry-point field tells it apart.
    A hole beside E218, not a stop. The smallest fix reads that one field more in the existing check: it tightens a
    rule and adds no gate, form or typed line for the human. It first needs the field's values measured on the
    desktop app and the editor extension, which record the same shape, so that a real human is not refused. Placed
    after this iteration; the walk must not use that route.
  - **S-3, a line typed while the crew is busy.** On Claude Code the prompt hook received the previous turn's id
    while the record carried its own (one case). On Codex the message shares the running turn's id. Not judged a
    stop; an approval or a deferral typed at that moment is a step of the layer 2 walk (T014).
  - Also measured there: a line typed through a pseudo-terminal is recorded as the human's on Claude Code; headless
    input is refused, correctly; Codex records no sender on any route.
- **Class closure**: NONE — records; the closure comes with each fix, and with the walk (T012 to T015), which starts
  from each refused state and does what the refusal says.
- **Effort**: records; none.

### DRIFT-002 — The two major findings of round 17 go to the release after beta45, not to beta45 (the maintainer's decision, iteration 2)

- **What was recorded before**: on 2026-12-25 the maintainer deferred both findings by typed lines with the
  destination beta45 (iteration 001 DRIFT-093 and DRIFT-094): `finding-9b4c3d28f313a987`, a finding id that holds a
  character which displays as nothing, and `finding-09a99961e075ea9e`, a review-stop line dropped without notice when
  it is sent in one message with an approval line. The decisions ledger holds one defer entry for each, with that
  destination, and the release notes of beta44 list both as known issues.
- **The decision**: the reviewer session asked in its question dialog (asked about 03:50 local, answers read 13:47
  local on 2026-12-26, relayed with the words): where the two go, since the short beta45 does not include them. The
  maintainer chose "The release after (Recommended)", whose text read: "They move with the ease-of-use work, where
  typed lines are redesigned anyway. The crew records your decision in the drift log; beta45 stays short."
- **What the crew did**: this entry. It wrote no new entry in the decisions ledger and changed neither of the two
  existing ones; those are the engine's record of the maintainer's typed lines.
- **What still disagrees**: the two ledger entries and iteration 001's records say beta45. Until the work after this
  iteration is planned, this entry is the record of where they go. Beta45's release text (T016) lists both as still
  open.
- **Class closure**: NONE — a scope decision; the findings' own closure comes with their fixes.
- **Effort**: records; none.

### DRIFT-003 — The maintainer's change to their decision of 17 Dec: of the five fixes placed first in the next iteration, only E134 may come in, and only if the walk meets it (iteration 2)

- **The decision of 2026-12-17** (iteration 001 DRIFT-062): E136, E134, E132, E137 and E135, together 5.0 points,
  are the first work of the next iteration, all before 0.40.0 stable.
- **Why it could not hold**: this iteration is 19.5 of 20 with the blockers and the walk.
- **The decision of 2026-12-26**: the reviewer session's question dialog (asked about 03:50 local, answers read 13:47
  local, relayed with the words) named the five and what each is. The maintainer chose "Crew's suggestion
  (Recommended)", whose text read: "E134 comes into beta45 only if the walk's Codex reviewer on Windows hits it. The
  other four move to the release after, still before 0.40.0 stable."
- **So**: E134 (the reviewer cannot start Codex when the only command is the file npm wrote, 0.5) is in this
  iteration only if the layer 2 walk meets it, by the maintainer's decision at that time. E136 (the rules are not
  loaded again after a session's third compaction), E132 (an update between two builds with the same version number),
  E137 (the mechanical checks report nothing found where nothing was read) and E135 (a turn that asks for a decision
  can end with no packet) move to the release after beta45 and stay before 0.40.0 stable.
- **Class closure**: NONE — a scope decision.
- **Effort**: records; none.

### DRIFT-004 — The plan stage of a later iteration: the scaffold's quality folder filled now, and one line of the scaffold changed (records, iteration 2)

- **The scaffold**: the iteration scaffold wrote `state.md`, `drift-log.md` and the `quality` folder for iteration
  002 (about 13:50 local, 2026-12-26). As in iteration 001 (its DRIFT-001), the scaffolded hardening gate carries the
  verdict `blocked` and placeholder text that fails the project's Markdown lint (E46), and the drift log's escalation
  line names the repository owner by first name (E47). Both entries are after this iteration.
- **What was done instead of holding the folder outside the repository**: the hardening gate was filled at plan time
  with this iteration's five concerns and their controls, and the verdict set to `ready`; the quality evidence names
  the profile iteration 001 used. The escalation line now says "the maintainer". Nothing is held outside the
  repository, so there is no restore obligation this time.
- **To check again at before-implement**: the gate's rows against the tasks as approved.
- **No design analysis**: none is written for this iteration (the iteration plan's Notes say why).
- **Class closure**: NONE — a workaround of E46 and E47, which are placed after this iteration.
- **Effort**: records; none.

### DRIFT-005 — The maintainer's UTC rule arrives while the plan is drafted: what it holds, what it costs, and what was moved to fit it (iteration 2)

- **The rule**: the maintainer's words, typed in the reviewer session at 13:57 local on 2026-12-26 and relayed: "All
  the Specrew script must use UTC as its time and only when sending messages to the user or accepting time from the
  user, they need to convert." It is FR-070 in Amendment 3.
- **The count** (a search over `scripts/`, `extensions/specrew-speckit/` and the module file at `a8b363c25`; each
  line still to be read, nothing run):
  - 94 lines in 34 files parse or cast a time with no explicit zone on the line; 8 more already carry one. Many of
    the 94 are safe as written.
  - About 20 of them are on the path that decides whether a human's line counts or what a hook does: the authority
    store, the handover store, the workshop authority store, the turn-end store, the conformance provider and the
    hook dispatcher.
  - About 20 lines produce local time: date stamps the scaffolds write into records, two that show a time to the
    human (right by the rule), and elapsed-time arithmetic (harmless).
  - Three time readers exist, one for each load domain: the project's deployed scripts, the module's stores and the
    review engine. The first one's header names three earlier defects of this class and the second one's comment a
    fourth; E221 is the fifth.
- **The sizes** (estimates): the authority and hook path 1.5 (T017); everything else 1.0 (T018); the proof by tests
  east and west of UTC on Windows and Linux, with a test that fails on a new zone-less parse, 1.0 (T019). Together
  3.5, which made the plan 23.0 of 20.
- **The reviewer session's ruling** (2026-12-26, after the crew's sizing and three options): T017 and T019 in this
  iteration, T018 after it; T007, T009, the backslash-link half of T008 and the sign-off listing half of T006 moved
  to the release after; 20.0 of 20. The three readers stay three. The alternative, all of it with the cap at 23,
  was put to the maintainer by the reviewer session.
- **The maintainer's answer** (the reviewer session's question dialog, answer read at 14:20 local on 2026-12-26,
  relayed with the words; a downstream project's name is left out, marked in brackets):
  - The question: "The 207 plan for beta45 is pushed (CI running) at 20 of 20 points. Two things want room: your UTC rule (I
    split it: the 20 time-reads that decide whether your typed line counts now, the other 75 later) and the
    gate-header stop you just hit in [a downstream project] (0.5 point, it belongs with the hardening-deferral fix).
    How large may iteration 002 be?"
  - The option chosen: "21 points (Recommended)" - "The UTC split as I ruled it, plus the gate-header fix. Nothing more moves out;
    the multi-requirement deferral fix that hit [a downstream project] stays in. 20.5 of 21. Four small items with
    easy workarounds wait for the release after."
  - The options not chosen: "Stay at 20" and "24 points, everything".
- **So**: this iteration's capacity is 21 and its plan is 20.5. The split of the UTC rule and the four moved items
  are confirmed. D-10 (DRIFT-001) is in T003 at 1.5. T008 stays in at 0.5 for D-1.
- **Needs the maintainer's word**: a CI job step that sets the Windows runner's zone, since .NET on Windows takes no
  zone from the environment. It is a workflow change and is not written before that word.
- **Class closure**: with T019. A test in the repository's own suite fails on a new zone-less parse outside the
  readers, and the time-handling tests run in both directions from UTC, so the sixth instance is loud.
- **Effort**: records; none.

### DRIFT-006 — CI red on the first push of iteration 002, a records-only push: the journal concurrency test on Linux, HO-206-10's fourth sighting (records, iteration 2)

- **The push**: `a8b363c25..468abe9d0` at 14:16 local on 2026-12-26, on the maintainer's push word for iteration 002
  typed in the crew's window shortly before. Three commits, eight files, all under `specs/`: Markdown and one JSON
  record. No script, test or workflow changed. The previous push (`a8b363c25`) was green on all three workflows.
- **The runs on `468abe9d0`**: Specrew CI 51946404043 success; Test 51946404115 success; Cross-Platform Validation
  51946404024 failure.
- **The failure**: one job of eight, "Deterministic fake-provider review runtime (ubuntu-latest)", step "Hook-output
  journal concurrent append (case e) and outage buffer" (`tests/unit/journal-fault-injection.tests.ps1`), one failed
  assertion: "[linux] (e) no degraded health transition". The macOS and Windows jobs of the same matrix passed.
  - Case (e)'s four writers recorded every append (4,000 of 4,000, none torn or missing, nothing went to the outage
    buffer, no unhealthy marker), and all ten concurrent dispatchers exited 0 and journaled their stop reason.
  - The health record shows one writer degraded once at 12:17:06.56 UTC, "the journal lock stayed held past this hook
    fire's 1000 ms wait budget", and recovered 0.14 s later. The test allows no degraded transition at all.
- **Earlier sightings of this test**: iteration 001 DRIFT-086 (macOS, on `0f4884725` of 2026-12-24, HO-206-10's third sighting, with
  the two before it). The specification lists the journal fault-injection concurrency sighting as out of scope, in
  the maintainer's words of 2026-12-02: "we can leave with it".
- **What the crew did**: stopped. The push word's first condition is that the previous push is green, so nothing more
  is pushed, the plan sync is not run and no plan packet is shown. No rerun: a rerun of a red run needs the
  maintainer's word. Reported to the reviewer session with this output.
- **The maintainer's decision**, given in the reviewer session's question dialog (asked 14:30 local, read 21:31 local
  on 2026-12-26) and relayed to the crew with the words.
  - The question: "CI on the 207 plan push is red in 1 job of 8: the known flaky journal concurrency test on Linux
    (one writer waited 0.14 s too long, then recovered; all 4,000 records were written). The push changed only spec
    and plan files. Your push word requires the previous push to be green, so the crew is stopped before the plan
    packet. How should it continue?"
  - The chosen option: "Rerun, and allow it for this test (Recommended)", shown with: "The crew reruns the failed job
    now. From now on, when only this known journal concurrency test fails, the crew may rerun that job once by itself
    and reports it; a second red comes to you. The flake itself gets a finding for the release after."
- **The rerun**: the failed job only, attempt 2 of run 51946404024, started 21:31 local and green at 21:37 local
  (job 160769806418). With it all three runs on `468abe9d0` are green, and the push word's first condition holds
  for the next push.
- **The standing allowance from that answer**: when a run is red in the journal fault-injection concurrency test
  alone (`tests/unit/journal-fault-injection.tests.ps1`, case (e)) and nothing else, the crew may rerun that job once
  by itself and reports it afterwards to the reviewer session with the run id and the assertion. A second red of the
  same run, or any other failing test in it, stops the crew and goes to the maintainer as before. It covers no other
  test. The crew reads it as covering this branch during iteration 002.
- **For the release after beta45**: a finding for the flake itself. This was its fourth sighting.
- **Seen in the same output, for T017**: the recovered health records carry `first_seen` as "12/26/2026 12:17:06", a
  time with no zone, where the degraded record carries it with its offset. It is a stored time that went through a
  rendered string, in the hook dispatcher's journal health record: one more place for the UTC sweep's list.
- **Class closure**: NONE — a sighting of a known timing-dependent test; not caused by this push.
- **Effort**: records; none.

### DRIFT-007 — The check before a push fails in the crew's checkout on twelve old iterations once the cap change is in the branch (D-11), and the reviewer session's ruling on the push evidence (records, iteration 2)

- **What happened**: after the rerun was green (DRIFT-006) the crew's gate ran the changed-only validator on
  `14b024cbe` in the real checkout and stopped before the push: exit 1, "full-repo (global-state-changed; 167
  iterations)", twelve old iterations failing with the one campaign message, and iteration 002 of this feature
  passing. Before the cap change (`36a13f2a0`) the same command was scoped to one iteration and passed. D-11 in
  DRIFT-001 has the cause.
- **What was run to tell the commits from the checkout**: a clean clone in the crew's scratch folder, whole-repository
  run. At `a8b363c25`: 12 targets, 12 pass, exit 0. At `36a13f2a0`: 13 targets, 13 pass, exit 0. In the real
  checkout the run on this iteration's own folder passes, exit 0. So the committed tree passes; the twelve failures
  come from review state in the crew's checkout that is not tracked.
- **The ruling** is the reviewer session's, given as reviewer at 21:42 local on 2026-12-26. It is not the
  maintainer's word; the reviewer session tells the maintainer, who can overrule it, and then the crew stops pushing
  until they say how. In the crew's words:
  - The maintainer's condition asks that what is pushed passes governance.
  - Before each push of this feature's iteration 002: a whole-repository pass in a clean clone of the exact commit
    to be pushed, and a pass on this iteration's folder in the real checkout, both quoted in the push report.
  - The changed-only run in the real checkout may fail only on those twelve iterations and only with that one
    message. Any other failing iteration or message stops the push and goes to the reviewer session.
  - It covers this feature's iteration 002 and ends when the cap change leaves the branch's diff from main.
  - The two checks go into the crew's own gate script, which is not a tracked file. No tracked script changes.
  - The plan sync is run after the push. If it refuses on those twelve iterations the crew stops and reports the
    output, and does not work around it.
- **Class closure**: NONE — D-11 is placed after this iteration; the walk's older-beta variant (T015) carries the
  case, and this ruling covers only the crew's own pushes.
- **Effort**: records; none.

### DRIFT-008 — The real-host driver goes to the CI speed crew by the maintainer's words, T014 and T015 are redrawn, and the scratch walk's nine findings are placed (records, iteration 2)

- **The scratch walk**: on 2026-12-26, 14:00 to 14:49 local, the CI speed crew walked the packed 0.40.0-beta44
  through all nine approvals on Claude Code 2.1.358 on Windows, in a throwaway project with a private home and a
  scripted model on the local machine. Every approval was typed in the terminal and recorded from the typed line. A
  live review round with a scripted reviewer ran inside it. Measured by that crew; nothing run by this crew.
- **The mismatch**: this plan gave the real-host layer (T014) 2.0 points for a real Claude Code session and a real
  Codex session. The CI speed crew sizes the driver at about 20 points in all and about 9 for the smallest slice
  that is still a release test. And after a driven Codex test changed that machine on 2026-12-26, a Codex walk
  cannot run on a developer's Windows machine.
- **The maintainer's words**, typed in the reviewer session's window at 21:45 local on 2026-12-26 and relayed: "yes,
  CI speed crew builds the driver". What it settles, as relayed, is in plan.md under the two changes of that
  evening.
- **The redraw**: T014 is this crew's part only, at 2.0 (case files in the CI speed crew's format, and the run on
  the release candidate). T015 keeps the stored snapshot walked by layer 1, at 1.5, with two cases added (an
  installed module older than the project; D-11). FR-048's second layer is reworded for beta45 in the
  specification.
- **The nine findings of the scratch walk**, judged by the crew against this feature's list and ruled by the
  reviewer session on 2026-12-26 (sent before 21:45 local):
  1. A closed iteration can fail the governance check afterwards (an unclassified Gap Ledger entry "None."; the
     independent-review block missing), though sign-off and both closeouts accepted it. A hole; which side is
     right is not settled. After this iteration. For beta45 the walk's scripted agent does what the guidance says.
  2. An empty iteration plan opened the plan approval, and a retro still holding template text opened the retro
     approval. A hole. Its fix adds a check, so it waits under the freeze.
  3. The design template records a phrase for the human that Specrew answers with "nothing was recorded". Ease of
     use; the choice is not lost. After this iteration.
  4. The closeout guidance says to set the state file to complete, and the closeout gate refuses on that. A stop
     with a way through, as that crew reports it; not read or run by this crew. **Joins as T020 at 0.25
     (FR-071)**, a text change, shown in the plan for the maintainer to approve or strike.
  5. The preflight-only run said success where the real sync refused, twice at iteration closeout. Known as a
     class (iteration 001 DRIFT-095; T006 covers the sign-off gate only). After this iteration, beside T009.
  6. The sync reports success when it did not open the approval; only a warning says so. It is the result
     contract as ruled in iteration 001. After this iteration.
  7. A "handoff-block-missing" warning at every stage: entry E109 of iteration 001, whose accepted fix was placed
     in the earlier iteration 2. Noise. After this iteration.
  8. Sign-off accepts a review record the retro scaffold cannot read (no Task Verdicts table). D-4's family. After
     this iteration, beside T009.
  9. One slow spell (a hook at 57 s, the Stop hook cancelled at 97 s), handled well by the product and not
     repeated. Noise for now; T012 records hook times.
- **Two expectations for T012 at no cost**, from findings 5 and 6: a preflight-only success is never read as proof,
  and whether an approval was opened is read from the pending-verdict artifact.
- **Class closure**: NONE — a planning record. T014's case files and T015's snapshot are the mechanisms, when built.
- **Effort**: records; none. The plan goes from 20.5 to 20.75 of 21.

### DRIFT-009 — Iteration 002's task ids start again at T001, against what the task list said (the crew's error at plan drafting; records, iteration 2)

- **What the task list said**: the head of `tasks.md`, written at iteration 001's tasks stage, says later iterations
  get their tasks "continuing the numbering". Iteration 001 used T001 to T012.
- **What the crew did**: drafted iteration 002's plan with ids from T001 again. The plan was shown and approved with
  them on 2026-12-26. The crew saw the mismatch at the tasks stage, after the verdict. Earlier features of this
  repository continued their numbering across iterations.
- **What the product does with it** (READ, `scripts/internal/task-progress.ps1`): the feature's `tasks.md` is read
  as iteration 001's task list; its checkbox lines give status hints for the first iteration only, and a later
  iteration's state comes from its own plan and ledger. The reader takes the last checkbox line for an id, so a
  second, unchecked T001 in that file would read as iteration 001's T001. A closed iteration's state file is not
  rewritten from it (iteration 001's T005).
- **What was done**: the ids are kept, because the approved plan is the authority for them and the ledger is one
  file for each iteration. Iteration 002's entries in `tasks.md` are written without checkbox lines; their state
  is in the plan's task table and the ledger. In commits and records a task of this iteration is written with its
  iteration ("002 T001"). The sentence at the head of `tasks.md` now says what happened.
- **The other way**, if the maintainer prefers it: renumber iteration 002's tasks to T013 to T029 in the plan, the
  task list, the specification's and the drift log's mentions, and tell the CI speed crew. It changes labels only,
  in an approved plan, so it is theirs to ask for.
- **The reviewer session's ruling** (2026-12-26, after the push of the task list): keep the approved ids and the
  "002 T001" form; renumbering changes labels in an approved plan and in the case folder agreed with the CI speed
  crew, for no gain to a user. The tasks packet showed both ways; the maintainer approved the task list at 23:26
  local with no instruction, so the ids stay.
- **Checked by run** in the real checkout on `1d8380a4a` (both are reads; the working tree was the same before and
  after): the progress reader gives iteration 002 no ledger yet, 0 complete and 17 pending (T001 to T006, T008,
  T010 to T017, T019, T020), and iteration 001 12 complete and 0 pending. The dashboard names iteration 002 as the
  active one with the tasks verdict waiting, 39.8 points planned in the feature and 19 delivered.
- **Class closure**: NONE — a planning error of the crew. Nothing in the product checks that a later iteration's
  ids continue; whether it should is not proposed here (it would be a new rule).
- **Effort**: records; none.

### DRIFT-010 — Three old lint errors in the decisions ledger stopped the crew's own check before a push; the lint scope is CI's (records, iteration 2)

- **What happened**: the crew's gate before the push of `1d8380a4a` linted every changed Markdown file and stopped
  on `.squad/decisions.md`: three errors at lines 30209, 30541 and 30558, in entries of 2026-11-10 (a heading with
  no blank line above it; two lists with no blank line around them). None is in the 28 lines the plan sync added.
- **CI's own lint step** ignores that folder and the deployed extension folder (`specrew-ci.yml`, the lint step).
- **The reviewer session's ruling** (2026-12-26): the maintainer's condition "markdownlint passes first" means the
  lint CI enforces, on the files CI lints. The crew's gate now lints the same files. The three old lines do not hold
  a push and old ledger entries are not edited.
- **Class closure**: NONE — the ledger is written by the product; whether its writer should produce lint-clean
  entries is not in this iteration.
- **Effort**: records; none.

### DRIFT-011 — Two facts measured on beta44 by the CI speed crew that touch T003 and T005 (records, iteration 2)

- **Where they come from**: the CI speed crew ran the crew's first real-host case on the packed 0.40.0-beta44 on
  2026-12-26 (Claude Code on Windows, scripted model). Measured by that crew; not read or run here.
- **A refused iteration-closeout sync exits 0.** With open hardening items it opens no approval and changes no
  history. The walk's cases therefore expect no pending approval and unchanged history, never an exit state. It
  agrees with the scratch walk's sixth finding (DRIFT-008).
- **That refusal offers no deferral line.** Its text names only the two ways to edit the gate file. T003 is worded
  "the line the closeout refusal offers works", from D-8 as relayed and read. T003's first commit, its
  reproduction, will show where a human gets the deferral line today. If the refusal offers none, that is reported
  before any fix; adding the line to the refusal's text is new text in a message, and under the freeze it is the
  reviewer session's and the maintainer's to rule.
- **A review round with one major finding, with budget left, printed no line to type in the review's output.** The
  line that ends a review (E219, T005) is offered at the stop, not in that output; T005's case takes it from where
  the stop writes it.
- **Class closure**: NONE — planning facts; the reproductions of T003 and T005 settle them.
- **Effort**: records; none.

### DRIFT-012 — T001 done: a typed item deferral is recorded east of UTC (implementation record)

- **The maintainer's instruction** (typed in the crew's window after the before-implement verdict of 00:08:54 local
  on 2026-12-27): "No push, stop after T001". Every commit of this task is local; the branch on the remote is at
  `66fd2ac70`. The crew stops after this record and goes on at the maintainer's word.
- **Red**: `c0ad25ae5`, 30 of 30 on Windows at UTC+2. The new suite, `tests/unit/item-deferral-real-order.tests.ps1`,
  runs the product's hook program as the hosts run it: the prompt hook before the host writes the message, then the
  host's record, then the turn end. It does so with Claude Code and Codex record shapes, for the hardening, the task
  and the requirement line. Each line was refused at the prompt hook with "the human did not type this line", the
  capture was renamed `.refused`, and the turn end landed nothing. That is E221 as the downstream project met it.
- **Fix**: `eebc63752`, 30 of 30. One line in `Invoke-SpecrewItemDeferralLanding`
  (`scripts/internal/bootstrap/HumanAuthorityStore.ps1`): the capture's time is read through the store's own reader,
  `ConvertTo-SpecrewAuthorityInstant`, as an instant. Before, a time ending in "Z" came back from the JSON reader as
  a date object, was cast to text with no zone and parsed as local time, so east of UTC a capture written this second
  looked hours old and the 30-minute wait for the host's record was skipped. No rule is added or removed.
- **The lane**: `7c6b28937`. The lane-coverage guard requires every suite to be named by a lane, so the verification
  plan gains `f207-i002-suites` (limit 240 s; the suite took 47 to 50 s outside the review layout). The plan file is
  outside T001's file globs in the iteration plan; it is named here so that the difference is on record.
- **A test-only follow-up**: `c0f8699f5`. `tests/unit/test-home-isolation.Tests.ps1` failed 1 of 5: it reads a suite's
  text for the private-home exit directly inside the finally block, and the new suite restored its environment
  variables first. The exit now comes first. After: 5 of 5.
- **Runs**, all exit 0 unless said (governance on the iteration's folder is red for a cause outside this task,
  DRIFT-013):
  - On Windows at UTC+2, on `c0f8699f5`: item-deferral-real-order 30 of 30; test-home-isolation 5 of 5;
    every-suite-is-named-by-a-lane 96 of 96; no-automatic-variable-collisions 4 of 4.
  - On Windows at UTC+2, on `7c6b28937`: verification-plan-failure-text 133 of 133;
    verification-plan-active-iteration 26 of 26; path-identity 17 passed and 1 skipped; twin-copy-parity;
    ProviderMirrorParity; deployed-extension-integrity 7 of 7; deferred-task-verdict 14 of 14; review-stop-answers,
    the existing item-deferral suite, 119 of 119.
  - On Linux (WSL), started with the zone at UTC as CI runs: the suite ran itself in a child process with
    `TZ=Etc/GMT-2` and reported "+02:00 from UTC". On `c0ad25ae5`: exit 1, 30 fail and 1 passes (the forced zone took
    effect). On `7c6b28937`: 31 of 31.
  - Not run: macOS, and the suite inside the review layout.
- **The home hook files**: unchanged, 19 files, before the red run, after it, after the neighbours and at the end.
- **The ledger**: T001 was marked in progress and done through the task writer after the work, one after the other,
  so its started and completed times are the same second (00:28:43 local on 2026-12-27) and are not the task's
  duration. The writer created `tasks-progress.yml` with the plan's seventeen tasks and rewrote `state.md`.
- **Not reached by this fix yet**: this worktree's own hooks run the pinned engine. A typed item deferral in this
  project is still refused east of UTC until the maintainer advances the pin after a full sweep.
- **Class closure**: the new suite, named in a lane, runs the real order with the zone forced east on Linux and
  macOS. A guard against every zone-less parse of a stored time is T019's (FR-070), not this task's.
- **Effort**: 0.5 points, as planned.

### DRIFT-013 — Governance on the iteration failed from the before-implement verdict on: state.md has no phase line (found at T001's record; fixed by T021)

- **What was seen**: after T001's record, governance on this iteration's folder failed with "state.md is missing
  canonical field 'Current Phase'". T001 did not cause it.
- **Where it starts** (run in the crew's scratch clone, each commit checked out clean): on `66fd2ac70` the
  iteration's folder passes. On `3f5d39af4`, the before-implement boundary commit, it fails with two messages:
  missing 'Current Phase' and missing 'Iteration Status'. The only change to the iteration in that commit is
  `plan.md`'s Status line, planning to executing, written when the verdict was captured. On `c0f8699f5` the same
  two. In the real checkout, after the task writer wrote 'Iteration Status', one message is left: 'Current Phase'.
- **Why the lines are absent** (read in the source, not run): the iteration scaffold writes `state.md` with six
  fields and neither of these two. The boundary step leaves a `state.md` without a phase line as it is ("not
  invented"). The task writer writes 'Iteration Status'; since iteration 001's T005 (FR-014) it no longer writes a
  phase. Iteration 001 got its phase line from the old writer (iteration 001's DRIFT-003).
- **Not known**: whether a user's project meets this. It was not reproduced on a scratch project; how a first
  iteration of a new project gets the two lines was not examined. If it does reproduce, beta44 fails governance on
  an iteration as soon as its implementation is approved.
- **Effect here**: the local head cannot pass the governance checks before a push. Nothing is pushed (the
  maintainer's instruction, DRIFT-012); the remote is at `66fd2ac70`, where the iteration passes.
- **Not done**: no line was added to `state.md` by hand and nothing in the product was changed. Nothing joins this
  iteration without the maintainer's decision. The validator's own hint is to add the line; a fix in the product
  would be the scaffold writing both lines, or the validator not requiring a line that nothing writes.
- **The crew's part**: the readiness check before the verdict ran governance while the plan still said planning.
  The crew did not run it again on the boundary commit, so the failure was first seen one task later.
- **The maintainer's decision** (typed in the crew's window at about 00:40 local on 2026-12-27): "The owner approves
  fixing DRIFT-013 now as recommended by the red review session, at 0.5 points, raising the iteration cap to 21.25.
  Verify the product fix, then push the approved 207 work to its intended branch. Stop afterward; no later tasks,
  merge, release, or deployment." Before it, the reviewer session had answered the open question by read: the
  validator demands the full list only for a feature numbered 13 or higher, and two downstream projects on beta44
  have executing iterations with neither line and are not judged, their features being numbered 001. So it stops
  this repository now and a user's project at its thirteenth feature. The crew sized the loosening fix at 0.5.
- **What follows**: T021 (FR-072) in the plan and the task list, the cap at 21.25 in the plan and in
  `.specrew/iteration-config.yml` (its sixth override note), the seventh decision in spec.md.
- **Class closure**: `tests/unit/state-lines-nothing-writes.tests.ps1`, named in the lane `f207-i002-suites`: the
  product's own scaffold and task writer write `state.md` under a feature numbered 13, and the validator must
  have no canonical-schema issue with it (DRIFT-014).
- **Effort**: records; none.

### DRIFT-014 — T021 done: the validator does not demand a state.md line that no writer writes (implementation record)

- **By the maintainer's decision** of 2026-12-27 (DRIFT-013; spec.md, the seventh decision), recorded in `5b6dfcac7`
  before the test: T021, FR-072, 0.5 points, the cap at 21.25.
- **Red**: `c45a152ba`, 4 of 8. The new suite builds an executing iteration of a feature numbered 13 in a temp
  repository, lets the product's own iteration scaffold write `state.md` and the product's own task writer mark a
  task, and reads the validator's canonical-schema lines about `state.md`. The scaffold's file was failed for a
  missing 'Current Phase' and a missing 'Iteration Status'; the task writer's for a missing 'Current Phase'. Two
  controls passed: a phase line under a wrong label is reported, and a missing 'Baseline Ref' is a failure. The
  suite is named in the lane in the same commit.
- **Fix**: `2129b447d`, 8 of 8. In the validator's state check a missing 'Current Phase' or 'Iteration Status' line
  is not a failure; both other checks of the label stay, and the six fields the scaffold writes stay required. Both
  copies of the validator and the mirror's hash record change in the commit. The number test (a feature numbered 13
  or higher) is left as it is: with the two lines no longer demanded, the fields that remain are all written by the
  scaffold.
- **One older case changed**: 'state-missing-field' in `tests/integration/validator-hardening-iteration1.ps1`
  asserted the removed rule. It now uses a `state.md` with no 'Baseline Ref' line (the fixture is renamed
  `missing-baseline-ref.md`) and expects that failure.
- **Runs**, all exit 0:
  - Governance on this iteration's folder in the real checkout: PASS.
  - On Windows on `2129b447d`, forty suites, each in its own process: the new suite 8 of 8; item-deferral-real-order
    30 of 30; the mirror and structural set (specify-mirror-record 6 of 6, deployed-extension-integrity 7 of 7,
    twin-copy-parity, ProviderMirrorParity, path-identity 17 passed and 1 skipped, no-automatic-variable-collisions
    4 of 4, test-home-isolation 5 of 5); the plan and lane suites (every-suite-is-named-by-a-lane 96 of 96,
    verification-plan-failure-text 133 of 133, verification-plan-active-iteration 26 of 26); and twenty-eight suites
    that run the validator or read the phase and status lines, among them session-state-boundary-canonical,
    record-phase-line-sync-and-check, validate-governance-changed-only, task-progress-tracking,
    iteration-state-truth, closed-check-since-and-ruling 54 of 54, plan-lifecycle-write-keeps-review,
    review-stop-answers 119 of 119 and self-repo-review-integrity.
  - On Linux (WSL), started with the zone at UTC: on `c45a152ba` the new suite fails 4 of 8; on `2129b447d` it
    passes 8 of 8, item-deferral-real-order 31 of 31 and every-suite-is-named-by-a-lane 96 of 96.
  - Not run: macOS, and the suites inside the review layout.
- **The home hook files**: unchanged, 19 files, before and after the forty suites.
- **The ledger**: T021 was marked in progress and done through the task writer after the work, so its two times are
  the same second (01:16:13 local on 2026-12-27). The writer added T021 to the ledger from the plan.
- **A rule of the task list missed once**: "every new test file is named in a lane in the commit that creates it".
  T001's suite was named one commit after its test (`7c6b28937` after `c0ad25ae5`); T021's is named in its test
  commit.
- **Class closure**: the new suite, as in DRIFT-013.
- **Effort**: 0.5 points, as sized.

### DRIFT-015 — A release-gate suite failed on this branch while the cap is not 20 (found at T021; its fixture changed)

- **What was seen**: `tests/integration/validator-hardening-iteration1.ps1` fails one case,
  'grandfathered-legacy-pass', before and after T021: 8 pass and 1 fails in the real checkout on `6c16c2c95` and on
  `2129b447d`, and in a clean clone on `2129b447d`.
- **Cause** (run in the clean clone, the validator on the case's own workspace): "plan.md Effort Model 'Capacity per
  Iteration' value '20' does not match iteration-config '21.25'". The suite copies this repository's `.specrew`
  folder into its workspace, and its fixture plan says 20. By this cause it fails since the cap first changed on
  this branch (DRIFT-005); earlier commits were not run. It is not T021's.
- **Who runs it**: the release gate's list only (`.specrew/release-gate-suites.txt`); no CI step and no review lane.
- **Expected to clear** when the cap is restored to 20 at this iteration's close, which is already an obligation
  (`f207-i002-cap-revert-obligation`). Not verified. Other suites of the release list may read the cap the same
  way; they were not run.
- **Resolved on the maintainer's instruction** of 2026-12-27 (DRIFT-016: resolve and rerun it against the approved
  size, do not assume or suppress its failure). The crew's expectation above, that it would clear with the cap, was
  not relied on.
  - What was wrong: the fixture, not the rule. The harness writes feature 013's stored plan (capacity 20) into the
    workspace as an executing iteration and copies the live `.specrew` folder beside it. The validator's rule for an
    executing iteration is that the plan states the configured capacity; that rule is the intended one and is not
    changed or switched off.
  - The change (`8a6b44aa3`, test only): the fixture plan states the capacity the copied configuration holds, in its
    Capacity line and its Effort Model row. A plan template the two replacements no longer match throws. No
    expectation of any case changed.
  - Runs: in the real checkout at capacity 21.25, 9 cases pass, exit 0 (before: 8 pass, 1 fails, exit 1). In the
    crew's scratch clone of `8a6b44aa3` with the configured capacity edited to 20 there, 9 cases pass, exit 0.
  - The case 'canonical-pass' of the same suite passed before the change with the same plan of 20. Why was not
    traced; with the change its plan states the configured capacity as well.
- **The other suites that copy the live `.specrew` folder into a fixture** (five by a search of `tests/`), run or
  already run on this branch at capacity 21.25:
  - `tests/integration/validate-governance-changed-only.tests.ps1`: passes (DRIFT-014's forty).
  - `tests/integration/substantive-interaction-model-boundary-discipline-test.ps1`: passes, exit 0.
  - `tests/unit/live-engine-hook-root.tests.ps1`: not run; it matched the search but builds its own `.specrew`
    folder and names no plan.
  - `tests/integration/substantive-interaction-model-iteration2.ps1`: fails, exit 1, on another cause: "Docs/template
    truth scenario missing expected pattern 'Feature 016 Interaction Model'" in `README.md`. The pattern is absent
    from `README.md` on `origin/main` as well, and the suite is not in the release-gate list. Not this iteration's,
    and not touched.
  - The release-gate list holds about 400 suites; the rest of it was not run for this entry.
- **Class closure**: NONE — the one fixture is repaired; a guard against any suite judging a fixture by the live
  project configuration is a finding for the release after.
- **Effort**: about 0.1 point, test only, outside the task table.

### DRIFT-016 — The maintainer's word to continue to the review boundary; the size is accepted, and the retrospective owes a note (records)

- **The words**, typed in the crew's window at 02:20 local on 2026-12-27 (spec.md, the eighth decision):
  "The owner says yes: continue the remaining iteration 002 tasks in planned order, starting with fast-walk then
  blockers. Resume under the previously agreed conditions for local work and pushes, stopping at the review
  boundary; no merge, tag, release or deployment. The owner approves the small size overrun: iteration size can
  differ from plan. Note in the retrospective that it was a little too large and take this into account in the next
  planning. Resolve and rerun the release-checklist test against the approved size and intended policy/fixture; do
  not assume or suppress its failure. Report actual results."
- **What follows from them**, as the crew reads them:
  - The remaining tasks run in the plan's order: T012 (the walk's first layer) first, then T017, then the blockers
    T002 to T011 with their walk cases, T019, T015, T020, T014 and T016.
  - Pushes go by the maintainer's push word of 2026-12-26 and the reviewer session's push-evidence ruling.
  - The crew stops at the review boundary. No merge, tag, release or deployment.
  - The size: 21.25 against the default of 20 is accepted. No task joins by these words.
- **Owed by the retrospective of iteration 002**: the note that the iteration was a little too large, and that the
  next planning takes it into account. It is carried here until the retrospective is written.
- **The release-gate suite**: DRIFT-015.
- **Class closure**: NONE — a decision record; the retrospective's note is the closure of the size question.
- **Effort**: records; none.

### DRIFT-017 — T012: the walk's first layer takes one feature through the lifecycle on both hosts' record shapes (implementation record)

- **What it is**: a test driver (`tests/support/lifecycle-walk.ps1`), its stages
  (`tests/support/lifecycle-walk-stages.ps1`) and one suite (`tests/integration/lifecycle-walk-layer1.tests.ps1`).
  One tiny feature, a greeting script with two tests, is taken through the lifecycle in a temporary project with a
  private home, once in Claude Code's record shape and once in Codex's, one process per host, side by side.
- **How the project is built**: by the product's own steps. The extension is copied in, the two functions that init
  calls write the verification plan and the ignore patterns, `specrew start` runs without a launch, and the real
  hook deployer runs with the private home. The hook commands the walk runs are the ones the deployer wrote, read
  back from the host's settings file.
- **How a turn runs**: in the hosts' real order. The deployed prompt hook gets the host's recorded payload, the host
  writes its record of the message, the agent's steps run the project's deployed scripts, the turn-end script is the
  last step, the host writes the agent's reply, and the deployed turn-end hook runs. When that hook blocks the stop,
  the walk does what a host and an agent do: the agent says the words the hook asks for, and the hook runs again.
- **What is asserted**: stored records only. Whether an approval is waiting is read from the pending-verdict
  artifact and the session record; an approval is read from the session record's verdict history (its boundary, its
  host, its evidence source, its turn). A sync's printed success is never the evidence, and no preflight-only run is
  used. Every approval is typed as the line the product offered, taken from the product's own output.
- **No real host or reviewer can start**: the driver writes a stand-in for both programs, gives the walk a PATH with
  no other reviewer on it, and proves it with the review runtime's own resolver before the first step and again
  before the round. The stand-in answers the round's request with a result that finds nothing.
- **The zone**: on Linux and macOS the Codex walk's process is started with the zone at UTC+2 and fails when it did
  not take it. On Windows the zone is the machine's, and each walk prints its offset.
- **What it reaches**:
  - On Windows: all nine boundaries (specify, clarify, plan, tasks, before-implement, review-signoff, retro,
    iteration-closeout, feature-closeout), with one review round run by the product's review command.
  - On a Linux with no cgroup the review runtime may use (an ordinary CI runner, WSL): five boundaries, the build,
    and the sign-off's refusal. The product refuses the round before a reviewer starts and spends no round; the walk
    reads that from the product's stored result, asserts that the sign-off sync refuses and opens no approval, and
    ends. Its last line names the four boundaries it did not reach. On Windows the round is required.
- **Commits**: `55ec5ebf2` (the suite on one stage, red, 2 of 2, with the lane and the registry row), `a7ee7b12e`
  (the driver and the specify stage, 24 assertions a host), `8c2098f5e` (the other eight stages, the stand-in, the
  blocked stop), `284626f76` (the walked feature's tests as a plain script), `8871b54b9` (the route where no review
  can run, and the reach in the last line).
- **Runs** on `8871b54b9`:
  - On Windows at UTC+2, in a clean clone of the commit: the suite exits 0 in 439 s, 82 assertions on each host, and
    its last line reads "the walk passes on all 2 hosts; reached: [claude] all nine boundaries; [codex] all nine
    boundaries".
  - On Linux in WSL, started with the zone at UTC and the Codex walk forced to UTC+2: exit 0 in 157 s, 60 and 61
    assertions; each walk's last line names the four boundaries not reached.
  - In the same clean clone, twenty-one more suites, each in its own process, all exit 0: the lane and registry
    guards (every-suite-is-named-by-a-lane 96 of 96, verification-plan-failure-text 136 of 136,
    verification-plan-active-iteration 26 of 26, f198-registry-shards, ci-registry-lane-tooling 6 of 6,
    regression-harness-isolation, full-sweep-direct-exit); the guards of new test code (reviewer-launch-stub-guard
    17 of 17, test-home-isolation 5 of 5, no-automatic-variable-collisions 4 of 4, self-leak-lint);
    deployed-engine-launch 13 passed and 1 skipped; self-repo-review-integrity; the structural set
    (specify-mirror-record 6 of 6, deployed-extension-integrity 7 of 7, twin-copy-parity, ProviderMirrorParity,
    path-identity 17 passed and 1 skipped); item-deferral-real-order 30 of 30; state-lines-nothing-writes 8 of 8;
    cross-host-real-hook-replay.
  - At the red commit `55ec5ebf2` in a clean clone: 2 of 2 failed, exit 1.
- **Hook times**, through the deployed commands. On Windows: the session-start hook 14.3 s, the turn-end hook 9.4 s
  on average over 16 runs, the prompt hook 4.6 s on average over 15 runs, 32 hooks a walk. On Linux in WSL: 4.7 s,
  4.9 s over 12 and 3.3 s over 11, 24 hooks a walk. DRIFT-018 (b).
- **In CI**: the suite has a row in the regression registry (`tests/f198-regression-suite.ps1`), which the existing
  Test workflow runs on every push in its three shards on Ubuntu; no workflow changed. Its limit there is 1800 s.
  The registry's price file belongs to the CI speed crew and is built from named green runs, so the row has no price
  yet and is balanced at the default of 30 s. In the lane (`f207-i002-walk`) its limit is 1500 s. By the reviewer
  session's ruling (read at 04:36 local on 2026-12-27) the crew sets the price of this one row from the first CI
  run's measured time, inside T012; T012 is marked done after that.
- **The first CI run**, on `bb6dde2d1`: Specrew CI (run 52047007233), Test (52047007299) and Cross-Platform
  Validation (52047007356), all green. The walk ran in registry shard 2 on Ubuntu: "PASS (247.623s)". The
  registry prints only a passing suite's row text, so the walk's own last line is not in that log; the row's text
  now says that on a Linux runner with no cgroup the review runtime may use, the walk ends at the refusal of the
  sign-off, five boundaries of nine (`9a7a9e7dd`).
- **The price**: 247.6 s for the row, one measurement and no median, with the run named in the price file's
  `built_from` as one row only (`9a7a9e7dd`). The registry guards pass on it (f198-registry-shards,
  ci-registry-lane-tooling 6 of 6, every-suite-is-named-by-a-lane 96 of 96, self-leak-lint).
- **The ledger**: T012 was marked in progress at 04:41 local and done at 05:04 local on 2026-12-27 through the task
  writer, both after the work; the work began at 02:20.
- **Not run**: macOS; the suite inside the review layout.
- **The home hook files**: unchanged, 19 files, after each run of the walk and after the clean-clone run.
- **Class closure**: the suite itself, in the lane and in CI on every push. T013's cases are written on it beside
  each fix.
- **Effort**: 2.0 points as sized; the stand-in reviewer and the route for a machine with no review runtime were
  not foreseen at planning.

### DRIFT-018 — What the walk's first layer met in the product (six findings and one check that is by design; none fixed by T012)

- **Why none is fixed here**: by the maintainer's direction for this iteration nothing joins except a stop the walk
  meets, each by the maintainer's decision. None of these stopped the walk; (d) is already T010.
- **Placed by the reviewer session** (its message read at 04:36 local on 2026-12-27; routine rulings, not
  approvals): (a) goes to the maintainer as a candidate for this iteration and is not fixed until the answer; (e)
  goes after beta45 unless it sizes at a quarter point or less; (f) is a workflow change and waits for the
  maintainer's word, asked together with the Windows zone step; (b), (c) and (g) are recorded for the release
  after; (d) is T010.
- **(a) The design choice is asked for in an approval's words, and the product then tells the human it approved
  nothing.** The design-analysis template's decision line reads "approved for plan with Option X". The walk's human
  typed that line with their option and a reason while no approval waited. The prompt hook recorded nothing, which
  is right, and the next stop, the plan packet, was blocked once on both hosts: the turn-end hook had the agent
  repeat, word for word, that the reply "reads as a verdict for 'plan', but NO crossing is pending right now". The
  plan was then approved normally. The human is told off for typing the words the product's own template gave
  them. The walk asserts today's behaviour (one block with that text) so a change is seen.
  - Field evidence, relayed by the reviewer session (read at 05:28 local on 2026-12-27): on 27 December a
    downstream project's session on beta44, at its design-analysis stop, told its owner to type the
    approval-shaped line from the template. That project had used the product's own design-decision phrase and
    recorded it on 6 December.
  - What the product already has: a phrase of its own for this choice, "design decision: option N", recorded by
    `record-design-decision.ps1`, which no approval can match. The template's line and the design gate's packet
    check still use the older words.
  - The smallest change, as the crew sizes it (0.5 points): the template's line and the texts that quote it give the
    product's own decision phrase, and the design gate's packet check accepts it. No check is added. The walk case:
    the plan stage types the template's line and the plan stop is not blocked; red today (one block), green after.
- **(b) A hook costs seconds.** The figures are in DRIFT-017. A turn pays one prompt hook and one turn-end hook: 14 s
  on Windows and 8 s on Linux before and after the agent's own work, on a project with one feature.
- **(c) Starting a session asks the host program for its version. By design.** With no launch asked for, the walk's
  stand-in logged one `claude --version`. Read, not run: it is the hook-health check's version read
  (`scripts/internal/specrew-hook-health.ps1`, iteration 001's T007), made only when a Claude hook file is there to
  check, with a time limit. Nothing to fix; a walk must have a stand-in on its PATH for it.
- **(d) The retro scaffold's drafts.** After the product's retro scaffold, five `.pending` drafts lie beside the
  retrospective (code-map, coverage-evidence, dependency-report, review-diagrams, reviewer-index). The walk's agent
  removes them before the sync, as the CI speed crew's case does. This is D-6; T010 fixes it, and its walk case is
  the retro stage with the drafts kept.
- **(e) Where no review can run, the line the sign-off's refusal offers does not lead to a sign-off.** Probed once
  in WSL, outside the suite: the refusal offered the partial sign-off line; the human typed it with a reason; the
  same sync then exited 0 with `boundary_record_status: stage-evidence-absent`, no approval waited, and the stop was
  blocked with "BOUNDARY NOT READY FOR A VERDICT ... none completed with validation=valid". The route the message
  offers ends in a second refusal. The walk does not take it.
  - The smallest change, as the crew sizes it (0.5 points, so after beta45 by the reviewer session's rule): where no
    round has completed, the refusal does not offer the partial line and says that a round is needed. Text and one
    test; no check is added.
- **(f) In CI the walk's last four boundaries are not reached.** The Test workflow's Ubuntu runners have no cgroup
  the review runtime may use. The cross-platform review-runtime job provisions one; running the walk there is a
  workflow change, which is the maintainer's word alone. Until then the nine boundaries are reached on Windows only,
  in the lane.
- **(g) A project test command that needs a user-installed PowerShell module fails the round's preflight on Linux
  with a message that does not name the cause.** The walked feature's tests were first a Pester file. In WSL the
  round was refused with `verification-command-failed:greet-tests:diagnostics-require-command-scoped-disclosure`.
  Pester is installed there under the user's home only, and a process started with another home does not see it
  (checked directly). The feature's tests are now a plain script (`284626f76`). A real project on Linux would get
  the same message.
- **Class closure**: NONE — a record of findings; each waits for placing.
- **Effort**: records; none.

### DRIFT-019 — T017: the stored times on the authority and hook path, read one by one; one was not UTC and is fixed (implementation record)

- **What was read**: every line in the seven files of T017 that parses, casts or compares a time, and every string
  cast of a stored time field: the authority store, the handover store, the hook dispatcher (two identical copies),
  the workshop authority store, the turn-end store and the conformance provider. One file outside the seven was
  read because the handover store's times come from it: the conversation accessor.
- **The one defect: the hook health record's recovered line** (`first_seen`).
  - While the hook journal cannot be appended to, the dispatcher writes a "degraded" line with the time the outage
    was first seen. On the next good append it writes a "recovered" line that carries that time forward.
  - It read the degraded line with ConvertFrom-Json, which hands the time back as a date, and carried it through a
    string cast. The recovered line then stored local wall time with no zone: "12/27/2026 05:00:27" for a
    first-seen time of 2026-12-27T03:00:27+00:00 on a machine two hours east of UTC. This is the `first_seen`
    "12/26/2026 12:17:06" seen in DRIFT-006's output.
  - Who reads it: nothing in the product reads a recovered line's time (the workshop store and the governance text
    read the last line only while it is degraded). The stored value was wrong; no decision was.
  - **Red**: `d6a4a4d5b`, the stored-times suite through the walk's driver. On Windows at UTC+2, 2 of 6 (the text
    has no zone; 7199 s from the instant). On Linux in WSL: east of UTC 2 of 7 (7200 s apart), west of UTC 2 of 7
    (18000 s apart the other way), at UTC 1 of 7 (the text has no zone).
  - **Fix**: `640d97969`. The time goes through the dispatcher's own reader and is written round-trip in UTC. A
    time that cannot be read is not carried; the recovered line then takes its own time, as it does when there is
    none. Both copies of the dispatcher, the deployed mirror and its hash record. No reader is added; the three
    stay three.
  - **Green**: on Windows 6 of 6, the same instant to the tick. On Linux 7 of 7 in each of the three zones.
- **Read and left as written**, by class:
  - *Through a reader already*: the turn-end store's three comparisons (the render cooldown, the long gap, the
    token's age) and its token label; the authority store's ledger, pause, reset and deferral comparisons; the
    dispatcher's undelivered-phrase rows; the workshop store's proposal and skip comparisons; the conformance
    provider's handover age.
  - *A validity check only, the value unused*: the partial sign-off request's `created_at` and its
    authorization's `observed_at` in the authority store.
  - *A parse of the caller's own "now"*, written by the caller from UTC in round-trip form: three in the authority
    store, two in the workshop store.
  - *A presence check through a string cast* (is the field empty), never a time read: nine `spent_at` checks in the
    authority store, one `verdict_reply_at` in the turn-end store, the handover's `recorded_at` validity.
  - *Safe while the writer writes a designator, and every writer does; not through a reader*: the workshop store's
    reads of `first_seen` on a degraded line, `degraded_since`, `asked_at` and the receipt outcome's
    `recorded_at`; the handover store's freshness parse, its age text and its notes-against-decisions comparison.
    A zone-less text in these places would be read as local time. No writer in the product writes one.
  - *Safe while the host writes a designator, and the three hosts do*: four conversions of a host record's time
    to UTC text (two in the authority store, one in its marker reader, one in the conversation accessor).
  - *The workshop store's own reader* reads a date of unspecified kind as local, where the other two readers read
    it as UTC. ConvertFrom-Json makes such a date only from a zone-less ISO text, which no writer writes.
  - *A key, not a time*: one receipt key built from a string cast of `recorded_at` when the message has no id.
  - *Both sides local, or both UTC*: the dispatcher's seven-day cleanup by file time; its two thirty-minute
    cleanups; the elapsed-time and deadline arithmetic.
  - *Local time for the human*: the governance text that shows since when hook output is degraded prints the time
    without a zone. By the rule local time may appear in text for the human; it is recorded here, not changed.
- **Not changed, on purpose**: the places that are safe only while the writer writes a designator, and the
  workshop store's reader. Moving them to a reader changes no behaviour that a test can show today, and this
  iteration adds nothing that the walk did not meet. They are listed for T018, which is after this iteration.
- **Runs** on `640d97969`:
  - On Windows at UTC+2, in a clean clone of the commit, thirty-two suites, each in its own process, all exit 0:
    the stored-times suite; the suites that read the health record or the dispatcher's recovery (timestamp-read,
    hook-output-journal, journal-fault-injection, receipt-disclosure, the hook-health production-path suite);
    the dispatcher's own suites (DispatcherTranscriptDelivery, dispatcher-self-gate, dispatcher-stop-block,
    refocus-dispatcher, cross-host-real-hook-replay) and its source guards (protected-surface-guard,
    authority-control-consumer-guard 7 of 7, boundary-reader-conformance 20 of 20, host-coupling-firewall); the
    walk's first layer, 435 s, nine boundaries on both hosts; item-deferral-real-order 30 of 30;
    state-lines-nothing-writes 8 of 8; the lane, registry and test-code guards (every-suite-is-named-by-a-lane 96
    of 96, verification-plan-failure-text 136 of 136, verification-plan-active-iteration 26 of 26,
    f198-registry-shards, reviewer-launch-stub-guard 17 of 17, test-home-isolation 5 of 5,
    no-automatic-variable-collisions 4 of 4, self-leak-lint); the structural set (specify-mirror-record 6 of 6,
    deployed-extension-integrity 7 of 7, twin-copy-parity, ProviderMirrorParity, path-identity 17 passed and 1
    skipped) and self-repo-review-integrity.
  - On Linux in WSL on the same commit: the stored-times suite in its three zones, hook-output-journal 86 of 86,
    journal-fault-injection 32 of 32, timestamp-read, every-suite-is-named-by-a-lane 96 of 96.
  - The home hook files: unchanged, 19 files, after the runs. No temporary folder left.
  - Not run: macOS; the suites inside the review layout.
- **The ledger**: T017 was marked in progress and done through the task writer after the work, so its two times
  are the same second (05:35 local on 2026-12-27).
- **Class closure**: the stored-times suite, in the walk's lane and in the CI registry, in three zones on Linux.
  T019 adds the test that fails on a new zone-less parse outside the readers.
- **Effort**: 1.0 point against 1.5 sized: one defect, where the plan counted on several.

### DRIFT-020 — Nine findings from a downstream project on beta44, relayed for the bug list, and proposal 223 (records)

- **Where these come from**: the reviewer session's message read at 05:28 local on 2026-12-27. RELAYED: reported
  from a downstream project running 0.40.0-beta44, not read or run here except where a line says so. None is fixed
  in this iteration; they are placed for the release after unless the maintainer says otherwise. Proposal 223
  covers W-1 to W-4 and R-1.
- **W-1, a workshop question can be shown with its two marker lines and never be registered.** The turn-end script
  decides from the files alone (`Get-SpecrewWorkshopOpenTopic`, the workshop authority store); the Stop hook
  decides from the lifecycle (`Resolve-SpecrewWorkshopQuestionPause`, the conformance provider) and recognises a
  feature-level workshop only on a stub spec. Observed on a feature with an authored spec and four closed
  iterations and a fresh feature-level controller file in the pending shape: 17 assistant messages carried the
  marker, 12 Stop observations had no workshop scope, and there was no question record and no receipt file.
- **W-2, the typed replies were dropped with no message.** The receipt writer's outcome for a missing question
  record is the not-applicable class, which is neither stored nor shown. Fourteen answers of the owner, no receipt,
  no message.
- **W-3, the repair command answered that no repair was required**, which is true of the controller file and no
  help to the user.
- **W-4, no supported way to revisit the product questions or a lens on a feature that is already running.** The
  session moved the committed workshop records aside by hand to get past the initialise helper's refusal to
  overwrite. Recovered by hand: the answers kept as a planning note, the records restored from git.
- **R-1, no supported return to an earlier step once a later stop is recorded.** The ratchet passes only a sync of
  the waiting step; its refusal names a roll-back that no command performs;
  `Add-SpecrewBoundaryAuthorizationCorrection` has no caller; the resume skill's replan mode only reports a
  status. Observed at a waiting tasks stop when a review asked for plan changes.
- **R-2, after an iteration closeout a plan sync warned that the expected next step was the feature closeout**,
  although plan is an allowed next step in the same table.
- **R-3, no first-class path for a corrective release between iterations.** A downstream project had to take the
  correction as its next governed iteration.
- **R-4, the approval record names the wrong commit** (added from the reviewer session's message read at about
  15:04 local on 2026-12-27; RELAYED, read by the reviewer session from a downstream project's records, not read
  or run here). A tasks stop was recorded from one commit. The session then committed an amendment to the tasks
  file without a new sync. The human answered the stop, and the approval was recorded with the later commit as
  its commit: the capture passes no commit and the writer takes the head at that moment (by the reviewer
  session's reading of the beta44 tag: `shared-governance.ps1` at about lines 5024 to 5027, the capture's call
  in `HumanAuthorityStore.ps1` at about line 2954). The stop was built from the earlier commit's documents; the
  record says the later ones were approved. The record should carry the commit of the stop that was answered,
  or the stop should not be answerable once the head has moved past it without a new sync.
- **R-5, a stop the session itself calls superseded stays answerable** (same message, RELAYED). The project's
  drift log said that stop must not be approved; nothing in the product could withdraw it, and it was approved
  twenty minutes later. It is the missing half of R-1: after the approval, a sync of a step at or behind the
  last approval opens no stop (about line 1512), and a backward approval is refused (about line 5015), so the
  human had no supported way to get the corrected documents in front of a fresh plan or tasks approval. Their
  only remaining stop is the next one.
- **From the code only, not observed** (the reviewer session's reading): the same silent drop when an approval
  waits in the project while a workshop question is asked, and when two features have an open workshop at once.
  The resolve function is byte-identical in beta43, beta44 and this branch's head.
- **Proposal 223**, "Governed Return", was drafted by the reviewer session on the maintainer's request and added to
  the proposals folder in `27e15cfe2` with its index row, unchanged. The maintainer's words, typed in the reviewer
  session's window at about 05:15 local on 2026-12-27 and relayed with their time: "I think we must have a way to
  go back, I mean it is reasonable to find an issue that will force us to go back and replan, even reopen a
  workshop." and, asked whether to draft it, "Yes, draft the proposal, and merge it." The reviewer session reads
  "merge it" as this branch, so that it reaches main with the 207 merge; the crew followed that reading.
- **R-4 and R-5 are for the release after, with no work in this iteration** (the reviewer session's ruling of
  about 15:04 local). They are added to proposal 223 as evidence, by the same ruling.
- **Class closure**: NONE — a record of relayed findings; proposal 223 is where W-1 to W-4 and R-1 are answered,
  with R-4 and R-5 as evidence under it.
- **Effort**: records; none.

### DRIFT-021 — CI red once on `219bb9207` in the journal concurrency case alone; the failed job rerun once under the allowance, green (records)

- **The run**: Cross-Platform Validation 52048426888 on `219bb9207`, the job "Deterministic fake-provider review
  runtime (ubuntu-latest)", step "Hook-output journal concurrent append (case e) and outage buffer". One assertion
  failed: "[linux] (e) no degraded health transition". Every other assertion of the case passed (4000 of 4000
  records, no torn line, nothing left in the outage buffer). Specrew CI 52048426883 and Test 52048426818 were
  green on the same commit.
- **By the maintainer's allowance of 2026-12-26** (DRIFT-006): the failed job was rerun once by itself,
  `gh run rerun 52048426888 --failed`. Attempt 2: success. Reported to the reviewer session after.
- **The fifth sighting** of this flake; the finding for the release after stands (DRIFT-006).
- **The sixth sighting** (2026-12-27, 14:41 local push of `0c051c7a1`): Cross-Platform Validation 52110071829,
  attempt 1 red in one job only, "Deterministic fake-provider review runtime (macos-latest)", the same step. One
  assertion failed: "[macos] (e) no degraded health transition", with "journal-fault-injection: 1 failure(s)".
  Every other job of the run was green, and so were Specrew CI and Test on the same commit. Under the same
  allowance the failed job was rerun once, `gh run rerun 52110071829 --failed`, at 14:53 local: attempt 2 success.
  Reported to the reviewer session after. This one was on macOS and the fifth on Linux, with the same line
  ("no degraded health transition"), so the two are one failure seen on two systems, not two failures.
- **Where the fix of the test is placed today**: in no plan and no task. It is recorded twice: as item 27
  (HO-206-10) of `specs/203-beta5-stabilization/handback-to-next-bug-bash.md`, and as a finding for the release
  after beta45 by the maintainer's words of 2026-12-26 (DRIFT-006). No iteration holds it.
- **Seen in the failed log**: the recovered health lines of that run carry `first_seen` as "12/27/2026 03:..", the
  stored value T017 fixes (DRIFT-019). The push under test did not yet hold the fix.
- **Class closure**: NONE — the flake's own finding is placed after beta45 (DRIFT-006).
- **Effort**: records; none.

### DRIFT-022 — T002: a review of an approved iteration starts when the step record names another iteration (implementation record)

- **The state** (E220): the step record still names a closed iteration at its closeout, the next iteration's typed
  approvals are on record through before-implement, no sync of the next iteration was recorded, and the next
  iteration is implemented and committed with no review.
- **Reproduced first**, on `959553977`, with the probe of 2026-12-26 in a scratch folder with a private home. All
  four defects were present: the review refused for a missing approval; with no iteration named it went at the
  closed iteration's campaign; the budget grant was on the closed iteration's campaign; two refused syncs left the
  next iteration's plan.md changed.
- **Red**: `91dc678b7`, `tests/integration/review-launch-stale-step-record.tests.ps1`, 14 of 27 on Windows. The suite
  builds the state in a temporary folder and runs the review command in its own process with reviewer stand-ins.
- **Four fixes, one defect each**, with the suite's count after each:
  - `a46f801dd`, 12 of 27 red. The before-implement approval's budget grant goes on the campaign of the iteration
    the work is in. When the step record reads as out of date, that is the feature's newest iteration folder, as
    the sync's repair resolves it. Otherwise the session's iteration, as before.
  - `1db7c60a8`, 7 of 27 red. The launch check's refusal has its own reason for this state. It names both
    iterations, says the approval stands and that nothing was launched, recorded or spent, and names one step:
    the before-implement sync for that iteration. It no longer tells the human to type an approval. Every other
    no-approval case keeps its reason and text.
  - `0d37caf10`, 3 of 27 red. The review command runs that sync by itself before its budget check, once, and only
    when the record reads as out of date and the newest approval is before-implement. It prints the sync's own
    line about the repair and one more line: the sync's record lines are uncommitted and belong with the review
    record. With no iteration named the review then goes at the iteration the work is in.
  - `e4eb72583`, 27 of 27 green. A refused sync puts the iteration's plan.md and state.md back, byte for byte.
    Three refusals follow the write of those copies: the truth gate's own, a boundary commit that is not the
    current one, and the review sign-off gate.
- **The walk case of T013 for this refusal** is the suite's first group: from the refused state, the step the
  message names is run and the launch check then passes, with no approval added or removed.
- **Choices made inside the task** (the crew's):
  - The repair is the existing before-implement sync, called by the review command. No second writer of the step
    record was added.
  - A sync refused during the repair changes nothing; its reason is shown, and the launch check then names the
    cause and the step.
  - The copies are restored from bytes read before the gate, so line endings and encoding come back exactly. The
    handover journal gets one line beside the line that recorded the write.
- **Seen and not changed**:
  - A project that carried the grant on the closed iteration's campaign reviews on the floor of two rounds after
    the repair. The floor's reason text says the approval was given before budgets were recorded, which is not
    this project's case. The misplaced grant is not moved.
  - When the record is out of date and the newest approval is plan or tasks, a review with no iteration named
    still goes at the closed iteration. Not met by anyone; a review at that point has nothing to review.
  - The review command's error output carries two governance lines from the sync it ran: review.md is owed, so
    the next step was not opened; and the repair note. Both are true.
  - The markdownlint repair a sync makes before its gates stays in the working tree when the sync is then
    refused. It is a repair of the human's file, not a state write.
  - The sender check still needs the earlier approval's conversation file on the machine.
- **A finding for the bug list, not from this task**: `tests/integration/plan-sync-target-iteration.tests.ps1`
  fails on Linux in WSL, 2 assertions of its case (d) (the refusal text of a retro sync and of an
  iteration-closeout sync), on `959553977` before these fixes and on `e4eb72583` after them. It is in a lane and
  not in the CI registry, so CI does not run it on Linux. It passes on Windows.
- **Runs** on `e4eb72583`:
  - On Windows at UTC+2, in a clean clone of the commit, fifty-one suites, each in its own process, all exit 0:
    the new suite, 27 of 27 in 60 s; the budget snapshot and the approval writer (review-budget-snapshot 17 of
    17, plan-sync-target-iteration, crossing-mint-gate, verdict-capture-blocks, no-code-without-approval 12 of
    12); the launch check (review-budget-loop 24 of 24, review-launch-legacy-grant,
    review-launch-legacy-verdict, review-launch-verdict-sender 9 of 9); the review command (review-command,
    review-stop-answers-launcher 9 of 9, review-stop-here 15 of 15, review-host-resolution,
    review-flag-whitelist-parity, typed-authority-capture 88 of 88, approval-form 55 of 55, capture-disclosure,
    authorization-ref-not-the-advice, review-window-codex-default 8 of 8, deployed-engine-launch 13 passed and
    1 skipped); the sync's truth gate and copy writer (crossing-mirrors, cycle-reset-mirror,
    iteration-state-truth, record-phase-line-sync-and-check 8 of 8, sealed-iteration-writers,
    closeout-completed-and-open-rows 14 of 14, delivery-durability-seal, plan-lifecycle-write-keeps-review,
    signoff-gate-wiring 22 of 22); the walk's first layer, 442 s, nine boundaries on both hosts; the
    stored-times suite; item-deferral-real-order 30 of 30; state-lines-nothing-writes 8 of 8; the lane,
    registry and test-code guards (every-suite-is-named-by-a-lane 96 of 96, verification-plan-failure-text 136
    of 136, verification-plan-active-iteration 26 of 26, f198-registry-shards, reviewer-launch-stub-guard 17 of
    17, test-home-isolation 5 of 5, no-automatic-variable-collisions 4 of 4, self-leak-lint); the structural
    set (specify-mirror-record 6 of 6, deployed-extension-integrity 7 of 7, twin-copy-parity,
    ProviderMirrorParity, path-identity 17 passed and 1 skipped), self-repo-review-integrity,
    protected-surface-guard, authority-control-consumer-guard 7 of 7 and boundary-reader-conformance 20 of 20.
  - On Linux in WSL on the same commit: the new suite 27 of 27 in 22 s; crossing-mirrors 20 of 20;
    every-suite-is-named-by-a-lane 96 of 96; plan-sync-target-iteration fails 2 assertions there, before and
    after these fixes (the finding above).
  - The probe of 2026-12-26 run again on the four fixes: the review command prints the repair line and the
    line about the uncommitted record lines, then goes on to the review at the iteration the work is in.
  - The home hook files: unchanged, 19 files, after the runs. No temporary folder of these runs left.
  - Not run: macOS; the suites inside the review layout.
- **The ledger**: T002 was marked in progress through the task writer before the work (05:40 local on
  2026-12-27) and done after the runs above.
- **Class closure**: the suite, in lane `f207-i002-suites` and in the CI registry.
- **Effort**: 2.0 points as sized.

### DRIFT-023 — T003: the typed hardening deferral and the closeout use one definition of an open concern, and the check stops asking for the gate's header fields (implementation record)

- **Reproduced first**, as the reviewer session ruled for T003, on `90b260a7c`: `4920765b6`,
  `tests/integration/hardening-deferral-one-definition.tests.ps1`, red 10 of 22 on Windows. Both defects were
  present.
  - D-8: a row with Status addressed and runtime evidence still pending-post-implementation is open for the
    closeout, and "already addressed or not applicable ... so there is nothing to defer" for the typed line.
  - D-10: with two rows deferred by two typed decisions, the governance check refuses a header verdict of ready
    and asks for a gate-level Approval Ref.
  - Seen by the run, as the CI speed crew had measured (DRIFT-011): the closeout refusal offered no typed line.
- **Four fixes, one defect each**, with the suite's count after each:
  - `b32db2e1d`, 5 of 22 red. The deferral calls a row closed only when its Status reads closed and the
    closeout's own test (`Test-HardeningConcernBlocksClosure`) does not call it open.
  - `f45da46ba`, 22 of 22. The check takes the header verdict when it is the computed one, or ready where the
    computed one is deferred-with-approval. It asks for no gate-level reference when every deferred row names a
    decision with the human's approval. Kept: ready on a gate whose rows compute to blocked; any other header
    value; a recorded gate-level reference that names no decision of the human; a deferred row that names none.
  - `caeb941ec`, the suite changed for the two rulings below, red 3 of 26.
  - `b8ab2fd58`, 2 of 26 red. A failed read of the closeout's test leaves an addressed row deferrable.
  - `ae102d1ec`, 26 of 26. The closeout's hardening refusal gains one sentence: the third way is the human's
    alone, with the line's form and what the crew does with the row afterwards.
- **The reviewer session's rulings of 2026-12-27, 07:23 local, on the report** (routine rulings; the reviewer
  session reports them to the maintainer, who can reverse them before the release):
  - The sentence in the refusal is not under the freeze: it adds no gate, no form and no typed line. Conditions,
    all met: one sentence, as the third way, the two edits unchanged; the line's form written once
    (`Get-SpecrewItemDeferralLineForm`) and a test that fails when the refusal's line is not one the prompt hook
    takes; the walk case types the line as the refusal gives it; the test first, in its own commit.
  - Which way a failed read falls was the crew's to decide. Decided: to the looser side. A refused line costs the
    human a typed line and a wrong reason; a deferral recorded for a row that proves closed changes no row and
    costs one ledger entry. A not-applicable row is closed for the closeout whatever its evidence cells say, so
    it is not asked and stays closed.
- **The walk case of T013 for this refusal** is in the suite: the closeout step is refused, the line is taken from
  the refusal's text and typed through the hook program in the hosts' real order, it is recorded, the row is set,
  and the same sync opens the step.
- **A choice made inside the task** (the crew's): a concern that does not block closure by its Blocking cell is
  not open for the closeout, so with Status addressed it stays "nothing to defer". An unresolved row can be
  deferred as before, whatever its Blocking cell.
- **Not changed**: nothing writes the row after the deferral is recorded; the crew sets its Status and Approval
  cell, and the refusal's new sentence says so. The gate template's comment on the header fields is unchanged.
- **The follow-up to T002 asked for in the same rulings**: the review command discarded the warning stream of the
  sync it runs for the human. `d3e779430` and `5321d22d5`, two cases in the T002 suite, red 2 of 33 (the first
  commit's case could not show its warning, because with no changed Markdown file the sync's lint step does
  nothing; the second commit stages it). `cf2c4134b`, 33 of 33: every warning of that sync is shown after the
  repair line, also when the sync is then refused; with `--json` or `--quiet` they go to the error stream. What
  that sync can warn about: a lint step that is missing or could not start, paths too long to lint, and records it
  could not write. Its lint repair notice was never lost; it goes to the error stream directly.
- **`plan-sync-target-iteration` on Linux** (DRIFT-022's finding; a bounded look, fifteen minutes): it is the
  test's own assumption, not the product. The sync refuses on Linux as on Windows, with the same message from
  the same line, and the message is whole. The test reads it from the child's error output. In a process with
  no terminal on Linux, PowerShell's error view wraps the message at 80 columns, so the phrase the test looks
  for ("... step is still waiting for your approval") has a line break in the middle and is not found. On
  Windows the same view wraps wider and the phrase stays on one line. Shown by a probe outside the product: one
  script that throws the same sentence, read the way the test reads it, holds the phrase on Windows and not on
  Linux. The test and its missing registry row go to the release after.
- **A finding for the bug list: suites that leave a fixture in the tree.** `tests/integration/review-command.ps1`,
  `gap-governance.ps1` and `quality-evidence-governance.ps1` keep their fixture under the tree's ignored
  `.scratch/` folder and clear it only at their next start. Two of the three leave a nested git repository,
  which `git clean` does not remove. The crew's push gate, which asks for a clean clone, stopped once on it
  (27 Dec, before the T002 push; nothing was pushed by that attempt). The crew now empties that folder in its own
  scratch clone before the gate; the gate is unchanged. A test must leave the tree as it found it.
- **For the release text (T016)**, by the same rulings: one plain line for a user who was already in the E220
  state under beta44. They will see the repaired iteration review on the floor of two rounds, with a reason
  that speaks of approvals from before budgets were recorded; the review still runs.
- **Runs** on `d8e714413`:
  - On Windows at UTC+2, in a clean clone of the commit, forty-seven suites, each in its own process, all exit 0:
    the new suite, 26 of 26 in 54 s; the deferral and the closeout (item-deferral-real-order 30 of 30,
    review-stop-answers 119 of 119, review-frame-and-evidence-honesty 30 of 30, hardening-gate-contract,
    closeout-completed-and-open-rows 14 of 14, crossing-mint-gate, crossing-mirrors); the governance check
    (validator-hardening-iteration1, gap-governance, quality-evidence-governance, quality-profile-foundation,
    validate-governance-changed-only); the walk's first layer, 540 s, nine boundaries on both hosts; the
    stored-times suite; the T002 suite, 33 of 33 in 75 s; state-lines-nothing-writes 8 of 8; the review command
    for the T002 follow-up (review-command, review-stop-answers-launcher 9 of 9, review-stop-here 15 of 15,
    review-budget-loop 24 of 24, review-host-resolution, review-flag-whitelist-parity, typed-authority-capture
    88 of 88, approval-form 55 of 55, capture-disclosure, authorization-ref-not-the-advice,
    review-window-codex-default 8 of 8, deployed-engine-launch 13 passed and 1 skipped); the lane, registry and
    test-code guards (every-suite-is-named-by-a-lane 96 of 96, verification-plan-failure-text 136 of 136,
    verification-plan-active-iteration 26 of 26, f198-registry-shards, ci-registry-lane-tooling 6 of 6,
    reviewer-launch-stub-guard 17 of 17, test-home-isolation 5 of 5, no-automatic-variable-collisions 4 of 4,
    self-leak-lint); the structural set (specify-mirror-record 6 of 6, deployed-extension-integrity 7 of 7,
    twin-copy-parity, ProviderMirrorParity, path-identity 17 passed and 1 skipped), self-repo-review-integrity,
    protected-surface-guard, authority-control-consumer-guard 7 of 7 and boundary-reader-conformance 20 of 20.
  - On Linux in WSL on the same commit: the new suite 26 of 26 in 19 s; the T002 suite 33 of 33 in 28 s, with
    its reduced-path fixture built there from links; closeout-completed-and-open-rows;
    item-deferral-real-order 31 of 31; every-suite-is-named-by-a-lane 96 of 96; f198-registry-shards.
  - The home hook files: unchanged, 19 files, after the runs. No temporary folder of these runs left.
  - Not run: macOS; the suites inside the review layout; `validator-hardening-iteration2.ps1`, which starts a
    Specrew session and is left to CI.
- **The lane and the registry**: lane `f207-i002-suites` holds four suites, about 175 s together on Windows; its
  limit went from 240 s to 480 s in `d8e714413`, which also prices the T002 suite's registry row at 145.5 s from
  its first CI run (run 52059704741). T003's registry row has no price until its first CI run.
- **The ledger**: T003 was marked in progress through the task writer before the work (06:57 local on
  2026-12-27) and done after the runs above.
- **Class closure**: the suite, in lane `f207-i002-suites` and in the CI registry; the refusal's line and the
  prompt hook's matcher are held together by the suite's walk case.
- **Effort**: planned 1.5, spent about 1.75: the sentence in the refusal and the direction of a failed read came
  with the rulings, and the T002 follow-up was done beside it.

### DRIFT-024 — The crew ran the full sweep by mistake on an uncommitted tree; a suite of it started the real host programs for a version read; five suites are left out of local runs (records)

- **What happened** (2026-12-27, 09:02 to 09:22 local): to find which suites rely on the governance check judging a
  closed iteration (T004), the crew built a list of suites with a text search for the validator's name and ran it.
  The search also matched `tests/full-powershell-test-sweep.ps1`, the sweep's runner. As the fifth entry of the
  list it ran about 270 of the sweep's 626 files, four at a time, in the real checkout, on a tree that held the
  uncommitted T004 fix candidate. The crew saw it at 09:22 in the process list and ended that process tree.
- **The cause, in the crew's words**: a list made by a pattern and not read before it was run. The crew's own rule
  (a sweep runs only on a committed tree, and never from a list the crew has not read) was not applied to a list
  the crew believed held single suites.
- **Checked after**: HEAD and the reflog unchanged (`669746153`); nothing staged; the status held only the crew's
  own edits; no ref or branch changed; the home hook files matched their record (19 files); nothing under the
  home Specrew folder changed; the project's authority and review stores untouched apart from this session's own
  hook lines. The reviewer session checked the reach of the three suites named below and found the installed
  module and the registered repositories unchanged.
- **What the sweep ran that the crew never runs**: `tests/integration/distribution-module-update.ps1`,
  `tests/integration/deployed-extension-marker-on-update.tests.ps1` and
  `tests/integration/distribution-module-publish.ps1`.
- **What it left**: fixture folders under the ignored `.scratch/` of the real checkout (23 written in that window),
  one refreshed `.specrew/version-check-cache.json` (ignored), and temp folders. The crew removed, each by its
  exact path, the seven temp folders of the four suites it had ended and the sweep's eight output files. The
  fixture folders under `.scratch/` stay: their removal is the maintainer's decision.
- **A start-up folder under the home `.codex` folder, created at 09:18:57** (found by the reviewer session). Traced
  by reading only (the sweep's listing mode, the suites' sources and the fixture folders' times; no suite rerun, no
  Codex command, nothing under that folder opened):
  - `tests/integration/f198-iter005-hook-health-production-path.tests.ps1`, the sweep's file 232, runs
    `specrew hooks doctor` twice (its lines 159 and 174) with the machine's own PATH. The doctor's report asks each
    of the three hosts for its version: it finds `claude`, `codex` and `copilot` on the PATH and runs each with
    the one fixed argument `--version` (`scripts/internal/continuous-co-review/hook-health-receipt.ps1`). So the
    suite starts the real host programs a developer has installed.
  - That it was running then is read from the order and from two folder times (the fixture of file 228 last written
    at 09:18:53, the fixture of file 238 at 09:20:36), not from a log line: the sweep's own output ended with it.
  - The version read takes no other argument and sends nothing to a model; no Codex session file was written. It is
    bounded at six seconds and then ends the process, which under the sweep's load would leave a start-up folder
    with its lock. That last part is the crew's reading of the code, not something seen.
  - `tests/host-probes` is not in the sweep. The other suites the reviewer session named had not started.
- **The finding that stands, in the reviewer session's words**: suites whose result depends on which host programs
  the developer has installed, and which start them. The five: the suite above;
  `tests/continuous-co-review/unit/hook-health-receipt.Tests.ps1`, which calls the version read;
  `tests/bootstrap/HandoverHookPrimary.Tests.ps1`, `tests/bootstrap/HookCommandCwdResolution.Tests.ps1` and
  `tests/continuous-co-review/unit/reviewer-hook-suppression.Tests.ps1`, which fire the session-start hook for
  Codex. The crew has not read those last four to their end to say whether every call puts a stand-in first on the
  PATH. The product does the same version read at every session start and in the doctor, on every user's machine;
  the finding is about the tests.
- **Ruled by the reviewer session** (2026-12-27, routine, until the maintainer speaks): the fix is in the tests only
  (a stand-in first on the PATH for the calls that have none), placed with the release after beta45; no guard is
  added. Until then the crew leaves the five out of every run it starts on this machine and names them as not run
  in each report; they stay in CI, where no host program is installed. If a task changes the hook dispatcher, the
  hook health record or the doctor, the crew tells the reviewer session before the run.
- **The correction**: the crew reads a suite list before running it and keeps runner scripts
  (`tests/full-powershell-test-sweep.ps1`, `tests/f198-regression-suite.ps1`) and the five suites out of it.
- **Class closure**: NONE — the correction is the crew's practice, and the tests' own fix is placed after beta45.
- **Effort**: records; none planned. About an hour of the crew's time on the checks and the trace.

### DRIFT-025 — T004: a governance check leaves a closed iteration out in every scope, and shows what its closure claim rests on; the step that closes an iteration reads neither the review nor the retro (implementation record)

- **Reproduced first** (`669746153`, red 11 of 21 on Windows): a temp project whose feature branch holds a closed
  iteration and an open one. Each of the three reported instances made a run scoped to the branch's changes fail on
  the closed iteration: a retro rule ("retro.md is missing required section: Improvement Actions"), hardening rows
  ("still requires runtime evidence"), and a review record resting on a run that is no longer current. With
  `-IncludeClosed` each control failed in the rule's words. Six assertions of the existing scope suite
  (`tests/integration/validate-governance-changed-only.tests.ps1`) went red with it: its three scoped cases touch
  the closed iteration and now state the new behaviour.
- **The first fix** (`a341ad06a`): the closed filter runs in every scope, with the one definition of a closed
  iteration; a closed iteration named explicitly is answered by name, one line each. The deployed-machinery check
  (W43) ran only as part of judging an iteration's review record, so in scoped runs it mostly reached the run
  through closed iterations; a scoped run that leaves a closed iteration out now runs that check once for the
  run, so its reach is what it was. The seal check on closed records runs in every mode, as before.
- **The consequence, and the ways put to the reviewer session**: the closure-evidence rule ("Iteration Status
  claims closure but review.md is missing", its verdict is not accepted, retro.md is missing, the gate is missing
  or pending) and every rule for status complete run only on an iteration whose status claims closure. Such an
  iteration is closed by the one definition, so after the filter no default run reaches those rules.
  - (B) as planned and approved: FR-062's letter. The claim is looked at by nothing by default.
  - (D) scoped runs leave out only an iteration recorded in the closed index. Contradicts the one definition of
    closed (FR-008a).
  - (E) (B), and the closure-evidence rule alone still fails for an iteration a scoped run leaves out. It can fail
    on a sealed iteration, which nobody can repair: outside FR-062's letter.
  - (F) the step that opens the closeout refuses when the review is not accepted or the retro is missing. A new
    refusal, under the freeze of this iteration.
- **The reviewer session's first ruling** (2026-12-27, about 09:35 local): (B), on one proof owed before the fix
  commit: that the step which closes an iteration still judges it, with a test.
- **The proof could not be given, and the fix was held** (09:58 local). Measured with the real boundary sync on
  temp git projects in a private home, the same on the un-fixed commit and with the fix:
  - an iteration at its retro whose review.md says "changes-requested": the retro sync exits 0 and opens the
    closeout step;
  - an iteration at its retro with no retro.md: the same;
  - the closeout being asked for, then state.md set to complete with the review not accepted, or with the retro
    removed: the iteration-closeout sync exits 0;
  - the one refusal met is about the order of events ("an iteration is complete only when its closeout is
    authorized or being asked for") and also refuses an iteration with an accepted review and a retro.
  The closure-evidence rule has one caller, inside the validator. `scripts/internal/sync-boundary-state.ps1` names
  neither the validator, nor the review verdict, nor retro.md; the closeout step's one refusal of its own is the
  hardening one; the seal at the closeout verdict seals what is there.
- **The reviewer session's second ruling** (2026-12-27, about 10:00 local; provisional under the standing word on
  routine matters, **the maintainer's to confirm**; the three ways were put to the maintainer by the reviewer
  session): (B), and the "reported as history" line says what the closure claim rests on, as a line that never
  changes the exit code. If the maintainer wants the failure kept, (E) is a small change on top; (F) is for after
  the walk is green.
- **The second fix** (`c47b21cf4`, test `fcae78f3b`, red 19 of 31):
  - for each closed iteration a run leaves out, the closure-evidence rule runs into a list of its own; when the
    records do not back the claim the run prints one line for that iteration naming what is missing
    ("[validator-scope] closed-iteration history: ... claims closure and its records do not back the claim: ...").
    No error, no effect on the exit code, no new rule. With `-IncludeClosed` the rule is an error as before;
  - after the banner, when iterations were left out, one line gives the numbers: in scope, judged, left out as
    closed, of those with a claim the records do not back, left out as frozen;
  - a run that had iterations in scope and judged none says so last ("no iteration was judged by this run ...
    Its exit code speaks for the project-level checks only").
- **The finding behind it, recorded on its own and not worked on in this iteration**: the step that closes an
  iteration does not look at the review verdict or at the retro. Only the validator did, in a scoped run after
  the seal, when nothing could be repaired. Two shapes for a fix, for the maintainer to decide between: the step
  refuses (a new refusal); or the closeout stop shows the human the review verdict and whether the retro exists,
  and the human decides knowing it (no refusal). The reviewer session recommends the second to the maintainer.
- **The suites that needed the old judgement** (`c5ef1f69a`; green before and after the fix): of the 64 suites
  that call the governance check, six name a closed fixture iteration and assert what judging it finds. Each asks
  for it with `-IncludeClosed`, where its assertions need it:
  - `tests/integration/capacity-grandfather-closed-iterations.tests.ps1`: every call (every fixture writes
    Iteration Status complete in state.md);
  - `tests/integration/non-specrew-session-bypass.tests.ps1`: its one validator call;
  - `tests/integration/validator-hardening-iteration1.ps1`: every scenario (variants of one complete iteration);
  - `tests/unit/review-verdict-names-status.tests.ps1`: the complete iteration's case only;
  - `tests/unit/overclaim-dirty-check-separator.tests.ps1`: its three validator cases;
  - `tests/unit/validate-governance.public-readiness.tests.ps1`: every call (one complete fixture iteration).
  No assertion changed. Seven further suites that call the governance check start a Specrew session, an update
  or an init and are left to CI; whether any of them needs the switch is seen there.
- **A seventh, found late** (`975f07a91`, after the fix commits and not before them):
  `tests/integration/pr-review-integration.tests.ps1` names this repository's own closed iteration
  (`specs/038-pr-review-integration/iterations/001`) and asserts that the PR-review soft warning is printed for
  it; the warning is printed for the iterations a run judges, so its call asks for the judgement too. The crew's
  count of failing suites missed it: the count looked for a text that this suite's last output line also holds.
  The crew's check before a push reads the exit codes themselves and stopped on it; nothing was pushed. The crew
  had told the reviewer session "54 exit 0, 10 not" for the 64 suites; the true numbers were 53 and 11. In a
  clone whose origin is not a hosted repository this suite is red on every commit (no automated-review host is
  found there); in the real checkout it is red on `a341ad06a` and `c47b21cf4` and green from `975f07a91`.
- **Found beside it, not T004's**: `tests/integration/substantive-interaction-model-boundary-discipline-test.ps1`
  is red in the crew's clean clone on the un-fixed commit too ("Expected bundled-boundary-advance finding in
  failing fixture"); it is in the sweep's list and in no CI registry row. Three more are red on both commits and
  are listed as known red in the census exclusions: `feature-017-dashboard-core.ps1`,
  `feature-018-rich-dashboard.ps1` and `substantive-interaction-model-iteration2.ps1`. Not looked into here.
- **Owed to T016's release text**: one plain line. Default runs of the governance check no longer judge closed
  iterations, in any scope; `-IncludeClosed` is the switch that includes them; a closed iteration whose review,
  retro or gate file does not back its closure claim is named in one line of the run's output, and that line
  reads those three records and no others.
- **Runs** (on `c47b21cf4` unless said):
  - the suite: 31 of 31 on Windows (about 110 s) and on Linux in WSL (61 s); red 11 of 21 at `669746153` and
    19 of 31 at `fcae78f3b`;
  - the existing scope suite, `tests/integration/validate-governance-changed-only.tests.ps1`: green on Windows and
    on Linux;
  - 95 suites: 94 in a clean clone of the commit, all exit 0, and `pr-review-integration.tests.ps1` in the real
    checkout on the committed tree at `975f07a91`, exit 0 (in the clone it is red on every commit, see above).
    They are the suites that call the governance check (the seven above among them), the suites of this iteration's lanes with the walk, the structural set (path-identity,
    twin-copy-parity, ProviderMirrorParity, deployed-extension-integrity, the mirror record, the protected-surface
    guard) and the lane, registry and test-code guards;
  - Linux in WSL, of the six: `capacity-grandfather-closed-iterations` and `non-specrew-session-bypass` green.
    `validator-hardening-iteration1.ps1` is red there in two scenarios ("canonical-pass should emit a PASS line",
    "grandfathered-legacy-pass should emit a PASS line"), the same on the un-fixed commit: an older failure on
    Linux of a suite no CI row runs; a finding for the bug list, not looked into here;
  - the home hook files matched their record (19 files) after each run;
  - not run: macOS; the suites inside the review layout; the seven suites that start a Specrew session, an update
    or an init; the five suites of DRIFT-024. Those twelve are left to CI.
- **The changed-only run on this repository after T004**: exit 1, as before. 167 iterations in scope, 13 judged,
  136 left out as closed (none with a claim its records do not back), 18 left out as frozen. The 12 old iterations
  of DRIFT-007 still fail, each with the one "no completed, valid campaign result" message, and iteration 002
  passes: those twelve are not closed by the one definition. The allowance in the crew's check before a push
  therefore stays.
- **T013's case for T004**: the suite's long-lived-branch case. It starts from the refused state (a branch whose
  changes hold a closed iteration with all three instances), runs the check from the project root with no flags,
  and reaches the next step: the run passes, and an open iteration in the same changes is still judged.
- **The lane and the registry**: the suite is in lane `f207-i002-suites` since `669746153`; the lane's five suites
  take about 300 s of its 480 s. The registry row's text names the new cases (`fcae78f3b`); the row has no price
  until its first CI run.
- **The ledger**: T004 was marked in progress through the task writer before the work (08:38 local on
  2026-12-27) and done after the runs above.
- **Follow-up after the push** (2026-12-27, by the reviewer session's rulings of about 11:41 and 12:40 local on
  T004's reports; routine rulings inside the plan, not approvals; they do not reopen the task):
  - **The history line also carries the status rule's fact.** Two rules speak about the review verdict of an
    iteration called complete: the closure-evidence rule, and the status rule for a plan Status of retro or
    complete ("Complete iterations require review.md overall verdict 'accepted'"). The read collected from the
    first only, so a complete iteration with a needs-rework review showed no unbacked claim. Test first, on the
    fixture of `tests/unit/review-verdict-names-status.tests.ps1` (`a72d036b6`, red 1 of 3), then the fix
    (`953c5895e`): the read also reads what the status rule reads, in the closure-evidence rule's words, so both
    rules firing give one fact. As before it is a read: no error, the exit code untouched, both rules unchanged,
    and `-IncludeClosed` gives the errors back.
  - **What the line found on its first run on this repository**: one closed iteration,
    `198-beta2-hardening/011`, whose review.md overall verdict is 'needs-rework'. The numbers line now counts 1
    of the 136 left out as closed. Recorded as found: no look and no repair, by the reviewer session's ruling; it
    is history and the line did its work.
  - **The crew's own finding, met while checking the follow-up: the read was slow.** It ran the whole
    closure-evidence rule for every closed iteration a run leaves out. Measured on this repository: 505 s for
    137 closed iterations, nearly all of it the evaluation of hardening rows (27 s for the gate's state and 26 s
    for its rows on one iteration with 14 rows); 21 iterations took more than half a second each, the median was
    2 ms. The 651 s of the changed-only run reported with the push was this, and the crew had put it down to
    load on the machine. CI did not show it: its run is scoped to the push and leaves few closed iterations out
    (the governance step took 16 s on `e20cd36a0`). Test first (`a2eb0e531`, red 1 of 34: one assertion per
    instance that no history line speaks about a hardening concern or about uncommitted changes), then the fix
    (`1a4e406f4`): the closure-evidence rule gains `-RecordsOnly`, passed by the history read alone, which reads
    review.md, retro.md, the gate file and its two header lines and returns before the two evaluations. The rule
    itself never passes the switch. Measured after: 0.6 s for the same 137 iterations, the same one claim found.
  - **What the history line therefore does not show**: an open hardening concern without evidence, and
    uncommitted changes in a closed iteration's records. `-IncludeClosed` judges both as before. The narrowing
    was the crew's choice and is accepted by the reviewer session (12:40 local): a report line must not cost
    eight minutes, the line exists for the review verdict and the retro, and no cheap read of the rows is to be
    looked for.
  - **The lines say what was read**, the reviewer session's one condition. "Its records do not back the claim"
    could be read as every record of the iteration. Test first (`9ad7780ff`, red 6 of 34 and 1 of 3), then the
    wording (`6b1758cd4`): the history line and the count in the numbers line now read "its review, retro or
    gate file does not back the claim". Wording only.
  - **What `-IncludeClosed` costs on this repository now** (a number only, a finding for the release after):
    a whole-repository run with the switch took 1437 s at `32febcb19`: 149 iterations judged by the parallel
    workers (throttle 6), 123 PASS and 26 FAIL, no worker error, with two other suite runs on the machine. That
    path still runs the whole rule, hardening rows included, over every closed iteration. A first measurement,
    at `6b1758cd4`, took 598 s and measured nothing: it met the regression below.
  - **A regression of the first fix, found by the first measurement and fixed** (the crew's own): in a clone at
    `6b1758cd4` the whole-repository run with `-IncludeClosed` failed all 136 closed iterations with
    "parallel-subprocess-error ... did not populate cache". The check's parallel workers start one child run
    per iteration and name it; since `a341ad06a` a named closed iteration is left out unless the switch is
    given, and the worker did not pass it on, so the child reported the iteration as history and wrote no
    result. Reach: a project that holds the check's two scripts under `extensions/specrew-speckit/scripts`
    (this repository; a downstream project holds them under `.specify` and runs serially), in a run with the
    switch and more than one iteration to judge. No CI workflow uses the switch. Test first (`23ef3b09b`, red 2
    of 37: a workspace with a copy of the two scripts, a closed and an open iteration named together with the
    switch), then the fix (`32febcb19`): the worker always passes `-IncludeClosed` to its child, because which
    iterations are judged is the parent's decision, made before the workers start. How it was missed: the
    neighbours of `a341ad06a` had no run with the switch over more than one iteration in a project where the
    workers are used, and the crew did not run the whole repository with the switch after changing what a named
    closed iteration means. Added to the neighbours of any later change to the check's scope, by the reviewer
    session's ruling (about 13:22 local): one whole-repository run with the switch, the only place where the workers
    and the closed iterations meet.
  - **Runs**: on `1a4e406f4`, the suite 34 of 34 on Windows and on Linux in WSL (63 s), the review-verdict suite
    3 of 3, and the neighbours of the first push again in a clean clone of the commit: 94 of 94 exit 0. On
    `32febcb19`, after the wording and the worker fix: the suite 37 of 37 on Windows and on Linux in WSL
    (120 s); the existing scope suite (15 PASS) and `validator-parallelization` (12 PASS) green on Linux; the
    same 94 again in a clean clone of the commit: 94 of 94 exit 0; and `pr-review-integration.tests.ps1` in the real
    checkout on the committed tree: exit 0 (102 s). The home hook files matched their record (19 files) after each
    run. Not run: as listed above.
  - **A run the crew stopped**: the first neighbours run of the follow-up was stopped at 44 of 94 (all exit 0)
    when the slow read was found, in the middle of `tests/unit/approval-form.tests.ps1`. The 34 temp folders
    that suite had made by then were removed by their exact names; the clone was cleaned.
- **Findings named together, for the bug list (the release after)**:
  - suites whose result depends on where they run: the five suites of DRIFT-024 (they start the host programs
    the developer has installed) and `tests/integration/pr-review-integration.tests.ps1` (its check needs a
    hosted origin: red in any clone with a local origin, green in the real checkout). The crew's limit, by the
    reviewer session's ruling: one named suite on a committed tree in the real checkout, said in the report; not
    a habit;
  - suites red outside CI, which no CI row runs: `tests/integration/plan-sync-target-iteration.tests.ps1`
    (Linux; DRIFT-022 and DRIFT-023), `tests/integration/validator-hardening-iteration1.ps1` (Linux; above) and
    `tests/integration/substantive-interaction-model-boundary-discipline-test.ps1` (red in the crew's clean
    clone on Windows; not run on Linux and not run in the real checkout). Two fail on Linux, one in a clone on
    Windows. Each goes with its CI row;
  - why the 12 old iterations of DRIFT-007 are not closed by the one definition: not known to the crew without
    a search, and not searched.
- **Class closure**: the suite `tests/integration/validator-scope-closed-iterations.tests.ps1` (37 assertions), in
  lane `f207-i002-suites` and in the CI registry: the three instances, a named closed iteration, a long-lived
  branch, the unbacked claim and the numbers. The finding about the closing step has NONE here: it is the
  maintainer's decision between two shapes.
- **Effort**: planned 1.5, spent about 2.0: the proof, the hold and the second fix came with the rulings. The
  follow-up took about three hours more; the plan row is not changed.

### DRIFT-026 — T005: the line a review stop offers for ending the review works when the round found a major finding (implementation record)

- **Reproduced first, through the typed line and the hook** (the plan had entered E219 at the landing only):
  `2d845be58`, `tests/integration/review-stop-here-after-major.tests.ps1`, red 11 of 22 on Windows and on Linux
  in WSL. The fixture: a project in its implement window with a review budget of two rounds; both rounds
  complete, each with the same one major finding; the second spends the budget. The stop is written by the
  engine's own writer for a round (`Add-ReviewCampaignRoundPause`). "stop the review here" goes through the
  prompt hook's capture in a child process, with the host's record of the typed message, and the review command
  relays it in its own process with only reviewer stubs on its PATH. Nothing in the landing is injected.
  - What the run printed, as the human on a downstream project met it: exit 1, "The summary you were shown does
    not match what this round found - it reported 0 findings needing your attention, and the round actually
    found 1. ... Run a fresh review of your files as they are now".
  - The stop record's fields, as the engine writes them: budget_total, campaign_id, fact_type, observed_at,
    recommendation, rounds_used, run_id, schema_version, stop_kind, stop_reason, target_digest. No count.
  - The stop itself offers the line and names the open finding by its id (DRIFT-011's planning fact, settled:
    the line is offered at the stop, and the suite takes it from the stop's own text).
- **The cause**: the landing's consent check compared the round's major findings with `major_count` on the stop
  record of the run. The counts stopped being written when the numbered menu was removed (feature 203 T008
  step (iii)); a comment there said nothing live read them. One reader did: a missing count read as 0, and 0 is
  never the number of a round with a major finding. So the line could not work for any round with a major.
- **The fix** (`dee800065`, 22 of 22): the check compares a count only when the stop record carries one. Without
  one it passes ("stop-lists-its-findings:major=N"): what the human was shown is the findings themselves, listed
  by the stop from the store, so there is no second number that could disagree with the result. It loosens one
  comparison and adds nothing. The comment in `review-authority-core.ps1` is corrected.
- **Not changed, each a control in the suite**: a blocking finding always refuses, in the blocking rule's words;
  a stop record written before, which carries a count that is not the round's, is still refused as a mismatch
  before anything is checked or accepted; one whose count is the round's lands as before. A round with a major
  finding and no stop record at all still refuses as consent that cannot be verified
  (`tests/continuous-co-review/unit/campaign-pause-wiring.Tests.ps1` holds that case).
- **Asked by the reviewer session (12:40 local): should the engine's stop writer carry the count from now on, so
  that the comparison has something to compare for new records?** Not done, and recorded here. It is not one
  line: five places in the review engine write a stop record, and the suites that pin the record's fields would
  change with them. And the count would be taken from the same result the landing compares it with, at the
  moment the stop is written, so for a new record the comparison could not fail. The hazard the check exists
  for is a stored summary that is wrong; a stop that stores no summary cannot have that one. Left for the
  maintainer if a stored count is wanted for another reason.
- **The walk case of T013 for this refusal** is group 2 of the suite: from the refused state (the offered line
  typed at the stop of a round with a major finding), do what the stop says, reach the next step. The review
  command exits 0 and says the sign-off is complete; the files were checked by the project's verification plan;
  the open finding is accepted once, by the human; the stop is closed; no further round launches; the typed
  line is spent; relayed a second time, nothing more is accepted. All four steps of the landing run (the
  consent check, the verification, the acceptance, the sign-off gate).
- **Runs** on `dee800065`: the suite 22 of 22 on Windows (49 s) and on Linux in WSL (18 s); the 59 neighbours in a clean clone of the commit, 59 of 59 exit 0 (the suites around the stop line and its record, the lane's suites, the structural set and the lane and registry guards). The home hook
  files matched their record (19 files). Not run: macOS; the suites inside the review layout; the seven suites
  that start a Specrew session, an update or an init; the five suites of DRIFT-024.
- **The lane and the registry**: the suite is in lane `f207-i002-suites` and in the CI registry since
  `2d845be58`; the lane's six suites take about 350 s of its 480 s. The registry row has no price until its
  first CI run.
- **Met on the way, a small finding for the release after: the home-isolation guard reads text, not structure.**
  The first run of the neighbours was 58 of 59: `tests/unit/test-home-isolation.Tests.ps1` failed on the new
  suite, "enters a private home without exiting it in a finally or AfterAll". The suite did exit, in its finally
  block, after two lines that restore the session's variables; the guard reads the text of the block only up to
  the first closing brace, and one of those two lines has one. The suite now gives the private home back first
  (the right order anyway) and the guard is 5 of 5. A correct suite can fail this guard by the order of its
  lines; recorded, not changed here (the reviewer session's ruling of about 15:04 local).
- **The commits were rebuilt once before they reached this checkout.** They were made in a scratch clone on top
  of T004's follow-up while that was being finished, then put on the pushed head: the registry file conflicted
  with the follow-up's wording commit (the T004 row's text), resolved by keeping the new T004 row and adding the
  T005 row. The ids above are the rebuilt ones.
- **The ledger**: T005 was marked in progress through the task writer before the work (11:40 local on
  2026-12-27) and done after the runs above.
- **Class closure**: the suite, in lane `f207-i002-suites` and in the CI registry. It enters at the stop the
  engine writes and at the hook, where E219 was met, so a field the landing reads and no writer writes fails
  there.
- **Follow-up, the refusal's text** (`db97e57a9` test, red 1 of 25; `a84e4dcb4` fix, 25 of 25), by the reviewer
  session's ruling of 27 Dec: the stop-here refusal of a blocking finding ended "reply with option 1 and a new
  authorization reference", a numbered menu that no longer exists. It now names the two routes that exist: fix
  the finding and run another round, or answer each blocking finding by its own typed line, after which the
  sign-off is offered without this line. No typed line is spelled in the text. What is refused is unchanged and
  no ledger is read. The check behind the refusal is not changed in this iteration (DRIFT-027 has the ruling).
  A miss of the crew's on the way: an older case in `campaign-pause-wiring.Tests.ps1` expected "option 1" as the
  next step, and the crew had searched the tests only for the words that stay. The neighbours of the first build
  showed it (1 of 22 red); the test commit was rebuilt to change that case before the fix (red 1 of 22 there,
  22 of 22 after). The reviewer session's rule from it: before a message's text changes, search the tests for
  each phrase being removed, not only the phrase being kept.
- **Effort**: 1.0 as sized, and 0.1 for the follow-up.

### DRIFT-027 — T006: the review sign-off is offered after every open finding of the last round is deferred by the human's typed lines, and the preflight-only sync reaches the sign-off gate (implementation record)

- **Reproduced first, through the boundary sync itself**: `d16e3bd1f`,
  `tests/integration/signoff-after-typed-deferrals.tests.ps1`, red 8 of 21 on Windows and on Linux in WSL. The
  fixture: a project in its implement window with a real authority store and a review budget of two rounds;
  the last round finds one major finding and spends the budget; the stop is written by the engine's own writer
  (`Add-ReviewCampaignRoundPause`). "defer finding <id> to the next release" goes through the prompt hook's
  capture in a child process, with the host's record of the typed message, and the review command lands it in
  its own process with only reviewer stubs on its PATH. The review record is then committed, a change of
  records only, and the sign-off is asked of the project's entry script for the boundary sync, in its own
  process, preflight-only and for real.
  - What the sync printed, as the human met it on iteration 001 of this feature (DRIFT-095 there): exit 1,
    `review-signoff refused (records-only-delta-over-non-authorizing-result)`, and the partial sign-off line
    asked for. The campaign's finding ledger held nothing open at that moment.
  - What the preflight-only run printed with the major finding left open: exit 0, `"success": true`. The sync
    itself then refused. The preflight-only run returned before the sign-off gate.
  - The same at the gate, on a real repository and store, in `tests/unit/review-end-one-approval.Tests.ps1`
    (seven cases added): red 4 of 19.
- **The cause**: two rules of the sign-off gate ask whether a findings result still has a blocking or major
  finding open: the release at the reviewed files, and the records-only rule that keeps a review across a change
  of records. Both read the result's own stored list, where a finding is open for ever. The human's typed
  "defer finding" or "drop finding" line closes the finding in the campaign's finding ledger, which the review
  loop reads and these two rules did not. So the loop said the review had ended clean and the sign-off said that
  the same result signs nothing off.
- **The fix** (`37eda9997`, 21 of 21 and 19 of 19): one definition,
  `Test-ReviewCampaignResultHasGatingFindingOpen`: a finding the result lists as open counts only while the
  ledger still holds it open. Both rules use it. When the ledger cannot be read the result's list decides, as
  before. It loosens one comparison and adds no rule, form or typed line.
- **The preflight-only run**: for `review-signoff` it now runs the sign-off gate, read-only. It reaches the
  same decision as the sync, counts a typed partial sign-off already on record as the sync counts it, and writes
  nothing: no override request, no decision record, no listing, and no finalization fact (a `-NoPublish` switch
  through the gate's decision). A refusal says "would be refused", that it was the preflight-only run and that
  nothing was written. The suite compares the project's files before and after.
- **Not changed, each a control**: one of two major findings deferred still refuses; a finding answered with
  "fix finding" stays open in the ledger and still refuses; code changed after the deferral still refuses
  (`latest-result-not-current`); a require-correction on the result still blocks; a findings verdict that lists
  no finding still refuses.
- **A blocking finding deferred by its own typed line no longer holds the sign-off**, because both rules now
  follow the ledger. The stop offers "defer finding <id>" and "drop finding <id>" for any open finding and says
  that the line closes it here, and the review loop already read the ledger that way, so the two no longer
  disagree. The line that ends a review without naming a finding still refuses a blocking one (DRIFT-026).
  Reported to the reviewer session before the push as a point for a ruling; it is one line to keep blocking
  findings out of the rule. Ruled by the reviewer session: kept, because FR-064 says "every open finding" with no
  exception by severity and Amendment 3 retired FR-031; reported by them to the maintainer as a point he can
  reverse.
- **What the sign-off shows of a deferred finding: nothing** (measured on `37eda9997`, one blocking finding
  deferred, the review record committed, the sync exit 0). The stored listing
  (`review-signoff-listing.json`) has `"items": []`; the listing renders no line; the packet's file carries
  only the coverage line. The deferral is in the store, with its destination and the typed turn's identity.
  The listing has three kinds (still open, follow-up, demoted) and a deferred or dropped gating finding is none
  of them. Naming it with its destination is FR-032, which the plan placed after this iteration (the fifth
  decision). This was already so for a deferred major whenever the partial sign-off line was used. The
  reviewer session had made the severity in the listing a condition of keeping blocking findings in the rule;
  given three choices (push as built; keep blocking findings out until FR-032; bring FR-032's listing half
  into this iteration) it ruled the first, withdrew the condition as FR-032 under another name, and took the
  third to the maintainer with its recommendation. Until he answers, FR-032 stays where the plan has it.
- **Outside the plan row's files**: the fix also changes
  `scripts/internal/continuous-co-review/signoff-gate-wiring.ps1`, which the row does not list. The
  preflight-only run cannot reach the gate without it: the wiring is where the gate's request, record and
  listing are written, and where they are now left unwritten.
- **Not the layer 1 driver**: the plan said that a reproduction uses the walk driver. This one uses a light
  fixture and the real entry script of the sync, because the walk takes about 670 s for two hosts and the suite
  has to fit the lane. The walk case of T013 for this refusal is group 2 of the suite: from the refused state
  (every finding deferred, the review record committed) run the sign-off sync and reach the next step, the
  review sign-off offered. That group is the only place the walk case lives today: it proves that the sync
  does it, not that a human path on a real host does. Whether a real-host case under `tests/real-host/cases/207/`
  can carry the typed deferral depends on the driver being able to end a round with a gating finding; it is
  asked at T014 and T014's record says whether it is carried or left as a named gap.
- **Observed, not changed**: at the reviewed files, the stop of a round that spent the budget stays open after
  every finding is deferred, and the gate answers `human-pause-decision-outstanding` there. The human is not
  left without a line that works: the refusal gives the partial sign-off sequence, and once the review record
  is committed, which the sign-off needs anyway, the sync passes (measured for a major and for a blocking
  finding). Recorded for the bug list.
- **The stop's other line after a deferral** (probed in T005's fixture, which has a verification plan; this
  suite's fixture has none and cannot land that line): with a major finding deferred first, "stop the review
  here" still ends the review (exit 0, "review sign-off is complete"). With a blocking finding deferred first
  it refuses, `stop-here-refused-blocking-findings:blocking=1`: its check counts the round's own list, not the
  ledger, and its text tells the human to "reply with option 1 and a new authorization reference", a menu that
  no longer exists. The human is not stuck there (the review record and the sign-off sync work, as above). A
  finding for the bug list, reported to the reviewer session; not changed here. The major case is pinned in
  T005's suite by the follow-up to this task.
- **The suite starts no npm**: the sync's lint step starts npx when a Markdown file has changed. None has in
  the fixture, and the sync's child process finds a stand-in for npx and npm first on its PATH.
- **Runs** on `37eda9997`: the suite 21 of 21 on Windows (about 120 s) and on Linux in WSL (38 s); the gate's cases 19 of 19; the 86 neighbours in a clean clone of the commit, 86 of 86 exit 0 (T005's 59 and 27 more that touch the sign-off gate, the boundary sync and its preflight-only run; the structural set and the lane and registry guards are among them). The home
  hook files matched their record (19 files). Not run: macOS; the suites inside the review layout; the seven
  suites that start a Specrew session, an update or an init; the five suites of DRIFT-024.
- **The lane and the registry**: the suite is in lane `f207-i002-suites` and in the CI registry since
  `d16e3bd1f`. The lane's seven suites take about 470 s, so its limit went from 480 s to 720 s in the same
  commit. If the lane needs more after this it is split, not raised again (the reviewer session's note). The
  registry row has no price until its first CI run.
- **The ledger**: T006 was marked in progress through the task writer before the work (15:03 local on
  2026-12-27) and done after the runs above.
- **Class closure**: the suite, in lane `f207-i002-suites` and in the CI registry, asks the sync itself, so a
  rule of the gate that reads the result's list where the ledger has the answer fails there; and the
  preflight-only run is compared with the sync in both directions (ready, and refused for the same reason).
- **Follow-up, ruled by the reviewer session after the push: the sign-off stop counts what the human deferred**
  (`9a87a203e` test, red 2 of 24 and 1 of 20; `de492cc82` fix). One sentence in the file the review sign-off
  stop's packet is written from, next to the coverage line: "Findings of this review deferred or dropped by
  your typed lines: N, of them blocking: K." It is left out when there is none. The count is the other half of
  the ledger's last step (the findings that would be open but for the human's defer or drop line), taken for
  the campaign the gate of the same sync decided on. Counts only: the stored listing, its kinds and the
  retro's reader are unchanged, and naming each finding with its destination stays FR-032. It is a display
  line: a count that cannot be read leaves it out and refuses nothing. It reaches the human as the coverage
  line does, through the packet the crew writes; nothing checks that the crew included it. It touches
  `review-campaign-orchestrator.ps1`, a second file outside the plan row. T005's suite gains one pinned case
  (a major finding deferred first, then "stop the review here": 24 of 24).
- **The stop-here refusal of a blocking finding that was deferred first, ruled by the reviewer session** (27
  Dec): its text goes into this iteration as a text-only change with the next push (the sentence about "option
  1" is the only message that still names the menu); the check itself does not. It is the same question as
  the blocking finding in this task's rule, which is the maintainer's to keep or reverse: if he reverses it the
  refusal is right as it stands, and if he keeps it, loosening the check is the consistent fix for the release
  after. For the bug list.
- **A limit of the counts line, noted by the reviewer session** (27 Dec): the sign-off gate's wiring keeps the
  sentence in a script-scope variable that the packet writer reads in the same run. It works because the two
  files share a scope today. If the gate's wiring is ever loaded in another scope the line disappears with no
  error, and the suite's assertion on the packet file is the only thing that would show it. No change asked.
- **Effort**: 1.5 as sized, and 0.25 for the follow-up.

### DRIFT-028 — T008: a deferral decision that names several requirements satisfies the Gap Ledger line of each (implementation record)

- **Reproduced first** (the plan had D-1 as read in the code and relayed from a downstream project): `a48edf080`,
  cases added to `tests/unit/review-stop-answers.Tests.ps1`, red 11 of 133. A decisions ledger with one defer
  entry whose Affected Requirement field reads "FR-001, FR-002", approved by the human for the iteration; a
  review.md whose Gap Ledger defers FR-001 on one line and FR-002 on another. The no-gap closure rule answered
  "Deferred gap for FR-001 is missing a matching defer entry" and the same for FR-002, and asked the human to
  type a deferral of each.
- **The cause**: the rule compared the entry's Affected Requirement field with the line's one id, whole.
- **The fix** (`f988e91cc`, 133 of 133): the field is read as a list (commas, semicolons, slashes, ampersands,
  white space, the word "and") and each id in it is compared whole, by the one comparison every ledger value
  goes through (ordinal). An entry whose Deferred Item reads "requirement(s)" and a list is used for each
  requirement it lists. It loosens one comparison and adds no rule, form or typed line. The `.specify` mirror
  and its hash record are in the same commit.
- **Not changed, each a control**: a requirement the decision does not name is refused; FR-0012 in the
  decision does not answer for FR-001; an id with a character that does not show is not the id; a decision
  with one id is found as before; an entry that names the one item it defers is used for that item only
  (E187c).
- **Not in this task**: a Gap Ledger line that itself names several requirements is still read by its first
  id. FR-066 speaks of the line of each requirement, and the lines are written one per requirement.
- **Where a several-requirement entry comes from**: not from the typed line, which defers one requirement
  (`defer requirement <id> to <destination>`) and writes one entry. It is an entry from before the typed line
  existed, or one a project wrote by hand; the rule had no form for either.
- **The walk case of T013**: the first case of the new section. From the refused state (the decision in the
  ledger, the two lines deferred) the check is run and passes, with no new typed line.
- **Runs** on `f988e91cc` (the tip, which also holds the follow-up of DRIFT-027): 159 neighbour suites in two clean clones (105 and 54), 159 of 159 by exit code, the structural set among them; the three suites the census excludes ran beside them, red as on the pushed base, and are not counted. One whole-repository run with `-IncludeClosed` (exit 1, 1300 s): 123 pass, 26 fail, no worker error, and the lists of passing and of failing iterations are the same, line for line, as before this task.  The home hook
  files matched their record (19 files). The two script suites the follow-up changed pass on Linux in WSL (24
  of 24 each). Not run: macOS; the suites inside the review layout; the seven suites that start a Specrew
  session, an update or an init; the five suites of DRIFT-024; the three suites the census excludes as known
  red (below); `tests/integration/reviewer-artifacts.ps1`, whose fixture names `npm audit` as a scanner command
  (read since: both configurations it writes switch the scan off, so by the crew's reading it starts no npm;
  not run until the reviewer session says so. It matters for T010, which changes the script that suite tests).
- **How the list is read, measured against the product's function** (asked by the reviewer session): an id is
  matched whole in both directions (a decision naming FR-06 does not answer for FR-066, nor FR-066 for FR-06).
  An id in free prose counts when it stands as a word of its own ("the export requirement FR-001 as agreed";
  "FR-001 (the export), see also FR-009 for context" answers for both, FR-009 too). An id with punctuation
  attached does not count ("FR-001." at a sentence's end, "(FR-009)"), so a list that ends with a full stop
  leaves its last requirement refused.
- **Ruled by the reviewer session on that** (27 Dec): the punctuation is loosened as a follow-up of this task,
  its own test and fix commits with T010's push: brackets and the colon separate, and a full stop is taken off
  the ends of an id and never splits one, so "FR-001.2" stays one name that answers only for itself. The free
  prose behaviour stays as built, as known behaviour on the looser side, with the limit that keeps it honest:
  it only ever satisfies a Gap Ledger line that itself says deferred, and an entry that names the one item it
  defers is still used for that item only (E187c). An id with a character that does not show stays refused.
- **Three suites left out of the neighbours, and the crew's wrong report about them**: among 22 suites added
  to the neighbours for the first time, `tests/integration/feature-017-dashboard-core.ps1`,
  `tests/integration/feature-018-rich-dashboard.ps1` and
  `tests/integration/substantive-interaction-model-iteration2.ps1` were red, and red in the same way on the
  pushed base. The crew reported them to the reviewer session as suites nothing runs and the lane guard does
  not see. That was wrong: all three are exclusions by the maintainer's ruling in `tests/support/test-census.ps1`,
  known red (bug list items 16, 19 and 20), the lane guard pins them, and DRIFT-025 of this log already said
  so. The crew had searched the registry, the plan, the workflows and the sweep list for the file names and not
  the tests folder. They are named in reports as excluded by ruling in the census; no new bug list entry. The
  crew now reads the census exclusions before a suite joins a list.
- **A finding in the census itself** (the reviewer session's, recorded here): each of the three reasons ends
  "fixed in iteration 002". Iteration 002 was replanned by Amendment 3 and holds none of the three, so the
  census promises something no plan holds. The exclusions are not changed. The wording may be corrected to name
  no iteration, as a text-only change with T016's release text, if the guard's pinned starts stay intact.
- **The lane and the registry**: no new test file; the suite is already in a lane and in the CI registry.
- **The ledger**: T008 was marked in progress through the task writer before the work (15:52 local on
  2026-12-27) and done after the runs above.
- **Class closure**: the cases, in the suite that already holds the Gap Ledger rule's cases.
- **Follow-up, the punctuation of a hand-written list** (`a8783d6ba` test, red 4 of 140; `17212b0e3` fix, 140 of
  140), in the shape the reviewer session ruled: brackets and the colon separate the ids, and a full stop is
  taken off the ends of an id and never splits one. "FR-001, FR-002.", "FR-001, (FR-002),", "FR-001: the
  export; FR-002: the import" and "[FR-001] [FR-002]" now answer for both requirements. Pinned beside them, and
  green before and after: FR-001.2 does not answer for FR-001, and FR-066 and FR-06 do not answer for each
  other in either direction. The `.specify` mirror and its hash record are in the fix commit.
- **Effort**: 0.5 as sized, and 0.1 for the follow-up.

### DRIFT-029 — T010: the retro scaffold writes no draft beside an accepted reviewer artifact, and a pending draft is not counted as changed source (implementation record)

- **Reproduced first** (D-6 was relayed from a downstream project, and was the lifecycle walk's finding (d)): the
  walk for one stand-in host with the retro stage keeping whatever the scaffold leaves, on the un-fixed code. 1
  of 82 red: the governance check at the retro stage answered that the review's run "reviewed tree ... and 5
  source file(s) have changed since", naming `code-map.md.pending`, `coverage-evidence.md.pending`,
  `dependency-report.md.pending`, `review-diagrams.md.pending` and `reviewer-index.md.pending`. The retro sync
  itself exited 0 and the walk reached the end of the lifecycle; the drafts hurt at the governance check, and
  wherever else the same reading is used (the sign-off gate's records-only rule reads the same function).
- **Two causes, one for each half of FR-068**:
  - The review stage writes the five reviewer artifacts and the review is accepted. The retro stage's scaffold
    runs the reviewer-artifact scaffold again. The project has moved on since the review (the review record
    alone is a new commit), so what the generator would write differs from what was accepted, and the writer
    that protects an accepted artifact left its own version beside each as `<name>.pending`.
  - The reading that tells an execution record from changed source (`Test-SpecrewLifecycleExecutionRecordPath`
    and the sign-off gate's fallback body) knew the records by name and did not know a draft of one.
- **The tests** (`34ef2210f`): `tests/unit/scaffold-writes-once.tests.ps1`, the retro scaffold run once and run
  twice in a row on an accepted iteration whose reviewer artifacts differ from what the generator would write
  (red 2 of 7), and pinned beside them that a missing artifact is still written;
  `tests/continuous-co-review/unit/records-only-source-repo-narrowed.Tests.ps1`, fourteen names held to one
  expected answer in both bodies (red 1 of 50); `tests/integration/lifecycle-walk-layer1.tests.ps1`, the retro
  stage keeps whatever the scaffold leaves and the walk asserts that nothing is left (red 2 of 83 for each
  host: the drafts, and the governance check).
- **The fix** (`3b7aa952a`; 7 of 7, 50 of 50, 83 of 83 for each host):
  - `scaffold-reviewer-artifacts.ps1` takes a new switch, `-KeepAccepted`: an artifact that stands under an
    accepted verdict is left as it is and no draft is written beside it. A missing artifact is still written.
    `scaffold-retro-artifact.ps1` passes the switch, because the retro stage has nothing to say about the
    evidence the review accepted.
  - In both bodies of the record reading, a name ending `.pending` is read as the file it stands beside. The
    draft of a record is a record; the draft of a plan or of a script stays what that file is. No list of draft
    names was added.
  - It removes a write and loosens one reading. No rule, form or typed line is added.
- **Not changed, each a control**: the reviewer-artifact scaffold run by itself still leaves its draft beside a
  differing accepted artifact for a human to compare, and the governance check still warns about a draft that
  lies there (W41); the four cases that pin this are untouched. `plan.md.pending`, `tool.ps1.pending` and
  `quality/check.ps1.pending` stay source.
- **Known and left** (ruled by the reviewer session, 27 Dec): the retro scaffold run a second time on an
  iteration that already has a retrospective under an accepted review writes `retro.md.pending`. That is the
  writer that never overwrites doing its job on a file FR-068 does not name; the draft is now read as a record,
  so it makes no review out of date.
- **FR-022, the iteration seal**: already an execution record in both bodies since E190 of iteration 001, pinned
  by the "closeout seal" case of the same suite. Nothing to change; the walk passes its closeouts with it.
- **Files outside the plan row**: the row names the two scaffolds, `validate-governance.ps1` and the `.specify`
  mirror. The reading lives in `extensions/specrew-speckit/scripts/shared-governance.ps1` and in the fallback
  body of `scripts/internal/continuous-co-review/review-signoff-evidence-gate.ps1`, so those two were changed
  and `validate-governance.ps1` was not. A file a requirement cannot be met without is not a scope change (the
  reviewer session's ruling on T006).
- **The walk case of T013, and what it means for T014**: the fast walk's retro stage with the drafts kept, in
  the walk suite itself. The real-host driver's pending-drafts workaround must be off for the release
  candidate's walk.
- **Runs** on the tip that holds this task and the two follow-ups of DRIFT-026 and DRIFT-028: 168 neighbour suites in two clean clones, 168 of 168 by exit code, counted as the next bullet says, the structural set among them. One whole-repository run with `-IncludeClosed` (exit 1, 2301 s on a loaded machine): 123 pass, 26 fail, no worker error, the same iterations on each side as before this task. On Linux in WSL the walk suite (both hosts), `reviewer-artifacts.ps1`, the stop-here suite and `scaffolder-protection.tests.ps1` pass. The
  home hook files matched their record (19 files) before and after. Not run: macOS; the suites inside the review
  layout; the seven suites that start a Specrew session, an update or an init; the five suites of DRIFT-024;
  the three suites the census excludes as known red; `tests/integration/pr-review-integration.ps1` (it needs a
  hosted origin) and the boundary-discipline suite.
- **How the neighbours are counted, accepted by the reviewer session**: the 168 ran on the first build of the
  tip. The rebuilt tip differs from it in one test file (`campaign-pause-wiring.Tests.ps1`, DRIFT-026). 142
  suites are counted from the first build; that suite and the 25 suites of the list that read other files'
  text were run again on the rebuilt tip: `ProviderMirrorParity.Tests.ps1`, `protected-surface-guard.Tests.ps1`,
  `authority-control-consumer-guard.Tests.ps1`, `consumer-language.Tests.ps1`, `path-identity.Tests.ps1`,
  `generator-markdown-parity.tests.ps1`, `hardening-deferral-one-definition.tests.ps1`,
  `review-evidence-integrity.tests.ps1`, `self-repo-review-integrity.tests.ps1`,
  `authorization-ref-not-the-advice.tests.ps1`, `consumer-applicability-firewall.tests.ps1`,
  `deployed-extension-integrity.tests.ps1`, `every-suite-is-named-by-a-lane.tests.ps1`,
  `lens-order-parity.tests.ps1`, `lint-gate-batching.tests.ps1`, `lint-gate-preflight-only.tests.ps1`,
  `no-automatic-variable-collisions.tests.ps1`, `regression-harness-isolation.tests.ps1`,
  `review-flag-whitelist-parity.tests.ps1`, `reviewer-launch-stub-guard.tests.ps1`, `self-leak-lint.tests.ps1`,
  `specify-mirror-record.Tests.ps1`, `state-lines-nothing-writes.tests.ps1`, `test-home-isolation.Tests.ps1`,
  `twin-copy-parity.tests.ps1`.
- **`tests/integration/reviewer-artifacts.ps1` joined the neighbours**, by the reviewer session's word after
  both sessions read it: the two configurations it writes switch the scan off, the scaffold returns "unscanned"
  on that pair before it looks at any scanner, and its last cases hand made-up scanner output to the reading
  function. It starts no package manager.
- **Found while reading, for the bug list, not for this iteration**:
  - In a project with no reviewer section in its configuration and a changed manifest, the reviewer scaffold
    runs the package manager's audit, which sends the project's dependency list to that registry, with no line
    telling the human it will. The product template ships `auto_detect: true`. A search of the 24 test files
    that name a scaffold or a closeout or retro sync found no suite that reaches the scan: two write
    `auto_detect: false`, and one commits a changed `package.json` but calls only the reading functions. The
    limit of that search: a suite that reaches the scaffold through a script not searched for would not show.
  - `tests/integration/bootstrap-to-iteration.ps1` sits in no lane and in no CI registry row, and is not a census
    exclusion. It runs the real init with the `specify` program (with a private home). It is an init suite, so
    the crew does not run it, by the standing rule. (Corrected in DRIFT-031: two workflows run it on every
    push, so it is not a finding; the first text said that nothing else runs it.)
- **The lane and the registry**: no new test file. (Corrected in DRIFT-031: the walk is in the CI registry, the
  records-only suite is run by a workflow step, and `scaffold-writes-once.tests.ps1` is in a parked lane and in
  no job that runs on a push; the first text said all three were in lanes and the registry.)
- **The ledger**: T010 was marked in progress through the task writer before the work (16:48 local on
  2026-12-27) and done after the runs above.
- **Class closure**: the record reading is held equal in its two bodies by one case with one expected answer;
  the scaffold case runs the real scripts; the walk keeps the drafts from now on.
- **Effort**: 1.0 as sized.

### DRIFT-030 — T011: the review command's override-block choice records nothing for a campaign review (implementation record)

- **By the maintainer's decision** of 2026-12-26 (spec.md, the decisions of iteration 002; E218 in DRIFT-001): the
  route is removed. Their words for the option chosen: "The command no longer writes the acceptance for campaign
  reviews. Your typed stop line (fixed in the same release) becomes the only way. Adds no rule; a human in a plain
  terminal loses this command path."
- **Reproduced first** (`e904b7caa`, red 4 of 30): a fifth group in
  `tests/integration/review-stop-here-after-major.tests.ps1`, through the real review command, on the round that
  ended with a major finding open. The command exited 0, printed "campaign finding disposition recorded for run
  ... by" and the git user name, and left one acceptance record whose authority is the human. The human had
  typed nothing. That is E218 as a downstream project met it.
- **The fix** (`a9376dafd`, 30 of 30): the campaign branch of the choice is taken out of `scripts/specrew-review.ps1`.
  For a campaign review the command now ends where every other remediation choice of a campaign already ended,
  with a sentence for this one: "For a campaign review the override-block choice records nothing: the findings
  of a round are accepted, deferred or dropped only by the lines the human types at the review stop. Nothing
  was written, and the review stop is as it was." Exit 1, nothing written, the stop still open, no reviewer
  started. The branch for a degraded run outside a campaign is not touched; its two cases in
  `tests/continuous-co-review/unit/remediation-menu.Tests.ps1` are unchanged and pass (9 of 9).
- **"Adds no refusal"** (FR-069), as the reviewer session reads it and the crew with it: what the sentence
  forbids is a new rule on the human, which is a new gate, a new form or a new line to type. A command path
  that no longer exists has to answer the one who calls it. The honest answer is that nothing was written, with
  an exit that is not 0, so that an agent cannot take it for a recorded acceptance. An exit 0 that wrote nothing
  would be the worse defect.
- **The text around it**: the menu entry in `continuous-co-review-navigator.ps1` and the three guides
  (`docs/user-guide.md`, `docs/api-reference.md`, `docs/troubleshooting.md`) say what the choice now does and
  where a finding of a campaign review is answered.
- **Who else called it**, searched at this tip in everything outside tests, docs and specs: the function that
  records a human's decision on a finding had two callers, the landing of the typed stop line and the branch
  removed here. The choice's name is otherwise in the navigator (the menu's text; it runs nothing), in
  `worktree-review-orchestrator.ps1` (the degraded-run choice, untouched) and in two comments. No hook, skill,
  command file or extension script names the choice or runs a remediation other than the allowance reset.
- **The walk case of T013 for this removal** is the last assertion of that fifth group: after the command's
  answer, the human types the line the stop offers, the review command relays it with exit 0, and the store
  holds exactly one acceptance, whose reference is not the command's.
- **A file outside the plan row**: the row names `tests/continuous-co-review/**` and `tests/unit/**`; the case
  is in `tests/integration/review-stop-here-after-major.tests.ps1`, beside the typed stop line it depends on
  (T005), because the fixture that ends a round with a major finding is there.
- **The lane and the registry**: no new test file. The suite is in lane `f207-i002-suites` (limit 720 s) and
  gains five assertions; the lane's seven suites took 532 s together on this machine when it was quiet. The
  reviewer session's word stands: if the lane needs another raise, it is split instead.
- **Seen, not changed, for the ease-of-use list**: every refusal of the review command's remediation block is
  printed through PowerShell's error report, so the sentence reaches the human wrapped in the script's path and
  a line number. That is how all of that block's refusals are shown today.
- **A note on comments, from the reviewer session** (27 Dec): a comment in a product file gives the reason and
  the requirement, not who ruled; the requirement or the drift entry is the durable reference. Three earlier
  product comments of this iteration name a ruling and stay as they are unless a later task touches those
  lines. This task's comment was changed before its push to name FR-069 and E218 only.
- **Runs** on the tip that holds this task: 72 neighbour suites in two clean clones of the commit, 72 of 72 by exit code: the 59 around the stop line and the sign-off, the 25 that read other files' text (named in DRIFT-029), the menu suite, and five that read the guides' text (`boundary-commit-discipline`, `discovery-surface-contract`, `f049-i003-intake-engine-tests`, `slash-command-discovery`, `wrapper-docs-parity`); the structural set is among them. On Linux in WSL the suite passes, 30 of 30. The home hook files matched their record (19 files)
  before and after. No validator change, so no whole-repository run with `-IncludeClosed`. Not run: macOS; the
  suites inside the review layout; the seven suites that start a Specrew session, an update or an init, and
  `bootstrap-to-iteration.ps1`; the five suites of DRIFT-024; the three suites the census excludes as known
  red; `tests/integration/pr-review-integration.ps1` (it needs a hosted origin) and the boundary-discipline
  suite.
- **The ledger**: T011 was marked in progress through the task writer before the work (19:32 local on
  2026-12-27) and done after the runs above.
- **Class closure**: one writer of a human's acceptance of a campaign finding is left, and it runs only on a
  line the human typed. The case runs the real command against the real store.
- **Effort**: 1.0 as sized.

### DRIFT-031 — T013: each refusal fixed in this iteration has its walk case, and where each one lives (implementation record)

- **What the task asks** (FR-048): for each refusal fixed by T001 to T011, a case that starts from the refused
  state, does what the message says, and reaches the next step. By the plan's order the case was written beside
  each fix, in that fix's own commits. This record is the list, checked at `a9376dafd`. No test is added by it.
- **The cases**, each through the product's own scripts in a temporary project:

  | Task | The refused state | What the case does, and where it ends | Suite | Lane | On every push |
  | ---- | ----------------- | ------------------------------------- | ----- | ---- | ------------- |
  | T001 | East of UTC, a typed deferral of a hardening concern, a task or a requirement was refused as not typed by the human | Each line is typed through the hook program in the hosts' real order, on both record shapes; it is recorded at the turn end | `tests/unit/item-deferral-real-order.tests.ps1`, the whole suite | `f207-i002-suites` | no; T019 adds its row |
  | T002 | The review launch refused for a missing approval while the step record named another iteration | The step the message names is run; the launch check then passes, with no approval added or removed | `tests/integration/review-launch-stale-step-record.tests.ps1`, group 1 | `f207-i002-suites` | yes |
  | T003 | The closeout step refused for an open hardening concern, and the line it offered was refused as nothing to defer | The line is taken from the refusal's text and typed through the hook program; it is recorded, the row is set, and the same sync opens the step | `tests/integration/hardening-deferral-one-definition.tests.ps1` | `f207-i002-suites` | yes |
  | T004 | A governance check from the project root failed on a closed iteration, in three ways | The check is run with no flags and passes; an open iteration in the same changes is still judged | `tests/integration/validator-scope-closed-iterations.tests.ps1`, the long-lived-branch case | `f207-i002-suites` | yes |
  | T005 | The line a review stop offers for ending the review was refused after a round with a major finding | The line is typed at the stop and relayed by the review command; the review ends, the finding is accepted once by the human, the stop is closed | `tests/integration/review-stop-here-after-major.tests.ps1`, group 2 | `f207-i002-suites` | yes |
  | T005, the refusal's text | The same line refused for a blocking finding; the message names two routes | The second route: the blocking finding is deferred by its own typed line, and the sign-off is offered | `tests/integration/signoff-after-typed-deferrals.tests.ps1`, group 4, the deferred blocking finding | `f207-i002-suites` | yes |
  | T006 | The sign-off sync refused after every open finding of the last round was deferred by typed lines | The review record is committed and the sign-off sync is run; the review sign-off is offered | `tests/integration/signoff-after-typed-deferrals.tests.ps1`, group 2 | `f207-i002-suites` | yes |
  | T008 | The governance check failed the Gap Ledger lines of requirements deferred by one decision that names several | The check is run and passes, with no new typed line | `tests/unit/review-stop-answers.Tests.ps1`, the first case of the several-requirements section | `f203-i001-t008-suites` | no |
  | T010 | The governance check at the retro stage counted the scaffold's drafts as five changed source files | The walk's retro stage keeps whatever the scaffold leaves; nothing is left, and the walk goes on to the closeouts | `tests/integration/lifecycle-walk-layer1.tests.ps1`, the retro stage | `f207-i002-walk` | yes |
  | T011 | A removal: the review command answers that the choice records nothing for a campaign review | The human types the line the stop offers; the review command relays it, and one acceptance is recorded | `tests/integration/review-stop-here-after-major.tests.ps1`, group 5, the last assertion | `f207-i002-suites` | yes |
  | T021 | Outside the row's range, listed with them: the governance check failed an executing iteration for a line no writer writes | The product's scaffold and task writer write the file; the check has no such issue | `tests/unit/state-lines-nothing-writes.tests.ps1` | `f207-i002-suites` | no |

- **What the list does not show**, said plainly:
  - Each case stands in its own fixture. They are not one walk from the first refusal to the last; the one walk
    through the whole lifecycle is the fast walk (T012), which carries T010's case and no other.
  - The first route of the stop-here refusal's text (fix the finding and run another round) has no case that
    starts from that refusal. A further round is walked by the fast walk's review stage from another start.
  - T006's case proves that the sync offers the sign-off. It does not prove a human's path on a real host; that
    is asked at T014 (DRIFT-027).
  - On a Linux with no cgroup the review runtime may use, the fast walk ends at the sign-off's refusal, so
    T010's case runs on Windows only. The review-engine cases (T005, T006, T011) run on Linux too.
  - The cases that type a line take it from the refusal's own text in T003 and T005. In T001, T006 and T011 the
    line is written in the test, as the stop or the packet shows it.
- **The ledger**: T013 was marked in progress through the task writer at 20:46 local on 2026-12-27, after the
  cases existed and before this check of them; done with this record.
- **Where the cases run, found by this check**: every case is in a lane, so each runs in a review round's
  preflight. "On every push" means a row in the CI registry (`tests/f198-regression-suite.ps1`), which runs on
  Linux, or a step of a workflow. Three of the suites above have neither: the item deferral in real order (T001),
  the typed-answers suite that holds T008's cases, and the state-lines suite (T021). The same holds for
  `tests/unit/scaffold-writes-once.tests.ps1` (T010's scaffold cases; its lane is parked) and for
  `tests/integration/timestamp-read.tests.ps1`, the time readers' own suite. Outside a review round those five
  run only at the release gate, where the whole tree is run on a Windows runner at UTC. So the test that
  reproduces E221 has never run in CI in a zone east of UTC; the crew ran it on Linux in WSL. The crew's records
  of T001 and T021 name the lane and say nothing of the registry; no record claimed a row for them.
  - T019 gives the two time suites their registry rows, because FR-070 asks for those tests on Linux with the
    zone forced.
  - The other three are put to the reviewer session with this record; none is added here.
- **Two corrections to DRIFT-029**, both the crew's errors, found by the same search:
  - It said of `tests/integration/bootstrap-to-iteration.ps1` that nothing runs it. Two workflows run it on
    every push, each as its own step (`.github/workflows/test.yml` and `.github/workflows/specrew-ci.yml`). The
    crew had searched the lanes, the registry and the census, and not the workflow files. What stands: no lane
    names it. It is not a finding for the bug list.
  - It said that T010's three suites "are already in lanes and the CI registry". The walk is in the registry;
    `records-only-source-repo-narrowed.Tests.ps1` is run by a workflow step; `scaffold-writes-once.tests.ps1` is
    in a parked lane and in no job that runs on a push.
- **Class closure**: the list above with where each case runs. Before the crew writes that a suite runs or
  does not run somewhere, it searches the two plan files, the registry, the census and the workflow files.
- **Effort**: 0.25 for the check and this record. The cases themselves are in each fix's own figure, against
  1.5 sized for the task.

### DRIFT-032 — T019: the UTC rule's proof runs east and west of UTC on Linux, a suite fails on a new zone-less parse, and five suites were found that no push job runs (implementation record)

- **One commit, tests only** (`229005b37`). No product file changes, and nothing was red: west of UTC the walk and
  the time suites pass as they do east of it.
- **East and west of UTC**, on Linux and macOS, where the zone is taken from the environment:
  - `tests/integration/lifecycle-walk-layer1.tests.ps1`: the Codex walk's process runs at UTC+2 as before, and
    the Claude Code walk's now at UTC-5. Each fails when it did not take its zone. No process is added.
  - `tests/unit/item-deferral-real-order.tests.ps1`: at UTC+2, then at UTC-5.
  - `tests/integration/timestamp-read.tests.ps1`: in New York as before, then at UTC+2.
  - `tests/integration/lifecycle-walk-stored-times.tests.ps1` already ran east, west and at UTC (T017).
- **Windows was measured at UTC+2 only**, on this machine. .NET on Windows takes no zone from the environment,
  so the other direction there needs a CI step that sets the runner's zone. That is a workflow change, which
  waits for the maintainer's word and is not written.
- **The suite that fails on a new zone-less parse**: `tests/unit/time-parse-outside-readers.tests.ps1`, in lane
  `f207-i002-walk` and in the CI registry.
  - It reads nine scripts of the authority and hook path as syntax trees: the seven of T017 (both copies of the
    dispatcher), the conversation accessor and `timestamp-read.ps1`.
  - A place that turns something into a date is: a call of Parse, TryParse, ParseExact or TryParseExact on a
    date type that does not say AssumeUniversal; a cast to a date type; "-as" a date type; Get-Date given a
    value. A place inside one of the six reading functions is the reader's own work. A cast of a variable that
    only ever holds what a reading function returned is not counted.
  - Every other place must be in the suite's reviewed list: 14 lines, one for each function, with the number of
    places and the reason, taken from the classes of DRIFT-019. A new place fails the suite; the message names
    the function, the line, the reading functions and the list. The suite also fails when a listed place is
    gone, and when the list passes 20 lines.
  - What it does not see, said in its header: a parameter declared with a date type, a time that reaches a
    comparison as text, and every script outside the nine. The rest of the code is T018, after this iteration.
  - Proof that it fails: its third group runs eleven shapes on a script written for the case (seven found, four
    not); and with a zone-less parse added to `turn-end-store.ps1` in a scratch copy it was red, 1 of 24, naming
    the function and line 1679. The copy was restored.
- **Found by checking where each suite runs: five suites named in a lane and run by no push job.** The search
  was the two plan files, the CI registry, the census and the workflow files, and the logs of the three CI runs
  of `47a553f0f`, where the first two names appear only in the lint step's warnings.
  - `tests/unit/item-deferral-real-order.tests.ps1` (T001, the test that reproduces E221) and
    `tests/integration/timestamp-read.tests.ps1` (the time readers' own suite): **added to the CI registry
    under FR-070**, which asks for the time-handling tests on Linux with the zone forced; the registry is the
    job that runs on Linux. By the reviewer session's ruling this is the plan row's own content.
  - `tests/unit/state-lines-nothing-writes.tests.ps1` (T021), `tests/unit/scaffold-writes-once.tests.ps1`
    (T010's scaffold cases) and `tests/unit/review-stop-answers.Tests.ps1` (T008's cases): **waiting for the
    maintainer**. Adding a suite to a push job is their decision; the reviewer session has put it to them.
    Nothing is added for the three.
  - What it meant until now: outside a review round those five ran only at the release gate, which runs the
    whole tree on a Windows runner at UTC. The test that reproduces E221 had never run in CI in a zone east of
    UTC; the crew's Linux runs of it were in WSL.
- **What the two new rows add to the Linux job**, from the runs in WSL: the item deferral 45 s for its two
  zones, and the time readers' suite 5 s for its three passes. The new suite takes 2 s. About 52 s in all,
  across the registry's shards. The walk's west variant adds no time: its two processes ran side by side
  before.
- **Runs** on `229005b37`: 40 neighbour suites in two clean clones of the commit on Windows at UTC+2, 40 of 40 by exit code: its five (the walk through all nine boundaries on both hosts in 546 s, the item deferral 30 of 30, the new suite 24 of 24, the stored-times and the time readers' suites), the 25 that read other files' text (named in DRIFT-029), and the lane, registry and plan guards. On Linux in WSL: the new suite 24 of 24; the item deferral 31 of 31 east and 31 of
  31 west; `timestamp-read` passes behind and ahead of UTC; the stored-times suite 7 of 7 in each of its three
  zones; the walk exit 0 in 208 s, 61 of 61 on each host, Codex at +02:00 and Claude Code at -05:00, five
  boundaries as before on a Linux with no cgroup. The home hook files matched their record (19 files) before
  and after. Seven suites that name `verification-plan.json` were read and left out of the neighbours: each
  builds its own plan in a temporary project and none reads this repository's file. Not run: macOS; the suites
  inside the review layout; the seven suites that start a Specrew session, an update or an init, and
  `bootstrap-to-iteration.ps1`; the five suites of DRIFT-024; the three suites the census excludes as known
  red; `tests/integration/pr-review-integration.ps1` and the boundary-discipline suite.
- **The lane**: `f207-i002-walk` gains the new suite, a few seconds; its two suites took 657 s and 60 s in the
  neighbour run of T008, of a limit of 1500 s. `f207-i002-suites` is unchanged in its list; by the reviewer
  session's word it is split, not raised, when a quiet run passes 600 s.
- **The ledger**: T019 was marked in progress through the task writer before the work (20:46 local on
  2026-12-27) and done after the runs above.
- **Class closure**: the walk and the three time suites run east and west of UTC on Linux on every push, and a
  new parse of a time on the authority and hook path outside the reading functions fails a suite that says
  what to do. Open: the Windows direction west of UTC, and the three suites waiting for the maintainer.
- **Effort**: 1.0 as sized.

### DRIFT-033 — `specrew init` ends with exit 4 for a person who does not have the GitHub tool installed (relayed finding, sized by reading, not built)

- **The finding**, RELAYED by the reviewer session on 2026-12-27 from the CI speed crew's real-host work, and READ
  by that session and by this crew in the product code: `specrew init` ends with exit 4 for a person who does not
  have the GitHub tool (`gh`) installed.
  - What the human sees: "Missing required dependencies:" and under it the gh line marked "(optional but
    recommended)", then "Install all required dependencies before running specrew init." and exit 4.
  - Where: `scripts/specrew-init.ps1`, the pre-flight block (lines 391 to 428 at `5ac7e42e7`, the same at the
    beta44 tag). The block stops when the list of missing tools holds anything; only an outdated gh is excused.
    `scripts/init/preflight.ps1` puts a missing gh on that list with the requirement "any (optional)".
    `docs/getting-started.md` line 66 calls gh optional.
  - How it was met: the CI speed crew ran init on the packed 0.40.0-beta44 with codex, copilot and gh off the
    PATH, in a throwaway project with a private home. Its red test is outside this repository, with that crew.
    Not run by this crew.
  - The loosening fix: a missing gh is not an error, as an outdated one already is not, and the printed heading
    no longer calls it a required dependency.
  - It is old, not new in beta44: `tests/Dockerfile.publish-test` installs gh for this reason and says so in a
    comment that names the 0.27.6 baseline ("so gh is effectively required to reach init's project
    scaffolding"). Found by the crew while searching the phrases.
- **Sized by reading, 0.5 points; not built.** Whether it enters beta45 is the maintainer's decision: it is
  outside the approved plan. The reviewer session is putting it to them.
  - The fix is not the one comparison alone. The block runs under strict mode, and its second half reads the
    count of a filtered list without wrapping it as a list. Today that half is never reached when a tool is
    missing. Once a missing gh no longer counts, it is reached with nothing outdated, and reading that count
    throws: "The property 'Count' cannot be found on this object." Measured on that one expression in a
    PowerShell process of its own, not in init. So both halves change, and the heading is split: required
    tools under "Missing required dependencies:", a missing gh under its own line as optional.
  - After the check, init asks gh who is signed in at one place (`scripts/init/agent-detection.ps1`, the
    "gh api /user" probe). It is inside a try and returns "unavailable" when the call fails. READ only: that
    init goes through to its end without gh is proven only by a run of init.
  - One test. The decision is written inline in the init script today, so no case can reach it without
    running init. The fix moves the decision into a function beside the check in `scripts/init/preflight.ps1`
    (which tools stop init, and which are only reported). A suite then loads that file and calls the function:
    with a missing gh alone nothing stops; with a missing required tool it stops; with nothing outdated it
    does not throw. That case runs init not at all, so it can run on this machine, in WSL, in a lane and in the
    CI registry.
  - What only CI can show: that init as a whole still passes with the changed block. The suites that run init
    are not run on this machine (the seven suites that start a session, an update or an init, and
    `bootstrap-to-iteration.ps1`); two workflow steps run `bootstrap-to-iteration.ps1` on every push. And no
    suite of this repository runs init with gh off the PATH: that end-to-end case is the CI speed crew's.
  - No file under `extensions/specrew-speckit` changes, so no mirror or hash record. The two phrases being
    reworded were searched in `tests/` and `.github/`: they are in two comments only
    (`tests/Dockerfile.publish-test` and `publish-module.yml`), in no assertion. The image's comment would be
    corrected with the fix; the image keeps gh, since it also tests released versions that have the stop.
- **Class closure**: NONE — a record for the bug list until the maintainer decides. If it enters, the test
  above is the mechanism.
- **Effort**: reading and this record; none against a task.

### DRIFT-034 — The maintainer's two answers of 2026-12-27: the init fix joins as T022 at 0.5, and two suites that only a lane named run on every push (records)

- **The questions**, put by the reviewer session to the maintainer in its own window at 21:44 local on 2026-12-27,
  quoted as it relayed them:
  "1. Init without `gh` into beta45 (half a point, outside the plan). I recommend yes."
  "2. Two short test suites added to the push job, the long one to the CI speed work item. I recommend yes."
- **The maintainer's words**, typed in the reviewer session's window at 21:50:43 local on 2026-12-27 and relayed
  with that time (a third line of the same message answers a question that is not this crew's):
  "1. without gh you mean with no remote repo? I agree"
  "2. yes"
- **Two limits, recorded as the reviewer session relayed them.**
  - The first answer carries a question. The reviewer session answered at 21:51 that `gh` here means the GitHub
    command-line program is not installed, and that the agreement still fits; no objection had come when it
    relayed the words. The init task is built last of the three items; a different word from the maintainer
    before then stops it.
  - The second answer says "added to the push job" and names no step in a workflow file. Both suites pass on
    Linux in WSL (below), so each gets a row in the CI registry and no workflow file changes.
- **T022 joins at 0.5** (FR-073; the shape is DRIFT-033's): the plan goes from 21.25 to 21.75 of 21.75. The
  validator refuses a plan above the configured cap and a plan capacity that differs from it, so the cap in
  `.specrew/iteration-config.yml` is 21.75, with a dated note (override 7); the obligation to restore 20 when the
  iteration closes is unchanged. The size is inside the overrun the maintainer accepted on 2026-12-27 (DRIFT-016);
  the retrospective's note about the size covers it.
- **The three suites of DRIFT-032 that waited for the maintainer**:
  - `tests/unit/state-lines-nothing-writes.tests.ps1` (script suite): on Linux in WSL at `a44793aa3`, 8 of 8 in
    7 s. A registry row.
  - `tests/unit/scaffold-writes-once.tests.ps1` (a Pester suite; DRIFT-032 and the crew's message of 21:20 local
    called it a script suite, which was wrong): on Linux in WSL at `a44793aa3` with Pester 5.7.1, 7 of 7 in 12 s.
    A registry row of the Pester kind, of which the registry holds 74.
  - `tests/unit/review-stop-answers.Tests.ps1` (Pester, 140 cases, 151 to 326 s on Windows): not on a push. It is
    placed with the CI speed work item (a nightly run or a shard of its own). It still runs in its lane in a
    review round and at the release gate.
- **Class closure**: NONE — a record of two decisions. T022's suite and the two registry rows are the mechanisms.
- **Effort**: records; none. T022 is sized at 0.5.

### DRIFT-035 — T022: `specrew init` no longer stops for a person without the GitHub tool, and the two suites that only a lane named run on every push (implementation record)

- **Three commits**: `6dcde4b63` (the two registry rows), `53f4da816` (the test, red: 17 of 19) and `89355d2d8`
  (the fix: 19 of 19). DRIFT-033's finding is fixed by the last one.
- **The fix** (FR-073). The decision is two functions beside the dependency check in
  `scripts/init/preflight.ps1`: one says which results stop init, the other prints the report and returns that
  answer. `scripts/specrew-init.ps1` calls the second and exits 4 only when the answer says stop.
  - A missing `gh` is printed under "Optional tools not found (specrew init goes on without them):", not under
    "Missing required dependencies:", and does not stop init. A missing or outdated required tool still stops it.
    No check is added.
  - The trap DRIFT-033 measured is closed: every list is wrapped as a list before its count is read, so the
    block does not throw under strict mode when nothing is missing or nothing is outdated.
  - No file under `extensions/specrew-speckit` changes, so no mirror or hash record.
- **The test**: `tests/unit/init-preflight-optional-gh.tests.ps1`, 19 assertions in five groups, in lane
  `f207-i002-suites` and in the CI registry. It loads the check and calls the functions; it never runs init.
  - A missing `gh` alone; a missing required tool with and without `gh`; outdated tools, and nothing outdated.
  - Through the real check with a PATH that holds one empty folder, so every tool is missing.
  - The init script's text: it calls the report function once and exits 4 only on its answer.
- **Comments reworded**: the one in `tests/Dockerfile.publish-test` that called `gh` effectively required now
  says for which releases (up to 0.40.0-beta44). The image keeps `gh`, since it also tests released versions
  that have the stop. The comment in `publish-module.yml` is about uv and Node, stays true, and was not touched.
- **A guard caught the first form of the test commit.** The first neighbour run (on the first form of the fix
  commit) ended 46 of 47: `tests/unit/test-home-isolation.Tests.ps1` named the new suite, because its text
  names the init script and gives itself no private home.
  - The suite only reads that script's text, so it now says so on the line the guard asks for
    ("specrew-test-home: not-a-writer"). The line went into the unpushed test commit, and the fix commit was
    rebuilt on it. The red count was measured again on the rebuilt test commit: 17 of 19.
  - The neighbours ran again on `89355d2d8`: 47 of 47 by exit code.
- **Runs** on `89355d2d8`, in a clean clone of the commit on Windows at UTC+2: 47 neighbour suites, 47 of 47
  by exit code, 1070 s in sum. They include the new suite, the two suites of the new rows, the walk through all
  nine boundaries on both hosts, the structural set, the registry's shard check and the check that every suite
  is named by a lane. The home hook files were unchanged after each of the two runs (19 files).
  - Linux, in WSL: the new suite 19 of 19 on `89355d2d8`. On the first form of the fix commit, which differs
    from `89355d2d8` only by that one comment line in the test: `state-lines-nothing-writes` 8 of 8 (7 s),
    `scaffold-writes-once` 7 of 7 (11 s, Pester), and the registry's shard check passing.
- **What only CI shows**: that init as a whole still passes with the changed block. Two workflow steps run
  `bootstrap-to-iteration.ps1` on every push, with `gh` present.
  - Not run on this machine, because they run init: `bootstrap-to-iteration.ps1`, the seven suites that start a
    session, an update or an init, and ten more that hold the init script and run it
    (bootstrap-asset-blocker-recovery, brownfield-conflict-handling, crew-charter-ownership, psgallery-check,
    refocus-deploy, squad-init-closed-stdin, start-command, start-recovery-flow, version-checks,
    version-label-one-resolver).
  - No suite of this repository runs init with `gh` off the PATH. That end-to-end case is the CI speed crew's
    real-host walk.
  - Added on 2026-12-28, as the reviewer session relayed it: the case now exists in that crew's driver
    (`test_when_the_github_tool_is_not_installed` in `tests/real-host/test_init.py`, on its own branch). On the
    released 0.40.0-beta44 it is red (init ends with 4); on a pack of `50d1e8006` it passes, 3 of 3.
- **The two rows** (DRIFT-034): `tests/unit/state-lines-nothing-writes.tests.ps1` as a script and
  `tests/unit/scaffold-writes-once.tests.ps1` as a Pester suite. DRIFT-032 called the second a script suite;
  it has two Describe blocks. What the rows add to a push is read from the first CI run that has them.
- **T019's three rows in CI, against the crew's estimate.** DRIFT-032 estimated 52 s from runs in WSL. The
  first CI run that had them (`b5b2bd500`) took 121 s: the item deferral 84.4 s in shard 3, the guard 7.4 s and
  the stored times 29.6 s in shard 2. Shard 2 was the longest job, at 13 minutes. The balance of the shards is a
  note for the CI speed work item, by the reviewer session's ruling, not for this iteration.
- **The ledger**: T022 was marked in progress through the task writer before the work (21:59 local on
  2026-12-27) and done after the neighbours passed.
- **Class closure**: the decision that stops init is in one function that a suite calls on every push, so a
  change that makes a missing optional tool stop init again fails that suite.
- **Effort**: 0.5 as sized.

### DRIFT-036 — T015: the walk on a stored project of 0.40.0-beta44, and what it met there (implementation record and findings)

- **One commit**: `9c8f9d4b1` (tests only; no product file). A second feature is taken through the lifecycle on
  a project the released 0.40.0-beta44 left behind after one whole feature.
- **The stored files**: `tests/fixtures/stored-project-beta44/`, 189 files, 422 KB, as plain files with no
  repository. `main/` (9) is the project's first commit, `head/` (106) its last commit on the branch `001-hail`,
  which was never merged, `worktree/` (70) the files git did not track or that differed; with them the branch
  name, a record of where the project comes from, the older session's conversation file and a README.
  - Made by running the walk's first layer once with the scripts of the tag `v0.40.0-beta44`, on Claude Code's
    record shape, in a temporary project with a private home.
  - Replaced: the owner of the feature claim, which the product writes as user@machine, is the made-up
    `owner@machine`. Nothing else: the older walk ran in a neutral temporary folder, the only folder the files name.
    All files were scanned for a profile folder, an address, a user or machine name and a repository; none.
  - Left out: the release's own deployed copies (`.specify/`, `scripts/internal/`, `.agents/`, `.claude/skills/`,
    `.cursor/`, `.github/skills/`). This tree's `specrew start` deploys its own, so the project stands for one
    that was already updated. The update command is not run.
  - Kept byte for byte (one `.gitattributes` line) and not linted (one `.markdownlintignore` line).
- **The driver** (`tests/support/lifecycle-walk.ps1`, `tests/support/lifecycle-walk-stages.ps1`; these two files
  are outside the task's listed files, `tests/fixtures/**` and `tests/integration/**`, and are declared here).
  It lays the stored files down with the git state made at test time (two commits), moves every path under the
  stored folder to the walk's folder in the spelling it was found in, puts the running user and machine in the
  claim, and lays the feature folders down byte for byte, because a closed iteration is sealed over its records.
- **The four states the task names.**
  - A step record left at the older feature's last approval: as the release wrote it. Asserted before the first
    boundary (nine approvals, the last one the feature closeout, the closed feature named).
  - A closed iteration on a branch that was never merged: as the release wrote it. Asserted.
  - An installed module older than the project: made at test time, first on the module path of the walk's
    processes, with files that write a line when they are loaded. Asserted: it is listed where a hook's last
    rule looks, and nothing loaded it. The walk names this tree, so a hook has no reason to look at installed
    modules: this shows the older module is ignored, not that the rule a hook falls back to is fixed.
  - An older iteration that was accepted and never closed: added by hand, because a project this release made
    cannot hold one. It is the first iteration's records at its retrospective commit, renumbered, edited in
    three places so that it reads as a release with no review campaign wrote it (the README names them). The
    whole-project governance check fails on it with one message ("review.md says the review was accepted, but
    the active review campaign has no completed, valid campaign result"), and the second feature still reaches
    every boundary. The suite asserts that the iteration is there and that the walk passes, not the failure.
- **The suites**: `tests/integration/lifecycle-walk-older-beta.tests.ps1` (new, 8 assertions of its own around
  the first layer's 83), in a lane of its own (`f207-i002-walk-older`; the walk lane is not raised) and in the
  CI registry. The first layer takes `-StoredProject`, and every walk now asserts that the turn-end hook's
  review navigator started no review of its own (such a process on Windows does not get the caller's
  environment, so it would not see the walk's private home; the CI speed crew's finding, relayed 2026-12-27).
- **The runs** (each with the home hook files unchanged, 19 files):
  - Windows: the suite 8 of 8, the first layer inside it 83 of 83, all nine boundaries; about 660 s.
  - Linux in WSL at `9c8f9d4b1`: 8 of 8 in 168 s; the walk ends at the refusal of the sign-off, five
    boundaries, as the first layer does where no review can run.
  - Its first Linux run failed in the driver itself ("Cannot find drive. A drive with the name 'C' does not
    exist"): the stored folder is a Windows path and was joined with a call that needs the drive. The paths are
    now taken apart as text. Found before the push, in the unpushed commit.
  - Neighbours on `9c8f9d4b1`: 44 of 44 by exit code, 2239 s in sum.
  - Not run locally: macOS; the suites inside the review layout.

**What the walk met.** Ten things, each recorded here; only the first is in this iteration.

1. **On a second feature the specify refusal's one line did nothing** when the spec was already written (also
   in the released 0.40.0-beta44). The start context still names the closed feature; a feature was offered as the
   owner of an open workshop question only while its spec was the scaffold; so the turn-end hook removed the
   question, the typed "skip the design workshop" had no question to answer, and the sync refused again with the
   same text, with no way out. The walk's main path at this commit settles the workshop at intake instead, which
   passes. **Joined by the maintainer's decision as T023 (DRIFT-037).**
2. **A stored record of a typed line stops counting when the conversation file is not at the stored path.** Every
   reader runs one check (`Test-SpecrewAuthorizationRecordSender`), which finds the turn's row in
   `.specrew/authority/exhausted-turns.jsonl`, takes the conversation file's absolute path from it and reads the
   message there. With no file at that path the record is not used. By reading, except the first row, which was
   run:
   - the workshop skip: checked at every read; the closed feature's workshop then reads as open again, and the
     next feature's question is handed the closed feature's marker (run);
   - workshop answers: checked at every read; the receipt reads as absent;
   - design decisions: checked once, in the turn that records them; no later effect;
   - item deferrals and the other review lines (stop answer, partial sign-off, the decision to stop the review,
     allowance reset, coverage deferral, the before-implement approval a review budget comes from): checked at
     every read; the line is not used;
   - boundary approvals captured by the hook: checked at read for the open cycle only; a closed iteration's are
     not asked again.
   Open. The reviewer session puts a proposal to the maintainer; the release text (T016) owes which records are
   affected and what a person does; one run is owed for that sentence.
3. **The ledger of typed turns is a tracked file in a user's project, with the absolute path of the conversation
   file in every row.** `.specrew/authority/` is not in the ignore list Specrew writes into a project. Two
   consequences: the profile path goes into the user's repository, and a clone on another machine carries rows
   that point at a path that is not there. Open; sized for the maintainer.
4. **`specrew start` asks a question on the console** ("Continue anyway? [y/N]") when the feature claim names
   another user or machine. A caller with no console waits for ever.
5. **`specrew start` leaves six review-engine files as the older release wrote them.** By reading, a review round
   on such a project is refused before it starts and told to run the update command
   ("review-engine-version-mismatch"), so old review code does not run.
6. **The second feature's first crossing is shown as "feature-closeout -> specify"**: a crossing that starts at a
   closed feature's last step. The suite asserts the crossing to specify and pins no name for where it starts.
7. **The scaffold spec does not pass the specify sync's own lint gate**: with the spec still the scaffold, the
   sync refuses for line length in five places of text the human did not write, before any workshop text.
8. **A session from stored records about an hour old is counted as live**
   ("CROSSING_OWNER_UNKNOWN_CONCURRENT 2 live sessions in this project") at the second feature's specify sync.
9. **An open question: an older iteration's records stopped a new feature's review round before a reviewer
   started.** The first hand-made form of the older iteration (not the committed one) ended the round with
   "verification-command-failed:specrew-governance:diagnostics-require-command-scoped-disclosure". It carried
   three things the committed form does not: a plan status that did not match its files, a baseline commit that
   is not in the history, and a derived review block naming a run on a tree that is gone. Which of the three
   stops a round is not found yet. A baseline commit that is gone is what a squash merge or a rebase leaves in a
   real project. To be found by reading, after T023 and the three items owed.
10. **The real upgrade path is not walked here**: install the new module, run the update command on a project
    the older release wrote, start a second feature. Planned as a case for T014, not built.

- **The ledger**: T015 was marked in progress through the task writer before the work (21:40 local on
  2026-12-27) and done at 00:37 local on 2026-12-28. Its clock time was several times its 1.5 points; most of it went to the
  first two findings above.
- **Class closure**: the suite walks a second feature on the stored project on every push, so a change that
  stops a project an older release wrote from reaching a boundary fails it. For the nine open items: NONE yet;
  each needs its own decision.
- **Effort**: 1.5 as sized; the clock time is in the line above.

### DRIFT-037 — The maintainer's answer of 2026-12-27: the fix for the specify refusal's line on a second feature joins as T023 at 0.5 (records)

- **The question**, put by the reviewer session to the maintainer in its own window at 23:04 local on 2026-12-27
  and again at about 23:32, quoted as it relayed them:
  "Decision for you: add this fix to beta45 at half a point (plan becomes 22.25)? Yes (I recommend): it loosens
  a rule and adds none ... No: it goes to the release after, and beta45 ships with the dead end known."
  "207: still one open decision, the second-feature dead end at half a point for beta45. I recommend adding it."
- **The maintainer's words**, typed in the reviewer session's window at 23:34:47 local on 2026-12-27
  (2026-12-27T21:34:47Z) and relayed with that time:
  "207: add it"
  A first form of the line, typed at 23:34:18, had a typing slip in its second word, and a second line about
  another crew's work. The reviewer session relayed both forms and named the later one as the decision's words.
- **The limit, as relayed**: that one fix only, at 0.5. It does not cover the second and third things DRIFT-036
  lists (a typed line's record that depends on the conversation file, and the ledger tracked in a user's
  project), nor the upgrade case planned for T014.
- **T023 joins at 0.5** (FR-074; the defect is DRIFT-036's first item): the plan goes from 21.75 to 22.25 of
  22.25. The cap in `.specrew/iteration-config.yml` is 22.25, with a dated note (override 8); the obligation to
  restore 20 when the iteration closes is unchanged. The retrospective's note about the size (DRIFT-016) covers
  it: the iteration is now 2.25 points above the project's 20.
- **How it is built, by the reviewer session's ruling of 23:34**: a task of its own; red first, with the walk on
  the stored project in the spec-first order as the failing case; one product file under
  `extensions/specrew-speckit`, with the mirror and its hash record; and two cases named by the reviewer session
  (a closed earlier feature whose workshop is complete or skipped does not make the choice ambiguous; the
  feature the feature record names and a scaffold feature that are the same feature count once).
- **Class closure**: NONE — a record of one decision. T023's suite and the walk on the stored project are the
  mechanisms.
- **Effort**: records; none. T023 is sized at 0.5.

### DRIFT-038 — A red CI run on T015's push: the stored project's paths were longer than a tracked path may be (found by CI, fixed)

- **What happened**: the push of `283cef708` (00:46 local on 2026-12-28) turned one of three workflows red.
  Test and Specrew CI passed. Cross-Platform Validation (run 52183301382) failed in one job of eight,
  "Deterministic fake-provider review runtime (windows-latest)", on one test of 41:
  `tests/continuous-co-review/unit/review-public-campaign-command.Tests.ps1`, "normalizes repository token
  identity and candidate dedup for case-insensitive Windows paths":
  "Expected the actual value to be less than 260, because the fallback must budget a fixed 40-character user
  profile plus tracked-path growth, not merely fit the current runner, but got 276."
- **Cause**: the test adds the repository's longest tracked path to a fixed budget of 98 characters and needs
  the sum under 260, so a tracked path may be at most 161 characters. The review round copies the tracked files
  under a folder of the user's profile, where a Windows path ends at 260. Before T015 the longest tracked path
  was exactly 161. The stored project (DRIFT-036) added nine longer ones, the longest 178; eight were under
  one session folder with a 64-character name.
- **Why the crew did not see it**: the case is skipped off Windows, so the registry's Linux shards and the
  crew's runs in WSL skip it; on Windows it runs in that one CI job only; and the suite was not in the task's
  neighbours. The suite is also one the crew does not run on its machine: one of its cases makes and removes a
  folder under the user's real profile.
- **The maintainer's word for the push of the fix**, typed in the crew's window at 01:01:09 local on 2026-12-28
  (2026-12-27T23:01:09Z), after the reviewer session put the question to them (the push word of 2026-12-26 asks
  for the previous push to be green):
  "You may push the fix for the red Cross-Platform Validation run on top of the red push. After that, the same
  conditions as before apply again."
  It covers the fix for the red run. T023 is not pushed with it.
- **The fix**, tests and stored files only, by the reviewer session's ruling of 00:58 (no change to the test's
  budget, no exclusion): two commits, `4bee4a7ca` (two assertions in the suite that walks the stored project,
  red: 2 of 10) and `27ce97b42` (10 of 10).
  - The folder is `tests/fixtures/beta44`. DRIFT-036 names it by its first name,
    `tests/fixtures/stored-project-beta44`.
  - The session folder is stored as `stored-session` in the two places it occurs; `origin.json` holds its
    name and the driver lays it down under that name. Its 25 files are stored byte for byte, and no stored
    file's content changes.
  - The longest stored path is 153. The repository's longest tracked path is again 161, and none is longer.
  - The stored project's README says what the limit is and what keeps the paths under it.
- **The runs** (home hook files unchanged, 19 files): Windows, the suite 10 of 10 with the first layer 84 of 84
  and all nine boundaries; Linux in WSL, 10 of 10 in 184 seconds; neighbours on `27ce97b42`, 44 of 44 by exit code (the structural set among them), 2249 seconds in sum.
- **Two changes to the crew's own push gate** (not a tracked file). It stops on any tracked path longer than
  161 characters. And its lint now reads `.markdownlintignore`, as CI's linter does: before the push of
  `283cef708` it stopped on three stored files that CI does not lint; CI's own lint command, run on the whole
  tree with the cached copy of CI's linter, passed.
- **For the list, as the reviewer session ruled (00:58)**:
  - `review-public-campaign-command.Tests.ps1` writes under the user's real profile. It joins the suites that
    touch the real home.
  - The limit as a product question, by reading and later: what a user's project meets on Windows without
    long paths when its longest tracked path is over the budget, and whether the product says so before a
    round starts.
  - The iteration scaffold writes a person's first name into every project's drift log (the line that tells
    the reader whom to escalate a human decision to; `scaffold-iteration-artifacts.ps1` and its mirror). A
    user of another project is told to escalate to someone they do not know. To be sized by reading; whether
    it joins this release is the maintainer's.
- **Class closure**: the suite that walks the stored project asserts the limit for every stored file on every
  system, on every push. For other files the limit is still judged only by the Windows job; the crew's push
  gate checks it before a push.
- **Effort**: none planned; about an hour of the crew's time and one red CI run.

### DRIFT-039 — T023: on a second feature the specify refusal's line works when the spec is already written (implementation record)

- **Two commits**: `f85ffaecf` (the tests, red: the function suite 18 of 21; the walk on the stored project 6 of
  22 in its first layer and 1 of 10 in the suite around it) and `31b810d28` (the fix: 21 of 21, the walk 86 of 86,
  all nine boundaries, 10 of 10). The first item of DRIFT-036 is fixed by the second.
- **The fix** (FR-074), one product file, `extensions/specrew-speckit/scripts/specrew-conformance-provider.ps1`,
  with the `.specify` mirror and its hash record in the same commit.
  - The features that may own an open workshop question are built by one function,
    `Get-SpecrewWorkshopFeatureCandidates`: the features whose spec is still the scaffold, as before, and the
    feature that `.specify/feature.json` names when it has a workshop file.
  - A feature named both ways counts once. A record that is absent, not JSON, empty, or names a folder with no
    workshop file adds nothing and throws nothing.
  - The resolve is not changed. A closed feature is not active, so it does not make the choice ambiguous; two
    active features are still refused. No check is added.
  - One difference from the project's main resolver, stated in the function's comment: the feature record is
    not compared with the current branch here. The resolve checks each offered feature's workshop state, which
    is what decides.
- **The tests.**
  - `tests/integration/workshop-candidates-name-the-created-feature.tests.ps1` (new, 21 assertions; lane
    `f207-i002-suites` and the CI registry). It takes the two functions from the provider by its syntax tree.
    Cases: a second feature whose spec is written; the record naming the closed feature; a feature offered
    twice; five forms of a record that must add nothing; three spellings of the folder; two open workshops.
  - The walk on the stored project now takes the same order as a new project's first feature: the spec, the
    refused sync, the offered line. The order that settled the workshop at intake, which T015's commit used to
    get past this stop, is removed from the driver. That order is now covered at function level only.
- **The runs** (each with the home hook files unchanged, 19 files):
  - Windows: the function suite 21 of 21; the stored-project suite 10 of 10 with the first layer 86 of 86.
  - Linux in WSL: the function suite 21 of 21; the stored-project suite exit 0, 10 of 10, in 185 seconds; workshop-resolve-prefers-open-feature exit 0.
  - Neighbours on `31b810d28`: 82 of 82 by exit code, 3963 seconds in sum. The list is every suite that names the provider file, the
    structural set, and T015's list. One suite that names the provider was left out and is named here as not
    run: `tests/continuous-co-review/unit/codex-stop-gate-fail-open.Tests.ps1` (the standing rule about Codex
    test runs on this machine; it runs in CI).
  - Not run locally: macOS; the suites inside the review layout.
- **How the commits came to be.** The work on the tests began in a scratch clone at about 23:40 local on
  2026-12-27, after the decision's words were relayed. T023 was marked in progress through the task writer at
  00:38 local on 2026-12-28 and done at 03:12 local on 2026-12-28. The two commits were built three times: on the first push of
  T015, then on the red push, then on the path fix (DRIFT-038); the counts above were measured on the last.
- **Class closure**: the list of features a workshop question may belong to is one function that a suite calls
  on every push, and the walk on the stored project types the offered line on a second feature on every push.
- **Effort**: 0.5 as sized.

### DRIFT-040 — The maintainer's answer on the upgrade walk, and what else reached the list (record; nothing built)

- **The eleventh decision** (spec.md). The tenth thing DRIFT-036 lists is that the real upgrade path is not
  walked. The reviewer session put the question to the maintainer in its own window, quoted as it relayed it:
  "Decision for you: should the upgrade walk be required before beta45 is released? - Yes (I recommend): one
  run, about 50 minutes on a quiet machine. It tests the step every one of your projects will take, and a
  failure there is one you would otherwise meet on the desktop. - No: it runs when ready, for information, and
  does not hold the release."
  The maintainer's word, typed there at 00:47:57 local on 2026-12-28 (2026-12-27T22:47:57Z) and relayed with
  that time:
  "Yes"
- **What it covers.** One more required run in the release walk (T014), and its result in the release text
  (T016). The published 0.40.0-beta44 walks a project to its feature closeout; the candidate's update command
  runs on that project inside the walk's private home; a second feature then starts under the candidate and goes
  through all nine stages, once. It adds no requirement to the product, no gate, form or typed line, and it does
  not change the order of the tasks. The case file is this crew's; the driver side is the CI speed crew's. The
  pack for that walk must be of a head that has T023.
- **Not decided**: what it adds to T014's size. The crew's estimate for its case file is 0.25; the reviewer
  session puts it to the maintainer. The plan's numbers are not changed here.
- **For the list, from the CI speed crew's trial of the upgrade** (relayed by the reviewer session, 00:46 and
  01:15 local on 2026-12-28):
  - The candidate's update on a project that 0.40.0-beta44 made printed "29 advisory finding(s)" about the
    project's own files. Open questions, by reading and later: whether beta44's own update prints the same on
    its own project, and what a person makes of 29 advisories on files they never touched.
  - After its feature closeout a project has six uncommitted files: `.specrew/authority/exhausted-turns.jsonl`,
    `.specrew/handoff-evidence.json`, `.squad/decisions.md`, `.squad/events/lifecycle-events.jsonl`,
    `.squad/identity/now.md`, and `specs/<feature>/closeout-dashboard.md` (the only untracked one). The update's
    own instructions tell people to commit first, so a person who has just closed a feature is asked to commit
    files Specrew left behind. The first of the six is the ledger of DRIFT-036's third item. The release text
    owes this (T016).
- **For the list, on DRIFT-036's second item** (a stored typed-line record stops counting when the conversation
  file is not at the stored path). The crew ran the three kinds on T023's code: the stored project, a second
  feature walked through the build, the conversation file moved away and a new conversation started; and for
  the deferral, the fixture of `tests/integration/signoff-after-typed-deferrals.tests.ps1`.
  - The boundary approval of the open cycle: typing it again does not help. The review command exits 1 with
    the reason `review-budget-verdict-not-confirmed` and says so itself ("Typing the approval again would not
    help, because nothing is waiting for it"); the retyped line is answered with "already approved, so nothing
    was recorded from this reply"; running the sync again opens no crossing. No review round can start. Putting
    the file back at its path restores it.
  - The workshop skip and the product answers: not recovered in the crew's runs. The state falls from complete
    to active. The retyped skip is accepted, but the state stays active because the product answers' record is
    also unconfirmed, and each turn end is blocked until the refusal cap releases it after three. Recording a
    retyped product answer fails with the same words as the approval. The product's text also says to set the
    unrecorded product records aside first; no command does that, and the crew did not move the files by hand.
  - An item deferral that has landed: it survives. The finding ledger still holds nothing open, the sign-off
    sync passes and offers the sign-off, and the stop still counts the deferral.
  - The reviewer session is putting the first two to the maintainer as a proposal for the release after this
    one, and owes them one number from the crew, by reading, after T023 is pushed.
- **For the list, on DRIFT-036's eighth item** (a session counted as live). The CI speed crew walked a second
  feature on the published 0.40.0-beta44 in a new host conversation, on a real Claude Code host with a scripted
  model, after the first session had ended by its own exit (relayed by the reviewer session, 02:30 local on
  2026-12-28). From the spec turn on, the sync printed in 10 turns the note that there are 2 live sessions in
  the project and that the crossing's owner is recorded as unknown. One session was running; the note still
  appeared about 50 minutes after the first session's last activity. A host's own exit removes no session
  record. A second feature in the continued conversation never prints it. Nothing was blocked. So a person who
  closes the host and starts the next feature in a new conversation is told there are two live sessions and
  gets crossings with an unknown owner. The evidence is the CI speed crew's, outside the repository.
- **For the list, on DRIFT-036's third item**: init, after it writes the ignore list, untracks every tracked
  file that matches a pattern of the list, by itself; a person may not expect that. The update command writes
  no ignore list, so a change to the list does nothing for a project that exists today. The crew's sizes by
  reading: 0.5 for init alone with a carve-out and its tests, 0.75 with update.
- **For the list, the first name in the scaffolded drift log** (DRIFT-038): one line and its mirror; no test
  pins the words; 0.25 with one assertion. Whether it joins this release is the maintainer's.
- **For the list, from a downstream project on 0.40.0-beta44** (Claude Code; relayed by the reviewer session at
  02:08 local on 2026-12-28). One iteration's review had ended with its budget spent and ten major findings
  the owner wanted to leave for the next iteration; to close it they were asked for three different typed
  lines at three stops in one sitting, then three approvals.
  1. The stop offered the line for ending the review with major findings open, which beta44 refuses. T005
     fixes it; one more sighting for the release text.
  2. The coverage stop fired for a one-line change to a build-configuration file (an SDK version pin) after
     the last review: it is counted as product source moving beyond the review.
  3. The coverage stop's text shows the human the instructions addressed to the agent; the host prints the
     hook's text, so the human reads both those and the agent's retelling.
  4. In the review stop's list, the sentence about a reply inside a question UI appears twice within three
     lines.
  5. Deferring ten findings takes ten typed lines with sixteen-character ids; there is no line for all of
     them. A note for the ease-of-use work, not a request.
  6. The agent told the human twice that it did not know whether two typed lines in one message are accepted.
     The product's guidance does not say.
  7. The same stop reached the human twice: as the agent's own description, then raised by Specrew.
  Items 2 to 7 belong with the ease-of-use draft for the release after this one; items 3 and 4 are text only.
- **For the CI speed crew, the cost of T015's row in CI.** The stored-project suite takes 501 and 555 seconds
  in the registry's second shard (184 to 200 alone, in WSL), beside the first-layer walk, which went from 348
  seconds to 492 and 541. The shard went from 549 seconds to 705 and 776; the other two take 281 to 388. The
  two walks in different shards would take most of that back. The crew changes no workflow or shard file.
- **Class closure**: NONE - this is a record of a decision and of findings. The decision's run is T014's.
- **Effort**: none planned; the three runs on the moved conversation file took about an hour beside other work.

### DRIFT-041 — The maintainer's answer on four small items, their word to start the review, and what else reached the list (record)

- **The twelfth decision** (spec.md). The reviewer session put four items to the maintainer in its own window
  at 03:14 local on 2026-12-28, quoted as it relayed them:
  "3. Here, in my window: the four small decisions. A plain "yes" takes my recommendations:"
  "- The scaffold line that names you is fixed in beta45 (a quarter point)."
  "- The upgrade walk's case file joins the plan (a quarter point)."
  "- The ledger folder in the ignore list goes after beta45."
  "- The conversation-file blocker: I bring you its size tomorrow, and you decide then."
  The maintainer's word, typed there at 03:16:49 local on 2026-12-28 (2026-12-28T01:16:49Z) and relayed with
  that time:
  "yes"
- **What changes.** T024 (FR-075, 0.25): the scaffolded drift log names no person, test first. T025 (FR-048,
  0.25): the upgrade walk's case file, its own row so that T014 keeps its 2.0. The plan is 22.75 and so is the
  cap (`.specrew/iteration-config.yml`, override 9; the duty to restore 20 at closeout stands). 22 tasks.
- **Placed after beta45 by the same word**: the ledger of typed turns in the ignore list (DRIFT-036, the third
  thing).
- **Not decided**: the records that stop counting without the conversation file (DRIFT-036, the second thing).
  The crew's sizes for the smallest fix, by reading only, sent to the reviewer session at 03:32 local:
  - The workshop skip: a skip typed again is already accepted. What keeps the workshop open is the product
    answers' typed reply, which the skip rule also asks for.
  - The product answers: about 1.0 for a typed answer to count again (when both product files exist, a typed
    reply is read as an agenda confirmation, so the question's phase must go back); or 0.5 for a weaker form in
    which a skip typed in the current conversation stands when the product files exist and their typed reply
    cannot be found. The weaker form lets product answers stand that Specrew can no longer show the human gave.
  - The boundary approval: 1.5 to 2.0 for the approval typed again to count (a second entry for a boundary
    already crossed, the budget grant re-pointed without opening a second budget, and no packet is shown for it);
    or 0.5 by the precedent of approvals recorded before Specrew kept their sender, which the launch accepts and
    journals as unverified: accept an approval whose ledger row exists and whose conversation file is absent.
    That form lets an entry forged with such a row pay for the floor's review rounds; it authorizes no crossing.
    A middle form at about 0.75: the existing line for an allowance reset, typed in the current conversation,
    stands in for the approval that cannot be confirmed.
- **The word to start the review**, typed in the crew's window at 03:16:37 local on 2026-12-28
  (2026-12-28T01:16:37Z):
  "When the remaining iteration 002 tasks are done and CI is green, you may start the review of iteration 002
  without waiting for me. Run the first round, fix its blocking and major findings that concern this iteration's
  own changes, and run the second round. Then stop at the review stop and wait for me. No allowance reset, no
  sign-off, no merge, tag, release or deployment. The push conditions stay as they are."
  The crew's reading is in the plan's Notes. It is not a typed approval line.
- **T023's push**: `4731c02d2..73380a74f` at 03:17 local; Test, Specrew CI and Cross-Platform Validation all
  passed on `73380a74f`. The validator refused the first form of DRIFT-040's Class closure line in the crew's
  gate, before the push; the unpushed records commit was amended.
- **For T014 and T025**: the real-host driver's branch on origin is at `1bd22e4eb` (relayed at 03:18 local on
  2026-12-28, with its CI still running then). It holds the init case with no GitHub command-line tool, the job
  object with what was left running, the walked module's build stamp in the result, and the upgrade case. A
  result names the driver's commit only after its CI has passed.
- **For the list, the turn-end hook's time on a real project** (a downstream project on 0.40.0-beta44, Claude
  Code on Windows; relayed by the reviewer session at 03:25 local on 2026-12-28, from the host's own hook
  summaries of 12 turn ends). The hook took 26 to 48 seconds where a duration was recorded, against its limit
  of 90. In 7 of the 12 it produced output for the agent, so the agent answered and the hook ran again: one
  turn end as the human sees it is then about two minutes. The slowest runs are past half of the limit; a hook
  cut off at the limit would not record a line typed in that turn. The situation was a review stop answered one
  finding at a time, where the product asks for the most typed lines. Not profiled. For the list: what the hook
  reads each time, how its time grows with the conversation, and how close it runs to its limit.
- **Class closure**: NONE - a record of a decision, a word and findings. T024's suite is the mechanism for the
  first item; the upgrade walk is T025's.
- **Effort**: none planned.

### DRIFT-042 — T024: the drift log that Specrew scaffolds for an iteration names no person (implementation record)

- **Two commits**: `f980815d1` (the test, red: 4 of 7) and `e171d0bb0` (the fix: 7 of 7).
- **The fix** (FR-075): one line of
  `extensions/specrew-speckit/scripts/scaffold-iteration-artifacts.ps1`, with the `.specify` mirror and its hash
  record in the same commit. The scaffolded drift log's line about a decision for a human now reads "Escalate to
  the project's human owner for resolution".
- **The test**: `tests/integration/scaffold-names-no-person.tests.ps1` (new, 7 assertions; lane
  `f207-i002-suites` and the CI registry). It reads the author's name from the module manifest, runs the product
  scaffold and the `.specify` copy in a temporary project, and asserts the line and that no file the scaffold
  wrote holds a word of that name.
- **Not changed**: the stored 0.40.0-beta44 project under `tests/fixtures/beta44` holds the old line in two
  drift logs, as beta44 wrote them. Stored files stay as the older version wrote them.
- **The runs** (each with the home hook files unchanged, 19 files):
  - Windows: 4 of 7 failed at the test commit; 7 of 7 at the fix.
  - Linux in WSL at `e171d0bb0`: the new suite 7 of 7; state-lines-nothing-writes 8 of 8; pretag-slice2-smalls
    5 of 5.
  - Neighbours on `e171d0bb0`: 49 of 49 by exit code. The list is T015's list of 44, the new suite, and the
    suites that name the scaffold or the drift log's form.
  - The two suites that read the cap, on the cap of 22.75: `validator-hardening-iteration1.ps1` exit 0 and
    `capacity-grandfather-closed-iterations.tests.ps1` exit 0.
  - Not run locally: macOS; the suites inside the review layout.
- **Times**: marked in progress through the task writer at 03:34 local on 2026-12-28 and done at 04:20 local.
- **For T014 and T025, from the CI speed crew's rehearsal of the upgrade walk** (relayed by the reviewer
  session at 03:33 local on 2026-12-28): the published 0.40.0-beta44 walked to its feature closeout, the update
  to a pack of `4731c02d2` ran in 57.5 seconds with exit 0, and a second feature went through nine stages in a
  new conversation; 48 minutes. The pack's manifest still said 0.40.0-beta44. The crew's answer, agreed by the
  reviewer session at 03:57 local: the release's label and the draft of the release text are written in T016
  before the walk for the record, so that the walked pack carries 0.40.0-beta45; the walk's result is added to
  the notes afterwards in a records commit. A file change only: no tag and no publish.
- **For the list, from that rehearsal**: governance on a project that Specrew itself made prints 64
  "handoff-block-missing" warnings and 1 "review-authorship-unobserved", the same on beta44 and after the
  update; the update prints "consumer-assumption-advisory 29 advisory finding(s); user files preserved", seen
  twice now; the update's own commit holds 17 files in substance (5 scripts and the runtime hash file under
  `.specify`, 6 under `scripts/internal/continuous-co-review`, the team file, the casting registry, and three
  `.gitkeep` files from packing).
- **Class closure**: a suite on every push scaffolds an iteration and fails if a file it writes holds the
  author's name.
- **Effort**: 0.25 as sized.

### DRIFT-043 — The maintainer's choice on the records that depend on the conversation file: the review part is built as T026, the workshop part goes back (record)

- **The thirteenth decision** (spec.md, where the reviewer session's question is quoted). The maintainer's
  word, typed in the reviewer session's window at 03:50:28 local on 2026-12-28 (2026-12-28T01:50:28Z) and
  relayed with that time:
  "1"
  It chose the lighter fix, of two parts at about 1 point, under the condition in the question: build it only
  if it takes a stuck project all the way to its closeout, and bring it back to the maintainer otherwise.
- **The condition, the review part: met.** One run on the stored older project with a control, on T023's code
  (`31b810d28`), in a private home, the home hook files unchanged after it (19 files).
  - The run: a second feature walked to the end of the build; the review round run with the conversation file
    in place, which stands in for what the launch form allows; then the file moved away and a new conversation
    started; then the review record and four crossings, each approval typed in the new conversation as the stop
    offers it.
  - With the file moved: the review-signoff sync exit 0, the stop with no block, the approval offered and
    captured; the same for retro, iteration-closeout and feature-closeout. At the end the last authorized
    boundary was feature-closeout with nothing pending, governance exit 0, 33 hooks and none with a non-zero
    exit. The control, with the file in place, printed the same lines with 32 hooks.
  - So the sync and the boundary matcher do not read the before-implement approval's sender again at the later
    crossings; only the review launch does.
  - Limits: one review round, run before the move. A round launched after the move goes through the form to be
    built, so T026's own walk covers it. The workshop's state read "active" from the move to the end and
    stopped no crossing.
- **The condition, the workshop part: not as the maintainer was told.** By reading: the product answers' typed
  reply is read by the skip check (`workshop-authority-store.ps1`), by the specify gate
  (`scripts/internal/design-analysis-gate.ps1`, an error after the skip is accepted) and by the turn-end
  provider. One rule for the three is 0.75 to 1.0, not 0.5. Not sized: a project that did the whole workshop
  and loses the file before the specify or plan sync, where the same gate also reads the agenda's reply and
  each lens's reply.
- **What is built, by the reviewer session's reading of the decision** (relayed at 04:15 local on 2026-12-28):
  the review part, as T026 (FR-076, 0.5), test first. The workshop part is not built; the reviewer session
  takes it back to the maintainer. The plan is 23.25 and so is the cap (`.specrew/iteration-config.yml`,
  override 10; the duty to restore 20 at closeout stands). 23 tasks.
- **An error of the crew's own, corrected before anything was built on it.** The first two runs were read
  wrongly and reported to the reviewer session at 03:56 local as "the sign-off sync failed" and "an approval
  entry with no typed line behind it". The scratch script ran the review-signoff crossing twice: the part
  copied from the walk's review stage already held the whole crossing, and the script printed only its own
  second sync. The entry was the approval the walk's human typed in the new conversation. Corrected to the
  reviewer session at 04:03 local, the script corrected, both runs repeated; the result above is from the
  repeated runs.
- **For the list, seen in these runs.**
  - A review-signoff sync run again after that crossing is approved halts on markdownlint MD013 at the plan's
    task table lines (110, 110, 98 and 130 characters), with the file in place as with the file moved. The
    first sync does not. The cause was not looked at.
  - In a project whose conversation file is gone, a turn end that is not a boundary stop carries the "workshop
    record repair" block, released after three.
- **Class closure**: NONE - a record of a decision and of the runs behind it. T026's two suites are the
  mechanism.
- **Effort**: none planned; T026 is 0.5.

### DRIFT-044 — T026: a review round still starts when the conversation file of its before-implement approval is gone (implementation record)

- **Two commits**: `8c632e6f1` (the tests, red: the function suite 11 of 28, the walk 4 of 11 on Windows) and
  `807e0ea43` (the fix: the function suite 28 of 28, the walk 24 of 24 on Windows).
- **The fix** (FR-076), the launch form and only it:
  - `scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1`: one function, called on both
    paths of the launch check (a stored planned grant; the floor), after the rule for records of an older
    release and before the full check.
  - `scripts/internal/bootstrap/HumanAuthorityStore.ps1`: a reader (the turn's last ledger row that names a
    conversation file, returned only when nothing is at that path) and a journal writer (reason
    `conversation-file-absent`, sender unverified, with the turn, the authorization and the host).
  - The approval is accepted only when its journal row was written. The rule answers "no" on any error, a store
    older than the rule included, and the full check then decides as before. The boundary matcher and every stop
    line are not changed.
- **The status health line**, inside T026 by the reviewer session's ruling of 04:42 local on 2026-12-28, with
  no change of size: a new journal reason counted under a sentence that tells the person to update Claude Code
  would make the product say something untrue about a case this task creates.
  `extensions/specrew-speckit/scripts/shared-governance.ps1`, with the `.specify` mirror and its hash record in
  the same commit. These rows have a sentence of their own on the same line, counted by approval and by
  launch: "Review approvals: 1 before-implement approval used for 1 review launch that Specrew could not confirm
  you typed, because the conversation it was typed in is not on this machine (it was moved or cleaned away, or
  the project was opened somewhere else). The review ran all the same, and every later step still needs a line
  you type. Nothing needs doing if you gave that approval; if you did not, do not sign the review off." The
  older sentence is as it was and counts only its own rows. Text only: no gate and no refusal.
- **The tests**, both in the CI registry:
  - `tests/unit/review-launch-conversation-file-absent.tests.ps1` (new, 28 assertions; lane
    `f207-i002-suites`), on both paths. The file not at its path: accepted, journaled once. A file at its path
    that does not hold the message, and an empty file at its path: refused. A turn with no ledger row, a row
    that names no file, an entry that names no turn: refused. The shared sender check and its read-only form
    still refuse the same approval and journal nothing, which is what shows that the loosening is at the launch
    only. With the file back the full check accepts and nothing more is journaled. The status line's sentence,
    its count by launch, both kinds on one line, and the older sentence unchanged.
  - `tests/integration/lifecycle-walk-moved-conversation.tests.ps1` (new; lane `f207-i002-walk-older`): the
    stored older project, a second feature to the end of its build, the file moved before the first round, a new
    conversation, then the round and the four crossings. It asserts that the full check accepts the approval
    before the move and refuses it after, so the round that runs is the launch form's doing.
- **CI prices**, by the same ruling (data, not a workflow or shard rule):
  `tests/support/f198-registry-durations.json` prices the older-project walk at 452.1 s from the last green run
  (`52209780655`, where it ran beside the first-layer walk in one shard, which took 717 s). The registry then
  puts the older-project walk and the new walk in shard 2 and the first-layer walk and the stored-times walk in
  shard 3, with the three shards estimated at 594, 594 and 597 s. The new walk has no CI measurement yet and is priced at the default until its first
  green run. The first-layer walk stays at its stored 247.6 s for this push: a time measured beside another walk
  is not its price. By the reviewer session's later ruling of the same morning, after the first green run with
  the walks in separate shards all four walk prices are set from that one run, in a single data commit.
- **The runs** (each with the home hook files unchanged, 19 files):
  - Windows, the function suite: 11 of 28 failed at the test commit; 28 of 28 at the fix.
  - Windows, the walk: 4 of 11 failed at the test commit in 315 s (the launch refused, nothing journaled, no
    round, the feature not closed). At the fix 24 of 24 in 501 s: one round, complete and valid, from the
    walk's stand-in reviewer; review-signoff, retro, iteration-closeout and feature-closeout approved in the
    new conversation; 33 hooks and none with a non-zero exit.
  - Linux in WSL. The fix commit was built twice: its first form counted the approvals of the status line with
    a sort that the path-identity guard refuses in product code, so the count became an ordinal set and the
    commit was rebuilt; neither form was pushed before this push. On the first form: the walk 9 of 9 in 176 s
    with other runs beside it, ending where the review runtime refuses for the missing cgroup, after the
    approval was accepted; review-launch-verdict-sender, review-launch-legacy-verdict (18),
    review-launch-legacy-grant (12), f198-registry-shards (20) and test-home-isolation all exit 0. On the pushed
    form, which differs in four lines of the status line's function: the function suite 28 of 28,
    authorization-sender and path-identity exit 0; the walk was run again on it and passed (9 of 9 in 195 s).
  - Neighbours on the fix commit: 103 of 103 by exit code, each suite in its own process, one after another.
    The list is T015's list of 44 with the structural set, the suites that name the launch check, the sender
    check, the unverified journal, the authority store or the status line, and the two new suites.
  - Lane `f207-i002-suites`, the sum of its eleven suites in that run: 703 s of its 720 (the split is owed
    when a quiet run passes 600). The run had other runs of the crew's beside it (a probe walk, then T020's
    neighbours and a Linux run), so this is not a quiet figure. Lane `f207-i002-walk-older`: its two walks took
    1105 s (559 and 546) in that run, of its 1500.
  - Not run locally: macOS; the suites inside the review layout; the five suites that start the real host
    programs; and, of the suites that name the authority store, `codex-capture-line-agrees-with-record.tests.ps1`
    and `codex-stop-gate-fail-open.Tests.ps1` (no Codex test run on this machine) and
    `review-public-campaign-command.Tests.ps1` (it touches the real home).
- **Limits**:
  - On a Linux with no cgroup the review runtime cannot start, so the round and the four crossings after the
    move are proven on Windows only; the Linux run proves that the approval is accepted and journaled.
  - The workshop part of the same finding is not built (DRIFT-043). In the walk, the turn in which the round
    runs ends with the block about product answers with no recorded typed reply; the suite prints it as seen
    and does not assert it.
  - A person who does not know why the line appears has only the status line to tell them; the release text
    (T016) says the same and says what to do.
- **Times**: marked in progress through the task writer at 04:22 local on 2026-12-28 and done at 06:56 local.
- **For T014, T016 and the list, from the reviewer session at 04:45 local on 2026-12-28**:
  - The CI speed crew's second rehearsal of the upgrade walk passed on a pack of `73380a74f`: the published
    0.40.0-beta44 walked to its closeout, the update ran in 34.6 s with exit 0, and a second feature went
    through nine stages in a new conversation; 52 minutes. The update's own commit holds 18 files, the 17 of the
    first rehearsal and `specrew-conformance-provider.ps1`, which is T023. Their walk settles the workshop
    before the spec, so it does not exercise T023's own case; the stored-project suite proves that one.
  - The driver on its branch is now `708b393b9`: it counts the update's own commit in its changed files, keeps
    the update's whole output, and compares the installs itself.
  - The update's 29 advisory lines are all "Consumer assumption" warnings about files that Squad or Spec Kit
    own, in a project Specrew made itself, so a person who updates is told to edit files they did not write.
    Whether 0.40.0-beta44's own update prints the same is not checked. A candidate for T016's known issues: what
    the lines mean, and that nothing needs doing.
  - For the walk for the record the pack is to be made the way the publisher makes it.
- **Class closure**: a suite on every push moves the conversation file away before the first round and walks
  the stored project to its closeout, and the function suite pins each case that must stay refused.
- **Effort**: 0.5 as sized, the status line and the price data included.

### DRIFT-045 — T020: the closeout guidance no longer tells the agent to write what the closeout gate refuses (implementation record)

- **Reproduced first**, on `807e0ea43`, in a scratch clone with a private home (392 s; the home hook files
  unchanged, 19 files). The walk's first layer took one feature to its approved retrospective. Then, as item 1
  of the guidance said, `**Iteration Status**: complete` was written into the iteration's state.md and
  committed, and the iteration-closeout sync was run. It ended with exit 1: "[iteration-state-truth-gate]
  Boundary sync 'iteration-closeout' refused ... state.md for iteration 001 says Iteration Status 'complete',
  but the last authorized boundary is 'retro' ... and no closeout is pending". The guidance asked for the state
  that the gate refuses.
- **Where the line really comes from**: the task writer writes `blocked`, `executing`, `ready-for-review` and
  `not-started`, never `complete`. The sync writes `Iteration Status: complete` itself, when the closeout is
  authorized. So an agent has no reason to write it, and one that follows the old text cannot get past the gate.
- **Two commits**: `8d4b48ecf` (the test, red: 2 of 25) and `4a2ae0dfc` (the fix: 25 of 25). They were built
  and run on `807e0ea43` as `2b0e3603e` and `7f8edbabe`, before T026's records commit, and moved onto
  `ee467f6e9` with their content unchanged: the fix's change is the same by `git patch-id`, and the two fix
  commits' trees differ only in the five record files of `ee467f6e9`.
- **The fix** (FR-071), a change of text only: item 1 of
  `extensions/specrew-speckit/refocus/iteration-closeout.md`, with the `.specify` copy and its hash record in
  the same commit. It now reads: "Specrew writes `Iteration Status: complete` in state.md when the human
  approves the closeout. Do not write it yourself: the closeout sync refuses a state.md that already says it."
  The rest of the item is as it was. No check is added or changed. No test held the removed words.
- **The test**: a case added to `tests/unit/crossing-mirrors.tests.ps1`, which is in the CI registry. With the
  last authorized boundary at the retrospective, the gate refuses `Iteration Status: complete` with one issue
  and accepts `ready-for-review`; the sync for an authorized closeout writes `complete` itself; and both copies
  of the guidance name the line once, say that Specrew writes it when the human approves the closeout, say not
  to write it, and say that the closeout sync refuses it.
- **The runs** (each with the home hook files unchanged, 19 files):
  - Windows: the suite 2 of 25 failed at the test commit; 25 of 25 at the fix.
  - Neighbours on the fix commit as first built (`7f8edbabe`): 63 of 63 by exit code. The list is T015's
    list of 44 with the structural set, and the suites that name the guidance, the refocus digests or the
    crossing mirrors.
  - On the branch tip after the move (`6e7fcb4dd`, which also holds the two commits of DRIFT-046): 16 of 16
    by exit code. They are the task's suite, three refocus suites, the structural set (path-identity,
    twin-copy-parity, ProviderMirrorParity, deployed-extension-integrity, specify-mirror-record, the lane
    guard, the registry shards suite, test-home-isolation, self-leak-lint) and three suites of the
    verification plan.
  - Linux in WSL, on `7f8edbabe`: crossing-mirrors 25 of 25; refocus-digests,
    extension-deploy-refocus-digests and refocus-catalog exit 0; refocus-engine failed one case, the same on
    the pushed head before this task (see the list below).
  - Not run locally: macOS; the suites inside the review layout; `tests/integration/refocus-dispatcher.tests.ps1`
    (it runs the real dispatcher with no private home); the five suites that start the real host programs.
- **For the list**:
  - The refusal prints the time of the last approval with no zone mark ("approved 12/28/2026 03:12:28"). It is
    text shown to a person, so the UTC rule does not forbid local time there, but nothing says which zone it is.
  - The refocus suites (`refocus-catalog`, `refocus-channels`, `refocus-digests`, `refocus-engine`,
    `refocus-dispatcher`) are in no workflow, no lane and not in the CI registry, so nothing runs them on a
    push. The crew ran the first four here; it changes no workflow.
  - `refocus-engine` fails one case on Linux ("absolute and traversal paths each warn SOURCE_CONFINED": one
    warning where two are expected), the same on the pushed head before this task. Its fixture names a Windows
    absolute path and a traversal written with backslashes. Read afterwards (`Test-RefocusConfinedPath`): the
    check splits on both slashes, so the backslash traversal is refused on Linux too, and that is the one
    warning; the Windows absolute path is not a rooted path on Linux and resolves under the project. A path
    rooted on Linux is refused by the same line. So the fixture is Windows-shaped and the engine has no gap
    by this reading; the suite runs in no push job.
- **Times**: marked in progress through the task writer at 05:04 local on 2026-12-28 and done at 07:28 local.
- **Class closure**: the case reads both copies of the guidance on every push and fails when item 1 again asks
  for a state the gate refuses, or stops saying who writes the line.
- **Effort**: 0.25 as sized.

### DRIFT-046 — The four walks' CI prices from one run, the suites lane split in two, and when the review may start (records)

- **The walks' prices** (commit `f5c09a0ea`, data only: `tests/support/f198-registry-durations.json`).
  - Run `52228612663` on `ee467f6e9` was the first green run with the two long walks in separate shards. Its
    three shard jobs took 332, 645 and 732 s. On `dfdc7e6cf` they took 277, 717 and 286 s.
  - Each walk's time is from its own PASS line in that run: the older-project walk 397.4 s and the
    moved-conversation walk 390.7 s in shard 2; the first-layer walk 473.8 s and the stored-times walk 187.0 s
    in shard 3.
  - The stored prices were 247.6 (first layer), 88.2 (stored times) and 452.1 (older project, measured beside
    another walk); the moved-conversation walk had none. Shard 3 was the long one because two of its prices
    were about half of what the walks take.
  - The commit sets the four prices from that one run and adds one `built_from` entry that names it. With them
    the registry estimates the three shards at 609.0, 612.2 and 612.1 s, with the first-layer walk in shard 2
    and the other three walks in shard 3. An estimate, not a measurement: the next run's shard times are
    reported to the reviewer session.
  - No workflow, shard count or rule is changed; those are not the crew's.
- **The suites lane is split** (commit `6e7fcb4dd`, `.specrew/verification-plan.json` only).
  - In the neighbour run of DRIFT-044 the eleven suites of `f207-i002-suites` took 703 s of the lane's 720,
    with other runs beside it. A lane that passes its limit in a review's preflight ends the round before a
    reviewer starts.
  - The standing rule was to split the lane when a quiet run passes 600 s, with no raise. The reviewer
    session's ruling of 2026-12-28 (routine, clock read 07:18:44 local): "split it now, before the first
    round, without waiting for a quiet figure ... A split costs nothing and a lane that times out in the
    preflight costs two hours and a round. Measure both halves in your layout run and report them; no limit
    is raised."
  - `f207-i002-suites` keeps the five suites of T001, T021, T002, T003 and T004 (426 s in that run) and its
    720 s limit. `f207-i002-suites-b` holds the six of T005, T006, T022, T023, T024 and T026 (277 s in that
    run); its limit is 570 s, twice the measured time rounded up. The plan has 21 lanes.
  - The second lane's label also describes the suites of T023, T024 and T026, which the lane ran and its label
    did not describe.
  - Both halves are measured in the review layout before the first round is asked for.
- **Checked** on `6e7fcb4dd`: the 16 suites named in DRIFT-045, with the home hook files unchanged (19 files).
  The lane guard passes: every suite is still named by a lane.
- **When the review may start** (the reviewer session's reading, same message; routine, not an approval). The
  maintainer's typed line of 2026-12-28 (stored 01:16:37Z) lets the review start "when the remaining
  iteration 002 tasks are done and CI is green". T014, the real-host walk's cases, is one of those tasks. The
  reviewer session reads it this way, so that the review and the walk do not wait on each other:
  - For the purpose of starting the review, T014 is done when the fix cases have walked (red on the published
    0.40.0-beta44 for the cited reason, green on a pack of the branch head) and the walked case files are
    committed and pushed with the folder's note of what is not walked.
  - The walk for the record is a separate, later step. It runs on the head after the review's fixes and
    before the tag, and its result goes into the release text in a records commit.
- **The first launch** (same message). The round starts the reviewer hosts in the order the budget grant
  holds, Codex first. The reviewer session reads the earlier stop on Codex as a stop on test runs that drive
  Codex in a fresh home, and a review round that starts the installed Codex as its reviewer as the product's
  ordinary use; it tells the maintainer this reading before the launch. Its conditions: if the Codex reviewer
  does not start, or ends with a sandbox, sign-in or setup error, the crew stops there with no retry, no
  repair, no change of host order and no second launch, and reports the reviewer's own output; no real-host
  walk runs during the preflight lanes; a launch that asks for a typed line is a stop.
- **Class closure**: the lane guard fails a push that leaves a suite out of every lane, so a split cannot drop
  one. The registry's shard suite reads the price data on every push.
- **Effort**: none of its own; counted inside T026 and the review preparation.

### DRIFT-047 — T014, T025 and T016 before the walk for the record: who walks, the case drafts, the release text with its label, and three things found on the way (record)

- **Who walks** (the reviewer session's ruling, 2026-12-28, routine and inside the plan): the CI speed crew walks,
  this crew writes the cases and reads the results. This crew makes no environment for the driver. A case goes
  into this branch only after it has been walked once; a part the driver lacks is the CI speed crew's to build.
  Every case that claims to show a fix is run on the published 0.40.0-beta44 and on the candidate: red there for
  the reason the records name, green here. A case that is green on both stays as a regression case and is not
  cited as proof.
- **The cases**, as drafts outside the repository, and the CI speed crew's checked copies of them:
  - Must walk before the release: the nine stages on the candidate; the upgrade (T025; green on both by its
    nature, so a regression case); init without the GitHub tool (the CI speed crew's own); a round with one
    major finding ending on the offered line (T005); the sign-off opening after a typed deferral (T006); the
    hardening deferral's offered line opening the closeout (T003); and a case of the CI speed crew's for the
    time zone (T001): a task not yet built is deferred by a typed line after the tasks approval, east of UTC.
  - Walked if the parts exist: a closed iteration named explicitly reported as history (T004; the scope a
    stored project can hold); the review override recording no decision (T011); the retro scaffold leaving no
    draft (T010), which the nine-stage case on the candidate shows.
  - No case, with the suite that stands for each: T023, T026, T022, T024, T020, T008, T021, T017 and T019.
  - Not walked on a real host, and the release text says so: the changed-files scope of T004 (a stored project
    has one branch and no remote, so that check has no base and judges the whole project, which left closed
    iterations out before the fix too); Codex and Copilot CLI, whose programs are stand-ins in the real-host walk.
- **Two things the drafts had wrong, found by the CI speed crew's runs on 0.40.0-beta44 and confirmed here by
  reading the candidate**:
  - A closeout sync refused for an open hardening concern exits 0, on the candidate as on beta44. It is written
    so (`Write-SpecrewCloseoutHardeningMintRefusal`: "the sync still exits 0 with no crossing"); the text
    "crossing was not opened" is the sign. The other closeout refusal, the state-truth gate of T020, exits 1.
    **For the list**: an agent that reads only the exit code takes the first for success. Not for this release:
    a change of an exit code that hosts may rely on is the maintainer's.
  - On beta44 that refusal named two edits of the gate file and offered no line; the typed line came from the
    project's guidance file. Typed all the same, east of UTC, it was answered "already addressed or not
    applicable", and no refused capture appeared: the deferral reads the row before it reads any time. So the
    hardening case shows the one definition (D-8), not the time zone (E221). The crew's draft note had said the
    line would be refused for its time first; that was wrong, and the release text's D-8 sentence was corrected.
- **The release text and the label** (`aab840383`): `Specrew.psd1` carries `beta45` and its gallery notes, the
  banner test expects `0.40.0-beta45`, `CHANGELOG.md` has its section, and
  `docs/release-notes-v0.40.0-beta45.md` is written. A change of files only: no tag and no publish. It lands
  before the walk for the record so that the walked pack carries the label.
  - **When the three tasks are done** (the reviewer session's reading of 2026-12-28, routine; the one for T014
    is in DRIFT-046). T016 is done when the label and the release text are pushed and green. The notes' sentence
    "Its result is added here when it has run" is replaced by the result of the walk for the record in a
    records commit that is **owed before any tag**; the review's scope file names it as a known limit. T025
    is done when its upgrade case has walked once and the walked file is committed. The three are marked done
    in the records commit that brings the walked cases in.
  - The lines that report a decision were put to the reviewer session before the commit. Its answers: the two
    findings of round 17 are printed as moved to the release after this one (DRIFT-002); the two sentences of
    beta44 about the stable release stay as printed; the two `specrew start` files the release check leaves
    out are printed as a fact, with no decision attributed for this release. **Open, the maintainer's**:
    whether that exception stands for beta45. The workflow's own comment says it was for beta42 only.
  - A sentence for the people already stopped by E220 is in the section "If beta44 stopped you".
- **The runs for the release commit** (each with the home hook files unchanged, 19 files). It was built on
  `7f8edbabe` as `76eb4e1f6` and moved onto `c8dd448cf` with its content unchanged (the same change by
  `git patch-id`).
  - On the first form: 54 of 54 neighbours by exit code. The list is T015's list of 44 and ten suites of the
    version label, the packaging and the emitted text.
  - On the moved commit: 20 of 20 by exit code, the banner and version suites, the packaging and file-list
    suites and the structural set; and `review-preflight-home`, which runs the hook deployer, 12 of 12 in a
    private home.
  - Not run locally: Linux and macOS (CI runs both), the suites inside the review layout, and the standing
    list of suites that start a real host program or write the home.
- **The question whether a later feature dead-ends when the first conversation is gone** (the reviewer session's,
  after Claude Code's documentation: a conversation's file is deleted once it is older than `cleanupPeriodDays`,
  30 days by default). It does not.
  - Run: the stored beta44 project in a clean clone of `807e0ea43` with a private home, the first feature's
    conversation file moved away before anything of the second feature, a new conversation, then the first
    layer's stages. Specify (with the offered skip line), clarify, plan, tasks, before-implement, the build, one
    review round and the review sign-off were all approved; 26 hooks, none with a non-zero exit; no workshop
    block at any turn end; the home hook files unchanged (19 files).
  - Reading: the specify gate reads the product answers' receipt of the feature being specified
    (`design-analysis-gate.ps1`, the call with that feature's own name), and its one caller is the boundary
    sync at the specify step. A later feature's answers are typed in its own conversation.
  - So the workshop half of DRIFT-036's second item needs the file to go missing between a feature's workshop
    and that feature's specify approval. After that, only the turn-end block is left, for that same feature.
    Its counter is kept for each host session, so by reading a new conversation starts the count again.
  - The release text names the host's clean-up first and says what a person can do.
- **The reading owed since DRIFT-036, its ninth item** (which of three record defects stopped a review round
  before a reviewer started). By reading only:
  - A round ends that way when the `specrew-governance` command of the project's verification plan fails. In a
    project that command names no scope; on a branch with no `origin` remote the base does not resolve and the
    whole project is judged, an open older iteration included.
  - The derived review block is a cause: the check compares the block in review.md with what the project's
    review store derives now, for the project and not for the iteration, and any difference is an error. A block
    that names a run which is gone, or is no longer the newest, cannot match.
  - The baseline commit that is not in the history is not a cause: both of its readers accept a missing commit.
  - The plan status that did not match its files: not settled. That first form of the iteration was not kept.
  - Why the committed form passes a round although the whole-project check fails on it in the project: the rule
    "accepted, but no campaign result" applies only where a review store exists under the root being judged,
    and by this reading it does not in the round's frozen copy. Not run.
  - In the release text as a known issue, marked as read and not run.
- **For the list**:
  - The refocus suites and the two `specrew start` files are run by no push job (the second start file is, as
    its own step).
  - Of the files a project commits, only `.specrew/authority/exhausted-turns.jsonl` holds the conversation
    file's path; `turn-senders.jsonl` beside it does not. Whether Specrew works with the folder ignored was not
    read to the end, so the release text does not advise it.
  - Two things an agent meets after a review stop, seen by the CI speed crew on 0.40.0-beta44 and the same on
    the candidate by reading (no line of either message changed since the beta44 tag). A recorded answer to a
    review stop comes back under exit 1 and the heading "SPECREW CO-REVIEW DID NOT RUN" (reason
    `review-tree-unchanged`), and its text says "Nothing was launched, recorded or spent" right after saying
    that the answer was recorded. And the answer to a stop needs the feature's name ("Specrew does not know
    which feature you are answering for"), while a round starts without it and the stop does not say so.
    Candidates for the release after.
  - A typed deferral of a hardening concern refused east of UTC with "the human did not type this line" was
    seen in a downstream project, reported by the maintainer on 26 Dec; with the machine's zone set to UTC the
    same line was recorded. So the release text's E221 entry keeps "a hardening concern", although the
    real-host case for a hardening concern shows D-8.
- **Class closure**: NONE - a record of rulings, drafts and readings. The walk's result is T014's.
- **Effort**: T014, T016 and T025 as sized; the probe and the two readings took about an hour beside other work.

### DRIFT-048 — T014, T025 and T016 done: the cases walked on a real host and committed, and what the walks found (implementation record)

- **Done, by the readings in DRIFT-046 and DRIFT-047**:
  - T016 at 07:58 local on 2026-12-28: the label and the release text were pushed as `aab840383` with
    `1b34100eb`, and Test `52234020747`, Cross-Platform Validation `52234020671` and Specrew CI `52234020662`
    are green on `1b34100eb`.
  - T014 and T025 at 10:38 local, with this commit: the walked case files are in `tests/real-host/cases/207/`
    with the folder's note. All three through the task writer; their plan rows are done as sized.
- **Who walked and how**: the CI speed crew, on 28 Dec 2026 from 06:40 to 10:22 local, with real Claude Code
  2.1.358 in a terminal on Windows, a scripted model and a scripted reviewer (no real model was called). Its
  hand-over report was read by the reviewer session and by this crew. Three modules: the published
  0.40.0-beta44; a pack of this branch at `73380a74f`; a pack at `1b34100eb`, label 0.40.0-beta45. Both packs
  were made as the release makes its package. The driver commits are `61c70d296` (for `73380a74f`) and
  `17aac08ef` (for the other two) on `devops/real-host-walk`, local to that machine until the branch is pushed.
- **The results**. Every red is the product's own text or its stored record, none a timeout.
  - Red on beta44 and green on `73380a74f`: `one-major-ends-on-offered-line` (T005),
    `signoff-after-typed-deferral` (T006), `hardening-deferral-is-recorded` (T003, the one definition),
    `review-override-records-nothing` (T011), `closed-iteration-named-is-history` (T004, named explicitly).
    These five were not walked on `1b34100eb`. The reviewer session accepted that head for starting the review,
    named as such: the fixes those cases show have not changed since that commit.
  - Red on beta44 and green on `1b34100eb`: `hardening-deferral-opens-closeout` (T003) and
    `typed-deferral-east-of-utc` (T001; beta44 "the human did not type this line" with one refused capture, the
    candidate one recorded decision and none refused, at UTC+2).
  - The nine stages: green on all three. On the two candidates they pass without the step that removed the retro
    scaffold's `.pending` files, which is T010's case; beta44 was walked with that step.
  - `upgrade-from-beta44` (T025), the file unchanged: green on `1b34100eb`. The update exits 0 with 16 files
    changed; 85 of 85 checks in 24 turns; eighteen approvals in order, nothing pending, governance 0. It is the
    upgrade walk and proves no single fix.
  - Init without the GitHub tool (T022), by the driver's own test and not a case file: green on a pack of
    `50d1e8006` on 27 and 28 Dec, red on beta44 both times (exit 4, "Missing required dependencies: gh"). Not
    walked on a later commit; `scripts/init` and `scripts/specrew-init.ps1` do not differ between `50d1e8006`
    and `1b34100eb` (checked with `git diff`). Today's walks had a stand-in for `gh` that refuses, so they do
    not show init without one. It stays in the set owed for the final head.
  - What beta44 said in each red case is in the folder's note, beside the case.
- **The files**: eight case files, copied unchanged. The SHA-256 of each committed file equals the one in the
  hand-over report (checked on the staged content, which has LF line ends); the note lists them. The driver
  stays on its branch, and the note says the cases run with it until both are on `main`.
- **The reviewer session's rulings on the report** (2026-12-28, clock read 10:27:58 local; routine):
  - `closed-iteration-named-is-history`: the candidate's check exits 0, but the driver keeps that check's
    output only when it fails, so the history line was not seen on a real host. Accepted as a stated limit, no
    further walk; `tests/integration/validator-scope-closed-iterations.tests.ps1` proves the line.
  - The two steps the scripted agent takes in every walk are not to be lost (below).
  - The facts for the release text go into it; "Validated on" may say what was walked, on which head, with the
    plain limits. The walk for the record on the final head is still owed and still named as owed.
- **The two steps of the scripted agent in every walk**, read against the product:
  - It replaces the task notes the review scaffold writes ("Review delivered output against FR-001 and adjust
    verdict if needed."). The scaffold's own line tells an agent to do that, so this is no finding. The driver's
    branch holds a later case for whether a record that keeps those lines is refused before the sign-off.
  - It puts the derived independent-review block into `review.md` by calling the function that derives it. The
    review sign-off guidance (`extensions/specrew-speckit/refocus/review-signoff.md`, item 5) names the block and
    does not say how to get it; the governance check prints the block and says to paste it unchanged when a
    record lacks it. So an agent gets it from a refusal or a warning, not from the guidance. **For the list**,
    and a known issue in the release notes with what to do.
- **The release text, changed in this commit**: after the line that ends a review with a major finding, the
  sign-off opens with the ordinary approval (seen on `73380a74f` in a trial case of the CI speed crew's, four
  turns; beta44 was not walked with it); "Validated on" says what was walked on which commit; the known issue
  above. The sentence "Its result is added here when it has run" stays, and stays owed before any tag.
- **The review's scope file** is committed with this: `docs/review-scope/207-i002-round-1.md`.
- **The lanes before the first round**, run in the review's own layout on `1b34100eb` on a quiet machine, with
  the home hook files unchanged (19 files) and a name lookup answering before and after:
  - The reviewer session's ruling (2026-12-28, routine): a round that ends in its preflight spends none of the
    grant's rounds (iteration 001's DRIFT-035; the pinned engine leaves such a run out of both counts), so
    only what this iteration added is rehearsed, not all the lanes.
  - `f207-i002-suites` 490 s of 720; `f207-i002-suites-b` 302 s of 570; `f207-i002-walk` 832 s of 1500;
    `f207-i002-walk-older` 1306 s of 1500. All four exit 0. Before them, of a full run that was stopped on that
    ruling: the governance lane 25 s of 180 and `f203-i001-suites` 767 s of 1620, both exit 0.
  - `f207-i002-walk-older` was too near its limit, so `86243edf0` splits it: the walk on the stored older
    project keeps the lane and its 1500 s, and the walk with the conversation file moved is in
    `f207-i002-walk-moved` with 1320 s (half of 1306 is 653; twice that, rounded up). The plan has 22 lanes.
  - **Each walk's own time in the layout was not measured.** The lane runner keeps a lane's output only when the
    lane fails, so the 1306 s is known only for the two walks together. "Half of 1306" is an estimate. What
    supports it: the two walks took 559 and 546 s in the neighbour run of DRIFT-044 and 397.4 and 390.7 s in CI
    run `52228612663`, 50.6 and 50.4 percent for the older-project walk. By that share the older-project walk is
    about 660 s of its 1500 and the moved-conversation walk about 645 s of its 1320. The reviewer session's
    line (routine): the limits hold while the first is under about 900 s and the second under about 790 s. The
    first round's preflight runs each walk in its own lane and so measures both.
  - The 22 text and structural suites on `9e8602c29`: 22 of 22 by exit code, the home hook files unchanged.
  - **A correction to iteration 001's DRIFT-035**, which says the engine runs the lanes on the stripped tree.
    By reading the pinned engine and a stored run record: before the lanes, the engine restores every tracked
    file of the head under a stripped path into the working tree, not the index (symbolic links and the plan
    file left out), and gives each lane a fresh temporary home. The crew's first rehearsal of this iteration
    left that step out and its governance lane failed at once on a missing team file; the run was stopped and
    the layout corrected. Not the product's failure.
- **For the list**, from the walks:
  - The command that relays the line typed at a review stop needs the feature's name; a review round does not
    (also in DRIFT-047).
  - `review --live` exits 0 for a round that found a major finding.
  - From about 08:25 to 10:03 local the walking machine was slow, on beta44 as on the candidate: every command
    took about twice as long and about once a minute one waited 20 to 30 s more. The reviewer session found the
    machine's network unreachable in that time. Nothing in the numbers points at this iteration's changes. So
    with no network, commands that Specrew starts wait tens of seconds each; which program waits is not known.
    A person on a laptop without a network would meet it at every turn end.
- **Class closure**: the cases are in the repository and run with the driver; the walk for the record repeats
  all of them on the final head. No CI job runs them: a job is the maintainer's word on the workflow.
- **Effort**: T014 2.0, T016 0.5 and T025 0.25, as sized.

### DRIFT-049 — Review round 1 of iteration 002: three major findings fixed red first, two minor ones recorded, and what the round showed (record)

- **The word**: the maintainer's typed line stored at 2026-12-28T01:16:37Z (03:16:37 local; DRIFT-041): start the
  review without waiting, run the first round, fix its blocking and major findings that concern this iteration's own
  changes, run the second round, then stop at the review stop. No allowance reset, no sign-off, no merge, tag, release
  or deployment. The crew types no approval line.
- **The launch**: 12:01:17 local on 28 Dec 2026, on `dcc32ef1f` with Test, Cross-Platform Validation and Specrew CI
  green on it, after the reviewer session's confirmation. The engine is the pinned one at `41b99bfc5`. Campaign
  `cmp-207-show-stopper-fixes-i002`, a budget of four rounds, host order Codex then Copilot. No typed line was asked.
  Scope file `docs/review-scope/207-i002-round-1.md`. Run `run-20261228-100124716-7a8b6212`.
- **The preflight**: all 22 lanes passed; the engine's own line gives 10,262.1 s for it. The engine records no time
  for a lane that passes, so the times below were watched from outside at 10 s steps and are not its record.
  - This iteration's lanes: `f207-i002-suites` about 510 s of 720, `f207-i002-suites-b` about 275 of 570,
    `f207-i002-walk` about 718 of 1500, `f207-i002-walk-older` about 586 of 1500, `f207-i002-walk-moved` about 590 of
    1320. The last two are each walk's own time in the review's layout, which DRIFT-048 said was not measured.
  - `f203-i001-t008-suites` took about 1268 s of its 1500, 85 percent. The reviewer session ruled that no new case
    goes into that lane and that its time in each preflight on record goes into the launch report for round 2. No
    limit is changed now.
  - `governance-active-iteration` took about 104 s of its 180; alone it takes 25 s. For the list: if round 2's
    preflight shows it over 120 s, the reviewer session is told before a third round would be asked for. No limit is
    changed now.
- **The reviewer**: Codex, by the budget's host order, harness `codex-cli-file-primary`, from 14:53:35 to 15:05:38
  local (723 s). The whole run took 10,986.7 s by the engine's line. The result is complete and valid, for the files
  of `dcc32ef1f` (target digest `3be6a60d5d56c7e78ebff6cb68e4ed82672ec2ed`), verdict findings, five findings.
- **The findings**:
  - `finding-61bb9816e5aade2e`, major, T006: a finding disposition written with no message from the human released
    the sign-off. Fixed, below.
  - `finding-c29032ccadd66368`, major, T002: the put-back of a refused sync overwrote an edit saved while it ran.
    Fixed, below.
  - `finding-26d63f117f511726`, major, T006: with every finding deferred and the files unchanged, the round's
    budget stop still held the sign-off. Fixed, below.
  - `finding-3694896f490a6f61`, minor: the sign-off's preflight-only run writes authority journal lines when a
    partial-coverage line exists (`signoff-gate-wiring.ps1`). Recorded, not fixed; about 0.25.
  - `finding-1d7e2fa15cfd81e3`, minor, T026: a conversation file that cannot be opened is read as one that is gone
    (`HumanAuthorityStore.ps1`). Recorded, not fixed; about 0.5.
  - By the reviewer session's ruling after the result (routine) the two minor ones are not fixed before round 2 and
    go to the maintainer at the review stop with these sizes.
- **Finding 1, fixed** (test `948eb58d0`, 10 of 32 fail; fix `8f8212441`, 32 of 32): the finding ledger closes a
  deferred or dropped finding only when its disposition is the fact that one stored, applied typed line became.
  - The proof is what Specrew stored when the line was typed, the record under `.specrew/review/stop-answer/` and
    the landing's stamp on it: this campaign, the text still has its hash, the recognizer reads the same answer about
    this finding in it, a deferral names the same destination, and the same turn when the disposition names one. The
    conversation file is not opened again, so a transcript the host cleaned up brings no finding back.
  - What the human sees for a disposition with no such line: the finding is open again for every reader, and the
    stop offers the same line it offered before. No new message, form or line.
  - Records of the published beta44 still close their findings. The only writer of a finding disposition is the
    landing of a typed stop line; it, the stored-line writer and the stamp are unchanged since `v0.40.0-beta44`
    (`git diff`). This project's own two deferrals of 25 Dec have that shape, a case pins it, and the reviewer session
    read a downstream project's records of a beta44 review, shapes and counts only: seven dispositions, each matching
    a stored, stamped line. The stored project in `tests/fixtures/beta44` holds no deferral, so it shows nothing here.
  - Two older fixtures wrote a disposition with no typed line behind it and expected the finding closed:
    `tests/unit/review-loop-stops.Tests.ps1` ("a typed drop closes it") and
    `tests/unit/review-stop-answers.Tests.ps1` (E206, another landing closes the finding first). Both failed on the
    fix, 1 of 31 and 1 of 140, and both now leave what a landing leaves; the first also asserts that the fact alone
    closes nothing. They changed in the fix commit.
  - Limits: the stored lines are files in the project as the dispositions are, so this ties a disposition to what
    the capture left and does not make either file impossible to write by hand. Between a landing's write of the
    finding's fact and its stamp on the stored line the finding reads open; a landing that stopped there is finished
    by the next review launch (iteration 001, round 15).
- **Finding 3, fixed** (test `4a4821c5f`, 3 of 39 in the unit suite and 5 of 34 in the integration walk fail; fix
  `d592466a6`, 39 of 39 and 34 of 34): the sign-off's pause guard knows a third releasing shape, for the round's
  budget stop only: a complete result of the current files whose blocking and major findings the ledger no longer
  holds open. With the ledger unread, after a fix answer, or with an unproven disposition, the stop holds (three
  pinned cases), and a stop of another kind on the same files holds with every finding deferred (a fourth).
  - This crew's first fix released a stop of any kind in that shape. It was narrowed to the budget stop on the
    scratch branch before anything was pushed; the commit ids above are the rebuilt ones.
  - Why no earlier test met it: the review record was always written after the deferral, and that commit moves the
    files off the stop. Measured: a review record that is new and untracked, or tracked and edited, moves the
    reviewed-files digest; an entry in `.squad/decisions.md` does not. The new group in
    `tests/integration/signoff-after-typed-deferrals.tests.ps1` commits the record before the last round and nothing
    after it. Before the fix the sync and its preflight-only run both ended with exit 1 and
    "review-signoff refused (human-pause-decision-outstanding)".
- **Finding 2, fixed** (test `c0875e3dc`, 4 of 40 fail; fix `32bc6d75c`, 41 of 41): a refused sync undoes only what
  it wrote, and only while the file still holds it.
  - The truth gate reads the two copies immediately before it writes them forward and again after, and keeps one
    entry for each file it changed. The put-back takes those entries: a file that still holds what the sync left is
    put back; one that already holds what it held before is left alone; one that holds anything else is left exactly
    as it is; a file the sync did not write is never touched.
  - Only when a file was kept, the refusal gains one sentence after its own text: "plan.md was changed by something
    else while this sync ran, so it was left as it is: that change is kept, and so is the line this sync wrote into
    it." The journal line lists kept files beside restored ones.
  - Limit: an edit saved in the few milliseconds between the gate's read of a copy and its own write is undone with
    the sync's write. Before, the window was the whole run of the gates.
- **What else the round showed**:
  - A typed stop line was applied by the review command and by nothing else; the sign-off applied none. The reviewer
    session read, in a downstream project that reviewed on beta44, twelve typed deferrals stored at a stop the crew
    had raised and never applied, with the sign-off reached by the partial-coverage line. It put two answers to the
    maintainer, who took both the same afternoon: they are T027 and T028 (DRIFT-050).
  - A test gap: no test took a stop the crew raised for a judgment, several typed deferrals and a free answer through
    to the sign-off, the order that project used. T028's suite closes it (DRIFT-050).
  - For the list, none of it this iteration's change and none of it built: the run record holds the harness name and
    no version of the reviewer program; the review command ends with exit 1 after it has applied typed lines when it
    then starts no round, which an agent may read as a failure; and the Codex reviewer inherits the configuration of
    the person's own Codex, MCP servers included, so a round starts programs and network calls the engine did not
    ask for. Seen while it ran, by name only: `codex.exe`, two `node_repl.exe` of the Codex desktop package,
    `cmd.exe` and `node.exe` running `npx` for a remote MCP server, and `node.exe` running a local `mcp/server.mjs`.
- **A ninth and a tenth case for the real-host walk, committed with these records**, in
  `tests/real-host/cases/207/`, each copied unchanged from the CI speed crew and read by this crew against the fixed
  head before the commit. Ten case files then. They are regression cases, not controls against beta44.
  - `signoff-after-deferral-without-commit.json`, SHA-256
    `9280d51cf6f0bb13e11d5e2281b974c271561e1bfcc26a5d80078e480186de0f`, for finding 3, drafted from four measured
    answers of this crew. Walked red on a pack of `dcc32ef1f` on 28 Dec for the documented reason: the sign-off after
    the deferral was refused with "human-pause-decision-outstanding". The committed file differs from the walked one
    by one added check, the packet line that counts the deferred findings.
  - `signoff-applies-typed-deferrals.json`, SHA-256
    `8683ddb1bc42c41c6e9d4bfacbddc5193040ca08e76d21fa7bbc1f9d8b30b61c`, for T028's order (DRIFT-050), drafted from the
    order this crew measured. Walked red on a pack of `dcc32ef1f` on 28 Dec for the documented reason: the sign-off
    was refused with the same reason, both findings open, and no line said that an answer was recorded. The committed
    file differs from the walked one in its "about" text only.
  - Green is owed for both on the final head, and so is the governance check at each case's end. The folder's note
    says so.
  - By this crew's reading every sentence the two cases expect is the product's on the fixed head. One thing was put
    to the reviewer session before the push: the tenth case expects the two "recorded" sentences in one pattern, and
    the sync writes them as two lines on the error stream. The CI speed crew's answer, relayed: the driver matches
    against both streams together with line ends flattened to a space, and the pattern matched its samples; nothing
    was changed.
- **Owed items, done in `32f6c30db`**:
  - `tests/real-host/cases/207/closed-iteration-named-is-history.json` gained one key, `"keep_output": true` beside
    `"exit"` in the governance expectation, so that the driver keeps the output of a check that passes. Expectations
    otherwise as walked. Its SHA-256 is now `41fd3755c867cc553c3aa0c4548189a240eb6b75eba688be2be6e089fc874001`; the
    folder's note carries it. The file with the key is walked for the first time by the walk on the final commit.
  - The sentence about init without the GitHub tool, in the release notes and the folder's note: green on a pack of
    `1b34100eb` by the driver's own test on 28 Dec, red on the published beta44 in the earlier runs, owed once more
    for the final commit; Windows only, started for Claude Code only; it shows that init ends well and that
    `.specrew` exists, not that a later stage works without `gh`.
  - For the record: the pack's stamp counts 419 files, the module folder holds 417 and the staging folder 420; the
    difference is three `.gitkeep` files and the stamp itself. The published beta44 has the same numbers.
- **Mistakes of this crew, corrected the same day**: the lane list reached the layout script as separate arguments
  and nothing ran (the script now takes one string; the same mistake was made once more with a list of commits); a
  time was written a few minutes ahead of the clock; the exit state of the command that records a deferral was
  reported as 0 without a measurement and is 1 (corrected to the reviewer session at 15:50 local, before the CI
  speed crew's case used it); the first fix for finding 3 was too wide (above).
- **Runs before the push**: with the four tasks that joined after the round, in DRIFT-051.
- **Class closure**: each fix has its failing test in a lane of the review's plan (`f207-i002-suites`,
  `f207-i002-suites-b` and `f203-i001-suites`), so a later change that brings a defect back fails
  the preflight of the next round and CI. NONE for the items on the list: they are not built.
- **Effort**: the review's own work, no task and no points. The two minor findings are sized above for the
  maintainer.

### DRIFT-050 — T028 and T027: the review sign-off applies the human's typed stop lines itself, and the stop says so (the fourteenth decision; implementation record)

- **What a human met** on 0.40.0-beta44, in a downstream project, as the reviewer session read it (shapes and
  counts only): one round of two found major findings; the crew asked what should happen to them with the review
  command's `--ask`, which raises a stop that waits for the human's judgment; the human typed a deferral for each
  finding and no answer in their own words; the crew asked for the sign-off. Only a review launch applied typed stop
  lines and none was run, so none of the lines counted, and the sign-off was refused until the human typed the
  partial sign-off line. Twelve typed deferrals were stored and never applied.
- **The decision**: the maintainer's, typed in the reviewer session's window at 16:14:49 local on 28 Dec 2026
  (2026-12-28T14:14:49Z) and relayed with the words, the time and the two questions they answered (quoted in
  spec.md, the fourteenth decision): the text fix, yes; the behaviour fix, in beta45. Both join before round 2. The
  cap went from 23.25 to 24.5 (override 11).
- **The reviewer session's rulings inside it** (routine, relayed the same afternoon):
  - Each is its own task with a requirement id, red first, own commits. T028 is FR-078 at 1.0; T027 is FR-077 at
    0.25, and its two sentences are written for the behaviour T028 builds, so T028 is built first.
  - The sign-off sync applies the stored lines first, by the same landing the review command uses, with the same
    sender check and proof. No new form, no new typed line, no new refusal.
  - The order the human met must end with the sign-off offered: "a stop the crew raised by asking counts as answered
    when typed lines of the human, landed at that stop, have left no blocking or major finding of it open in the
    ledger". The narrowing of round 1's third fix stays for every other judgment stop.
  - The whole landing, with no carve-out; when the lines cannot be read, one line and the gate decides on the ledger
    as it is; the preflight-only run names each line, gives today's answer and says that the sync can answer
    differently.
  - The crew's question stays an open stop in the review loop after the sign-off: this crew's reading was asked for
    and accepted (below), and the write that would close it from the sign-off is not built.
- **T028, built** (test `3807bd767`, 19 of 30 in the new suite and 1 of 42 in the unit suite fail; fix `43bac511a`,
  30 of 30 and 42 of 42):
  - `scripts/internal/continuous-co-review/signoff-gate-wiring.ps1`: before the gate decides, the sync applies the
    stored lines by `Invoke-ReviewCampaignStopAnswerLanding` and says of each what the review command says ("Your
    answer to the review stop was recorded: ..."), on the error stream, where the sync's other lines for the human
    go. The preflight-only run writes nothing, prints "The sign-off sync will first apply your line ..." for each
    waiting line, and ends its refusal with the sentence that the sync applies those lines first, so its answer can
    differ.
  - `scripts/internal/continuous-co-review/review-signoff-evidence-gate.ps1`: the pause guard releases one more
    shape and only this one: a stop the crew raised by asking (stop kind c-judgment, stop reason ask), a complete
    result of the current files, no blocking or major finding of it open in the ledger, and at least one of them
    closed by a typed line applied at or after the moment the stop was raised, compared in UTC. The stored line's
    run id is not taken as the proof of that.
  - `scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1`: two read-only readers.
    `scripts/internal/bootstrap/HumanAuthorityStore.ps1`: a read-only switch on the stored-line reader, so the
    preflight-only run journals nothing.
  - The suite, `tests/integration/signoff-applies-typed-lines.tests.ps1`, takes each line from where the product
    writes it: the round's result in a real authority store, the question through the review command in its own
    process, the lines through the prompt hook's capture in a child process, the sign-off from the boundary sync
    itself. Six groups: the order the human met, with the stored line's fields pinned as beta44 wrote them; the same
    with the question also answered; held, a stop the engine raised because the reviewer changed its frozen copy;
    held, the question with one finding still open, the refusal naming it; not applied, a stored line no typed
    message stands behind, and the human is told; not applied, lines typed at a stop that has since been closed.
  - After an update: lines typed on beta44 and never applied are applied by the next sign-off sync while that stop
    is still the one waiting; at a closed stop, or for another review, nothing is applied.
- **T027, built** (test `8139da0a6`, 1 of 19 and 2 of 9 fail; fix `47a2e9d2d`, 19 of 19 and 9 of 9): the agent's
  note while a review stop is open says that the human's typed lines are applied by the next review command or by
  the sign-off sync, whichever runs first, and that the review command starts a round only if one is due; the stop's
  sentence for a line already typed says it is applied at the next review launch or at the sign-off, whichever comes
  first.
- **The reading the reviewer session asked for, on the question that stays open** (by reading and by two
  assertions in the suite):
  - Does the stop's note still reach the agent after the sign-off is offered? No. The turn end puts a review stop
    to the agent only while the project is at before-implement or implement. Measured: "review-stop-open:c-judgment"
    with the block before the sync, "not-implement-stage" with no block after it.
  - Does anything later refuse because of it? No. The readers of an open stop are the sign-off gate, at the review
    sign-off only; the review command, which refuses a further launch and a second question in this campaign; and
    the turn end. The retro and closeout syncs do not ask the gate, the status command reads no stop, and the next
    iteration has its own campaign.
  - What closes it? Only its own answer, applied by a review command or the sign-off sync.
  - If the sign-off is sent back and the project returns to implementation, the question is shown again.
- **Limits**:
  - The preflight-only run does not predict the sync's answer.
  - The lines are applied even when the sync is then refused for another reason.
  - The sync's sentences about applied lines are on the error stream; the release text is to say so only if an
    agent host shows the error stream differently (the reviewer session's ruling).
- **For the list** (recorded by the reviewer session; not built). Both are in the release notes' known issues by
  its ruling, in `a78f8740a`:
  - A crew's question stop lists the findings and does not offer the defer or drop line. Both land there when typed.
  - While a judgment stop is unanswered, any typed reply that is no recognised line is stored silently as its
    answer, also long after the sign-off.
- **A second reading the reviewer session asked for: can such a stray answer, once applied, make the review command
  start a round on unchanged files?** No, by reading of the launch's gates; accepted.
  - The same-files refusal is skipped only when the stop of the last round that spent a round was a judgment stop
    and is answered. A crew's stop has a run id of its own and no result, so it is never that stop. The lines are
    the same at the `v0.40.0-beta44` tag.
  - What the answer does is close the question, which was refusing the launch. The same-files rule then decides as
    always, and a round starts when one is due: a round is left in the budget, and the reviewed-files digest has
    moved, or every finding is closed and the last round's result was not complete.
  - The digest is not the governance check's count of changed source files: a review record written after the last
    round moves it (measured for round 1's third finding, DRIFT-049). That is what the downstream project met; the
    reviewer session records for the list that its agent read the one as a promise about the other.
- **A third lane**: `f207-i002-suites-c`, limit 370 s, with the new suite (178 to 182 s outside the review layout,
  nearly alone). The first attempt put the six groups into `signoff-after-typed-deferrals` and took that suite to
  370 s of its lane's 570; they were moved to a suite and a lane of their own. The plan has 23 lanes.
- **Runs before the push**: in DRIFT-051.
- **Class closure**: the order the human met is group 1 of a suite that runs in the review's preflight
  (`f207-i002-suites-c`) and in CI, with the four shapes that must not release or apply beside it; a change that
  stops the sync applying the lines, or that widens the release to another stop, fails there.
- **Effort**: T028 1.0 and T027 0.25, as sized.

### DRIFT-051 — T029 and T030: a gap the review found in a finished requirement can be deferred (the fifteenth decision; implementation record), and the runs before the push

- **What a human met** on 0.40.0-beta44 at the retro, in a downstream project, as the reviewer session relayed it
  (shapes only):
  - The review record's Gap Ledger held two lines of the form "- FR-nnn, what is missing (`finding-<id>`): deferred
    to a place." The requirement's own tasks were all done; the gaps were what the review found.
  - The governance check said: "Deferred gap for FR-nnn is missing a matching defer entry in .squad\decisions.md
    (the human types: defer requirement <id> to <destination>)".
  - The human typed exactly that line. The capture answered that every task tracing the requirement was already
    done, so there was nothing to defer.
  - The agent then added an open task for the requirement to the feature's task list. The line was refused again,
    and the check gained a second refusal about a source file changed since the review.
  - The findings of those two gap lines were among the typed lines that were never applied (DRIFT-050), so their own
    defer decisions were not in the decision log either.
- **The decision**: the maintainer's, the first line of a message typed in the reviewer session's window at
  17:03:36 local on 28 Dec 2026 (2026-12-28T15:03:36Z), relayed with the words, the time and the question they
  answered (quoted in spec.md, the fifteenth decision): yes, the fix joins beta45. The reviewer session had told the
  maintainer it expected about half a point; its ruling sized the two sides at 1.0 together and it told the
  maintainer so. The cap went from 24.5 to 25.5 (override 12).
- **The reviewer session's rulings inside it** (routine):
  - Both sides join, 0.5 each: the check accepts a typed deferral of either for a line that names both (T029,
    FR-079); the capture accepts the requirement deferral when every tracing task is done, in the form that removes
    the rule (T030, FR-080). The form that accepts it only when the review record lists a gap adds a reader on the
    hook's path and is not built.
  - Before T030 was built, one reading was asked of this crew: does any check at the retro, the closeout or the
    feature closeout fail on a requirement's defer decision whose tasks are all done? If one did, T030 would trade
    one dead end for another.
  - The new cases go into a test file of their own in a lane with room, not into
    `tests/unit/review-stop-answers.Tests.ps1`, whose lane stood at about 85 percent of its limit in round 1's
    preflight.
- **The reading**: no check fails. The readers of a defer decision are the gap-line check, which only looks for a
  matching decision; the hardening concern's reader, which refuses a decision that names another item; the review
  record's deferred-task row, task decisions only; and the capture's own "already deferred" refusal. None compares a
  requirement's decision with its tasks, and the writer of the decision does not read the tasks again. Found on the
  way: a requirement that no task traces was already deferred from the active iteration when the spec names it; only
  "every tracing task done" was refused.
- **T029, built** (test `40f72c53d`, shared with T030, 8 of 15 fail; fix `c7561f009`, T029's seven pass and T030's
  six still fail): in the gap loop of `extensions/specrew-speckit/scripts/validate-governance.ps1`, when a line
  names a requirement and a finding and no decision answers for the requirement, a decision that names that finding
  answers for the line. With neither, the refusal names the requirement line and adds that a deferral of the
  finding typed at the review stop also answers. The limit of the loosening: the finding's decision must name that
  finding. A decision from before decisions named their item answers for a line that names a finding alone, as it
  did; for a line that names both it does not, or one old decision of another requirement would release the line.
  Nothing is tightened: such a line passed by the requirement route only.
- **T030, built** (fix `9334f6110`, 15 of 15): in `extensions/specrew-speckit/scripts/shared-governance.ps1` a
  requirement is not closed by its tasks, the target carries whether every tracing task was done, and the captured
  fact keeps it (`item_state`). In `scripts/internal/bootstrap/HumanAuthorityStore.ps1` the decision's rationale for
  such a line says that every task tracing the requirement was done when the human typed it, so what is deferred is
  a gap and not open work.
  - Where the decision lands, accepted by the reviewer session: with the tasks in the active iteration, there, as
    before; with the tasks only in earlier iterations and all done there, on the active iteration, whose review
    found the gap and whose check reads only its own iteration's decisions; open tasks in an earlier iteration,
    there, as before.
  - Unchanged: a done task and an addressed hardening concern are still refused.
  - The case that pinned the refusal, in `tests/unit/review-stop-answers.Tests.ps1`, left that file's list of
    refused lines; the other seven stay. The suite is 140 of 140 on all three commits, in 250 s alone.
- **The suite**: `tests/integration/retro-gap-deferral.tests.ps1`, 15 assertions, 24 to 26 s, in lane
  `f207-i002-suites-c` (then near 205 of 370 s; no limit changed). The line is typed as the prompt hook captures it
  and landed as the turn end does, each in a child process; the check is the no-gap closure rule in a child process.
  It carries its own copies of two runners and a small fixture, about 50 lines in form, because the helpers of
  `review-stop-answers.Tests.ps1` are defined inside its test blocks and cannot be loaded from another file.
- **After an update**: a project stopped at the retro by this is released when the finding's own deferral is in the
  decision log, or when the human types the requirement line once more. For a project whose finding deferrals were
  typed and never applied, they are written when something applies them: the next review command or sign-off sync
  of that iteration, while that stop is still the one waiting. That last part is a reading; it was not run.
- **The release text**, in `32f6c30db`: two entries under "If beta44 stopped you" and three under "What is fixed",
  in the notes and the changelog, for the four tasks; the owed items of DRIFT-049.
- **Runs before the push**, on `52249afa2` and, for the records that follow it, the same tree but for records:
  - **Each task on its own commits**, clean clone, private home: T028's test commit 19 of 30 and 1 of 42 red, its fix
    30 of 30 and 42 of 42; T027's test commit 1 of 19 and 2 of 9 red, its fix 19 of 19 and 9 of 9; the test commit of
    T029 and T030 8 of 15 red, T029's fix 6 of 15 red (all T030's), T030's fix 15 of 15, with
    `tests/unit/review-stop-answers.Tests.ps1` at 140 of 140 on each of the three.
  - **The neighbours**, 218 suites, each in its own process, in three parts side by side, each part in its own clean
    clone with its own private home (17:25 to 19:15 local on 28 Dec; 19,062 s of suite time). The list is the 133 of
    the tip list with the structural set, the 31 text and stop-wording suites, the lists run for T008 and T003, the
    two new suites, and seven more that touch the gap rule or the typed deferral and are in a lane or a workflow.
    215 ended with exit 0. Three failed, each with the line it has failed with since before this iteration's changes,
    and each listed as known red in the census exclusions (DRIFT-025, DRIFT-028):
    `tests/integration/feature-017-dashboard-core.ps1` ("Healthy fixture: specrew where should succeed."),
    `tests/integration/feature-018-rich-dashboard.ps1` ("Rich-capable replay should match the expected rich dashboard
    contract.") and `tests/integration/substantive-interaction-model-iteration2.ps1` ("Docs/template truth scenario
    missing expected pattern 'Feature 016 Interaction Model'"). They came into this list from T008's list and are
    kept out of the count the push is gated on, by the reviewer session's ruling. All three clones were clean
    afterwards.
  - **The whole repository with `-IncludeClosed`**, as a change to what the governance check judges asks
    (`-FullRun -IncludeClosed -NoCacheRead`, clean clone, private home): before T029 (`47a2e9d2d`) exit 1, 213 lines;
    on `52249afa2` exit 1, 213 lines. Compared line for line with the times masked, the only difference is the
    check's own timing line. 149 iterations judged in each, 28 "Deferred gap" lines in each, and this feature's two
    iterations pass in both. The exit state is the closed iterations' old failures.
  - **In the review's layout**, on `a78f8740a`, with the machine still busy with the neighbours, so each time is an
    upper reading: `f207-i002-suites-c` exit 0 in 220 s of 370; `f207-i002-suites` exit 0 in 648 s of 720;
    `f207-i002-suites-b` exit 0 in 446 s of 570. The lanes that hold a changed test are run once more, alone, before
    round 2 is asked for, and their times go into the launch report.
  - **The home hook files**: MATCH (19 files) before and after the neighbours, and around each layout run.
  - **The push's own checks** (both linters, the governance check on this iteration and in a clean clone of the
    commit, the path lengths) and CI are reported to the reviewer session with the push; they cannot be in this
    entry, which is in the commit they check.
- **Not run locally**: macOS; Linux; the suites that start a real host program, by the maintainer's ruling of
  27 Dec (`tests/integration/f198-iter005-hook-health-production-path.tests.ps1`,
  `tests/bootstrap/HandoverHookPrimary.Tests.ps1`, `tests/bootstrap/HookCommandCwdResolution.Tests.ps1`,
  `tests/continuous-co-review/unit/reviewer-hook-suppression.Tests.ps1`,
  `tests/continuous-co-review/unit/hook-health-receipt.Tests.ps1`); the lanes in the review's layout, which
  round 2's preflight runs.
- **Class closure**: the dead end is the first and the eighth assertion of a suite that runs in the review's
  preflight and in CI: the check asking for a line and the capture refusing that line fails there. The pinned
  cases beside them fail a change that lets a decision of another finding, or an unnamed one, release a line.
- **Effort**: T029 0.5 and T030 0.5, as sized.

### DRIFT-052 — Review round 2 of iteration 002, the maintainer's deferral of the one major finding it left open, and why two real-host cases end red (record)

- **The launch**: 20:36:57 local on 28 Dec 2026, on `aa12c458f` with Test (run 52347728408), Cross-Platform
  Validation (52347728337) and Specrew CI (52347728411) green on it, after the reviewer session's confirmation, by the
  maintainer's line of 03:16:37 local the same day (DRIFT-049). The engine is the pinned one at `41b99bfc5`. Scope file
  `docs/review-scope/207-i002-round-2.md`, a limit of 3,600 s for the reviewer. Run
  `run-20261228-183657975-2e693bbe`. No typed line was asked.
- **The preflight**: all 23 lanes passed; the engine's own line gives 10,410.5 s (round 1: 10,262.1 s). The engine
  records no time for a lane that passes, so the times below were watched from outside and are not its record.
  - This iteration's lanes: `f207-i002-suites` about 469 s of 720, `f207-i002-suites-b` about 346 of 570,
    `f207-i002-suites-c` about 208 of 370, `f207-i002-walk` about 812 of 1500, `f207-i002-walk-older` about 660 of
    1500, `f207-i002-walk-moved` about 673 of 1320.
  - Older lanes: `f203-i001-suites` about 809 of 1620, `f207-i001-review-engine` about 1075 of 1800,
    `f207-i001-git-paths-plan` about 657 of 1200, `f207-i001-turns` about 651 of 1260,
    `governance-active-iteration` about 74 of 180.
  - `f203-i001-t008-suites` took about 1248 s of its 1500. Its three readings in this iteration are 1268, 1241 and
    1248 s. By the reviewer session's ruling the lane is split before the first review round of the next iteration;
    no limit is changed now.
- **The reviewer**: Codex, harness `codex-cli-file-primary`, from 23:31:26 to 23:38:30 local (424 s). The whole run
  took 10,835.4 s by the engine's line. The result is complete, current and valid, for the files of `aa12c458f`
  (target digest `68ace3047873ca7c49e13abe9e92ba7f026dda34`), verdict findings, no new finding, 2 of 4 rounds used.
  The round wrote no stop, because the budget was not spent.
- **What it found**:
  - `finding-61bb9816e5aade2e` and `finding-26d63f117f511726`: resolved.
  - `finding-c29032ccadd66368`, major, T002: still open, at `scripts/internal/sync-boundary-state.ps1:1057`. The fix
    of round 1 (`32bc6d75c`) learns what the sync wrote by reading both copies before the write and again after it,
    and takes every difference for the sync's write. A save by something else between those two reads, in a file the
    sync did not write, is taken for the sync's write, and a later refusal puts the old content back over it. The
    crew's test saved only after the second read. The crew read the case against the code and it holds. The window
    is the length of one mirror write.
  - The two minor findings of round 1 are not in the round's list and stay as recorded (DRIFT-049), about 0.25 and
    0.5 points. By the reviewer session's ruling they are not needed for the sign-off and go to the maintainer as
    follow-ups, with its recommendation that both go to the release after.
  - The reviewer's other six points raised nothing: the stored typed lines and the typed-disposition test, the
    verdict packet decision, the sign-off's typed lines with the question stop they answer (T028), the stop's two
    sentences against the landing order (T027), the gap rule (T029) and the item deferral (T030).
- **A fix prepared and kept out**: while the maintainer's answer was open the crew wrote the fix for the open finding
  on a scratch branch, outside this branch: a test that fails first (5 of 53), the fix (the mirror write says what it
  wrote, file by file, in place of the comparison), two pinned cases and one more pinned case for the sign-off. Its
  neighbours passed, 43 of 43 suites. It is not in beta45. It is kept as a bundle outside the repository for the
  release after.
- **The maintainer's decision**: to defer the finding.
  - Typed in this crew's session shortly before 19:15 local on 29 Dec: "I defer finding-c29032ccadd66368 to the
    release after beta45. Raise the stop for it." No review stop was open, so Specrew stored nothing from it; it is
    the choice of the path and the word for the next step.
  - The crew raised the deferral stop with the review command's proposal form (`--propose-defer
    finding-c29032ccadd66368 --to "the release after beta45"`). From the project's own copy of the command it was
    refused: "this project runs its reviewed engine from the pinned copy ... and this review command is a different
    copy. Nothing was launched, recorded or spent". From the pinned copy it ended with exit 0 at 19:16 local, with the
    stop's block. No round, nothing spent.
  - The maintainer typed the deferral line as its own message. The stored record
    (`.specrew/review/stop-answer/`): answer `defer`, the finding, destination "the release after beta45", captured
    from the typed prompt, observed at 2026-12-29T19:07:41Z (21:07:41 local), stop kind `b-dispute-or-defer`.
  - The review sign-off sync applies the line and writes the decision to `.squad\decisions.md`. Its result is
    reported to the reviewer session and is not in this entry, which is in the commit the sync reads.
- **The order of the last steps, and what was run before the maintainer was asked**: the record is written after the
  last round and the typed line, committed as records only, and the sign-off sync runs after it. The crew walked this
  order, and three others, in temporary projects with the automated walk's own support on `aa12c458f` during the night
  of 28 to 29 Dec. All end with the sign-off offered and the retro approved. What the walks showed, each on the
  reviewer session's list and none of it changed in beta45:
  - A deferral typed while no review stop is open is not recorded, and the human is told only at that turn's end.
  - Before the stored line is applied, the sign-off's preflight-only run answers "would be refused
    (records-only-delta-over-non-authorizing-result)" while the sync itself applies the line and opens the sign-off.
  - Nothing before the sign-off says that a review record's block is out of date. The governance check reads the
    review record only once the plan's status is `reviewing`, and the sign-off sync writes that status without
    running the check.
  - A plain sentence typed at a crew's question closes the question and opens no sign-off while a major finding is
    open (the known issue in the release notes).
- **What a rehearsal of the sign-off showed, before anything was committed here**: the crew ran the sign-off sync on
  a copy of this project (a clone of the branch with the project's review store and the stored line copied in, a
  private home) with these records committed in the copy.
  - The sync applied the typed line ("Your answer to the review stop was recorded: ..."), stamped the stored line
    and wrote the decision `defer-finding-finding-c29032ccadd66368-c99211b9`. Then it refused: "review-signoff refused
    (records-only-delta-over-non-authorizing-result)", and offered the partial sign-off line.
  - The cause, read in `scripts/internal/continuous-co-review/review-signoff-evidence-gate.ps1`: a result with the
    verdict findings that lists no finding of its own is never taken as one that can sign off, in the records-only
    branch and at the reviewed files alike ("findings-verdict-without-findings"). Round 2's result has that shape:
    nothing new, and one earlier finding still open. The campaign's ledger, where the typed line closes that finding,
    is not asked.
  - With no record committed the sync stops earlier ("missing owed evidence: review.md"), so this project reaches the
    gate only by the records-only branch.
  - Why the crew's walks of the night before did not meet it: their stand-in reviewer reports a finding in every
    round, so the last result always listed one. The route was reported as walked to its last gate; for this shape
    it was not.
  - In plain words: when the last round finds nothing new and an earlier finding is still open, deferring or dropping
    that finding by a typed line does not open the sign-off. It is E216's class again, for one more shape.
  - Also seen there: this project's sync takes its authority store from the pinned engine (`41b99bfc5`) and the rest
    from the branch. The sign-off's preflight-only run calls the store with a switch the pinned copy does not have
    and prints "STOP_ANSWER_LANDING_FAILED A parameter cannot be found that matches parameter name 'ReadOnly'"; the
    sync itself calls nothing the pinned copy lacks. Only a project with a pinned engine meets this. In this project
    the preflight-only answer is unreliable for this reason as well, beside the one above.
  - The way on is the maintainer's choice: the partial sign-off line, or a fix of the gate rule with a third round.
    It is recorded below, under "The route taken". By the reviewer session's ruling these records are committed and
    pushed now, and the sync does not run in this project before the choice.
  - A second rehearsal walked the partial sign-off line to its end, on 29 Dec, 21:49 to 21:55 local, on copies of
    `025f9d8c0` with the project's own tracked hook files and a private home; every human line went through the
    prompt hook. The sync applied the deferral and refused. The partial line was stored against the refusal's pending
    request. The next sync opened the sign-off, and the typed approval was recorded. The governance check passed with
    the review record's block as it stands. The retrospective was scaffolded, checked and synced, and its approval
    was recorded.
  - Two variants of it: a second refused sync before the line leaves the same pending request and changes nothing;
    a commit of records only between the line and the sync did not refuse, though the refusal's text says it will.
    Here nothing is committed between them all the same.
  - It found one fault in the review record: the retrospective scaffold takes only the bare word on the
    `Overall Verdict` line and stopped on the sentence that followed it. `015d97553` moved the sentence to a
    paragraph below the line. Iteration 001's record has the same form of line.
  - That change turned Specrew CI red on `015d97553` (pushed 29 Dec, 21:58 local), in the suite
    `tests/integration/project-path-resolution-regression.ps1`. No product file had changed. `specrew start` reads a
    review record whose verdict line is the bare word as stale state until the sign-off is recorded: "Late boundary
    sync mismatch: review.md is accepted in iteration 002, but the recorded boundary is 'before-implement' instead of
    review-signoff or later." The suite builds its test project from this repository's own governance files, so it
    met this iteration's record.
  - Two rules meet between writing the review record and committing the sign-off's records: the retrospective
    scaffold takes only the bare word, and the start check refuses the bare word before the sign-off is recorded.
    The line is back in the form that was green on `025f9d8c0`. The bare word goes in with the commit of the
    sign-off's own records, right after the maintainer's approval and before the retrospective is scaffolded.
  - A third rehearsal walked that order on a copy, on 29 Dec, 22:15 to 22:22 local, and passed to the
    retrospective's approval. The start check, called directly on a clean clone, reported nothing on the commit that
    carries the bare word together with the sign-off's records. On `015d97553` it gave CI's message; on `025f9d8c0`
    it reported nothing.
  - The push of this correction sits on top of a red push, by the maintainer's word of 29 Dec, about 23:38 local:
    "You may push the fix for the red Specrew CI run on top of the red push. After that, the same conditions as
    before apply again."
  - Both are on the list for the release after: the two rules that meet, and a CI suite that reads this
    repository's own state, so that a records commit of the feature in flight can turn CI red.
- **The route taken: the partial sign-off line** (29 and 30 Dec, local times)
  - The maintainer chose it on 29 Dec at about 22:09: "I choose way 1, the partial sign-off. Run the sign-off step
    and show me the line to type."
  - With CI green on `46714aa45`, the sign-off sync ran once in this project, 23:52:30 to 23:53:48, exit 1. It
    printed "Your answer to the review stop was recorded: defer finding finding-c29032ccadd66368 to the release
    after beta45" and wrote the decision `defer-finding-finding-c29032ccadd66368-c99211b9`. Then it refused with
    `records-only-delta-over-non-authorizing-result`, as on the copies, and opened the request
    `override-057bea1aac2b546ed6b96cd2` for this campaign and for round 2's run.
  - The maintainer's partial sign-off line was stored against that request at 00:00:40 on 30 Dec, captured by the
    prompt hook. Its reason, as stored: "the one open finding of round 2 is deferred to the release after beta45 by
    my typed line and is listed as a known issue in the release notes".
  - The sync ran again at 00:00:53 with nothing written or committed between: exit 0, and the gate allowed with
    `human-authorized-partial-override`. The governance check passed. The sign-off packet was shown, and the
    maintainer's approval of the review sign-off was captured at 00:05:10 on 30 Dec.
  - Also printed by the first sync: "Specrew constraint change detected: capacity_per_iteration changed from '21'
    to '25.5'. The edit is recorded but not authorized by this record." The record is in `.squad/decisions.md`. The
    cap of 25.5 is the maintainer's, by the decisions recorded for T022 to T030; the copies did not show this note
    at the sign-off.
  - This commit carries the sign-off's own records and the review record's verdict line as the bare word, in the
    order the third rehearsal walked.
- **The derived block is taken out of the review record** (30 Dec, local times)
  - The commit of the sign-off's records (`b59691b62`) was not pushed. On a clean clone of it the governance check
    failed for this iteration: "review.md carries a derived independent-review block that does not match what this
    project's review store derives". The stale-state check was quiet on it.
  - Cause: the block is derived from the review store, and the store is not part of the repository. A clean checkout
    has no store, derives "No run in this project's review store qualifies", and refuses a record that carries the
    real block. The check reads the review record only once the plan's status is `reviewing`, and the sign-off
    approval moved it there. That is why the three pushes before it were green with the block in the file.
  - Two rules meet here as well. In this project, where the record's authorship was observed, a record without the
    block is an error. In a clean checkout, CI included, a record with the block is an error and one without it is a
    warning. No form of the record passes both while the iteration is in review or retro.
  - This is known since feature 205 (B5F-049), where the ruling was never to add the block. This crew added it in
    `025f9d8c0`, because the check in this project asked for it, and its rehearsals ran no clean clone at this point.
    Iteration 001's record carried no block at its sign-off.
  - The block is out of the record. A paragraph states the same four facts as text and says why the block is absent.
  - A fourth rehearsal, 00:13 to 00:28 on a copy of `b59691b62`, walked this form through the retrospective and the
    iteration closeout. A clean clone of every commit on the way passed (13 pass, 0 fail; 12 after the closeout), the
    stale-state check was quiet on each, and the scaffold and both syncs exited 0. The check in the copy failed
    throughout on the one item, "review.md carries no derived independent-review block", and on nothing else.
  - By the reviewer session's ruling of 30 Dec, for this iteration until its closeout: a push needs the clean clone to
    pass and the stale-state check quiet on the exact commit, and the check in this project may fail on that one
    item only. Each push report names it.
  - For the list of the release after: the block's check cannot pass both in the project and in a clean checkout
    (B5F-049, open in beta45); nothing warns before the sign-off approval; and the check's own message advises
    pasting a block that turns CI red.
- **Why the ninth and the tenth real-host case end red at beta45**
  (`tests/real-host/cases/207/signoff-after-deferral-without-commit.json` and
  `signoff-applies-typed-deferrals.json`, DRIFT-049): each commits the review record before the last round and allows
  no commit after the approval. The record's block is then the one written before that round. The governance check
  each case runs last exits 1 with "review.md carries a derived independent-review block that does not match what
  this project's review store derives". The product behaves as designed; the cases stop one commit short.
  - Evidence that one commit after the approval makes them green, two trial walks of the CI speed crew on a real
    host with the scripted model, on the pack of `aa12c458f`, on 29 Dec, 01:27 to 02:06 local, both exit 0:
    `aa12c458f-trial-record-updated-after-approval` (the ninth case with one turn after the approval and the next
    step's sync) and `aa12c458f-trial-applies-deferrals-record-updated` (the tenth, the same). In each the check
    exits 1 right after the approval and prints the block; the block is pasted unchanged and committed; the check
    exits 0; the next step's scaffold, check and sync exit 0.
  - The same result by the automated walk's support, this crew's walk of the order "record brought up to date after
    the approval": the check exits 1 after the approval, one records commit, the check exits 0, the retro approved.
  - The two amended case files and the driver part they need are not committed here. A JSON file under `tests/` is
    not a record for the sign-off gate (its own classifier, called on these paths: not records-only), so committing
    them after round 2 would make the round's result stale. They wait for the release after, with the folder's note.
- **In the release notes, with this record**: the open finding and the gate rule the rehearsal met under the known
  open issues, the exception in the two sentences about the sign-off after typed deferrals (also in the changelog),
  and one entry under "If beta44 stopped you" about updating in the middle of an open review. That entry is from
  three walks of the CI speed crew on a real host with the scripted model on 29 Dec, relayed by the reviewer session:
  `aa12c458f-mid-45-both-deferred`, `aa12c458f-mid-45-early-update` and `aa12c458f-fixed-45`, with the control
  `beta44-mid-44-both-deferred`. The update keeps the open review, its budget and the lines already typed; the
  sign-off then opens once no finding is open, where the same state on beta44 is refused.
- **Not run by this crew before the push of `aa12c458f`, and run by CI on it**: four structural suites.
  `tests/continuous-co-review/governance/deployed-mirror-parity.Tests.ps1` is named in
  `.github/workflows/specrew-ci.yml`; `tests/continuous-co-review/unit/path-identity-mutation-gate.Tests.ps1`,
  `tests/continuous-co-review/unit/path-identity-volume-differential.Tests.ps1` and
  `tests/unit/wrapper-filelist-parity.tests.ps1` are named in `.github/workflows/cross-platform-validation.yml`; the
  third is also in a lane of the review's plan. Also not run locally: the five suites that start a real host
  program (DRIFT-051), and the three suites the census leaves out as red for old reasons
  (`tests/integration/feature-017-dashboard-core.ps1`, `tests/integration/feature-018-rich-dashboard.ps1`,
  `tests/integration/substantive-interaction-model-iteration2.ps1`).
- **The home hook files**: MATCH (19 files) before and after round 2, after each walk in the temporary projects, and
  before and after the stop was raised.
- **Owed**: the walk on a real host for the record, on the final head, before any tag; the lane split above; the
  retrospective's note that this iteration was a little too large; the configured capacity back to 20 at the
  closeout.
- **Class closure**: NONE - the open finding is deferred by the maintainer's typed line, and its test and fix are
  prepared for the release after; the gate rule the rehearsal met is recorded and not changed. The two resolved
  findings have their failing tests in lanes of the review's plan (DRIFT-049).
- **Effort**: the review's own work, no task and no points.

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
- **human-decision**: Escalate to the maintainer for resolution

### Notes

- This artifact was scaffolded before review starts so drift can be logged immediately when detected.
