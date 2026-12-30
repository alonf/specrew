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

**Total drift events**: 4
**Resolution rate**: 50% (2/4 resolved; DRIFT-001 and DRIFT-003, records; DRIFT-002 open until the plan approval shows the
maintainer the figure of 15.25; DRIFT-004 open until the maintainer types their word to push in the crew's window)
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
- **Class closure**: NONE — the standing rule held; nothing to change.
- **Effort**: records; none.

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
