# Release notes - v0.40.0-beta45

**Theme**: what beta44 met on real projects. Beta45 fixes the stops that the first projects on beta44 ran into at the
review, at the closeout and on a second feature, makes every time Specrew stores UTC, and adds a test that walks one
feature through the whole lifecycle on every push. No fix adds a gate, a form or a line to type: each one removes or
loosens a rule, or makes a line that Specrew already offers work.

## Before anything else: install the module, then update each project

As for beta44, both halves must move together.

1. Install the module: `Install-Module Specrew -AllowPrerelease -RequiredVersion 0.40.0-beta45` (or
   `Update-Module Specrew -AllowPrerelease`).
2. In each project, commit or stash your work first, then run `specrew update`, and commit what it changed.

A project that skips step 2 keeps beta44's copies of Specrew's project scripts. Its next review is refused with
`review-engine-version-mismatch`, and the message names `specrew update`. Nothing is lost; run the update and try again.

Three things to expect at step 2:

- **Right after a feature closeout the project has uncommitted files that Specrew wrote**:
  `.specrew/authority/exhausted-turns.jsonl`, `.specrew/handoff-evidence.json`, `.squad/decisions.md`,
  `.squad/events/lifecycle-events.jsonl`, `.squad/identity/now.md` and `specs/<feature>/closeout-dashboard.md`. Commit
  them; they are the project's records.
- **The update prints advisory lines** that begin `WARNING` and read "Consumer assumption". On a small project that
  beta44 made it printed 29 of them. They are about files that Squad and Spec Kit own. Nothing needs doing.
- **The update rewrites the project's copies of Specrew's scripts**, as before; on that project its commit held 18
  files. None of them makes a finished review out of date.

What the update does not bring is unchanged from beta44 and listed under the known issues: templates, the ignore
rules, and the removal of five agent folders.

## If beta44 stopped you

- **A review of your second iteration was refused as if you had not approved it.** After the update, run the review
  again. It repairs the step record itself and starts; you type nothing. It prints the repair's line, and the
  record lines the repair writes are uncommitted: commit them with the review record. The review has the minimum of
  two rounds. Its text may say the approval was given before budgets were recorded; that is not your case, and it
  changes nothing. (207 E220)
- **A line you typed to defer a task, a requirement or a hardening concern was refused with "the human did not type
  this line"**, on a machine east of UTC. After the update, type the line again. (207 E221)
- **The review stop offered a line for ending the review, and typing it was refused** because the round had found a
  major finding. After the update the same line is accepted at the stop of a review round that reported no blocking
  finding. Two other states still refuse it; see the known open issues. (207 E219)
- **You deferred every open finding by typed lines and the sign-off still asked for the partial sign-off line.** After
  the update the sign-off is offered with the ordinary approval, with one exception: when the last round found nothing
  new and an earlier finding was still open, it still asks for that line (see the known open issues). A project that
  already went through with the partial sign-off line on beta44 has nothing to do. (207 E216)
- **You typed a deferral for each finding at a review stop, the crew asked for the sign-off, and it was refused as if
  you had typed nothing.** Only a review command applied your lines, and none was run. After the update, ask for the
  sign-off again: the sign-off applies the lines you typed on beta44 itself, as long as that stop is still the one
  waiting, and you type nothing. A project that already went through with the partial sign-off line has nothing to do.
  (207 FR-078)
- **At the retro, the governance check asked for `defer requirement <id> to <destination>` for a gap the review had
  found, and that line was refused with "every task that traces requirement ... is already done".** After the update
  the check passes when your deferral of the finding itself is in `.squad/decisions.md`; otherwise type the
  requirement line once more, and it is accepted. (207 FR-079, FR-080)
- **The closeout was not opened for a hardening concern, and the line for deferring it was refused.** The refusal
  named two edits of the gate file and offered no line. `defer hardening <concern> to <destination>`, typed all the
  same, was answered with "already addressed or not applicable ... so there is nothing to defer". After the update
  the refusal offers that line itself, and the line is accepted. (207 D-8)
- **`specrew init` stopped because the GitHub command-line tool was not installed.** It no longer does. (207 FR-073)
- **On a second feature, `skip the design workshop` did nothing and the specify step refused again.** After the update
  the line works when the spec is already written. (207 FR-074)
- **You are in the middle of a review, with findings open or already deferred.** You can update now: the update
  keeps the open review, its budget and the lines you already typed, and the sign-off opens once no finding is
  open, where beta44 refused it. If the governance check after your approval says that the review record's block
  does not match, paste the block it prints into `review.md` and commit.

## What is changed

- **A review round starts even when the conversation in which you approved the implementation is no longer on the
  machine.** Specrew confirms that you typed an approval by finding your message in the host's conversation file. Claude
  Code deletes that file by itself after 30 days by default, and a moved project or a cleaned folder loses it too.
  With the file gone, beta44 refused every review round, and typing the approval again did not help. Beta45 starts
  the round and records the approval as one it could not confirm; `specrew status` then says so, with what to do.
  **What this weakens**: an agent that forged such an approval record could get review rounds run. It could not cross
  any step and could not start implementation: every step still needs a line you type. If `specrew status` reports
  such an approval and you did not give it, do not sign the review off. A conversation file that is there and does not
  hold your message is still refused. (207 FR-076)
- **The review command's `override-block` choice records nothing for a review of an iteration.** In beta44 it recorded
  an acceptance of the round's findings in your name without a line from you. Findings are accepted, deferred or
  dropped only by the lines you type at the review stop. The choice is unchanged for a review run that ended degraded.
  (207 E218)
- **A governance check leaves closed iterations out, whatever it is run on**: the whole project, the files changed on
  the branch, or an iteration you name. A closed iteration you name is reported as history, with one line when its
  records do not back its claim to be closed; that line never changes the result. To judge closed iterations too, run
  `validate-governance.ps1` with `-IncludeClosed`. (207 D-5)
- **`specrew init` treats the GitHub command-line tool as optional.** A missing `gh` is printed under "Optional tools
  not found" and init goes on. A missing or outdated required tool still stops it. (207 FR-073)
- **Every time Specrew stores, reads back or compares is UTC.** Local time appears only in what is shown to you and in
  a time you type. (207 FR-070)

## What is fixed

### Typed lines and time zones

- **A typed deferral of a task, a requirement or a hardening concern is recorded in every time zone.** East of UTC,
  beta44 read the line's own time as local time, took a line typed this second for hours old, and refused it at once.
  (207 E221)
- **The hook health record's "recovered" line stores its first-seen time in UTC.** It stored local time with no zone.
  Nothing read that time, so no decision was wrong. (207 FR-070)

### Review

- **A review of an approved iteration starts when the step record still names the iteration before it.** The review
  command repairs the record before it checks the budget. If it still cannot start, the refusal names both iterations
  and the one step that makes it start, and no longer asks for an approval you already gave. The review budget is
  recorded on the iteration the work is in. A refused boundary sync now leaves `plan.md` and `state.md` exactly as
  they were. (207 E220)
- **The line a review stop offers for ending the review is accepted when the round found a major finding.** After
  it, the review sign-off opens with the ordinary approval. This holds at the stop of a review round that reported no
  blocking finding; the known open issues name two states that still refuse the line. (207 E219)
- **The review sign-off is offered once every open finding of the last round is deferred by your typed lines**, with
  no further line. One shape is not covered and is in the known open issues: a last round that found nothing new and
  left an earlier finding open. The preflight-only run of the sign-off sync now reaches the sign-off check, so it
  reports what the real run will. (207 E216)
- **A review round starts when the conversation file of the approval is gone**; see "What is changed". (207 FR-076)
- **The review sign-off applies the lines you typed at the review stop.** Before, only a review command applied
  them, so a sign-off asked for right after your deferrals found every finding still open. A question the crew asked
  you about the findings counts as answered, for the sign-off, once your lines leave no blocking or major finding
  open. The preflight-only run of the sign-off sync writes nothing: it names the lines the sync will apply, and its
  answer can differ from the sync's. (207 FR-078)
- **A review stop says what applies a typed line**: the next review command or the sign-off, whichever comes first.
  (207 FR-077)

### Closeout and records

- **The hardening deferral and the closeout agree on which concerns are open**, and the closeout's refusal now offers
  the line for deferring a concern, which is accepted. Once it is recorded, the governance check no longer asks for
  an approval reference on the hardening gate's header and accepts the header's verdict as it stands. (207 D-8, D-10)
- **A governance check no longer fails on a closed iteration's records** when it is run on a branch's changes or on a
  named iteration. Three cases were reported: a retrospective rule, hardening rows read as still needing evidence, and
  a review record resting on a run that is no longer current. (207 D-5)
- **A deferral decision that names several requirements satisfies the Gap Ledger line of each.** (207 D-1)
- **A gap the review found in a requirement whose tasks are done can be deferred.** `defer requirement <id> to
  <destination>` is accepted when every task of the requirement is done, and the decision says that the tasks were
  done and that a gap is deferred. A Gap Ledger line that names a requirement and a finding is satisfied by your
  deferral of either. (207 FR-079, FR-080)
- **The retro step leaves no `.pending` draft beside an accepted review artifact**, and a draft that is there is not
  counted as changed source, so the review no longer looks out of date after the retrospective. (207 D-6)
- **The governance check no longer fails an iteration for a missing phase line or iteration status line in
  `state.md`.** Nothing in Specrew writes those lines before the closeout. A line under a wrong label still fails.
  (207 FR-072)
- **The closeout guidance no longer tells the agent to write `Iteration Status: complete`.** Specrew writes it when you
  approve the closeout, and the closeout refuses a `state.md` that already says it. (207 FR-071)
- **The drift log that Specrew scaffolds for an iteration names no person.** Its line about a decision for a human
  names the project's human owner. (207 FR-075)

### Init and a second feature

- **`specrew init` no longer stops when `gh` is not installed.** (207 FR-073)
- **On a second feature, the line the specify refusal offers works when the spec is already written.** (207 FR-074)

### Tests

- **One feature is walked through the whole lifecycle on every push**: Specrew's own hook program is run in each
  host's real order, with records in that host's shape, on Windows and Linux, east and west of UTC. Each refusal fixed
  in this release has a case that starts from the refused state, does what the message says, and reaches the next
  step.
- **A project as beta44 left it after one whole feature is stored in the repository**, and a second feature is walked
  on it on every push; once more with the conversation file moved away before the first review round.
- **A test fails on a new place that reads a stored time without a zone.**

## Known open issues in beta45

New in this list:

- **When the conversation file of a feature's design workshop is gone before that feature's specify step is approved,
  the workshop's records stop counting.** Claude Code deletes a conversation's file by itself once it is older than its
  `cleanupPeriodDays` setting, which is 30 days by default (it keeps a session you started or last continued in the
  desktop app at any age). Moving the project to another machine, or cleaning the host's folder, loses the file too.
  So this is met by a feature whose workshop was held longer ago than that period, in a conversation not used since,
  and which is not yet past its specify approval. A workshop you skipped or answered then reads as open again, and
  typing the skip again does not close it. Once the specify step is approved, only the turn-end check still reads those
  records: for that same feature it can hold a turn end up to three times before it lets it pass, until the feature
  closes. A later feature is not affected, because its answers are typed in its own conversation. A review round starts
  all the same (see "What is changed"), and a finding deferral that was already recorded stays recorded. Putting the
  file back at its path restores everything. For a long project, raise `cleanupPeriodDays` in Claude Code's settings
  before you start (its minimum is 1), and do not move the project to another machine between a feature's workshop and
  its specify approval.
- **`.specrew/authority/exhausted-turns.jsonl` is committed with your project, and each of its rows holds the full path
  of the host's conversation file**, which includes the name of your user folder. `specrew init` does not put the file
  in the ignore rules. Look at it before you push the project to a public repository.
- **The iteration closeout does not look at the review's verdict or at the retrospective.** The step that closes an
  iteration checks the hardening gate and the order of the steps. It does not refuse when `review.md` is not accepted
  or `retro.md` is missing. Check both before you approve a closeout.
- **A new conversation for the next feature is told there are two live sessions.** After you close the host and start
  the next feature in a new conversation, the boundary sync prints that 2 sessions are live in the project and records
  the crossing's owner as unknown. It was still printed about 50 minutes after the first session had ended. Nothing is
  blocked.
- **`specrew start` asks a question on the console when the feature's claim names another user or machine**
  ("Continue anyway? [y/N]"). Started with no console, it waits and does not return.
- **With the spec still as scaffolded, the specify step can refuse for line length** in text you did not write. Write
  the spec first.
- **A review record that carries the derived independent-review block fails the governance check in any clean
  checkout once the review sign-off is approved, CI included.** The block is derived from the review store, and the
  store is not committed. In the project itself the check passes with the block and fails without it ("review.md
  carries no derived independent-review block"), and its message says to paste the block. If your CI runs the
  governance check, that advice is wrong for you: leave the block out, and say in plain text what the record's
  independence rests on (the run, its outcome, the tree it reviewed). The check in the project then fails on that one
  item until the iteration is closed; on our walk the retrospective and closeout steps did not refuse over it. The
  check reads the review record only after the sign-off approval, so nothing warns before. Found on this release's
  own sign-off.
- **The line that ends a review is still refused in two states.** At a stop the crew raised with a question it is
  refused, because that stop has no review result of its own ("Specrew cannot find the saved result for this review
  round"). And when the last round reported a blocking finding it is refused, also after you deferred or dropped that
  finding by its typed line, because the line counts what the round reported. In both states, answer each open
  finding by its own line; the review sign-off is then offered with the ordinary approval or, when it refuses, with
  the partial sign-off line it prints. There is a shorter way out, walked on a real host in three states: run the
  review sign-off step directly. It names every finding still open and prints the partial sign-off line; type that
  line, then the ordinary approval, and no line per finding is asked for up to the retrospective. On this release's
  own sign-off, where the one open finding already had its line, the step printed the partial line, and that line
  and the ordinary approval were accepted.
- **Between writing the review record and the review sign-off, `specrew start` reports stale state when the record's
  `Overall Verdict` line is the bare word `accepted`** ("Late boundary sync mismatch: review.md is accepted ... but
  the recorded boundary is ... instead of review-signoff or later"). After the sign-off, the retrospective scaffold
  accepts only the bare word and stops on anything else ("review.md contains an invalid overall verdict"). If you
  start a session in that window, or a check of yours runs `specrew start` on the committed files, write the line as
  the word, a colon and a sentence until the sign-off, and change it to the bare word in the commit of the sign-off's
  records. Found on this release's own review.
- **At a review stop, each finding takes its own typed line, sent as its own message.** A stop answer is one line: a
  message with a line break in it is read as a reply of several lines and never as a deferral. Ten findings to defer are
  ten messages with sixteen-character ids; copy the ids from the terminal.
- **A line that defers, drops or fixes a finding is recorded only while a review stop is waiting.** Typed while the
  agent is still working, or queued behind its turn, it is not recorded, and the message says so. Type it again at the
  stop that lists the finding.
- **A stop the crew raises with a question lists the open findings and does not offer the lines that defer or drop
  one.** Both lines are accepted there when you type them in the form a review round's stop offers.
- **While a crew's question is unanswered, a typed reply that is no recognised line is stored as its answer**, also a
  reply you meant for something else. Nothing tells you when it is stored. The next review command or sign-off
  applies it, and prints "Your answer to the review stop was recorded:" with your words; that output goes to the
  agent, so ask the agent what was recorded. There is no command to withdraw a stored line. The answer closes the
  question and defers nothing. With the question closed, the next review command is no longer held by it and starts
  a round when one is due: a round is left in the allowance and the files have changed since the last round, and a
  review record written since then counts as a change.
- **In Claude Code, Specrew's turn-end hook is slow on a real project.** It took 26 to 48 seconds each time it ran, and
  it ran twice at more than half of the turn ends. Nothing is blocked; the turn ends late.
- **An older iteration that was accepted and never closed can stop every later review round.** By our reading of the
  code, not by a run: on a branch with no `origin` remote the governance check inside a review round judges the whole
  project, and such an iteration fails it when its review record names a review run that is gone or is no longer the
  newest. The round then ends before a reviewer starts, with `verification-command-failed:specrew-governance`. Closed
  iterations are left out of the check; one that was never closed is not.
- **The stop for work done after the last review counts a change to a build-configuration file as source**, even a
  one-line version pin.
- **A refused boundary sync can undo an edit saved at the moment it wrote its own lines.** New in beta45, a sync
  that is refused puts the iteration's `plan.md` and `state.md` back as they were, and leaves alone a file that
  something else changed while it ran. One case is not caught: if an editor or another program saves one of those
  two files in the instant in which the sync writes its lines into them, the sync takes that save for its own
  write, and the refusal puts the older content back over it. Do not save those two files while a boundary sync
  runs; if an edit is gone after a refused sync, make it again. Found by the review of this release; the fix is
  written and moves to the release after this one.
- **When the last review round finds nothing new and an earlier finding is still open, deferring or dropping that
  finding does not open the ordinary sign-off.** The sign-off applies your typed line and then refuses, because that
  round's result lists no finding of its own. The refusal offers the partial sign-off line: type it with your reason
  as its own message and run the sign-off again, with no commit in between. Found on this release's own review.

Unchanged from beta44:

- **In Claude Code, a review-stop line with an approval line below it in the same message is dropped without notice.**
  If one message holds a line that defers, drops or fixes a finding and, on another line, an approval line such as the
  one that resets the review allowance, Specrew records the approval and not the first line, and does not say so. On
  Codex and Copilot CLI such a message records nothing and you are told. Send each line alone in its own message. The
  fix was planned for this beta and has moved to the release after it.
- **The check that a stored review-stop line says what you typed does not see characters that display as nothing**,
  such as a soft hyphen or a zero-width space. A line whose finding id holds one names no finding and closes nothing.
  But if the stored record of that line were then edited to remove the character, with its hash recomputed, the check
  would pass it and the finding would close. Type the id, or copy it from the terminal. The fix was planned for this
  beta and has moved to the release after it.
- **Approvals on record are checked for the words you typed, not yet for the question they answered.** Beta44 makes the
  check fast and builds the part that finds which question a typed approval answered; using it for every recorded
  approval is planned before the stable release.
- **Specrew cannot yet prove which question a typed line was for.** What the line says is always read from your own
  words, but the record of the stop, round or lens it answers is an ordinary file in the project that an agent could
  change.
- **Grok Build (formerly Cursor) runs Specrew's Claude Code hooks and is recorded as Claude Code.** In a folder you have
  trusted, Grok Build runs a project's Claude Code hooks through its Claude compatibility, so Specrew records Grok turns as
  Claude Code turns, with a conversation file it cannot read. In a folder you have not trusted, Grok Build runs no project
  hooks, so no Specrew check runs at all. Support for Grok Build as its own host is planned before the stable release.
- **On a host that gives Specrew no conversation file, such as Copilot CLI, a recorded line cannot be compared with
  what you typed.** Specrew uses the record as stored and records it as unverified.
- **Notes written into an iteration's `plan.md` after its last review round make the review look out of date**, by
  design: the plan is part of what the review judged. Keep such notes in `state.md`, `drift-log.md` or the `quality/`
  folder; restoring `plan.md` to its reviewed content clears the change.
- **Templates are not delivered between two builds of the same version.** Every 0.40.0 beta has version 0.40.0, so
  `specrew update` compares the templates with themselves and delivers no changed or new template. The skills are not
  affected.
- **`specrew update` does not refresh a project's ignore rules.** Only `specrew init` writes them. Beta43's release
  notes list the lines a project's `.gitignore` should hold
  ([docs/release-notes-v0.40.0-beta43.md](https://github.com/alonf/specrew/blob/v0.40.0-beta43/docs/release-notes-v0.40.0-beta43.md));
  add the ones it lacks by hand.
- **Five agent folders stay in projects that have them**: `.squad/agents/data`, `laforge`, `picard`, `troi` and `worf`
  are Specrew's own team, no longer shipped and no longer updated. If you do not use them, you can delete them.
- **A review that runs longer than about two hours by the clock, sleep included, counts as no review.** Specrew
  measures the time from the reviewer's start, and nothing records when the reviewer finished. So a run that you close
  with `specrew review --reconcile-run` more than about two hours after its reviewer started, or after a restart,
  collects no review, even if the reviewer finished in time. So does one closed after the computer's clock was changed
  or, on Linux and macOS, after a sleep of more than a minute. Keep the computer awake during a review; if this
  happens, run the review again.
- **One restart is not noticed**: a restart during a review, followed by the computer's clock being set back by about
  as long as it had been running before. A review closed with `specrew review --reconcile-run` after that can be
  collected.
- **On Linux and macOS, do not let two Specrew versions write to the same project at the same time.** Beta43 and
  earlier still delete a lock file when they release it, so with one of them running beside a later version two writers
  can get in at once and one entry in a record such as `.squad/decisions.md` can be lost. Update every copy that works
  on the project, and close sessions that started before the update.
- **On Linux and macOS, small `.lock` files stay beside Specrew's records**, such as `.squad/decisions.md.lock`.
  Specrew's own checks leave them out. They need not be committed.
- **On Antigravity (experimental), Specrew may not record an approval you type, or may record it and then refuse to
  use it**, and one typed line that resets the review allowance can count twice. If this happens, continue the project
  in Claude Code, Codex or Copilot CLI.
- **`specrew start` cannot clear a stale session without a console.** Run it in a terminal to clear the stale
  references. Sessions opened normally, through the SessionStart hook, are not affected.

## Validated on

The 207 branch with iteration 2's fixes and this release's documentation on top.

- Each fix has its own tests, written to fail first, and its neighbours were run alone on Windows with the home hook
  files unchanged before and after; the fixes that handle paths, times or process starts were also run on Linux in WSL.
- The three CI workflows (Test, Specrew CI, Cross-Platform Validation, which covers Linux and macOS) run on every
  push, and all three are green on the head this release is cut from. The package is published only if the release
  check passes on the tagged commit.
- The lifecycle walk, the walk on the stored beta44 project and the walk with the conversation file moved run in CI on
  every push.
- **The walk on a real host**, on Claude Code on Windows with a scripted model and a scripted reviewer; no real model
  is called. The candidate is packed as the publisher packs it.
  - Walked on 28 Dec 2026, on the commit that first carries this label (`1b34100eb`): one feature through all nine
    stages, and the upgrade (the published beta44 takes a project to its feature closeout, the candidate's update
    runs on it, and a second feature goes through all nine stages).
  - Walked the same day, seven cases for this release's fixes, each red on the published beta44 with the product's
    own text and green on a candidate: the typed deferral east of UTC and the hardening deferral that opens the
    closeout on `1b34100eb`; the review that ends on the offered line after a major finding, the sign-off after a
    typed deferral, the hardening deferral that is recorded, the override that records nothing and the closed
    iteration named explicitly on an earlier commit of this branch (`73380a74f`). The files and each result are in
    `tests/real-host/cases/207/`.
  - Init without `gh`, by the walk driver's own test: green on `1b34100eb` on 28 Dec, and red on the published beta44
    in the earlier runs, where init stopped with "Missing required dependencies: gh". On Windows, started for Claude
    Code only; it shows that init ends well and that `.specrew` exists, not that a later stage works without `gh`.
  - Walked once more on the night of 28 to 29 Dec 2026, on the commit the second review round judged (`aa12c458f`):
    the candidate packed as the publisher packs it, Claude Code on Windows, a scripted model and a scripted reviewer.
    Green: one feature through all nine stages, init without `gh`, the upgrade from the published beta44, and eight
    cases (the seven above and `upgrade-from-beta44`).
  - Not green in that walk: the two remaining cases, `signoff-after-deferral-without-commit` and
    `signoff-applies-typed-deferrals`. Each held every turn and ended red at the governance check, by the case's own
    order of steps: it writes the review record before the later round. The same steps with the record brought up to
    date after the approval ended green as trials. The corrected cases are prepared for the release after this one.
  - No script that was walked changed afterwards: the pack of the commit that closes the iteration (`05d32bf16`) and
    the walked pack, 417 files each, differ in `CHANGELOG.md` and the build stamp only.
- **Codex and Copilot CLI are not walked on a real host in this release.** In the real-host walk their programs are
  stand-ins that refuse. What covers them is the lifecycle walk in CI, which runs Specrew's hook program in each host's
  order with records in that host's shape.
- The release check leaves out two `specrew start` test files, as it did for beta42 to beta44:
  `tests/integration/start-recovery-flow.tests.ps1`, for the known issue above (`specrew start` cannot clear a stale
  session without a console, 207 E67), and `tests/integration/start-command-non-interactive-first-run.tests.ps1`, whose
  own fixed 300-second limit on a whole `specrew start` run is crossed when the release check runs four test files at a
  time (207 E105). The second runs alone in CI on every push.

Not walked on a real host, with the test that stands for each: the governance check of a branch's changes on a closed
iteration (`tests/integration/validator-scope-closed-iterations.tests.ps1`); a review round after the conversation
file is gone (`tests/unit/review-launch-conversation-file-absent.tests.ps1` and
`tests/integration/lifecycle-walk-moved-conversation.tests.ps1`); the specify refusal's line on a second feature with
the spec written first (`tests/integration/lifecycle-walk-older-beta.tests.ps1`).
