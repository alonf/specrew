# Release notes - v0.40.0-beta43

**Theme**: the show-stopper fixes, continued. Beta43 is feature 207's first iteration after beta42. It closes the ways a
review could be made to look out of date by Specrew's own writes, and the ways an approval or a workshop answer could be
counted for something you did not give it to. It changes what governance accepts as your answer, not what it requires.

## Before anything else: install the module, then update each project

Beta43 changes both the module and the files Specrew keeps inside each project. Both halves must move together.

1. Install the module: `Install-Module Specrew -AllowPrerelease -RequiredVersion 0.40.0-beta43` (or
   `Update-Module Specrew -AllowPrerelease`).
2. In each project, commit or stash your work first, then run `specrew update`.

A project that skips step 2 keeps beta42's copies of Specrew's project scripts. Its next review is refused with
`review-engine-version-mismatch`, and the message names `specrew update`. Nothing is lost; run the update and try again.

What `specrew update` brings into the project, measured:

- Specrew's project scripts, including the review gate and validator fixes below.
- The changed skill texts (the design workshop and the boundary stop), on Claude Code, Cursor, Copilot and the shared
  `.agents` folder. The skill step compares content, so it delivers them even though beta42 and beta43 share the version
  number 0.40.0.

What it does not bring is listed under the known issues: templates, the ignore rules, and the removal of five agent
folders.

## What is fixed

### A finished review no longer looks out of date because of Specrew's own writes

- When an iteration moves to review, retro or closeout, Specrew writes the plan's `Status` line and its `Completed` date.
  That write made the finished review look out of date, so the sign-off and the later boundaries refused. The review
  gate now sets those two lines aside, and only those two. Any other change to `plan.md` still counts.
- A task deferred at the review is now read from `tasks-progress.yml`, so a deferral decided at sign-off no longer means
  editing `plan.md` after the last review round. A deferral written only in the plan still counts, and the decision behind
  it must still be on record.
- The governance check reads task status from `tasks-progress.yml` for every task id Specrew writes there (`D01`, `RV`
  and the like, not only `T001`). Before, a project with such ids was checked against nothing.
- The boundary preflight's task check asks only what every writer of `state.md` agrees on. An in-progress task belongs
  under In Progress, a done task in neither list, and a pending task in one of the two. When the two files disagree, the
  refusal names each task and gives the two lines to write in `state.md`.

### The design workshop: what you typed decides, not what a file says

- **`specify` needs your typed workshop answers, or the one line that skips the workshop**, whatever the workshop file
  says about its own age or shape. The line is `skip the design workshop`, typed as the whole message while a
  product-domain or agenda question is on screen. It is recorded for that feature only, and the product-domain questions
  are still asked.
- **This holds for a feature already approved past specify, too.** Beta42 believed the workshop file as it described
  itself. Now, when such a feature's specification is synced again, it is refused until its workshop answers or the
  skip line are typed; its approvals on record do not replace them. The refusal changes no file, does not move the
  recorded boundary, and does not block later boundaries. It says that nothing written is lost and what is still open.
- A workshop from beta2 or earlier is refused with the way on: Specrew moves the older file into a new folder inside the
  feature, and the workshop is held again. Nothing is lost.
- **A workshop answer is recorded only for the question that was on screen.** A workshop question now ends with a line
  for you and a marker for Specrew. Your reply is recorded only when the newest marked question before it is the open
  one; if not, the turn says why and that nothing is lost. One message answers one question. A question left open by an
  earlier version still works after the update. On Cursor and Antigravity this is not measured: answers are used, and
  the turn says they could not be checked.
- The workshop repair tool clears a question left open on a closed lens, and only that, without asking for an approval.

### Approvals

- **A boundary packet names its boundary in plain view.** It ends with a `Boundary: <from> -> <to>` line above Specrew's
  hidden marker. When the two name different boundaries, your approval is not recorded, you are told both names, and the
  agent is asked to show the packet again.
- Specrew keeps a shortcut so it does not re-read a long conversation at every turn. That shortcut could return an older
  approval where a newer message, such as a rejection, should have been read. It now refuses whenever another message
  could be read in its place, and the full read decides.

### Turn ends and the lint step

- **Sending the same text twice in quick succession** no longer gets the second turn's end refused. Specrew tells the
  two messages apart by the host's own identity of each message, where the host gives one, not by their words.
- **A turn's end is no longer refused because an earlier Stop removed the next turn's token.** The two steps now take
  turns. A lock left behind by a crashed process blocks nothing.
- **On a case-sensitive checkout, the lint step names exactly the files it repaired**, also when two changed files differ
  only in letter case, so a boundary no longer refuses over the lint step's own repair.
- On such a checkout, the checks of a closed iteration's records and of Specrew's project scripts now see a changed
  file even when another file's name differs from it only in letter case.

### Reviews

- The review stop, and the sign-off after it, name findings that were marked down to minor, not only blocking and major
  ones.
- On Linux and macOS, recovery after a crashed review round no longer stops a process group that is no longer the
  review's. Measured on a Mac.

### Setting up and updating projects

- **New projects no longer get Specrew's own development team and its history.** The seven agents a project uses get a
  neutral history.
- `specrew update` no longer stops when a template it changes is missing or empty in the project.
- A difference only in line endings no longer counts as an edit. On Windows, git rewrites files with CRLF, and Specrew
  took untouched templates and crew charters for edited ones. Managed blocks (charters, the squad agent prompt,
  `ceremonies.md`, `team.md`) are no longer rewritten only for their line endings.
- `specrew init` leaves git's line-ending settings alone when you have any. It sets them only when git has none, for
  that repository only, and says what it set.
- A crew charter that an earlier Specrew marked while it had both kinds of line endings, and that git rewrote since, can
  still be called edited. `specrew team resync <role>` clears it by returning the charter to Specrew's text. If you did
  edit that charter, check `git diff` or copy your edits first.
- The governance check really checks the newest drift entry. Before, a comment in the scaffold always satisfied it.

## Known open issues in beta43

- **Approvals on record are checked only for the words you typed.** Specrew checks that you typed an approval sentence,
  such as `approved for plan`. It does not check which boundary, feature or iteration the approval is filed under in
  `.specrew/start-context.json`. An agent that edits that file can make one approval count for another crossing. Beta42
  was the same. This is not fixed in beta43.
- **Notes written into an iteration's `plan.md` after its last review round make the review look out of date**, for
  example capacity lines or a round marked done. This is by design: the plan is part of what the review judged. Keep such
  notes in `state.md`, `drift-log.md` or the `quality/` folder; restoring `plan.md` to its reviewed content clears the
  change. Beta43 says this where it matters. The agent instructions for implementation and closeout tell an agent to
  leave `plan.md` as reviewed after the last round. When the plan has changed, Specrew's review messages call it a
  reviewed file, not product source, and give the same advice. The decision to reset the review allowance is still
  offered as before.
- **Templates are not delivered between two builds of the same version.** Every 0.40.0 beta has version 0.40.0, so
  `specrew update` from beta42 to beta43 compares the templates with themselves and delivers no changed or new template.
  The skills are not affected (see above).
- **`specrew update` does not refresh a project's ignore rules.** Only `specrew init` writes them, so a project set up
  earlier tracks review records it should not. Its `.gitignore` should hold all of these lines; add the ones it lacks by
  hand:

  ```text
  .specrew/version-check-cache.json
  .specrew/authority/
  .specrew/review/authority/
  .specrew/review/inline/
  .specrew/review/pending/
  .specrew/review/runs/
  .specrew/review/signoff-gate/
  .specrew/review/test-evidence/
  .specrew/review/round-approval/
  .specrew/review/allowance-reset/
  .specrew/review/coverage-disposition/
  .specrew/review/pause-decision/
  .specrew/review/stop-answer/
  ```

  Lines already present need no change. A file git already tracks stays tracked after its line is added, until you
  remove it from git yourself (`git rm --cached <path>` keeps the file on disk).

- **Five agent folders stay in projects that have them**: `.squad/agents/data`, `laforge`, `picard`, `troi` and `worf`
  are Specrew's own team, no longer shipped and no longer updated. The update says nothing about them. If you do not use
  them, you can delete them.
- **On Cursor and Antigravity (experimental), Specrew may not record an approval you type, or may record it and then
  refuse to use it.** If this happens, continue the project in Claude Code, Codex or Copilot CLI. One typed line that
  resets the review allowance can count twice there. Both were measured with simulated payloads; no real host was
  checked.
- **`specrew start` cannot clear a stale session without a console**. Run it in a terminal to clear the stale
  references. Sessions opened normally, through the SessionStart hook, are not affected.
- **The governance check warns `handoff-block-missing` at every boundary**, even when the packet was shown. The warning
  is noise and can be ignored.

## Validated on

The 207 branch with E172 and the closeout instruction as its last fixes and this release's documentation on top: each
fix's own tests and its neighbours run alone on Windows with the home hook files unchanged before and after, and the
three CI workflows (Test, Specrew CI, Cross-Platform Validation) green on every push. The release is that branch merged with the work that makes
CI faster. The package is published only if the release check passes on the tagged commit.

By the maintainer's decision, as for beta42, the release check leaves out two `specrew start` test files:

- `tests/integration/start-recovery-flow.tests.ps1`, for the known issue above: `specrew start` cannot clear a stale
  session without a console (207 E67).
- `tests/integration/start-command-non-interactive-first-run.tests.ps1`: its own fixed 300-second limit on a whole
  `specrew start` run is crossed when the release check runs four test files at a time (207 E105). The run takes about
  75 seconds on its own; no hang was found.
