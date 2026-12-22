# Release notes - v0.40.0-beta44

**Theme**: the show-stopper fixes, iteration 1 closed. Beta44 fixes four things the first projects to update to beta43
ran into, makes the approval-order check fast on long conversations, and closes one way an approval could be checked
against an older question. It changes nothing in what governance requires.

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

- **A boundary sync no longer stops on Specrew's own block in the Squad coordinator file.** Two rules in that block were
  written so that their nested lines read as a code block, and `.github/agents/squad.agent.md` failed Specrew's own
  Markdown check (MD046), which its repair step cannot fix. The block now passes, and the boundary's Markdown check skips
  that one file by its exact path: it is Squad's file with Specrew's block inside, and a repair would rewrite both. Every
  other agent file is still checked.
- **Deferring a minor finding now says why it cannot be deferred.** A minor finding is a follow-up: it never holds the
  review open, and the sign-off lists it as one. `specrew review --propose-defer` and a typed `defer finding` line now say
  so, with the finding's severity, instead of "not open in this review". An id that no finding in the review has is told
  so too, with what a finding id looks like (`finding-` and 16 hex characters); the sign-off listing names each one.
- **The governance check no longer warns `handoff-block-missing` at every boundary.** It read the recorded packets in a
  way that never saw them, so every boundary warned, even when the packet was shown.
- **An approval is no longer checked against an older question when the newer one was written with escaped characters or
  in another letter case.** Specrew checks that an approval was typed after the question it answers. A question stored
  with a character written as an escape could be passed over, and the approval checked against the one before.
- **The approval-order check is fast on long conversations.** It tests each line of the conversation once before reading
  it, and reuses its answer while nothing it read has changed, so a long session no longer slows every boundary.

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
- **A Gap Ledger line marked deferred needs a defer entry in `.squad/decisions.md`, which Specrew does not create for
  minor findings.** List minor follow-ups outside the review's Gap Ledger. A fix is planned after beta44.
- **Templates are not delivered between two builds of the same version.** Every 0.40.0 beta has version 0.40.0, so
  `specrew update` compares the templates with themselves and delivers no changed or new template. The skills are not
  affected.
- **`specrew update` does not refresh a project's ignore rules.** Only `specrew init` writes them. Beta43's release notes
  list the lines a project's `.gitignore` should hold
  ([docs/release-notes-v0.40.0-beta43.md](https://github.com/alonf/specrew/blob/v0.40.0-beta43/docs/release-notes-v0.40.0-beta43.md));
  add the ones it lacks by hand.
- **Five agent folders stay in projects that have them**: `.squad/agents/data`, `laforge`, `picard`, `troi` and `worf`
  are Specrew's own team, no longer shipped and no longer updated. If you do not use them, you can delete them.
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

The 207 branch with E181 as its last fix and this release's documentation on top: each fix's own tests and its
neighbours run alone on Windows with the home hook files unchanged before and after, Linux runs in WSL for the fixes that
handle paths, and the three CI workflows (Test, Specrew CI, Cross-Platform Validation) green on every push. The package
is published only if the release check passes on the tagged commit.

By the maintainer's decision, as for beta42 and beta43, the release check leaves out two `specrew start` test files:

- `tests/integration/start-recovery-flow.tests.ps1`, for the known issue above: `specrew start` cannot clear a stale
  session without a console (207 E67).
- `tests/integration/start-command-non-interactive-first-run.tests.ps1`: its own fixed 300-second limit on a whole
  `specrew start` run is crossed when the release check runs four test files at a time (207 E105).
