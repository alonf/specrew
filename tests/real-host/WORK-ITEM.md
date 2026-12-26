# Work item: the real-host walk

Branch `devops/real-host-walk`, cut from `main` at 8412b4462.

## Done: the first slice

Claude Code on Windows with a scripted model: the driver, the nine-stage case, two cases for findings placed after beta45, and the
`beta45` set. The set cannot run until `cases/207/` holds the cases for that iteration's fixes.

Written, but not yet used in a real walk: `offered` with a line the product really printed, `jsonl`, and the `override-block` agent part.

## Next slices, not started

1. A Linux walk and a CI job. The driver is Windows-only today.
2. A walk with a real model. It needs a key and a spending cap.
3. Codex. It needs a place other than a developer's machine.
4. A project made by an older beta, then updated.

## What a push of this branch starts

Read from the workflow files on 26 December 2026. The times are from recent pushes of other branches.

| Workflow | On a push | Time |
| --- | --- | --- |
| Specrew CI | runs | 8 to 13 minutes |
| Test | runs | 4 to 6 minutes |
| Cross-Platform Validation | does not run: `main` does not list `devops/**` for it. The unmerged branch `devops/ci-speed` adds that. A pull request to `main` starts it. | none |
| Publish, board sync, label sync | do not run: they need a tag, `main`, or changed files that this branch does not have | none |

What the push buys: the branch is saved on GitHub, and the existing checks run with these files in the repository.

What it does not buy: any check of the driver. No CI lane runs a walk or `test_driver.py`, and no workflow sets up Python for them. No
workflow names the changed kill guard, `process-identity-kill.Tests.ps1`, either; it passed on the laptop. So green CI says that the branch broke
none of the existing checks, not that the driver works. The evidence for the driver is the recorded walk.
