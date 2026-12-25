# Lens: devops-operations (medium)

**Feature**: 207-show-stopper-fixes
**Confirmation**: human-delegated / explicit-delegation. The maintainer typed "you decide all remaining lenses" in the
crew's session at 21:21:42 local on 2026-12-02; this lens's receipt is
`ea4f7cb8788f7028ae4e3cfcfbab53d684c794fee16e1c047ad4cf10d68f276b`.
**Decided by**: the crew, under that delegation, with the sources named on each decision. Decisions that belong to
the maintainer alone are listed as open and are not decided here.
**Question**: the three iterations and their order, the engine pin for this worktree, the verification plan and the
release path.

## How the Work Reaches a Project

```text
 this worktree (branch 207-show-stopper-fixes, local only until the maintainer says push)
     |  failing test, then fix, one bug per commit; mirror and its record in the same commit
     v
 local checks:  markdownlint, the governance check on the changed scope, the Linux subset in WSL
     |          for path, launch and line-ending changes; home hook files hashed before and after
     v
 push (on the maintainer's word) --> GitHub Actions: Specrew CI, Test, Cross-Platform Validation
     |                               followed to their end after every push
     v
 review rounds (codex), sign-off, retro, closeout  x 3 iterations
     v
 pull request and merge to main (each on the maintainer's word)
     v
 next beta (cut only after this feature merges) --> specrew update in each project
```

## Problem Answers

- **Environments that must behave the same**: Windows, Linux and macOS. They may differ only where the platform
  does: command-line length limits and path forms.
- **Roles**: the maintainer approves every boundary and every push, pull request and merge; the crew works locally;
  the reviewer session reviews and relays; the review host is codex.
- **What an operator must be able to diagnose** (`operator_diagnosis`): which check failed, whether it exited or timed
  out, and which files a refusal is about.

## Decisions

1. **Three iterations, in this order**: first the items that unblock this feature's own work and the Windows limits;
   then task state and the validator deadlocks; then review authority and the walk findings, ending with the
   acceptance replay. The four display-only entries (E25, E29, E30, E31) come last and are the first to cut.
   *(crew proposal, accepted by the reviewer session at 21:06)*
2. **The verification plan**: the ten lane commands inherited from feature 203 are carried unchanged; the governance
   command tied to a sealed 203 iteration is replaced by one that finds the active iteration; one lane is added for
   this feature's suites; the whole preflight is measured once in the review layout before the first round, and the
   timeout is sized from that. *(crew recommendation, taken into the scope by the reviewer session at 20:06)*
3. **CI**: the project's forge is GitHub, so the lanes are the existing GitHub Actions workflows. Every new test file
   is named in a lane in the commit that creates it.
4. **Release path**: no interim beta; the next beta is cut after this feature merges ("beta: wait for the fix", the
   maintainer, 20:10, relayed). The release notes say that every Windows project hosted on Claude Code must update.
5. **Rollback**: a project that meets a problem on the beta stays on, or returns to, the previous release; no fix in
   this feature converts a stored file, so nothing has to be undone.
6. **Hosting, infrastructure, secrets**: unchanged. A local tool; no service, no secret.

## Open, and the Maintainer's Alone

- **The engine pin for this worktree.** Without a pin, the hooks run this worktree's own deployed copy, so an engine
  edit is live at once. It is decided before the first engine edit.
- **The project hook launcher.** This worktree's launcher predates the peer-message rule (E36). Redeploying it, or a
  pin, cures it here.
- **Entries of merged features in the tracked claims file**: leave them, or remove them in a deliberate commit (E21
  fixes the cause, not the existing entries).
- **Each push, the pull request and the merge.**

## Handed Forward From Earlier Lenses

- Where it runs: Windows, Linux and macOS on PowerShell 7; Claude Code, Codex, Copilot, Cursor and Antigravity
  (product-domain).
- Who operates it, and when: not stated (product-domain).
- Budget: not stated (product-domain).

## Plan Obligations

The plan gives each iteration its capacity and its review rounds, and prices review rework at about two points a
round for authority code, as feature 203's retro measured.
