# Real-host walk: the case file

A case is one JSON file, `<id>.json`, in `tests/real-host/cases/` or a folder below it. It says what the human types, which scripted agent part answers,
and what must be true in the stored records afterwards. JSON, because Python and PowerShell both read it without an add-on.

## Who writes what

| Part | Where | Owner |
| --- | --- | --- |
| Driver and fake model | `tests/real-host/*.py` | CI speed crew |
| Agent parts: what the scripted agent runs and writes | `tests/real-host/agent/` | CI speed crew |
| The nine-stage case | `tests/real-host/cases/` | CI speed crew |
| Cases for the fixes of iteration 207/002 | `tests/real-host/cases/207/` | 207 crew |

`--cases <folder>` adds a folder from another worktree. A case name must be unique over all folders.

## A case

```json
{
  "schema": 1,
  "id": "empty-plan-is-refused",
  "about": "An empty iteration plan must not open the plan approval.",
  "start": {
    "from": "case", "case": "nine-stages", "after": "choose-option",
    "change": [{ "write": "{iteration}/plan.md", "text": "" }]
  },
  "turns": [
    {
      "id": "ask-for-plan",
      "say": "Continue with the plan.",
      "agent": "sync-plan",
      "expect": {
        "steps": { "sync": { "exit": 1 } },
        "pending": null,
        "last_authorized": "clarify",
        "unchanged": ["history"]
      }
    }
  ],
  "end": { "governance": { "exit": 0 } }
}
```

## Start

- `{"from": "new"}`: the driver creates a project and a private home, and runs the packed module's init there.
- `{"from": "case", "case": ..., "after": <turn id>}`: a stored project. The driver saves the project **and** its home after that turn
  and restores both at the same path. If no saved copy exists for this exact module package, it runs the earlier case first.
  Each saved project names who made it. If the driver's code, the module's build or the earlier case has changed since, or if it used a
  workaround that this run does not allow, the case is refused with exit 8. `--fresh` walks the earlier case again. A set always does, once.
  `"module": "earlier"` on this start means that an earlier module made the project: the one that `--from-module` names. Each module has
  its own workarounds. With `"update": true` the driver then commits what is open, runs the candidate's `specrew update`, commits that,
  and starts a new host conversation. An update that ends with another exit state than 0 fails the case before the host starts.
  `"from_version": "0.40.0-beta45"` names the version of that earlier module. A run that gives another one, or none, ends with exit 2 before
  anything starts. A set can name it too, for all its cases.
  With `"keeps_review": true` too, the case fails unless every file of the stored review is still there, byte for byte, when the new
  conversation has started and before the first line is typed. A project without a stored review fails it as well.
- `change` then makes the bad state: `write` (path and `text`), `delete` (path), or `json` (path, `set`: key path to value). `commit: true`
  on the start commits the change.

Stored projects are never committed: they hold absolute paths, and approvals tied to commits. A run rebuilds them.

## Turns

Each turn has an `id`, one human input (`say`, `approve`, `offered` or `defer`), an `agent` part and an `expect`.

- `say`: an ordinary line, typed as it is. A line that begins like an approval or a deferral is rejected when the case loads.
- `approve`: a stage name; `with` adds text after it. The driver composes the line, so no approval phrase is stored in a file. It types
  only when that stage is pending in the records. `"early": true` is for a case that approves on purpose with nothing pending.
- `offered`: a line that carries authority but is not a stage approval, such as a deferral or the line that ends a review. The
  driver types what the product itself offered. `pattern` is a regular expression, searched in the newest output of a `step` or in a
  `file`. Exactly one distinct line must match, or the run ends with nothing typed. `fill` gives the values for its `<placeholders>`. For a
  value that only the product knows, such as a finding's id, give `{"pattern": "finding-[0-9a-f]{16}"}`: it is searched in the same output and
  must fit exactly one value. Only steps of this same case count, not those of the case it starts from.
- `defer`: puts off one finding at a stop that lists the findings but offers no line for them: `step`, `finding` (its title) and `to`.
  The driver takes the id from the product's list in the newest output of that step, so exactly one listed finding must have that title.
- `reviewer`: what the scripted reviewer reports in this turn, for example `{"findings": [{"severity": "major"}]}`. Without it the
  reviewer finds nothing. `"earlier": "resolved"` or `"still-open"` is its answer for every finding of an earlier round that Specrew asks it
  about. With `earlier` and no such question, the turn fails.
- `agent`: the name of an agent part. Several can be listed and run in order. Each command in a part has a step name.

In a project that already has the feature `001-greet`, the parts build a second one, `002-farewell`: the same script and texts, with
`farewell.ps1` and `Goodbye, <name>!`. The case names the same parts; its typed lines should ask for that script.

Paths may use `{feature}` and `{iteration}`; all are relative to the project.

## A review stop, or a deferral

A round with a major finding does not stop while review budget is left, and a second round on unchanged files is refused. The nine-stage plan
has a budget of two rounds. To meet a stop with exactly one open finding, start after `review-round`, change the script, and run round 2:

```json
{
  "schema": 1,
  "id": "sample-review-stop",
  "about": "The human defers the one major finding at the review stop, then the sign-off opens.",
  "start": {
    "from": "case", "case": "nine-stages", "after": "review-round",
    "change": [{ "write": "greet.ps1", "text": "# Prints one greeting.\nparam([string]$Name)\n\nif ([string]::IsNullOrWhiteSpace($Name)) {\n    [Console]::Error.WriteLine('A name is needed. Example: ./greet.ps1 -Name Ada')\n    exit 1\n}\n\n\"Hello, $Name!\"\n" }],
    "commit": true
  },
  "turns": [
    { "id": "round-2", "say": "Run the review round.", "agent": "review-round", "reviewer": { "findings": [{ "severity": "major" }] } },
    {
      "id": "answer",
      "offered": {
        "step": "review", "pattern": "defer finding <id> to <[^>]+>",
        "fill": { "id": { "pattern": "finding-[0-9a-f]{16}" }, "backlog item or iteration": "beta46" }
      },
      "agent": "review-round"
    },
    { "id": "review-record", "say": "Write the review record and bring it to me.", "agent": "write-review-after-finding" }
  ]
}
```

The new script must still pass its two tests when the case is about the review, because Specrew runs them before a round. Here it is the scripted agent's own script with one comment more.

| Part | What the agent does | Steps |
| --- | --- | --- |
| `review-round` | runs the review command: a new round, or the relay of a typed deferral | `review` |
| `change-script` | changes the first line of the script, runs its tests and commits: the crew's change after a round | `tests`, `commit` |
| `ask-about-findings` | raises the stop by a question while a round is left, and shows the block as printed | `review` |
| `end-review` | relays the typed line that ends the review | `review` |
| `write-review-after-finding` | the review record and the sign-off; its words name the finding | `governance`, `sync` |
| `write-review-after-nothing-new` | the same, after a last round with nothing new; its words say so | `governance`, `sync` |
| `commit-review-record` | the review record, committed; no sign-off yet | `review-block`, `commit` |
| `ask-for-sign-off` | the sign-off alone, with nothing written and nothing committed before it | `sync` |
| `override-block` | the review command's own override, then the sign-off | `override`, `sync` |
| `evidence-but-one` | after `approve-retro`: evidence for all concerns except `security-surface`, then the closeout | `sync` |
| `close-after-deferral` | puts the recorded decision into the gate's row, then the closeout; without a recorded one, the closeout only | `sync` |

A deferral may be recorded only when its own turn ends. So the turn that types it uses `acknowledge`, and `close-after-deferral` is a later turn.

## Expectations

Checked when the turn has ended and the hooks are done. Every named item must hold; anything not named is not checked.

| Item | Checks |
| --- | --- |
| `pending`, `last_authorized` | the stage in `.specrew/start-context.json`, or `null` |
| `history` | the stages approved so far, in order |
| `approval` | the newest approval record: `boundary`, `host`, `source`, and `contains` for the human's own added words |
| `steps` | a named step: `exit`, a number or `"nonzero"`, and `says`, a regular expression for what the product printed, read as one line without line breaks |
| `steps`, for `reviewer` | what Specrew asked the reviewer in this turn's round, for `says` |
| `files` | a path: `exists`, `min_bytes`, `absent`, or `says`, a regular expression for its text, read as one line without line breaks |
| `count` | a pattern for files, such as `{iteration}/*.pending`, and how many there must be. A misspelled pattern also finds 0, so show once that it finds something |
| `json` | a list of: `file`, `key` (a key path) and `equals` |
| `jsonl` | a list of: `file`, `match` (key paths and values), then `count` (matching records), `added` (new in this turn) or `last` (values in the newest). For a list inside a JSON file, add `list` with its key path |
| `unchanged` | `history`, or paths whose content must be the same as before the turn |
| `governance` | `exit`: the exit state of the governance check, run by the driver itself. `"keep_output": true` keeps everything it printed in `result.json`, also when it holds; without it, only the end is kept, and only on a failure |

There is no item for the agent's words or the screen. `end` takes the same items, after the last turn.

## A case that proves a fix

It has a control: the same steps on the published version that has the defect, red there for the reason on record. Check that reason with `says`,
not only the exit state. A case that is green on both versions is a regression case and is not cited as proof of the fix.

## Result

One `result.json` per run in the run folder, outside the repository, with each turn's typed line, expected and found values, and the slowest
hook the host recorded. It names the driver (its commit, whether its files equal that commit, and their content hash), the module's version,
the commit in its build stamp (`build`, null without a stamp) and its content hash, the host's version, the machine's offset from UTC, and
the workarounds the scripted agent used (see the README).

`partial` is true when a run did not walk the whole case for its own sake. That has two reasons: `--after` left out the first turns, or
another case needed this one only up to a certain turn, as in `earlier/result.json`. In the second case it does not mean that the walk was
cut short: every turn up to that one was walked and checked. Only the checks under `end` were not made, even when that turn is the last one.
What tells a stopped walk is `exit`, and `stopped` with the reason.

`earlier_project` is null for a case that starts new. Otherwise it names the saved project that the case started from: whether this run walked it,
its driver, module and time, and the workarounds it used.

For a case that starts with an earlier module, `module`, `turns` and `workarounds` are the candidate's only. `earlier_module` has the same
facts for the earlier one, whose own result is in the folder `earlier/` when this run walked it. `blocked` and `left_running` cover both.
`update` holds the exit state, the seconds, how many files changed (`changed_files`: what git's commit of the update holds), how many more differ
only in line endings (`only_line_endings`: no change of the product), the end of its output (all of it
is in `update.txt` beside the result), `real_installs`:
how many files of the real npm and uv folders were compared around the update, the versions found, and how many lines changed, `candidate_in`:
whether `SPECREW_MODULE_PATH` and `PSModulePath` both led to the candidate (if one does not, nothing is updated and the exit is 8), and
`review_store`: how many files the stored review had, which of them changed or are gone, and how many are new.

`blocked` lists each start of `codex`, `copilot` or `gh` that a stand-in refused: program, arguments and time. It is empty when there was none.
`left_running` lists each program that still ran after the host, `init` or the governance check had ended and that the driver then ended: program and start time.
`detached_reviews` names each new record of a review that Specrew started outside the walk.

| Exit | Meaning |
| --- | --- |
| 0 | every expectation held |
| 1 | an expectation failed, the update failed, or the product did not offer exactly one fitting line |
| 2 | the case file or the command is wrong: nothing was started |
| 3 | unknown screen, or the typed line was not visible: capture saved, nothing more typed |
| 4 | not a project and home the driver created, or a program the driver could not hold: nothing typed |
| 5 | the home hook files or the machine state changed during the run, the update changed the real npm or uv folders, or Specrew started a review outside the walk |
| 6 | a turn did not end in time |
| 7 | the driver itself failed |
| 8 | campaign authority is off in the module, or a saved project does not fit this run: no host was started |

## Sets

The release test is a named set, `tests/real-host/sets/<name>.json`: a list of `cases` and of `folders` whose cases all belong to it. A
folder that is missing or empty is an error, never a smaller set. Every case in the set must hold before the tag.

A case for a finding that is placed after the release stays out of the set, in the folder `cases/later/`. It is still red when run. There
is no "expected to fail" mark inside a case.
