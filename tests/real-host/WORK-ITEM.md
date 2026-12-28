# Work item: the real-host walk

Branch `devops/real-host-walk`, cut from `main` at 8412b4462.

## Done: the first slice

Claude Code on Windows with a scripted model: the driver, the nine-stage case, two cases for findings placed after beta45, and the
`beta45` set. The set cannot run until `cases/207/` holds the cases for that iteration's fixes.

Then, on the same branch: results name the driver, the session gets a named list of variables, the driver looks at the screen while it types,
`codex`, `copilot` and `gh` cannot start, and the place for a real model's key is ready. Every program that the host, `init` or the
governance check starts ends with it, and the result lists what was left running. A module without campaign authority is refused.

Written, but not yet used in a real walk: `offered` with a line the product really printed, `jsonl`, and the `override-block` agent part.

## The upgrade case

Before 0.40.0-beta45 is released, one upgrade walk must pass: the maintainer's decision of 28 December 2026. It walks a project on published
beta44 to its feature closeout, runs the candidate's `specrew update`, and walks a second feature in a new host conversation.

The driver has the parts: workarounds for each module, saved projects that name who made them, `--from-module`, the update step, and the
second feature. The case file belongs to the 207 crew.

Two trials on published beta44, both on 28 December, held at every turn: a second feature in the continued conversation, and one in a new
conversation. Neither had an update in it.

A first rehearsal passed on 28 December, from published beta44 to a pack of the 207 branch at 4731c02d2, with the candidate's half free of
optional workarounds. A second one passed the same day with a pack of 73380a74f, from the repository's driver alone. Neither is the run for the
record: that one walks the 207 head that is final for the release, packed with `tests/support/pack-like-release.ps1`.

The comparison of the real npm global and uv folders around the update looks at their default places. A folder that was moved with an npm or
uv setting is not seen, and nothing looks for writes to other places outside the run root, apart from the machine check's own items.

## Next slices, not started

1. A Linux walk and a CI job. The driver is Windows-only today. It ends what a walk started through a Windows job object;
   Linux needs a process group or a cgroup for that.
2. A walk with a real model. It needs the maintainer's key and spending cap, and this work:
   - The driver learns that a turn is over, and what each command returned, from the fake model. With the real service it needs another
     source: a recorder between the host and the service, or the host's own transcript.
   - A real model does not follow the script. The cases need lines and expectations that allow for that.
   - The host may ask whether to use the key. That screen is unknown to the driver, so a person must read it first.
   - Hooks and commands inherit the key from the host, and the logs hold command output. The key must be kept out of the logs.
   - The driver must stop at the spending cap.
3. Codex. It needs a place other than a developer's machine.
4. A project made by an older beta, then updated. If the driver refuses it because campaign authority is off, that is a finding for the
   reviewer. Do not loosen the refusal to let the case through.
5. Decide whether a program left running makes a walk red, once several walks have shown what is normal.

## Added on 27 December 2026, not started

- CI speed: `tests/unit/review-stop-answers.Tests.ps1` (140 cases, 250 to 330 seconds on a busy machine) stays out of the push job, by the
  maintainer's decision. This work item brings it into CI, nightly or in a shard. It is one of five suites that a lane names and no push
  job runs. The work on feature 207 adds the two short ones.
- `init` without `gh`: feature 207 fixes it for beta45 (FR-073), with a test of the function. The test of the whole `init` is in
  `test_init.py`. It fails on 0.40.0-beta44 and passes on a pack of the 207 branch at 50d1e8006.
- CI speed: `process-identity-kill.Tests.ps1` waits fixed times, from 0.3 seconds, for programs to start and end. One start of PowerShell took
  0.27 to 0.66 seconds on the laptop that evening. The suite had two failures once, beside ten other checks; their names were not kept, so
  load is likely and not proven. The fix is to wait for the event with a limit. It is a test of the product, so it was not changed here.
- No CI lane runs the driver's own tests. `test_driver.py` runs by hand before each commit. `test_init.py` needs a packed module and runs by
  hand, so a later change can break it unseen. Run it before a release walk.
- Known limits of the job that holds a walk. It can list 1024 programs; with more, the driver fails with exit 7. Exit 5 for a detached
  review notices it and does not prevent it, and the driver looks once a turn. The driver's tests start real programs that sleep, so they take
  25 to 75 seconds.

## What a push of this branch starts

Read from the workflow files on 26 December 2026. The times are from recent pushes of other branches.

| Workflow | On a push | Time |
| --- | --- | --- |
| Specrew CI | runs | 8 to 13 minutes |
| Test | runs | 4 to 6 minutes |
| Cross-Platform Validation | does not run: `main` does not list `devops/**` for it. The unmerged branch `devops/ci-speed` adds that. A pull request to `main` starts it. | none |
| Publish, board sync, label sync | do not run: they need a tag, `main`, or changed files that this branch does not have | none |

What the push buys: the branch is saved on GitHub, and the existing checks run with these files in the repository.

What it does not buy: any check of the driver. No CI lane runs a walk, `test_driver.py` or `test_init.py`, and no workflow sets up Python for them. No
workflow names the changed kill guard, `process-identity-kill.Tests.ps1`, either; it passed on the laptop. So green CI says that the branch broke
none of the existing checks, not that the driver works. The evidence for the driver is the recorded walk.
