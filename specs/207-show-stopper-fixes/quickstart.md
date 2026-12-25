# Quickstart: show-stopper fixes

**Feature**: 207-show-stopper-fixes
**Last verified**: not yet run; written at the plan stage (2026-12-05) for iteration 1

## Run It

From the repository root, on this feature's branch, in PowerShell 7:

```powershell
# The iteration 1 lane (added by E04), the way the review preflight runs it:
pwsh -NoProfile -File tools/maintenance/sweep/run-lane.ps1 -Dir . -LaneIds f207-i001-suites

# A single suite while working on it:
Invoke-Pester -Path tests/unit/<suite>.Tests.ps1 -Output Detailed
```

Never run the installed `specrew` command's start, update or init in this worktree. The update path is exercised by
its test, against a temporary project with a private home.

## Try the Canonical Scenario: a Project on the Release Updates and Takes Input

1. The test creates a temporary project and writes a `.claude/settings.local.json` in the released form: four
   Specrew hook commands of about 8,000 characters each, and one hook of the user's own.
2. It runs this tree's update path against that project, with a private home.
3. Expected: every Specrew hook command is under the recorded bound and names the project launcher; the launcher
   exists; the user's own hook is unchanged; the host setting carries the peer-session rule.
4. It runs the hook health check on the result. Expected: no over-long command reported, and the Claude Code version
   the bound was measured on named.

## Verify the Edge Cases

- **A huge change set.** In a fixture with changed Markdown paths totalling more than 8,000 characters, run a boundary
  sync: the lint step runs in batches and reports the same findings as one run would.
- **Lint cannot start.** With the lint tool made unavailable in the fixture, run a boundary sync: it stops with one
  message saying that lint could not start, why, and the one step to take.
- **Repairs do not trip the next check.** Make one of the project's own Markdown files fixable by lint, with the tree
  otherwise clean: the sync repairs it, names it, and its working-tree check does not refuse on it.
- **Preflight writes nothing.** Run the sync with `-PreflightOnly` on the same fixture: no file changes.
- **Session start.** On a fixture with an active iteration and a clean tree, start a session: `git status` is
  unchanged, and a finished iteration whose plan and task-list ids differ still reads as finished.
