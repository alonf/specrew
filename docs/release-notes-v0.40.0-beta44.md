# Release notes - v0.40.0-beta44

**Theme**: the show-stopper fixes, iteration 1 closed. Beta44 fixes what the first projects to update to beta43 ran
into and what this iteration's reviews found: in the review engine, at closeout, and in how a deferral is recorded. It
changes one thing in what governance requires: a deferral is the human's typed line, Specrew records it, and agents never
write that entry. A minor finding becomes a follow-up that needs no approval.

## Before anything else: install the module, then update each project

As for beta43, both halves must move together.

1. Install the module: `Install-Module Specrew -AllowPrerelease -RequiredVersion 0.40.0-beta44` (or
   `Update-Module Specrew -AllowPrerelease`).
2. In each project, commit or stash your work first, then run `specrew update`.

A project that skips step 2 keeps beta43's copies of Specrew's project scripts. Its next review is refused with
`review-engine-version-mismatch`, and the message names `specrew update`. Nothing is lost; run the update and try again.

What `specrew update` brings into the project:

- Specrew's project scripts, including the fixes below.
- The changed skill texts, on every host that has a skills folder. The skill step compares content, so it delivers them
  even though every 0.40.0 beta shares the version number.
- It also rewrites the project's copies of `scripts/internal/continuous-co-review/`, `scripts/internal/agent-tasks/`,
  `scripts/internal/atomic-write.ps1`, the `.squad/agents/*/charter.md` files and Specrew's block in
  `.github/agents/squad.agent.md`, so they show as changed after the update; commit them with it. None of those makes a
  finished review out of date.

What it does not bring is listed under the known issues: templates, the ignore rules, and the removal of five agent
folders.

## What is fixed

### Deferral: the human types it, and Specrew records it

- **You defer a task, a requirement or a hardening concern by typing its line**: `defer task <id> to <destination>`,
  `defer requirement <id> to <destination>` or `defer hardening <concern> to <destination>`. Specrew checks the item,
  records the decision in `.squad/decisions.md`, and tells you at your next message what it recorded, or why it refused
  and what the line looks like. A line it cannot confirm within 30 minutes is refused, and nothing is recorded. (207 E187)
- **A finding you defer at a review stop with `defer finding <id> to <destination>` now gets its entry in
  `.squad/decisions.md`**, so the review's Gap Ledger line for it passes the governance check. Before, the check asked for
  an entry that nothing in Specrew wrote. (207 E187)
- **Agents never write a deferral entry.** Specrew's general ledger helpers refuse one, and the instructions, the reviewer
  charter, the closeout guidance and the review template now say that the human types the line and Specrew records it.
  (207 E187)
- **A minor or note finding is a Gap Ledger follow-up with no approval**: `- <id> (minor|note): follow-up to <destination>`.
  A blocking or major finding listed that way is refused, and the refusal names the typed line. (207 E187)
- **A hardening concern you deferred no longer blocks closeout** when its approval names your recorded deferral with a
  destination. Before, an approved deferral could never close. (207 E187)
- **Deferring a minor finding now says why it cannot be deferred.** A minor finding is a follow-up: it never holds the
  review open, and the sign-off lists it as one. `specrew review --propose-defer` and a typed `defer finding` line now say
  so, with the finding's severity, instead of "not open in this review". An id that no finding in the review has is told
  so too, with what a finding id looks like (`finding-` and 16 hex characters); the sign-off listing names each one.
  (207 E184)
- **No free text can pass as a deferral entry.** Text with a line break, split over several lines, or holding an invisible
  character could still read as a deferral in `.squad/decisions.md`. The ledger writers refuse it, and the gates read each
  field from its own line only, character for character. (207 E210)
- **The same deferral line typed for another feature or iteration is recorded as its own decision.** Before, the second
  one was taken for a repeat of the first and not recorded. (207 E212)
- **Two writers no longer lose each other's entry in `.squad/decisions.md`.** The writer of deferral entries now waits for
  the same lock as every other writer. On Linux and macOS a lock file is no longer deleted when it is released, because
  deleting it could let two writers in at once. (207 E211)

### Review engine and rounds

- **A finished review is stored even after a long preflight.** The stored duration measures the reviewer's own run, not
  the checks before it, so a review that ran its full checks first is no longer refused at the end. (207 E192)
- **A review that ended before its reviewer started is stored**, with its real duration up to 24 hours; a time that
  cannot be measured is stored as 0 and marked as such. (207 E195)
- **On Windows, stopping a review's process holds that process from the check to the stop**, so a process number that
  Windows has given to another program in between is never stopped. (207 E193)
- **On macOS, the review ends its own process group before it exits**, and a later cleanup signals only a group it can
  prove is the review's. (207 E194)
- **On Linux and macOS, a process whose start time cannot be read is left alone**, not taken for the review's own ended
  process. (207 E196)
- **A line answering a review stop whose finding closed before its turn is left unused**, not counted as applied.
  (207 E206)
- **An unpadded iteration number, such as `--iteration 5`, names the iteration folder it means** (`005`). (207 E202)
- **A finished review with no new findings, which says an earlier finding is still open, is stored.** Before, it was
  refused as invalid and thrown away. (207 E214)
- **An earlier finding closes only on a clear answer.** When one review answers the same finding both resolved and still
  open, the finding stays open. An answer whose finding id does not match exactly closes nothing, and the review report
  lists it. (207 E214)
- **A review interrupted by the computer going to sleep ends with a stored result.** The run is closed as abandoned, with
  the reason, and is never counted as a pass. Before, it ended in an error and left the run open. Closing it later with
  `specrew review --reconcile-run <run-id>` follows the same rule. After a restart it collects no review; one case is not
  caught, and is listed under the known open issues. (207 E215)
- **What you type at a review stop is what counts, once, where Specrew can read the conversation.** The answer is read from
  your own words, never from a field stored beside them, and the stored record must say what your message said, word for
  word; characters that display as nothing are not yet compared (see the known open issues). One typed line is applied once: it cannot buy a second round allowance, override a line you typed later, or answer
  a later stop. Type a line again and it counts again. On a host that gives Specrew no conversation file, such as Copilot
  CLI, these checks cannot run; see the known open issues.
- **A typed line that was half applied when the session stopped is finished by the next review launch.** This covers
  `stop the review here` typed between stops, and a line you replaced with a newer one. You are not asked to type it again.
- **A reply that goes on past a deferral line is never taken as a deferral, and you are told.** Before, a deferral line
  followed by more lines could be recorded as a deferral to a destination that included those lines. In one case in Claude
  Code you are not told; see the known open issues.

### Closeout and records

- **Dating the plan's empty `Completed` line at closeout keeps a finished review current**, also when the line has no
  space after the colon. (207 E189)
- **The closeout seal and the architecture file the review scaffold writes count as records**, so writing them after the
  last round no longer makes the review out of date. (207 E190, E198)
- **Closeout is not offered while the hardening gate has an item the closeout check would refuse.** On an iteration that
  is already sealed, the refusal says how to record what is true and re-seal it with `specrew reseal`. (207 E191)
- **The retrospective accepts a task deferred at the review** with its recorded decision, by the same rule as the
  governance check. (207 E197)
- **The independence-block refusal says to paste the printed block exactly as printed**: that is the intended remedy.
  (207 E188)
- **The review's dependency report says "not scanned" for a package ecosystem it did not read or scan**, never a count of
  0, and says when the review did not run the project's tests itself. (207 E199)
- **A new review record lists the valid verdicts intact** (`pass`, `needs-work`, `blocked`, `deferred`). Before, part of
  the list was lost to escape characters. (207 E207)

### Approvals and boundaries

- **An approval is no longer read from an older message when a newer queued message shares its message id.** (207 E152)
- **After an iteration-closeout approval, later approvals no longer leave every boundary sync refused.** A crossing that
  later approvals passed is repaired by the next sync, which says so and names the old and new commits. (207 E201)
- **The coverage decision says what it covers**: the source as it stands, so the next source change asks again. The line
  you type is unchanged. (207 E200)
- **A boundary sync no longer stops on Specrew's own block in the Squad coordinator file.** Two rules in that block were
  written so that their nested lines read as a code block, and `.github/agents/squad.agent.md` failed Specrew's own
  Markdown check (MD046), which its repair step cannot fix. The block now passes, and the boundary's Markdown check skips
  that one file by its exact path: it is Squad's file with Specrew's block inside, and a repair would rewrite both. Every
  other agent file is still checked. (207 E182)
- **The governance check no longer warns `handoff-block-missing` at every boundary.** It read the recorded packets in a
  way that never saw them, so every boundary warned, even when the packet was shown. (207 E181)
- **An approval is no longer checked against an older question when the newer one was written with escaped characters or
  in another letter case.** Specrew checks that an approval was typed after the question it answers. A question stored
  with a character written as an escape could be passed over, and the approval checked against the one before. (207 E185)
- **An edited crossing record cannot open several boundaries at once.** When Specrew reads a waiting boundary as out of
  date, it now moves no further than one step past the last arrival you approved. (207 E213)
- **The approval-order check is fast on long conversations.** It tests each line of the conversation once before reading
  it, and reuses its answer while nothing it read has changed, so a long session no longer slows every boundary.

### CI and tests

These change how Specrew is tested, not what a project sees.

- The deterministic CI gate runs in four parts at once, and the honesty registry in three shards; a test checks that
  every suite runs exactly once and that the required check needs every part. The registry's price file names only
  suites and files on this branch.
- Every test script that CI runs in-process ends with `exit 0`, so its result is its own, not the last command's.
  (207 E204)
- The hook-output journal test counts distinct records, so a repeated write after a recovery is not read as a loss.
  (207 E203)

## Known open issues in beta44

- **Approvals on record are checked for the words you typed, not yet for the question they answered.** Beta44 makes the
  check fast and builds the part that finds which question a typed approval answered; using it for every recorded
  approval is planned before the stable release.
- **Grok Build (formerly Cursor) runs Specrew's Claude Code hooks and is recorded as Claude Code.** In a folder you have
  trusted, Grok Build runs a project's Claude Code hooks through its Claude compatibility, so Specrew records Grok turns as
  Claude Code turns, with a conversation file it cannot read. In a folder you have not trusted, Grok Build runs no project
  hooks, so no Specrew check runs at all. Support for Grok Build as its own host is planned before the stable release.
- **Notes written into an iteration's `plan.md` after its last review round make the review look out of date**, by
  design: the plan is part of what the review judged. Keep such notes in `state.md`, `drift-log.md` or the `quality/`
  folder; restoring `plan.md` to its reviewed content clears the change.
- **Templates are not delivered between two builds of the same version.** Every 0.40.0 beta has version 0.40.0, so
  `specrew update` compares the templates with themselves and delivers no changed or new template. The skills are not
  affected.
- **`specrew update` does not refresh a project's ignore rules.** Only `specrew init` writes them. Beta43's release notes
  list the lines a project's `.gitignore` should hold
  ([docs/release-notes-v0.40.0-beta43.md](https://github.com/alonf/specrew/blob/v0.40.0-beta43/docs/release-notes-v0.40.0-beta43.md));
  add the ones it lacks by hand.
- **Five agent folders stay in projects that have them**: `.squad/agents/data`, `laforge`, `picard`, `troi` and `worf`
  are Specrew's own team, no longer shipped and no longer updated. If you do not use them, you can delete them.
- **Specrew cannot yet prove which question a typed line was for.** What the line says is always read from your own words,
  but the record of the stop, round or lens it answers is an ordinary file in the project that an agent could change.
- **In Claude Code, a review-stop line with an approval line below it in the same message is dropped without notice.** If
  one message holds a line that defers, drops or fixes a finding and, on another line, an approval line such as the one
  that resets the review allowance, Specrew records the approval and not the first line, and does not say so. The order of
  the two lines makes no difference. On Codex and Copilot CLI such a message records nothing and you are told. This is
  unchanged from beta43. Send each line alone in its own message. A fix is planned for the next beta.
- **The check that a stored review-stop line says what you typed does not see characters that display as nothing**, such
  as a soft hyphen or a zero-width space. A line whose finding id holds one names no finding and closes nothing. But if the
  stored record of that line were then edited to remove the character, with its hash recomputed, the check would pass it
  and the finding would close. It takes both: such a typed line, and an edit of the record. Type the id, or copy it from
  the terminal. A fix is planned for the next beta.
- **After you defer every finding of a round by typed lines, the review sign-off step still refuses.** It asks for the
  partial sign-off line. Type it with your reason, as the whole message, and the sign-off goes through. Your deferrals
  stay recorded. A fix is planned for the next beta.
- **On a host that gives Specrew no conversation file, such as Copilot CLI, a recorded line cannot be compared with what
  you typed.** Specrew uses the record as stored and records it as unverified.
- **A review that runs longer than about two hours by the clock, sleep included, counts as no review.** Specrew measures
  the time from the reviewer's start, and nothing records when the reviewer finished. So a run that you close with
  `specrew review --reconcile-run` more than about two hours after its reviewer started, or after a restart, collects no
  review, even if the reviewer finished in time. So does one closed after the computer's clock was changed or, on Linux
  and macOS, after a sleep of more than a minute. Keep the computer awake during a review; if this happens, run the review
  again.
- **One restart is not noticed**: a restart during a review, followed by the computer's clock being set back by about as
  long as it had been running before. A review closed with `specrew review --reconcile-run` after that can be collected.
- **On Linux and macOS, do not let two Specrew versions write to the same project at the same time.** Beta43 and earlier
  still delete a lock file when they release it, so with one of them running beside beta44 two writers can get in at once
  and one entry in a record such as `.squad/decisions.md` can be lost. Update every copy that works on the project, and
  close sessions that started before the update.
- **On Linux and macOS, small `.lock` files stay beside Specrew's records**, such as `.squad/decisions.md.lock`. Specrew's
  own checks leave them out. They need not be committed.
- **On Antigravity (experimental), Specrew may not record an approval you type, or may record it and then refuse to use
  it**, and one typed line that resets the review allowance can count twice. If this happens, continue the project in
  Claude Code, Codex or Copilot CLI.
- **`specrew start` cannot clear a stale session without a console**. Run it in a terminal to clear the stale
  references. Sessions opened normally, through the SessionStart hook, are not affected.

## Still on beta43? The coordinator file's Markdown check

A project on beta43 whose boundary sync stops with an unfixable MD046 in `.github/agents/squad.agent.md` can append this
line at the very end of that file, after the end marker of Specrew's `specrew-governance` block, with a blank line before
it:

```text
<!-- markdownlint-disable-file MD046 -->
```

It is a Markdown change, so a finished review stays current, and the next `specrew update` keeps it: the update rewrites
only what is between Specrew's markers. Do not add a `.markdownlintignore` line for it instead: that file is not
Markdown, so adding it after a finished review makes the review look out of date. Once MD046 is silenced, expect the
boundary sync to repair Squad's own formatting in that file; commit those changes on their own. Updating to beta44 fixes
the cause; the line can stay or go after the update.

## Validated on

The 207 branch with its last review fixes and this release's documentation on top: each fix's own tests, written to fail
first, and its neighbours run alone on Windows with the home hook files unchanged before and after, Linux runs in WSL for
the fixes that handle paths, and the three CI workflows (Test, Specrew CI, Cross-Platform Validation, which covers Linux
and macOS) green on every push, the last of them on the head this release is cut from. The package is published only if
the release check passes on the tagged commit.

By the maintainer's decision, as for beta42 and beta43, the release check leaves out two `specrew start` test files:

- `tests/integration/start-recovery-flow.tests.ps1`, for the known issue above: `specrew start` cannot clear a stale
  session without a console (207 E67).
- `tests/integration/start-command-non-interactive-first-run.tests.ps1`: its own fixed 300-second limit on a whole
  `specrew start` run is crossed when the release check runs four test files at a time (207 E105).
