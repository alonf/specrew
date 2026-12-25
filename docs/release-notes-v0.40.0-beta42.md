# Release notes - v0.40.0-beta42

**Theme**: the show-stopper fixes. Beta42 is feature 207's first iteration, together with features 206, 205 and 203,
all built since 0.40.0-beta41. It changes what you see and how reliably your typed answers are recorded, not what
governance requires.

## Before anything else: Windows projects on Claude Code must run `specrew update`

A project set up or updated with beta41 has Claude hook commands of about 8,050 characters. Claude Code on Windows
refuses to run a command longer than 8,000, so none of Specrew's hooks ran there: your approvals were not recorded, and
sessions opened without orientation.

- `specrew update` replaces Specrew's own hook commands with short ones (about 1,600 characters) and leaves your own
  hooks alone. If it cannot replace them, it says so, names the host, and exits nonzero.
- Going back to beta41 is not a recovery: it writes the long commands again.
- If the hooks stop your session before you can update, set `SPECREW_REFOCUS_DISABLE=1` in the environment Claude Code
  starts from, run `specrew update`, then remove it. Nothing is recorded while it is set.
- `specrew update` also rewrites Specrew's own entries in the home hook settings of Codex (`~/.codex/hooks.json`),
  Copilot (`~/.copilot/hooks/`) and Cursor (`~/.cursor/hooks.json`). They get a new launcher path, and the hook time
  limits become 90 s for Claude Code and Codex and 60 s for Copilot. Your own hooks in those files are untouched.
- `specrew hooks status` now names what is wrong: a command over Claude Code's limit, a Claude Code version the limit
  was not measured on, or a hook setting without the rule that keeps another session's message from being taken as
  yours.

## What is fixed

### On Windows, the review cleanup closes only its own processes

- On Windows, the cleanup after a review round could also close a program that had nothing to do with Specrew, along
  with everything that program had started. Windows reuses the numbers of finished processes. If the reviewer got the
  number of a finished program, the cleanup took that program's still-running children for its own and closed them.
  Betas from 0.40.0-beta2 to beta41 have this on Windows.
- That cleanup now also checks when a process started, and leaves alone any process it cannot prove is its own. Each
  process it closes, or leaves alone for this reason, is listed in `.specrew/runtime/review-process-kills.jsonl`.

### Your typed answers are recorded once, for the right thing

- A typed send-back can no longer be turned into an approval through a hook hand-off file.
- On Claude Code and Codex, a boundary approval you already used can no longer be recorded again for a later boundary,
  even if Specrew's own ledger is cut short or deleted. If Specrew cannot tell that an approval was typed for the
  boundary that is waiting, it records nothing and tells you.
- A quick reply no longer leaves a turn without a record. If you send your next message while the previous turn's Stop
  is still running, the new turn now gets its own token and can declare its end.
- A review that was refused because your before-implement approval came from an older Specrew now runs. It gets the
  minimum of 2 rounds, and the record notes that its sender could not be checked.
- A review stop that ended days earlier no longer reads as waiting for an answer. A stop line typed when no stop is
  waiting is not recorded, and you are told so in one line: "no review stop is waiting for an answer now", naming what
  is waiting if anything is.
- A workshop Stop cut off by the hook time budget no longer leaves the open question on a lens that has closed. The
  budget is raised to 45 s, and a skipped check is said.

### Specrew writes less into your project

- Opening or resuming a session writes no tracked file. Task progress and state.md change only when a task changes.

- A status request or a preflight-only sync changes no file.
- A closed or sealed iteration's records are not rewritten.

### Syncs and checks that refused for the wrong reason

- The lint step runs in batches, so a long list of changed files no longer fails to launch. A launch that cannot start
  is named, with one step to fix it.
- The lint step's own repairs no longer make the same sync refuse over a dirty working tree, and every repair it made
  is kept even when a later batch fails.
- File paths are read exactly as git writes them: names with spaces, quotes, non-ASCII characters, leading dashes,
  different case, or in a project nested inside a larger repository.
- The governance check finds the active iteration. A lane that failed outside a test no longer passes, and a failing
  lane keeps its failure text.

### From 205: the design workshop

- One lens order, defined once, problem space before solution space. The agenda is grouped under "problem space",
  "both spaces" and "solution space".
- The code-implementation lens is refreshed against official release notes, and shows one "last checked" line per
  stack, marked stale after 90 days.

### From 206

- `specrew start` with no console and stale session state refuses in plain words, instead of looping.

### From 203: beta5 stabilization

- **You approve a review budget once.** The budget is approved inside the before-implement verdict. The review then
  runs round after round on the approved hosts, without asking, until the code is clean or the budget is spent. A spent
  budget costs one typed top-up, which also starts the next round.
- **Nothing is recorded that you did not give, and what you give is recorded the first time.** Approvals, top-ups,
  stop answers and workshop replies come from the turn you actually typed, including after a context compaction. A
  quoted phrase, a phrase in backticks, pasted content, a compaction summary or the agent's own text is never recorded
  as yours.
- **When something you typed is not recorded, you are told in the same turn**: what was looked for, what it was taken
  for, and that nothing was recorded.
- **Fewer stops.** Every stop that remains protects your authority or asks for a decision only you can make. Every
  turn that waits on you ends with one line naming what to type, and a workshop confirmation costs one reply.

- **A feature merged into main in your clone has its claim released** when a session starts or a boundary syncs, and
  a release record is written. A feature closed out but not merged keeps its claim. (Detection through the remote main
  and branch ancestry, and pruning at `specrew start`, are still to come in a later beta.)
- The hook-output journal holds one line per write under concurrent writers.

## Known open issues in beta42

`specrew start` only; sessions opened normally, through the SessionStart hook, are not affected:

- **`specrew start` cannot clear a stale session without a console** (207 E67). When a saved session points at a
  feature folder that no longer exists, start asks you to confirm clearing the stale references, and with no console
  it cannot ask, so it stops. Run it in a terminal to clear them.
- **This beta's release check skipped two `specrew start` test files, once** (207 E67 and E105): the stale-session
  test above, and a first-run test whose own five-minute limit on a whole `specrew start` run was crossed while the
  release check ran four test files at a time. No hang was found: that test passes in about 75 seconds on its own,
  and a first run without a console skips the first-run questions by design. Both files return to the release
  check after this beta.

Being fixed in 207, next in line:

- **On macOS, when Specrew recovers from a review round that crashed, it could in a very rare case close processes that
  aren't its own.** We know of no report of this.
- **A workshop answer is bound to whatever question Specrew's record names, not to the question on screen**. A
  copied or stale record can attach an answer to the wrong lens. The repair tool refuses a stuck question on a closed
  lens (F4); the recovery is for the agent to ask the question again.
- **A boundary packet's marker is hidden** (low impact). The approval line you type names the target boundary, and that
  is checked; the "from" side is not visible.
- **Calling a Specrew script with `pwsh -File` and a list argument fails**. Call it with `&` instead. A fix will
  make the wrong call explain the right one.

Planned for later betas:

- **The governance check warns `handoff-block-missing` at every boundary**, even when the packet was shown to you. The
  warning is noise: ignore it, nothing is missing.
- The lint step lints deployed and managed files; the working-tree refusal names its paths; stale plan
  wording; the workshop skill's checkpoint example fails from PowerShell, and its last step conflicts with the specify
  gate; task-state and template fixes.
- Validator deadlocks around review records, defer entries, the derived independent-review block, partial
  sign-off and reset lines, and merged features' claims.
- Review-stop answers lost after recovery; "not recorded" notices for turns you did not type; the reviewer
  catalog rewritten by a launch; no governed specify or clarify in a later iteration; one line that says where you are
  and what to type next.
- Display items (peer session names, the start prompt, the closeout dashboard, the focus line) and an
  end-to-end acceptance replay.

## Validated on

The 207 branch, with `ae52edbd1` as its last fix and this release's documentation on top: the whole regression registry,
run alone on Windows with the home hook files unchanged before and after, and the three CI workflows (Test, Specrew CI,
Cross-Platform Validation). The release is that branch merged with the work that makes CI faster. The package is
published only if the release check passes on the tagged commit. That check leaves out the two `specrew start` test
files named under the known issues.
