# Real-host walk

Drives a packed Specrew module through a real Claude Code terminal, as a person would, and checks what Specrew stored. The model is
a scripted fake on localhost, so a walk needs no sign-in and costs nothing.

It proves that the packed module installs, that its hooks fire in the real host, and that typed approvals are recorded. It does not
prove that a real model finds its way: the agent's steps are scripted.

## Run

On Windows, with PowerShell 7, Python 3, Git, Node and Claude Code installed:

```powershell
python -m pip install -r tests/real-host/requirements.txt
python tests/real-host/walk.py --module <folder with Specrew.psd1> --case nine-stages
python tests/real-host/walk.py --module <folder with Specrew.psd1> --set beta45
```

- `--cases <folder>` adds a folder of cases from another worktree.
- `--after <turn>` continues one case from its own saved turn. Use it while you write a case. Its result is marked partial.
- `--work-around retro-pending-drafts` steps around a defect that the walked module still has. See below. 0.40.0-beta44 needs it.
- `--root <folder>` moves the run root. The default is `srh` in the temporary folder. Keep the path short.

The exit codes, `result.json` and the case format are in [CASE-FORMAT.md](CASE-FORMAT.md). On a stop, read `last-screen.txt` and
`log.jsonl` in the run folder.

The driver's own rules have fast tests that start no host. Run them in `tests/real-host`: `python -m unittest test_driver`.

## Rules the driver keeps

1. It types only on a screen it recognises. Any other screen ends the run with a capture and no keystroke. An earlier probe typed a
   test line on an unknown first-run menu, and the menu's first answer changed accounts and firewall rules on the machine.
2. It types an approval only when that stage is pending, unless the case says the approval is early.
3. It types only into a project and a home that it created and marked itself.
4. It reads every command result the host sends back.
5. It records hook times where the host stores them.
6. It compares the real home's Specrew hook files, the local accounts and the Codex firewall rules before and after. A difference is exit 5.
7. It leaves the host by the host's own exit command.

After a timeout or an unknown screen the driver ends the host through a handle it has held since the start. In a check on Windows, a
child process on the host's console ended with it. A program that a hook starts apart from that console would live on.

It deletes nothing. Old projects stay under `old` in the run root; delete the run root yourself when no walk is running.

To teach it a new dialog, read the dialog first, find out what each answer does, and add it to `CLAUDE_DIALOGS` in `terminal.py`. Never
add an answer that changes the machine.

## Workarounds

The scripted agent steps around three known defects, so that the walk can reach the end. `result.json` and the last lines of the output
name the ones a run used. The list is `WORKAROUNDS` in `agent/kit.py`.

- `review-block` and `review-notes` are always on. The nine-stage case cannot show these two defects. Each has a case in `cases/later/`
  that is red until it is fixed.
- `retro-pending-drafts` is off unless you ask for it. Never use it on a release candidate: without it, the nine-stage case proves the fix.

## Not here yet

Codex, a real model, Linux, a CI job, and updating a project made by an older beta.
