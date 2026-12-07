# Scope Evidence: 207-show-stopper-fixes

Written 2026-12-02 by the feature 207 crew, before the lens agenda. It holds what the scope rests on: the maintainer's
decisions as they were relayed, the entries as re-read on main, and the open points handed over by the feature 203
crew. Times are local (UTC+2). This is a workshop record, not the specification.

## How the Scope Was Decided

- **The feature and its crew.** The maintainer's decision of 2026-11-24 named the 206 crew for the fix feature after
  203 (the hand-back note, "Seen on a released install"). That changed on 2026-12-02: the reviewer session recommended a
  fresh worktree from main with a new session, and the maintainer typed to it at 19:44:29: "OK, create the worktree and
  give me the initial prompt that also allows you to control the session". The maintainer then started this crew's
  session from that prompt.
- **The scope.** The 203 crew drafted a proposal of 26 points; the reviewer session put nineteen open problems to the
  maintainer in priority order. The maintainer's words, typed in the reviewer session at 20:06 and relayed in full:

  > 14 - I do not care so much, we can postponde
  > 15 - we can leave with it
  > 16 - I would fix it
  > 17 - fix it
  > 18 - explain
  > 19 - do it
  >
  > so I would do all but 14 and 15, and maybe 18

  The mapping of rows to entries is the reviewer session's, not the maintainer's.
- **No interim beta, and the word to begin.** Typed in the reviewer session at 20:10 and relayed: "beta: wait for the
  fix" and "lets start".
- **Who answers the workshop.** Typed in the reviewer session at 20:14 and relayed: "Can you run the design workshop? I
  mean we choose a regular development and not a bug bash process, so I guess there are some decision to make, but most
  of them you know. You can ask me when you have a dougt". The reviewer session reads this as a delegation to it. The
  engine records only what is typed in the crew's session, so the maintainer's own typed replies carry the product
  grounding, the agenda and the delegation of the lenses; the reviewer session's answers are recorded as the crew's
  decisions under that delegation, never as the maintainer's replies.
- **Two forms chosen by the reviewer session under that delegation**, to be shown to the maintainer at the specify
  boundary: the review-record deadlock is fixed with corrected advice and a validator exception, with no backward
  route (E08); the stale partial sign-off request is fixed in its first two parts (E15).
- **Row 18** (the Codex claim step, decided together with the early-phrase entry) stays out on the reviewer session's
  recommendation unless the maintainer says otherwise: it fails safe, affects mixed-host projects only, and must land
  with the early-phrase entry in the approval-capture code.
- **Decisions on the entries' open forms**, 2026-12-02:
  - E18 in its light form, by the maintainer: "defer and sign-off: light", typed at 20:55:47 in the 203 crew's session
    by mistake. That crew recorded the words and the time and passed them to the reviewer session, which relayed
    them. It answers improvement action 6 of feature 203's iteration 002 retro.
  - By the reviewer session under the delegation of 20:14: E22 in its light form; E25, E29, E30 and E31 in scope,
    placed last in iteration 3 and the first to cut if a review round costs more than planned; E36 in, inside E01's
    replay; E37 in, with the smallest fix that makes the documented example run as written and a test that runs it.

## How the Entries Were Read

Each entry was re-read against main at `52d8c3ef1` on 2026-12-02 by read-only research agents of the crew's session
(nothing was run), and three sites were checked by the crew itself. The hand-back note's own verdicts and line numbers
predate the merge of 203 and were not relied on. Every entry is read again when it becomes a task. Sizes are in points:
1 is a small test-first fix in one place, 2 a fix plus a guard or a second site, 3 a fix that changes a contract or
touches several sites.

The hand-back note's letters repeat (two entries each are lettered B, C and F), so entries are cited here by title
and given an id.

## Already Fixed on Main

- The review pause text that recommended a round-approval flag: gone; the flag is refused in plain words.
- A round that found nothing still counted as used: a round is counted only when a complete review was collected.
- The exhausted-allowance output that named no way forward: it names the typed reset reply and the remediate command.

## Entries That Changed Shape

- **A task carried out of an iteration.** The validator accepts a `deferred` task row that cites a decision id. Only the
  retro scaffold still refuses it, and the review scaffold's notes still say every task must pass (E09).
- **The gate-enforcement setting that has no effect.** It is documented as informational by design. Not a defect.
- **The coverage block that returns after every approval.** `plan.md` counts as source by a rule a test pins, and
  leaving the engine-written status line out of the count would not have quieted feature 203's case. The fix is the
  iteration seal file joining the record list (E16).
- **The freshness rule on a closed iteration.** A run of the validator with no scope skips closed iterations; a scoped
  run still judges against the live tree. It is part of E10.
- **A peer session's message answered as an unrecorded verdict.** The classifier refuses the message, but the notice
  to the human is still said, from a path that never reads where the turn came from (E24).

## Entries

### Row 1

- **E01, 3.5 points. Hook commands over the Windows length limit on projects deployed by the release.** The fix for
  newly generated commands is on main. Owed: a test that replays a released-form settings file through this tree's
  update and finds the short form and a working launcher; a length check in the hook health check, with the update as
  its advice; the release notes. Raised from 2.5 by the reviewer session's decision of about 21:45: the bound is
  measured against the current Claude Code on Windows, not taken from the existing test's 4,095 characters, and the
  health check and the length test use the measured bound.

### Row 2

- **E02, 2 points. The sealed-iteration test.** `self-repo-review-integrity.tests.ps1` rewritten on its own fixture
  iteration, its census exclusion removed, and the suite named in a lane again. The maintainer's ruling makes this the
  first task.
- **E03, 1 point. Plan commands keep their failure text.** Seventeen command strings in the two verification-plan
  files discard output; four labels still describe the removed suite.
- **E04, 2 points. The inherited verification plan.** Ten lane commands are carried unchanged; the governance command
  tied to a sealed 203 iteration is replaced by one that finds the active iteration; one lane is added for this
  feature's suites; the preflight is measured once before the first review round.

### Row 3

- **E05, 2 points. The lint launch past 32,767 characters.** Batches sized by length, paths relative to the project
  root, and a failed launch caught and named with a recovery line.
- **E06, 2 points. The lint step lints deployed and managed files.** An engine-side exclusion, which reaches existing
  projects when they upgrade.

### Row 4

- **E07, 4 points. A task-status command after iteration 1.** It writes the task ledger and `plan.md`'s Status column,
  which are two separate records today, and is named in the state-truth refusal and the before-implement packet.

### Row 5

- **E08, 3 points. A review record written before the rework.** Corrected advice that names the file and the right
  step, and a validator exception; no backward route.

### Row 6

- **E09, 2 points. A carried task passes the retro.** The retro scaffold is aligned with the validator's rule for a
  deferred task; the review scaffold's notes are corrected.

### Row 7

- **E10, 3 points. The derived independent-review block names an unrelated run.** The run is chosen from every
  campaign in the project with no feature, iteration or host filter, and recording a carry makes the cited run stale.
- **E11, 2 points. The shape of a defer entry.** Either slash accepted in the path and the iteration reference; the
  required heading and fields shown in the refusal and in the review scaffold.

### Row 8

- **E12, 1 point. The working-tree refusal names its paths**, with a cap for long lists.

### Row 9

- **E13, 4 points. Session start against iteration state.** A finished iteration rewritten to "not started", an
  invented phase, the missing `plan` exemption, and the stamps that leave the tree dirty share one writer; the read of
  task progress stops writing.

### Row 10

- **E14, 2 points. A failed preflight shows its diagnosis.** The engine-owned diagnosis (which command, its exit code,
  timed out or not) is printed on the live path; the "fix what this message names" note is said only when something is
  named.

### Row 11

- **E15, 2 points. A partial sign-off line bound to a stale request.** The line binds only to a request of the active
  campaign, and a spent request is cleared.

### Row 12

- **E16, 1 point. The iteration seal joins the record list**, in both copies of the list.
- **E17, 2 points. The reset line.** A notice at capture that a reason and a run are still owed, the reason read from
  the typed line's own tail, and the menu line offering the line with its reason.

### Row 13

- **E18, 3 points in full or 1 in its light form. A defer at a budget stop and the sign-off.** In full, a human defer
  or drop of every gating finding counts as an answer on both release routes. In the light form the defer line and the
  refusal say that the partial sign-off line is still needed, and "run a fresh review" is said only when a round can
  be reached.
- **E19, 2 points. A review-stop answer lost after recovery.** Feature 203's deferred major
  (`finding-15dd36faa8e90cb6`): a stop-answer writer that throws or returns nothing is reported to the human, at three
  sites.

### Row 16

- **E20, 2 points. The lint step's own repairs no longer trip the working-tree gate.**
- **E21, 2 points. Merged features' claims are released.** Merge detection reads the remote main and branch ancestry,
  and a start prunes a merged feature's claim before it declines. The claim's identity text is not changed (row 14).

### Row 17

- **E22, 3 points in full or 2 in its light form. Refusals collected.** In full, every gate of a boundary sync adds to
  one list. In the light form, only the state-truth gate is joined to the preflight's list.
- **E23, 1 point. The "plan.md status is stale" wording.**

### Row 19

- **E24, 2 points. Turns the human did not type no longer produce "not recorded" notices**, and a saved notice is
  dropped once its crossing is approved.
- **E25, 1 point. The peer session's name is filled** for a peer message delivered mid-turn.
- **E26, 1 point. The capture line follows the approval's own instructions** instead of ordering the next stage.
- **E27, 2 points. A packet names the right iteration**: the start prompt's browse line and the pending-verdict record.
- **E28, 1 point. One Stop block carries one instruction.**
- **E29, 1 point. A hook-started session's start prompt** says there are no feature folders and no roster whatever
  is on disk.
- **E30, 1 point. The feature closeout dashboard is redrawn at its verdict.**
- **E31, 1 point. The identity file's focus line follows the session state.**
- **E32, half a point, counted inside E01. The hook health check's advice.** For a stale entry it names the hooks
  install command; the update is the advice that also refreshes the deployed engine.
- **E33, 2 points. The sign-off listing names deferred and dropped findings.**

### Outside the Rows

- **E34, 3 points. The acceptance replay.** A sign-off, retro and closeout replayed end to end on a project built from
  this feature's build, with a carried task and a deferred finding, and no workaround.
- **E35, 1 point, spent. The first records commit** (`704fb6dad`).
- **E36, half a point. A launcher deployed before the peer-message rule keeps a host setting without it.**
  The setting's own rules replace the dispatcher's defaults, so the prompt hook classes a peer session's message as
  typed by the human. Seen in this feature's own worktree on 2026-12-02: the turn ledger classed seven messages from
  the reviewer session as typed. The second check, made when a record is used, refused nothing because nothing was
  recorded from them. A check inside E01's replay that an updated project's setting carries the rule would cover it.
- **E37, 1 point. The workshop skill's own checkpoint example fails from PowerShell.** Run as written, with the
  question list separated by commas after a `-File` launch, it stops with "A positional parameter cannot be found that
  accepts argument"; nothing is written. Called in-process with a list it works. Seen at this feature's first lens
  close on 2026-12-02.
- **E38, half a point. The workshop skill's last step and the specify gate cannot both be followed.** The skill says
  that only a successful specify preflight permits the spec writer; the gate's first check refuses until the spec is
  written: "spec.md for '207-show-stopper-fixes' is still the placeholder created with the feature - the
  specification has not been authored yet. Your workshop answers are safe and are exactly what the specification will
  be built from. Author the specification from the completed workshop (the specify step), then run the specify
  boundary again." Seen on 2026-12-02; the spec was then written in the order the refusal gives. Taken into scope by
  the reviewer session at about 21:50.

- **E39, half a point, optional. A temporary exemption left by feature 205.** Feature 205's plan recorded, for after
  203's merge, reordering a comment in the sign-off gate that names lenses out of catalog order and removing its
  temporary exemption from the lens-order test. Both are still on main: the comment at
  `scripts/internal/continuous-co-review/review-signoff-evidence-gate.ps1:738`, and the exemption at
  `tests/unit/lens-order-parity.tests.ps1:45`, whose own reason says to remove it after feature 203 merges. Taken in
  as an optional entry on the reviewer session's word of about 22:00, placed with the entries that are first to cut.

## After the Lenses Closed

The reviewer session read the nine lens records at about 21:45 and accepted the crew's defaults with three changes,
which are in the spec as its decisions under the delegation of 20:14; the closed lens records were left as they are:

- the hook command bound is measured (E01, above);
- the release notes say that returning to the previous release is not a recovery for a Windows project hosted on
  Claude Code, and give the real one;
- the task-status command stays an extension command on the condition that the refusal and the before-implement
  packet give one full line that runs as written on all three platforms, with a test that runs it.

## Totals

67 points with E18 and E22 in their light forms, as decided, before review rework. The proposal's figure for its
eleven items was 26; the reviewer session's rough figure for the whole list was 54.

A split into three iterations:

- **Iteration 1, 23.5 points**: E35, E02, E03, E04, E13, E01 with E36, E37, E38, E05, E06, E20, E12, E23.
- **Iteration 2, 21 points**: E07, E08, E09, E10, E11, E22, E14, E16, E21. E07 follows E13 because both change the
  same writer.
- **Iteration 3, 22.5 points**: E15, E17, E18, E33, E19, E24, E26, E27, E28, E34, then E25, E29, E30, E31 and E39,
  which are the first to cut.

## Open Points Handed Over by the Feature 203 Crew

From the 203 crew's note `note-203-merged.md`, written 2026-12-02 for the next feature's records. The note is a local
file in that crew's session scratch folder and is not in the repository; its sections 1 and 5 (the merge and the runs
on main) are in `specs/203-beta5-stabilization/closeout.md`. What follows is its sections 2 to 4, shortened only
where marked.

### The 203 Claim in the Feature Claims File

- `.squad/active-features.yml` on main still holds the `203-beta5-stabilization` entry, with the entries of earlier
  merged features.
- The only thing that removes a claim is `Remove-FeatureClaimIfMerged` (`scripts/internal/feature-claims.ps1`). It is
  called only when the feature-closeout approval is recorded, and it removes the entry only if the local `main` holds a
  merge whose message carries the feature's name.
- 203's approval was recorded before any such merge existed, so the claim was kept, as designed. Nothing releases it
  afterwards: the next feature's boundaries add or refresh only their own entry.
- The merge check reads the local `main`, not the remote one, so a worktree whose local `main` is stale can miss a real
  merge.
- Feature 206's own records say the claims file stays uncommitted, so removing the 203 entry is the maintainer's
  decision. Open: leave the stale claims, or remove the entries of merged features in a deliberate records commit.

This is entry E21.

### Rules Whose End Condition Was "Until 203 Merges"

The condition is met. Each is listed so that it is ended or re-decided on purpose:

1. The rerun exception for `co-review-service.Tests.ps1:129` (206 and 205 crews; 2026-11-13).
2. The same exception widened to `empty-result-retry.Tests.ps1` (2026-11-15).
3. The HookRenderDedupe timing cases (2026-11-16).
4. The reviewer-hook-suppression case 1 rerun (2026-11-17). The note found no record on main of its extension to the
   205 and 206 crews.
5. The protected-file rule: 206 does not touch feature 203's protected files. Feature 206's bug items 40, 43 and 84
   wait on it.
6. "launcher: wait": the project's Claude hook launcher is not redeployed until 203 merges or the maintainer decides
   otherwise (2026-11-16).
7. The start gate for this feature: nothing starts before 203 merges (2026-11-24).
8. Plans written as "after 203 merges": feature 205's iteration 3; proposal 218's slices B and C.

This feature holds no rerun exception. Rule 6 bears on E36: the launcher in this worktree is the one that was not
redeployed.

### What Changes for the Other Worktrees

None of these was done; each is the maintainer's to decide.

- **The live engine pin** of the 203 worktree is still at `f4a218411`. Advance it to a main commit, or keep it; a pin
  advance needs a full sweep of that exact commit first.
- **The project hook launcher**: redeploy it now, keep holding, or tie it to the pin advance. A scratch dry run of
  2026-11-16 showed that it writes only the launcher and an unchanged settings file in the project, nothing in the home
  folder.
- **Home-writing suites**: main now has 203's home guard. Whether worktrees that merge main may drop their own
  home-hash routine; the note recommends keeping it until a sweep of main shows the home unchanged.
- **The update command in the 205 and 206 worktrees**: it writes the project's deployed copies and the home hook files
  from the installed module, not from the branch. Whether and when it runs there.

## The Specify Verdict

- **Before the packet.** The boundary sync refused to open the crossing while the spec's commit `9dd67b61c` existed
  only locally. The maintainer approved the first push of the branch by a typed reply in the crew's session (23:19:55
  local on 2026-12-02), and the branch was pushed at 23:20:25. Specrew CI (run 46973261678, six jobs), Test (run
  46973261686) and Cross-Platform Validation (run 46973262076, eight jobs) concluded success on `9dd67b61c`, every job
  on its first attempt, by 00:07 local on 2026-12-03. The sync then opened the crossing (00:07:39 local).
- **Records-only pushes.** The maintainer's words, typed in the reviewer session at 23:24 local on 2026-12-02 and
  relayed: "207: push records-only commits on the 207 branch until the first code change".
- **The engine pin.** Created at `52d8c3ef1` on the maintainer's typed line in the crew's session (21:36:53 local on
  2026-12-02). From then on the hooks class a peer session's message as not typed by the human (ledger row 21:40:31).
- **The verdict.** The maintainer typed the specify approval, the bare phrase, in the crew's session. The stored
  record: verdict 1 of the feature, to boundary specify, recorded at 00:43:34 local on 2026-12-03, bound to commit
  `9dd67b61cf6ce1d1b1d0e3bd11078fb8e73e9025`, evidence source `hook-captured-from-transcript`, with a turn identity;
  the turn ledger classes that turn as typed by the user. No crossing is pending.
- **What it approved.** The packet showed the ten decisions taken under delegation, the scope A to G at 67 points in
  three iterations, what is deferred and out, and three discussion prompts. The maintainer opened none of the prompts
  and gave no instruction on the approval's line, so the packet's stated defaults stand: the task-status command
  stays an extension command with the one-line condition; the Codex claim step stays out; the feature's entry in the
  tracked claims file stays uncommitted.
- **A finding at the verdict** (the capture line, E26): the turn that captured the approval told the crew that the
  clarify stage begins in the same turn. The crew did not start it: by the working arrangement for this feature the
  next stage starts when the reviewer session relays the maintainer's go.

## After the Specify Verdict

- **The claims file.** At about 00:45 local on 2026-12-03 the reviewer session ruled that the feature's entry in the
  tracked claims file be committed with the sync's bookkeeping, as feature 203 did. The crew did not carry it out: the
  maintainer's start rule for this feature says no machine names in anything committed, the entry holds one, and the
  specify packet the maintainer approved named leaving it uncommitted as the default. The reviewer session withdrew
  the ruling at about 00:55 ("I was reading their words wider than they are") and put the question to the maintainer.
  The file stays uncommitted until their answer.
- **Pushed under the standing word**: `f05dabf85` (the verdict records) and `81b007381` (feature 205's one unmerged
  record entry, taken from the `205-workshop-lens-order` branch at `a62fe1ab4`), at 00:46:35 local.
- **Clarify.** Three questions, none put to the maintainer: one answered by the crew from the hand-back note and
  agreed by the reviewer session, two answered by the reviewer session under the delegation of 20:14. They are in the
  spec's Clarifications section with who answered each.

## The Clarify Verdict

- **The claims file.** The maintainer's answer to the reviewer session's question, typed in the reviewer session at
  00:49 local on 2026-12-03 and relayed: "OK". It answers a message that offered two choices (keep the file
  uncommitted, or commit it like the earlier features) and recommended keeping it uncommitted until a sync refuses on
  it; the recommendation and the reading that "OK" accepts it are the reviewer session's. The clarify sync did not
  refuse on it. It stays uncommitted.
- **A pause.** The crew's session stopped on the model's usage limit after 00:51 local on 2026-12-03 and resumed at
  16:35 local on 2026-12-04 on another model, chosen by the maintainer. Nothing moved in between: the branch, its
  remote and the lifecycle position were re-checked before the sync.
- **Before the packet.** `2f0d941cd` (the clarifications) was pushed under the standing word; Specrew CI (run
  46988910987), Test (run 46988910801) and Cross-Platform Validation (run 46988910818) concluded success, every job on
  its first attempt, as did the three runs on `81b007381`. The sync opened the crossing at 16:36:11 local on
  2026-12-04.
- **The verdict.** The maintainer typed the clarify approval, the bare phrase, in the crew's session. The stored
  record: verdict 2 of the feature, specify to clarify, recorded at 16:37:25 local on 2026-12-04, bound to commit
  `2f0d941cdb0a42ad8d195e96ce358c63759ac168`, evidence source `hook-captured-from-transcript`, with a turn identity;
  the turn ledger classes that turn as typed by the user. No crossing is pending. No prompt was opened and no
  instruction was given, so the packet's defaults stand: the acceptance replay uses the deterministic fake reviewer,
  and a user's own Markdown inside a deployed folder is not linted.
- **The capture line again ordered the next stage in the same turn** (entry E26). The crew did not start it.

## Candidates Found After the Clarify Verdict (Not in Scope)

Passed by the reviewer session on 2026-12-04 under the maintainer's standing word of 2026-11-23 03:39 local ("You
should auto pass any finding: again: pass it"). Found on a downstream project running the released 0.40.0 on
2026-12-03 and 2026-12-04; the reviewer session's line numbers were read on the release, and the sites below were
re-read on this tree (`52d8c3ef1`) by a read-only research agent of the crew's session. None is in this feature's
scope; adding any is the maintainer's decision.

- **E40, size 2 (or 5). A later iteration of an existing feature has no governed specify or clarify.** After an
  iteration closeout the cycle resets only when the working boundary is at or after plan
  (`Get-SpecrewBoundaryCycleReset`, `shared-governance.ps1:1366-1408`), and the crossing that opens is always
  closeout to plan (`New-SpecrewPendingCrossingScope`, `:3329-3330`). So a specify sync in a later iteration moves the
  session record and opens nothing to approve, and the authorization writer would likely refuse a typed specify
  approval there as a backward move (`:4686`). The user guide's second-iteration example (`docs/user-guide.md:322-336`)
  tells the human to type the specify and clarify approvals. Two ways: the engine opens those crossings when the spec
  changed since the closeout (a change to the crossing contract, 5); or the guide and the start prompt say that a spec
  amendment in a later iteration is approved at the plan verdict, and the plan packet shows "spec amended since
  iteration N" (2). Would fit iteration 2 (the plan-packet line beside E07's packet text) or iteration 3.
- **E41, size 2 (or 5). The workshop checkpoints in a later iteration.** The agenda preview reads `agenda_contract`
  under strict mode (`confirm-workshop-agenda.ps1:130`) and crashes on a controller in the older shape, before its own
  refusal can run; neither checkpoint script takes an iteration (`:3-15`, `confirm-workshop-lens.ps1:34-40`), while
  the skill says design analysis uses the iteration's own file (`design-workshop.md:303-306`, then `:501`). About two
  thirds overlaps feature 203's hand-back entry N. Safe reads and a named refusal in both scripts: 2. An iteration
  parameter for both writers and the skill: 3 more. All of entry N with it: about 5. Would fit iteration 3, beside the
  skill fixes E37 and E38 if moved there.
- **E42, size 2 (or 3). The reviewer catalog's reference rewritten by a review launch.** The only writer of a host
  row's authorization reference is `specrew-review.ps1:672-767`, and it runs whenever `--host` and
  `--authorization-ref` are both given, including with `--live`, so a review round launched with a round's reference
  rewrites the host's standing reference. Three suggested-fix texts use a fixed reference
  (`review-campaign-orchestrator.ps1:1464`, `refocus/implement.md:18`, `refocus/review-signoff.md:13`). The specify
  gate then requires an exact match with the feature's implementation rules (`design-analysis-gate.ps1:1244-1259`).
  Fix: the gate requires the host to be allowed and installed and treats a different reference as a note (2); a live
  launch does not rewrite an allowed row's reference, and the suggested commands agree (3). Would fit iteration 3,
  with the review-authority entries.
- **E43, size 3 (or 5 to 8). One line that says where the human is and what to type next.** The maintainer's words,
  typed in that downstream session at about 22:48 local on 2026-12-03 and relayed: "Something is wrong with the
  process, SPecrew should lead me and tell me what to do in each stage". A shared next-step line (stage, what happens
  next, the exact line to type, if any) on the orientation banner, the start prompt, the pending-verdict stop artifact
  (including its silent paths) and the gate-stop skill: 3. On every refusal builder too, about 17 sites: 5 to 8. The
  packet checks must accept the extra line. Would fit iteration 3, with the display entries.
- **E44, size 1 (or 2). The specify sync's preflight-only mode writes files.** The lint gate, with its auto-fix, runs
  before the preflight-only return (`sync-boundary-state.ps1:1895`, return at `:1953-1961`), so a preflight-only run
  repairs Markdown files. Fix: in preflight mode the lint step reports and fixes nothing; 2 with its guard test. It is
  a separate fix in the same function as E20 and lands with it: would fit iteration 1, beside E20.
- **E45, found by the crew on 2026-12-04, not sized. Two phrase families for the design-analysis decision.** The
  governed recorder takes the human's line in the form "design decision: option <n>" and says the
  "approved for plan with Option" form "is defined nowhere" (`record-design-decision.ps1`), while the design-analysis
  gate and its durable packet require the "approved for plan with Option <X>" shape (`design-analysis-gate.ps1:741`,
  `:884`), and the lifecycle text in the start prompt names that shape as the verdict. A human is offered one form and
  a recorder accepts the other.

- **E46, size 1, found by the crew on 2026-12-04. A freshly scaffolded iteration fails the project's own lint.** The
  iteration scaffold writes `drift-log.md` without a final newline (MD047) and a `quality/hardening-gate.md` whose
  placeholder code spans begin or end with a space (MD038, four places). Fix: the two templates, and a test that a
  freshly scaffolded iteration passes markdownlint. Would fit iteration 1, beside the other template fixes.
- **E37 covers a second script.** The governed design-decision recorder (`record-design-decision.ps1`) fails the same
  way as the workshop checkpoint example when its option lists are passed comma-separated after a `-File` launch ("A
  positional parameter cannot be found that accepts argument …"), which is the form its own help example shows. Met on
  2026-12-04 while recording the maintainer's design decision; called in-process it worked. E37's fix and its test
  cover both scripts.

## The Design-Analysis Stop of Iteration 001

- **Before-plan.** The quality-profile resolver gave a bounded custom composition (no preset matched the repository's
  stack). The reviewer session accepted it, with PSScriptAnalyzer on changed scripts, markdownlint, Pester and the
  governance check as the stack's tools, CI's lint job as the reference for the PSScriptAnalyzer settings, and retry
  and idempotency not applicable to iteration 001.
- **The decision.** The maintainer typed `design decision: option B` in the crew's session at 16:58:27 local on
  2026-12-04; the turn ledger classes it as typed by the user. It was recorded in the same turn as decision
  `i001-design-option` (chosen B, `typed-turn-verified`). Draft commit `e3395693c`, decision commit `1f9136202`. The
  pre-plan gate passes with Option B.

## A Red CI Run on a Records-Only Commit

- **What failed.** Specrew CI run 47356947923 on `ff289e93e` (the candidates commit, records only), attempt 1: the job
  "Deterministic gate" (145126770959) failed in the step "F-198 honesty regression suite (NFR-007)", "1 of 135 FAILED
  in 671.525s", and the job "Contract lane" (145134214530) was skipped. The failing suite was
  `tests/continuous-co-review/unit/review-authority-store.Tests.ps1` (T045, the immutable JSON review store), one case
  of fifteen: "has one claim winner across barrier-synchronized processes", line 291, "Expected 0, but got 134". The
  child processes exited 134 before running, each with "Unhandled exception. System.IO.FileLoadException: The given
  assembly name was invalid. File name: 'System.Collections.Specialized, Version=10.0.0.0, Culture=neutral,
  PublicKeyToken=b0ﾰ'" from `System.Reflection.AssemblyNameParser.Parse`.
- **Beside it.** Test (run 47356947974) and Cross-Platform Validation (run 47356947860) were green on the same commit,
  and the same suite passed in Specrew CI run 46988910987 on `2f0d941cd`.
- **The crew's reading, not proven**: a runtime fault on the Linux runner, not the change; the commit touched one
  Markdown record under `specs/207-show-stopper-fixes/` and three bookkeeping files under `.squad/`, none of which
  the suite reads.
- **No rerun.** The suite is on no rerun list. The reviewer session's ruling: no rerun and no request for one while
  Specrew CI on the two later heads (`e3395693c` and `0a7a294a1`), which run the same suite on a superset of the
  content, has not ended; if both end green the red stays a one-off sighting; if the same case fails, it goes to the
  maintainer.
- **The crew's miss.** At 17:00:24 local the crew pushed `e3395693c..0a7a294a1` seconds after this run had concluded
  red. The push script printed the red and pushed anyway, because its gates checked the new commits, not the previous
  push's CI. The rule adopted from then on: before any push, the previous push's three workflows must have concluded
  green; a red run or one still in progress stops the push.

## The Candidates Taken In (Amendment 1)

The maintainer was asked in the crew's session whether to take all seven candidates (E40 to E46) with a fourth
iteration, or only E44 to E46, with the crew's recommendation to take all seven. Their words, typed at 23:22:38 local
on 2026-12-05: "take all seven". The spec carries it as Amendment 1 (FR-050 to FR-057):

- **Iteration 1, 27.5 points**: as before, plus E44, E45 and E46.
- **Iteration 2, 21 points**: unchanged.
- **Iteration 3, 22.5 points**: unchanged.
- **Iteration 4, about 10 points**: E40 (text and a plan-packet line, 2), E41 (safe reads and a named refusal, 2),
  E42 (with the writer guard, 3), E43 (orientation, start prompt, stop artifact and gate-stop skill, 3).
- **Total**: about 81 points before review rework.

## Candidate Found at the Plan Sync (Not in Scope)

- **E47, size 1, found by the crew on 2026-12-06. The maintainer's first name shipped into users' projects.** The
  writers, re-read on this tree:
  - `extensions/specrew-speckit/scripts/scaffold-iteration-artifacts.ps1:734` and its `.specify` mirror: every
    project's iteration drift log gets "Escalate to Alon for resolution";
  - `templates/squad/agents/worf/charter.md:30`: a deployed agent charter says it escalates "to Alon for final
    reviewer judgment".

  The other occurrences in this repository are records (`.squad/` files and earlier features' iteration logs), not
  writers. Fix: the two texts say "the maintainer" (or the project's own owner), with a test that a fresh scaffold and
  the deployed charters carry no personal name, using the self-leak deny list that already names it. Would fit
  iteration 2, beside E46 (the same scaffold).

## The Plan Verdict

- **Before the packet.** The plan sync refused twice and both causes were cleared (iteration 001's DRIFT-001 and
  DRIFT-002): one uncommitted scaffold file, named by no path; then the iteration plan the plan stage owes. The
  maintainer typed the plan approval twice before the crossing existed (about 23:59 and 00:06 local on 2026-12-06);
  both were refused with nothing recorded, as they should be. CI was green on `ccfb22397` before `63296811d` was
  pushed; the sync opened the crossing on `63296811d`.
- **The verdict.** The maintainer typed the plan approval, the bare phrase, in the crew's session. The stored record:
  verdict 3 of the feature, clarify to plan, recorded at 00:56:02 local on 2026-12-06, bound to commit
  `63296811de098f1705b97430f53bd539c7ca3a6c`, evidence source `hook-captured-from-transcript`, with a turn identity; the
  turn ledger classes that turn as typed by the user. No crossing is pending.
- **What it approved**, as the packet listed it: the five-iteration split (20, 18.5, 17, 18 and 7.5 points, none over
  the cap); Amendment 1 ("take all seven", FR-050 to FR-057); the three clarify answers; the review budget; the E43 move
  to iteration 4; and the parked scaffold files as a recorded workaround. The packet said that approving as written
  approves five iterations; the maintainer opened no prompt and gave no instruction.
- **E47** stays a candidate: the packet offered it, and the bare approval did not take it in.
- **The capture line again ordered the next stage in the same turn** (entry E26); the crew did not start it.

## The Tasks Verdict

- **Before the packet.** The tasks sync opened the crossing on `4ff50d7be`. The maintainer typed the tasks approval
  three times before that crossing existed; all three were refused with nothing recorded.
- **CI on the bound commit.** Specrew CI and Test were green on `4ff50d7be`. Cross-Platform Validation run
  47583113729 failed in one job, "Deterministic fake-provider review runtime (windows-latest)": 5 of 13 cases in
  `review-cross-platform-fault-matrix.Tests.ps1`, four with `reviewer-process-exit-code:-1073741502` (0xC0000142, a
  process that failed to initialise) and the timed-out case. The commit changed records only. The maintainer's word,
  relayed by the reviewer session with their words and time (10:01 local on 2026-12-06): "rerun the failed Windows job
  once". The crew started the one rerun (attempt 2); its result is recorded when it ends. **Result**: attempt 2
  succeeded, the Windows job green (job 146006683811, 10:09:09 local), all eight jobs green, so every workflow on
  `4ff50d7be` is green. One sighting of this fault; a second goes to the maintainer.
- **The verdict.** The maintainer typed the tasks approval, the bare phrase, in the crew's session. The stored record:
  verdict 4 of the feature, plan to tasks, recorded at 10:01:18 local on 2026-12-06, bound to commit
  `4ff50d7beb48c5616d2eea7c15980a53b1a8ef91`, evidence source `hook-captured-from-transcript`, with a turn identity; the
  turn ledger classes that turn as typed by the user. No crossing is pending.
- **What it approved**: `tasks.md` for iteration 001, T001 to T012 (19 points; 20 of 20 with E35's spent point), each
  red first, traced both ways to fifteen requirements; and Amendment 2 (E47 to iteration 2).
- **The capture line again ordered the next stage in the same turn** (entry E26); the crew did not start it.

## The Before-Implement Verdict

- **Before the packet.** The four parked scaffold files were restored with their hashes unchanged and decided one by
  one (iteration 001's DRIFT-001, resolved); the hardening gate was filled, verdict ready. The records were pushed
  under the records-only word after the rerun went green, the contract file on the reviewer session's ruling; CI was
  green on `c06728c14` (Specrew CI 47626428505, Test 47626428470, Cross-Platform 47626428504). The sync opened the
  crossing on `c06728c14` with no refusal; the home hook files were unchanged before and after.
- **The verdict.** The maintainer typed the before-implement approval, the bare phrase, in the crew's session. The
  stored record: verdict 5 of the feature, tasks to before-implement, recorded at 19:18:43 local on 2026-12-06, bound
  to commit `c06728c14c0841274e359784d1ee5536153e3eae`, evidence source `hook-captured-from-transcript`, with a turn
  identity; the turn ledger classes that turn as typed by the user. The capture set iteration 001's plan to
  `executing`.
- **What it approved**, as the packet listed it: iteration 001's tasks T001 to T012, the hardening gate, and the review
  budget (3 rounds, codex then copilot, an infrastructure-failure cap of 2). The packet also said that code is not
  pushed under the records-only word (a separate push word from the maintainer, given to the reviewer session), and
  that a failing-test commit is always pushed together with its fix, so a red CI is never expected. The maintainer
  opened no prompt and gave no instruction.

## The Review Findings Rule (Standing, 7 Dec)

The maintainer, typed to the reviewer session at 01:24 local on 2026-12-07: "Yes, we will fix all finding always in
207 since this is the goal of 207 - to remove bugs". For every review round of 207: every validated finding is fixed
in 207, none deferred or dropped. A finding that belongs to a task planned in a later iteration moves there with its
id and is fixed there. A finding the crew judges not to be a defect goes to the reviewer session with the evidence,
which decides and records why. The crew still sends each round's findings with severities and proposed fixes before
fixing; the reviewer session rules on the order and the approach, not on whether. Rework is recorded against its task
with its actual effort; a rework that would pass the iteration's 20-point cap goes to the maintainer.

## Candidates Reported After the Before-Implement Verdict (Not in Scope)

Reported by the reviewer session on 2026-12-06 from downstream trials and its own reading, recorded under the standing
word of 23 Nov (recording only). None is sized; none joins a scope without the maintainer's word.

- **E48, not sized. The hardening gate's verdict mismatch does not say what `ready` means.** In a downstream trial
  (another project, its iteration 004 plan) the governance check said "hardening-gate.md overall verdict should be
  'ready' based on the concern rows but found 'blocked'". The message does not say that `ready` means every concern row
  is addressed at planning time, not that a review ran, nor that the gate-level Approval Ref must stay empty; the
  agent there refused to set `ready`, taking it as a claim of an unrun review. On this tree: `Get-HardeningExpectedVerdict`
  (`extensions/specrew-speckit/scripts/validate-governance.ps1:2978`) and the message at line 3159. Fix: the message
  says what `ready` claims and what it does not. Near E46 (the same file's scaffold) and the refusal texts of
  iteration 2.
- **E49, not sized. The scripts disagree on which words count as an empty cell.** On this tree, `Test-IsNullish` in
  `shared-governance.ps1:6510` and `scaffold-reviewer-artifacts.ps1:830` accepts `tbd` and `unknown` as empty;
  `validate-governance.ps1:488`, `resume-iteration.ps1:38`, `manage-escalation-state.ps1:48` and
  `scaffold-retro-artifact.ps1:191` do not; none accepts `pending`. The same cell can be empty to one gate and filled
  to another. Fix: one definition, used by all six, with a test over the word list.
- **E50, not sized. A boundary sync run from a second worktree reports success it did not have.** In a downstream trial
  the sync, run from a second worktree of the same project, exited 0 with `success: false` and "unrecordable". The
  authorization record (`.specrew/start-context.json`) is local to the original checkout. Fix: the sync refuses with a
  non-zero exit and names where the authorization record lives.
- **E51, not sized. A parked verification-plan file keeps stale fixed paths.** Found by the crew at T003 (E04);
  recorded on the reviewer session's ruling of 6 Dec. `.specrew/verification-plan.signoff-lanes.json` holds three
  governance commands that name iterations by path (202's 003, 206's 002, 205's 003), the shape T003 removed from the
  plan. The preflight does not run that file's commands and the sweep reads only its suite paths, so they are harmless
  while nothing runs them. Fix: remove those commands or regenerate the parked file.
- **E52, not sized. A review's progress lines hide its preflight.** Recorded on the reviewer session's word of 7 Dec,
  from 207's round 1. The first line says "review requested elapsed=0.0s remaining<=900.0s - run requested"; the
  preflight then runs about 35 minutes of lanes with no progress line, before the 900 s reviewer limit starts. The
  maintainer and the reviewer session read it as a 15-minute round and thought it overdue at 25 minutes. Fix: a
  preflight progress line that says what it runs (the number of lanes, and the expected time from the plan's limits or
  the last measurement), and the 900 s shown when the reviewer stage starts. Source: `New-ReviewProgressEvent` in
  `scripts/internal/continuous-co-review/review-progress-projection.ps1` (its default `TimeoutSeconds` of 900, and
  the remaining time computed from it from the first event). Round 2 (`run-20261207-035119890-b1b9a201`) measured
  the same: the preflight passed at 2,843.3 s, every line from then on said "remaining<=0.0s", and the reviewer ran
  about 350 s (from 2,843.7 s to terminal at 3,192.9 s).
- **E53, not sized. Update and init steps that turn a failure into a summary line.** Recorded on the reviewer
  session's ruling of 7 Dec, as the siblings of the fail-open hook step fixed in T007 (iteration 001 DRIFT-016). The
  coordinator instruction refresh (`coordinator-instructions-skipped` and `-failed`); `template-retired-warning`;
  `runtime-retired-warning`; the consumer-assumption advisory when its checker is unavailable; the verification-plan
  setup's warning; the extension stamp's printed warning; and `specrew init`'s use of the same hook step, which keeps
  a failed host as a summary line. Each failure should be reported where the person looks, or shown not to matter.
- **E54, 0.5 points (task overrun), fixed in iteration 001. The closeout-gate warning test is not real on Linux, and
  no CI job ran it there.** The crew found it in WSL during T011. It is pre-existing: it fails the same way on
  origin's `70202decb`. The reviewer session ruled it in on 7 Dec, under the standing findings word.
  `tests/unit/closeout-gate-git-warnings.tests.ps1` made git warn only through a Windows long path, so on Linux its
  "fixture is real" check failed (1 of 4). The suite ran only on Windows: in a verification-plan lane, and in the
  release gate's full sweep. The fix uses an unreadable folder off Windows (`ef05a5891`); git's CRLF warning was
  measured and does not reach `git status`. The suite is also a step in Cross-Platform Validation's three-OS matrix
  (`c852905ed`).
- **E55, not sized; recorded only, no fix in this iteration. One Stop hook run takes 8 to 10 seconds.** Recorded on
  the reviewer session's word of 7 Dec, for the maintainer.
  - **The medians**: measured during iteration 001's round 2 sweep on one Windows machine. Each run is one Stop
    dispatcher run on a scratch clone, with the real provider catalog and a private home. Medians of 5 runs: 8.35 s
    and 8.93 s in two separate sets, and 9.56 s and 9.73 s when the sets were alternated (iteration 001 DRIFT-027).
  - **One instrumented run** at `634686d84`. A copy of the dispatcher in the clone wrote timestamps, and
    `GIT_TRACE_PERFORMANCE` timed git. One warm-up run came first. The run took 12.79 s in all:
    - the dispatcher's own start and setup, up to its providers: 1.58 s;
    - the one git snapshot: 0.57 s;
    - three providers, each a separate `pwsh` process, run one after another: handover 3.25 s, conformance 3.00 s,
      co-review navigator 3.77 s (10.02 s together);
    - the dispatcher after its providers: 0.50 s.
  - **Inside those figures**:
    - Git: six processes, 0.09 s in all.
    - `pwsh` start: a bare `pwsh -NoProfile` start takes 0.41 s (median of 5), so the four processes cost about
      1.6 s.
    - The rest, about 10.5 s, is module and script loading, the providers' own logic, and their store writes. The
      store writes were not separated from the loading: that needs each provider instrumented, which this recording
      did not do.
  - **Where the time goes**: in the three providers, which run one after another. Each starts its own `pwsh` and
    loads its own scripts. Git is not a material part of it.

## Local Artifacts Cited, Not Copied

- The 203 crew's scope proposal (`scope-proposal-show-stopper-fix.md`) and its note (`note-203-merged.md`), in that
  crew's session scratch folder.
- The full-sweep result files for `ea58f1d96`, in the sweep runner's temp folder, named by the full revision id.
- The reviewer session's notes on the three deadlocks seen on the released version (entries E09 to E11), relayed by
  message on 2026-12-02; their line numbers refer to the release.
