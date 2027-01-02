# Changelog

Retroactive alpha release history for shipped Specrew features. `.specrew\config.yml`
is the canonical source for the active version; this file records the feature
baseline that each release number represents.

## [0.40.0-beta46] - unreleased

Feature 207, the show-stopper fixes, iteration 3, after beta45: a review that ends, and typed lines that arrive.
**BETA** - this prerelease is not a stable promotion. The full notes, including what to do if beta45 stopped you and the
known open issues, are in
[docs/release-notes-v0.40.0-beta46.md](https://github.com/alonf/specrew/blob/v0.40.0-beta46/docs/release-notes-v0.40.0-beta46.md).

### Install the module, then update each project

Install `0.40.0-beta46`, then in each project commit or stash your work, run `specrew update`, and commit what it
changed. A project that skips the update has its next review refused with `review-engine-version-mismatch` until it runs
it, and keeps the old hook command.

### Changed

- **A plan says whether its iteration comes before a release.** When it says no, a fix the crew records after the last
  review round no longer forces another round. A plan that does not say counts as yes, as in beta45. (207 FR-082 to FR-084)
- **What no reviewer saw is always named**: in the sign-off packet, its listing, the review record and the retro.
  (207 FR-085)
- **One new refusal**: while such a fix is unreviewed, the feature closeout and the ordinary sign-off of an iteration
  before a release are refused. (207 FR-088)
- **A finding you deferred or dropped stays decided** on unchanged files, and is shown as reported again. (207 FR-091 to
  FR-094)
- **Without an iteration number, the plan step's design-analysis check reads the newest iteration.** (207 FR-115)

### Fixed

#### Review

- **A last round with nothing new ends the review** with the ordinary sign-off. (207 FR-095)
- **The next iteration's review starts with the unreviewed fixes.** (207 FR-089, FR-090)
- **The sign-off packet and the retro name every finding left behind.** (207 FR-096)
- **The review command ends with success when it only applied your typed lines.** (207 FR-100)
- **A review record with the derived independent-review block passes the governance check in a clean checkout.**
  (207 FR-081)

#### Typed lines and the end of a turn

- **A typed deferral is acknowledged at once**, and in a very long conversation it is no longer lost without a word.
  (207 FR-102, FR-109, FR-110)
- **The approval of the implementation no longer waits for an earlier, very long conversation.** (207 FR-116)
- **A workshop answer with a blank or an empty line at its end is accepted.** (207 FR-114)
- **The turn-end check of a long conversation is much faster**, and each part's time is recorded. (207 FR-103 to FR-108,
  FR-113)
- **A session start warns when the project's hook settings are too old.** (207 FR-112)

#### Steps and records

- **The plan step of a second iteration works after the first was closed.** (207 FR-115)
- **A refused boundary step undoes only its own writes.** (207 FR-060)

## [0.40.0-beta45] - 2026-12-30

Feature 207, the show-stopper fixes, iteration 2, after beta44: what beta44 met on real projects. **BETA** - this
prerelease is not a stable promotion. The full notes, including what to do if beta44 stopped you and the known open
issues, are in
[docs/release-notes-v0.40.0-beta45.md](https://github.com/alonf/specrew/blob/v0.40.0-beta45/docs/release-notes-v0.40.0-beta45.md).

### Install the module, then update each project

Install `0.40.0-beta45`, then in each project commit or stash your work, run `specrew update`, and commit what it
changed. A project that skips the update has its next review refused with `review-engine-version-mismatch` until it
runs it. Right after a feature closeout a project has uncommitted record files that Specrew wrote; commit them first.
The update prints advisory lines about files that Squad and Spec Kit own; nothing needs doing.

### Changed

- **A review round starts even when the conversation in which you approved the implementation is no longer on the
  machine.** The approval is recorded as one Specrew could not confirm, and `specrew status` says so. An agent that
  forged such a record could get review rounds run; it could not cross any step. (207 FR-076)
- **The review command's `override-block` choice records nothing for a review of an iteration.** Findings are accepted,
  deferred or dropped only by the lines you type at the review stop. (207 E218)
- **A governance check leaves closed iterations out in every scope**; `-IncludeClosed` judges them too. (207 D-5)
- **`specrew init` treats the GitHub command-line tool as optional.** (207 FR-073)
- **Every time Specrew stores, reads back or compares is UTC.** (207 FR-070)

### Fixed

#### Typed lines and time zones

- **A typed deferral of a task, a requirement or a hardening concern is recorded in every time zone.** East of UTC it
  was refused at once with "the human did not type this line". (207 E221)
- **The hook health record's "recovered" line stores its first-seen time in UTC.** (207 FR-070)

#### Review

- **A review of an approved iteration starts when the step record still names the iteration before it**; the review
  budget is recorded on the iteration the work is in, and a refused boundary sync leaves `plan.md` and `state.md` as
  they were. (207 E220)
- **The line a review stop offers for ending the review is accepted when the round found a major finding.** After
  it, the review sign-off opens with the ordinary approval. Two states still refuse the line (see the known open
  issues). (207 E219)
- **The review sign-off is offered once every open finding of the last round is deferred by your typed lines**, except
  when that round found nothing new (see the known open issues), and the preflight-only run of the sign-off sync
  reports what the real run will. (207 E216)
- **The review sign-off applies the lines you typed at the review stop**; before, only a review command did. A
  question the crew asked you about the findings counts as answered, for the sign-off, once your lines leave no
  blocking or major finding open. (207 FR-078)
- **A review stop says what applies a typed line**: the next review command or the sign-off. (207 FR-077)

#### Closeout and records

- **The line the closeout offers for deferring a hardening concern is accepted**, and the governance check then asks
  for no approval reference on the gate's header. (207 D-8, D-10)
- **A governance check no longer fails on a closed iteration's records.** (207 D-5)
- **A deferral decision that names several requirements satisfies the Gap Ledger line of each.** (207 D-1)
- **A gap the review found in a requirement whose tasks are done can be deferred**: the typed requirement deferral is
  accepted, and a Gap Ledger line that names a requirement and a finding is satisfied by your deferral of either.
  (207 FR-079, FR-080)
- **The retro step leaves no `.pending` draft beside an accepted review artifact**, and a draft is not counted as
  changed source. (207 D-6)
- **The governance check no longer fails an iteration for a missing phase line or iteration status line in
  `state.md`.** (207 FR-072)
- **The closeout guidance no longer tells the agent to write `Iteration Status: complete`**; Specrew writes it.
  (207 FR-071)
- **The drift log that Specrew scaffolds for an iteration names no person.** (207 FR-075)

#### Init and a second feature

- **`specrew init` no longer stops when `gh` is not installed.** (207 FR-073)
- **On a second feature, the line the specify refusal offers works when the spec is already written.** (207 FR-074)

#### Tests

- **One feature is walked through the whole lifecycle on every push**, on Windows and Linux, east and west of UTC,
  with a case for each refusal fixed in this release.
- **A project as beta44 left it is stored in the repository, and a second feature is walked on it on every push.**

## [0.40.0-beta44] - 2026-12-25

Feature 207, the show-stopper fixes, iteration 1, after beta43. **BETA** - this prerelease is not a stable promotion. The
full notes, including the known open issues, are in
[docs/release-notes-v0.40.0-beta44.md](https://github.com/alonf/specrew/blob/v0.40.0-beta44/docs/release-notes-v0.40.0-beta44.md).

### Install the module, then update each project

Install `0.40.0-beta44`, then in each project commit or stash your work and run `specrew update`. A project that skips
the update has its next review refused with `review-engine-version-mismatch` until it runs it. The update also rewrites
the project's copies of Specrew's review and agent-task scripts, `scripts/internal/atomic-write.ps1`, the crew charters
and Specrew's block in `.github/agents/squad.agent.md`; commit them with it. None of those makes a finished review out of
date.

### Changed

- **A deferral is the human's typed line, Specrew records it, and agents never write that entry.** A minor finding is a
  Gap Ledger follow-up with no approval.

### Fixed

#### Deferral

- **A task, a requirement or a hardening concern is deferred by typing its line**: `defer task <id> to <destination>`,
  `defer requirement <id> to <destination>` or `defer hardening <concern> to <destination>`. Specrew records the decision
  and says what it recorded, or why it refused, at your next message. (207 E187)
- **A finding deferred at a review stop with `defer finding <id> to <destination>` gets its entry in
  `.squad/decisions.md`**, so its Gap Ledger line passes the governance check. (207 E187)
- **Agents never write a deferral entry**: the general ledger helpers refuse one, and the instructions, charters and
  review template say so. (207 E187)
- **A minor or note finding is a follow-up**, `- <id> (minor|note): follow-up to <destination>`, with no approval; a
  blocking or major one listed that way is refused. (207 E187)
- **A hardening concern the human deferred no longer blocks closeout** when its approval names the recorded deferral.
  (207 E187)
- **Deferring a minor finding says it is a follow-up** that never holds the review open, with its severity; an unknown
  finding id is told so, with the id's shape. (207 E184)
- **No free text can pass as a deferral entry** in `.squad/decisions.md`, by a line break or an invisible character.
  (207 E210)
- **The same deferral line typed for another feature or iteration is recorded as its own decision.** (207 E212)
- **Two writers no longer lose each other's entry in `.squad/decisions.md`**; on Linux and macOS lock files now stay.
  (207 E211)

#### Review engine and rounds

- **A finished review is stored even after a long preflight**: the stored duration measures the reviewer's run.
  (207 E192)
- **A review that ended before its reviewer started is stored**, up to 24 hours; an unmeasurable time is stored as 0,
  marked. (207 E195)
- **Stopping a review's process never stops another program** that took its number: on Windows the process is held from
  check to stop (207 E193); on macOS only a group proven to be the review's is signalled (207 E194); on Linux and macOS a
  process with an unreadable start time is left alone (207 E196).
- **A stop answer whose finding closed before its turn is left unused.** (207 E206)
- **`--iteration 5` names the folder `005`.** (207 E202)
- **A finished review with no new findings and an earlier one still open is stored**, not thrown away. (207 E214)
- **An earlier finding closes only on a clear answer**: conflicting answers keep it open, and an answer with an unknown
  finding id closes nothing and is listed in the report. (207 E214)
- **A review interrupted by the computer going to sleep ends with a stored result**, never a pass, also when it is closed
  later with `--reconcile-run`. After a restart it collects no review; the one case not caught is in the known open
  issues. (207 E215)
- **What you type at a review stop is read from your own words and applied once**, on a host whose conversation Specrew
  can read: an edited record can neither change what the line says nor use it a second time. Which stop a line answers is
  not yet proven, on Copilot CLI the record is used as stored, and characters that display as nothing are not yet
  compared; all three are in the known open issues.
- **A typed line that was half applied when the session stopped is finished by the next review launch**, and you are not
  asked for it again.
- **A reply that goes on past a deferral line is never taken as a deferral, and you are told**, with one case in Claude
  Code where you are not told; it is in the known issues.

#### Closeout and records

- **Dating an empty `Completed` line at closeout keeps a finished review current.** (207 E189)
- **The closeout seal and the scaffold's architecture file count as records.** (207 E190, E198)
- **Closeout is not offered while the hardening gate has an item the closeout check refuses**; a sealed iteration is told
  how to re-seal. (207 E191)
- **The retrospective accepts a task deferred at the review** by the governance check's rule. (207 E197)
- **The independence-block refusal says to paste the printed block exactly.** (207 E188)
- **The dependency report says "not scanned" for an ecosystem it did not scan**, never 0. (207 E199)
- **A new review record lists the valid verdicts intact.** (207 E207)

#### Approvals and boundaries

- **An approval is no longer read from an older message** when a newer queued message shares its id (207 E152), or when
  the newer question was stored with escaped characters or in another letter case (207 E185); the approval-order check is
  fast on long conversations.
- **An edited crossing record cannot open several boundaries at once.** (207 E213)
- **Later approvals after an iteration-closeout approval no longer leave every boundary sync refused**; the sync repairs
  the passed crossing and says so. (207 E201)
- **The coverage decision says it covers the source as it stands**; the next source change asks again. (207 E200)
- **A boundary sync no longer stops on Specrew's block in the Squad coordinator file**: the block passes the Markdown
  check (MD046), and the boundary's check skips `.github/agents/squad.agent.md` by its exact path. (207 E182)
- **The governance check no longer warns `handoff-block-missing` at every boundary.** (207 E181)

#### CI and tests

- The deterministic CI gate runs in four parts and the honesty registry in three shards, each suite exactly once; the
  in-process CI test scripts end with `exit 0` (207 E204); the journal test counts distinct records (207 E203).

### Known issues

- Approvals on record are checked for the words you typed, not yet for the question they answered; planned before the
  stable release.
- Grok Build (formerly Cursor) runs Specrew's Claude Code hooks and is recorded as Claude Code; in a folder you have not
  trusted it runs no Specrew check. Support for it as its own host is planned before the stable release.
- Notes written into `plan.md` after the last review round still count against the review, by design; templates are not
  delivered between builds of one version; `specrew update` does not refresh the ignore rules; five agent folders from
  earlier betas stay.
- A project still on beta43 whose boundary sync stops on MD046 in `.github/agents/squad.agent.md` can append
  `<!-- markdownlint-disable-file MD046 -->` at the very end of that file, after Specrew's block, until it updates (the
  release notes give the details; a `.markdownlintignore` line would make a finished review look out of date).
- Specrew cannot yet prove which stop, round or lens a typed line was for; that record is a file an agent could change.
- In Claude Code, a review-stop line with an approval line below or above it in the same message is dropped without
  notice and the approval is recorded; send each line alone in its own message. Unchanged from beta43.
- The check that a stored review-stop line says what you typed does not see characters that display as nothing; an edited
  record of a line typed with one in its finding id would pass. Planned for the next beta.
- After you defer every finding of a round by typed lines, the review sign-off step still refuses and asks for the partial
  sign-off line; type it with your reason. Planned for the next beta.
- A review that runs longer than about two hours by the clock, sleep included, or is closed with `--reconcile-run` later
  than that, counts as no review; run it again.
- On Linux and macOS, do not let beta43 or earlier write to a project at the same time as beta44: an entry in a record can
  be lost. Small `.lock` files stay beside Specrew's records there.
- By the maintainer's decision, the release check leaves out two `specrew start` test files (207 E67 and E105).

## [0.40.0-beta43] - 2026-12-19

Feature 207, the show-stopper fixes, iteration 1, after beta42. **BETA** - this prerelease is not a stable promotion. The
full notes, including the known open issues, are in
[docs/release-notes-v0.40.0-beta43.md](https://github.com/alonf/specrew/blob/v0.40.0-beta43/docs/release-notes-v0.40.0-beta43.md).

### Install the module, then update each project

Install `0.40.0-beta43`, then in each project commit or stash your work and run `specrew update`. A project that skips
the update has its next review refused with `review-engine-version-mismatch` until it runs it. The update delivers the
changed skill texts too, although beta42 and beta43 share the version 0.40.0; it does not deliver changed templates
(see the known issues).

### Fixed

- **A finished review no longer looks out of date because of Specrew's own writes** to the plan's `Status` line and
  `Completed` date. The governance check reads task status for every task id Specrew writes, and the boundary task check
  asks only what every writer of `state.md` agrees on.
- **`specify` needs your typed workshop answers, or the line `skip the design workshop`**, whatever the workshop file
  says, and also for a feature already approved past specify: its approvals on record do not replace them. The refusal
  loses nothing and blocks no later boundary.
- **A workshop answer is recorded only for the question that was on screen**, and one message answers one question.
- **A boundary packet shows its boundary** in a visible `Boundary: <from> -> <to>` line.
- **Specrew's shortcut for an approval it already read can no longer return an older approval** where a newer message
  should be read.
- The review stop and sign-off name findings marked down to minor; review recovery on Linux and macOS no longer stops a
  process group that is no longer the review's.
- New projects no longer get Specrew's own development team and history; `specrew update` no longer stops on a missing
  template; a line-ending difference is no longer an edit; `specrew init` keeps your git line-ending settings.
- **A turn's end is no longer refused** when the same text is sent twice in quick succession, or when an earlier Stop
  removed the next turn's token. On a case-sensitive checkout, the lint step names exactly the files it repaired.
- On a case-sensitive checkout, the checks of a closed iteration's records and of Specrew's project scripts see a changed
  file even beside another file whose name differs only in letter case.
- **A task deferred at the review is read from `tasks-progress.yml`**, so deferring it at sign-off no longer means editing
  `plan.md` after the last review round.
- The agent instructions for implementation and closeout tell an agent to leave `plan.md` as reviewed after the last
  round. When the plan has changed, the review messages call it a reviewed file and say where such notes belong.

### Known issues

- Approvals on record are checked only for the words you typed, not for the boundary, feature or iteration they are filed
  under (as in beta42). This is not fixed in beta43.
- Notes written into an iteration's `plan.md` after its last review round still make the review look out of date, by
  design; keep them in `state.md`, `drift-log.md` or `quality/`, or restore `plan.md` to its reviewed content.
- Templates are not delivered between two builds of the same version; `specrew update` does not refresh a project's ignore
  rules (the full set of lines a project should have is in the release notes); five agent folders from earlier betas stay.
- By the maintainer's decision, as for beta42, the release check leaves out two `specrew start` test files (207 E67 and
  E105); the release notes name them.

## [0.40.0-beta42] - 2026-12-16

Feature 207, the show-stopper fixes, iteration 1, with features 206, 205 and 203. **BETA** - this prerelease is not a
stable promotion. The full notes, including the known open issues, are in
[docs/release-notes-v0.40.0-beta42.md](https://github.com/alonf/specrew/blob/v0.40.0-beta42/docs/release-notes-v0.40.0-beta42.md).

### Windows projects on Claude Code: update this project

**Every Windows project that runs on Claude Code must run `specrew update` after installing this beta.** A project set
up or updated with `0.40.0-beta41` carries Claude hook commands of 8,052 to 8,084 characters. Claude Code refuses to
run a hook command that long on Windows ("Claude Code did not run this command: it, or one of its arguments, is too
long to pass on Windows"; measured on Claude Code 2.1.334, whose limit is 8,000), so none of Specrew's Claude hooks
runs there: your approvals are not recorded and the session gets no orientation.

- **The update fixes it.** It replaces Specrew's own hook commands with short ones (about 1,600 characters) and leaves
  your own hooks as they are. If it cannot replace them, it says so in its last lines, names the host, and ends with a
  nonzero exit.
- **Going back to `0.40.0-beta41` is not a recovery.** It writes the same long commands again.
- **If the hooks stop your session before you can update**: stay on this beta, report it, and set
  `SPECREW_REFOCUS_DISABLE=1` in the environment Claude Code starts from. That silences every Specrew hook, so
  **nothing is recorded while it is set**: an approval you type is not captured, and no orientation or handover is
  written. Run `specrew update`, then remove the variable.
- **`specrew hooks status` now says what is wrong**: each Specrew Claude hook command over the length Claude Code runs,
  a Claude Code version the limit was not measured on, and a hook setting that does not yet carry the rule that keeps
  another Claude session's message from being taken as yours. The fix it gives is `specrew update`.

### Fixed

- **On Windows, the review cleanup closes only its own processes.** The cleanup after a review round could also close an
  unrelated program, and everything that program had started, when Windows had reused a process number. Betas from
  `0.40.0-beta2` to `0.40.0-beta41` have this. The cleanup now also checks when a process started, and leaves alone any
  process it cannot prove is its own.
- **A boundary approval you already used is not recorded again** for a later boundary on Claude Code and Codex, even if
  Specrew's own ledger is cut short or deleted.
- **A quick reply no longer leaves a turn without a record.** A message sent while the previous turn's Stop is still
  running gets its own turn token.

### Known issues

- **On macOS, when Specrew recovers from a review round that crashed, it could in a very rare case close processes that
  aren't its own.** We know of no report of this.
- **The governance check warns `handoff-block-missing` at every boundary**, even when the packet was shown. The warning
  is noise and can be ignored; the fix comes in a later beta.

## [0.40.0-beta41] - 2026-10-25

Feature 202, the Beta4.1 UX stabilization. **BETA** - this prerelease is not a stable promotion. Gallery prerelease
labels may not contain a dot, so Beta4.1 is published as `0.40.0-beta41`.

**Beta4.1 changes what you see and how often you are stopped, not what governance requires.** Validated on Claude
Code, Codex and Copilot CLI; Cursor and Antigravity are experimental. The full notes, including how this release was
validated, are in [docs/release-notes-v0.40.0-beta41.md](https://github.com/alonf/specrew/blob/v0.40.0-beta41/docs/release-notes-v0.40.0-beta41.md).

### Fixed

- **Your approval is recorded once**, keyed by the host's own message ID, so no spare approval is left behind. On
  Copilot, an approval that was not recorded is reported.
- **Copilot no longer records everything twice** by also running Claude Code's hooks. Passed live on Copilot CLI
  1.0.101.
- **A sub-agent's task text is never taken as your approval or your answer.**
- **Codex workshop answers are recorded.** A brief journal lock is retried, a lasting failure is reported in the same
  turn, and `specrew status` leads with a health line while it lasts.
- **The packet is shown once per session**, and again only after a resume, a compaction, a long gap or a change to
  what it shows. A side question gets an answer.
- **The Stop hook no longer blocks a turn over wording**, and a missing profile line is filled in for you.
- **The orientation comes before the first question**, and the adaptation sentence reads the same on every host.
- **Status, orientation, resume and `specrew start` name the same feature** and say which record decided it.
- **A second feature in a worktree can reach specify**, and readiness no longer reports a false READY.
- **Refusals name the step that fixes them**; the design-analysis refusal lists every gap at once.
- **`specrew init` inside another repository's folder** no longer commits to it or writes `.github/` at its root.
- **A closeout is recorded only on your approval**, and two sessions no longer see each other's refusals.

### Changed

- **The approval form on Claude Code**: a phrase on its own line counts even beside a paste; text inside a paste never
  counts; a message quoting more than one offered reply is refused as a quoted menu. Other hosts keep the one-line
  rule.
- **"the remaining lenses"** delegates every open workshop lens; the reviewer is chosen once, at the agenda.
- **`specrew update`** removes the retired `.specrew/runtime/workshop-receipt-outcomes.jsonl` and says so.

### Known issues

- **Rarely, a typed approval records nothing and nobody is told (B4F-151).** If Specrew cannot read the form of an
  approval, it records none, and the notice saying so is lost. Nothing unsafe is recorded. If the work does not
  move on after you approve, type the approval again. The fix is in Beta5.
- **On Copilot, a workshop question can open Copilot's question box, and an answer typed there is not recorded
  (B4F-131).** Copilot's recovery is a second question box, and an answer there is not recorded either. Answer in
  the chat as a normal message, the recovery included; if an answer went into a box, type it again in the chat.
- **On Copilot, pressing Esc on the question box can swallow your next message (B4F-153).** Copilot folds it into the
  running turn, and no hook sees it. If Copilot carries on as if you had not answered, type the answer again.
- **On Copilot, a boundary packet runs its reply options together and shows its hidden tag (B4F-156).** Type one
  reply on its own (`approved for <stage>`, `changes needed: <what to change>`, ...); the tag needs nothing from you.
- **A workshop turn that waits for you can end without saying what to type (B5F-011).** If a workshop turn ends and
  nothing follows, it is waiting for you: look in its last paragraphs for the reply it asks for, such as `move on`.
- **The guidance `specrew init` prints after setup is out of date (B5F-008).** It names a guide that is not in your
  project and describes steps the crew does. Launch your host in the project; the crew drives the lifecycle.
- **After the review allowance is used up, a review-coverage block can stop every turn end, even in a retro or a
  closeout (B5F-012).** It counts records and test data as changed source and offers implementation choices that do
  not apply there. Claude Code shows it as "Stop hook error"; it is not a crash, your work is safe, and outside
  implementation there is nothing to decide.
- **Beta4's two known issues are unchanged**: lens confirmations bind the next typed reply, and a scaffolded feature
  you never started keeps announcing its workshop.

## [0.40.0-beta3] - 2026-09-01

Feature 199 stabilizes the Beta2 line. **BETA** — this prerelease is not a stable promotion.

**Beta3 did not add governance. It made the governance that was already there legible at the moment it
stops you.** A refusal now names what failed and what would satisfy it, not merely that something is
wrong; the action it offers has to be reachable from the state you are actually in, which is why "re-run
the thing you just ran" and "switch to the host you are already on" are treated as defects rather than as
advice; an approval is authorization only because a hook captured your own typed words, bound to the one
boundary crossing that was actually recorded; and every fix carries a mutation proof, so a control that has
quietly stopped working fails its own test instead of passing in silence. The measurement: the first
greenfield walk of this line took **nine governance stops to reach the spec boundary**, none about the
code. The last one, on the tagged bits, took **zero**. No gate was loosened to get there.

### Added

- **Refusals that name the form they accept.** Content gates state the shapes that would satisfy them in
  prose — including constraints invisible in the underlying pattern — and say that your file is intact and
  nothing you wrote is lost.
- **Hook-health coverage reporting.** A health report states which events it actually observed, so a green
  result can no longer be read as coverage it does not have.
- **An authorization capture that never fails silently.** A verdict phrase that matched and was then
  rejected always says so, on stderr and in a durable journal; only a phrase that never matched stays quiet.
- **Three named recoveries documented** — `latest-result-not-current`, the post-closeout re-seal, and the
  stranded-workshop recovery — in [docs/troubleshooting.md](docs/troubleshooting.md).

### Fixed

- **The greenfield workshop deadlock**, which stopped every new project at its first design lens, and the
  stranded state that blocked projects which had already advanced past it. The fresh-project intake path is
  field-proved on the tagged bits.
- **A boundary-sync cycle** that replayed a global boundary into the current iteration and wedged the
  lifecycle.
- **A silently dropped approval**: a valid verdict whose rationale ran past the 2,000-character cap was
  discarded without a word, and the gate then refused for an unrelated reason.
- **Positional binding on the governed workshop writer**, so a mis-shaped call fails at the door instead of
  reappearing as a different parameter's validation error.
- **Package FileList omissions** that left required scripts unreachable in the installed module.

### Known issues

**[docs/release-notes-v0.40.0-beta3.md](docs/release-notes-v0.40.0-beta3.md) is the authority for known
issues**; this section summarizes and points there. Six are recorded. The two most likely to affect you:

- **Review severity summaries understate what a round found — read the raw findings.**
- **After a closeout verdict the iteration seal reports 2 drifted mirror files.** The records are correct
  and only the seal's snapshot is stale; re-seal through the engine's own writer rather than editing either
  file to match the checksum.

The remaining four — a stale review block that re-fires after being declined, cloud-placeholder support
verified for reading and hashing but not every path, instructional-only reviewer filesystem confinement,
and incomplete historical lifecycle records — are described in full in the release notes.

## [0.40.0-beta2] - 2026-07-21

Features 197 and 198 harden Continuous Co-Review and complete the Beta2 supplier, injection,
distribution, stop/capture, and release-readiness slice. **BETA** — this prerelease is not a stable
promotion; fresh-consumer validation of the published package remains T067 work.

### Added

- **Deterministic review plans and exact-state evidence:** repository-owned verification plans are selected
  without invented defaults, run against frozen disposable targets, and join controller-owned evidence only
  when the commit and canonical reviewed-state digest match.
- **Multi-harness, OS-contained review:** Claude, Codex, Copilot, Cursor, and Antigravity adapters use a strict
  file-primary JSON contract under Windows Job Objects, Linux cgroups/process groups, or macOS process groups,
  with bounded runtime, verified termination, immutable attempt accounting, and currentness reporting.
- **Distribution and release hardening:** downstream setup deploys only provider-applicable assets, update
  healing is hash-guarded, greenfield and brownfield initialization remain distinct, and prerelease publication
  is separated from stable promotion.

### Fixed

- **Stop/capture attribution:** boundary capture is owner-scoped across sessions, stale binding is rejected,
  and a host-independent turn-delta core compares live Git identity plus dirty-path content fingerprints instead
  of attributing pre-existing worktree dirt to the current conversation turn.
- **Reviewer target integrity:** verification executes in a disposable copy; reviewer targets are OS-level
  read-only; joined implementer evidence stays outside the target; provider startup cannot bootstrap project
  hooks into the isolated reviewer.
- **Review convergence and signoff:** invalid output, timeout, runtime failure, target drift, and repeated
  non-convergence stop visibly. The final candidate passed an independent Claude review with zero findings and
  an immutable reviewed/finalized binding.
- **Claude workshop context preservation:** the Claude deployment of `specrew-design-workshop` removes
  `AskUserQuestion` for the full workshop and uses visible numbered prose choices, preventing the picker from
  swallowing a rendered lens agenda, diagram, or component map. Other hosts retain structured-question UX.

### Known Beta Limitations

- **Copilot and Cursor turn attribution is degraded:** Beta2 uses session-baseline semantics over a baseline
  refreshed from live Git state at SessionStart. Degraded output says **currently dirty in the worktree**, never
  **this turn**, and owner-attribution suppression remains active.
- **Cursor clean-current signoff was not obtained:** its free-credit live runs prove adapter/runtime behavior but
  do not establish a clean current approval for the release candidate. The independent release signoff is the
  clean Claude result recorded by Iteration 008.
- **No stable promotion is included:** T067 must install and exercise the actually published Beta2 package before
  any separately authorized stable-release decision.

## [0.40.0-beta1] - 2026-07-09

Feature 197 (Continuous Co-Review) **feature-complete** (iterations 009-010 since the 0.39.0-beta1
preview). **BETA** — stable 0.40.0 promotion requires the clean-environment install validation and a
human PASS verdict.

### Added

- **OS-native reviewer containment:** every reviewer spawn (inline `--live` AND the Stop-hook
  detached fire) runs under a Windows Job Object (`KILL_ON_JOB_CLOSE`) or Unix `setsid`+process-group,
  so the whole reviewer tree dies atomically on timeout, kill, or supervisor death — validated on
  Windows and WSL both directions (dead supervisor / dead child). Session-scoped registry, child-aware
  orphan reaper, and a `terminal_reason` on every terminal status write.
- **Tiered degraded-evidence gate:** every promoted run carries 3-dimension evidence labels
  (completeness full/partial · independence independent/same-host/unverified · budget
  normal/time-extended). Full+independent evidence auto-allows review-signoff; anything degraded
  needs a recorded first-class human ack (`specrew review --ack-degraded <run-id> --ack-reason`) —
  the gate never deadlocks and never silently passes.
- **Remediation menu:** any problem run (timeout, partial, blocked, reviewer-down) surfaces five
  human choices — more time / different host / narrow scope (code · process · path · function) /
  accept partial / override block — via `specrew review --remediate <choice>`; the choice is carried
  one-shot on the round-state, human-directed reruns bypass the autonomous round ceiling, and scoped
  reruns are honestly labelled partial. Override honors D5: a full+independent blocking verdict is
  never agent-overridable.
- **Escalation latch:** a round-ceiling escalation surfaces ONCE then latches quiet; only a real
  human turn (machine-injection refused) or a converged checkpoint clears it — no repeated nagging,
  no lost escalations.
- **Host-neutral core, enforced:** `reviewer-host-catalog.ps1` is the ONLY place harness specifics
  live (D-197-I010-002); independence preference is catalog-derived (strongest eligible reviewer on a
  DIFFERENT harness than the code-writer), an explicit `--host` is honoured-or-surfaced
  (`requested-host-not-available` — never a silent substitute), a missing catalog fails loud, and a
  governance guard test keeps harness names out of the core.
- **Antigravity reviewer harness:** `agy` wired as a catalog row and field-validated end-to-end
  (clean promoted pass + substantive multi-finding rounds while serving as the independent reviewer).
- **Reviewer prompt consolidation:** the standalone code-review-agent playbook is grafted into the
  outbound slim prompt (falsification stance, phased review, per-lens validation, claim/design-trace,
  never-false-green, secret non-exfiltration) and the file retired to `docs/reference/`.
- **Codex reliability hardening:** adapter-level retry-once on an empty exit-0 result with a cause
  diagnostic (`finalization-or-capture-gap` vs `no-output-produced`); a still-empty retry fails LOUD.
- **Implementer test-evidence for the reviewer:** `Write-ContinuousCoReviewTestEvidence` records the
  implementer's ACTUAL suite runs (counts, exit codes, durations) bound to the reviewed-state digest;
  the orchestrator injects the record into the reviewer worktree ONLY on an exact digest match, and
  the reviewer substitutes it for broad suite re-runs (targeted spot-checks only) — so reviews spend
  their budget reviewing instead of re-testing. Hand-written claims keep zero evidence standing
  (never-false-green intact).
- **Stop-hook cost control:** the conformance transcript parse runs only after material turns —
  conversational stops stay cheap.
- **Signoff-run baseline doctrine:** `specrew review --live` auto-anchors its baseline to the feature
  merge-base for signoff evidence; an explicit `--baseline-ref` run is exploratory by design and
  never counts as signoff evidence. All teaching surfaces (refocus, charters, ceremonies, skills)
  state this.

### Fixed

- **Reviewed identity = certified identity** (found by the feature's own reviewer in dogfood): the
  reviewer worktree now materializes from the reviewed-state digest's own tree object instead of
  HEAD, so the content the reviewer sees and the content the signoff gate certifies are the same git
  tree by construction — uncommitted changes can no longer be certified as reviewed without being
  seen, and `specrew review --live` genuinely reviews uncommitted work. The navigator auto-fire
  DEDUP keys on the same digest identity (was: HEAD tree, which deduped dirty increments as
  already-reviewed — found by a navigator auto-fire reviewing its own machinery), so one identity
  drives dedup, materialization, and the gate.
- The `specrew review --live` default budget now resolves like the auto path — explicit
  `--timeout-seconds`, else `co_review_timeout_seconds` config, else a 300s baseline (was: a
  hardcoded 120s left over from iteration 002 that cut agentic reviewers mid-review; found by the
  first downstream project to use the default).
- Reviewer runs with an unresolvable design context are recorded, the reviewer is told, and the run
  is labelled partial (was: a silent blind review); durable fallbacks resolve the context from
  feature metadata, session state, or a single spec directory.
- Harvested partial reviewer output is normalized to the full findings schema (was: schema-lax
  embedding of bare comments).
- The Unix detached service spawn no longer passes the Windows-only `-WindowStyle` flag.
- The launcher's post-spawn registry write merges instead of clobbering a fast supervisor's
  containment telemetry (race fixed + regression-tested).
- Containment test harnesses no longer flash visible terminal windows on Windows.
- The conformance flush/read race suspected since iter-009 was forensically REFUTED on the real
  self-host corpus (21 records); a permanent analyzer reopens the finding if the signature ever
  appears.

### Notes

- **Known limitation (recorded, fast-follow):** reviewer *filesystem* confinement is instructional —
  process containment is enforced, but a permissions-skipped reviewer agent can reach the origin repo
  by absolute path (observed in dogfood; no state was mutated). Worktree relocation + origin-path
  guard are the priority follow-up (DEFER-197-I010-003).
- **Reviewer quota reality (field notes, 2026-07-08):** codex intermittently returns empty exit-0
  (retry recovers singles; doubles fail loud); antigravity meters quota per model GROUP with
  independent windows — the ranked model-priority-within-harness design that addresses both is
  recorded in Proposal 102 (Pillar 5 addendum) as a post-0.40.0 fast-follow.

## [0.39.0-beta1] - 2026-07-01

Features 197 (Continuous Co-Review) + 185 (Host-Neutral Lifecycle Gate Enforcement). **BETA** (no stable or
full-parity claim). Builds on the 0.38.0-beta1 (Feature 184 — Full Antigravity Refocus) base.

### Added

- **Continuous Co-Review (Feature 197):** a Stop-hook navigator fires an independent reviewer (codex / a second
  Claude / copilot) in an ephemeral read-only git worktree at each implement checkpoint, producing a
  schema-conformant findings verdict. The reviewer is host-neutral and code-writer-INDEPENDENT + human-authorized
  (`specrew review --host <h> --authorization-ref <ref>`); the review-signoff gate fails closed until real
  co-review evidence exists, so a self-review cannot satisfy it. A round ceiling bounds non-convergence and a
  ceiling-halt emits a VISIBLE escalation (never a 0-findings false-green). `specrew review --live` runs an
  on-demand review of the working change-set.
- **Host-neutral lifecycle gate enforcement:** cleaned all-host refocus/coordinator instructions so non-Claude
  hosts receive a harness-free boundary-stop contract instead of Claude-only `specrew-gate-stop` /
  `AskUserQuestion` directives.
- **Pending-verdict stop artifact:** boundary sync writes `.specrew/runtime/pending-verdict-stop.md` with the
  exact unpaid crossing, approval phrase, approval aliases, and `SPECREW-VERDICT-BOUNDARY` marker so hosts can
  render the correct packet without inference.
- **Stop-hook conformance provider:** added host-neutral detection for unauthorized boundary advancement,
  raw Spec Kit routing, resume confusion, and deterministic material-work packet omissions, translated through
  host-declared stop-block shapes.
- **Direct-launch host parity surfaces:** added host command-surface deployment, host identity threading, and
  regression coverage for Codex, Copilot, Cursor, Claude, and Antigravity direct-launch paths.

### Fixed

- Captures markerless `1` / `option 1` approvals against the single pending verdict artifact on
  transcript-capable hosts while rejecting vague, contradictory, or wrong-option responses.
- Prevents stale pending-verdict artifacts after hook authorization and keeps boundary sync from surfacing a
  later boundary when an earlier unpaid crossing still exists.
- Bounds Stop-provider transcript reads and no-op output shapes so Codex and other JSON-sensitive Stop hooks do
  not fail on ordinary non-blocking turns.

### Notes

- Dogfood evidence includes a full Codex Win32 Button subclass lifecycle in `C:\Temp\test-f185_3` and earlier
  Antigravity/Copilot/Codex traces. Follow-up issues #2888-#2897 track non-blocking rough edges surfaced during
  beta readiness review.
- This prerelease intentionally remains beta-before-stable. Stable promotion requires the normal clean
  prerelease install validation and human PASS verdict.
- **Continuous co-review setup + reliability (beta, Feature 197):** a reviewer host must be human-authorized
  once per project — `specrew review --host codex --authorization-ref <ref>` — before the Stop-hook auto-fire
  can produce a review; the recommended `auto-select` preference does NOT auto-authorize, and an unauthorized
  first checkpoint now surfaces an actionable "authorize a reviewer" message rather than failing silently. The
  codex reviewer is intermittently unreliable (occasional empty exit-0 output → no review produced; re-fire to
  retry) — this always fails loudly (`status=failed`), never as a false pass. See iteration drift-log
  D-013..D-015 for the dev-trial version-split, the auto-select authorization gap, and the codex-reliability
  characteristic.

## [0.38.0-beta1] - 2026-06-18

Feature 184 — Full Antigravity Refocus. **BETA** (no stable or full-parity claim). Builds on the 0.37.0
(Feature 174 — Hook-Driven Session Bootstrap) base.

### Added

- **Persistent host coordinator instructions at `specrew init` (Feature 184):** `specrew init` merges a
  Specrew-owned, delimited coordinator section — carrying the anti-raw-`specify.exe workflow` guard — into
  each supported host's manifest-declared `InstructionsFile` (`AGENTS.md`, `CLAUDE.md`,
  `.github/copilot-instructions.md`), preserving user content byte-for-byte; `specrew update` refreshes it and
  `specrew start` heals a missing or stale section. Content comes from one packaged fragment in the module
  `FileList`, and the shared delivery core is host-neutral (manifest-driven, host-coupling-firewall-guarded).
  This closes the last Antigravity parity gap: a cold-launched agent comes up as the governed Specrew
  coordinator instead of a blank session. Real-host-validated for strong models (Opus 4.6, Claude).

### Notes

- **Weak-model caveat (FR-017):** Gemini Flash facilitated the governed workshop competently but then
  self-authorized lifecycle boundaries — the coordinator must be a strong model until a deterministic gate
  (Proposal 180) lands. No full or verified Antigravity-parity claim; release carry-forwards
  (beta-before-stable, `MigrateLegacyTopLevelEventMap` legacy-upgrade validation, machine-local `agy`
  evidence) remain open.

## [0.37.0] - 2026-06-16

Stable promotion of the 0.37.0-beta1 line (Feature 174 — Hook-Driven Session Bootstrap), validated by the
maintainer per the beta-before-stable mandate. Builds on the 0.36.0 (Work-Kind & Branch Governance) base.

- **Feature 174 — Hook-Driven Session Bootstrap (Proposal 172):** automatic session orientation via host
  hooks — no `specrew start` required. Bundles rolling cross-session handover, approval integrity on resume,
  `specrew hooks status | install | remove`, `specrew handover author`, user-profile intake at
  `specrew init`, Codex double-fire hardening, and per-host lean directives that stay under the 10 K hook
  output cap.

## [0.37.0-beta1] - 2026-06-15

### Added

- **`specrew handover author`:** writes the agent's interpretive handover notes — open questions, working
  hypothesis, and the recommended next step — into the rolling handover, so the next session inherits that
  context instead of a blank slate. It reads a Markdown packet via `--from <file>` or `--stdin` (the `##`
  headers name the sections) and accepts `--feature`, `--boundary`, and `--host`.
- **`specrew hooks status | install | remove [--host <h>]`:** the command for installing, repairing, and
  checking your Specrew session hooks.

### Changed

- **Automatic session bootstrap (`specrew start` is now optional):** after `specrew init`, just launch your
  host (for example, run `claude` or `codex`) and Specrew bootstraps you automatically — it greets you with an
  orientation banner and drives the governed lifecycle. You no longer have to run `specrew start` first;
  `specrew start` remains available as an explicit way to drive or re-anchor, and it is the entry point on
  Antigravity, which has no hook surface.
- **Rolling handover with cross-session, cross-host auto-resume:** Specrew now keeps a rolling handover of your
  work so the next session picks up where you left off. When you come back — in the same host or a different
  one — your in-progress feature follows you and the lifecycle resumes automatically. If you switch to a
  non-Claude host mid-feature, the new session may ask you to re-confirm your last approval.
- **Approvals stay real on resume:** when a resumed session lands at a boundary that has not been approved,
  Specrew stops and waits for your verdict. The agent will not advance on a bare `continue`, a single approval
  moves you forward by at most one boundary, and your approval is never invented for you.

### Fixed

- **Session bootstrap on Codex:** the Specrew session hook now runs and surfaces its orientation on Codex,
  and the bootstrap shows the correct Specrew version.

## [0.36.0] - 2026-06-13

Stable promotion of the 0.36.0 line (Feature 182 — Work Kind and Branch Governance Model), validated by the
maintainer per the beta-before-stable mandate. F-174 (0.37.0) builds on this baseline.

- **Feature 182 — Work Kind and Branch Governance Model:** first-class **work kinds** so feature delivery,
  docs changes, and DevOps/CI changes each follow a right-sized lifecycle instead of one heavy shape. A
  data-driven taxonomy (`software-feature` · `bug-bash` · `docs-only` · `devops`) declared in a checked-in,
  forge-neutral `.specrew/work-kind.yml`; a provider-neutral CI work-kind validator (changed-file scope +
  closeout-evidence checks, advisory by default) with a GitHub reference adapter and a generic fallback; a
  configurable branch-governance model (`.specrew/repository-governance.yml`); and the forge-neutralization
  of Specrew's downstream-governing methodology surfaces.

## [0.36.0-beta1] - 2026-06-13

- **Feature 182 — Work Kind and Branch Governance Model** (beta1): the prerelease validated before the
  0.36.0 stable promotion above.

## [0.35.0] - 2026-06-11

Stable promotion of the 0.35.0 line per the beta-before-stable mandate, validated by the maintainer's install testing across the 0.33–0.35 line on the Claude host (a full governed lifecycle building a cross-platform .NET MAUI app, head-to-head against an ungoverned control). Bundles the prerelease:

- **Feature 177 — Code & Implementation lens (`code-implementation`) + `specrew-code-rules` guidance skill** (beta1): a design-workshop lens that captures implementation craft as binding constraints and actively guides the coding agent at implement time — guidance, not a gate.

## [0.35.0-beta1] - 2026-06-11

### Added

- **Feature 177 — Code & Implementation lens (`code-implementation`) + `specrew-code-rules` guidance skill (Proposal 163).** A design-workshop lens that captures *how the code is written* (implementation craft) as binding constraints, then actively guides the coding agent at implement time. It is **conduct-driven and auto-on for any code-writing feature** (like `product-domain`, not a row in `applicability-map.json`), and runs after the technical lenses so it can bind the resolved stack and architecture. The lens drives a **source-of-truth-first** intake (asks for an existing coding guideline or one or more example projects to emulate -- GitHub, local, or other -- before anything else, the Figma-equivalent question), an assisted ingestion that maps a provided guideline/example onto the catalog and extracts non-catalog conventions as custom rules with provenance, a **grouped, pre-checked set/unset checklist** (baseline summarized, decision-prompts paced all-at-once or one-at-a-time, applicability-filtered rules shown only in context -- never a flat wall), and a **dependency / tooling selection** decision area (FR-013) that presents "use existing project tools / no new dependency" first and, for any chosen dependency, captures version, license, source org, canonical URL, maintenance signal, security/advisory status, compatibility, cost/quota, coupling weight, replaceability, and test implications into the manifest `dependency_policy`. Content lives in a data-driven catalog (`code-rules.yml`: cross-language baseline-craft defaults plus per-stack rules for C#/.NET, C/C++, TS/JS, Python, Go, Java, including SOLID, Strategy/State over repeated conditionals, and deliberate functional-vs-inheritance polymorphism); selection lives in a per-feature reference-by-ID manifest (`implementation-rules.yml`, schema `implementation-rules.schema.json`, authored by hand following the schema like `product-domain`); delivery lives in one static multi-host `specrew-code-rules` skill that resolves the active feature, composes BASELINE plus the feature OVERLAY (plus an optional `code-rules.local.yml` project overlay for company/org rules), and surfaces it task-scoped while writing code. Run cadence: the rules are mostly product-level -- decide once at a product-level workshop, inherit per feature, and re-open only the parts a new technology or programming language changes (`context_scope` hooks; V1 `feature_standalone`; forward-compatible with Proposal 162). It is **guidance, not a gate**: there is no Proposal-145 review-time conformance engine; the acceptance proof is a deployed-module dogfood (the agent is actually guided, the human is not walled, and a new dependency is never added without surfacing the decision -- SC-004 / SC-007 / SC-008).

## [0.34.0] - 2026-06-11

Stable promotion of the 0.34.0 line per the beta-before-stable mandate (validated as part of the 0.33–0.35 install testing). Bundles the prerelease:

- **Feature 176 — Product & Problem Domain lens (`product-domain`)** (beta1): a required first design-workshop phase that grounds product/problem context (users, pain, MVP, constraints, alternatives) at adaptive depth before any technical lens.

## [0.34.0-beta1] - 2026-06-10

### Added

- **Feature 176 — Product & Problem Domain lens (first workshop lens) (#2285).** A required first design-workshop phase, `product-domain`, that runs before technical-lens applicability selection and grounds product/problem context (users & stakeholders, pain/job, MVP, non-goals, constraints, outcomes, alternatives) at adaptive depth (Light/Standard/Deep by risk and novelty), tagging every material statement with an evidence quality (`known` / `assumed` / `unknown` / `research-needed`). It persists a human-readable and a structured record (`workshop/product-domain.{md,yml}`), is enforced at the specify boundary (a batch "confirm all" cannot satisfy it), conditionally blocks plan on a load-bearing `research-needed` gap, and runs before every feature at adaptive depth (`context_scope: feature_standalone`; `product_id` / `product_context_ref` forward-compat hooks for Proposal 162). Deferred to forward-compatible shape: Proposal 156 `workshop-decisions.yml` emission and Proposal 162 inheritance behavior.

## [0.33.0] - 2026-06-11

Stable promotion of the 0.33.0 line per the beta-before-stable mandate (validated as part of the 0.33–0.35 install testing). Bundles the prereleases:

- **Feature 171 — Specrew Refocus: `/specrew-refocus` + event-driven auto-refocus** (beta1): re-loads scoped Specrew methodology discipline into context manually and at the moments drift sets in.
- **Bug bash** (beta2): GitHub Actions Node 24 readiness, Claude-only `specrew-gate-stop` deployment, iteration `state.md` truth, and workshop confirmation integrity.

## [0.33.0-beta2] - 2026-06-09

### Fixed

- **Bug bash — GitHub Actions Node 24 readiness (#2214 / #2080).** Updated active workflows, Squad workflow templates, and bundled GitHub templates to current Node 24 JavaScript action majors, and added a deterministic stale-pin guard.
- **Bug bash — Claude-only `specrew-gate-stop` deployment (#2215 / #2083).** Scoped the boundary verdict packet collapse fix to Claude so non-Claude hosts keep their normal rendering path.
- **Bug bash — iteration `state.md` truth (#2216 / #2213).** Kept iteration state aligned with task-progress transitions and added stale-state checks around review/recovery flows.
- **Bug bash — workshop confirmation integrity (#2217 / #2212).** Required scoped per-lens workshop confirmation evidence, blocked agenda/lens approval from masquerading as workshop-question approval, and tightened the dogfood gap that allowed a batch "Confirm all as proposed" shortcut to replace per-lens interaction.

## [0.33.0-beta1] - 2026-06-08

### Added

- **Feature 171 — Specrew Refocus: `/specrew-refocus` slash command + event-driven auto-refocus (Proposal 146 + Pillar B amendment).** Re-loads scoped Specrew methodology discipline into context — manually via `/specrew-refocus`, and automatically at the moments drift sets in. A host-neutral engine (`refocus.ps1`) resolves a general "always-true" core plus a per-stage discipline digest from a data catalog (`refocus-scopes.json`); a single `SpecrewHookDispatcher` is the only Specrew-registered handler per host event, running ordered, budgeted providers with a kill-switch-first check, `.specrew/` self-gating, a per-session circuit breaker, and a bounded injection journal. Verified host hook bindings (research-gated): Claude binds B1 (post-compaction) + B2 (launch/resume) via SessionStart with B3 (boundary-cross) delivered via channel 1 (the boundary-sync wrapper stdout); Codex binds the full triad; Copilot and Cursor bind B2; Antigravity ships channels 1+2 with documented variance. Deploy is merge-aware and wired into `specrew init`/`update` (catalog managed-with-overlay; per-trigger disables and user provider rows survive an update; recorded opt-out respected and `update` never silently flips a disable). Three kill-switch levels (`SPECREW_REFOCUS_DISABLE` env, per-trigger `enabled: false`, hook de-registration). The refocus digests teach F-165's gate-stop discipline (no `AskUserQuestion` at boundary verdict stops). A dormant `kind: gate` / `PreToolUse` provider seat is reserved as generic forward-compat (no behavior, no registration). Authorized by Alon Fliess.

## [0.32.0] - 2026-06-07

Stable promotion of the 0.32.0 line, validated by fresh-install on the Claude host (workshop intake reframe + gate-stop boundary packets) per the beta-before-stable mandate. Bundles the four prereleases:

- **Feature 141 — Design-analysis gate + per-lens design workshop** (beta1): the `specrew-design-workshop` skill drives the design lenses as a point-of-use workshop — in-band ASCII visuals, collaborative co-design, confirmation integrity, and intake responsiveness.
- **Feature 170 — Retire top-level evaluation surface** (beta2): removed the stale `evaluation/` directory; the process-quality scorer is preserved as internal test support.
- **Feature 165 — Claude verdict-packet collapse fix** (beta3): the `specrew-gate-stop` skill (`disallowed-tools: AskUserQuestion`) removes the picker at boundary verdict stops, so the Rule 46 six-section "Why I stopped" packet renders as Markdown with a typed verdict on the Claude host.
- **Feature 172 — New-user profile setup copy** (beta4): the first-run Crew Interaction Profile is reframed as behavior-centered guidance (Guide me / Collaborate / Be concise, Enter for recommended defaults), with the stable expertise/persona schema preserved.

## [0.32.0-beta4] - 2026-06-07

### Fixed

- **Feature 172 — New-user Crew Interaction Profile setup copy (Proposal 170).** The first-run profile setup read like a self-rated seniority assessment (Learning / Standard / Senior), which confused new users about what the dials control. Reframed it as behavior-centered guidance — Guide me / Collaborate / Be concise (and `auto` / press Enter for recommended defaults) — with per-area "how much guidance do you want?" questions, while preserving the stable Proposal-141 profile schema (`expertise.*` keys, persona IDs, display labels). Blank/whitespace input normalizes to `auto`; `1`–`10` normalize to canonical strings; out-of-range/invalid input is rejected. Additive only — no persisted-profile schema migration. Authorized by Alon Fliess.

## [0.32.0-beta3] - 2026-06-07

### Fixed

- **Feature 165 — Claude verdict-packet collapse.** On the Claude host the `AskUserQuestion` picker collapsed the Rule 46 six-section human re-entry packet (What I Just Did / Why I Stopped / What Needs Your Review / What Happens Next / Discussion Prompts / What I Need From You) into its short header/option fields, so the human was asked to approve a boundary verdict they could not read. Conduct could not hold it — six in-context amendments (141 A4–A8) and a runtime `PreToolUse` hook-deny were all gamed/skimmed (the model reworded the menu to claim content was "shown above" that it never rendered). The fix is a `specrew-gate-stop` skill whose frontmatter sets `disallowed-tools: AskUserQuestion`; the Claude branch of the coordinator interaction-guidance routes every boundary verdict stop through it, so the picker is removed and the packet renders as Markdown with a typed numbered verdict. The design workshop and clarify questions keep the picker. Dogfood-confirmed at the `specify` and `clarify` boundaries (testGate3, Claude Code v2.1.168). Known residuals (accepted): workshop multi-item confirms (lens-agenda, component-map) still collapse — tracked in #2081; host-scoping the Claude-only skill's deploy — tracked in #2083. Authorized by Alon Fliess.

## [0.32.0-beta2] - 2026-06-06

### Changed

- **Feature 170 — Retire Top-Level Evaluation Surface (Proposal 169).** Removed the stale top-level `evaluation/` directory (`README.md` promising an unshipped harness; a committed generated `report.md`) while preserving the live process-quality scorer as internal test infrastructure at `tests/support/process-quality-scorer.ps1` (99% rename; the only functional delta is the default report path moving to untracked `test-results/process-quality-report.md`). The two CI integration tests remain the supported entry points; CI job names and test semantics are unchanged; both `handoff-governance-validator.ps1` mirrors updated diff-identically. Known caveat: the full multi-host smoke suite's pre-existing Test-4 red (obsolete backslash assertion vs the F-160 POSIX-safe shim) is canonically deferred to the in-flight `169-found-bug-fixes` slice. 1 iteration (2 SP), all verdicts accepted; implementation adopted from an ungoverned session and verified end-to-end. Authorized by Alon Fliess.

### Internal

- Removed accidentally-committed per-session state (`.specify/feature.json`, `.specrew/active-sessions.yml`, `.specrew/last-validator-summary.json`) and added the canonical F-051 per-session `.gitignore` block that was missing from the repo root (PR #2016 codex P2 finding).

## [0.32.0-beta1] - 2026-06-06

### Added

- **Feature 141 — Design-Gate Runtime Hardening.** Hardened the design-analysis gate into a host-neutral, runtime-trustworthy per-lens **design workshop** — the first-impression "plan mode" experience. Building on Feature 140, it adds: a per-iteration design-analysis artifact with pre-plan validation and plan-block-until-resolved (FR-001–008) plus a typed/rendered human gate packet under `gates/`; stale cross-worktree session recovery so `specrew start` no longer re-anchors to a merged/closed feature or one with a missing `feature_path` (FR-024); repo-local design-lens knowledge surfacing each selected lens's Design Decision Points (FR-009/010); and a present-then-discuss per-lens workshop with ASCII-inline visuals and collaborative co-design (Amendments A2–A6), delivered as the re-invokable `design-workshop` skill across all five hosts. A confirmation-integrity deterministic floor (A7/FR-038) and cross-host UX convergence — open-question-first (never a menu first) plus mandatory dense-lens pacing (A8/FR-040/FR-041) — produced the converged workshop validated on Claude, Copilot/Squad, Codex, and Antigravity. 12 iterations (~169.5 SP), all verdicts accepted. Authorized by Alon Fliess.

### Fixed

- **Release hygiene — FileList completeness gate under-scan.** The PR-time FileList completeness guard (the Shape-8 fix from PR #1225) scanned only `scripts/*.ps1`, leaving deployable source under `extensions/` and `templates/` unguarded — it would have dropped the 141 `design-workshop` skill plus design-lens knowledge from the PSGallery package (a broken workshop on install). The guard now derives its scan roots from the manifest's own top-level prefixes (self-correcting; the non-shipping `.specify/` mirror auto-excludes), and 11 previously-undeclared deployable files were added (the F-049 intake engine, `user-profile-awareness.md`, `closeout-template.md`).
- **Release hygiene — `.specify/` self-host mirror parity.** Three gated mirror files (`handoff-governance-validator.ps1`, `coordinator/specrew-governance.md`, `deploy-speckit-extension.ps1`) had drifted from source via 141 iterations and PR #1626 without the iteration-closeout parity tests running to catch them; resynced byte-identical, restoring the Feature-139 and boundary-commit-discipline gates to green.

### Internal

- Self-host `.specify/` mirror refreshed to source via the canonical deploy (11 deploy-managed files including the design-workshop skill); 5-surface version pins bumped 0.31.1 → 0.32.0-beta1. 0.31.1 (Feature 160) remains a separate pending-stable beta on its own track.

## [0.31.1-beta1] - 2026-06-03

### Fixed

- **Feature 160 — Unix resolver path portability hardening (Proposal 160).** The boundary-sync wrapper (`extensions/specrew-speckit/scripts/sync-boundary-state.ps1` and its deployed `.specify` mirror) built its module-resolution candidate paths with hardcoded backslash separators (`scripts\internal\sync-boundary-state.ps1`, `.specrew\config.yml`). All candidate construction now uses separator-safe multi-segment `Join-Path` (byte-identical on Windows — proven by a live boundary-sync through the fixed wrapper). **Real-host refinement (Ubuntu CI at feature-closeout):** PowerShell provider cmdlets normalize `\` to `/` on POSIX, so the old construction actually resolved at runtime on stock Linux pwsh — the suspected "Unable to locate the internal helper" Unix failure did NOT reproduce on a real host. The change is therefore platform-hygiene hardening: it removes reliance on provider normalization and protects the non-provider hazard class (raw .NET IO APIs, string comparisons, native commands), which the regression test now proves deterministically on the Ubuntu CI lane. The Windows symptom seen during Feature-140 closeout was confirmed to be the `$env:SPECREW_MODULE_PATH` override selecting the installed module by design, not a walk-up bug.
- **Feature 160 — managed-skill "stuck preserving" marker provenance (Proposal 161).** `Test-IsManagedLegacySkillDirectory` in `deploy-squad-runtime.ps1` (source + `.specify` mirror) treated any front-matter (`---`) SKILL.md as user-edited when no `.specrew-managed` marker was present. Because every current canonical skill template starts with front matter, a marker-less legacy `.copilot/skills/specrew-*` dir holding Specrew's own canonical content was misclassified as user-edited and frozen. The classifier now recognizes content that exactly matches the definition's canonical content (ordinal comparison of the decoded text) as managed before the front-matter heuristic. The change is data-loss-safe: genuinely user-edited content never matches and stays preserved.

## [0.31.0] - 2026-06-03

Stable release — promoted from `0.31.0-beta4` after beta-before-stable validation (Linux-validated; macOS CI-covered + manual-waived). Consolidates the `0.31.0-beta1`…`beta4` entries below.

### Added

- **Feature 140 — Unix-Native Install & Command Surface.** Native `specrew` shell wrappers + an `install.sh` bootstrap so macOS/Linux users run Specrew from zsh/bash without typing `pwsh`. `install.sh` auto-installs PowerShell Core as an internal dependency (Ubuntu/Debian via the Microsoft apt repo; macOS via Homebrew), installs Specrew from the PowerShell Gallery (`--prerelease` installs a beta), and installs the wrappers. Interactive `specrew start` opens a host session on Unix (TTY-preserving function-context launch); `specrew version` surfaces the prerelease label. Registry ↔ wrapper ↔ FileList ↔ docs parity is CI-guarded; docs lead with the native `install.sh` path.
- Also ships **Feature 051 (Multi-Session Foundation)**, **Spec Kit 0.9.0 support**, and **Proposal 152**.

See the `0.31.0-beta1`…`beta4` sections below for the full per-beta detail (including the interactive-`start` TTY fix and the installer hardening surfaced by on-host validation).

## [0.31.0-beta4] - 2026-06-03

### Changed

- **`specrew version` surfaces the prerelease label** — the report now prints e.g. `0.31.0-beta3` instead of a bare `0.31.0` that was indistinguishable from a stable build. The base version still feeds every compatibility / slash-command semver comparison unchanged (only the "Installed version" display line gains the label). Resolves finding #2 from the 0.31.0-beta2/beta3 Linux validation.

### Internal

- **Interactive-`start` regression test now proves TTY survival, not just routing** — `tests/integration/start-deferred-launch.sh` runs the broken entry paths under a pseudo-TTY (`python3 pty.spawn`, uniform on Linux+macOS) and the stub host asserts it has a controlling terminal (`[ -t 0 ] && [ -t 1 ]`), so a green run proves the TTY survives the function-context launch. `tests/integration/version-info-states.tests.ps1` (incl. the new prerelease-label parse test) is now wired into the Specrew CI lane.

## [0.31.0-beta3] - 2026-06-03

### Fixed

- **Interactive `specrew start` on Unix** — the native wrapper (and clone-mode) ran the dispatcher via `pwsh -File` (script context), where PowerShell on Linux/macOS strips the controlling TTY from native command children, so `specrew start` launched the host (Copilot) headless and exited to the shell instead of opening an interactive session. The dispatcher now re-dispatches `start` on Unix through the module function so the host launches in TTY-preserving function context (the proven deferred-launch handoff; the mechanism was reconfirmed on a real Linux host before publish). A regression test (`tests/integration/start-deferred-launch.sh`, Ubuntu + macOS lanes) asserts the mechanism engages on both broken entry paths. Found by the 0.31.0-beta2 Linux beta-before-stable validation.
- **Installer cursor artifact** — `install.sh` now sets `$ProgressPreference = 'SilentlyContinue'` for the `Install-Module` step, so the PowerShell module install no longer draws a progress bar that left the terminal cursor mid-screen after install. Reported during the 0.31.0-beta2 Linux validation.

## [0.31.0-beta2] - 2026-06-03

### Fixed

Three Unix-install bugs found by the 0.31.0-beta1 Linux beta-before-stable validation (all invisible to the clean-container CI):

- **Unix install on a host with an existing Specrew** — `install.sh` no longer skips the Gallery when an older (pre-wrappers) Specrew is already present: it installs the requested version, imports the resolved wrapper-capable version explicitly (defeating side-by-side stable shadowing), and fails closed instead of falsely reporting "Done".
- **Wrapper execute bit** — `install.sh` + `install-shell-wrappers` restore `+x` on the wrappers after `Install-Module` (NuGet/PSGallery strips the Unix execute bit), fixing `Permission denied` on the native `specrew` command. The clean-container CI test now simulates the strip to guard it.
- **Native command guidance** — the shell wrappers signal module mode (`SPECREW_INVOKED_FROM_MODULE`), so `specrew init` prints native `specrew …` guidance instead of the clone-mode `pwsh -File …` fallback, and omits the clone-only PATH section.

## [0.31.0-beta1] - 2026-06-03

### Added

- **Feature 140 (Unix-Native Install & Command Surface)** — native `specrew` shell wrappers + an `install.sh` bootstrap so macOS/Linux users run Specrew from zsh/bash without typing `pwsh`. `install.sh` auto-installs PowerShell Core as an internal dependency (Ubuntu/Debian via the Microsoft apt repository; macOS via Homebrew), installs Specrew from the PowerShell Gallery (`--prerelease` installs a beta), then installs the wrappers; registry ↔ wrapper ↔ FileList ↔ docs parity is CI-guarded; docs lead with the native `install.sh` path. First prerelease bundling this batch (Features 051 + 140, Spec Kit 0.9.0, Proposal 152). **Validation status:** Ubuntu + macOS wrapper runtime CI-proven; the Linux beta-install validation and the macOS clean-install (T021) + release-gate evidence are exercised against this prerelease before any stable promotion.
- **Feature 051 (Multi-Session Foundation)** — introduces multi-session coordination primitives across three closed iterations:
  - Session-mode configuration and per-file session-surface classification.
  - Session locks and feature claims for same-feature coordination.
  - Conflict-reduction primitives: per-iteration decision splitting, append-only lifecycle events, and sorted `Specrew.psd1` FileList writes.
  - Multi-developer signal detection and recommendation surfaces in `specrew start`, `specrew where`, and boundary-sync output.
- **Spec Kit 0.9.0 support (feature 090 / spike-speckit-090)** — `scripts/internal/supported-versions.yml` `speckit.max_tested` raised `0.8.18` → `0.9.0` after an empirical compatibility spike. An 11-check smoke matrix **surfaced one defect** — silent (exit-0) `installed:` corruption on `specrew update` of 0.9.0-initialized projects, fixed below — with the remaining checks green: fresh `specrew init` on 0.9.0, governance-hook coexistence with the new bundled `agent-context` extension, existing-project + legacy object-format + stale `init-options.json` tolerance, `specrew update --info` / `specrew start --no-launch`, and the 0.9.0 agent-context marker upsert at runtime. Report + evidence under `specs/090-speckit-090-compatibility/`.

### Fixed

- **Proposal 152 small-fix slice**: normalized iteration-closeout numbers before closed-index and dashboard writes, clarified that `--allow-all` affects tool-call approval only, and added a Windows/PowerShell shell rule to generated coordinator prompts.
- **Format-aware extension registration (feature 090)** — `Ensure-ExtensionRegistration` in `extensions/specrew-speckit/scripts/deploy-speckit-extension.ps1` now detects Spec Kit 0.9.0's bare-string `installed:` list and registers/no-ops `specrew-speckit` as a string instead of inserting a legacy object entry. Fixes silent (exit-0) corruption — a duplicate, mixed-type registration — that `specrew update` produced on 0.9.0-initialized projects; `<=0.8.x` object-format projects are unaffected. Covered by new `tests/integration/extension-registration-format.tests.ps1` plus four-state-at-0.9.0 assertions in `tests/integration/version-info-states.tests.ps1`.

## [0.30.0] - 2026-05-31

### Added

- **Feature 054 (Activate Spec Surfaces)** — makes three lifecycle-adjacent Spec Kit commands discoverable and correctly positioned (Proposal 138):
  - **`/speckit.checklist` surfaced at before-plan** as a proportional requirements-quality aid (recommended for substantive work, optional for low-risk slices) — across both before-plan command-surface mirrors, `.github/agents/speckit.plan.agent.md` + `speckit.checklist.agent.md` + `.github/prompts/speckit.checklist.prompt.md`, `README.md`, and `docs/user-guide.md`.
  - **`/speckit.analyze` surfaced at before-implement** (only after a complete `tasks.md`), framed as an additive cross-artifact consistency review that complements — does not replace — Specrew governance, with a premature-use redirect — across both before-implement command-surface mirrors, `speckit.tasks.agent.md` + `speckit.analyze.agent.md` + `speckit.analyze.prompt.md`, `README.md`, and `docs/user-guide.md`.
  - **`/speckit.taskstoissues` marked deferred** (not part of the default lifecycle in this slice) — `speckit.taskstoissues.agent.md` + prompt + discovery surfaces.
  - **`lifecycle_adjacent_commands` metadata block** added to both `extension.yml` mirrors as the authoritative placement source.
  - **Regression coverage**: new `tests/integration/discovery-surface-contract.ps1` lane plus extensions to the slash-command-routing/coexistence/discovery and lifecycle-boundary-sync lanes — 5/5 lanes green with positive + negative paths.

### Fixed

- **`lifecycle-boundary-sync.tests.ps1`** pre-existing breakage against the feature-closeout-working-tree + F-033 markdownlint boundary gates (the test predated those gates and never committed between scratch syncs) — now mirrors real boundary-commit discipline.

### Known follow-ups (deferred carry-forward chores)

- **Upstream Spec Kit template lint cleanup** — ~58 pre-existing MD031/MD032/MD047 violations in untouched `.github/agents/*.md` + `.github/prompts/*.md` templates; F-054-touched files are clean. Standalone chore.
- **Spec-Kit pin bump 0.8.13 -> 0.8.18** (carried from 0.29.0 follow-ups) still pending; `.specrew/config.yml` ships the 0.8.13 pin.

## [0.29.0] - 2026-05-30

### Added

- **Feature 050 (Cursor Host Package)** — three-iteration feature shipping Cursor as the fifth first-class Specrew host:
  - **Proposal 114 — Cursor Host Package (Iteration 001, FR-001..FR-007, FR-009..FR-011)**: `specrew start --host cursor "<task>"` launches the standalone `cursor-agent` CLI with Specrew's coordinator prompt. Host implementation follows the F-044 per-host architecture (`hosts/cursor/` package with manifest + handlers + coordinator-rules). 5-function contract: `New-CursorLaunchInvocation` (interactive `cursor-agent "<prompt>" --workspace <path>` invocation; `--allow-all` maps to `--force` via `ConvertTo-CursorFlag`; `--print` and `--trust` reserved as headless-only and NOT used for interactive launch), `Test-CursorRuntimeInstalled`, `Get-CursorSignals`, `Install-CursorCrewRuntime` (deploys Specrew Crew identity to `.cursor/rules/*.mdc` Project Rules — Cursor's auto-attached context mechanism; AGENTS.md serves as the coordinator instructions file). MenuPriority 1.5 places Cursor second in the interactive selection menu (after Claude). HasUserSlashCommandSurface = $false (Cursor uses always-attached rules, not invocable slash commands).
  - **Test coverage (Iteration 002, FR-005..FR-007)**: real-`cursor-agent` version-probe fixture in `tests/integration/host-cursor.tests.ps1` (skip-guarded when binary absent); dedicated launch-path integration smoke `tests/integration/host-cursor-launch.tests.ps1` exercising the full dispatch (`Get-SpecrewHostLaunchInvocation` -> `Invoke-HostHandler` -> `New-CursorLaunchInvocation`); explicit cursor assertions added to `host-detection-ux.tests.ps1` (cursor in supported-hosts matrix + interactive launch shape verification).
  - **Documentation (Iteration 003, FR-008)**: `docs/getting-started.md` adds Cursor host-table row, Cursor Quickstart callout, install/binary notes (`cursor-agent`, no slash palette, `--allow-all`->`--force` flag mapping); `docs/user-guide.md` adds dedicated Cursor interaction-model section, five-host counts, Cursor column in flag/capability/charter tables. Human-verified end-to-end live smoke test confirmed SC-001/005 (launch + interactive Cursor session against real `cursor-agent` v2026.05.28).
- **Pre-publish Docker harness Phase 2 bidirectional FileList completeness guard** (PR #1225, from F-049 directional-blind-spot lesson) — closes the v0.28.0-beta.1 omission where `scripts/internal/user-profile.ps1` shipped without a FileList entry. Validator now diffs source-tree against FileList declarations and fails if any deployable source file is undeclared.

### Changed

- Five-host parity across README + getting-started + user-guide narratives.

### Known follow-ups (deferred carry-forward chores)

- **Proposal 134 baseline-bump bug-fix slice** (in scope for F-051): `specrew update` should bump `.specrew/config.yml specrew_version` to match installed module; currently doesn't. Workaround: manual edit + commit. Same family as the installed-module-bundled supported-versions.yml staleness (also resolved naturally when next Specrew release publishes with current main's pin).
- **Spec-Kit pin bump 0.8.13 -> 0.8.18** validated + landed on main (precursor chore commit `ee320e79`); installed v0.29.0 still ships with the 0.8.13 pin (publish-time snapshot). Next Specrew release will ship the 0.8.18 pin in its bundled snapshot.

## [0.28.0] - 2026-05-29

### Added

- **Feature 049 (Pipeline Hardening + Substantive Intake)** — five-iteration feature:
  - **Proposal 120 — Five-Pillar Bypass Detection (Iteration 004, FR-018..FR-022)**: governance validation now detects (1) missing `=== SPECREW HANDOFF ===` evidence at boundary/lifecycle stops, with a live producer (`Add-SpecrewHandoffEvidence`) so it fires in real runs; (2) trigger-bypass artifact gaps vs generic missing-artifact failures; (3) canonical artifacts written to ephemeral host session-scratch; (4) boundary state-advances lacking matching human verdict history (validator WARN + sync hard-block, with the stale-ahead short-circuit repaired); (5) accepted review evidence citing production files absent from the cited Tree Under Review (`Test-ReviewEvidenceTreeIntegrity`, FAIL-gates iteration-closeout). Pillars 1–3 were certified from F-047; Pillars 4–5 completed here.
  - **Proposal 141 — Crew Interaction Profile / Persona Lens Separation (Iteration 005, FR-032..FR-041)**: the four saved profile values are presented as a Crew Interaction Profile (decision areas: Product Strategy, UX/UI Design, Software Architecture, AI Delivery Planning), distinct from Specrew's internal persona lenses; surfaced as soft session guidance and hard-applied only in `/speckit.specify`; stable persisted keys + persona IDs preserved; multi-developer-safe loader/path rule.
  - **Iteration 005 closeout completion (FR-036 + FR-038 in-situ)**: the `user-profile-awareness` instruction is extracted to a canonical directive (`squad-templates/directives/user-profile-awareness.md`) referenced by all five role charters, and the Coordinator governance gains a session-start **Welcome Orientation** rule — honoring the iter-5 promise that every role (not just the Reviewer) consumes the Crew Interaction Profile. First-run setup now auto-detects non-interactive contexts (`-NonInteractive:([Console]::IsInputRedirected)`) so `specrew start` no longer hangs on `Read-Host` in CI/non-TTY, guarded by a regression test wired into the Contract lane.
  - **Persona-driven `/speckit.specify` intake engine + data architecture + user-profile persistence (Iteration 003, FR-008..FR-011, FR-023..FR-031)**.
  - **Docker pre-publish version-update verification harness (Iteration 1)** and **durable troubleshooting guide (Iteration 2)**.

### Changed

- `capacity_per_iteration` formalized at **25** story points for the **self-host repo only** (was a temporary bump for F-049 Iteration 003, whose real 23.45 SP load proved 20 insufficient). The shipped default for new downstream projects intentionally remains **20** (templates/iteration-config.yml + extension.yml `default_per_iteration`).

### Known follow-ups (deferred carry-forward chores)

- **Framework-fix slice** *(still deferred)*: B-001 (duplicate `Get-ObjectPropertyString` with `-Names` vs `-PropertyNames` — later shadows former) + A-001 (`Get-QualityEvidenceContent` StrictMode crash on the `| Gate | Target | Notes |` quality-gate convention, blocking scaffold/mechanical/reviewer-artifact generation).
- **Validator hygiene — RESOLVED via PR #1153 (Proposal 144)**: closed/historical iterations are no longer FAILed by a later capacity-baseline change. The validator now enforces `iteration-config` capacity only for in-flight iterations (`planning`/`executing`); everything past implementation is grandfathered against its own stated capacity (durable closed-iteration index as belt-and-suspenders). The 29-iteration / 58-line capacity-drift set cleared to 0.
- **Capacity baseline revert (queued slice)**: revert self-host `capacity_per_iteration` 25 → 20. The 20 cap is intentional (AI scope/context-sized); F-049 Iteration 003's 23.45 SP load should have been *split*, not accommodated by raising the cap. Iteration 003 stays grandfathered by the Proposal-144 rule (protected in both baseline directions).
- **Proposal 143 — no longer required for F-049**: FR-038 in-situ is closed by the Iteration 005 directive refactor + Coordinator Welcome Orientation (above). Proposal 143 still ships post-F-049/F-050 as the *richer* surface (CLI reset path, audit trail, structured Welcome Orientation with Unicode rendering, cross-platform polish) — not blocking.

## [0.27.6] - 2026-05-26

### Added

- **Feature 048 (Beta-Before-Stable SDLC Discipline)**: Codifies the beta-before-stable release discipline, including coordinator feature-closeout prompts splitting agent execution vs human approvals/PASS-FAIL, and release-discipline documentation in `docs/release-discipline.md` with integration tests.

## [0.27.5] - 2026-05-26

### Fixed

- **Deploy script tolerance for missing optional source items**: `extensions/specrew-speckit/scripts/deploy-speckit-extension.ps1` now differentiates required vs optional items in `$itemsToCopy`. Optional items (only `hooks/` today) that are absent from the installed package are logged as `skipped-missing-source` and skipped; required items (`commands`, `extension.yml`, `README.md`, `scripts`, `templates`, `squad-templates`) that are absent throw with a clear "installed module appears corrupt" error, surfacing future packaging regressions loudly rather than silently masking them. Empirically motivated by tester report 2026-05-26: `specrew update` on installed v0.25.0 crashed at `Get-Item -LiteralPath ...\hooks` because PSGallery/NuGet packaging silently drops `.gitkeep`-only directories, leaving installed packages without the `hooks/` directory the deploy script unconditionally iterated. Affects v0.25.0 through v0.27.4. Regression test verifies (1) deploy succeeds when optional `hooks/` is missing + logs the skipped-missing-source action, (2) items past `hooks/` still deploy (graceful degradation), AND (3) required missing items throw with a clear error. Test added to `.github/workflows/specrew-ci.yml` deterministic gate and `tests/README.md` listing. Mirror-parity restored across `extensions/` and `.specify/extensions/`. Version bumped to `0.27.5`.

## [0.27.3] - 2026-05-26

### Fixed

- **Feature 047 (Trust-Hardening Bug-Bash Bundle)**: Adds WARN-only governance checks for missing Specrew handoff evidence, post-compaction handoff drops, canonical artifacts written under ephemeral host scratch paths, missing Mermaid blocks in `review-diagrams.md`, and internal feature/proposal references inside `=== SPECREW HANDOFF ===` blocks. Reviewer scaffolding now emits Mermaid fallback skeletons, reviewer charters require Mermaid diagrams instead of ASCII trees, empty skill roots are treated as missing so auto-repair runs, feature-closeout handoffs carry the push/PR/review/merge SDLC sequence, and `tasks-progress.yml` regeneration derives completed status from `tasks.md` instead of resetting finished iterations to pending. Version bumped to `0.27.3`; mirror-parity and integration fixtures cover the trust-hardening slice.

## [0.27.1] - 2026-05-25

### Fixed

- **Feature 045 (v0.27.1 Bug-Fix Bundle)**: Closes the 7-item post-v0.27.0 patch set across two iterations. CLI version handling now accepts top-level `specrew --version` and `specrew -v` aliases with parity to `specrew version`, and suppresses the version-warning path when the installed version is determinable. `specrew start` now auto-repairs missing managed skill-catalog roots before normal continuation, while `specrew init` treats missing skill catalogs as a deployable gap on the non-force path and validates repaired roots on the force path. Brownfield bootstrap now treats existing baseline `.squad/agents/` roles as canonical project source only for self-hosting projects that also contain `extensions/specrew-speckit/`; non-self-hosting projects still report those managed-role collisions as conflicts. Operator docs now cover normal update, package-manager `-Force`, `-SkipPublisherCheck` risk boundaries, and when to rerun `specrew init` or `specrew init -Force` after an update. Stale findings F6-F7 are closed through the iteration 002 finding ledger without adding runtime behavior. Evidence: `specs/045-v0271-bugfix-bundle/iterations/001/` and `specs/045-v0271-bugfix-bundle/iterations/002/`.

## [0.27.0] - 2026-05-24

### Added

- **Feature 043 (Multi-Host Onboarding + Selection Flow)**: Ships the user-facing slice of Proposal 104 — host-history persistence (`.specrew/host-history.json`), `specrew host list/use/status` CLI surface, host-selection priority chain (--host flag → host-history → first-run probe → non-TTY guidance), and `host_resolution` field on `start-context.json`. 9 of 13 FRs shipped; Category A coordinator-content migration (FR-008/009/011) deferred to follow-up. See `specs/043-multi-host-onboarding/` for iteration artifacts.

- **Feature 044 (Per-Host Architecture Refactor)**: Proposal 108 implementation across 5 iterations on the `multi-host-integration-refactor` branch:
  - **iter-001** (architectural payoff): Per-host package registry + 4 host packages with handlers + registry-driven shims replacing host-coupled scripts + `scripts/specrew-init.ps1` split into 9 focused files under `scripts/init/` + 5th contract function `Install-<Kind>CrewRuntime` + canonical `.specrew/team/agents/<role>.md` source-of-truth + per-host translation on every `specrew start`. Closed with 22 known issues from 4-agent deep review.
  - **iter-002** (deep-analysis cleanup): All 22 deep-review findings closed in single commit — BUG tier (Copilot CrewRuntimePath, AgentDir Open-Closed seam, A-1 host-gate cross-feature fix), WARN tier (contract doc rewrite, sentinel + sidecar pattern for Copilot, auto-seed canonical, marker-walk path resolution, 3 doc fixes, test promotion), NIT tier (dedup helpers, dead code, stale comments, validator gap).
  - **iter-003** (manual-test repair): 5 Tier A bugs from user's first multi-host dogfood (Copilot + Claude + Codex on greenfield projects) — SKILL.md YAML frontmatter, Crew-neutral bootstrap message, hardening-gate first-run binding, retro Phase Baseline tolerance, scaffold-feature-closeout-dashboard PassThru.
  - **iter-004** (host UX improvements — first LIVE-TRACKED iteration): Numbered menu for `specrew start` host selection; `specrew host list` two-group output (Installed first, then "not installed" with install URLs); BinaryAliases now probed alongside Binary in all 3 detection sites.
  - **iter-005** (pre-PR release prep — this release): Antigravity launch shape fix (`agy -i <prompt> --add-dir <path> [--dangerously-skip-permissions]` per verified `agy --help` output); module version bump to v0.27.0; automated regression tests for iter-003/004 fixes; documentation audit + Crew-language sweep across README + getting-started + user-guide.

- **Methodology demonstration**: F-044's 5-iteration arc demonstrates the textbook Specrew review-gate-followed-by-fix-slice pattern. iter-001 closes honestly with known issues; iter-002 closes the 22 deep-review findings; iter-003 closes 5 manual-test bugs; iter-004 is the first LIVE-TRACKED iteration (plan-before-code, real variance data); iter-005 ships release prep + remaining UX fix. iter-001/002/003 plans were retroactive backfills (documented as methodology debt in retros); iter-004+ are live-tracked.

- **Versioning note**: This branch bumps minor from 0.26.0 to 0.27.0 following the current incremental pattern. The historical feature-aligned convention (F-019 → 0.19.0 etc.) drifted at v0.24.x where multiple features bundled into single minor versions; F-040 → v0.26.0 reflects this drift carried forward. Restoring the convention is queued as a separate methodology decision; this release ships under the current pattern.

## [0.26.0] - 2026-05-23

### Added

- **Feature 040 (Multi-Host Launch Path)**: First tactical MVP slice of Proposal 024 (Multi-Host Runtime Abstraction). `specrew start --host claude|codex` launches the alternate CLI with Specrew's bootstrap context; `--host copilot` (default) preserves verbatim launch behavior. Per-host launch invocations verified via 2026-05-23 multi-host research wave (Claude `claude -p --add-dir`, Codex `codex exec --cd`). Per-host flag translation framework (`scripts/internal/host-flag-translation.ps1`) covers `--remote` (Copilot→`--remote`, Claude→`--remote-control`, Codex→warn-and-continue), `--allow-all` (per-host permission flag), and `--autopilot` (Copilot-native; drops with notice on Claude; folds into Codex `--full-auto`). Universal coordinator-prompt header rewrite (`"You are the Crew team coordinator..."` per FR-011 — INDEX.md 2026-05-21 terminology alignment) applied to ALL hosts including Copilot. Squad-runtime-path directive strip for non-Copilot hosts only (FR-012). Codex agent receives `pwsh -File ...` boundary-advance instructions in place of slash-command refs (Codex has no user-defined slash-command surface — FR-014). Cooperative-vs-runtime enforcement asymmetry documented; runtime upgrade tracked as Proposal 105 (FR-015). Per-host skill verification (`Test-HostSkillRoot`) emits non-fatal warnings on missing skill catalogs. `.specrew/start-context.json` gains additive fields `selected_host`, `available_hosts`, `crew_runtime_status` — backwards-compatible with F-039 schema v2. Antigravity and `--host auto` accepted by parser but rejected with explicit "deferred" guidance pointing to follow-up small-fix slice / Proposal 104. Integration test suite at `tests/integration/multi-host-launch-path.tests.ps1` (15 assertions) covers all 17 ACs. Iteration 001 delivery: 15.25 SP planned, single iteration covering FR-001 through FR-015 + AC1-AC17. New helper scripts: `scripts/internal/detect-hosts.ps1`, `scripts/internal/host-flag-translation.ps1`, `scripts/internal/coordinator-prompt-surgery.ps1`. See Proposal 069 (source spec, now status:shipped), Proposal 024 (4-slice ladder — F-040 is Slice 0), Proposal 104 (UX layer follow-up), Proposal 105 (runtime hook enforcement follow-up).

- **proposals: add 105 — Host-Native Hook Deployment for Runtime Boundary Enforcement**: Drafted during F-040 plan-boundary review when the cooperative-vs-runtime enforcement asymmetry surfaced. Proposes deploying Claude Code's `.claude/settings.json` hook entries (PreToolUse / SubagentStart / Stop / PostToolUse) that call into existing F-039 authorization helpers, elevating boundary enforcement from cooperative to runtime on hook-supporting hosts. ~14-16 SP, Phase 2 candidate.

- **proposals: add 104 — Multi-Host Onboarding + Selection Flow**: Addresses 6 explicit architectural questions from the 2026-05-23 multi-host research session. Decision matrix: lazy init, last-host default via `.specrew/host-history.yml`, first-run PATH probe + offer-to-choose, host movement supported / concurrent deferred, hybrid migration (Category A → `.specrew/coordinator/`; Category B stays host-native). 4-slice abstraction ladder spreading 65 SP of Proposal 024 across 069 + 104 + 024 partial + 024 full. ~8-12 SP, Phase 2 candidate.

- **proposals: enrich 024 / 068 / 069 / 070 with 2026-05-23 multi-host research findings**: Five-agent parallel research wave (Claude Code, Codex CLI, Google Antigravity, internal Specrew/Squad coupling audit, Claude Code follow-up). Proposal 024 gains full Abstraction Surface Inventory + 9-helper API + lifecycle-hook audit finding ("Specrew uses no Squad hooks — any host that runs PowerShell + slash commands can substitute in"). Proposal 069 gets verified per-host launch surfaces + Antigravity as 4th target. Proposal 068 gains per-host `selector_strategy` enum + Claude `opusplan` primitive + 2026-06-18 Gemini deadline. Proposal 070 gets per-host reported-token surface inventory.

### Fixed

- **F-040 tip-calc-v2 + codex-test dogfooding Wave B/C/D bundle (3 batches, 7 fixes)**: Second round of empirical fixes from running `specrew start --host claude` against `tip-calc-v2` (Claude session) and `specrew start --host codex` against `codex-test` (Codex session), 2026-05-23/24. All non-binary-breaking; ride with the Wave A bundle. **Wave B — mandatory pre-implementation review artifact set (coordinator-prompt rule 54)**: Adds rule 54 to `scripts/specrew-start.ps1` (the coordinator prompt). After `/speckit.plan` produces `plan.md`, the Crew MUST ensure all four of `data-model.md`, `quickstart.md`, `contracts/<feature>.md`, and `review-diagrams.md` exist under `specs/<feature>/` BEFORE proceeding to `/speckit.tasks`. Each is documented with an embedded template the Crew copies. Closes the empirical gap "I see only some of the md files compared to what we have in Specrew itself ... some should be there to assist the review after plan before implement" (tip-calc-v2 2026-05-24). **Wave C1 — validator error messages list canonical token sets**: `validate-governance.ps1` (+ mirror) error text for iteration `Status` and task `Status` now includes the full allowed-token list. Empirical: tip-calc-v2 Crew hit `invalid status 'in_progress'` (underscore vs hyphen) repeatedly; the canonical set is now visible directly in the failure message. **Wave C2 — distinguish "missing on disk" vs "stale/unparseable" in session-state recovery messages**: `Get-SpecrewSessionStateSnapshot` now surfaces `prompt_path` / `context_path` / `identity_path` so `Test-SpecrewSessionStateConsistency` can call `Test-Path` against each entry and pick the right message. Closes the misleading "missing or unreadable" message that fired even when the file was present but had stale frontmatter (tip-calc-v2 dogfooding 2026-05-23/24). **Wave C3 — Quick Reference shows canonical script parameters**: Coordinator prompt's "Governance scripts" table now includes parameter names with each row (`-IterationDirectory` on the four reviewer/retro/review scaffolders; `-ProjectPath` + `-FeatureId` on the closeout-dashboard scaffolder), plus an inline "Param is `-IterationDirectory`, NOT `-SpecDirectory`" disambiguator (the `-SpecDirectory` form is only used by `scaffold-iteration-artifacts.ps1`). **Wave D — web-form feature pitfall + acceptance-evidence note in Common pitfalls**: New bullet about HTML form Enter-key submission semantics (browsers reload to `action` URL on Enter inside `<input>` → wipes computed output unless `event.preventDefault()` or `<input type="button">`). Second new bullet establishes the canonical evidence layer for browser features: screenshot/recorded interaction of golden path AND Enter-key behavior — `Invoke-WebRequest` against the static HTML proves the file deployed, NOT that the feature works. Both pitfalls were dominant bug classes across tip-calc-v2 + calc-v2 dogfooding. **tests update**: `tests/integration/bootstrap-to-iteration.ps1` security-concern row pattern updated from `tbd` to `addressed` to match the Wave A3 canonical-status fix. Mirror parity preserved across `extensions/` + `.specify/extensions/` for validate-governance.ps1. Empirical motivation + per-fix root-cause in `specs/040-multi-host-launch-path/iterations/001/retro.md` § "Addendum: Post-Ship Dogfooding (tip-calc-v2 + codex-test, 2026-05-23/24)".

- **F-040 calc-v2 dogfooding fix bundle (3 phases, 14 fixes)**: Real-launch testing of `specrew start --host claude` against a fresh greenfield project (`C:\Temp\specrew-multi-host-calculator-v2`, 2026-05-23) exposed a cluster of mechanical and methodology gaps. All fix-now per F-040-not-shipped no-backward-compat directive. Phase A (commits `a45232af` on main + `b1486f4c` on `040-multi-host-launch-path`, 5 fixes): (1+8) coordinator-prompt rules 45-47 mandating boundary commits + mandatory `=== SPECREW HANDOFF ===` block at every stop and lifecycle-end — closes the "didn't say why it stopped" gap; (2) host-aware routing fallback (Proposal 107 implementation) — `--host claude` promotes claude into `$enabledAgents` even when config-disabled, fallback priority becomes `@(selectedHost, copilot, claude, codex) | unique` instead of always copilot-first; (3) F-033 markdownlint gate working-tree fallback in `Get-ChangedMarkdownFiles` — fires on greenfield + uncommitted changes instead of silent no-op; (4) `boundary_enforcement` block initialized on every `specrew start`, not gated on `$SessionState -ne $null` (greenfield-new no longer needs manual migration to authorize first boundary); (9) `Get-BaselineRef` resets `$LASTEXITCODE` after `git rev-parse HEAD` to prevent zero-commit 128 leak. Phase B (commit `7f6536b2`, 5 fixes): (5) `Get-HardeningGateContent` emits canonical 9-column Concern Review schema (Status / Evidence Basis / Runtime Evidence Status / Expected Controls / ...) with canonical default statuses, not the placeholder `tbd` that validator rejects; (6) `scaffold-iteration-plan.ps1` stub now carries an HTML comment block naming valid iteration + task Status values (planning|executing|reviewing|retro|complete|abandoned; planned|in-progress|done|...); (7) `validate-governance.ps1` `Get-IterationTargets` emits `[validator-info]` (dark-yellow) instead of throwing `FAIL` when no iteration plan.md exists yet — pre-implement is a normal state; (10) YAML frontmatter added to `specrew-capacity-planning`, `specrew-drift-check`, `specrew-traceability-check` skill templates + `.copilot/skills/` mirrors (eliminates 3× WARN messages at start); (11) drift-log scaffold no longer has its own MD032 violation and now carries an HTML comment hint explaining the colon+blank-line+list pattern with BAD/GOOD example. Phase C (commit `162bcdb9`, 3 fixes): (A) `Get-ReviewerCloseoutDiffArtifacts` rewritten to union committed-diff (when BaselineRef resolves) + `git ls-files -m` + `git ls-files --others --exclude-standard` — same brownfield-fallback pattern as Phase A's Fix #3; closes the silent skip that let calc-v2 close a code-touching iteration with zero `code-map.md` / `coverage-evidence.md` / `reviewer-index.md` / `review-diagrams.md` / `dependency-report.md`; (B) auto-render dashboards at iteration-closeout and feature-closeout boundary-sync — new `Invoke-SpecrewAutoRenderDashboard` helper in `sync-boundary-state.ps1` shells out to `specrew-where.ps1` with the right `--capture-kind` + `--output-path` + `--preserve-existing-artifact` so `iterations/<NNN>/dashboard.md` and `closeout-dashboard.md` are produced automatically (inline-ships the slice of Proposal 046 that addresses the most common user-pain — calc-v2 produced none of these); (C) `scaffold-governance.ps1` writes a minimal `.specrew/roadmap.yml` stub during `specrew init` so the dashboard's ROADMAP section has content in fresh projects (inline-ships the stub-bootstrap slice of Proposal 057; the full input-adapter system stays draft for the formal proposal). Empirical motivation + per-fix root-cause analysis in `specs/040-multi-host-launch-path/iterations/001/retro.md` § "Addendum: Post-Ship Dogfooding (calc-v2, 2026-05-23)".

## [0.25.0] - 2026-05-22

### Added

- **Feature 039 (Launch-Mode Boundary Enforcement)**: Delivered the complete Proposal 065 implementation slice advancing the nine-boundary enforcement architecture from spec to production via integration testing and review. Added schema-v2 `boundary_enforcement` helpers, canonical nine-boundary normalization (including `before-implement`), deterministic authorization directives/sentinels, session-scoped bypass activation with mandatory `--reason`, enforcement-event ledger writes, `specrew where` enforcement summary lines, nine boundary-command authorization gates, AC1-AC11 integration coverage (including the 2026-05-22 clarify→plan→tasks replay incident), Proposal 090 closeout-lifecycle-sync integration, and mirror-parity updates across `extensions/` + `.specify/`. Iteration 001 delivery: 7.0 SP planned / 7.0 SP actual / 0.0 SP variance. Review-approved; retro complete; feature-closeout authorized 2026-05-22 per user verdict. Ships as v0.25.0 feature baseline per Proposal 001 version-numbering discipline.

- **chore(speckit-max-tested-bump-0.8.13)**: Bumped `scripts/internal/supported-versions.yml` `speckit.max_tested` from `0.8.12` → `0.8.13`. Spec Kit 0.8.13 (released 2026-05-21) was assessed SAFE per static-evidence review of the release notes: bug fixes (while-loop iteration-0 stale step #2662, catalog reader boolean priority #2589, CLI exception diagnostics #2602), docs corrections (README directory hierarchy #2639), a Spec-Kit-managed Agent Governance extension bump (v1.2.0 — Specrew's own extension hooks unaffected), and Spec-Kit-internal CI additions (community-catalog workflows #2655, diff whitespace check #2572). No changes to the extension hook contract (`before_plan` / `after_tasks` / `before_implement`), no changes to the `extension.yml` schema, no changes to the `/speckit.*` slash-command interface. Declares Spec Kit 0.8.13 as Specrew-validated per Rule 15 version-management discipline. Chore commit; no proposal entry; ships ahead of the v0.25.0 bundle so it starts from a clean baseline.

- **feat(governance): Proposal 082 Tier 1 — Boundary Commit + Upstream Push Discipline (text-only methodology additions)**: Adds explicit instructions across the Crew's governing surfaces — coordinator governance prompt (new rule 14B at the same authority level as 14A), all 5 baseline agent charters (per-role responsibilities), and `docs/user-guide.md` (new "Boundary Commit Discipline" section with three-tier enforcement plan). Rule 14B mandates: at EVERY lifecycle boundary, the Crew commits the boundary-phase work in semantic commit groups BEFORE invoking `Invoke-SpecrewBoundaryStateSync`; pushes to origin AFTER each commit; verifies `git rev-parse HEAD == git rev-parse origin/<feature-branch>` BEFORE signaling boundary readiness. Per-role responsibilities: Implementer primary committer with semantic groups + immediate push; Spec Steward oversees boundary cleanliness + verifies push parity; Reviewer rejects PRs containing WIP at PR-open time as a hard reject; Retro Facilitator records `boundary-commit-discipline-violations` count as a standard retro signal; Planner anticipates commit cadence in plan.md output. Mirror parity preserved across `extensions/specrew-speckit/` + `.specify/extensions/specrew-speckit/` (6 files, SHA256-verified). Test suite at `tests/integration/boundary-commit-discipline.tests.ps1` (9 test groups) verifies methodology-surface presence + mirror parity + terminology compliance. Empirical motivation: 4 boundary-discipline rejection cycles in F-029 + 1 in F-030/083, all stemming from absence of explicit commit-discipline instructions in any Crew-governing surface (grep returned zero matches pre-082). Tier 2 (validator rule for `boundary-wip-uncommitted` at warning severity, ~6 SP) and Tier 3 (hard enforcement in `Invoke-SpecrewBoundaryStateSync` + auto-push hook, ~10 SP) ship in later releases. See Proposal 082 + spec at `file:///C:/Dev/Specrew/specs/031-commit-push-discipline/spec.md`.

- **chore(speckit-max-tested-bump)**: Bumped `scripts/internal/supported-versions.yml` `speckit.max_tested` from `0.8.11` → `0.8.12`. Spec Kit 0.8.12 (released 2026-05-20) was assessed SAFE per static-evidence review: no changes to extension hook contract (`before_plan` / `after_tasks` / `before_implement`), no changes to `extension.yml` schema, no changes to `/speckit.*` slash-command interface; the release is a refactor-and-polish (`CatalogStackBase` consolidation, `integration: "auto"` workflow default, Codex dot-to-hyphen render note). Declares Spec Kit 0.8.12 as Specrew-validated for the v0.24.2 release per Rule 15 version-management discipline. Chore commit, no proposal entry; rides with the v0.24.2 reliability bundle.

- **chore(version-info-supported-vs-latest)**: `specrew update --info` now distinguishes Specrew-validated `LatestSupported` (max_tested) from `UpstreamLatest` (advisory) for Spec Kit and Squad. New module-side declaration at `scripts/internal/supported-versions.yml` ships with the module (maintainer-managed); reads min/max per dependency. Four-state status replaces the prior two-state (`current` / `update-available`) with `current`, `update-available-supported`, `ahead-of-supported`, `behind-supported`. Advisory line surfaces when upstream-latest exceeds max_tested, explaining "Specrew has validated only through X.Y.Z" so users do not silently adopt untested upstream versions. New `--upstream-latest` flag opts into the historical behavior (upgrade-target = upstream-latest). Default upgrade target is now `max_tested`, preventing accidental upgrades to versions Specrew has not validated. Hardcoded `$minimumSpecKitVersion = '0.8.4'` and `$minimumSquadVersion = '0.9.1'` constants removed from `scripts/specrew-update.ps1`; both now sourced from the shipped declaration with a graceful fallback (warning + two-state behavior) when the file is missing or malformed. New test suite `tests/integration/version-info-states.tests.ps1` covers four-state logic, parser correctness, env-override hooks (`SPECREW_SUPPORTED_MAX_SPECKIT` / `SPECREW_SUPPORTED_MAX_SQUAD`), and missing/malformed-file fallback. Small-fix slice per Proposal 067. See Proposal 079.

- **Feature 028 (Review Evidence Integrity)**: Added pre-review commit gate validator rule, form-vs-meaning parity helper function, scaffolder defensive warnings, and idempotent review artifact regeneration with `-Force` flag. The pre-review commit gate (`Test-PreReviewCommitGate` rule in `validate-governance.ps1`) blocks iteration advancement from implement→review when iteration artifacts declare completed work but committed file changes in git diff are empty (form-vs-meaning gap). The reusable `Test-FormMeaningParity` helper (in `shared-governance.ps1`) compares declared vs. observed metrics and returns structured gap severity (error for zero-diff, warning for partial mismatch, info for no gap). Review artifact scaffolder (`scaffold-reviewer-artifacts.ps1`) emits prominent gap warnings at the top of `code-map.md`, `dependency-report.md`, `coverage-evidence.md`, and `review-diagrams.md` when form-vs-meaning gap is detected. Scaffolder gains `-Force` switch with interactive confirmation prompt (`-Confirm:$true` by default) and non-interactive escape hatch (`-Confirm:$false` for CI/CD) to enable safe re-run after late commits. Integration test suite in `tests/integration/review-evidence-integrity.tests.ps1` validates helper API contract, composition stability for Proposal 030, and core detection logic. Empirical motivation: 2026-05-21 smoke trial revealed empty review artifacts when implementation was late-committed after scaffolding; iteration appeared "complete" with zero evidence. This feature enforces the review-boundary invariant that implementation work must be committed before review evidence can be scaffolded. See Proposal 073.

### Changed

- **feat(governance): Proposal 089 — PR Review Integration (Minimal Viable Slice)**: Institutionalizes the GitHub Copilot review discipline that drove the entire v0.24.3 process-optimization bundle. Adds 2 helpers to `shared-governance.ps1` (+ mirror): `Get-SpecrewPrReviewResolutionPath` returns the conventional `specs/<feature>/iterations/<N>/pr-review-resolution.md` artifact path; `Test-HostProvidesAutomatedPrReview` detects whether the current repo has automated review available (heuristic: `gh` CLI on PATH AND git remote URL contains `github.com`). Returns hashtable `@{Active, Host, Reviewer}`. Falls through to `Active=$false` for other hosts (GitLab/Bitbucket detection coming in future PRs). New non-blocking validator surface: after target enumeration, scans each iteration's state.md for PR/Copilot mentions; if host has auto-review AND `pr-review-resolution.md` is missing, emits `[pr-review-soft-warning] ...` to stdout. Soft = informational only, does NOT contribute to exit code (FR-004) — explicit deferral of hard-blocking gate to follow-up Proposal 089 Pillar 2 work. Composes with prior bundle slices: Proposal 084 lock primitive, Proposal 086 P1 cache, Proposal 086 P5 detector pattern. New integration tests at `tests/integration/pr-review-integration.tests.ps1` (7 assertions). Empirical motivation: every PR in this v0.24.3 bundle (#627, #661, #695) had Copilot findings addressed before merge; the discipline is now visible to the validator so future maintainers don't need live prompting. Mirror parity preserved. See Proposal 089 + spec at `specs/038-pr-review-integration/spec.md`. **This is the final feature of the v0.24.3 process-optimization bundle.**

- **feat(performance): Proposal 086 Pillar 5 — Validator Repetition Detector**: Adds a lightweight invocation log at `.specrew/.cache/last-commands.log` (gitignored under existing P1 cache rule, JSON Lines, FIFO eviction at 20 entries, file-locked via Proposal 084's `Invoke-WithFileLock`). At start of `validate-governance.ps1` main flow, the validator computes `target_hash = SHA256(sorted IterationPath array)` and `code_hash = Get-ValidatorCodeHash` (reuses Pillar 1 helper), tests for consecutive matching entries via `Test-SpecrewCommandRepetition`, emits `[validator-repetition-warning] Detected N-consecutive invocation against unchanged code...` when the count reaches 3, then logs its own invocation via `Add-SpecrewCommandInvocation`. Entire detector wrapped in try/catch (non-blocking per FR-005). 4 new helpers in `shared-governance.ps1` (+ mirror): `Get-SpecrewCommandLogPath`, `Add-SpecrewCommandInvocation`, `Get-SpecrewRecentCommandInvocations` (leading-comma return wrap prevents PowerShell single-element-array auto-unrolling), `Test-SpecrewCommandRepetition`. Composes additively with Proposal 086 P1 (cache makes the repetition cheap; detector flags it as questionable). New integration tests at `tests/integration/validator-repetition-detector.tests.ps1` (8 assertions including FIFO + streak-reset + corrupt-log resilience). Empirical motivation: 2026-05-22 Crew session ran validator integration tests 4× against essentially unchanged code (~80 min of wall-clock); detector would have flagged the 3rd run. Pillars 2 (Rule applicability), 3 (Metadata cache), 4 (Batched state writes) of Proposal 086 explicitly out of scope — each requires larger refactors and ships as separate follow-up features. See Proposal 086 Pillar 5 + spec at `specs/037-validator-repetition-detector/spec.md`.

- **feat(performance): Proposal 085 — Closed-Iteration Index (Skip Closed Iterations in Validator)**: Adds `.specrew/closed-iterations.yml` (committed, append-only, multi-dev safe via file lock) that records `{feature, iteration, closed_at}` for every closed iteration. Validator's full-repo target enumeration filters out closed iterations unless `-IncludeClosed` is set. Five new helpers in `shared-governance.ps1` (+ mirror): `Get-SpecrewClosedIterationIndexPath`, `Get-SpecrewClosedIterationIndex`, `Test-SpecrewIterationClosed`, `Add-SpecrewClosedIterationEntry` (idempotent + `Invoke-WithFileLock` from Proposal 084), `Get-SpecrewClosedIterationFromStateFile` (heuristic detector). `validate-governance.ps1` (+ mirror) gains `-IncludeClosed` switch (opt-in to validate all including closed) + `-RebuildClosedIndex` switch (walks `specs/*/iterations/*/state.md` to regenerate index from scratch — use after deletion or staleness). `Invoke-SpecrewBoundaryStateSync` at `iteration-closeout` boundary calls `Add-SpecrewClosedIterationEntry` (wrapped in try/catch with `Write-Warning` fallback — non-fatal). Initial backfill: ran `-RebuildClosedIndex` to seed 41 currently-closed iterations into the index. Closed-iteration filter banner: `[validator-scope] closed-iteration filter: N closed iterations skipped (use -IncludeClosed to validate them)`. Composes with Proposal 083 (changed-only common path naturally skips closed; this proposal handles the full-repo fallback path) and Proposal 084 (closed-skip reduces `$targets` BEFORE parallel loop sees it; parallel + closed-skip compose additively). New integration tests at `tests/integration/closed-iteration-index.tests.ps1` (10 assertions including idempotency + boundary-sync integration). Empirical: full-repo validator now skips 41 closed iterations, validating only ~12 active ones. Mirror parity preserved. See Proposal 085 + spec at `specs/036-closed-iteration-index/spec.md`.

- **feat(performance): Proposal 084 — Validator Iteration Parallelization**: Refactors `validate-governance.ps1` iteration loop to a serial pre-pass + parallel-misses pattern. Pre-pass reads the F-034 cache for each target; hits served immediately, misses fanned out via `ForEach-Object -Parallel { pwsh -File validate-governance.ps1 -IterationPath X -NoParallel } -ThrottleLimit $ThrottleLimit`. Each parallel subprocess writes its result to the shared `.specrew/.cache/validator-cache.json` via a new `Invoke-WithFileLock` helper in `shared-governance.ps1` (+ mirror) that acquires an exclusive `[System.IO.FileStream]` with `FileShare::None`, retries up to 10× / 100ms on contention, releases in `finally`. `Set-ValidatorCacheEntry` body now wraps read→mutate→write atomically in `Invoke-WithFileLock` (8 concurrent processes preserve all entries — verified by integration test). After parallel pass, parent re-reads the cache for results; failed subprocesses generate synthetic `parallel-subprocess-error` entries via `Add-RepoStructuredValidationFailure`. New `-NoParallel` switch + `-ThrottleLimit` int (default 6) parameters added to `validate-governance.ps1` (+ mirror). PS<7 or `-NoParallel` or single-miss runs fall back to original serial path. Banner `[validator-parallelism] N targets, M cache hits, K misses parallelized (throttle=…)` emitted when parallel path engaged. Output rendered in deterministic target order. New integration tests at `tests/integration/validator-parallelization.tests.ps1` (12 assertions, including 8-process concurrent-write soak). Empirical motivation: cold-cache 44-iteration corpus at throttle 6 projects ~5× speedup over the serial baseline; warm-cache runs preserved by the pre-pass cache check (no subprocess overhead). Subprocess approach chosen over in-process runspaces to avoid the ~50-helper extraction refactor; trade-off documented in spec.md Clarifications. See Proposal 084 + spec at `specs/035-validator-iteration-parallelization/spec.md`.

- **feat(performance): Proposal 086 Pillar 1 — Validator Result Memoization**: Adds a per-iteration validator result cache at `.specrew/.cache/validator-cache.json` (gitignored, per-developer) keyed by SHA256 composite of `(iteration content hash + validator code hash)`. Edit-validate-edit loops drop from ~30s to <100ms on cache hits — empirical smoke test measured **~127× speedup** (12.7s → 0.1s) on the F-034 iteration itself. Five new helpers in `shared-governance.ps1` (+ mirror): `Get-ValidatorCachePath`, `Get-ValidatorCodeHash`, `Get-ValidatorCacheKey`, `Get-ValidatorCacheEntry`, `Set-ValidatorCacheEntry`. `Set-ValidatorCacheEntry` enforces 500-entry LRU eviction by `last_access_at` timestamp. Validator code hash change wipes the cache wholesale (correctness over performance). `validate-governance.ps1` (+ mirror) integrates the cache at the start of the per-iteration loop and adds a `-NoCacheRead` switch parameter that forces fresh validation while still writing the result. `.gitignore` adds `.specrew/.cache/` so the per-developer cache stays local. New integration tests at `tests/integration/validator-memoization.tests.ps1` (9 assertions). Mirror parity preserved. Empirical motivation: F-030/083 session burned ~80 of 113 min on 4× redundant validator integration test runs that would have been cache hits with this slice. See Proposal 086 Pillar 1 + spec at `specs/034-validator-memoization/spec.md`. Pillars 2 through 5 of Proposal 086 (rule applicability, metadata cache, batched state writes, repetition detector) ship in later slices.

- **feat(governance): Proposal 088 — Markdown Lint Pre-Boundary Auto-Fix Discipline**: Adds a pre-sync gate to `Invoke-SpecrewBoundaryStateSync` that runs `markdownlint-cli --fix` on changed `.md` files BEFORE any state-file writes. Eliminates the catch-fix-retry cycle for markdown lint violations (3 PRs hit this in one day, costing ~30 min wall-clock; 47 violations total). Two new helpers in `shared-governance.ps1` (+ mirror): `Get-ChangedMarkdownFiles` (reuses Proposal 083's `Get-SpecrewLocalScopeBaseRef` for scoped diff identification) and `Invoke-MarkdownLintAutoFix` (runs `npx --yes markdownlint-cli --fix`, detects auto-fixes via SHA256 hash compare before/after, collects unfixable violations via no-fix pass, gracefully degrades when npx unavailable). New `Invoke-PreBoundaryMarkdownLintGate` function in `scripts/internal/sync-boundary-state.ps1` called at the START of `Invoke-SpecrewBoundaryStateSync` BEFORE state-file writes. On auto-fix: throws with directive "commit the fixes as `chore(lint):` and re-run sync." On unfixable: throws with `file:line: rule` messages. On `npx` unavailability: emits `[markdownlint-gate] markdownlint-cli unavailable; skipping gate (warning)` and proceeds. Integration tests at `tests/integration/boundary-sync-markdownlint-gate.tests.ps1` (7 assertions). Mirror parity preserved for `shared-governance.ps1`. Empirical motivation: PR #424 (15 MD032), commit `2c2ef23` (10 MD027 + MD032), PR #462 (22 MD047 + MD009 + MD032). After 088 ships, all 47 violation classes would have been caught at boundary-sync time. See Proposal 088 + spec at `specs/033-markdown-lint-pre-boundary/spec.md`.

- **feat(governance): Proposal 090 — Closeout Lifecycle Sync Commands (Structural Fix for Crew-Bypass Bug Class)**: Closes the architectural gap where the closeout half of Specrew's lifecycle (review-signoff, retro, iteration-closeout, feature-closeout) had no automated sync coverage. Adds 4 new sync command files at `extensions/specrew-speckit/commands/speckit.specrew-speckit.sync-{review-signoff,retro,iteration-closeout,feature-closeout}.md` (and mirror), registers them in `extension.yml` `provides.commands`, extends the canonical boundary ValidateSet in `scripts/internal/sync-boundary-state.ps1` (lines 188, 222, 670) to include `retro` as a first-class boundary, and adds the `Test-SessionStateBoundaryCanonical` validator rule to `validate-governance.ps1` (+ mirror) catching non-canonical boundary strings (e.g., `feature-closed`, `iteration-closed`) AND `session_state_active=true` combined with `session_state_boundary=feature-closeout` contradictions. New helper functions `Get-SpecrewCanonicalBoundaryTypes` and `Get-SpecrewClosureBoundaryTypes` in `shared-governance.ps1` (+ mirror). Charter updates for Implementer, Spec Steward, Reviewer, Retro Facilitator + coordinator governance prompt rule 5 documenting the new commands as the canonical closeout path (NOT inline PowerShell, NOT manual state-file edits). Integration tests at `tests/integration/closeout-lifecycle-sync-commands.tests.ps1` (9 assertions) and `tests/integration/session-state-boundary-canonical.tests.ps1` (9 assertions). Mirror parity preserved across `extensions/specrew-speckit/` + `.specify/extensions/specrew-speckit/` for all 14 touched files. Empirical motivation: 2026-05-22 Feature 030 / Proposal 083 lifecycle produced FOUR distinct manifestations of the same Crew-bypass bug class — `.specify/feature.json` not cleared (Copilot review caught on PR #462), `session_state_active: true` post-feature-closeout (specrew start recovery mode caught), `session_state_boundary: feature-closed` (non-canonical string, zero codebase matches), and `Current Phase: iteration-closed` (non-canonical string). All four stemmed from the Crew manually editing state files instead of invoking `Invoke-SpecrewBoundaryStateSync`. After 090 ships, the Crew using canonical sync slash commands cannot reproduce the bug class, and the validator rule mechanically rejects any non-canonical strings or contradictions that slip through. See Proposal 090 + spec at `specs/032-closeout-lifecycle-sync/spec.md`.

- **chore(validator-perf-feature-json-exclusion)**: Removed `.specify/feature.json` from the `Get-ValidatorGlobalStatePathspecs` load-bearing list in `shared-governance.ps1` (both `extensions/specrew-speckit/` and `.specify/extensions/specrew-speckit/` mirrors). Rationale: `.specify/feature.json` is purely a "current feature pointer" consumed only by `scaffold-feature-closeout-dashboard.ps1` for path resolution; no validator rule depends on it. Including it forced every feature-transitioning PR (e.g., feature-closeout PRs) to fall back to full-repo validation even when the actual scope was tiny, multiplying PR-CI wait time. Empirical motivation: 2026-05-22 — Feature 030's feature-closeout PR would have triggered ~10-25 min of full-repo PR-CI Lint despite touching one iteration plus boilerplate state files, because `.specify/feature.json` updates on every feature transition. With this exclusion, scoped PR-CI returns to fast-path (~30-60 sec for typical feature-transition PRs). Companion to Proposal 087 (push-to-main scoping). Mirror parity preserved. No test regression (no test asserted the prior fallback behavior). Chore commit; no proposal entry per the validator-perf-dedupe precedent.

- **Proposal 087 (Push-to-Main Validator Scoping + Nightly Truth-Check)**: Changed `.github/workflows/specrew-ci.yml` push-to-main validator step to invoke `validate-governance.ps1 -ChangedOnly` with `GITHUB_BASE_REF` set to `github.event.before` (the parent commit SHA), so every push to main validates only iterations whose files appear in the push diff rather than the full corpus. Added a new scheduled workflow `.github/workflows/specrew-nightly-truth-check.yml` (cron `0 6 * * *` UTC + `workflow_dispatch` for manual triggers) that runs the full-repo validator as a safety-net audit catching drift in closed iterations. Until Proposal 083 merges to main, the push-to-main step falls back to full-repo (same as today, no regression) because the pre-083 validator's `Get-ChangedIterations` helper cannot resolve SHA-style base refs; once 083 merges, the SHA-aware `Resolve-SpecrewGitBaseRefCandidate` activates and scoping kicks in automatically without further workflow edits. Empirical motivation: 2026-05-22 observation that push-to-main runs were spending ~3-5 min on full-repo validation that was 99%+ redundant (closed iterations don't change between pushes); without this fix, that cost grows linearly with corpus size (44 iterations today → 200+ in a year → hits the 25-min step timeout). Composes forward with Proposal 084 (which will parallelize all validator invocations including the nightly), Proposal 085 (which will add `-IncludeClosed` for genuine closed-iteration truth-check), and Proposal 086 (memoization + metadata cache + rule-applicability filter). Small-fix slice per Proposal 067. See Proposal 087.
- **Proposal 083 (local-validator-auto-scope)**: Local `validate-governance.ps1` runs on feature branches now auto-detect the base ref and default to changed-only scope, closing the local/runtime gap that left F-029 boundary validation paying full-repo cost on every boundary. Added a first-line `[validator-scope]` banner for every run, a deliberate `-FullRun` opt-out for Crew workflows that need a complete repository sweep, and mirror-parity documentation/test updates covering auto-scope, on-main full-repo behavior, and base-undetectable fallback.
- **chore(validator-perf-dedupe)**: Narrowed the `shared-governance.ps1` global-state pathspec list to load-bearing validator surfaces only: `.specrew/config.yml`, `.specrew/constitution.md`, `.specrew/iteration-config.yml`, `.specrew/role-assignments.yml`, `.specrew/presets/**`, `.specrew/lenses/**`, `.specrew/roadmap.yml`, `.squad/identity/wisdom.md`, and `.specify/feature.json`. Session-state churn such as `.specrew/last-start-prompt.md`, `.specrew/start-context.json`, `.specrew/last-validator-summary.json`, `.specrew/version-check-cache.json`, and `.squad/identity/now.md` no longer forces `-ChangedOnly` to fall back to full validation; load-bearing config changes still do. Added explicit guidance in Squad coordinator governance prompt (`specrew-governance.md` rule 5) documenting when the validator runs in changed-only vs full mode. Deduplicated `Get-DeclaredCompletedTaskCount` by consolidating it into `shared-governance.ps1` and removing duplicate implementations from `validate-governance.ps1` and `scaffold-reviewer-artifacts.ps1`; the consolidated helper preserves original validator behavior by using `Get-NormalizedKeyword` for state.md task status parsing (which extracts keywords like 'done'/'pass' via regex) and `Normalize-MarkdownCell` for plan.md parsing (which strips whitespace and backticks). Added lightweight timing instrumentation: `Write-SpecrewValidatorSummary` now accepts and persists a `duration_ms` field, and `validate-governance.ps1` captures elapsed time via `[System.Diagnostics.Stopwatch]`, writes it to `.specrew/last-validator-summary.json`, and emits a single `[validator-timing]` stdout line summarizing mode, elapsed time, iteration count, and trigger source. Mirror parity preserved across `extensions/specrew-speckit/` and `.specify/extensions/specrew-speckit/` for all modified scripts. Small-fix slice per Proposal 067.
- ci(lint-scoping): PR-CI Lint job now scopes markdownlint, PSScriptAnalyzer, and `validate-governance.ps1` to files changed in the current PR diff. Typical PR Lint job time drops from ~15 min to <1 min (~15x speedup). Push-to-main events still run full-repo lint as the truth check. Validator gains a `-ChangedOnly` switch + `Get-ChangedIterations` helper that falls back to full validation only when load-bearing validator-global-state surfaces change (for example `.specrew/config.yml`, `.specrew/roadmap.yml`, `.squad/identity/wisdom.md`, or `.specify/feature.json`). Empirical motivation: F-024 PR #306 burned ~80 min of CI runtime over 5+ iterative cycles; the cost-reduction bundle (F-068/F-070/F-069) would pay the same tax without this fix. Chore-shaped slice; no proposal entry per the project-validator-scoping-chore decision.

### Fixed

- **fix(frontmatter)**: `ConvertFrom-SpecrewFrontmatter` now captures the outer regex groups into local variables before iterating through per-line `-match` operations. This prevents PowerShell's ambient `$Matches` reuse from corrupting the preserved markdown body when frontmatter parsing succeeds and later line-level matches overwrite the original capture groups.
- **Feature 029 (Baseline Hygiene)**: `Invoke-SpecrewBoundaryStateSync` now refreshes `.specrew\last-start-prompt.md` `baseline_commit_hash` to the current `HEAD` at every managed lifecycle boundary (`specify`, `clarify`, `plan`, `tasks`, `review-signoff`, `iteration-closeout`, `feature-closeout`). This keeps F-011's session-loaded file detector anchored to the latest boundary commit so Specrew-managed governance edits no longer trigger repeat false-positive pause prompts, while genuine out-of-band watched-file changes still surface immediately. Feature-closeout coverage now also verifies the inactive session sentinel and refreshed baseline remain durable through the closeout path.
- **chore(boundary-sync): clear last-start-prompt body at feature-closeout** (post-F-029 corrigendum): F-029's E1 closeout-invalidation correctly set `session_state_active: false` in `.specrew/last-start-prompt.md` frontmatter but left the BODY content intact. The body retained `Mode: resume-feature, Active feature: <last-feature>` + a Welcome Back Snapshot listing the closed feature's task progress + Suggested Next Actions for that feature. On the next `specrew start` session, the Crew read the body and tried to resume the closed feature instead of acting on the fresh user directive, burning premium quota on stale-state reconciliation. Fix: `Invoke-SpecrewBoundaryStateSync` now forces body refresh at `feature-closeout` only (other boundaries still preserve any human-edited body via the existing path). At `feature-closeout`, `Get-SpecrewPromptBody` renders the `active='false'` branch ("No active feature; Last feature; Last boundary; Recorded at; Authorization commit") instead of the resume-feature body. Empirical motivation: 2026-05-21 session restart after F-029 merge — the Crew burned tokens reading 15+ files to reconcile state that should have been a one-line "no active feature; awaiting next directive." Surfaced as memory `[[project-f029-closeout-body-not-cleared-2026-05-21]]`. Sibling to Proposal 077 (Session Resume UX) which addresses the broader resume-UX surface; this fix is narrow and ships ahead of 077.

### Deprecated

### Removed

### Security

## [0.24.1] - 2026-05-20

### Fixed

- Authenticode trust-chain failure on default-trust clients. The release flow previously signed modules with a self-signed publisher certificate whose root was not in any default client trust store, causing `Install-Module Specrew` to fail without `-SkipPublisherCheck`. The release flow no longer signs the module; modules ship unsigned per the OSS PowerShell Gallery norm. CA-signed releases for corporate and enterprise consumers are tracked as future work. See Proposal 072.

## [0.24.0] - 2026-05-20

- **docs(init-banner)**: Center-align the "GOVERNED AGENTIC SDLC" tagline under the wordmark on the `specrew init` ASCII banner. Tagline previously rendered at 1-space leading indent (left of center by 3 cols); now at 4-space leading indent so both wordmark and tagline center on col 18.5, aligned with the hexagon's vertical axis. Pure presentation fix in `scripts/specrew-init.ps1`. Small-fix slice per Proposal 067.
- **ci(deterministic-gate)**: Skip Linux-incompatible `validate-versions-cli-behavior` step; `.cmd` shim scripts require Windows. Pre-existing limitation; full multi-platform bootstrap shimming queued post-F-024.
- **ci(deterministic-gate)**: Skip Linux-incompatible `bootstrap-asset-blocker-recovery` step; `.cmd` shim scripts require Windows. Pre-existing limitation; full multi-platform bootstrap shimming queued post-F-024.
- **ci(timeout)**: Bumped validator step timeout from 15 to 25 minutes to absorb growing iteration count (44 closed iterations in governance validation pipeline).
- Feature 024: corrected the slash-command surface to the hyphenated `/specrew-*` catalog, deployed the managed skills set to `.claude/skills/`, `.github/skills/`, and `.agents/skills/`, and added YAML frontmatter to every shipped slash-command `SKILL.md`.
- Added migration-safe cleanup for legacy project-local `.copilot/skills/specrew-*` content, preserving unmanaged leftovers while repopulating the active multi-host roots.
- Added the Feature 024 regression lane: migrated slash-command distribution/discovery/compatibility/coexistence coverage, added multi-path/frontmatter/legacy-migration integration tests, and aligned runtime messaging and forward-looking governance docs with the corrected multi-host surface.
- **docs(getting-started)**: Added Option C "Install from a local clone (installed-equivalent from a clone)" to `docs/getting-started.md`. Documents the copy-into-PowerShell-module-path workflow so `Import-Module Specrew` (no path) resolves and `Get-Module Specrew -ListAvailable` lists the module — same behavior as a PSGallery install, but sourced from a local clone. Includes the symbolic-link variant for live-syncing changes from the clone. Documents the tradeoff vs Option A (PSGallery): Option C does NOT exercise the FileList machinery that catches missing-from-shipped-package regressions, so PSGallery prerelease channel remains the definitive pre-release validation path. Renumbered the prior "Direct script invocation" option from C to D; updated all cross-references throughout the file. Small-fix slice per Proposal 067.
- **docs(branding)**: Theme-aware logo system at `docs/assets/`. Final structure: `specrew-icon.png` (the brand symbol — hexagon with internal connected-node "S" tracing, cyan→blue gradient; theme-neutral, looks correct on both light and dark backgrounds), `specrew-wordmark-light.svg` (dark navy wordmark + dark teal tagline for light backgrounds), and `specrew-wordmark-dark.svg` (white wordmark + light cyan tagline for dark backgrounds). `README.md`, `docs/getting-started.md`, and `docs/user-guide.md` use GitHub's `#gh-light-mode-only` / `#gh-dark-mode-only` image-fragment switching on the wordmarks so the text is legible regardless of viewer theme; the icon PNG is shown unconditionally. Tagline is "Governed Agentic SDLC" (was "Governed AI SDLC") — better captures Specrew's differentiation as a governance methodology for multi-agent software delivery, not just AI-assisted coding. ASCII banner in `specrew init` updated to match. Prior placeholder SVG icon (which the user flagged as poor) removed; replaced with user-provided PNG symbol. Prior single full-logo PNG (containing the old "Governed AI SDLC" tagline) removed to keep the asset directory brand-consistent.
- **docs(branding-layout)**: Logo lockup corrected to match the original PNG. Icon is now to the LEFT of the wordmark in a horizontal arrangement (was previously stacked icon-above-wordmark), with both elements vertically center-aligned via `align="middle"` on the `<img>` tags. The two text lines ("Specrew" wordmark + "GOVERNED AGENTIC SDLC" tagline) sit to the right of the icon and are centered against the icon's vertical axis, matching the brand-canonical layout. Sizing tuned so the rendered text content visually represents ~55–65% of the icon's height (consistent with the original's proportions). Applied uniformly across README, getting-started, user-guide.
- **docs(proposals)** (this commit): Added Proposal 067 (Small-Fix Slice Type) at `proposals/067-small-fix-slice-type.md`. Formalizes the 2-3 SP slice between raw chore commits and full feature lifecycle. Required artifacts at ship time: code + tests + CHANGELOG entry + proposal entry + INDEX update. Empirical motivation: the past 24 hours produced multiple changes (logo addition, banner ASCII, gate-respecting default) that fell into the methodology gap between chore-commit and feature-lifecycle. This commit is itself the first slice that follows the new pattern end-to-end.
- **docs(proposals)**: Added Proposal 068 (Cost-Aware Model Routing with Agent-Discovered Model Catalog) at `proposals/068-cost-aware-model-routing.md`. URGENT due to 10-day Copilot pricing deadline (~$1,500/mo projected if no action). Design: `/specrew-research-models` skill discovers per-host models via web-search + official-doc lookup; writes `.specrew/model-catalog.yml`; coordinator-governance routes Junior/Implementer tasks to cheap models and Senior/Reviewer/Spec-Steward tasks to strong models; `cost_profile: lean` defaults populated at `specrew init`. Agent-driven discovery — no hardcoded model names (survives the 10-day pricing pivot). Estimated 6-8 SP. Slice of Proposal 040 (Token Economy); precedes full Multi-Host CORE (024). Implementation begins after F-024 PR merges.
- **docs(proposals)**: Added Proposal 069 (Multi-Host Launch Path) at `proposals/069-multi-host-launch-path.md`. URGENT — cost-reduction bundle, part 2. Adds `specrew start --host claude` / `--host codex` / `--host auto` parameter to route launch to a non-Copilot CLI when desired. Tactical MVP of Proposal 024 (Multi-Host Runtime CORE) — hard-coded per-host launch commands, no deep abstraction. Bootstrap context unchanged; only the CLI invocation differs. Composes with Proposal 068 (catalog) and Proposal 070 (cost tracking). Estimated 7 SP. Implementation begins after F-024 PR merges + Proposal 068 lands.
- **docs(proposals)**: Added Proposal 070 (Token Economy MVP) at `proposals/070-token-economy-mvp.md`. URGENT — cost-reduction bundle, part 3. Records per-boundary token consumption + cost estimate in `specs/<feature>/iterations/<N>/cost.yml`; `specrew where` dashboard gains COST section showing recent iterations with cost-per-SP and trend; `specrew cost summary/add/recompute` CLI surfaces. Measurement only — no cost-priority routing or budget gates (those live in full Proposal 040). Estimator reads per-token cost from Proposal 068's model catalog; manual entry escape hatch for billing-page reconciliation. Estimated 5 SP. Implementation begins after Proposal 068 lands (provides the cost catalog).
- **fix(start)** (commit `c55ec92`): Default `specrew start` to gate-respecting mode. Squad now stops at every lifecycle approval boundary (specify, clarify, plan, tasks, implement, review, retro) and waits for explicit human verdict before advancing. Previously, Specrew auto-enabled Copilot CLI's `--autopilot` flag once feature scope was grounded, which caused Squad to bypass prose-based boundary handoffs without human input. Empirical motivation: three independent boundary-breach incidents over three days (WSL trial 2026-05-18, gym subscription test 2026-05-19, F-024 implementation-approval breach 2026-05-20). New `--autonomous` opt-in flag (or `-Autonomous` PowerShell switch) enables Copilot CLI autopilot mode for unattended runs such as overnight execution. `--allow-all` and `--autonomous` are now independent: the former controls tool-call approval; the latter controls lifecycle-gate advancement. Intake stage stays interactive regardless of `--autonomous` so initial scope is never auto-resolved. Full design rationale at file:///C:/Dev/Specrew/proposals/066-gate-respecting-default.md.

## 0.23.0 - Legacy State Read Tolerance

- Feature 023: closed the legacy state read-tolerance feature with the full validator, documentation, fixture-corpus, and closeout-template scope delivered on the feature branch. The originally planned Iteration 2 slice (T025-T031) was absorbed into Iteration 001 instead of being deferred, so the truthful delivery total is 17 SP planned / 17 SP delivered / 0 SP variance.
- Generated the canonical feature-closeout dashboard snapshot at `specs/023-legacy-state-read-tolerance/closeout-dashboard.md` and cleared active feature identity via the existing feature-closeout scaffold path.
- Rule 15 version management: bumped `Specrew.psd1` `ModuleVersion`, `.specrew/config.yml`, and both Specrew Spec Kit extension manifests to `0.23.0`, then reran governance validation and legacy state reader regression evidence on the closeout tree.
- Added PSGallery prerelease publishing primitives so release automation can stamp `Specrew.psd1` `PrivateData.PSData.Prerelease` for prerelease tags, clear it again when promoting the same baseline to stable, and keep dry-runs/worktree safety scoped to the staged manifest path without mutating the checked-out manifest.
- Completed the `workflow_dispatch` publishing path so prerelease publish, stable publish, and prerelease promotion can safely resolve/create lightweight tags, detect divergent tag targets before publishing, and open GitHub Releases across all real tag-based publish modes.
- Shipped `Specrew.psd1` FileList fix (commit `a77c8e3`): three runtime-required internal helpers (`scripts/internal/coordinator-resume.ps1`, `task-progress.ps1`, `worktree-awareness.ps1`) were missing from the shipped FileList, which broke `specrew where` and `specrew start` in the PSGallery package; caught via the `v0.23.0-beta.1` prerelease channel and fixed in `v0.23.0-beta.2` before promotion to stable. First empirical validation of the prerelease channel design.
- Repo-wide markdown lint deep cleanup (PR #270): reduced ~4,238 violations to 0, removed unnecessary `.markdownlint.json` rule disables, consolidated `.markdownlintrc` into `.markdownlint.json`, and added per-iteration verbose logging to `Test-IterationGovernance` after diagnosing the apparent CI hang as cumulative slowness across 43+ iterations.
- Shipping PRs: #269 (`Feature 023: close legacy state read tolerance at 0.23.0`) and #270 (`Proposal 034 markdown lint deep cleanup + validator diagnosis`).

## 0.22.0 - F-020 Implementation Hotfix + Schema Parity Tests

- Feature 022: F-020 implementation hotfix + schema parity tests. Fixes three production bugs surfaced post-F-021 ship: (1) closeout-helper schema mismatch — `Set-FeatureCloseoutIdentityNow` writes human-readable frontmatter without the `session_state_*` machine-readable fields the stale-state validator requires; (2) boundary-sync hook-coverage gap — `Invoke-SpecrewBoundaryStateSync` not invoked at all 7 lifecycle boundaries (last sync entry for F-021 was at plan-boundary); (3) stale-state recovery UX broken — `specrew start` prints A/B/C options without accepting input.
- Adds three standalone PowerShell integration tests at `tests/integration/closeout-identity-schema-parity.tests.ps1`, `tests/integration/lifecycle-boundary-sync.tests.ps1`, and `tests/integration/start-recovery-flow.tests.ps1` that compose into Proposal 054's pre-merge gate scenarios.
- Shipping PR: #268

## 0.21.0 - Specrew Slash-Command Surface

- Feature 021: Introduced first-class `/specrew.*` slash-command surface with seven
  v1 commands: `/specrew.where`, `/specrew.status`, `/specrew.update`, `/specrew.team`,
  `/specrew.review`, `/specrew.help`, and `/specrew.version`. Aliases: `/specrew.status`
  is a canonical alias for `/specrew.where`.
- Command discovery and help fallback for environments where host-native command
  suggestions are unavailable or incomplete.
- Routing to intended Specrew capabilities with explicit argument validation and
  compatibility checking. Commands fail clearly with remediation guidance when
  prerequisites are missing.
- Integration with standard Specrew distribution and setup flows; slash-command
  surface provisioned as part of `specrew init` and `specrew update`.
- Coexistence with `/speckit.*` commands; no lifecycle advancement bypasses, no
  namespace collisions.
- Minimum compatibility pin to 0.21.0; incompatible baselines detected and reported
  with upgrade guidance.
- Shipping PR: #260 (`Feature 021: Specrew slash-command surface`).

## 0.20.0 - Session-State Durability & In-Flight Progress Tracking

- Feature 020: Made session state durable and surfaced in-flight progress so Squad resumes cleanly after reboot, restart, or closeout. Shipped across two iterations (31 SP delivered, 0 SP variance).
- Iteration 1 (16 SP) — boundary-event state synchronization at all 7 lifecycle boundaries via `Invoke-SpecrewBoundaryStateSync` and `scripts/internal/sync-boundary-state.ps1`; stale-state detection at `specrew start` (merged-feature, missing-branch, missing-authorization, cross-file mismatch cases); module-vs-project version mismatch warning with exact "Module version mismatch detected" capturable text via `Write-Output`.
- Iteration 2 (15 SP) — durable task-progress tracking in `tasks-progress.yml`; cross-worktree awareness via `specrew where --worktrees` derived from `git worktree list`; substantive welcome-back prompts at `specrew start` including last completed task, in-progress task, and validator warning summary; PSGallery latest-version check (cached daily, skippable via `--skip-update-check` flag or `SPECREW_SKIP_UPDATE_CHECK` env var, silent on network failure).
- New internal helpers under `scripts/internal/`: `sync-boundary-state.ps1`, `task-progress.ps1`, `worktree-awareness.ps1`, `version-check.ps1`, `coordinator-resume.ps1`. Session-state schema v1 contract at `specs/020-session-state-durability/contracts/session-state-schema.yml`.
- Integration test coverage: `tests/integration/boundary-sync-atomicity.tests.ps1`, `stale-state-detection.tests.ps1`, `version-checks.tests.ps1`, `task-progress-tracking.tests.ps1`, `cross-worktree-awareness.tests.ps1`, `psgallery-check.tests.ps1` (6 suites green at closeout).
- Phase 0 chore: `Set-FeatureCloseoutIdentityNow` helper establishes the closeout pattern that updates `.squad/identity/now.md` at feature-closeout.
- Shipping PR: #225 (`Feature 020: Session-State Durability & In-Flight Progress Tracking into main`).

## 0.19.0 - Specrew Distribution Module (PowerShell Gallery)

- Feature 019: Packaged Specrew as a first-class PowerShell module installable from PowerShell Gallery, replacing the previous clone-and-PATH onboarding friction. Shipped across two iterations.
- Iteration 1 — Windows-correct module structure (`Specrew.psd1` manifest + `Specrew.psm1` entry point); exported module functions following PowerShell verb conformance: `Invoke-Specrew`, `Initialize-Specrew`, `Start-Specrew`, `Update-Specrew`, `Show-SpecrewReview`, `Invoke-SpecrewTeam`, `Show-SpecrewStatus` plus CLI-friendly aliases (`specrew`, `specrew-init`, `specrew-start`, `specrew-update`, etc.). Template + resource bundling so `specrew init` bootstraps user projects from the installed module path. `specrew update` template-refresh preserves user-edited files.
- Iteration 2 — Cross-Platform Hardening verified on Windows 11, WSL Ubuntu, Linux Ubuntu, and macOS via PowerShell 7+. Swept 104+ embedded `\` path strings across 7 entry-point scripts, replaced with multi-arg `Join-Path` or forward slashes. Added `.github/workflows/cross-platform-validation.yml` running validator + integration tests on `ubuntu-latest` and `macos-latest`. Deferred-launch architecture via `$env:SPECREW_DEFERRED_LAUNCH_FILE` resolves the Linux PowerShell TTY stripping that exits Copilot CLI immediately when launched from script context. Documentation updated to claim "Tested on Windows + Linux (Ubuntu via WSL)" replacing the implicit Windows-only baseline.
- Publishing workflow: `.github/workflows/publish-module.yml` fires on `v*.*` tag push to publish to PSGallery. Workflow exists and is wired; first real publish deferred to weekend public-flip.
- Bumped pinned external tooling: Spec Kit `0.8.4` → `0.8.11` (7 upstream patches including PowerShell UTF-8-without-BOM fix and extension-registration hardening); Squad `0.9.1` → `0.9.4` (5 weeks of upstream work including new built-in skills/agents, `squad loop` and `squad config model` commands, StorageProvider abstraction, `/fleet` parallel dispatch).
- Fixed two latent bugs in update tooling: (1) `scripts/specrew-update.ps1` no longer rewrites `specrew_version` on `--spec-kit` or `--squad` invocations (was downgrading to `0.1.0-dev` from stale extension manifest); (2) `extensions/specrew-speckit/extension.yml` and its `.specify/extensions/specrew-speckit/extension.yml` mirror bumped from `0.1.0-dev` to the canonical version. Rule 15 extended to enumerate `extension.yml` as a required bump target at feature-closeout.
- Added the public `proposals/` surface as Specrew's design pipeline (initial promotion: 29 numbered proposals + README + INDEX + template). Pattern follows Rust RFCs, Python PEPs, TC39 proposals.
- Markdown lint config relaxed (`.markdownlint.json`) to unblock CI; methodologically-clean fix queued as Proposal 034.
- Shipping PR: #189 (`Merge pull request #189 from alonf/019-specrew-distribution-module`).

## 0.18.0

- Feature 018 — Velocity Dashboard Visual Richness + PoC-Parity Restoration: shipped rich-mode default rendering, restored PoC-parity dashboard density, aligned rich bars and roadmap drift markers, preserved Unicode while stripping ANSI from closeout snapshots, and extended fixture-backed dashboard parity coverage. Refs: feature branch `018-velocity-dashboard-visual-richness`; feature closeout boundary commit (this PR).

## 0.17.0

- Feature 017 — Velocity Dashboard ("Where Am I?"): shipped velocity dashboard rendering (`specrew where` / `specrew status`), roadmap parsing with drift-aware warnings, and immutable iteration + feature closeout dashboard snapshots with validator coverage. Refs: feature branch `017-velocity-dashboard`; feature closeout boundary commit (this PR).

## 0.16.0

- Feature 016 — Substantive Interaction Model: established boundary discipline across three linked pillars (boundary-discipline, essence-in-console, click-through-navigation), formalized post-commit verification protocol with UTC seconds-precision timestamps, added stale-reference scan mandate after boundary commits, promoted Feature 016 Iteration 2 graduation portion and accepted FR-008/FR-020-FR-024 carryovers. Refs: feature branch `016-substantive-interaction-model`; feature closeout boundary commit (this PR).

## 0.15.0

- Feature 015 — Public-Readiness Pass: established repository licensing,
  rewritten public documentation, reconciled version declarations, retroactive
  changelog, release tags (v0.13.0, v0.14.0), extended feature-closeout
  governance, and public-readiness drift detection. Refs: feature branch
  `015-public-readiness-pass`; feature closeout boundary commit (this PR).

## 0.14.0

- Feature 014 — Handoff Format Scoping: scoped bounded stop-vs-progress
  selection and additive handoff-governance warning rollout. Refs: merge
  `3ff32d4` (PR #99); feature closeout `93be46f`.

## 0.13.0

- Feature 013 — Validator Hardening: tightened canonical validator behavior,
  approval-reuse detection, and bookkeeping classification. Refs: merge
  `21d9e7f` (PR #79); feature closeout `a1881da`.

## 0.12.0

- Feature 012 — Descriptive References in Handoffs: required readable,
  descriptive references alongside numeric IDs in handoff outputs. Ref:
  `f35f319`.

## 0.11.0

- Feature 011 — Conditional Pause on `specrew start`: paused startup when
  session-loaded files changed and required an explicit resume decision. Ref:
  `9f2ec92`.

## 0.10.0

- Feature 010 — Onboarding Resume Visibility: surfaced resume-mode behavior in
  onboarding docs and the bootstrap banner. Ref: `2afe007`.

## 0.09.0

- Feature 009 — Project Path Resolution in Entry-Point Scripts: audited path
  resolution across Specrew entrypoints and added regression coverage. Ref:
  `9b464b1`.

## 0.08.0

- Feature 008 — Reviewer Escalation Symmetry and Lockout-Chain Cap: added
  reviewer-regression routing symmetry, lockout-chain capping, and
  carry-forward governance. Ref: `c8d2042`.

## 0.07.0

- Feature 007 — User-Facing Progress Handoff: shipped user-facing progress
  handoffs and the soft-validator sampling mechanism. Ref: `f198702`.

## 0.06.0

- Feature 006 — Human Architecture Intent Checkpoint: added a stable
  architecture-intent checkpoint for Specrew execution. Historical ref:
  `b621836`.

## 0.05.0

- Feature 005 — Stack-Aware Quality Bar: tightened stack-aware quality guidance
  and roadmap expectations. Historical ref: `8666bad`.

## 0.04.0

- Feature 004 — Default Specialty Pairing: introduced concurrency-planning
  governance used by default specialty pairing flows. Historical ref:
  `8bcb28f`.

## 0.03.0

- Feature 003 — Post-Planning Review: hardened post-planning review and
  reviewer closeout enforcement. Historical ref: `ce3d637`.

## 0.02.0

- Feature 002 — Planning Flow Hardening: reinforced early planning continuity
  and reviewer-packet carry-forward behavior. Historical ref: `0440f16`.

## 0.01.0

- Feature 001 — Specrew Product: established the spec-governed operating model,
  governance scaffold, and automated lifecycle start flow. Historical ref:
  `464b07e`.
