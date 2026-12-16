# devops/ci-speed: risk and rollback plan

Work kind: `devops` (operational weight). Branch: `devops/ci-speed`. Goal: make Specrew's CI and release
check faster and more reliable with no loss of coverage. The maintainer's words: "is there a way to stay
in a high quality and speed it up?"; the plan agreed with "Yes" (about 00:24, 15 Dec 2026) and this
worktree with "yes" (about 01:00, 15 Dec 2026).

## Recorded deviation: the work kind is declared by branch and records, not by `.specrew/work-kind.yml`

The devops lifecycle template says to declare the kind in `.specrew/work-kind.yml`. That file is
project-level and holds `software-feature` on purpose, by the maintainer's ruling of 2026-09-09
(docs/beta4-findings.md B4F-006 and B4F-020): it states what Specrew is, and the work-kind-runtime
self-consistency check reads it as such. Writing `devops` there to describe one work item would make the
project misdescribe itself. This item therefore follows the devops contract through its `devops/`
branch prefix and the five evidence records in this folder, and leaves `.specrew/work-kind.yml`
unchanged.

**Finding for the product:** there is still no per-work-item work-kind mechanism. A devops item in a
software-feature project has nowhere to declare its kind. No workflow runs the work-kind validator, and
`create-governed-feature.ps1` creates only a software-feature. It is the B4F-006 shape that feature 201
(beta4's bug-bash conduct) hit, now met by a devops item.

**CI finding:** the first push of a new branch carries an all-zero push base, so Specrew CI's governance
step falls back to `origin/main` and validates every iteration the branch inherited, not only its own
changes. A branch cut from another feature's tip therefore reports that feature's record failures as its
own. This branch's first push meets it: a 207 iteration record outside this item's scope (see
`ci-evidence.md`). On GitHub that inherited 207 record passed; the local red was a local-context
artefact (product finding E110 for 207), recorded in `ci-evidence.md`.

**CI finding (202 DRIFT-018 class):** Cross-Platform Validation's push filter names `main`,
`feature/**` and the numbered feature branches only, so a branch with a work-kind prefix (`devops/**`,
`docs/**`, `fix/**`) never runs it on push. DRIFT-018 was the same gap for branches numbered 200 and up.
Test and Specrew CI run on every branch, and Lint is a job of Specrew CI, so the gap is in this one
workflow. The fix adds the three prefixes to that filter, branch filters only, in its own commit after
the dry run.

## Change 1: the sharded release census

What changes:

- `tests/full-powershell-test-sweep.ps1` gains `-ShardIndex` and `-ShardCount` (default 1 of 1, the
  whole census, unchanged). The partition is deterministic: greedy, longest first, over the included
  non-held census, taken before `-ExcludeRelativePath`. The cost model gives known-slow files (those
  with a timeout override) half their ceiling and every other file 45 seconds; a serial file costs its
  whole duration and a parallel file a quarter. The sweep also writes a per-file timing record on every
  run.
- `.github/workflows/publish-module.yml`: `full-test-census` becomes a matrix of 4 shards, `fail-fast:
  false`. Each shard has its own failure and timing artifacts, and `publish-module` needs all four. The
  beta42 exception, the timeout overrides, `-MaxParallel 4` and `-PerFileTimeoutSeconds 420` are
  unchanged.
- `tests/unit/full-sweep-shard-partition.tests.ps1` (registered in `tests/f198-regression-suite.ps1`)
  proves, for 1, 2, 4 and 6 shards, that the union of the shards' `-ListOnly` equals the unsharded list,
  that no file is in two shards, that the partition is deterministic and that an exclusion moves no
  other file. A fixture real run of one shard checks that it runs exactly what it lists and writes the
  timing record.

### Risks and blast radius

| Risk | Effect | Guard |
| --- | --- | --- |
| A file is dropped from every shard | The gate silently becomes a sample | Union test over 1, 2, 4 and 6 shards; mutation-checked (an overlapping partition turns it red) |
| Shards compute different partitions | A file runs twice or never | The partition depends only on the census and the two tables in the sweep, never on runner parameters; determinism check |
| A shard is skipped or cancelled and publish runs anyway | Publish without the whole gate | `needs: full-test-census` waits for every matrix job and requires each to succeed; no `continue-on-error`, no `if` |
| Four runners exhaust the concurrency limit | Other workflows queue | Free plan: 20 concurrent jobs; the census runs at release or on dispatch only |
| The cost model balances poorly | One long shard, little gain | The per-file timing record replaces the model with measurements; the reviewer is told before shard count or parallelism changes |
| Cost | Billing | Standard hosted runners are free for public repositories; larger runners are not used |

The blast radius is the release gate only. No product code, lane or verification plan changes. The
default sweep call (no shard parameters) is byte-identical in output to the previous version (checked:
the unsharded `-ListOnly` matched line for line).

### Rollback

Revert the two commits (the sweep with its test and registry entry, and the workflow). The previous
single-runner census then returns unchanged. Nothing outside the repository is changed by this item, so
no other restore is needed. A tag already pushed to a sharded commit is the maintainer's to move.

## Change 2: the release census starts its longest files first

Each shard starts its parallel files in descending measured seconds, then its serial files. The shard
split does not change: each of the four shards holds the same files as in the beta42 publish run. The
durations are in `tests/support/census-durations.json`, built by
`tests/support/update-census-durations.ps1` from green runs, with each runner's speed taken out.

### Risks and blast radius of change 2

- **Heavy files run side by side.** The longest files of a shard now start together, so each may take
  longer than it did beside short ones. A file near its limit could time out. The replay cannot show
  this, because it keeps each file's time fixed. The dry run has to, and the files to watch are
  `message-identity`, `stale-state-detection` and `validator-hardening-iteration2`.
- **Other neighbours.** Suites that kill processes get other neighbours than in the runs so far. By
  the replay, `process-identity-kill` runs beside none of them. `inline-reviewer-containment` and
  `bounded-verification` overlap for about 16 s, and both clean up by a saved process number.
- **A stale durations file.** It costs time, not coverage: the order never decides whether a file runs.
  A file it does not list is ordered by the partition's model.
- **Blast radius.** The release census and local full sweeps. No product code, and no other workflow.

### Rollback of change 2

**Release condition, the reviewer's ruling of 16 December:** longest first is not used for a release
before a full green dry run of the whole workflow. Dry run 6 was red (`dry-run-evidence.md`).

One command goes back to path order. It takes out longest first and the cap of change 4, with their
tests:

`git revert --no-edit -X ours eda15e0d1 c0c98ff97 c027fa855 d0e211552`

`-X ours` is needed: without it the revert stops on a conflict in this document. It also settles every
other conflict silently, so this check is a required step after the command, before any push:

1. Each of the four shards lists the same files as before the command (`-ListOnly`, with the exclusions
   `publish-module.yml` uses at that commit).
2. Each shard lists all its files in path order.
3. The raised limits are still in the sweep: 900, 600, 600, 900 and 600 s for `validation-contract-lane`,
   `git-path-reads-sweep`, `host-binding-match`, `message-identity` and `stale-state-detection`.
4. `full-sweep-shard-partition` and `every-suite-is-named-by-a-lane` pass.

All four held in a scratch clone at eda15e0d1. If a later commit changes a file that one of these four
commits touches, the command has to be tested again. Deleting only the durations file is not a rollback:
the order would come from the model.

## Change 3: the F-198 registry starts its longest suites first, and three limits are raised

The registry runner starts its pool in descending measured seconds, from
`tests/support/f198-registry-durations.json`; the serial-tagged suites still run alone afterwards. The
Deterministic gate uploads the registry's timing record as an artifact. `message-identity` (900 s) and
`stale-state-detection` (600 s) get more time in the census, and `conformance-detection` (900 s) in the
registry. The maintainer answered "yes to both" at 19:17 on 16 December.

### Risks and blast radius of change 3

- **A suite is dropped or run twice.** `tests/unit/f198-registry-dispatch-order.tests.ps1` compares the
  dispatched set with the registry. It is mutation-checked.
- **A new test file moves others.** Any file added to the census can change the shard split. This one
  moves 165 of 607 files to another shard. By the replay the strict process-killing pairs stay the
  same: only `inline-reviewer-containment` and `bounded-verification`, for about 16 s.
- **A raised limit hides a slower suite.** The timing records show the trend, and the report of each dry
  run names every file above 80 % of its limit.
- **The artifact carries private data.** Its fields are the suite's description, its path inside the
  repository, its status and its times.
- **Blast radius.** The Deterministic gate, local registry runs and the release census. No product code.

### Rollback of change 3

Revert the fix commit and its test commit together: the registry then runs in its listed order, and the
artifact step goes away. The limits are a separate commit and can stay.

## Change 4: at most two heavy files at once

A census file of 200 s or more waits while two such files run, and the next shorter file starts in its
place. The shard split and the listed order are unchanged.

### Risks and blast radius of change 4

- **A waiting file is lost or run twice.** The partition suite runs a fixture with three heavy files,
  four light ones and a serial one, and checks that each runs once. Removing the wrong file from the
  queue turns it red.
- **A serial file slips into the free place.** The same fixture checks that it starts last and alone;
  that mutation turns it red too.
- **It costs time.** By replay no shard takes longer, at median speed or at 1.48.
- **It may not help.** The slowdown of heavy files in dry run 6 comes from one run, and the cap is a
  trial against it. `validator-hardening-iteration2` keeps a thin limit on a slow runner either way.
- **Blast radius.** The release census and local full sweeps.

### Rollback of change 4

Revert eda15e0d1 and c0c98ff97. To go back to path order as well, use the command under change 2.
