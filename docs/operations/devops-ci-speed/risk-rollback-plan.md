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

## Gates before every push

1. The sweep, registry, lane and structural suites exit 0 on Windows.
2. **Linux, in WSL.** Required for every change to the sweep (`tests/full-powershell-test-sweep.ps1`), the
   registry runner (`tests/f198-regression-suite.ps1`), their support files or their suites. These suites
   exit 0 there: `full-sweep-shard-partition`, `full-sweep-direct-exit`, `f198-registry-dispatch-order`,
   `every-suite-is-named-by-a-lane` and `regression-harness-isolation`. The four shard lists are the same
   as on Windows. Added after the red gate on f06e6ed34, by the reviewer's ruling of 16 December.
3. **Every guard that reads the whole `tests/` folder**, whenever a file there is added, split or renamed:
   `test-home-isolation`, `reviewer-launch-stub-guard`, `process-identity-kill` and
   `every-suite-is-named-by-a-lane`; the first also in WSL. Added after the red gate on dad3dd208.
4. Governance with the push base, markdownlint, and the home hook files unchanged.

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

**Out of date since 16 December:** later commits changed the same files, so reverting the two commits no longer
gives the single-runner census. To get it back, take the census job of 1697d4ff6's `publish-module.yml`, or set
one shard in `release-census.yml` with its timeout raised. Neither is tested. As first written: revert the two
commits (the sweep with its test and registry entry, and the workflow). Nothing outside the repository is changed by this item, so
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

One change goes back to path order: add `-StartOrder Path` to the sweep call in the census step of
`.github/workflows/release-census.yml` (until 55f4c9888 it was in `publish-module.yml`). The files then start in path order with no cap on heavy files.
Every shard keeps its files, and the limits stay. It changes the release workflow, so it needs the
maintainer's word like any other change there.

`full-sweep-shard-partition` checks the switch on every push: the order on a fixture, and that shard 3 of
4 keeps its files. Before pushing the rollback, run that suite and `every-suite-is-named-by-a-lane`.

**Why not a revert.** Until the evening of 16 December this plan gave a revert of four commits. It was
tested at eda15e0d1 and broke at aada5a104, hours later: it stopped with an error and left tests of
longest first in place. Later commits had changed the same files. Deleting only the durations file is
not a rollback either: the order would come from the model.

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

Use the switch under change 2, which takes the cap away with longest first. To keep longest first without
the cap, set `$maxHeavyAtOnce` in the sweep to 4; the partition suite's cap checks then have to go too.

## Change 5: two changes to the census list

The maintainer answered "yes to all" on 16 December. `validation-contract-lane` leaves the release census
and stays a job of Specrew CI on every push. `validator-hardening-iteration2` becomes two files.

### Risks and blast radius of change 5

- **A script the contract lane starts stops running in the census.** The partition suite reads the
  wrapper's own list and turns red. Mutation-checked.
- **A check is lost in the split.** All 30 assertion calls and 16 case messages were compared, and both
  versions ran green on f06e6ed34 with the same messages in the same order. Each half turns red when a
  behaviour it covers is broken (`plans-after-beta42.md`).
- **The neighbours change.** 592 of the 606 files the two lists share are in another shard number than
  in dry run 6. The replay's neighbours are in `plans-after-beta42.md`.
- **Blast radius.** The release census, the lane guard and the release manifest. No product code.

### Rollback of change 5

Revert 3f862598e and 7a6fcb5e4 for the contract lane, or aada5a104 for the split. Not tested; the sweep
and its tests have changed since, so test it first.

## Change 6: eight higher census limits

The maintainer answered "1. YES" on 17 December. The files and the measured times are in
`dry-run-evidence.md`, dry run 7.

### Risks and blast radius of change 6

- **A file that really hangs is stopped later**, by 3 to 8 minutes. It is still stopped, and still red.
- **The placement could move**, because the partition prices a file by its limit. The price table keeps the
  old price of all eight, and the four shard lists are the same before and after, order included.
- **Blast radius.** The release census only. `regression-harness-isolation` pins the census limit of
  `conformance-detection`, so that pin moved from 900 to 1,300 s. The registry's limits are unchanged.

### Rollback of change 6

Put the old limits and the old pin back. Take the six new entries out of the price table only if their limits
are the old ones, or the placement moves. `git-path-reads-sweep` and `message-identity` were in the table
before and stay.

## Change 7: Pester's registry key, and the reason of a broken run

Ruled by the reviewer on 17 December after dry run 9. Tests in 522894506, 13 red on the sweep before it; the fix
is ae27f73bd. The reason for it is in `plans-after-beta42.md`.

### Risks and blast radius of change 7

- **The sweep writes to the registry.** On Windows it opens or creates `HKCU:\Software\Pester`, the key that
  Pester creates itself. It deletes nothing, and a key that exists keeps all it holds. On Linux it does nothing.
- **A key that cannot be made stops the whole sweep**, with a message and before any file runs.
- **Pester may move its key.** Then the sweep would make a key that no one needs. A check compares the
  sweep's key with the one in the installed Pester and turns red.
- **The launch command of every Pester file prints more** when a run breaks outside a case. The exit code and
  the status do not depend on it.
- **Blast radius.** The release census only. No workflow and no product code.

### Rollback of change 7

Revert ae27f73bd and then 522894506. Not tested. The race of dry run 9 is then open again.

## Change 8: download retries

Plan C, the maintainer's "1. yes" of 17 December. What was built is in `plans-after-beta42.md`.

### Risks and blast radius of change 8

- **A real fault is repeated.** Only when its output also names a download failure. It costs 3 minutes and the
  warnings show it. The exit code stays the command's own.
- **An outage with an unknown text is not retried.** It is red at once, as before.
- **A test is put behind the script later.** `retry-download.tests.ps1` reads the workflows and turns red.
- **The census placement moves.** The new test file moves about 80 files to another shard. By the price list the
  shards go from 13.4, 17.1, 16.3 and 16.2 minutes to 13.0, 17.6, 15.8 and 16.8. The dry run tests the new one.
- **Blast radius.** The Lint job, the install.sh job, the harness image of the release workflow, and a step that
  runs only on a runner without PowerShell. No product code.

### Rollback of change 8

Revert af6144c89 and then c6ba0c259. Not tested.

## Change 9: the nightly census, and one definition of the census

Plan A, the maintainer's "1. yes" of 17 December. What was built is in `plans-after-beta42.md`.

### Risks and blast radius of change 9

- **The release gate now sits in another file.** `publish-module` still needs every shard.
  `nightly-census.tests.ps1` turns red when the gate gets a condition, an input or a way to be waved through, and
  when a second workflow runs the sweep. The job's name on the run page gets longer.
- **The census token can no longer write.** The release workflow's token could; no test needs it. The dry run
  proves that.
- **The issue job may write issues**, in the nightly only. It runs the script of the default branch, never code of
  the tested branch, and writes only values of a known form.
- **A branch that changes the sweep's parameters** can break the nightly: the workflow file comes from `main`, the
  sweep from the tested branch. The night is then red, not silent.
- **The census placement moves** for 112 files, because of one more test file. By the price list the shards are at
  14.7, 17.2, 15.2 and 16.3 minutes.
- **Blast radius.** The release census and a new scheduled workflow. No product code.

### Rollback of change 9

The nightly alone: disable it on its page in "Actions". All of it: revert 55f4c9888 and then 625b5f981. Not tested.

## Change 10: the census exception renewed for beta43

The maintainer renewed the exception of the two start test files for beta43 alone, at about 15:35 on 19 December:
"Keep both out (Recommended)". Neither E67 nor E105 is fixed in 207: both test files are unchanged since beta42,
and 207's own record still has `start-recovery-flow` red at its FR-024 check. Only the comment in
`release-census.yml` changes, to name beta43. The list of files, the limits and the shards stay as they are.

### Risks and blast radius of change 10

- **The exception outlives beta43.** The comment says to remove it after beta43, and the release notes list both
  files as known issues.
- **Blast radius.** One comment. The release and the nightly leave out the same two files as before.

### Rollback of change 10

Revert its commit. The comment then names beta42 again; the census runs the same files either way.

## Change 11: a limit for workshop-question-marker

The maintainer's "Yes, 900 s for this file (Recommended)" of about 23:55 on 19 December (00:10 in the commit
message and the sweep's comment, corrected by the reviewer), after dry run 13
was red on it (`dry-run-evidence.md`). One line in the sweep's limit table: 420 s to 900 s, about 63 % of its
estimated time on the slowest runner seen.

### Risks and blast radius of change 11

- **The split moves.** A file without a measurement is priced at half its limit, so this file moves from shard 1
  to shard 4 and 407 files change shard. The total stays the same. The next dry run tests the new split.
- **A real hang in this file costs up to 900 s** before it is reported, instead of 420.
- **Blast radius.** The release census and the nightly. No product code.

### Rollback of change 11

Revert its commit. The file then has 420 s again and is red on a slow runner, as in dry run 13.

## Change 12: the census exception renewed for beta44

The maintainer renewed the exception of the two start test files for beta44 alone, at about 00:47 on 22 December:
"Skip both once more (Recommended)". Neither E67 nor E105 is fixed in 207 yet, so taking the exception out would make
beta44's release check red; both are planned for 207's iteration 2. Only the comment in `release-census.yml` changes,
to name beta44. The list of files, the limits and the shards stay as they are.

### Risks and blast radius of change 12

- **The exception outlives beta44.** The comment says to remove it after beta44, and the release notes list both
  files as known issues.
- **Blast radius.** One comment. The release and the nightly leave out the same two files as before.

### Rollback of change 12

Revert its commit. The comment then names beta43 again; the census runs the same files either way.

## Change 13: the Deterministic gate in four parallel parts

The user's word, relayed by the reviewer session, between 11:30 and 11:40 on 22 December: "Split it, bring to 207
now". `specrew-ci.yml` runs the gate's steps in four parts at once, and none of them waits for Lint. A job named
`Deterministic gate` needs all four and stays the required check. The Contract lane no longer waits for the gate. The
steps, their suites and their order within each part are unchanged; `deterministic-gate-split.md` holds the mapping
and the proof.

### Risks and blast radius of change 13

- **A part left out of the required check.** A part that the aggregator does not need could fail without blocking a
  merge. The aggregator checks that it saw four parts, and the comparison script checks that it needs exactly the
  parts. A later part must be added to its needs and to the count.
- **Steps that relied on an earlier step's leftovers.** Steps that ran after the honesty registry in one job now run
  in a fresh checkout. Each suite builds its own fixtures in temp folders, and the registry checks that it leaves the
  repository clean. The first CI run is the test.
- **Runner minutes.** Four parts each pay about 30 s of setup, and Lint no longer gates the gate, so a push that fails
  Lint still runs the gate. Wall time falls; minutes rise by about 2.
- **Blast radius.** Specrew CI on every push. No product code, no limits, and no suite taken out.

### Rollback of change 13

Revert its commit. The gate is one job after Lint again, with the Contract lane after it.

## Change 14: the honesty registry in three shards

The reviewer session's brief of 22 December, under the user's approval of the split. The honesty registry part of the
Deterministic gate runs as a matrix of three shard jobs. The runner assigns every suite to exactly one shard by
measured time. A new registry suite proves the partition and the matrix. The durations builder merges the shards'
timing records. `honesty-registry-shards.md` holds the design and the proof.

### Risks and blast radius of change 14

- **A suite in no shard.** A wrong partition, or a matrix that skips a shard, would drop suites silently. The
  partition is a function of the commit, the shard count is the matrix's own size, and
  `f198-registry-shards.tests.ps1` checks the union and the matrix on every push. Seven planted faults turned it red.
- **A shard left out of the required check.** `Deterministic gate` needs the matrix job, whose result is success only
  when every shard succeeded. 207's guard (every "Deterministic gate - " job is needed) still holds, since the job
  keeps its key.
- **Uneven shards.** A suite that grows changes nothing until the durations file is rebuilt; a new suite is priced at
  30 s. The shard holding conformance-detection is the floor; a slower runner there moves the wall time, not coverage.
- **Runner minutes.** Two more setups, about 1 to 2 minutes a push.
- **Blast radius.** Specrew CI on every push, and the durations builder. No product code, no limits changed, and no
  suite taken out.

### Rollback of change 14

Revert its commit. The registry is one job again.

## Change 15: a limit for review-stop-answers

The maintainer's decision, relayed by the reviewer session, at 22:47 local on 24 December. The question was "Raise the
release check's time limit for review-stop-answers from 420 to 600 seconds? No test is dropped." The answer was "Raise
to 600 s (Recommended)", with the text "Two-line change that goes in with the beta44 merge. Two similar review test
files already have 600 s."

Feature 207 grew the file from 8 to 47 tests after beta43, and no CI step runs it outside the release census. Laptop
runs took 145 to 263 s. Suites timed on both the laptop and the same census shard took 1.07 to 1.12 times as long there
at the median and 1.38 times at the most, which gives about 295 s and 363 s. The second is 86 % of 420 s and 61 % of
600 s. `review-replay-host-order` grew too, to about 260 s by estimate. It keeps 420 s and is watched in the dry run.

### Risks and blast radius of change 15

- **The estimate is wrong.** The beta44 dry run is the first measurement of the file at this size on a runner.
- **A hang is found later.** A file that hangs now holds its slot for 600 s instead of 420 s.
- **Shards.** The file's price stays at 45 s, so every file stays in its shard. Shard 3 still takes longer, because the
  file itself does.
- **Blast radius.** The release census and the nightly census. No product code, and no test taken out.

### Rollback of change 15

Revert its commit. The limit is 420 s again.

## Change 16: the census exception renewed for beta45, and four limits

The maintainer answered two questions at 13:04 on 30 December with "OK for both", relayed by the reviewer session.

1. The exception of the two start test files is renewed for beta45 alone. Neither E67 nor E105 is fixed, so taking the
   exception out would make beta45's release check red. Only the comment in `release-census.yml` changes; the list of
   files stays as it is.
2. Four census limits rise. The three lifecycle walks that 207 added for beta45 (`lifecycle-walk-layer1`,
   `lifecycle-walk-older-beta` and `lifecycle-walk-moved-conversation`) get 1,800 s: on a Windows laptop they took 435
   to about 670 s, 559 s and 546 s against the default 420 s. `review-loop-stops` goes from 600 to 900 s: it took 495 s
   in the beta44 release run. The walks are priced at the default 45 s, so every shard keeps its files.

### Risks and blast radius of change 16

- **The exception outlives beta45.** The comment says to remove it after beta45.
- **A hung walk holds a slot for 30 minutes instead of 7.** The job limit of 120 minutes still bounds it.
- **The new limits are estimates.** No census has timed the walks yet. The dry run for beta45 is the first.
- **Blast radius.** The release and the nightly census, which share the sweep script. The registry keeps its own limits.
  No product code, and no suite taken out.

### Rollback of change 16

Revert its commit. The comment then names beta44 again, the census runs the same files either way, and the four files
get their old limits back.

## Change 17: a limit for git-path-reads-sweep

The maintainer's "yes", at about 14:27 on 30 December, to raising the census limit of `git-path-reads-sweep` from 800
to 1,200 s. In the first beta45 dry run (52741708189) it passed at 728 s, 91 % of its limit, after 382 s in the beta44
dry run. The runner looked slower, and change 16 starts `lifecycle-walk-layer1` in the same moment on the same runner;
the two causes were not separated. 728 s is 61 % of the new limit. The price stays 45 s, so every shard keeps its files.

### Risks and blast radius of change 17

- **A hung run holds a slot for 20 minutes instead of 13.** The job limit of 120 minutes still bounds it.
- **Blast radius.** The release and the nightly census. No product code, and no suite taken out.

### Rollback of change 17

Revert its commit. The limit is 800 s again.

## Change 18: a limit for the two validator-hardening files

The maintainer's "yes", at 15:33 on 30 December, relayed by the reviewer session, to raising the census limits of
`validator-hardening-iteration2-over-claim` and `validator-hardening-iteration2-approval-reuse` from 1,700 to 2,400 s.
207 made the governance check leave closed iterations out, so both files now pass `-IncludeClosed` and judge their
closed fixtures as they did for beta44. In the beta44 dry run they took 1,254 and 1,080 s. One local pair of runs each,
beta44 against now, gave ratios of 1.09 and 1.01, so about 1,360 and 1,090 s on a runner, and about 1,310 s for
approval-reuse on the slowest runner seen. That is at most 57 % of the new limit. The prices stay at 537 s, so every
shard keeps its files.

### Risks and blast radius of change 18

- **The times are estimates.** The first dry run for beta45 ran both files without judging anything. The second is the
  first measurement.
- **A hung run holds a slot for 40 minutes instead of 28.** The job limit of 120 minutes still bounds it.
- **Blast radius.** The release and the nightly census. No product code, and no suite taken out.

### Rollback of change 18

Revert its commit. Both limits are 1,700 s again.
