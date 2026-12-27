# A stored project of 0.40.0-beta44

This folder holds a project as the released 0.40.0-beta44 left it after one whole feature, as plain files. It is walked
by `tests/integration/lifecycle-walk-older-beta.tests.ps1`, which lays it down in a temporary folder
(`Copy-SpecrewWalkStoredProject` in `tests/support/lifecycle-walk.ps1`) and takes a second feature through the lifecycle
with this repository's scripts.

## How it was made

The walk's first layer was run once on Windows with the scripts of the tag `v0.40.0-beta44`, on Claude Code's record
shape, in a temporary project with a private home. The feature was named `001-hail`. The files the walk left were then
stored here:

| Part | What it holds |
| --- | --- |
| `main/` | the files of the project's first commit, on the branch `main` |
| `head/` | the files of the last commit on the feature's branch, `001-hail`, which was never merged |
| `worktree/` | the files that differed from that commit, or that git did not track, as the release left them |
| `branch.txt` | the name of the feature's branch |
| `origin.json` | the release, the folder the project stood in, its conversation file, its claim owner, and the one folder name stored under a shorter one |
| `conversation.jsonl` | the older session's conversation, in Claude Code's record shape |

`conversation.jsonl` is the conversation file of the session that made the project: the prompts the walk typed, the
walk's own agent replies, and the hook output. It is stored because the product checks a stored record of a typed
line (an approval, the workshop skip, a workshop answer) against the message it came from, in the conversation file
the record names, each time the record is read. The driver lays it down beside the project and points the stored
records at it, so the project is the same machine in its next session, with the older conversation still there.

## What was replaced, and what was left out

- The owner of the feature claim, which the product writes as user@machine, is the made-up `owner@machine`. The
  driver puts the running user and machine in its place when it lays the project down.
- The folder the project stood in is the neutral temporary folder that `origin.json` names. The driver puts the walk's
  own folder in its place, in every file outside `specs/`. The feature folders are laid down byte for byte, because a
  closed iteration is sealed over its records.
- The git identity is the made-up one of the walk, set at test time. No repository is stored: the history is
  rebuilt as two commits, so a record that names a commit of the original history names one that is not there.
- The release's own deployed copies are not stored: `.specify/`, `scripts/internal/`, `.agents/`, `.claude/skills/`,
  `.cursor/` and `.github/skills/`. This repository's `specrew start` deploys its own, so the project stands for one
  that was already updated. The update command is not run.

The files are stored byte for byte (`.gitattributes`: `-text`) and are not linted (`.markdownlintignore`).

## How long a stored path may be

A tracked path of this repository may be at most 161 characters. The review round copies the tracked files under a
folder of the user's profile, and on Windows a path ends at 260:
`tests/continuous-co-review/unit/review-public-campaign-command.Tests.ps1` adds the longest tracked path to a fixed
budget of 98 characters and needs the sum under 260. That case runs on Windows only, in one CI job. The suite that
walks this project asserts the same limit for every file here, on every system.

The longest path here is 153 characters
(`tests/fixtures/beta44/worktree/.specrew/review/authority/campaigns/cmp-001-hail-i001/reservations/...`). Two
things keep it there, and anyone who adds a stored file should count before committing:

- The folder is `tests/fixtures/beta44`, not a longer name.
- One folder of the project is stored under a shorter name. The older session's folder under
  `.specrew/runtime/conformance-sessions/` and `.specrew/runtime/turn-end/` has a 64-character name; it is stored as
  `stored-session`, `origin.json` holds its name, and the driver lays it down under that name. Its 25 files are
  stored byte for byte.

## The states it carries

- A step record left at the older feature's last approval, with its nine approvals: as the release wrote it.
- A closed iteration on a branch that was never merged: as the release wrote it.
- An installed module older than the project: not stored; the suite makes one at test time, first on the module
  path. The walk names this repository's tree, so a hook has no reason to look at installed modules. The suite shows
  that the older module is ignored, not that the rule a hook falls back to (the installed module with the highest
  version) is fixed.
- An older iteration that was accepted and never closed: added by hand, because a project this release made cannot
  hold one (every accepted iteration has its review campaign). It is `head/specs/001-hail/iterations/002`: the first
  iteration's records as they stood at the commit of its retrospective, renumbered, with three edits so that it reads
  as a release that kept no review campaign wrote it. The derived review block and the run named as evidence are
  removed from `review.md`; the status in `plan.md` is `retro`; the baseline in `state.md` is `main`, because the
  rebuilt history does not hold the commit the release named. It is not in the list of closed iterations.

  A person on such a project sees this today when the governance check judges the whole project: "review.md says the
  review was accepted, but the active review campaign has no completed, valid campaign result. If the reviewer could
  not run, that is a blocker to resolve - not a review to record. If these verdicts were written by hand, say so in
  review.md rather than presenting them as review outcomes." The suite does not assert that message. It asserts that
  the iteration is in the stored files and that the second feature reaches every boundary with it there.
