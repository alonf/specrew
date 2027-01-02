# Real-host walk

Drives a packed Specrew module through a real Claude Code terminal, as a person would, and checks what Specrew stored. The model is
a scripted fake on localhost, so a walk needs no sign-in and costs nothing.

It proves that the packed module installs, that its hooks fire in the real host, and that typed approvals are recorded. It does not
prove that a real model finds its way: the agent's steps are scripted.

## The release test

One command, run by a person on Windows before the tag, against the packed release candidate:

```powershell
python tests/real-host/walk.py --module <folder with Specrew.psd1> --set beta45
```

Use no `--work-around` switch: the candidate must pass without one. The folder is the unpacked package, not a repository checkout. For
a published version, `Save-PSResource Specrew -Version <version> -Prerelease -Path <empty folder>` makes one.

### The packed candidate

Make the package of a commit that is not published yet with the repository's own script:

```powershell
pwsh tests/support/pack-like-release.ps1 -Commit <commit> -ReleaseTag v0.40.0-beta45 -Out <new folder>
```

It makes a real git checkout with the Windows line endings that the release job gets, then runs the release's own packaging functions up to
the publish call. It publishes nothing, and the tag need not exist.

Leaving out the `.gitkeep` files is the one step that is not the release's own. The control of 28 December 2026 shows that this gives what the
Gallery has: the tag `v0.40.0-beta44`, packed this way, has the staging hash that the published build stamp records (`218f2424`, 419 files), and
all 417 files of the published module are byte-identical. The staging holds 420 files: these 417 and three `.gitkeep` files. The stamp's count
of 419 leaves out the stamp itself. To repeat the control, add `-CompareWith <folder of the published module>`.

### The walk

The set holds the nine-stage case and every case in `cases/207/`. While that folder is missing or empty, the command stops with exit 2
and walks nothing.

The cases in `cases/207/` are kept on the branch `207-show-stopper-fixes` until that branch and this driver are both on `main`. Until then, walk
them from a worktree of that branch: add `--cases <that worktree>/tests/real-host/cases`. The driver takes cases from any folder.

The nine-stage case alone took 22 to 26 minutes on a quiet machine, and 44 on a busy one. Run the release walk on a quiet machine: a turn
that takes too long ends the walk with exit 6. Do not type in or close anything the walk opens.

**Green** means every line says `held`, and the last line starts with `exit 0`:

```text
driver 4f0f5b7f1; content 0123456789ab
nine-stages
  held   ask  68.8 s
  ...
  held   approve-feature-closeout  24.2 s
  worked around review-block: nothing before the sign-off shows the agent the independent-review block
exit 0; 0 programs left running; machine state unchanged (31 items); <run folder>
```

The first line names the driver. If it says `NOT AS COMMITTED`, files of the driver were changed: the result is not a release test.

**Red** means the last line starts with any other number. The case stops at the first line that says `FAILED`:

```text
  FAILED write-retro  73.0 s
         step governance: expected 0, found 1
exit 1; 0 programs left running; machine state unchanged (31 items); <run folder>
```

Do not tag on red. Exit 1 is a product failure or a wrong expectation. Exits 2, 3, 4, 6, 7 and 8 mean that the walk could not finish, which
is not a pass either. On exit 5, stop: something outside the throwaway folder changed, and
`machine-changes.txt` in the run folder lists it; or the output says `UNSAFE`, see below.

To check the walk itself on 0.40.0-beta44, run only the nine-stage case and step around the one defect that beta45 fixes:

```powershell
python tests/real-host/walk.py --module <folder of beta44> --case nine-stages --work-around retro-pending-drafts
```

Green there, and red at `write-retro` without the switch, is the expected result.

## Setup and options

On Windows, with PowerShell 7, Python 3, Git, Node and Claude Code installed:

```powershell
python -m pip install -r tests/real-host/requirements.txt
```

- `--case <name>` walks one case; repeat it for more.
- `--cases <folder>` adds a folder of cases from another worktree.
- `--after <turn>` continues one case from its own saved turn. Use it while you write a case. Its result is marked partial, and
  a saved project from an older driver is allowed here.
- `--fresh` walks earlier cases again instead of using their saved projects. A set always does.
- `--work-around retro-pending-drafts` steps around a defect that the walked module still has. Never on a release candidate.
- `--from-module <folder>` names the packed module that made the project, for a case that starts with an earlier module.
  `--from-work-around` is its own list of workarounds. The candidate never gets it.
- `--set <name>` walks a set from `sets/`. One run has one earlier module, so a case that needs another one is in the set's `separate`
  list, with its own command, and the run names it. A case of a folder in `covers` that is in neither list stops the run before it starts.
- `--root <folder>` moves the run root. The default is `srh` in the temporary folder. Keep the path short.

The exit codes, `result.json` and the case format are in [CASE-FORMAT.md](CASE-FORMAT.md). On a stop, read `last-screen.txt` and
`log.jsonl` in the run folder.

The driver's own rules have fast tests that start no host. Run them in `tests/real-host`: `python -m unittest test_driver`.

## What an upgrade case does not prove

An upgrade case walks a project with a published module, runs the candidate's `specrew update` on it, and goes on with it.

- It does not run `Update-Module`. Two builds with one version share a folder, so a real upgrade replaces the files in place. The walk
  keeps two folders. That is stricter about leftover paths, and blind to a folder that was replaced only in part.
- It does not cover a shell that still has the earlier module loaded while the update runs.
- It does not cover a project that is updated while a review stop waits for the human's answer.

## Rules the driver keeps

1. It types only on a screen it recognises. Any other screen ends the run with a capture and no keystroke. An earlier probe typed a
   test line on an unknown first-run menu, and the menu's first answer changed accounts and firewall rules on the machine.
   It looks again after every four characters and before Enter. A dialog that opens in between can still get up to four characters.
2. It types an approval only when that stage is pending, unless the case says the approval is early.
3. It types only into a project and a home that it created and marked itself.
4. It reads every command result the host sends back.
5. It records hook times where the host stores them.
6. It compares the real home's Specrew hook files, the local accounts and the Codex firewall rules before and after. A difference is exit 5.
   In an upgrade case it also lists the real npm global and uv folders directly before and after the update. A difference ends the walk.
7. It leaves the host by the host's own exit command.

After a timeout or an unknown screen the driver ends the host through a handle it has held since the start. The host runs in a Windows job
object, so every program that it started ends with it, also when the driver itself dies. If the host started a program before it was in the
job, the walk stops with exit 4 and names the program.

Specrew's `init` and the governance check, which the driver runs itself, each have a job of their own.

What still ran five seconds after the host, or one of these commands, had ended is listed in the output and as `left_running` in `result.json`, and then ended. It does
not make the walk red yet: first, several walks must show what is normal. The first one, on 28 December 2026, left nothing.

A service or a scheduled task that a walk starts is outside every job, and so is a program that is started through WMI. The driver cannot end
these. The machine check does not look for services or scheduled tasks.

It deletes nothing. Old projects stay under `old` in the run root; delete the run root yourself when no walk is running.

To teach it a new dialog, read the dialog first, find out what each answer does, and add it to `CLAUDE_DIALOGS` in `terminal.py`. Never
add an answer that changes the machine.

## What a walk starts, and what it cannot start

A walk starts the real Claude Code, once for the session and again for the review round. Both talk to the scripted model on this machine.
Specrew, its hooks and the scripted agent start PowerShell and Git. Specrew's `init` also starts Spec Kit (`specify`) and Squad (`squad`), and
uses the copies that are installed on the machine. So a walk does not test how `init` installs them for a new user.

A walk cannot start `codex`, `copilot` or `gh` by name. A stand-in comes first in `PATH` under each name. It refuses, starts nothing, and
writes down the attempt. The end of the output and `blocked` in `result.json` list them. The nine-stage walk of 0.40.0-beta44 on 27 December
2026 recorded three, all from `init`:

- `copilot --version`
- `gh api /user`
- `copilot help config`

Nothing asked for `codex`. A stand-in does not stop a program that is started by its full path, and other programs are not recorded.

Specrew can start a review through WMI on Windows. Such a program gets neither the walk's variables nor its job: it would have the real home
and the real `PATH`, and could start the real Codex. With campaign authority on, Specrew does not do that. The driver asks the walked
module, and refuses with exit 8 when campaign authority is off. This is a rule of this driver, for the safety of the machine, not a rule of the
product. After every turn the driver also looks for Specrew's record of such a review. A new one ends the walk with exit 5. The driver
cannot end that review: look for a `pwsh` that runs `worktree-review-detached-entry.ps1`.

`init` treats a refusal like a missing sign-in and goes on. `test_init.py` checks that, a machine without Codex and Copilot, and a machine
without `gh`. The last one fails on 0.40.0-beta44, where `init` stops when `gh` is not installed. The tests take two to three minutes. Run them in `tests/real-host`, with `SPECREW_WALK_MODULE` set to the packed module's folder: `python -m unittest test_init`.

## What the session can see

The throwaway session, its hooks and the scripted commands get the variables below and no others from the shell that starts the walk. The
list is an allow-list in `project.py`, and a test compares it with this page. To add a name there, say why in the commit.

Passed with the shell's value:

- Windows: `SYSTEMROOT`, `WINDIR`, `SYSTEMDRIVE`, `COMSPEC`, `PATHEXT`, `OS`, `TEMP`, `TMP`, `NUMBER_OF_PROCESSORS`,
  `PROCESSOR_ARCHITECTURE`, `PROCESSOR_IDENTIFIER`, `PROCESSOR_LEVEL`, `PROCESSOR_REVISION`
- Shared folders: `PROGRAMDATA`, `ALLUSERSPROFILE`, `PUBLIC`, `PROGRAMFILES`, `PROGRAMFILES(X86)`, `PROGRAMW6432`, `COMMONPROGRAMFILES`,
  `COMMONPROGRAMFILES(X86)`, `COMMONPROGRAMW6432`

Set by the driver:

- The private home: `HOME`, `USERPROFILE`, `HOMEDRIVE`, `HOMEPATH`, `APPDATA`, `LOCALAPPDATA`, `CLAUDE_CONFIG_DIR`, `CODEX_HOME`,
  `SPECREW_USER_HOME_OVERRIDE`
- Made-up names: `USERNAME`, `USERDOMAIN`, `COMPUTERNAME`. A program can still ask Windows itself for the real ones.
- The package under test: `SPECREW_MODULE_PATH`
- Search paths, the shell's own with the walk's folders in front: `PATH`, `PSModulePath`
- Tools: `npm_config_prefix`, `npm_config_cache`, `UV_TOOL_DIR`, `UV_TOOL_BIN_DIR`, `UV_CACHE_DIR`, `TERM`
- The fake model: `ANTHROPIC_BASE_URL`, `ANTHROPIC_AUTH_TOKEN` (a placeholder), `DISABLE_AUTOUPDATER`,
  `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC`

This limits variables, not files. The session runs as the same Windows user and could still read a file by its full path.

## The key for a real model

There is no real-model walk yet. `--real-model` starts nothing: it says what is missing and ends with exit 2. The key's place is ready:

- The variable is `SPECREW_WALK_ANTHROPIC_API_KEY`. It has its own name, so that your daily tools do not use it and bill it.
- On a new development machine, run `pwsh tests/support/set-real-host-model-key.ps1` yourself. It asks at a hidden prompt, stores the value
  for your Windows account, and says how to remove it.
- Windows keeps such a variable as plain text in your account, and every program you start afterwards can read it, coding agents included.
  Use a key with its own low spending limit.
- A walk with the fake model never passes it on. A test holds that.
- In CI, the key belongs in GitHub's secret store. No workflow uses it yet.

## Workarounds

The scripted agent steps around three known defects, so that the walk can reach the end. `result.json` and the last lines of the output
name the ones a run used. The list is `WORKAROUNDS` in `agent/kit.py`.

- `review-block` and `review-notes` are always on. The nine-stage case cannot show these two defects. Each has a case in `cases/later/`
  that is red until it is fixed.
- `retro-pending-drafts` is off unless you ask for it. Never use it on a release candidate: without it, the nine-stage case proves the fix.

## Not here yet

Codex, a real model, Linux, a CI job, and updating a project made by an older beta.
