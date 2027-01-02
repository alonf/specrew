# Release notes - v0.40.0-beta46

**Theme**: a review that ends, and typed lines that arrive. In beta45 each fix after a review round asked for another
round, and a finding you had already decided could come back. Beta46 lets you say whether an iteration comes before a
release; when it does not, the crew's recorded fixes no longer force another round, and you are always shown what no
reviewer saw. Long conversations cost far less at the end of a turn. There is one new refusal, named below.

## Before anything else: install the module, then update each project

As for beta45, both halves must move together.

1. Install the module: `Install-Module Specrew -AllowPrerelease -RequiredVersion 0.40.0-beta46` (or `Update-Module
   Specrew -AllowPrerelease`).
2. In each project, commit or stash your work first, then run `specrew update`, and commit what it changed. If a
   review is waiting for your answer, answer it and let the crew apply the answer before you run `specrew update`.

A project that skips step 2 keeps beta45's copies of Specrew's project scripts and its old hook command. Its next
review is refused with `review-engine-version-mismatch`, and the message names `specrew update`. Nothing is lost; run
the update and try again. The first turn after the update in a long conversation can still be slow: Specrew reads the
conversation once in full and stores what it checked.

## If beta45 stopped you

- **The plan step of your second iteration was refused, and the message told the agent to correct the files of the
  closed first iteration.** Do not edit the closed iteration. After the update, run the plan step again. (207 FR-115)
- **A review round found nothing new, you deferred or dropped the earlier finding, and the ordinary sign-off was still
  refused.** After the update it opens. (207 FR-095)
- **You typed a deferral in a very long conversation and nothing was recorded.** After the update Specrew says when it
  could not check a line yet and tries again; after three tries it says that nothing was deferred and how to do it.
  Type the line again. (207 FR-109, FR-110)
- **You typed "approved for before-implement" in a new conversation and it was not recorded**, while an earlier
  conversation of the project was very long. After the update, type it again. (207 FR-116)
- **A workshop answer was refused as not typed by you**, because it ended in a blank or an empty line. After the
  update the answer you already typed is accepted. (207 FR-114)
- **The governance check failed in CI on a review record with the derived independent-review block.** After the
  update, leave the block in. (207 FR-081)

## What is changed

- **You choose whether an iteration comes before a release.** The iteration's plan says it in one line, `**Before a
  Release**: yes` or `no`, and the plan approval shows it. For iteration 002 and later the line comes by itself after
  the update. Specrew writes `yes` unless the feature's plan says `no` for that iteration; to change it, tell the
  agent before you approve the plan. A plan without the line counts as yes, which is how beta45 behaves. **Choose `no`
  only when nothing is released from that iteration**: fixes made after its last round are then not reviewed until the
  next review. Iteration 001 is the exception: its line stands in the feature's plan, as `**Before a Release
  (iteration 001)**: yes` or `no`, and `specrew update` does not bring that plan's new template (see "Templates are
  not delivered" in the known open issues). In a project made before beta46, add the line by hand when you want `no`.
  (207 FR-082)
- **Not before a release, a fix made after the last review round no longer forces another round.** The crew records
  which commit fixed a finding (`specrew review --record-fix <finding-id> --commit <commit>`), and the ordinary
  sign-off opens, also for a blocking finding. Specrew checks that the commit is in the branch and touches the place
  the finding names; it does not judge the fix. (207 FR-083, FR-084)
- **What no reviewer saw is always named.** The sign-off packet, its listing, the review record and the retro name
  each such fix as "fixed by the crew, not reviewed", with the product files changed since the round. (207 FR-085)
- **Before a release nothing gets easier**: a product change after the last round still asks for another round. (207
  FR-086)
- **One new refusal.** While a fix is unreviewed, the feature closeout and the ordinary sign-off of an iteration
  before a release are refused. The refusal names the fixes and the way out, a review round. Your typed partial
  sign-off still works before a release, and its packet says that the fixes were not reviewed. (207 FR-088)
- **A finding you deferred or dropped stays decided.** The reviewer is told about it. Reported again by its id on
  unchanged files, it stays closed and is shown as "reported again; decided earlier". It opens again when a file at
  its place changed, or at a higher severity. (207 FR-091 to FR-094)
- **Without an iteration number, the plan step's design-analysis check reads the newest iteration's design analysis.**
  It read the first iteration's. A second iteration whose own analysis is missing is refused, and the refusal names
  the iteration and the file. With the number this was so before. (207 FR-115)

## What is fixed

### Review

- **A last round with nothing new ends the review** with the ordinary sign-off, once each older finding is deferred or
  dropped. (207 FR-095)
- **The next iteration's review starts with the unreviewed fixes** and knows what you deferred or dropped. A fix found
  wrong becomes an open finding there. (207 FR-089, FR-090)
- **The sign-off packet and the retro name every finding left behind**, with where each deferred one went, and say
  when a sign-off is partial. (207 FR-096)
- **The review command ends with success when it only applied your typed lines.** (207 FR-100)
- **A review record with the derived independent-review block passes the governance check in a clean checkout, CI
  included.** Where there is no review store to compare with, the check says in a warning that the block was not
  recomputed. A block edited by hand is therefore refused only where the store exists. (207 FR-081)

### Lines and answers you type

- **A typed deferral is acknowledged at once.** On Claude Code the result is shown to you directly, and a line that
  was written no longer makes the agent answer a second time. (207 FR-102)
- **A typed deferral in a very long conversation is no longer lost without a word.** (207 FR-109, FR-110)
- **The approval of the implementation no longer waits for an earlier, very long conversation.** In a downstream project
  with an earlier conversation of about 130 MB it ran out of time and was not recorded; whether that happens depends on
  the machine. Measured here with 100 MB, one run each: 25 seconds before, 8 now. (207 FR-116)
- **A workshop answer with a blank or an empty line at its end is accepted.** (207 FR-114)

### The end of a turn

- **Long conversations no longer run into the time limit on most turns.** Measured on one test project being built,
  with a 100 MB conversation, one run each, on Claude Code: about 47 seconds on beta45, where the check was cut off at
  its limit every time; 16 to 20 seconds now, complete. (207 FR-104 to FR-108, FR-113)
- **Specrew records how long each part of its hook took**, as ids and numbers only, in
  `.specrew/runtime/hook-timings.jsonl`. (207 FR-103)
- **A session start warns in one line when the project's hook settings are too old** and names `specrew update`. (207
  FR-112)

### Steps and records

- **The plan step of a second iteration works after the first was closed**, also when the command names no iteration.
  A step synced over a closed iteration says that its files stay as they are, and how to go on. (207 FR-115)
- **When a boundary step is refused, only the step's own writes are undone.** An edit you saved meanwhile stays. (207
  FR-060)

### Tests

- **The four new test files for the rules of a review that ends run on Linux on every push.** Cases made for Windows
  are skipped there. The walks on a real host do not run in CI.

## Known open issues in beta46

New in this list:

- **A crew that says nothing about an unreviewed fix is not stopped** when it suggests the partial sign-off line
  without trying the ordinary sign-off first. The packet of the partial sign-off names the fix; read it before you
  type the line.
- **A beta can be released while its feature is open**, so by your own partial sign-off a fix that nobody reviewed can
  reach a release. The feature closeout is refused until a review round has answered it.
- **A finding you decided cannot be opened again by a command.** It opens when the reviewer reports it again after a
  change, or at a higher severity.
- **An unrelated edit in the same file opens a decided finding again** when the reviewer reports it again. The
  comparison is by file, not by line.
- **A finding whose place names no file in the project** can have a fix recorded that Specrew cannot check. It is
  shown as claimed by the crew.
- **The reviewer order in a plan can name a reviewer you never authorized for the project.** Your approval of the
  implementation is then the only consent, and a launch that names a reviewer on the command line has the same gap.
  The reviewer gets the project's code: read the names under `host_order` in the plan's review budget before you
  approve.
- **A reviewer that cannot be started is never passed over.** Specrew goes on to the next reviewer in the order only
  after one has run and brought back no complete review, twice in a row by default. One that cannot be started, for
  example because it is not installed, stays first. And a plan without a reviewer order has only one. Name an order
  with at least two reviewers, each ready on your machine, in the plan's review budget (`host_order: [codex,
  copilot]`) before you approve the implementation; the approval fixes the order for that iteration.
- **A review by the same kind of agent that wrote the code can open the sign-off without a label that says so.** Name
  reviewers other than the agent that writes the code.
- **The end of a turn can still be cut off at its time limit** the first time a very long conversation is read, and in
  conversations much larger than 100 MB.
- **An approval of the implementation can still be lost to a very long earlier conversation when the project's step
  record is out of date**, that is, when it still names a closed iteration. You see that the approval is not recorded,
  and the hook reports that it ran out of time. Typing it again in the same conversation can fail the same way.
- **In an open design workshop, a turn end can run out of time when the earlier answers are in a very long
  conversation.** At 133 MB it took 29 of 45 seconds here; a slower machine can need more. The hook then reports that it
  ran out of time, or your next typed answer is not recorded. A repeat in the same conversation can fail the same way.

Unchanged from beta45 or earlier:

- **When the conversation file of a feature's design workshop is gone before that feature's specify step is approved,
  the workshop's records stop counting.** Claude Code deletes a conversation's file by itself once it is older than
  its `cleanupPeriodDays` setting, which is 30 days by default (it keeps a session you started or last continued in
  the desktop app at any age). Moving the project to another machine, or cleaning the host's folder, loses the file
  too. So this is met by a feature whose workshop was held longer ago than that period, in a conversation not used
  since, and which is not yet past its specify approval. A workshop you skipped or answered then reads as open again,
  and typing the skip again does not close it. Once the specify step is approved, only the turn-end check still reads
  those records, and only until the work is in an iteration: until then it can hold a turn end up to three times
  before it lets it pass. A later feature is not affected, because its answers are typed in its own conversation. A
  review round starts all the same, and a finding deferral that was already recorded stays recorded. Putting the file
  back at its path restores everything. For a long project, raise `cleanupPeriodDays` in Claude Code's settings before
  you start (its minimum is 1), and do not move the project to another machine between a feature's workshop and its
  specify approval.
- **`.specrew/authority/exhausted-turns.jsonl` is committed with your project, and each of its rows holds the full
  path of the host's conversation file**, which includes the name of your user folder. `specrew init` does not put the
  file in the ignore rules. Look at it before you push the project to a public repository.
- **The iteration closeout does not look at the review's verdict or at the retrospective.** The step that closes an
  iteration checks the hardening gate and the order of the steps. It does not refuse when `review.md` is not accepted
  or `retro.md` is missing. Check both before you approve a closeout.
- **A new conversation for the next feature is told there are two live sessions.** After you close the host and start
  the next feature in a new conversation, the boundary sync prints that 2 sessions are live in the project and records
  the crossing's owner as unknown. It was still printed about 50 minutes after the first session had ended. Nothing is
  blocked.
- **`specrew start` asks a question on the console when the feature's claim names another user or machine** ("Continue
  anyway? [y/N]"). Started with no console, it waits and does not return.
- **With the spec still as scaffolded, the specify step can refuse for line length** in text you did not write. Write
  the spec first.
- **The line that ends a review is still refused in two states.** At a stop the crew raised with a question it is
  refused, because that stop has no review result of its own ("Specrew cannot find the saved result for this review
  round"). And when the last round reported a blocking finding it is refused, also after you deferred or dropped that
  finding by its typed line, because the line counts what the round reported. (When the crew recorded a fix for every
  open finding and the iteration is not before a release, the refusal says that the ordinary review sign-off opens; go
  on with that.) In both states, answer each open finding by its own line; the review sign-off is then offered with
  the ordinary approval or, when it refuses, with the partial sign-off line it prints. There is a shorter way out,
  walked on a real host in three states: run the review sign-off step directly. It names every finding still open and
  prints the partial sign-off line; type that line, then the ordinary approval, and no line per finding is asked for
  up to the retrospective. On beta45's own sign-off, where the one open finding already had its line, the step printed
  the partial line, and that line and the ordinary approval were accepted.
- **Between writing the review record and the review sign-off, `specrew start` reports stale state when the record's
  `Overall Verdict` line is the bare word `accepted`** ("Late boundary sync mismatch: review.md is accepted ... but
  the recorded boundary is ... instead of review-signoff or later"). After the sign-off, the retrospective scaffold
  accepts only the bare word and stops on anything else ("review.md contains an invalid overall verdict"). If you
  start a session in that window, or a check of yours runs `specrew start` on the committed files, write the line as
  the word, a colon and a sentence until the sign-off, and change it to the bare word in the commit of the sign-off's
  records. Found on beta45's own review.
- **When another review round runs after the review record was written, the record's independent-review block is out
  of date.** The sign-off does not say so. The governance check refuses the record after the sign-off and prints the
  right block. Let the crew replace the block with the printed one, exactly as it is, and commit the record. beta45
  does the same.
- **At a review stop, each finding takes its own typed line, sent as its own message.** A stop answer is one line: a
  message with a line break in it is read as a reply of several lines and never as a deferral. Ten findings to defer
  are ten messages with sixteen-character ids; copy the ids from the terminal.
- **A line that defers, drops or fixes a finding is recorded only while a review stop is waiting.** Typed while the
  agent is still working, or queued behind its turn, it is not recorded, and the message says so. Type it again at the
  stop that lists the finding.
- **A stop the crew raises with a question lists the open findings and does not offer the lines that defer or drop
  one.** Both lines are accepted there when you type them in the form a review round's stop offers.
- **While a crew's question is unanswered, a typed reply that is no recognised line is stored as its answer**, also a
  reply you meant for something else. Nothing tells you when it is stored. The next review command or sign-off applies
  it, and prints "Your answer to the review stop was recorded:" with your words; that output goes to the agent, so ask
  the agent what was recorded. There is no command to withdraw a stored line. The answer closes the question and
  defers nothing. With the question closed, the next review command is no longer held by it and starts a round when
  one is due: a round is left in the allowance and the files have changed since the last round, and a review record
  written since then counts as a change.
- **An older iteration that was accepted and never closed can stop every later review round.** By our reading of the
  code, not by a run: on a branch with no `origin` remote the governance check inside a review round judges the whole
  project, and such an iteration fails it when its review record names a review run that is gone or is no longer the
  newest. The round then ends before a reviewer starts, with `verification-command-failed:specrew-governance`. Closed
  iterations are left out of the check; one that was never closed is not.
- **The stop for work done after the last review counts a change to a build-configuration file as source**, even a
  one-line version pin.
- **In Claude Code, a review-stop line with an approval line below it in the same message is dropped without notice.**
  If one message holds a line that defers, drops or fixes a finding and, on another line, an approval line such as the
  one that resets the review allowance, Specrew records the approval and not the first line, and does not say so. On
  Codex and Copilot CLI such a message records nothing and you are told. Send each line alone in its own message. It
  is not fixed in this beta.
- **The check that a stored review-stop line says what you typed does not see characters that display as nothing**,
  such as a soft hyphen or a zero-width space. A line whose finding id holds one names no finding and closes nothing.
  But if the stored record of that line were then edited to remove the character, with its hash recomputed, the check
  would pass it and the finding would close. Type the id, or copy it from the terminal. It is not fixed in this beta.
- **Approvals on record are checked for the words you typed, not yet for the question they answered.** Beta44 makes
  the check fast and builds the part that finds which question a typed approval answered; using it for every recorded
  approval is planned before the stable release.
- **Specrew cannot yet prove which question a typed line was for.** What the line says is always read from your own
  words, but the record of the stop, round or lens it answers is an ordinary file in the project that an agent could
  change.
- **Grok Build (formerly Cursor) runs Specrew's Claude Code hooks and is recorded as Claude Code.** In a folder you
  have trusted, Grok Build runs a project's Claude Code hooks through its Claude compatibility, so Specrew records
  Grok turns as Claude Code turns, with a conversation file it cannot read. In a folder you have not trusted, Grok
  Build runs no project hooks, so no Specrew check runs at all. Support for Grok Build as its own host is planned
  before the stable release.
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
  earlier still delete a lock file when they release it, so with one of them running beside a later version two
  writers can get in at once and one entry in a record such as `.squad/decisions.md` can be lost. Update every copy
  that works on the project, and close sessions that started before the update.
- **On Linux and macOS, small `.lock` files stay beside Specrew's records**, such as `.squad/decisions.md.lock`.
  Specrew's own checks leave them out. They need not be committed.
- **On Antigravity (experimental), Specrew may not record an approval you type, or may record it and then refuse to
  use it**, and one typed line that resets the review allowance can count twice. If this happens, continue the project
  in Claude Code, Codex or Copilot CLI.
- **`specrew start` cannot clear a stale session without a console.** Run it in a terminal to clear the stale
  references. Sessions opened normally, through the SessionStart hook, are not affected.

## Validated on

The 207 branch with iteration 3's fixes and this release's documentation on top.

- Each fix has its own tests, written to fail first, and its neighbours were run on Windows with the home hook files
  unchanged before and after. What CI runs on Linux for the changed files was also run on Linux in WSL.
- The three CI workflows (Test, Specrew CI, Cross-Platform Validation, which covers Linux and macOS) run on every
  push. The package is published only if the release check passes on the tagged commit.
- **The walk on a real host**, on Claude Code on Windows with a scripted agent and a scripted reviewer; no real model
  is called, so it shows what Specrew does and not how a real agent or reviewer judges.
  - On `a00edbf36`, 2 Jan 2027: a fix made after the last round of an iteration that is not before a release, from the
    recorded fix to the ordinary sign-off; then that fix in the next iteration's review, with the plan step of the
    second iteration after the first was closed.
  - On `77e7097ba`, 31 Dec 2026: a last round with nothing new, ended by the ordinary sign-off.
  - On `434bb9a95`, 31 Dec 2026: a typed deferral recorded in its own turn, and the update of a project from the
    published beta45.
  - The files and each result are in `tests/real-host/cases/207/`.
- **Not walked on a real host, covered by tests**: the refusals before a release, a decided finding that is reported
  again, a carried fix that is found wrong, a typed deferral in a very long conversation, a workshop answer that ends
  in a blank.
- **Codex and Copilot CLI are not walked on a real host in this release.** What covers them is the lifecycle walk in
  CI, which runs Specrew's hook program in each host's order with records in that host's shape.
- The release check leaves out two `specrew start` test files, as it did for beta42 to beta45:
  `tests/integration/start-recovery-flow.tests.ps1`, for the known issue above (`specrew start` cannot clear a stale
  session without a console, 207 E67), and `tests/integration/start-command-non-interactive-first-run.tests.ps1`,
  whose own fixed 300-second limit on a whole `specrew start` run is crossed when the release check runs four test
  files at a time (207 E105). The second runs alone in CI on every push.
