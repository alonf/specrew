# Feature Specification: show-stopper fixes

**Feature Branch**: `207-show-stopper-fixes` (branched from main at `52d8c3ef1`)
**Created**: 2026-12-02
**Status**: Draft
**Input**: The maintainer's scope decision of 2026-12-02 on the open problems found on projects running the released
version and during features 203, 205 and 206. In their words the feature "fixes the bugs we found, makes the user
experience better and the SDLC smooth". Scope, constraints and design drivers come from the completed design
workshop: the product grounding and the agenda were confirmed by the maintainer's typed replies, and the nine lenses
were delegated by their typed reply and decided by the crew with the reviewer session. The records are under
`specs/207-show-stopper-fixes/workshop/`; the entries E01 to E46 cited below are in `workshop/scope-evidence.md`.

## Amendment 1 — 2026-12-05: Seven Candidates Taken In

After the clarify verdict, seven candidates were found and sized: five met on a downstream project running the
released 0.40.0, passed by the reviewer session under the maintainer's standing word of 2026-11-23, and two found by
the crew (E45, E46). The maintainer's words, typed in the crew's session at 23:22:38 local on 2026-12-05, in answer to
the question whether to take all seven with a fourth iteration or only E44 to E46: "take all seven".

- E44, E45 and E46 join iteration 1 (it grows from 23.5 to 27.5 points): FR-050 to FR-052.
- E40 to E43 form a fourth iteration of about 10 points: FR-053 to FR-057. Each in the form the crew recommended when
  the question was asked: E40 as text and a plan-packet line, not a new crossing; E41 as safe reads and a named
  refusal; E42 with the writer guard; E43 on the orientation, the start prompt, the pending-verdict stop artifact and
  the gate-stop skill.
- The feature grows from 67 to about 81 points before review rework, in four iterations.

This amendment changes the approved specification after its specify and clarify verdicts. A later iteration of this
lifecycle has no specify or clarify crossing of its own (that is entry E40); the amendment is therefore shown to the
maintainer at the plan boundary of iteration 1, and approved with the plan.

## Amendment 2 — 2026-12-06: E47 Taken In

The maintainer's words, typed in the reviewer session at 00:57 local on 2026-12-06 and relayed: "add E47 to iteration
2". E47 (1 point): the iteration scaffold and one deployed agent charter write the maintainer's first name into every
user's project. FR-058; iteration 2 grows from 18.5 to 19.5 points, still under the cap; iteration 1 is unchanged. The
feature is 82 points. Approved with the tasks of iteration 1 at the next boundary, since no crossing of its own
exists for it (entry E40).

## Amendment 3 — 2026-12-26: Beta45 Is a Short Release, and Iteration 2 Is Re-Sorted

Iteration 1 closed on 2026-12-25 and 0.40.0-beta44 was published. On its first night on real projects it stopped
users in ways the iteration plan had not listed (entries E216 to E221 and D-1 to D-10; iteration 001 DRIFT-095 and
iteration 002 DRIFT-001).

**The direction.** The maintainer's words, typed in the reviewer session at about 03:28 local on 2026-12-26 and
relayed: "I think that we must automate the walk, we can use the harness SDK if needed. We should also relax some
rules - we thought that having strict rules will make a better result - but we have found that we spend most of our
effort fighting these rules." Their answers in the reviewer session's question dialog before 03:35 local, as that
session summarised them: preparation starts now; beta45 contains the blockers and the walk first; it lives in this
feature as the next iteration. From this the reviewer session relayed a freeze for the iteration: no new gate, form
or typed line until the walk is green, and where a defect has two fixes, the one that removes or loosens a rule.

**The four decisions.** The reviewer session asked four questions in its dialog at about 03:50 local and read the
answers at 13:47 local on 2026-12-26; the dialog gives no time for each answer. Each option the maintainer chose,
by its title and the text shown with it:

1. On the review command's override-block choice (E218): "Remove that route (Recommended)" - "The command no longer
   writes the acceptance for campaign reviews. Your typed stop line (fixed in the same release) becomes the only
   way. Adds no rule; a human in a plain terminal loses this command path."
2. On the two major findings of review round 17, deferred to beta45 by typed lines on 2026-12-25: "The release
   after (Recommended)" - "They move with the ease-of-use work, where typed lines are redesigned anyway. The crew
   records your decision in the drift log; beta45 stays short." (Iteration 002 DRIFT-002.)
3. On the five fixes placed first in the next iteration on 2026-12-17 (E136, E134, E132, E137, E135): "Crew's
   suggestion (Recommended)" - "E134 comes into beta45 only if the walk's Codex reviewer on Windows hits it. The
   other four move to the release after, still before 0.40.0 stable." (Iteration 002 DRIFT-003.)
4. On how to start: "Open the plan, as drafted (Recommended)" - "The crew commits the plan and shows you the plan
   packet in the 207 window; plan, tasks and before-implement approvals are yours to type. One release, with the
   walk." (A last sentence about one downstream project is left out here.) The question quoted 18.5 points, the
   figure before the first answer planned E218's fix; with it the iteration was 19.5, it is 20.5 of 21 after the
   rule and the fifth decision below, 20.75 with the item shown after the sixth, and 21.25 of 21.25 after the
   seventh.

**A design rule for the iteration.** The maintainer's words, typed in the reviewer session at 13:57 local on
2026-12-26 and relayed: "All the Specrew script must use UTC as its time and only when sending messages to the user
or accepting time from the user, they need to convert." It is FR-070. E221 is the fifth defect of this class on
record: three are named in the header of `extensions/specrew-speckit/scripts/timestamp-read.ps1` and a fourth in
the comment of the authority store's own time reader.

**The fifth decision, on the iteration's size.** The reviewer session asked in its question dialog and read the
answer at 14:20 local on 2026-12-26 (relayed with the words; a downstream project's name is left out in both,
marked in brackets):

- The question: "The 207 plan for beta45 is pushed (CI running) at 20 of 20 points. Two things want room: your UTC rule (I
  split it: the 20 time-reads that decide whether your typed line counts now, the other 75 later) and the
  gate-header stop you just hit in [a downstream project] (0.5 point, it belongs with the hardening-deferral fix).
  How large may iteration 002 be?"
- The option chosen: "21 points (Recommended)" - "The UTC split as I ruled it, plus the gate-header fix. Nothing more moves out;
  the multi-requirement deferral fix that hit [a downstream project] stays in. 20.5 of 21. Four small items with
  easy workarounds wait for the release after."

**The sixth decision, on who builds the real-host driver.** On the evening of 2026-12-26 the CI speed crew, which
had walked beta44 through all nine approvals on Claude Code with a scripted model, sized the driver at about 9
points for the smallest slice that is still a release test; iteration 002's plan had given the whole real-host
layer 2.0. The reviewer session proposed that the CI speed crew build the driver as its own work item. The
maintainer's words, typed in the reviewer session's window at 21:45 local and relayed: "yes, CI speed crew builds
the driver". As relayed, the driver is outside this feature's branch and this iteration's capacity; its first slice
is Claude Code on Windows with a scripted model; Codex, Linux, a CI job for the real-host layer and a real model are
not in beta45; this feature's crew writes the human's lines and the expectations for its fixes and runs them on the
release candidate before the tag.

**One item joins from that walk, for the maintainer's verdict with the plan.** The scratch walk met a stop at the
iteration closeout: the closeout guidance tells the agent to write a state the closeout gate refuses. The reviewer
session ruled that its fix, a text change of 0.25, is shown in iteration 002's plan for the maintainer to approve
or strike there. It is FR-071.

**The seventh decision, on a stop the iteration's own work met.** After the first task, governance on iteration
002's own folder failed: the validator demanded two lines in `state.md` that none of Specrew's writers writes
(iteration 002's drift log, DRIFT-013). It stops this repository now and a user's project at its thirteenth
feature. The crew sized the fix that loosens the rule at 0.5 points, against 0.25 free. The maintainer's words,
typed in the crew's window at about 00:40 local on 2026-12-27:

"The owner approves fixing DRIFT-013 now as recommended by the red review session, at 0.5 points, raising the
iteration cap to 21.25. Verify the product fix, then push the approved 207 work to its intended branch. Stop
afterward; no later tasks, merge, release, or deployment."

It is FR-072, at 0.5, and the iteration's cap is 21.25.

**The eighth decision, on continuing and on the size.** After T021 was pushed and green, the maintainer typed in
the crew's window at 02:20 local on 2026-12-27:

"The owner says yes: continue the remaining iteration 002 tasks in planned order, starting with fast-walk then
blockers. Resume under the previously agreed conditions for local work and pushes, stopping at the review
boundary; no merge, tag, release or deployment. The owner approves the small size overrun: iteration size can
differ from plan. Note in the retrospective that it was a little too large and take this into account in the next
planning. Resolve and rerun the release-checklist test against the approved size and intended policy/fixture; do
not assume or suppress its failure. Report actual results."

No requirement is added or changed by it. The iteration stays at 21.25 of its 21.25; the default of 20 is restored
when it closes, as before. The retrospective of iteration 002 owes the note about its size (iteration 002's drift
log, DRIFT-016).

**The ninth decision, on a stop the real-host walk met at the first command.** The CI speed crew ran `specrew init`
of the packed 0.40.0-beta44 with the GitHub command-line tool (`gh`) off the PATH: init ended with exit 4 and
listed `gh` under "Missing required dependencies", marked "(optional but recommended)" (iteration 002's drift log,
DRIFT-033). The crew sized the fix that loosens the rule at 0.5 points by reading. The reviewer session put two
questions to the maintainer in its own window at 21:44 local on 2026-12-27, quoted as it relayed them:

"1. Init without `gh` into beta45 (half a point, outside the plan). I recommend yes."
"2. Two short test suites added to the push job, the long one to the CI speed work item. I recommend yes."

The maintainer's words, typed in the reviewer session's window at 21:50:43 local on 2026-12-27 and relayed with
that time:

"1. without gh you mean with no remote repo? I agree"
"2. yes"

Two limits, as the reviewer session relayed them. The first answer carries a question; the reviewer session
answered at 21:51 that `gh` here means the GitHub command-line program is not installed, and no objection had come
when it relayed the words. The second answer covers the two suites on a push; it does not name a step in a
workflow file, and none is added.

The first is FR-073, at 0.5, and the iteration's cap is 21.75 (the size was accepted by the eighth decision; the
validator refuses a plan above the configured cap, so the cap is recorded). The second adds no requirement: two
suites that only a lane named are added to the registry that runs on every push (iteration 002's drift log,
DRIFT-032 and DRIFT-034).

**The tenth decision, on a stop the walk on a stored older project met at the specify step.** On a project's
second feature, when the spec is written before the design workshop is settled, the specify sync refuses and
offers one line to type ("skip the design workshop"); typing it did nothing, and the sync refused again, with no
way out (iteration 002's drift log, DRIFT-036). The released 0.40.0-beta44 has the same stop. The crew sized the
fix that loosens the rule at 0.5 points. The reviewer session put it to the maintainer in its own window, at 23:04
local on 2026-12-27 and again at about 23:32, quoted as it relayed them:

"Decision for you: add this fix to beta45 at half a point (plan becomes 22.25)? Yes (I recommend): it loosens a
rule and adds none ... No: it goes to the release after, and beta45 ships with the dead end known."

"207: still one open decision, the second-feature dead end at half a point for beta45. I recommend adding it."

The maintainer's words, typed in the reviewer session's window at 23:34:47 local on 2026-12-27
(2026-12-27T21:34:47Z) and relayed with that time:

"207: add it"

A first form of the same line, typed 29 seconds earlier, had a typing slip; the reviewer session relayed both and
named this one as the decision's words. It covers that one fix. It does not cover the other things the same walk
found (DRIFT-036).

It is FR-074, at 0.5, and the iteration's cap is 22.25.

**The eleventh decision, on the release walk.** The walk on a stored older project does not take the real upgrade
path (iteration 002's drift log, DRIFT-036, the tenth thing). The CI speed crew tried the path by hand and is
building it into its real-host driver. The reviewer session put the question to the maintainer in its own window,
quoted as it relayed it:

"Decision for you: should the upgrade walk be required before beta45 is released? - Yes (I recommend): one run,
about 50 minutes on a quiet machine. It tests the step every one of your projects will take, and a failure there
is one you would otherwise meet on the desktop. - No: it runs when ready, for information, and does not hold the
release."

The maintainer's word, typed in the reviewer session's window at 00:47:57 local on 2026-12-28
(2026-12-27T22:47:57Z) and relayed with that time:

"Yes"

The walk: the published 0.40.0-beta44 takes a project to its feature closeout; the candidate's update command runs
on that project; a second feature then starts under the candidate and goes through all nine stages, once. It is
one more required run in the release walk of FR-048, and its result is named in the release text. It adds no
requirement to the product, and no gate, form or typed line. What it adds to the iteration's size is not decided
(iteration 002's drift log, DRIFT-040).

**The twelfth decision, on four small items.** The reviewer session put four items to the maintainer in its own
window at 03:14 local on 2026-12-28, quoted as it relayed them:

```text
3. Here, in my window: the four small decisions. A plain "yes" takes my recommendations:
- The scaffold line that names you is fixed in beta45 (a quarter point).
- The upgrade walk's case file joins the plan (a quarter point).
- The ledger folder in the ignore list goes after beta45.
- The conversation-file blocker: I bring you its size tomorrow, and you decide then.
```

The maintainer's word, typed in the reviewer session's window at 03:16:49 local on 2026-12-28
(2026-12-28T01:16:49Z) and relayed with that time:

"yes"

What it covers, item by item:

- The drift log that Specrew scaffolds for an iteration names a person on its line about a decision for a human
  (iteration 002's drift log, DRIFT-038). The fix is FR-075, at 0.25: a text change, with one assertion that a
  scaffolded log names no person.
- The case file for the upgrade walk (the eleventh decision) joins the plan at 0.25, under FR-048.
- The ledger of typed turns in the ignore list that init and update write (DRIFT-036, the third thing) is placed
  after beta45.
- The records that stop counting when the conversation file is not at its stored path (DRIFT-036, the second
  thing) are not decided; the maintainer decides after seeing the size of the smallest fix.

The iteration's cap is 22.75.

**The thirteenth decision, on the records that depend on the conversation file.** The reviewer session put three
choices to the maintainer in its own window on 2026-12-28, quoted as it relayed them (the line of three dots is
the reviewer session's own omission):

```text
Your choices
1. Lighter fix, about 1 point (I recommend). It adds no typed line and removes both dead ends.
   - Review: if the approval's record exists but its conversation file is missing, the review still runs and the approval is noted as unverified.
   - Workshop: a skip you type in the current conversation stands, even though the old product answers can no longer be confirmed.
   - What it weakens: an agent that forged an approval record pointing at a missing file could get review rounds run. It could not cross any step or start implementation. And under a skip, old workshop answers stand without proof you gave them.
2. Strict fix, about 1.75 points. Nothing is weakened: you retype a line and it counts. The size is less certain, and one part is unverified.
3. After beta45. The release notes warn plainly, and the dead ends stay.
...
One condition. I am still waiting for one fact from the crew: whether the lighter fix takes a stuck project all the way to closeout, or only one step further. If you say "1", I will tell the crew to build it only if that answer is yes, and bring it back to you otherwise.
The plan would grow from 22.75 to 23.75 points.
```

The maintainer's word, typed in the reviewer session's window at 03:50:28 local on 2026-12-28
(2026-12-28T01:50:28Z) and relayed with that time:

"1"

How the condition came out, and what is built (the reviewer session's reading, relayed at 04:15 local on
2026-12-28; iteration 002's drift log, DRIFT-043):

- **The review part meets the condition and is built.** One run on the stored older project, with a control,
  showed that once the review round can start, a project whose conversation file is gone goes through the
  review sign-off, the retrospective, the iteration closeout and the feature closeout, each approval typed in
  the new conversation. It is FR-076, at the 0.5 the maintainer was told.
- **The workshop part does not meet what the maintainer was told and is not built.** By reading, the product
  answers' typed reply is read in three places, not one, so the part is 0.75 to 1.0 and not 0.5, and a project
  that did the whole workshop is not sized. It goes back to the maintainer.

The iteration's cap is 23.25.

**The fourteenth decision, on typed stop lines that only a review launch applied.** A downstream project on
0.40.0-beta44 met it: one round of two found major findings, the crew asked the human what should happen to them
(a review stop the crew raises by asking), the human typed a deferral line for each finding, and the crew asked
for the review sign-off. Only a review launch applied typed stop lines; none was run, so none of the lines
counted, and the sign-off was refused until the human typed the partial sign-off line. The reviewer session put
two questions to the maintainer in its own window on 2026-12-28, quoted as it relayed them:

```text
1. The text fix (0.25 points): yes or no? Specrew tells the agent to run the review command after your typed lines and before the sign-off, and tells you that the sign-off does not apply them. I recommend yes.
2. The behaviour fix (about 1 point): in beta45 or after? The sign-off applies your stored typed lines itself. I recommend in beta45; with the text fix in, 'after' is a reasonable second choice.
```

The maintainer's word, typed in the reviewer session's window at 16:14:49 local on 2026-12-28
(2026-12-28T14:14:49Z) and relayed with that time:

```text
1. yes
2. in beta45
```

What is built (the reviewer session's rulings inside the decision, relayed at 16:14 and 16:25 local the same day;
iteration 002's drift log, DRIFT-050):

- **The behaviour fix is FR-078, at 1.0.** The sign-off sync applies the stored typed lines first, by the one
  landing the review command uses. The order the human met must end with the sign-off offered: a question the
  crew asked about the findings counts as answered, for the sign-off, once the human's typed lines have left no
  blocking or major finding open. A stop the engine raised because the reviewer changed its frozen copy keeps
  holding until its own answer.
- **The text fix is FR-077, at 0.25,** and its two sentences are written for the behaviour after FR-078, not for
  the state between the two.

Both join before the second review round, as changes outside the first round's findings. The iteration's cap is
24.5.

**The fifteenth decision, on a gap in a finished requirement that could not be deferred.** A downstream project on
0.40.0-beta44 met it at the retro. Its review record's Gap Ledger held lines that named a requirement and the
finding that found the gap, each deferred to a later release; every task of the requirement was done. The
governance check asked for `defer requirement <id> to <destination>`. The human typed that line, and the capture
answered that every task tracing the requirement was done, so there was nothing to defer. The check asked for a
line that the capture refused, whenever a review finds a gap in a requirement whose tasks are done: an ordinary
outcome of a review, with no way through. The reviewer session put the question to the maintainer in its own
window on 2026-12-28, quoted as it relayed it:

```text
One decision for you: should the fix join beta45? I recommend yes, because it is a dead end with no supported way out. The fix would loosen two rules and add none: the requirement deferral is accepted when the tasks are done, and a gap line naming a finding accepts your finding deferral. I will give you the size when the crew answers; I expect about half a point.
```

The maintainer's word, the first line of a message typed in the reviewer session's window at 17:03:36 local on
2026-12-28 (2026-12-28T15:03:36Z) and relayed with that time (the message's second line was an instruction to the
reviewer session on another matter and is not quoted):

```text
yes for adding to beta45
```

What is built (the reviewer session's rulings inside the decision, relayed at 17:04 and after the crew's reading
the same day; iteration 002's drift log, DRIFT-051). The size is 1.0 for both, which the reviewer session told
the maintainer after the half point it had expected:

- **The check's side is FR-079, at 0.5.** A Gap Ledger line that names a requirement and a finding accepts the
  human's typed deferral of either. The finding's deferral counts only when its decision names that finding.
- **The capture's side is FR-080, at 0.5,** in the form that removes the rule: the requirement deferral is
  accepted when every tracing task is done. The form that would accept it only when the review record lists a
  gap adds a reader on the hook's path and is not built.

Both join before the second review round, as changes outside the first round's findings. The iteration's cap is
25.5.

**What changes in this specification.**

- **New**: FR-059 to FR-080, under "Amendment 3" in the requirements below.
- **Reworded**: FR-048. The acceptance replay becomes an automated walk in two layers, with a stored project in an
  older beta's state, on the release candidate as packed. In beta45 its real-host layer is Claude Code on Windows
  with a scripted model (the sixth decision).
- **Retired**: FR-031. It asked the texts to say that a deferred gating finding still needs the partial sign-off
  line; with FR-064 it no longer does.
- **Iteration 2 is now**: FR-059 to FR-064, FR-066, FR-068 and FR-069; FR-070 for the path that decides whether a
  human's line counts, with its proof; FR-071; FR-072; FR-073; FR-074; FR-075; FR-076; FR-077; FR-078; FR-079;
  FR-080; and from the earlier split FR-022 and FR-048. 25.5 points of this iteration's 25.5 (iteration 002's
  plan; the seventh, the ninth, the tenth, the twelfth, the thirteenth, the fourteenth and the fifteenth
  decision).
- **Moved after iteration 2 to make room for FR-070, confirmed by the fifth decision**: FR-065, FR-067, FR-018,
  FR-021, FR-032, and FR-070 for the rest of the code (iteration 002 DRIFT-005).
- **In iteration 2 only if the walk meets them, each by the maintainer's decision at that time**: FR-016, FR-019,
  FR-020, FR-054, FR-055, FR-056, and entry E134.
- **After iteration 2**: every other requirement the earlier split placed in iterations 2 to 5, and the entries
  accepted for the earlier iteration 2 that this amendment does not name (E109, a warning at every boundary, is
  one). They belong to the
  release after beta45, with the ease-of-use work, where the walk measures them. Whether that work is a later
  iteration of this feature or another feature is not decided. The iteration column of the traceability table and
  the capacity text below are replaced by this amendment for iterations 2 to 5.
- **A condition on the iteration**: after the plan verdict nothing joins iteration 2 except a stop the walk itself
  meets, each by the maintainer's decision.

This amendment changes the approved specification after its specify and clarify verdicts. As for Amendments 1 and
2, a later iteration has no specify or clarify crossing of its own (entry E40); the amendment is shown to the
maintainer at the plan boundary of iteration 2 and approved with that plan.

## Amendment 4 — 2026-12-31: Beta46 Is Iteration 3, and Its First Work Is a Review That Ends

Iteration 2 closed on 2026-12-30. Ending its review took the maintainer a deferral line, the partial sign-off line
and the approval, and two downstream projects were held in review loops on beta44 (proposal 224, "A
Review That Ends", in `proposals/224-a-review-that-ends.md`; iteration 002's retro, What Didn't Go Well).

**The direction.** The maintainer's words of 2026-12-29, as proposal 224 quotes them: "Push forward, after a review
if it is not before a release, do a fix, but do not review them, postpond the review to the next iteration or next
code update (if the review is in mid iteration)", and the same night: "A fix of a blocking issue can be checked in
the next round, but only if it is not before relese." Their two other rules of that day (always suggest deferring
what is rare or not blocking; one free-form message for several decisions) are a second proposal, for the release
after this one.

**The three decisions.** Each was typed in the reviewer session's window and relayed to the crew with its time.

1. About 17:40 local on 2026-12-30: "Agree with splitting". The review changes are split over two releases:
   proposal 224 first, the free-form decision message and the group deferral after it.
2. 17:55:25 local on 2026-12-30: "yes", to the list of work for the release after beta45 and to the one new refusal
   in it (FR-088 below). The list stood at about 14.75 points when they answered. The same evening the crew found
   half a point it had not counted, the way a fix is recorded (FR-084), so the list is 15.25. The plan approval of
   iteration 3 shows that figure.
3. 00:31:33 local on 2026-12-31: "Start beta46 as iteration 003 of feature 207. Commit proposal 224 [...] with its
   index row, then plan the iteration with the list the reviewer relayed on 30 Dec." (The draft's place on the
   reviewer session's side is left out, and a last sentence, about pushing, is not quoted here.)

**The freeze of 2026-12-26 continues.** No new gate, form or typed line is added. FR-088 is the one new refusal, and
the maintainer accepted it in the second decision. If a task turns out to need another, the crew stops and brings it
to the reviewer session before building anything.

**Iteration 3 is before a release.** Beta46 is cut from it. So its own review runs as reviews run today, and fix
forward is proved by suite cases and by three real-host walk cases (FR-098), not by this iteration's own sign-off.

**What changes in this specification.**

- **New**: FR-081 to FR-101, under "Amendment 4" in the requirements below. FR-082 to FR-098 are proposal 224's
  FR-001 to FR-017 in the same order: add 81 to the proposal's number.
- **Iteration 3 is**: FR-081 to FR-101; and from the earlier text FR-060 (the fix for the finding the maintainer
  deferred at iteration 2's sign-off, `finding-c29032ccadd66368`), FR-062 (tests that stopped judging closed
  fixtures when that requirement was built) and FR-032 (moved out of iteration 2; FR-096 now carries it). 15.25
  points of 20. Iteration 002's retro asked for a plan of 16 of the 20, so that what the maintainer adds while the
  iteration runs fits under the cap.
- **The open questions of proposal 224** are answered in iteration 003's plan as the proposal suggests, and are
  the maintainer's to confirm or change at the plan approval: the strength of the engine's check of a recorded fix
  (question 2); a plan that does not say is before a release (3); a finding reported again at a higher severity
  opens (4); the earlier tree compared is the one the finding was reported on (5); the comparison is per path (6);
  and the listing keeps its present field for an older deployed retro scaffold (7).
- **The three real-host walk cases** of FR-098 are built by the CI speed crew, as the reviewer session arranges.
  This feature's crew writes the human's lines and what each case expects.
- **Not in iteration 3**: the two minor findings of iteration 2's first review round; the journal concurrency
  flake; the CI suite that reads this repository's own governance files; the pinned engine's missing switch; the
  refusal text that is stricter than the gate; the two major findings of review round 17 (iteration 002,
  DRIFT-002), which wait for the second proposal; FR-065, FR-067, FR-018, FR-021 and FR-070 for the rest of the
  code; and E136, E132, E137 and E135, still before 0.40.0 stable.
- **A condition on the iteration**, from iteration 002's retro: an item that arrives after the first review round
  goes to the following iteration unless the maintainer says it blocks the release.

This amendment changes the approved specification after its specify and clarify verdicts. As for Amendments 1 to 3,
a later iteration has no specify or clarify crossing of its own (entry E40); the amendment is shown to the
maintainer at the plan boundary of iteration 3 and approved with that plan.

## Amendment 5 — 2026-12-31: Two Fixes for the Cost of a Turn Join Iteration 3

While iteration 3 was being built, the reviewer session read what one typed line costs in a downstream project on
beta45. One typed deferral of a requirement took 4 minutes and 4 seconds from the human's line to the end of the
turn: 39 seconds in the prompt step, which said nothing about the captured line; 105 seconds in which the agent
searched the store for it; 49 seconds in the turn-end hook, which wrote the decision and then stopped the turn with
a line the agent had to repeat word for word; 2 seconds for that reply; and 46 seconds for a second run of the
turn-end hook. The turn-end hook took 46 to 50 seconds on most turns there. In two other downstream projects the
last provider in the hook's line was stopped at the shared limit of 45 seconds.

**The decision.** The maintainer's words, typed in the reviewer session's window at 15:01:51 local on 2026-12-31
and relayed: "I'd like to fix both. I think we are now have no blockers on our projects, so we can have a better beta
release. ANything that improve productivity has a priority". "Both" is the two fixes below.

**What the two fixes are, as the reviewer session ruled after the crew's reading of the code the same day.**

- **A typed line is acknowledged in the prompt step, written at the turn's end, and shown without a forced reply**
  (FR-102). The line is not applied in the prompt step: the check of who sent the message reads the host's own
  record of it, and the host writes that record after the prompt step returns. That check stays where it is.
- **The hook records how long each part took** (FR-103), **and its slow part is fixed** (FR-104). The CI speed
  crew measured a turn end on beta45 the same day. Its first table names three causes: the check of who typed
  each old workshop answer, paid in full on every turn end; the review coverage check, run twice in one hook run;
  and a floor of process starts and script load.

**A defect found while sizing, fixed with FR-102.** The deployed hook command has never carried the host's visible
field, so on a host that has one (Claude) every line meant for the human stopped the turn's end and cost a second
hook run. The test of that field reads the host's description directly and so stayed green.

**What changes in this specification.**

- **New**: FR-102 to FR-104, under "Amendment 5" in the requirements below, all in iteration 3 and all under User
  Story 5.
- **Iteration 3 is now** 24 tasks at 18.0 points of 20: the 15.25 of Amendment 4, FR-103 at 0.5, FR-102 at 1.25,
  and FR-104 at 1.0. One further part, at 1.0 by the crew's reading, would let real Claude sessions write the
  stored proof of a checked typed answer again. It changes a rule about the proof of a typed line, so the
  reviewer session asks the maintainer for it; it is in no task until they answer.
- **The freeze continues.** Neither fix adds a gate, a form, a typed line or a refusal. FR-102 adds one sentence
  to what the prompt step tells the agent, and moves where a written line is shown.

This amendment changes the specification after iteration 3's plan, tasks and before-implement verdicts. It is
recorded here and in iteration 003's drift log with the maintainer's words and their time. No verdict is asked for
it: the total stays under the cap, and no boundary is crossed again.

## Amendment 6 — 2026-12-31: The Rest of the Slow Turn End Joins Iteration 3, and Two Small Tasks Move Out

Amendment 5 left one part open: letting real Claude sessions write the stored proof of a checked typed answer
again. The CI speed crew then measured a turn end on an 80 MB conversation file with ten workshop lenses, on the
published beta45, the same day:

- An ordinary turn end took 70.5 seconds, of which 53.8 were the check of who typed each old workshop answer.
  The hook's whole budget is 45 seconds, so the last provider in the line never ran.
- With the proofs written, the same turn end still took about 39 seconds: each accepted proof was checked by
  reading the whole file and scanning it three times.
- At the real budget, on an idle machine, four turn ends were stopped before one completed. The first proof was
  written about 18 seconds after its provider started.
- A typed deferral cost 21.1 seconds in the prompt step, 17 of them one look-up that read the whole conversation
  file for a message the host had not written yet, repeated at every prompt and turn end until the line landed.

**The decision.** The maintainer's words, typed in the reviewer session's window at 17:41:17 local on 2026-12-31
and relayed: "OK, lets do as you say, postpond these two and fix the rest". They answer the reviewer session's recommendation: all four parts below join iteration 3,
and T019 and T021 move to the next beta. Just before, at 17:39:20, the maintainer had asked what those two tasks
are, and was told.

**The four parts, as the reviewer session ruled them after the crew's reading and one timing.**

- **The stored proof holds again in real sessions** (FR-105). Today a proof is refused when one of the message's
  hook records appears anywhere else in the conversation file. Claude Code now writes lines that repeat hook text,
  so every proof is refused. A line cancels the proof only if a reader in Specrew could ever take a hook's record
  from it; lines that no reader can take one from are ignored. A forged message line or a forged hook record still
  cancels the proof, and so does any line that cannot be parsed. Who typed a line is still read again from the
  line itself on every check. One assumption was open when the maintainer answered: that no other reader in
  Specrew takes hook records from other kinds of lines. Checking it is the first step; if it fails, the change
  stops and the reviewer session goes back to the maintainer.
- **An accepted proof is checked with one pass over the file per process** (FR-106), not three passes per answer.
- **The first proof comes sooner** (FR-107): three pieces of bookkeeping around the parse of the conversation file
  go. The crew timed the parse on an 80 MB file: the JSON parse itself was about a tenth of the time before the
  first answer.
- **The prompt step does not read the whole conversation file for a line just typed** (FR-108).

**What moves out.** T019 (FR-099, the session start staying quiet about a bare verdict word) and T021 (the six
cases that pass without judging anything) move to the next beta by the same decision. They are deferred, not
dropped. FR-062 stays delivered: T001 delivered it, and T021 was further tests for it.

**What changes in this specification.**

- **New**: FR-105 to FR-108, under "Amendment 6" in the requirements below, all in iteration 3 and under User
  Story 5.
- **Iteration 3 is now** 19.5 points of 20: the 18.0 of Amendment 5, plus 2.5 for the four parts, less 1.0 for the
  two tasks that move.
- **Accepted when**, on the CI speed crew's measuring kit at the real budget of 45 seconds, idle and under its
  load of six loops: the first run writes at least one proof; the proofs are complete within three turn ends; and
  a completed turn end takes under 30 seconds on the idle machine. The first proof's time and the completed run's
  time are put on record. The budget itself is not changed; if the loaded case stays close to it, the reviewer
  session brings the numbers to the maintainer.
- **The freeze continues.** No gate, form, typed line or refusal is added.

This amendment changes the specification after iteration 3's plan, tasks and before-implement verdicts. It is
recorded here and in iteration 003's drift log with the maintainer's words and their time. No verdict is asked for
it: the total stays under the cap, and no boundary is crossed again.

## Amendment 7 — 2026-12-31: Four Small Fixes Join Iteration 3, and Its Cap Is 21.5

Three typed deferrals of 2026-12-31 did not land in the crew's own project (iteration 003 DRIFT-018), and the CI
speed crew then measured what a line whose hook output is lost costs, on the commit that carries FR-108, with a
simulated host, the real budget of 45 seconds and one run for each case:

- On an 80 MB conversation file the line lands at its own turn end; the handover provider takes 17.4 seconds
  there on an idle machine and 25.2 under the crew's load of six loops.
- On a 400 MB file, idle, the line's own message step takes 5.8 seconds. After it the handover provider is
  stopped at the budget at every turn end and at each of the next three message steps. A stopped provider gives
  no output at all, so those steps' markers are lost as well, the two providers after it never start, and no
  line reaches the human in any of twelve hook runs. The capture stays in its folder and nothing lands.

**The decision.** The reviewer session put four fixes to the maintainer as one decision: add them to beta46 and
raise the cap of iteration 3 from 20 to 21.5 points, and it named the line to type for it ("yes, cap 21.5"). The
maintainer's words, typed in the reviewer session's window and relayed with their times: at 23:43:37 UTC on
2026-12-31, "What should I agree for 207?", and at 23:44:01 UTC, "Yes". The reviewer session reads the answer as
yes to all four fixes and to the cap of 21.5, and relayed it as a scope decision. It gives no push word and no
approval line.

**The four fixes.**

- **The landing's look-up has its own time slice** (FR-109). When it cannot finish inside it, the capture stays
  pending, the human is told once, and the rest of the hook is never held by it.
- **A capture that can never be checked is set aside by Specrew itself** (FR-110), with one plain line to the
  human that nothing was deferred and to type the line again. Never a hand in the store, and never a hook that
  stalls for good.
- **The marker comes first** (FR-111). The provider prints the message's marker as soon as the event id is made,
  before the long work. When the dispatcher stops a provider, it passes on, from what had arrived, only a line
  that is exactly that marker, and drops the rest.
- **The session start says when a project's deployed hook limit is under the engine's budget** (FR-112). A
  warning, never a stop.

**The bounds the reviewer session set.** No new typed form, no gate and no limit change: the budget of 45
seconds and the hosts' limits are not touched. The size of the time slice in the first fix, and the number of
tries or the time after which the second fix sets a capture aside, go to the reviewer session with their reasons
before they are built; so do the sentences the human reads in both.

**What changes in this specification.**

- **New**: FR-109 to FR-112, under "Amendment 7" in the requirements below, all in iteration 3 and under User
  Story 5.
- **Iteration 3 is now** 21.5 points of 21.5: the 19.5 of Amendment 6, plus 0.75, 0.5, 0.5 and 0.25 for the four
  fixes. The reviewer session sized the second fix at 0.25 to 0.5; the plan carries the upper figure.
- **Accepted when** the CI speed crew's case of a typed deferral whose hook output is lost, on its 80 MB and
  400 MB files, shows that the hook is no longer held, that the human gets one line, and that a later marker is
  kept when a provider is stopped after printing it. Its measurement above is the picture before.
- **The freeze continues** in the sense of Amendment 6: no gate, form, typed line or refusal is added. The two
  new lines to the human say what happened and what to do; they refuse nothing that was accepted before.

This amendment changes the specification after iteration 3's plan, tasks and before-implement verdicts. It is
recorded here and in iteration 003's drift log with the maintainer's words and their times. The cap changes by
the maintainer's decision; no boundary is crossed again.

## Amendment 8 — 2027-01-01: A Finished Workshop Is Not Checked Again in an Iteration, and the Cap Is 22

At every turn end Specrew verifies who typed each stored answer of the feature's design workshop, also when the
workshop was finished long ago. In an iteration that result is thrown away (iteration 003 DRIFT-022). On a long
conversation whose stored proofs have to be made again, the check holds the turn end for many seconds.

**The decision.** The reviewer session put one question to the maintainer: should beta46 stop checking a finished
workshop's answers again at every turn end, at 0.5 points and with the cap of iteration 3 raised from 21.5 to 22?
The maintainer asked "What do we loose?" and was told the costs, among them that the trace is by reading and that
the tests must prove it, and that a finished workshop is still checked until the first iteration starts. The
maintainer then typed, in the reviewer session's window on 2027-01-01 at about 10:30 UTC (the time is
approximate), "yes, cap 22". It was relayed as a scope decision. It gives no push word and no approval line.

**What changes in this specification.**

- **New**: FR-113, under "Amendment 8" in the requirements below, in iteration 3 and under User Story 5.
- **Iteration 3 is now** 22 points of 22: the 21.5 of Amendment 7, plus 0.5.
- **Two conditions of the decision**, each with its case: where the file alone says that a workshop cannot be
  active, the strict reader never says that it is; and the specify gate still refuses an answer nobody typed in a
  workshop file that claims to be complete.
- **The reviewer session's limit**: before the first boundary nothing changes. There the strict reader's result
  has a consumer, the repair message at the turn end.
- **Accepted when** the CI speed crew's cold cases at 100 MB and 400 MB, in the implementing position, show the
  turn end without the check, and an open workshop is still verified.

This amendment changes the specification after iteration 3's plan, tasks and before-implement verdicts. It is
recorded here and in iteration 003's drift log. The cap changes by the maintainer's decision; no boundary is
crossed again.

## Amendment 9 — 2027-01-01: A Workshop Answer With Blanks at Its Ends Is Used, and the Cap Is 22.5

A typed workshop answer that begins or ends with a blank or a line break was recorded, and then refused when it was
used (iteration 003 DRIFT-029). The human was told that the answer was recorded, and the workshop did not go on. It
was seen on a downstream project, where the replies typed in the Codex desktop app ended with a line feed.

**The decision.** The reviewer session put both parts to the maintainer, with the crew's sizes: new answers 0.25,
and answers already stored 0.25. The maintainer typed, in the reviewer session's window on 2027-01-01 shortly after
14:49 UTC, "yes, add the receipt fix to beta46, cap up to 22.5". It was relayed as a scope decision. It gives no push
word and no approval line.

**What changes in this specification.**

- **New**: FR-114, under "Amendment 9" in the requirements below, in iteration 3 and under User Story 5.
- **Iteration 3 is now** 22.5 points of 22.5: the 22 of Amendment 8, plus 0.5.
- **The limits of the decision**: only blanks and line breaks at the two ends are left out, and any change inside
  the text is refused as before. The sender check, and where it runs, stay as they are. What an older receipt is
  compared with comes from the cited message's own transcript record, never from the receipt or a project file.

This amendment changes the specification after iteration 3's plan, tasks and before-implement verdicts. It is
recorded here and in iteration 003's drift log. The cap changes by the maintainer's decision; no boundary is
crossed again.

## Amendment 10 — 2027-01-02: One Boundary Sync Works in One Iteration, and the Cap Is 23

After iteration 001 of a feature was closed, the plan sync of iteration 002 was refused (iteration 003 DRIFT-033). The
sync-plan command gives no iteration number. One step of the sync then judged the files of the closed iteration, which
the session still named, and told the agent to correct them. Every other step of it worked in the newest iteration.

**The decision.** The reviewer session put the fault to the maintainer with the crew's size of 0.5. The maintainer
typed, in the reviewer session's window on 2027-01-02 local time, after 22:00 UTC on 2027-01-01, "yes, fix the
second-iteration bug in beta46, cap up to 23". It was relayed as a scope decision. It gives no push word and no
approval line.

**What changes in this specification.**

- **New**: FR-115, under "Amendment 10" in the requirements below, in iteration 3 and under User Story 5.
- **Iteration 3 is now** 23 points of 23: the 22.5 of Amendment 9, plus 0.5.
- **The limits of the decision**: no command text changes, no sync that was refused before is let through except the one
  that was judged on the wrong iteration, and there is no new refusal. Two refusals get other words.

This amendment changes the specification after iteration 3's plan, tasks and before-implement verdicts. It is
recorded here and in iteration 003's drift log. The cap changes by the maintainer's decision; no boundary is
crossed again.

## Amendment 11 — 2027-01-02: An Approval Is Not Lost to an Earlier Conversation, and the Cap Is 23.5

On a project with a long earlier conversation, a typed "approved for before-implement" was not recorded (iteration 003
DRIFT-035). Before the approval was stored, the hook looked up who had typed the earlier approvals, several times, and
its time ran out.

**The decision.** The reviewer session put the fault to the maintainer with the crew's size of 0.5. The maintainer
typed, in the reviewer session's window on 2027-01-02 at about 15:30 UTC, "yes, fix the long-conversation approval in
beta46, cap up to 23.5". It was relayed as a scope decision. It gives no push word and no approval line.

**What changes in this specification.**

- **New**: FR-116, under "Amendment 11" in the requirements below, in iteration 3 and under User Story 5.
- **Iteration 3 is now** 23.5 points of 23.5: the 23 of Amendment 10, plus 0.5.
- **The limits of the decision**: the new approval's own sender check stays as it is, and so does the correction of a
  step record that is out of date (E220), which still reads the earlier approvals.

This amendment changes the specification after iteration 3's plan, tasks and before-implement verdicts. It is
recorded here and in iteration 003's drift log. The cap changes by the maintainer's decision; no boundary is
crossed again.

## Clarifications

### Session 2026-12-03

Asked after the specify verdict. All three were answered inside the crew and the reviewer session, under the
maintainer's delegation of 2026-12-02 (20:14 local, relayed); the maintainer was asked none of them, and none spends
their review quota or changes the scope they approved.

- Q: FR-006 gave the lint batch limit as "below 32,767 characters"; is that the figure for every launch? → A: No.
  32,767 is the limit of a direct process launch on Windows; through the command shell it is 8,191. The batch limit
  sits under the smallest limit of the launch path actually used. Answered by the crew from the hand-back note's
  corrected entry on the lint launch; agreed by the reviewer session. FR-006 reworded.
- Q: Which files does the lint step leave alone under FR-008? → A: The host tool folders Specrew deploys into, the
  `.specify`, `.specrew` and `.squad` folders, and any folder carrying the managed marker. A user's own file inside
  one of those folders is not linted either, and the documentation says so. The set is defined in one place, and the
  step's output says once how many files it left alone and why. Answered by the reviewer session. FR-008 reworded.
- Q: Where does the acceptance replay of FR-048 run, and with which reviewer? → A: On Windows with Claude Code, with
  the deterministic fake reviewer for its review round, plus the three-platform runs CI already gives. No real review
  round: the replay proves the gates and the records, not a reviewer's judgement, and it must be repeatable. The
  reviewer fixture produces one finding, which is then deferred, and the replay includes a rework after the review
  record. Answered by the reviewer session. FR-048 reworded; one assumption added.

Left to the plan, not asked here: the margin on the measured hook bound (FR-002), the number at which a listed
refusal is cut (FR-023), the task-status command's name and its one-line form (FR-010, FR-012), and where the release
notes live (FR-004). Left to the design analysis of the iteration that holds them: which run the independent-review
block names (FR-019), how a carried task is picked up (FR-018, FR-020), and the exact shape of the validator exception
for a rework after a review record (FR-016).

## Governing Direction

Five qualities drive every fix, in this order (requirements-nfr). When two conflict the higher one wins: a smoother
message never weakens a truthful record.

1. Records stay true about who decided what.
2. Every refusal can be acted on: it says what it found, names the files and gives one next step.
3. Projects on the released version keep working through an update, with no hand migration.
4. Platform limits are respected.
5. Reading state never writes it.

## Scope

- **A. A project on the release works again.** The hook commands Windows refuses, the lint step that cannot start
  or refuses on files the project may not edit, and a preview run that edits files (E01, E05, E06, E20, E36, E44).
- **B. Task and iteration state.** A way to record task progress after the first iteration, and a session start that
  leaves the iteration as it was (E07, E13).
- **C. An iteration can be signed off, reviewed in retrospect and closed without a hand edit.** A review record
  written before rework, a carried task, the independent-review block, a deferred gap, the iteration seal (E08 to
  E11, E16), proven by an end-to-end replay (E34).
- **D. Refusals that can be acted on.** Paths named, issues shown together, a failed check that says which command
  failed (E03, E12, E14, E22, E23).
- **E. What the human types reaches the right record.** The partial sign-off line, the reset line, a defer, the
  sign-off listing, a stop answer that cannot be written, and a reviewer authorization a review launch rewrites (E15,
  E17, E18, E19, E33, E42).
- **F. The human is told only about what they typed, and what they are shown is true.** Notices, the capture line,
  the Stop block, the packet's iteration, the start prompt, the closeout dashboard, the identity file, merged
  features' claims (E21, E24 to E31).
- **G. Specrew's own checks.** The sealed-iteration test, the inherited verification plan, and two defects of the
  workshop skill met while running this workshop, and an exemption feature 205 left for after 203's merge (E02, E04,
  E37, E38, E39); the design-decision phrase and a scaffold that fails the project's lint (E45, E46).
- **H. Specrew leads the human at every stage.** Amendment 1. One line at each stop and start says where the human is
  and exactly what to type next; a later iteration says how a spec change is approved; the workshop works in a later
  iteration and on an older feature (E40, E41, E43).

**Deferred, with the reason**: the Codex claim step with the early-phrase entry (row 18 of the list put to the
maintainer). It fails safe, affects mixed-host projects only, and must land with the early-phrase entry in the
approval-capture code. The maintainer asked for an explanation and has not decided otherwise.

**Out of scope**, by the maintainer's words of 2026-12-02: machine names and local paths in tracked files ("I do not
care so much, we can postponde"); the journal fault-injection concurrency sighting ("we can leave with it"); an
interim beta ("beta: wait for the fix"). Also out: a full backward returned-to-execution route; a withdrawal or an
expiry for a reset approval; a change to the claim's identity text; the follow-up feature's and bug bash 2's items.

## Decisions Taken Under Delegation

The maintainer asked the reviewer session to run the workshop and to ask them only when in doubt (typed in the
reviewer session at 20:14 local on 2026-12-02, relayed), and delegated the nine lenses in the crew's session at
21:21:42. These decisions were therefore not made by the maintainer and are theirs to change at this boundary. The one
the reviewer session is least sure of comes first.

1. **The task-status command is an extension command**, not a new top-level `specrew` command (crew; accepted by the
   reviewer session with the condition in FR-012). A top-level command is the friendlier form.
2. **The hook command bound is measured**, not taken from the existing test's 4,095 characters (reviewer session,
   about 21:45).
3. **The review-record deadlock is fixed with corrected advice and a validator exception**, with no backward route
   (reviewer session, 20:14).
4. **The stale partial sign-off request is fixed in two parts**: bound to the active campaign, cleared when spent;
   a superseded authorization is not kept as a copy (reviewer session, 20:14).
5. **Refusals are collected in the light form**: state-truth issues join the preflight's list (reviewer session,
   21:06).
6. **The reset reason is read from the typed line's own tail** (crew default, accepted).
7. **The read of task progress becomes read-only** (crew default, accepted).
8. **A failed preflight's diagnosis goes to the console only**; saved run records and the result contract are
   unchanged (crew default, accepted).
9. **Stored records are read tolerantly; nothing is migrated** (crew default, accepted).
10. **The four display-only entries (E25, E29, E30, E31) and the leftover exemption (E39) are in scope**, placed
    last and the first to cut; E36, E37 and E38 are in (reviewer session, 21:06, about 21:50 and about 22:00).

Decided by the maintainer and only recorded here: the reviewer host is codex ("confirm, codex", 21:08:58); a defer at
a budget stop takes the light form ("defer and sign-off: light", typed at 20:55:47 in the 203 crew's session by
mistake, recorded by that crew and relayed).

## Problem Context

- **Regulation and compliance**: none applies (the maintainer's words). No compliance obligation becomes a
  requirement.
- **Data residency**: not stated.
- **Systems and data carried over**: projects deployed by 0.40.0-beta41 and by 0.40.0 keep working through
  `specrew update`, with their existing hook settings, workshop state and sign-off stores.
- **Where it runs**: Windows, Linux and macOS on PowerShell 7; the hosts Claude Code, Codex, Copilot, Cursor and
  Antigravity.
- **Who operates it, and when**: not stated.
- **Budget**: not stated.
- **Users of the interface**: people running a project on the released version, the agent that must act on a refusal,
  the maintainer as release owner, and crews working on Specrew itself; all in a terminal.
- **Threat actors**: not a hostile person. The risk is text the human did not type being taken for their line, and a
  typed line being bound to a request it was not typed for.
- **Operating needs**: no service level or alerting stated. Expected failures are a launch that fails, a store that
  cannot be read and an answer that cannot be written; each is reported, never silent. Never logged: secrets, the
  text of a typed reply, and the output of a verification command without an authorised disclosure. An operator must
  be able to tell which check failed, whether it exited or timed out, and which files a refusal is about.
- **Data inventory**: the records named under Key Entities. No sensitive data stated; volume and growth not stated.
- **Outside systems and their limits**: the host that runs the hook commands (Claude Code refuses a command it judges
  too long for Windows; it refuses 8,052 characters and accepts 1,620, and its limit is not otherwise known); the
  operating system's process launch (32,767 characters on Windows); the lint tool started through Node; git and the
  remote. Their quotas and service levels are not stated.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - My project on the released version works after I update (Priority: P1)

A developer on Windows with Claude Code updates Specrew and their session takes input again. A boundary sync runs
whatever the number of changed Markdown files, and does not stop on files Specrew itself deployed.

**Why this priority**: a project deployed by the release takes no input at all on Windows under the current Claude
Code, and from a certain size no boundary sync runs. Nothing else in the lifecycle can be reached past either.

**Independent Test**: take a project in the released form (long hook commands, more than 32,767 characters of changed
Markdown paths, a deployed file that breaks lint), run the update and a boundary sync from this feature's build, and
observe that the hooks run and the sync completes.

**Acceptance Scenarios**:

1. **Given** a settings file whose Specrew hook commands are in the released long form, **When** the update runs,
   **Then** every Specrew hook command is the short form, the project launcher exists and runs, and the user's own
   hooks in the same file are unchanged.
2. **Given** the measured bound for hook commands, **When** the hook health check runs on a project with a command
   over it, **Then** it names that command and gives the update as the fix.
3. **Given** a branch whose changed Markdown paths exceed 32,767 characters as one command line, **When** a boundary
   sync runs, **Then** the lint step runs to its end in batches and reports the same findings as one run would.
4. **Given** the lint tool cannot be started, **When** a boundary sync runs, **Then** the human is told that lint
   could not start, why, and the one step to take; the message is not a lint finding and not an unrelated error.
5. **Given** a deployed file that breaks a lint rule, **When** a boundary sync runs, **Then** the file is neither
   linted nor changed, and the sync does not refuse on it.
6. **Given** the lint step repaired three of the project's own files that were clean in git, **When** the same sync
   reaches the working-tree check, **Then** it does not refuse on those three files, and it names them.

---

### User Story 2 - I can record task progress, and starting a session changes nothing (Priority: P1)

An agent in the second or a later iteration records a task as started, done, needing rework or deferred with one
command that the refusal itself names. Opening a session on an active iteration leaves every tracked file as it was.

**Why this priority**: after the first iteration nothing an agent may run records task progress, so a sign-off is
refused with no way forward; and a session start alone rewrites a finished iteration to "not started" and leaves the
tree dirty, which blocks review rounds.

**Independent Test**: in a fixture project's second iteration, run the line the refusal gives for each status, then
start a session; compare the records and `git status` before and after.

**Acceptance Scenarios**:

1. **Given** an iteration after the first with a planned task, **When** the task-status command sets it to done,
   **Then** the task ledger and the plan's Status column both say done, in one step.
2. **Given** a task already done, **When** the same command sets it to done again, **Then** nothing changes, the
   earlier completion time is kept, and the output says so.
3. **Given** the state-truth refusal, **When** the human reads it, **Then** it contains the full command as one line
   that runs as written from the project root on Windows, Linux and macOS.
4. **Given** an active iteration with a clean tree, **When** a session starts, **Then** no tracked file is changed.
5. **Given** a finished iteration whose plan task ids differ from the feature's task list ids, **When** a session
   starts, **Then** the iteration still reads as finished.
6. **Given** a plan sync in a later iteration, **Then** the phase label it writes is one its own state check accepts.
7. **Given** a planning file saved under a name the state check reserves for evidence, **When** the sync refuses,
   **Then** the refusal says that the name alone is the cause and that the name is reserved.

---

### User Story 3 - I can sign off, look back on and close an iteration without editing a governed record by hand (Priority: P1)

A team finishes an iteration in which a review found things to rework, one task was carried to the next iteration and
one gap was deferred. Each step passes with the governed commands alone.

**Why this priority**: each of these three ordinary situations ends today in a refusal whose only way out is a hand
edit of a governed record or a reading of the engine's source.

**Independent Test**: the end-to-end replay (FR-048): a sign-off, a retro and a closeout on a project built from this
feature's build, with a rework after the review record, a carried task and a deferred finding.

**Acceptance Scenarios**:

1. **Given** a review record written before rework and tasks reopened for that rework, **When** the review round that
   covers the rework starts, **Then** its governance check passes and the round runs.
2. **Given** the plan's status one step ahead with no crossing open, **When** the check refuses, **Then** its advice
   names the file the line is in and the step that fixes it.
3. **Given** a review whose task row is deferred with a decision id, **When** the retro is scaffolded, **Then** it is
   accepted, as the validator already accepts it.
4. **Given** an accepted review record, **When** the independent-review block is derived, **Then** it names a run of
   that record's own feature and iteration, or says that none exists.
5. **Given** the plan and the review row were edited only to record a carried task, **Then** the cited review run is
   not made stale by those edits.
6. **Given** a deferred gap line written with forward slashes, **Then** it is accepted; and **given** a defer entry in
   the wrong shape, **Then** the refusal shows the heading and the fields it needs.
7. **Given** the iteration closeout is approved, **Then** the seal it writes does not count as changed source.

---

### User Story 4 - A refusal tells me what it found and what to do next (Priority: P1)

A human or an agent who meets a refusal can act on it from its own text.

**Why this priority**: the maintainer measured stop after stop that was not about the code; an agent that is given a
count or a bare code stops and asks the human, who then reads the engine's source.

**Independent Test**: provoke each changed refusal through its real entry point and read only its text.

**Acceptance Scenarios**:

1. **Given** uncommitted paths at a boundary, **When** the sync refuses, **Then** it lists the paths with their kind,
   cut after a stated number with "and N more".
2. **Given** a dirty tree and a state-truth issue at the same boundary, **When** the sync or its preflight-only mode
   runs, **Then** both are reported in one refusal.
3. **Given** a review preflight in which one command fails, **Then** the console shows that command's id, its exit
   code, its duration and whether it timed out; and the sentence "fix what this message names" appears only when the
   message names something.
4. **Given** a lane command whose suite fails, **Then** the lane result keeps the last lines of that suite's output.
5. **Given** the plan-status check refuses, **Then** its text says what it found and who changes that status.

---

### User Story 5 - What I type reaches the right record, and I am told when it could not be written (Priority: P1)

The maintainer's typed lines at a review stop or a sign-off are bound to the request they were typed for, and a line
that could not be stored is reported in that turn.

**Why this priority**: a partial sign-off line overwrote another iteration's authorization with no notice; a typed
stop answer can be lost with nothing said. Truthful records are the first design driver.

**Independent Test**: fixtures that type each line with a stale request present, with no request, and with a writer
that fails.

**Acceptance Scenarios**:

1. **Given** a sign-off request left by another iteration's campaign, **When** the partial sign-off line is typed,
   **Then** nothing is bound to that request and the human is told that nothing is outstanding for the active
   campaign.
2. **Given** a sign-off that used its request, **Then** the request no longer exists.
3. **Given** the reset line typed with a reason after a dash, **Then** that reason is used, and the turn says what is
   still owed before the reset takes effect.
4. **Given** a major finding deferred at a budget stop, **Then** the defer line and the sign-off refusal both say that
   the partial sign-off line is still needed, and "run a fresh review" is shown only when a round can be reached.
5. **Given** a sign-off after a defer or a drop, **Then** the sign-off listing names each deferred and dropped
   finding with where it went.
6. **Given** a typed stop answer whose writer fails or returns nothing, **Then** the human is told in that turn, and
   a later turn does not treat the answer as recorded.

---

### User Story 6 - I am told only about what I typed (Priority: P2)

Messages from another session or from the host itself never produce a notice to the human about "their reply", and
what the hooks tell the agent does not contradict the human's own instruction.

**Why this priority**: seen again while running this feature's workshop: the reviewer session's messages produced
"your last reply was not used" notices addressed to the maintainer, who had typed nothing.

**Independent Test**: fixtures that deliver a peer message and a host-injected turn while a verdict and while a
workshop question are open.

**Acceptance Scenarios**:

1. **Given** an open crossing or an open workshop question, **When** a peer session's message or a host-injected
   turn arrives, **Then** nothing is recorded and no notice about a reply is produced.
2. **Given** a "not recorded" notice saved for a later turn, **When** its crossing is approved first, **Then** the
   notice is dropped.
3. **Given** a peer message is refused where a line was expected, **Then** the refusal names the peer session, also
   for a message delivered while the agent was working.
4. **Given** an approval typed with instructions on its line, **Then** the capture line tells the agent to follow
   them and does not order the next stage.
5. **Given** a Stop block with two things to say, **Then** they can both be followed in the order given.
6. **Given** a project updated from the released version, **Then** its host setting classes a peer session's message
   as not typed by the human.

---

### User Story 7 - What I am shown is true (Priority: P2)

The packet, the start prompt, the closeout dashboard, the identity file and the claims file say what is the case.

**Why this priority**: each is a small falsehood that sends a reader the wrong way; none stops the work.

**Independent Test**: a fixture walk through a second iteration, a feature closeout and a merged feature.

**Acceptance Scenarios**:

1. **Given** the second iteration is active, **Then** the start prompt's browse line and the pending-verdict record
   name the second iteration.
2. **Given** a session started by the host's hook in a project with feature folders and a roster, **Then** the start
   prompt does not say that there are none.
3. **Given** the feature-closeout verdict is recorded, **Then** the feature closeout dashboard no longer says it is
   awaiting a verdict.
4. **Given** a boundary sync, **Then** the identity file's focus line agrees with its session-state lines.
5. **Given** a feature whose branch is merged to the remote main, by a merge commit or a squash, **Then** its claim
   is released, and a start by someone else is not declined on it.

---

### User Story 8 - Specrew's own checks do not break on a closeout (Priority: P1)

A crew working on Specrew can close an iteration without turning a test red, runs a review preflight that fits the
feature it is working on, and can follow the workshop skill as written.

**Why this priority**: the sealed-iteration test is red on every head after a closeout and would stop every review
round's preflight; the maintainer ruled its rewrite the first task. The two skill defects stop a crew that follows the
skill literally.

**Independent Test**: seal a fixture iteration and run the suite; run the skill's checkpoint example as written.

**Acceptance Scenarios**:

1. **Given** the newest iteration of a feature is sealed, **When** the sealed-iteration test runs, **Then** it passes
   or fails on what it tests, never on the seal.
2. **Given** the verification plan, **Then** its governance command validates the iteration that is active, and every
   test file of this feature is named in a lane.
3. **Given** the workshop skill's checkpoint example, **When** it is run as written from PowerShell, **Then** the lens
   closes.
4. **Given** the workshop skill's steps after the last lens, **Then** following them in order does not meet a refusal
   that only a later step can clear.

### Edge Cases

- The settings file holds the user's own hooks beside Specrew's in one group: the update keeps the user's.
- A single Markdown path is longer than the batch limit: the lint step reports that path and does not loop.
- A later version of the host lowers its command limit under the recorded bound: the health check names it; it does
  not pass silently.
- The task-status command is given an id that is not in the plan, or a status word that is not the plan's: it
  refuses, names the valid ids or words, and writes nothing.
- A leftover sign-off request in the old shape from the released version: it is read without an error and never
  bound to a newly typed line.
- A project with no remote: merge detection falls back to what the local repository shows and says so.
- The hook disable switch is set: nothing is recorded while it is set; the release notes say so.

## Requirements *(mandatory)*

### Functional Requirements

**A. A project on the release works again**

- **FR-001** (E01): After the update, every Specrew hook command in a project deployed by the released version MUST
  be in the short form with a working project launcher, and hooks that are not Specrew's MUST be unchanged.
- **FR-002** (E01): The hook command length bound MUST be established by measurement against the current Claude Code
  on Windows, with a stated margin. Until it is measured the bound is the largest length proven to run. The length
  test and the hook health check MUST use that one recorded bound.
- **FR-003** (E01, E32): The hook health check MUST name every hook command over the bound and give the update as the fix,
  and MUST name, not pass, a host version known to refuse a length under the bound.
- **FR-004** (E01): The release notes MUST say that every Windows project hosted on Claude Code has to update; that
  returning to the previous release is not a recovery for such a project, because that release is the one whose
  commands are refused; and what to do instead: stay on the beta and report, and, if the hooks themselves stop the
  session, set the hook disable switch, with the statement that nothing is recorded while it is set.
- **FR-005** (E36): After the update a project's host setting MUST carry the current rules for where a turn came
  from, including the peer-session rule; the health check MUST name a setting that lacks it.
- **FR-006** (E05): The lint step MUST pass changed Markdown files in batches, as paths relative to the project root,
  with the same result as a single run. Each batch's command line MUST stay under the smallest limit of the launch
  path actually used: 32,767 characters for a direct process launch on Windows, 8,191 when the launch goes through the
  command shell.
- **FR-007** (E05): A lint launch that cannot start MUST be reported as such, with its reason and one recovery step.
- **FR-008** (E06): The lint step MUST neither lint nor change files in the host tool folders Specrew deploys into,
  in the `.specify`, `.specrew` and `.squad` folders, or in any folder carrying the managed marker. A user's own file
  inside one of those folders is not linted either, and the user documentation MUST say so. The set MUST be defined in
  one place, and the step's output MUST say once how many files it left alone and why.
- **FR-009** (E20): Files the lint step repaired in the same run, and that were clean before it, MUST NOT make the
  working-tree check of that run refuse; the output MUST name them.

**B. Task and iteration state**

- **FR-010** (E07): A task-status command, deployed with the lifecycle commands, MUST set the status of a plan task
  in any iteration, writing the task ledger and the plan's Status column together, in the plan's status words.
- **FR-011** (E07): Repeating the same status MUST change nothing, keep the earlier completion time, and say so. An
  unknown id or status word MUST be refused with the valid ones named, and nothing written.
- **FR-012** (E07): The state-truth refusal and the before-implement packet MUST give the full command as one line
  that runs as written from the project root on Windows, Linux and macOS; a test MUST run that line.
- **FR-013** (E13): Reading task progress MUST write no file. Only a change to a task entry writes the ledger and the
  iteration's state record.
- **FR-014** (E13): A session start MUST NOT change a finished iteration's state, whatever the task ids, and MUST NOT
  invent a phase.
- **FR-015** (E13): A plan sync MUST write a phase label that its own state check accepts; a refusal caused by a file
  under a reserved evidence name MUST say that the name is the cause.

**C. Sign-off, retro and closeout without a hand edit**

- **FR-016** (E08): A rework after a review record, before the sign-off verdict, MUST pass the governance check that
  the review preflight runs, so that the round covering the rework can start.
- **FR-017** (E08): The advice of the plan-status mirror check MUST name the file the line is in and the step that
  fixes it.
- **FR-018** (E09): The retro scaffold MUST accept a task row deferred with a decision id, as the validator does, and
  the review scaffold's notes MUST state the same accepted values.
- **FR-019** (E10): The derived independent-review block MUST name only a run of the record's own feature and
  iteration; when none exists it MUST say so and name no other run.
- **FR-020** (E10): Edits that only record a carried task MUST NOT make the cited review run stale.
- **FR-021** (E11): A deferred gap line MUST be accepted with either slash; the refusal for a defer entry in the
  wrong shape MUST show the heading and the fields required, and the review scaffold MUST document them.
- **FR-022** (E16): The iteration seal MUST be treated as an execution record, not as changed source.

**D. Refusals that can be acted on**

- **FR-023** (E12): The working-tree refusal MUST list the paths with their kind, cut after a stated number with the
  count of the rest.
- **FR-024** (E22): State-truth issues MUST be reported in the same refusal as the preflight's issues, in the sync
  and in its preflight-only mode.
- **FR-025** (E23): The plan-status refusal MUST say what it found and who changes that status.
- **FR-026** (E14): A failed review preflight MUST show on the console, for each failed command, its id, exit code,
  duration and whether it timed out. Saved run records and the result contract MUST stay unchanged, and "fix what
  this message names" MUST appear only when the message names something.
- **FR-027** (E03): A failed lane or plan command MUST keep the last lines of the failed suite's output in its
  result, and each plan command's label MUST describe the suites it runs.

**E. Typed lines and their records**

- **FR-028** (E15): A partial sign-off line MUST bind only to a request of the active campaign. With no such request
  the human MUST be told that nothing is outstanding, and no other request may be bound or overwritten.
- **FR-029** (E15): A sign-off request MUST be removed when its sign-off uses it.
- **FR-030** (E17): The turn that captures a reset line MUST say what is still owed; a reason typed after the phrase
  on the same line MUST be used as the reason; the menu MUST offer the line with its reason.
- **FR-031** (E18): **Retired by Amendment 3** (FR-064 removes the need it described). As approved it read: the
  defer line, the stop text and the sign-off refusal say that a deferred gating finding leaves the sign-off needing
  the partial sign-off line; "run a fresh review" is shown only when a round can be reached.
- **FR-032** (E33): The sign-off listing MUST name every deferred and dropped finding with its destination, and the
  retro MUST read them.
- **FR-033** (E19): A typed stop answer that cannot be stored MUST be reported to the human in that turn on every
  path that reaches the writer, and MUST NOT be treated as recorded afterwards.

**F. Notices and displays**

- **FR-034** (E24): A turn the human did not type MUST produce neither a record nor a notice about a reply, for
  boundary verdicts and for workshop questions.
- **FR-035** (E24): A saved "not recorded" notice MUST be dropped once its crossing is approved.
- **FR-036** (E25): A refusal of a peer session's message MUST name that session, also when the message was delivered
  mid-turn.
- **FR-037** (E26): When a captured approval carries instructions, the capture line MUST tell the agent to follow
  them and MUST NOT order the next stage.
- **FR-038** (E28): A Stop block MUST NOT carry two instructions that cannot both be followed.
- **FR-039** (E27): The start prompt's browse line and the pending-verdict record MUST name the active iteration.
- **FR-040** (E29): A hook-started session's start prompt MUST state the feature folders and the roster that are on
  disk, or leave those lines out; it MUST NOT say there are none when there are.
- **FR-041** (E30): The feature closeout dashboard MUST be redrawn when its verdict is recorded.
- **FR-042** (E31): Each boundary sync MUST leave the identity file's focus line and body in agreement with its
  session-state lines.
- **FR-043** (E21): A merged feature's claim MUST be released: merge detection reads the remote main and branch
  ancestry, so a squash merge is seen, and a start MUST prune a merged feature's claim before it declines on it.

**G. Specrew's own checks**

- **FR-044** (E02): The sealed-iteration test MUST build its own fixture iteration, MUST be named in a lane, and its
  census exclusion MUST be removed.
- **FR-045** (E04): The verification plan's governance command MUST validate the active iteration found from the
  project's state; one lane MUST name this feature's test files; the preflight MUST be measured in the review layout
  before the first round and its timeout sized from that measurement.
- **FR-046** (E37): The workshop skill's checkpoint example, and the design-decision recorder's help example, MUST run
  as written from PowerShell; a test MUST run each.
- **FR-047** (E38): The workshop skill's steps after the last lens MUST be in an order the specify gate allows.
- **FR-049** (E39, optional): The sign-off gate's comment that names lenses MUST follow the catalog's order, and its
  temporary exemption MUST be removed from the lens-order test.
- **FR-048** (E34; reworded by Amendment 3): The release MUST be accepted by an automated walk of the lifecycle on a
  project built from the release candidate as packed, using no hand edit of a governed record, no internal script
  run by hand, and no refusal cleared by reading engine source. The walk has two layers.
  - Layer 1 drives the product's own hook program in each host's real order, with records in that host's shape. It
    runs in CI on every push, with one variant in a time zone east of UTC. For every refusal iteration 2 fixes, it
    starts from the refused state, does what the refusal says, and MUST reach the next step.
  - Layer 2 drives a real host session from the workshop to the next iteration's review. It asserts on stored
    records and exit states, never on the agent's wording. In beta45 it is Claude Code on Windows with a scripted
    model in place of the real one, on a driver built outside this feature (Amendment 3, the sixth decision);
    Codex, Linux, a CI run of this layer and a real model come after beta45.
  - One variant walks a stored project in an older beta's state.

  The wording approved at clarify (a replay on Windows with Claude Code and the deterministic fake reviewer) is
  replaced by this one.

**Amendment 1 (2026-12-05)**

- **FR-050** (E44): A boundary sync run in its preflight-only mode MUST change no file; its lint step MUST report and
  repair nothing in that mode. It lands with FR-009.
- **FR-051** (E45): The design-analysis template, the start prompt's lifecycle text and the plan stage's guidance MUST
  name the design decision in the form the governed recorder accepts; a test MUST pass the documented form through
  the recorder.
- **FR-052** (E46): A freshly scaffolded iteration MUST pass the project's own Markdown lint; a test MUST lint one.
- **FR-053** (E40): In a later iteration, the user guide and the start prompt MUST say that a change to the spec is
  approved at the plan verdict, and the plan packet MUST say when the spec changed since the previous iteration.
- **FR-054** (E41): The workshop agenda and lens checkpoints MUST read an older workshop record without crashing and
  refuse it by name, saying what they found and what to do.
- **FR-055** (E42): The specify gate MUST accept a reviewer host that is allowed and installed, and report a different
  authorization reference as a note, not a refusal.
- **FR-056** (E42): A review launch MUST NOT rewrite an allowed host's standing authorization reference; only an
  explicit authorization does; the suggested commands in refusals and guidance MUST agree.
- **FR-057** (E43): The orientation, the start prompt, the pending-verdict stop artifact (its paths that open no
  crossing included) and the boundary stop MUST end with one line: the stage, what happens next, and the exact line to
  type, if any.

**Amendment 2 (2026-12-06)**

- **FR-058** (E47): No template, scaffold or deployed agent file MUST write a person's name into a user's project; the
  iteration scaffold's escalation line and the deployed charters name the maintainer's role; a test MUST check a fresh
  scaffold and the deployed charters against the self-leak deny list.

**Amendment 3 (2026-12-26)**

- **FR-059** (E221): A typed deferral of a task, a requirement or a hardening concern MUST be recorded by the end of
  the turn in which it was typed, on Claude Code and on Codex, in every time zone. Times read from stored records
  MUST be compared as instants. A test MUST drive the capture and the landing in the hosts' real order (the prompt
  hook, then the host's record of the message, then the turn end) with the zone forced east of UTC.
- **FR-060** (E220): When an iteration's before-implement approval is on record and the step record names another
  iteration, a review of that iteration MUST start, or its refusal MUST name that cause and one step that makes it
  start. The review budget MUST be recorded on the approved iteration's campaign, never on a closed iteration's. A
  refused boundary sync MUST change no file.
- **FR-061** (D-8, D-10): The typed hardening deferral and the iteration closeout MUST use one definition of an open
  hardening concern, so that the line the closeout's refusal offers is accepted. After the deferral is recorded,
  the governance check MUST NOT ask for a gate-level approval reference when every deferred row names a decision
  with the human's approval, and MUST accept the gate's header verdict when it is the computed value or `ready`.
- **FR-062** (D-5): A governance check MUST NOT fail on the records of a closed iteration, whatever the scope of the
  run (a full run, a named target or a branch range). A closed iteration named explicitly is reported as history.
- **FR-063** (E219): The line a review stop offers for ending the review MUST be accepted when the round found a
  major finding.
- **FR-064** (E216): When every open finding of the last round is deferred by the human's typed lines, the review
  sign-off MUST be offered with no further typed line. The preflight-only run of the sign-off sync MUST reach the
  sign-off gate, so that it reports what the real run will.
- **FR-065** (E217): A Gap Ledger entry that wraps over several lines MUST be read as one entry at every phase.
- **FR-066** (D-1): A deferral decision that names several requirements MUST satisfy the Gap Ledger line of each of
  them.
- **FR-067** (D-4): The retro scaffold MUST NOT fail when the plan's Phase Baseline table names its effort column
  differently; it MUST warn and continue, as it does for a missing table.
- **FR-068** (D-6): The retro scaffold MUST write no draft beside an accepted reviewer artifact, and a pending draft
  MUST NOT be counted as changed source.
- **FR-069** (E218): The review command's override-block choice MUST NOT record the human's acceptance of a campaign
  review's findings; the human's typed stop line is the only way to that record. This is a removal: it adds no
  refusal, form or typed line. The choice's branch for a degraded run stays as it is. The menu entry and the three
  guides that describe the choice MUST say what it now does.
- **FR-070** (the maintainer's rule of 2026-12-26): Every time Specrew stores, reads back, parses or compares MUST
  be UTC. Local time appears only in text shown to the human and in a time the human types. A stored time MUST be
  read through the existing time readers, never through a rendered string and never by assuming the machine's zone.
  The proof is tests, not a gate: the time-handling tests and layer 1 of the walk MUST run with the zone east and
  west of UTC, on Windows and on Linux. No refusal, form or typed line comes from this requirement.
- **FR-071** (the scratch walk's fourth finding, 2026-12-26): The guidance Specrew gives an agent for the iteration
  closeout MUST NOT tell it to write a state that the closeout gate then refuses. The fix is a change of text; no
  check is added.
- **FR-072** (iteration 002's DRIFT-013, 2026-12-27): The governance check MUST NOT fail an iteration for a line
  absent from its `state.md` that none of Specrew's writers writes: the phase line and the iteration status line.
  A line that is present under a wrong label MUST still fail, and the fields the iteration scaffold writes stay
  required. The fix loosens a rule; no check is added.
- **FR-073** (the real-host walk's finding at init, 2026-12-27; iteration 002's DRIFT-033): `specrew init` MUST NOT
  stop because the GitHub command-line tool (`gh`) is not installed. A missing `gh` MUST be reported as optional,
  not under the heading for required dependencies. A missing or outdated required tool MUST still stop init. The
  fix loosens a rule; no check is added.
- **FR-074** (the walk on a stored older project, 2026-12-27; iteration 002's DRIFT-036): on a project's second
  and later features, the line the specify refusal offers to a human who does not want the design workshop MUST
  work when the feature's spec is already written. The feature that the project's feature record names MUST be
  offered as the owner of an open workshop question, whether or not its spec is written; a feature offered twice
  MUST count once, a closed feature whose workshop is complete or skipped MUST NOT make the choice ambiguous, and
  two features with an open workshop MUST still be refused. The fix loosens a rule; no check is added.
- **FR-075** (a finding relayed on 2026-12-28; iteration 002's DRIFT-038): the drift log that Specrew scaffolds
  for an iteration MUST NOT name a person. Its line about a decision that needs a human MUST name the project's
  human owner by role, so that it reads the same in every project. A text change; no rule, form or typed line.
- **FR-076** (iteration 002's DRIFT-036, the second thing; the thirteenth decision, 2026-12-28): a review round
  MUST still start when the before-implement approval its budget comes from was captured from a typed turn, that
  turn has its row in the project's ledger of typed turns, and the conversation file the row names is not at its
  stored path. The approval MUST then be journaled as unverified, where the status health line shows it. The
  status health line MUST say it in a sentence of its own (the conversation the approval was typed in is not on
  this machine, the review ran all the same, every later step still needs a typed line, and what the person can
  do), never under the sentence that tells the person to update the host. A
  conversation file that is at its path and does not hold the message MUST stay refused, and so MUST an approval
  whose turn has no ledger row. Nothing else changes: the boundary matcher and every stop line keep the full
  check. **What this weakens, in plain words**: an agent that forged an approval record whose ledger row names a
  missing file could get review rounds run. It could not cross any step and could not start implementation. The
  fix loosens a rule; no gate, form or typed line is added.
- **FR-077** (the fourteenth decision, 2026-12-28): what a review stop says about a typed line MUST be true of
  what applies it. The agent's note while a review stop is open MUST say that the human's typed lines are applied
  by the next review command or by the sign-off sync, whichever runs first, and that the review command starts a
  round only if one is due. The stop's sentence for a line the human already typed MUST say that the line is
  applied at the next review launch or at the sign-off, whichever comes first. Two sentences; no behaviour, gate,
  form or typed line.
- **FR-078** (the fourteenth decision, 2026-12-28): the review sign-off sync MUST apply the human's stored typed
  stop lines before the sign-off gate decides, by the same landing the review command uses (the same reader,
  sender check, proof and stamp), and MUST say of each applied line what the review command says. A stop the
  crew raised by asking a question MUST count as answered, for the sign-off, once typed deferral or drop lines
  applied since it was raised have left no blocking or major finding open; with one still open the sign-off MUST
  be refused as before, and a stop the engine raised because the reviewer changed its frozen copy MUST keep
  holding until its own answer. A stored line whose sender check fails, a line of another review and a line
  typed at a stop that has since been closed MUST NOT be applied. When the lines cannot be read, the sync MUST
  say so in one line and decide on the finding ledger as it is. The preflight-only run MUST write nothing: it
  names each line the sync will apply, gives the answer as things stand, and says that the sync's answer can
  differ. The fix loosens a rule; no gate, form, typed line or refusal is added.
- **FR-079** (the fifteenth decision, 2026-12-28): a Gap Ledger line that names a requirement and a finding MUST
  be satisfied by the human's deferral of either: a defer decision for the requirement, as before, or a defer
  decision that names that finding, as the human's typed line at the review stop writes it. A decision that
  names another finding, or one that names no item, MUST NOT satisfy the line by the finding. With neither, the
  refusal MUST name the requirement line and say that a deferral of the finding typed at the review stop also
  answers. A line that names only a requirement or only a finding keeps its rule and its message. The fix
  loosens a rule; no gate, form or typed line is added.
- **FR-080** (the fifteenth decision, 2026-12-28): the human's typed `defer requirement <id> to <destination>`
  MUST be accepted when every task that traces the requirement is done, and its decision MUST say that the
  tasks were done and that a gap in the requirement is deferred. When the requirement's tasks are only in
  earlier iterations and all done there, the decision MUST be for the active iteration, whose review found the
  gap; open tasks in an earlier iteration are deferred there, as before. A task that is done and a hardening
  concern that is addressed MUST still be refused. The fix removes a rule; no gate, form or typed line is added.

**Amendment 4 (2026-12-31)**

FR-082 to FR-098 are the requirements of proposal 224 in its order (its FR-001 to FR-017); the proposal's own text
is the fuller statement, and where the two differ the difference is an error of this amendment.

- **FR-081** (the known issue B5F-049; iteration 002's DRIFT-052): A review record's derived independent-review
  block MUST pass the governance check both in the project that holds the review store and in a clean checkout of
  the same commit. Where the checkout holds no review store that can speak for the record, a block in the record
  MUST NOT be compared with what that checkout derives; it is reported as not recomputed here, a warning. Where a
  store exists the check is unchanged. The fix loosens a rule; no gate, form or typed line is added.
- **FR-082** (proposal 224, FR-001): A plan MUST state once whether its iteration is before a release. The planning
  step fills it in and the plan approval shows it; nobody types anything for it later. A plan that does not say
  MUST be treated as before a release, which is today's behaviour.
- **FR-083** (224, FR-002): When the iteration is not before a release, the last result is complete, valid and
  contained, and every open gating finding is either deferred or dropped by the human or has a fix recorded after
  the round, the sign-off MUST open over the changed tree. This includes a fix for a blocking finding.
- **FR-084** (224, FR-003): A fix MUST be recorded by the crew as a stored fact, one for each finding, naming the
  fixing commit, through the review command. It is a crew fact and not a typed line. The engine MUST check what it
  can: the named commit is an ancestor of the current head, and its tree differs from the round's reviewed tree in
  at least one path at the finding's place. A finding whose place names no tracked path MUST be shown as "claimed
  by the crew, place not checkable".
- **FR-085** (224, FR-004): A finding closed this way MUST have a third state beside open and closed: fixed by the
  crew, not reviewed. The round report, the sign-off packet, `review-signoff-listing.json`, the review record (as
  plain text) and the retro MUST name each such finding and the product paths changed since the round. These facts
  MUST stay out of the review record's derived block.
- **FR-086** (224, FR-005): When the iteration is before a release, nothing changes: a product change after the
  last round MUST ask for a new round, as today.
- **FR-087** (224, FR-006): A gating finding with no deferral, no drop and no recorded fix MUST stay open and hold
  the sign-off, as today.
- **FR-088** (224, FR-007): While a fix is still unreviewed, two steps MUST be refused: the feature closeout, and
  the review sign-off of an iteration marked before a release. The refusal MUST name the fixes and the one way to
  clear it, a review round. This is the one new refusal of the amendment; the maintainer accepted it on 2026-12-30.
  The refusal is of the ordinary sign-off line. The human's typed partial line still works before a release, by the
  maintainer's decision of 2027-01-01 (typed in the reviewer session's window after 16:52 UTC and relayed with the
  words: "yes, the partial sign-off still works before a release, with the warning"). The answer to a recorded fix,
  the refusal, the packet of a partial sign-off and the review record MUST say "This iteration is before a release,
  and these fixes have not been reviewed", with each fix named. The refusal MUST NOT offer the partial line. The
  feature closeout stays refused until a round has answered the fixes; a beta can be released while a feature is
  open, so by the human's own decision a fix nobody reviewed can reach a release.
- **FR-089** (224, FR-008): For a review in the middle of an iteration, a fixed, not reviewed finding MUST stay in
  the list that the same campaign's next round answers resolved or still open.
- **FR-090** (224, FR-009): The next campaign of the same feature MUST be given the unreviewed fixes first, and the
  findings deferred to it. The carried paths are given by name, and the reviewer answers on the files as they are,
  resolved or not, the way it answers open findings today. A fix found wrong MUST become an open finding of that
  campaign. Clarified on 2027-01-01 by the reviewer session's ruling: findings the human dropped are carried too,
  marked "dropped by the human", so that the next reviewer does not report them as new. A carried decision counts
  only while the human's typed line stands in the review it came from, and FR-093 applies to it. Each finding is
  carried into a later iteration's review once.
- **FR-091** (224, FR-010): The reviewer MUST be given the findings the human closed in this campaign and those
  carried into it: id, title, place, what was decided and, for a deferral, where to. Its instruction: do not report
  these again unless the code at that place changed and made it worse; if you do, name the earlier id.
- **FR-092** (224, FR-011): A candidate finding MAY carry one optional field, `earlier_finding_id`. An unknown id
  MUST be refused when the result is taken in. The engine MUST NOT match findings by text; only the reviewer's
  explicit id matches. `lineage_id` stays for display and never closes a finding. Clarified on 2027-01-01 by the
  reviewer session's ruling: what is refused is the id. An id that cannot be matched, exactly as it is written, never
  closes, hides or changes a finding, and never costs the round; the finding opens as new, and the report names both.
- **FR-093** (224, FR-012): A finding that names a closed earlier id MUST NOT open while every path at the earlier
  finding's place is the same in the two trees compared. If a path differs, it opens as new with the note "reported
  again after a change; decided earlier as <id>". One shared reader MUST give "the paths at a finding's place" to
  this rule and to FR-084. Clarified on 2027-01-01 by the reviewer session's ruling: the new finding's own place MUST
  be unchanged too; both are compared with the files the decided finding was reported on, and a place that did not
  exist there counts as changed. A finding reported again at a higher severity opens.
- **FR-094** (224, FR-013): Reports, the packet and the listing MUST say "reported again; decided earlier" for such
  a finding and MUST NOT show it as new. The round report counts re-reports kept closed against re-reports reopened.
- **FR-095** (224, FR-014): A last round that reports no new gating finding MUST authorize the ordinary sign-off
  when it answered the earlier findings and each one still open is deferred or dropped by the human, with no second
  line. Both refusals this state meets today change (`findings-verdict-without-findings` on the reviewed tree, and
  `records-only-delta-over-non-authorizing-result` once the review record is committed). A verdict of findings with
  an empty list and no answers MUST stay refused as an inconsistent review.
- **FR-096** (224, FR-015; carries FR-032): The sign-off packet, the listing and the retro MUST name every finding
  the sign-off leaves behind, by state: deferred (with its destination), dropped, fixed and not reviewed. The
  partial-line path MUST fill the listing too, and its packet MUST say the sign-off is partial. The retro MUST NOT
  say the review left nothing behind when it did.
- **FR-097** (224, FR-016): No new typed line and no new form. Every line that works on beta45 MUST keep working.
- **FR-098** (224, FR-017): Each of the proposal's eleven cases MUST be a suite case. Three MUST also be real-host
  walk cases, green before the release: a fix after the round opens the sign-off and is listed; a carried fix is
  resolved in the next campaign; a last round with nothing new opens the ordinary sign-off.
- **FR-099** (iteration 002's DRIFT-052, the two rules about the verdict line): The session start MUST NOT report
  stale state for a review record whose overall verdict is the bare word the retro scaffold accepts, while the
  review sign-off is the step still to be recorded. The two rules then agree on one spelling. The fix loosens a
  rule; no gate, form or typed line is added. **Moved to the next beta** by the maintainer's decision of
  2026-12-31 (Amendment 6): not delivered in iteration 3.
- **FR-100** (iteration 002's review, the last night): The review command MUST end with exit code 0 when it has
  applied the human's typed lines, the review has ended and there was no round to start. Today that run ends with
  exit code 1, through the refusal to launch on unmoved files.
- **FR-101** (iteration 002's retro, action 5): The verification lane `f203-i001-t008-suites`, one command of
  fourteen suites under one time limit, MUST be split into lanes whose limits each come from a measured run in the
  review layout. It is done before this iteration's first review round.

**Amendment 5 (2026-12-31)**

- **FR-102** (the maintainer's decision of 2026-12-31, the first fix): When the human types a deferral of a task, a
  requirement or a hardening concern, or a defer or drop line for a finding, the prompt step MUST tell the agent
  in one sentence that the line was captured, when it is written, and that the agent need not look for it or
  check the store. The line is written where it is written today, after the check of who sent the message;
  nothing is applied in the prompt step. A line that was written MUST NOT stop the turn's end: on a host with a
  field that is shown to the human it is shown there, and on a host without one it is carried to the context of
  the next message. A line that could not be written, and that the agent has not been given, still stops the
  turn's end, so that the agent does not go on as if the line counted. On a host that shows the line to the
  human, a line said at a message is in that field and in the agent's context in one output and stops nothing,
  and a line that first arises at the turn's end is shown and stops it once. On a host that shows none, every
  such line stops the turn's end as before, and the human learns from the agent that nothing was deferred. (This
  sentence was corrected on 2026-12-31 by the reviewer session's ruling, iteration 3 DRIFT-017. It had read: a
  line that could not be written still stops the turn's end.) The deployed hook command MUST carry the host's
  visible field. No gate, form, typed line or refusal is added.
- **FR-103** (the same decision, the second fix, its record): Every hook run MUST append one line to a runtime
  file in the project: the event, the host, the session id, the whole run's time, the time before the providers,
  each provider's id with its time and how it ended, the budget, and whether the budget was used up. The line
  holds ids, event names and numbers only: no path and no text from the conversation. The file is bounded. A
  write that fails is one warning and never fails the hook.
- **FR-104** (the same decision, the second fix, the slow part): Within one process the turn ledger MUST be read
  and parsed once, however many typed answers are checked against it. Within one hook run the review coverage
  check MUST build the project's reviewed tree at most once, and the line shown in a packet MUST NOT come from a
  cached tree. What FR-103's record then shows as the floor of a real turn end is reduced where that is cheap: a
  script loaded twice in one process, a provider started with nothing to do. The providers are not restructured.
  The stored proof of an already checked typed answer, which real Claude sessions no longer write, is not part of
  this requirement: changing its rule is the maintainer's decision and is asked of them separately.

**Amendment 6 (2026-12-31)**

- **FR-105** (the maintainer's decision of 17:41:17 local on 2026-12-31): The stored proof of a checked typed
  answer MUST hold when the conversation file gains lines from which no reader in Specrew can take a hook's
  record, whatever those lines repeat. One rule decides which lines count, and the scan for a competing record and
  the pinned positions of the proof MUST both use it. The rule is stated by what the full reader can take a
  hook's record from, never as a list of the host's line kinds. A line that cannot be parsed MUST still cancel
  the proof. The proof's resolver version MUST go up, so that no proof written under the old rule is used. For
  every case, the proof's answer MUST equal the full reader's answer, or the proof is refused. Before the change,
  every other reader of a conversation file in Specrew is read and listed with the lines it takes a hook's record
  or a prompt event from; if one takes it from a line the full reader does not, the change stops.
- **FR-106** (the same decision): Within one process, the conversation file MUST be read, turned to text and
  scanned for escaped characters once, however many proofs are checked or made, and the three results MUST be kept
  as one object that is used only while the file's length and write time are unchanged. Nothing is kept on disk,
  and no proof is believed about the bytes before it.
- **FR-107** (the same decision): The walk over the lines of a whole conversation file MUST NOT pay for bookkeeping
  that no decision reads: the blank-line check is made by the line's own methods, no memo is keyed by a whole
  line for a window larger than that memo's limit, and the entries built from a parsed window are kept once per
  window, host and identity kind. What makes an entry is not changed, and every answer of the readers stays as it
  is.
- **FR-108** (the same decision): When a typed line's record is not in the tail of the conversation file, the
  look-up MUST read the whole file only when the message could be older than the tail: when the capture's own
  time is not later than the time of the first record in the tail, compared in UTC from the records' own
  timestamps, with equal times counted as older. Where no time can be read from the tail, the whole file is read
  as today. The only error this can make is a miss that waits for the next run, never an acceptance. The whole
  file is also read, as before this requirement, for every first ledger row that is not the prompt step's own
  row for that message, which is a row with a prompt-step event that carries the prompt event's id (the reviewer
  session's ruling of 2026-12-31, DRIFT-018 of iteration 3); this narrows what the requirement saves and widens
  nothing it allows.

**Amendment 7 (2026-12-31)**

- **FR-109** (the maintainer's decision of 23:44:01 UTC on 2026-12-31): The look-up that decides who sent a
  captured typed line, when that line is landed, MUST run inside a time slice of its own. When it cannot finish
  inside it, the capture MUST stay pending, the human MUST be told once in plain words, and the rest of the hook
  run MUST NOT be held by it. Nothing is accepted that the full look-up would not accept.
- **FR-110** (the same decision): A capture that can never be checked MUST be set aside by Specrew itself, with
  one plain line to the human that nothing was deferred and that the line is to be typed again. No step by hand
  in the store is asked of anyone, and no hook run stalls on such a capture again.
- **FR-111** (the same decision): A provider MUST print the message's marker as soon as the event id is made,
  before its long work. When the dispatcher stops a provider, it MUST pass on, from what had arrived, a line that
  is exactly that marker, and MUST drop everything else that had arrived.
- **FR-112** (the same decision): At session start Specrew MUST say, in one line, when a project's deployed hook
  limit for an event is under the engine's budget for that event. It is a warning and never a stop. The same
  line MUST say when the deployed entry names no limit for an event whose limit the host's manifest names, since
  the host's own default then applies (the reviewer session's ruling of 2027-01-01, DRIFT-028).

**Amendment 8 (2027-01-01)**

- **FR-113** (the maintainer's decision of 2027-01-01, about 10:30 UTC): At a turn end, the look-up that asks
  whether an offered feature has an active workshop MUST NOT verify the stored answers of a workshop that cannot
  be active, where its result has no consumer. It has none when `.specrew/start-context.json` can be read and
  its session state names that same feature, a boundary and an iteration number: the turn end then reads the
  iteration's workshop, never the feature's. Whether the workshop can be active is read from its file alone: the
  agenda is confirmed, the selection is not empty, and every selected lens has a record marked as moved on. When
  any part of this is missing, unreadable or different, the full check MUST run as before. Before the first
  boundary, and in every gate, nothing changes.

**Amendment 9 (2027-01-01)**

- **FR-114** (the maintainer's decision of 2027-01-01, shortly after 14:49 UTC): A typed workshop answer MUST be
  usable when it has blanks or line breaks at its two ends: the product-domain answer, the agenda confirmation, a
  lens answer, a delegation and the phrase that skips the workshop. The receipt MUST hold the hash of the reply
  without them, and the skip its text without them. A receipt stored before this MUST be used when its hash is that
  of the exact text the cited message's own transcript record holds, where that text differs from the message as
  read only at its two ends. Any difference inside the text MUST be refused, and so MUST a receipt whose transcript
  is missing or holds another text. Where the host's hook and its transcript give different ends, an older receipt
  does not match and the human answers again; the comparison is not widened for it. One typed message MUST still
  answer one question, also when its first receipt was stored before this.

**Amendment 10 (2027-01-02)**

- **FR-115** (the maintainer's decision of 2027-01-02, local time): One boundary sync MUST work in one iteration in all
  of its steps: the iteration it is given, also an older one, else the newest iteration folder of the feature, resolved
  before the plan gates. The specify and clarify syncs, and a feature with no iteration folder, stay as they were. A
  refusal over an iteration's copies MUST name that iteration, MUST give the real last boundary of the record, and MUST
  say how far the copies were compared when that is less. Where the iteration is closed and its copies match its
  closeout, the refusal MUST say first that its files stay as they are, and then where the step belongs: the newest
  iteration by its number, or the command that creates the next one, without a number made up. The refusal of the
  design-analysis gate MUST name its iteration.

**Amendment 11 (2027-01-02)**

- **FR-116** (the maintainer's decision of 2027-01-02): Storing a typed before-implement approval MUST NOT read the
  conversation of an earlier approval to decide which iteration the review budget belongs to, when the session names the
  newest iteration folder of the feature by its exact name. In every other case the iteration is decided as before: a
  step record that is out of date is still corrected to the newest iteration, and an older iteration the session
  rightly names is kept. The check of who typed the new approval MUST stay as it is.

### Traceability & Governance Requirements *(mandatory)*

- **TG-001**: Each user story MUST map to one or more functional requirements (table below).
- **TG-002**: Each requirement MUST identify expected owner role(s) (table below).
- **TG-003**: Each requirement MUST identify intended iteration or delivery window (table below; the plan confirms
  the split).
- **TG-004**: Any known spec/implementation conflict MUST include an explicit reconciliation path. Known:
  - the workshop skill's step 8 says only a successful specify preflight permits the spec writer, and the gate
    refuses until the spec is written. This spec was written in the order the gate's refusal gives ("Author the
    specification from the completed workshop (the specify step), then run the specify boundary again"). FR-047
    reconciles the two;
  - the plan counts `plan.md` as source by a rule a test pins, while FR-020 lets a carry be recorded without making a
    review run stale. The design analysis of the iteration that holds FR-020 decides how both hold;
  - main's existing test bounds hook commands at 4,095 characters; FR-002 replaces that figure with a measured one.

| Story | Entries | Requirements | Owner roles | Iteration (proposed) |
|---|---|---|---|---|
| US1 | E01, E36, E05, E06, E20 | FR-001 to FR-009 | Implementer; Reviewer (codex) | 1; FR-008 in 2 |
| US2 | E07, E13 | FR-010 to FR-015 | Implementer; Reviewer | FR-013 to FR-015 in 1; FR-010 to FR-012 in 2 |
| US3 | E08, E09, E10, E11, E16, E34 | FR-016 to FR-022, FR-048 | Implementer; Reviewer; Spec Steward | FR-018 and FR-022 in 2; FR-016, FR-017, FR-019 to FR-021 in 3; FR-048 in 5 |
| US4 | E12, E23, E22, E14, E03 | FR-023 to FR-027 | Implementer; Reviewer | FR-027 in 1; FR-023 to FR-026 in 2 |
| US5 | E15, E17, E18, E33, E19 | FR-028 to FR-033 | Implementer; Reviewer | FR-028 to FR-032 in 3; FR-033 in 4 |
| US6 | E24, E25, E26, E28, E36 | FR-034 to FR-038, FR-005 | Implementer; Reviewer | FR-005 in 1; FR-034, FR-035, FR-037, FR-038 in 4; FR-036 in 5, first to cut |
| US7 | E27, E29, E30, E31, E21 | FR-039 to FR-043 | Implementer; Reviewer | FR-043 in 3; FR-039 in 4; FR-040 to FR-042 in 5, first to cut |
| US8 | E02, E04, E37, E38, E39 | FR-044 to FR-047, FR-049 | Implementer; maintainer for the first-task ruling | FR-044, FR-045 in 1; FR-046, FR-047 in 2; FR-049 in 5, first to cut |
| US1, US8 (Amendment 1) | E44, E45, E46 | FR-050 to FR-052 | Implementer; Reviewer | FR-050 in 1; FR-051, FR-052 in 2 |
| US7 (Amendment 1) | E40, E41, E43 | FR-053, FR-054, FR-057 | Implementer; Reviewer | 4 |
| US5 (Amendment 1) | E42 | FR-055, FR-056 | Implementer; Reviewer | 4 |
| US8 (Amendment 2) | E47 | FR-058 | Implementer; Reviewer | 2 |
| US5 (Amendment 3) | E221, D-8, D-10, E219, E216, E218, the UTC rule | FR-059, FR-061, FR-063, FR-064, FR-069, FR-070 | Implementer; Reviewer | 2; FR-070 outside the authority and hook path after 2 |
| US3 (Amendment 3) | E220, D-5, E217, D-1, D-4, D-6, the scratch walk's fourth finding, iteration 002's DRIFT-013, the real-host walk's finding at init, the stored-project walk's stop at specify, a person's name in the scaffolded drift log, a review that cannot start once the conversation file is gone, typed stop lines that only a review launch applied, a gap in a finished requirement that could not be deferred | FR-060, FR-062, FR-065 to FR-068, FR-071, FR-072, FR-073, FR-074, FR-075, FR-076, FR-077, FR-078, FR-079, FR-080 | Implementer; Reviewer | 2; FR-065 and FR-067 after 2 |

Amendment 3 replaces the iteration column above for iterations 2 to 5: FR-022 and FR-048 are in iteration 2 with the
two rows it adds; FR-031 is retired; every other requirement listed for iterations 2 to 5 comes after iteration 2
(FR-016, FR-019, FR-020 and FR-054 to FR-056 earlier, if the walk meets them).

Amendment 4 adds four rows, all in iteration 3:

| Story | Sources | Requirements | Owner roles | Iteration |
|---|---|---|---|---|
| US3 (Amendment 4) | proposal 224 (fix forward; the sign-off after a round with nothing new), B5F-049, the two rules about the verdict line, the review command's exit code, the finding deferred at iteration 2's sign-off | FR-081 to FR-090, FR-095, FR-099, FR-100; FR-060 again | Implementer; Reviewer | 3 |
| US5 (Amendment 4) | proposal 224 (the reviewer is told what the human decided; no new typed line) | FR-091 to FR-094, FR-097 | Implementer; Reviewer | 3 |
| US7 (Amendment 4) | proposal 224 (the sign-off names what it leaves behind), E33 | FR-096, FR-032 | Implementer; Reviewer | 3 |
| US8 (Amendment 4) | the lane owed before the first review round, the tests that stopped judging closed fixtures, proposal 224's cases | FR-101, FR-062 again, FR-098 | Implementer; Reviewer; the CI speed crew for the real-host cases | 3 |

Amendment 5 adds one row, in iteration 3:

| Story | Sources | Requirements | Owner roles | Iteration |
|---|---|---|---|---|
| US5 (Amendment 5) | the maintainer's decision of 2026-12-31 (what a typed line costs; the time of the turn-end hook) | FR-102 to FR-104 | Implementer; Reviewer; the CI speed crew for the measurement | 3 |

Amendment 6 adds one row, in iteration 3, and moves FR-099 (US3, Amendment 4) to the next beta:

| Story | Sources | Requirements | Owner roles | Iteration |
|---|---|---|---|---|
| US5 (Amendment 6) | the maintainer's decision of 2026-12-31 (the stored proof, its check, the first proof, the prompt step's look-up), after the CI speed crew's measurements | FR-105 to FR-108 | Implementer; Reviewer; the CI speed crew for the acceptance measurement | 3 |

Amendment 7 adds one row, in iteration 3:

| Story | Sources | Requirements | Owner roles | Iteration |
|---|---|---|---|---|
| US5 (Amendment 7) | the maintainer's decision of 2026-12-31 (a typed line whose hook output is lost: the bounded look-up, the way out, the marker first, the session-start line), after the three deferrals that did not land and the CI speed crew's measurement | FR-109 to FR-112 | Implementer; Reviewer; the CI speed crew for the acceptance measurement | 3 |

Amendment 8 adds one row, in iteration 3:

| Story | Sources | Requirements | Owner roles | Iteration |
|---|---|---|---|---|
| US5 (Amendment 8) | the maintainer's decision of 2027-01-01 (a finished workshop is not checked again at every turn end), after the CI speed crew's measurement | FR-113 | Implementer; Reviewer; the CI speed crew for the acceptance measurement | 3 |

Amendment 9 adds one row, in iteration 3:

| Story | Sources | Requirements | Owner roles | Iteration |
|---|---|---|---|---|
| US5 (Amendment 9) | the maintainer's decision of 2027-01-01 (a workshop answer with blanks at its ends is used), after a fault on a downstream project | FR-114 | Implementer; Reviewer | 3 |

Amendment 10 adds one row, in iteration 3:

| Story | Sources | Requirements | Owner roles | Iteration |
|---|---|---|---|---|
| US5 (Amendment 10) | the maintainer's decision of 2027-01-02 (one boundary sync works in one iteration), after the CI speed crew's walk | FR-115 | Implementer; Reviewer | 3 |

Amendment 11 adds one row, in iteration 3:

| Story | Sources | Requirements | Owner roles | Iteration |
|---|---|---|---|---|
| US5 (Amendment 11) | the maintainer's decision of 2027-01-02 (an approval is not lost to an earlier conversation), after a fault on a project with a long conversation | FR-116 | Implementer; Reviewer | 3 |

### Key Entities

- **Hook command and project launcher**: the command a host runs for a hook event, and the project file it starts.
- **Host setting**: the per-host rules a hook runs with, including how the origin of a turn is decided.
- **Hook command bound**: the measured length a hook command must stay under, with its margin and its source.
- **Task ledger and plan Status column**: the two records of a task's status, written together.
- **Iteration state record and iteration seal**: the iteration's phase and progress, and the mark of its closeout.
- **Review record and its independent-review block**: the iteration's review, and the derived statement of which run
  reviewed it.
- **Defer entry and gap line**: a recorded decision to defer, and the review line that cites it.
- **Sign-off request, partial sign-off authorization and sign-off listing**: what a refused sign-off asks for, the
  human's typed answer to it, and the list of findings the human signs.
- **Reset approval**: the human's typed line that tops up review rounds, with its reason.
- **Stop answer**: a typed line that answers a review stop (defer, drop, stop here).
- **Feature claim**: the entry that says who is working on a feature.
- **Verification plan and lane**: the commands a review preflight runs, and a named group of test files.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: On Windows under the current Claude Code, a project in the released form takes input after the update:
  0 hook commands refused, measured in a private configuration folder.
- **SC-002**: A boundary sync completes with more than 32,767 characters of changed Markdown paths and with a deployed
  file that breaks lint.
- **SC-003**: The replay of a sign-off, a retro and a closeout with a rework, a carried task and a deferred finding
  needs 0 hand edits of governed records, 0 internal scripts run by hand and 0 readings of engine source.
- **SC-004**: A session start on an active iteration changes 0 tracked files, on Windows, Linux and macOS.
- **SC-005**: Every refusal this feature changes names what it found, its files and one next step, shown by a
  message test for each.
- **SC-006**: 0 records and 0 notices from turns the human did not type, in the peer-message and host-injected
  fixtures, for verdicts and for workshop questions.
- **SC-007**: 0 typed lines bound to a request of another campaign, and 0 typed stop answers lost without a report,
  in the fixtures.
- **SC-008**: A failed preflight shows which command failed and whether it timed out in every failing fixture.
- **SC-009**: The maintainer's home hook files are unchanged across every test run, sweep, round and sync of this
  feature.
- **SC-010**: The full sweep and the three CI workflows are green on each iteration's closing head.

## Assumptions

- The stack is unchanged: PowerShell 7, Markdown, YAML and JSON, with GitHub Actions YAML for CI. No new dependency
  (code-implementation).
- The existing structure is kept: host hooks, dispatcher, providers and stores, governed commands; every fix is made
  in the module that owns the behaviour (architecture-core).
- The fixes reach projects through the next beta, cut only after this feature merges, and then through the update.
- The entries were re-read against main at `52d8c3ef1` by reading, not by running; each is read again, and proven by
  a failing test, when it becomes a task.
- The scope is about 82 points before review rework (Amendments 1 and 2), in five iterations (20, 19.5, 17, 18 and
  7.5 points, approved at the plan verdict); review rework is
  priced at about two points a round for authority code, as feature 203's retro measured. *(assumed)*
- How the next iteration picks up a carried task, and which run the independent-review block names when several
  qualify, are settled at the design analysis of the iteration that holds E09 and E10.
- This worktree's hooks run a pinned copy of the engine at `52d8c3ef1`, created on the maintainer's typed word on
  2026-12-02; an engine fix reaches the live hooks only when the maintainer advances the pin.
- Reviews run on codex in disposable external worktrees; its delivery of findings in a file is not a review failure.
- The first field proof on a host other than Claude Code is a project's next iteration on the beta. It is evidence
  for the release, not part of this feature's acceptance.

## Governance Alignment *(mandatory)*

- **Spec Steward**: the spec-steward role. The maintainer owns scope.
- **Iteration Facilitator**: the crew session for 207, driven by the reviewer session, under the maintainer's
  boundary verdicts.
- **Capacity Model**: five iterations in points, none over the cap of 20, as approved at the plan verdict of
  2026-12-06 (the plan's Capacity and Iterations section): (1) the Windows limits, the lint step's launch, session start
  and Specrew's own checks; (2) task state, refusal texts, the workshop and templates; (3) the validator deadlocks and
  typed lines; (4) notices, the reviewer authorization and leading the human in a later iteration; (5) the display
  items and the acceptance replay. The plan sets each iteration's capacity and review rounds.
- **Drift Signals**: the feature drift log from plan onward; workshop bindings reconciled across lenses; the
  validator on the changed scope; continuous co-review within the approved budget; CI followed to its end after
  every push.
- **Human Oversight Points**: every lifecycle boundary needs the maintainer's explicit typed approval in the crew's
  session. Each push, the pull request, the merge and each pin advance need their own word. Decisions taken under
  delegation are listed above for the maintainer to change at this boundary.
