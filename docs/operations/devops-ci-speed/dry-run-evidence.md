# devops/ci-speed: dry-run evidence

## Dry run 1: run 49425946918 (sharded release gate, a0bc167e7)

publish-module.yml, `workflow_dispatch`, `release_mode` dry-run, on `devops/ci-speed` at a0bc167e7,
dispatched 00:06:45Z on 15 Dec 2026. Four census shards at `-MaxParallel 4`, `-PerFileTimeoutSeconds
420`, with the timeout overrides and the beta42 exception unchanged.

Result: **failure**, on one file in shard 3 (below). Shards 1, 2 and 4 green. prepublish-validation
green. publish-module skipped, as it must be when a shard is red.

| Shard | Files | Job wall time | Setup | Test step | Sum of file times | Result |
| --- | --- | --- | --- | --- | --- | --- |
| 1 of 4 | 140 | 25.5 min | 2.8 min | 22.6 min | 4,420 s | green |
| 2 of 4 | 155 | 26.7 min | 2.6 min | 24.1 min | 4,042 s | green |
| 3 of 4 | 155 | 29.7 min | 3.2 min | 26.4 min | 5,504 s | red: 1 file |
| 4 of 4 | 154 | 30.4 min | 5.5 min | 24.8 min | 5,152 s | green |

The whole gate took 30.4 min, set by the slowest shard. The single-runner census took 117 of its 120
minutes in run 49391027630. No shard came within 20% of its 120-minute job timeout, and no file timed
out. Setup varies with the squad CLI install (2.6 to 5.5 min).

The 604 files across the four shards are the census of 606 minus the two beta42 exception files.

### The five slowest files per shard (seconds, from the timing artifacts)

Shard 1:

- 289.4 `tests/unit/presented-check.tests.ps1`
- 223.2 `tests/unit/crossing-presentation.tests.ps1`
- 215.8 `tests/integration/pr-review-integration.tests.ps1`
- 178.0 `tests/unit/verdict-pairing.Tests.ps1`
- 154.7 `tests/integration/agent-led-workshop-replay.tests.ps1`

Shard 2:

- 882.3 `tests/integration/validator-hardening-iteration2.ps1` (override 1,800 s)
- 311.2 `tests/unit/message-identity.tests.ps1` (override 600 s)
- 281.9 `tests/integration/start-command.ps1`
- 261.7 `tests/integration/conformance-detection.tests.ps1` (override 900 s)
- 98.8 `tests/unit/cited-turn-entry-build.tests.ps1`

Shard 3:

- 541.2 `tests/unit/overclaim-dirty-check-separator.tests.ps1` (override 900 s)
- 492.4 `tests/integration/validation-contract-lane.ps1` (override 600 s)
- 350.9 `tests/unit/host-binding-match.tests.ps1` (default 420 s: 84% of its limit)
- 270.4 `tests/integration/project-path-resolution-regression.ps1`
- 256.6 `tests/integration/codex-capture-line-agrees-with-record.tests.ps1`

Shard 4:

- 556.9 `tests/unit/deployed-engine-launch.tests.ps1` (override 900 s)
- 297.8 `tests/unit/git-path-reads-sweep.tests.ps1`
- 216.0 `tests/bootstrap/Sc012to015Acceptance.Tests.ps1` (override 900 s)
- 214.3 `tests/unit/review-loop-stops.Tests.ps1`
- 205.8 `tests/unit/review-budget-loop.Tests.ps1`

### What the measurements say about the partition model

The partition's cost model (no durations existed before this run) overestimates the known-slow files.
It prices a file with an override at half its ceiling. Measured: validate-governance-changed-only took
153.4 s (ceiling 1,800 s, modelled 900 s), and verification-plan-end-to-end took 87.6 s (ceiling 1,200
s). Meanwhile several files without an override are among the slowest: presented-check 289 s,
host-binding-match 351 s, git-path-reads-sweep 298 s, and start-command 282 s. The shard sums range
from 4,042 to 5,504 s. A partition built from these measurements is the next balancing step. It
changes one variable and comes to the reviewer first. host-binding-match at 351 s of a 420 s limit is
the nearest file to a timeout.

### The red: tests/unit/position-key-identity.Tests.ps1 (cause pending, E111)

One case of 31 failed, after 82.6 s, exit 1:

```text
FAIL: [antigravity, one after the other] the message is reserved under one key, not one per fire
(got 2: 53120e2e/PreInvocation/typed-act/; 7bdf2211/PreInvocation/typed-act/)
```

The same case passed for cursor, and both hosts passed the "together" (concurrent) form. This is
product behaviour, not the census harness. The reviewer sent it to the 207 crew as E111. Per the
standing rule, it was not rerun.

Cause, from the 207 crew's analysis: a real timing window. The product treats a repeat fire as the
same message for 5 s, measured from each hook run's start. On a loaded runner the sequential case
overruns it. The product fix is in 207's iteration 2. Until then the suite runs serial in the census
(commit 60447671e, on the reviewer's ruling): a placement change, with every assertion kept.

## Dry run 2: run 49431700282 (60447671e, with position-key-identity serial)

A fresh `workflow_dispatch` dry run on the new head, not a rerun. It includes the Cross-Platform filter
fix (7e57779e5) and the serial placement (60447671e). The new serial entry moved files between shards.

Result: **success**. All four shards, prepublish-validation and the dry-run publish-module job are
green. The run took 32.2 min from start to the end of publish-module.

| Shard | Files | Job wall time | Setup | Test step | Sum of file times | Result |
| --- | --- | --- | --- | --- | --- | --- |
| 1 of 4 | 141 | 20.6 min | 3.1 min | 17.4 min | 3,535 s | green |
| 2 of 4 | 152 | 30.4 min | 2.6 min | 27.7 min | 4,490 s | green |
| 3 of 4 | 156 | 26.0 min | 3.0 min | 22.9 min | 4,722 s | green |
| 4 of 4 | 155 | 31.7 min | 2.7 min | 28.9 min | 6,019 s | green |

No shard came within 20% of its 120-minute job timeout, and no file timed out. position-key-identity
ran serial in shard 2 and passed.

### The five slowest files per shard (seconds)

Shard 1:

- 213.3 `tests/unit/crossing-presentation.tests.ps1`
- 183.9 `tests/integration/pr-review-integration.tests.ps1`
- 169.6 `tests/integration/agent-led-workshop-replay.tests.ps1`
- 155.1 `tests/integration/validate-governance-changed-only.tests.ps1` (serial)
- 150.0 `tests/unit/hook-output-journal.tests.ps1`

Shard 2:

- 815.8 `tests/integration/validator-hardening-iteration2.ps1`
- 277.7 `tests/integration/conformance-detection.tests.ps1`
- 274.3 `tests/integration/start-command.ps1`
- 244.7 `tests/unit/message-identity.tests.ps1`
- 154.5 `tests/unit/review-budget-loop.Tests.ps1`

Shard 3:

- 547.7 `tests/integration/validation-contract-lane.ps1`
- 447.5 `tests/unit/overclaim-dirty-check-separator.tests.ps1`
- 258.1 `tests/unit/host-binding-match.tests.ps1`
- 235.0 `tests/integration/codex-capture-line-agrees-with-record.tests.ps1`
- 211.3 `tests/integration/project-path-resolution-regression.ps1`

Shard 4:

- 628.3 `tests/unit/deployed-engine-launch.tests.ps1`
- 378.3 `tests/unit/git-path-reads-sweep.tests.ps1`
- 299.1 `tests/bootstrap/Sc012to015Acceptance.Tests.ps1`
- 277.5 `tests/integration/stale-state-detection.tests.ps1`
- 209.8 `tests/integration/crew-charter-ownership.tests.ps1`

Across the two runs the shard sums spread from 3,535 to 6,019 s, and the slowest shard is 11 min longer
than the fastest. The measured-partition proposal addresses that.

### Finding: a green shard uploaded a failures artifact

Shard 3 of dry run 2 was green, yet it uploaded `full-test-census-failures-shard-3`. The file inside is
not a census failure. It is the deliberate red of the fixture sweep that
`tests/unit/full-sweep-direct-exit.tests.ps1` runs: one entry, `tests\direct-exit.tests.ps1`, output
`DIRECT-EXIT-SENTINEL`. That fixture sweep inherits `RUNNER_TEMP` and writes its failure report to the
same fixed name the real census uses. A green outer sweep writes no failures file, so the fixture's file
is what gets uploaded. This predates the sharding: the single-runner census had the same path and the
same name. A red outer sweep writes its report last and overwrites the fixture's, so a red shard's
artifact is right. A green shard, though, publishes a failure that did not happen, and so does a job
that times out before the outer sweep ends. Clearing the file when the sweep starts would not help,
because the fixture writes it during the run. The fix belongs in the sweep, which this item owns: the
fixture suites point `RUNNER_TEMP` at their own temp folder, as the partition suite already does, or
a green outer sweep removes the fixed-name file at its end. It comes in its own commit after the
publish run.

## Dry run 3: run 49451103262 (W7 measured partition, 6e331ed73)

Result: **failure**. Shards 1 and 3 green; shard 2 red with 25 files; shard 4 lost its runner. Not
rerun: a rerun needs the maintainer's word. Publish was skipped, as the gate requires.

| Shard | Test step | Wall time | Result |
| --- | --- | --- | --- |
| 1 of 4 | 03:01:01 to 03:42:19 UTC | 41.3 min | green, 152 files |
| 2 of 4 | 03:01:08 to 03:15:37 UTC | 14.5 min | red, 25 of 150 files |
| 3 of 4 | 03:01:01 to 03:19:19 UTC | 18.3 min | green, 151 files |
| 4 of 4 | from 03:01:29 UTC | lost at 03:48:55 | runner lost communication |

The model predicted about 24 minutes a shard. The two green shards came in at 41.3 and 18.3.

### The five slowest files per shard (seconds)

Shard 1: `tests/integration/validator-hardening-iteration2.ps1` 1,457.4;
`tests/bootstrap/Sc012to015Acceptance.Tests.ps1` 335.1;
`tests/integration/project-path-resolution-regression.ps1` 258.5;
`tests/unit/host-binding-match.tests.ps1` 228.3; `tests/unit/approval-form.tests.ps1` 226.6.

Shard 3: `tests/unit/overclaim-dirty-check-separator.tests.ps1` 274.5;
`tests/unit/review-budget-loop.Tests.ps1` 171.2; `tests/integration/start-command.ps1` 157.1;
`tests/unit/crossing-presentation.tests.ps1` 142.2;
`tests/integration/validate-governance-changed-only.tests.ps1` 100.1 (serial).

Shards 2 and 4 left no timing artifact (below).

### Near its timeout: validator-hardening-iteration2

It took 1,457.4 s against its 1,800 s override: 81 %, inside the 20 % margin the reviewer set for a
report. It took 882.3 s in dry run 1 and 815.8 s in dry run 2, so this run was 1.8 times its
measured value. It alone made shard 1 the long pole.

### Shard 2: 23 files failed in 0.03 s, and the sweep's own files were gone

Progress reached 125 of 150 at 03:15:27. At 03:15:34 every file still queued failed within about
0.03 s, `tests/unit/receipt-disclosure.tests.ps1` through
`tests/unit/wrapper-registry-parity.tests.ps1`. A file that fails that fast never started its own
work. The two long files still running failed at the same moment:
`tests/unit/git-path-reads-sweep.tests.ps1` (164.65 s) and
`tests/unit/deployed-engine-launch.tests.ps1` (206.04 s). So did the two just before the queue,
`tests/unit/plan-crossing-pending.tests.ps1` (11.65 s) and
`tests/unit/pretag-slice4-capture-containment.tests.ps1` (7.66 s).

The sweep then printed both of its records under `RUNNER_TEMP`, the failures file and the timing
file. Both upload steps ran 0.1 s later and found neither file (`if-no-files-found: ignore`), so the
run has no shard 2 artifact. Something removed files the sweep had just written there, or the
folder itself. No file in this shard reads `RUNNER_TEMP` or runs a nested sweep, so this is not the
finding-4 path.

### Shard 4: the hosted runner lost communication

The test step never ended and the job failed at 03:48:55, 47 minutes in, with GitHub's annotation:
"The hosted runner lost communication with the server. Anything in your workflow that terminates
the runner process, starves it for CPU/Memory, or blocks its network access can cause this error."
The log stops before the first progress line could be read.

### What changed against dry run 2

The code under test is the same apart from 72c178973 (the fixture `RUNNER_TEMP` and the belt) and
the W7 partition, which moves files between shards. The process-killing containment suites now sit
together in a different way. `isolated-task-containment` and `review-windows-runtime` moved from
shard 1 to shard 4. `inline-reviewer-containment` and `worktree-containment` share shard 2. In dry
runs 1 and 2 they were split between shards 1 and 3, both green. This is a lead, not a cause. The
cause cannot be read from this run, because the two shards that broke left no artifact. The cause of
the two broken runners is **unproven**. E114 is the suspected cause, not the established one.

### Diagnosing the two broken runners (suspected cause: E114)

Diagnose first; no placement rule for the containment suites yet. Commit 0c122c9c7 gives the census
job `-TraceFiles`: a line as each file starts and ends, with UTC time, whether `RUNNER_TEMP`, the
temp folder and the checkout still exist, and the count of live pwsh processes, plus the last 40
lines of output of each file that does not pass. The lines stream into the job log, so they survive
even a runner that dies before its artifacts upload. Coverage, order and placement are unchanged.
The hypothesis to test: a containment suite kills processes beyond its own tree. The W7 dry run is
dispatched again on that commit, which is a new run, not a rerun.

## Dry run 4: run 49460597849 (W7 partition with the E114 trace, 75b5d91ee)

Result: **success**. All four shards green; the dry-run publish job green. Same partition as dry run
3, and the two broken runners did not recur. So this placement does not always break a runner. One red
and one green run cannot show whether it makes a break more likely. The cause stays unproven; E114 is
suspected.

| Shard | Test step | Wall time | Files |
| --- | --- | --- | --- |
| 1 of 4 | 04:11:13 to 04:53:03 UTC | 41.8 min | 152 |
| 2 of 4 | 04:11:01 to 04:28:13 UTC | 17.2 min | 150 |
| 3 of 4 | 04:11:55 to 04:35:05 UTC | 23.2 min | 151 |
| 4 of 4 | 04:11:16 to 04:28:30 UTC | 17.2 min | 151 |

The whole run took 45.3 minutes (04:08:19 to 04:53:39), against 32.2 for dry run 2.

### The five slowest files per shard (seconds)

Shard 1: `tests/integration/validator-hardening-iteration2.ps1` 1,452.1;
`tests/bootstrap/Sc012to015Acceptance.Tests.ps1` 351.5;
`tests/integration/project-path-resolution-regression.ps1` 262.1;
`tests/unit/approval-form.tests.ps1` 233.5; `tests/unit/host-binding-match.tests.ps1` 231.2.

Shard 2: `tests/unit/deployed-engine-launch.tests.ps1` 371.7;
`tests/unit/git-path-reads-sweep.tests.ps1` 248.6;
`tests/integration/stale-state-detection.tests.ps1` 210.8; `tests/unit/verdict-pairing.Tests.ps1`
182.0; `tests/integration/codex-capture-line-agrees-with-record.tests.ps1` 178.3.

Shard 3: `tests/unit/overclaim-dirty-check-separator.tests.ps1` 371.5;
`tests/unit/review-budget-loop.Tests.ps1` 225.9; `tests/unit/crossing-presentation.tests.ps1`
191.0; `tests/integration/start-command.ps1` 185.2;
`tests/integration/validate-governance-changed-only.tests.ps1` 142.3 (serial).

Shard 4: `tests/integration/conformance-detection.tests.ps1` 355.1;
`tests/unit/message-identity.tests.ps1` 327.1; `tests/integration/validation-contract-lane.ps1`
196.2; `tests/unit/presented-check.tests.ps1` 155.1; `tests/unit/review-loop-stops.Tests.ps1`
153.6.

### What the trace shows

Every shard printed one start and one end line per file (300 to 304 lines). No line reports
`RUNNER_TEMP`, the temp folder or the checkout missing. The live pwsh count peaked at 9 to 12. The
containment suites ran without a drop in other files' processes. The one fall, from 5 to 2 across
`isolated-task-containment`, is the pool draining before the serial
`isolated-task-launcher`: no file started from 04:12:21 to 04:12:44, and the files that ended in
that window ended green. The trace was not yet
in place for dry run 3, so it rules out nothing about that run. It also samples only when a file
starts or ends, and counts only pwsh processes, not the runner's own.

### Why shard 1 took 41.8 minutes (corrected 16 December)

The first version of this section said the rest of the shard drained around 04:31 and the long file
then ran on alone to the end, and that W7 made the run slower. The trace and a replay show otherwise.

`validator-hardening-iteration2` started 13.3 minutes in and took 1,452 s, 81 % of its 1,800 s
timeout, as in dry run 3 (1,457 s). In dry runs 1 and 2, on the earlier partition, it took 882 and
816 s. Why it is slower is not known. The next file in path order was the serial
`position-key-identity`, which waits for the pool to drain. No file started from 04:31:25 to
04:48:45, 17.3 minutes, and from 04:34:14 the long file was the only one running. The other 28 files
ran after that, and the shard ended at 04:53:02. The wait comes from three things together: path
order, a late long file, and a serial file behind it. The serial placement is this item's own E111
change.

A replay of the sweep's start rule over the recorded durations gives the recorded test steps of dry
runs 2, 3 and 4 to within 0.1 minute. The longest shard, in minutes of test step:

| Durations from | Earlier partition, path order | W7, path order | Earlier, longest first | W7, longest first |
| --- | --- | --- | --- | --- |
| Dry run 1 | 30.6 | 31.2 | 24.5 | 21.8 |
| Dry run 2 | 28.9 | 29.0 | 26.8 | 20.7 |
| Dry run 4 | 43.4 | 41.8 | 26.6 | 27.6 |

So in path order W7 is neither faster nor slower on the same durations; dry run 4 was slower because
the long file was. The gain is in the start order. The replay holds each file's duration fixed,
whatever runs beside it, so the longest-first columns are estimates until a run measures them.

## The beta42 candidate's partition (16 December)

The reviewer accepted the recommendation to leave W7 out of the beta42 candidate. e0171b6d5 reverts
6e331ed73. Its shard listing is identical to the one at 60447671e, the commit of green dry run 2, in
all four shards. Path order, the per-file trace and the serial `position-key-identity` stay. The
merge of the 207 fixes adds suites, which moves files between shards, so the dry run that counts is
the one on the merge. W7 and the longest-first registry order come back after beta42, each with its
own evidence.

## Dry run 5: run 49761161505 (the beta42 candidate, 300cf59fb)

Result: **success**, all six jobs. The commit is the merge of 207's final head 83261876d (47a7d0984)
plus three raised limits: `validation-contract-lane` 600 to 900 s, `git-path-reads-sweep` and
`host-binding-match` 420 to 600 s, the maintainer's choice of 16 December. The partition prices a
file at half its limit, so a small price table keeps those three at their earlier price. The four
shard lists equal the ones checked on the trial merge before the push.

| Shard | Test step | Files | Slowest files (seconds / limit) |
| --- | --- | --- | --- |
| 1 of 4 | 12.7 min | 142 | `git-path-reads-sweep` 209 / 600, `codex-capture-line-agrees-with-record` 207 / 420 |
| 2 of 4 | 28.8 min | 152 | `validator-hardening-iteration2` 843 / 1,800, `message-identity` 310 / 600 |
| 3 of 4 | 28.6 min | 156 | `validation-contract-lane` 673 / 900, `overclaim-dirty-check-separator` 551 / 900 |
| 4 of 4 | 18.0 min | 157 | `deployed-engine-launch` 334 / 900, `Sc012to015Acceptance` 197 / 900 |

The whole run took 32.5 minutes. All 607 files passed, each in one shard. The two files of the beta42
exception stayed excluded. All 1,214 trace lines show `RUNNER_TEMP`, the temp folder and the checkout
present.

`validation-contract-lane` took 673 s and would have timed out at its old limit of 600 s.
`stale-state-detection` reached 340 of 420 s, 81 %.

## The beta42 publish run: 49802600045 (tag v0.40.0-beta42, 300cf59fb)

Published on 16 December; the gallery and the GitHub pre-release both carry 0.40.0-beta42.

| Job | Attempt | Result | Test step |
| --- | --- | --- | --- |
| Shard 1 of 4 | 1 | 142 of 142 passed | 15.8 min |
| Shard 2 of 4 | 1 | 152 of 152 passed | 44.9 min |
| Shard 3 of 4 | 1 | 156 of 156 passed | 17.9 min |
| Shard 4 of 4 | 1 | 156 of 157 passed | 19.2 min |
| Shard 4 of 4 | 2 | 157 of 157 passed | 30.4 min |

The one failure was `tests/unit/closeout-dashboard-redraw.tests.ps1`: the process ended after 8.2 s
with "Cannot write to a closed TextWriter". The reviewer classified it as a test fault, E121, owned by
the 207 crew. Shard 4 alone was rerun on the maintainer's word. The trace shows no missing folder in
either attempt.

## Why shard times vary on one commit (16 December)

Dry run 5 and the publish run ran the same commit, the same shard lists and the same file order, so
their per-file timings can be compared directly. The ratios cover files of 5 s or more.

| Shard | Test step | Median file ratio | Middle half of files | Files slower |
| --- | --- | --- | --- | --- |
| 1, dry run 5 to publish | 12.7 to 15.8 min | 1.23 | 1.16 to 1.34 | 77 of 80 |
| 2, dry run 5 to publish | 28.8 to 44.9 min | 1.43 | 1.33 to 1.51 | 97 of 99 |
| 3, dry run 5 to publish | 28.6 to 17.9 min | 0.64 | 0.58 to 0.70 | 5 of 113 |
| 4, publish attempt 1 to 2 | 19.2 to 30.4 min | 1.63 | 1.41 to 1.78 | 88 of 90 |

The change is close to even: nearly every file moves the same way, short and long files alike, from
the start of the shard to its end. That is what a slower or faster runner looks like, not a few slow
files. The logs do not name the hardware, so why some runners are slower is not known.

A fit over the 23 shard timings that exist (dry runs 1 to 5 and the publish run) gives each file a
cost and each shard run one speed factor:

- The factors run from 0.74 to 1.39, where 1 is the median. The slowest runner took 1.9 times as long
  as the fastest. Nine of the 23 were at 1.2 or slower. If runners are drawn at random, 86 % of
  four-shard runs get at least one of those.
- One file's time varies by about 32 % between runs, and by about 18 % once the factor is removed.
- It explains most of two open questions above. `validator-hardening-iteration2` took 816 to 1,457 s,
  but 993 to 1,171 s at median speed. `stale-state-detection` took 195 to 340 s, but 191 to 245 s.

### What it means for W7

W7's table took each file's seconds from one run, dry run 2, whose shards ran at factors from 0.79 to
1.35. A file measured on the slow runner was therefore priced up to 1.7 times too high against one
measured on the fast runner. A measured partition has to remove the runner's speed first.

The replay below scores each option on runs it was not built from: prices from dry runs 1 to 4, file
costs from dry run 5 and the publish run, runner speeds drawn at random from the 23 seen. It shows the
longest shard's test step in minutes.

| Partition and start order | All runners at median speed | Random runners, median | Random runners, 90th percentile |
| --- | --- | --- | --- |
| Current, path order (today) | 35.3 | 35.3 | 47.8 |
| Current, longest first | 23.0 | 26.3 | 31.1 |
| W7 as held, path order | 30.3 | 34.7 | 41.0 |
| W7 as held, longest first | 20.8 | 26.4 | 28.1 |
| W7 speed-corrected, path order | 27.0 | 31.8 | 36.5 |
| W7 speed-corrected, longest first | 19.6 | 26.2 | 27.0 |

Longest first gives most of the gain. On top of it, W7 does not change the typical run, because one
slow runner sets the time; it shortens the slow runs by about 3 to 4 minutes. These are estimates: the
replay keeps each file's time the same whatever runs beside it, and longest first puts the heavy files
side by side. A dry run has to confirm them, with the files near their limits watched.

## Dry run 6: the first with longest first, red

Run 49865979968 on 7d8ae646b, 16 December, `release_mode=dry-run`, one attempt, nothing rerun. The run
is red for two separate reasons, so it is not a green dry run. Its usable part is the census measurement.

1. `prepublish-validation` failed while building its Docker image: an Ubuntu package index had an
   unexpected size ("Mirror sync in progress?"). None of our checks had started. See `ci-evidence.md`.
2. Census shard 2 failed: `validator-hardening-iteration2` was stopped at its 1,800 s limit. Its output
   showed the first five of its nine validator cases passed and no failed assertion.

All 608 files ran, each in one shard, as listed; 607 passed. Every trace line showed the runner's temp
folders and checkout in place.

| Shard | Result | Whole job | First start to last end | Runner speed | Replay estimate at that speed |
| --- | --- | --- | --- | --- | --- |
| 1 | passed | 22.3 min | 19.1 min | 1.35 | 20.7 min |
| 2 | failed | 37.1 min | 33.8 min | 1.48 | 33.2 min |
| 3 | passed | 23.9 min | 19.7 min | 1.08 | 20.0 min |
| 4 | passed | 26.5 min | 21.9 min | 1.11 | 22.9 min |

Runner speed is the median, over the shard's files of 5 to 100 s, of the time taken against
`census-durations.json`; higher is slower. It is measured in this run, so the last column checks the
replay's scheduling, not its forecast of which runners we get. Without the limit it would have been
longer. (Corrected 17 December: this paragraph called 1.48 slower than any earlier runner. It is not; see
dry run 7.)

**The forecast was too low.** Before the run, the longest shard was forecast at 27.5 min typical and
30.3 min at the 90th percentile. It measured 33.8 min.

### Files above 80 % of their limit

| File | Seconds | Limit | Share |
| --- | --- | --- | --- |
| `validator-hardening-iteration2` | stopped at 1,800 | 1,800 | 100 % |
| `conformance-detection` | 774 | 900 | 86 % |

Next are `git-path-reads-sweep` (450 of 600 s, 75 %) and `message-identity` (643 of 900 s, 71 %).
`message-identity` would have been stopped at its earlier limit of 600 s.

### Why shard 2 timed out: partly known

- **The runner was slow.** At 1.48, the replay's cost for this file (1,074 s) gives about 1,590 s, 88 %
  of the limit. So the limit is thin on a slow runner in any start order.
- **The four heaviest files of the shard started together**, which is new with longest first. Beyond the
  runner's speed they took 1.1 to 1.5 times the replay's cost, or 1.2 to 1.7 times the cost in
  `census-durations.json`. Heavy files in the other shards ranged from 0.7 to 1.2 by that second
  measure, so the effect is not shown to be general. One run cannot separate it from a runner that was
  slower in its first minutes.
- **Not explained.** The other heavy files had ended by 774 s, and the files after that ran at about
  1.5. The file still finished only five cases in 1,800 s. Whether the sixth was slow or stuck is not
  known, because the output carries no times.

The replay keeps a file's time the same whatever runs beside it. This run is a reason not to trust that
for heavy files.

### Files that end processes, side by side

| Pair | Shard | Measured | Replay |
| --- | --- | --- | --- |
| `inline-reviewer-containment` and `bounded-verification` | 3 | overlapped 18.6 s | about 16 s |
| `isolated-task-tree-kill` and `review-windows-runtime` | 2 | gap 0.3 s | gap about 0 s |
| `process-identity-kill` and `hook-binding-per-project` | 3 | gap 0.1 s | overlap about 1 s |

All six passed. E120 is not indicated for the timeout: no case failed an assertion, and none of these
files ran beside the one that was stopped. 207's E120 fix is not in this commit.

### Slow or stuck: the sixth case

The sixth case is "Closed iteration missing retro.md". The census has run this file seven times: 816,
843, 882, 1,431, 1,452 and 1,457 s, all passed, and this stop at 1,800 s.

It was repeated on the laptop four times on 16 December:

| Conditions | Case 6 |
| --- | --- |
| Alone | 131 s |
| Beside three heavy files, all cores | 134 s |
| Beside three heavy files, four logical cores | 128 s |
| Beside three heavy files, two logical cores | 176 s |

The three files beside it were `conformance-detection`, `message-identity` and
`overclaim-dirty-check-separator`.

- **It looks slow, not stuck.** It ended every time. In the run on all cores the validator used 120 s of
  processor time in about 125 s, on one core, and no lasting child process was seen. With two cores it
  slowed down in step.
- **In dry run 6 it was not waiting on git.** The process counts in the trace never fell below five
  while the file ran, which fits the sweep, two other files, this file and its validator child.
- **Waits without a limit exist in the test:** its calls to git, and to the validator. Only the sweep's
  limit ends them.
- **Not settled.** A stall that needs a hosted runner is not ruled out. The validator's own code was not
  read: in this project the governance scripts are invoked, not read. The file now prints the time of
  each case and of each validator call, so the next census run will show it.

### What follows

Longest first is not used for a release before a full green dry run. The next trial starts at most two
files of 200 s or more at once (change 4 in `risk-rollback-plan.md`).

## Dry run 7: the split, the heavy-file cap and 207's merge, red

Run 49910714192 on 304c5d36c, 16 December, `release_mode=dry-run`, one attempt, nothing rerun. It is red
and not a green dry run. `prepublish-validation` succeeded, its Docker image included.

**The failure:** shard 2 stopped `tests/integration/start-command.ps1` at the default limit of 420 s, in
its Test 4. Every case before that had passed.

608 files ran, each in one shard; 607 passed. The two files listed and not run are the workflow's known
exclusions (E67, E105). Every trace line showed the runner's temp folders and checkout in place.

| Shard | Result | Whole job | First start to last end | Runner speed |
| --- | --- | --- | --- | --- |
| 1 | passed | 15.3 min | 12.6 min | 0.84 |
| 2 | failed | 33.3 min | 30.1 min | 1.50 |
| 3 | passed | 35.0 min | 31.9 min | 1.51 |
| 4 | passed | 25.3 min | 22.0 min | 1.09 |

**The forecast was too low again.** It gave 26.8 min typical and 27.6 at the 90th percentile for the
longest shard, and 29.6 at speed 1.48. It measured 31.9 min at 1.51.

**These runners were not unusual.** Until 17 December these records said that the slow runners of dry runs 6
and 7 were slower than any seen before. That compared two scales: 0.74 to 1.39 came from a model over all
runs, 1.48 to 1.51 from `census-durations.json`. On the second scale, all 31 shard timings so far run from
0.80 to 1.52, and the slowest is from the beta42 publish run. They fall into two groups: 18 between 0.80 and
1.14, and 13 between 1.33 and 1.52. With four shards, at least one slow runner is the normal case, about nine
runs in ten. So every limit has to hold at a speed of about 1.5.

**New forecast, from all 31 timings.** For the longest shard, first start to last end:

| | Lowest | 10th percentile | Middle | 90th percentile | Highest |
| --- | --- | --- | --- | --- | --- |
| Costs from the model over all runs | 16.8 | 21.7 | 28.5 | 30.0 | 30.6 |
| Costs from `census-durations.json` | 16.6 | 21.4 | 28.0 | 30.7 | 31.5 |

Checked back on dry run 7 with its own speeds, the shards took 1.01 to 1.11 times what these models give.
With that added, the range to expect is about 22 to 34 min, and most often 28 to 31. A whole job adds about
3 min. The back check uses a run that is also in the data.

### What the changes did

- **The split works.** Both halves ran start to end with the real validator for the first time and passed:
  approval-reuse in 1,303 s (77 % of 1,700 s, speed 1.51) and over-claim in 890 s (52 %, speed 1.09).
- **The cap did not remove the slow start.** Files started in the first five minutes, against their usual
  cost, compared with files started later in the same shard:

| Run and shard | First five minutes | Later |
| --- | --- | --- |
| Dry run 5, path order, shards 1 to 4 | 0.79, 0.97, 1.49, 0.88 | 0.78, 0.94, 1.46, 0.88 |
| Dry run 6, shards 1 to 4 | 1.26, 2.10, 1.09, 1.29 | 1.35, 1.48, 1.10, 1.14 |
| Dry run 7, shards 1 to 4 | 0.85, 1.87, 2.13, 1.28 | 0.91, 1.57, 1.47, 1.09 |

On the three slowest shards the opening files took 1.2 to 1.45 times as much as later ones. Path order
showed no such gap, in one run. The groups are 3 to 14 files, so this is a pattern, not a proof.

**Longest first still looks shorter.** Replaying this run's measured times in path order gives 14.7, 31.4,
36.8 and 23.5 min. The replay keeps the opening files' slower times, so it overstates the gain.

### Why start-command timed out: it looks slow, not stuck

- On the laptop it took 219 s and passed. Test 4 ran there from 174 to 181 s, about 80 % of the way. At
  that share the runner needed about 510 to 530 s for the whole file.
- It is a file whose time varies. In dry runs 1 and 2, in path order on fast runners, it took 1.9 times its
  usual cost beyond the runner's speed. In dry run 7 that measure is at least 1.56. A 1.9 on a runner like
  this one gives about 510 s, so **420 s was too low in either order.** Starting in the opening group may
  have added to it.
- A stall on the runner is not ruled out: the output carries no times.

### Files at 75 % of their limit or more, slowest of the seven dry runs

| File | Slowest | Limit | Share | Limit that makes it about 60 % |
| --- | --- | --- | --- | --- |
| `start-command` | stopped at 420 s; about 530 s by estimate | 420 s | 100 % | 900 s |
| `conformance-detection` | 774 s | 900 s | 86 % | 1,300 s |
| `codex-capture-line-agrees-with-record` | 357 s | 420 s | 85 % | 600 s |
| `review-loop-stops` | 352 s | 420 s | 84 % | 600 s |
| `message-identity` | 720 s | 900 s | 80 % | 1,200 s |
| `validator-hardening-iteration2-approval-reuse` | 1,303 s | 1,700 s | 77 % | kept at 1,700 s |
| `review-budget-loop` | 316 s | 420 s | 75 % | 600 s |
| `overclaim-dirty-check-separator` | 676 s | 900 s | 75 % | 1,200 s |
| `git-path-reads-sweep` | 450 s | 600 s | 75 % | 800 s |

The last column was proposed to the maintainer, who answered "1. YES" on 17 December. It covers the release
census only; the registry in Specrew CI keeps its own limits.

### Files that end processes, side by side, in dry run 7

`inline-reviewer-containment` and `bounded-verification` overlapped 14 s, `process-identity-kill` and
`hook-binding-per-project` 16 s, and `isolated-task-tree-kill` and `cross-host-real-hook-replay` 12 s. All
passed, with 207's E120 fix in. `review-posix-runtime`, the suspected flaky test, passed too.

## Dry run 8: green, with longest first

Run 49929119834 on c7daf42a0, 16 December 23:12 to 23:49 UTC, `release_mode=dry-run`, one attempt, nothing
rerun. Every job succeeded. `publish-module` ran `Publish-Module -WhatIf` only; no tag, release or package
was made.

All 608 files ran, each in one shard, and passed. The two files listed and not run are the workflow's known
exclusions (E67, E105). Every trace line showed the runner's temp folders and checkout in place.

| Shard | Whole job | First start to last end | Runner speed | Same times in path order, by replay |
| --- | --- | --- | --- | --- |
| 1 | 21.0 min | 17.4 min | 1.17 | 20.3 min |
| 2 | 35.7 min | 32.3 min | 1.56 | 33.6 min |
| 3 | 26.4 min | 22.9 min | 1.11 | 25.7 min |
| 4 | 32.9 min | 29.6 min | 1.46 | 32.3 min |

The whole run took 36.3 min. The longest shard took 32.3 min, inside the forecast of 22 to 34. Shard 2's
runner is the slowest so far.

- **Longest first stays the default.** The reviewer had ruled that this run decides it: green keeps it.
- **The higher limits were needed.** `start-command` took 578 s; its old limit of 420 s would have stopped it.
  The other seven would have passed under their old limits in this run.
- **The opening files are still slower than later ones** on the slow shards: 2.25 against 1.66 on shard 2 and
  1.86 against 1.44 on shard 4. `start-command` again took 1.95 times its usual cost beyond the runner's speed.
- **Closest to a limit:** `deployed-engine-launch` 718 of 900 s (80 %), `presented-check` 307 of 420 s (73 %)
  and `validator-hardening-iteration2-over-claim` 1,232 of 1,700 s (72 %).
- **Files that end processes, side by side, all passed:** `inline-reviewer-containment` and
  `bounded-verification` 19 s, `process-identity-kill` and `hook-binding-per-project` 17 s.

## Dry run 9: the case times and three limits, red on one file

Run 49948722861 on f1623387a, 17 December 01:13 to 01:49 UTC, `release_mode=dry-run`, one attempt, nothing
rerun. Red: `tests/unit/review-loop-stops.Tests.ps1` failed on shard 3 after 4.6 s. The other 607 files passed,
no file timed out, and `prepublish-validation` succeeded. `publish-module` was skipped.

| Shard | Result | Whole job | First start to last end | Runner speed |
| --- | --- | --- | --- | --- |
| 1 | passed | 17.1 min | 14.0 min | 0.94 |
| 2 | passed | 35.2 min | 31.9 min | 1.52 |
| 3 | failed | 30.0 min | 26.9 min | 1.32 |
| 4 | passed | 18.3 min | 15.5 min | 0.77 |

### The failure: two Pester files started together on a fresh machine

- **What was seen.** All cases of the file failed without a reason, no case was noted as started, and stderr
  held "Test-Path: Value cannot be null". So the run broke before the first case.
- **Where that comes from.** Pester keeps one registry key, `HKCU:\Software\Pester`, and creates it the first
  time it runs on a machine: it looks for the key, then creates it. Creating a key that exists is an error. Of
  two files that start together on a fresh runner, both can find no key, and the later one then fails.
- **What fits.** This file and `review-budget-loop` were the first two Pester files on that runner and started
  17 ms apart. `review-budget-loop` passed.
- **Simulated.** With that one step made to fail once in Pester 5.8.0, the outcome is the same: every case
  failed without a reason, and the same line on stderr. The file's setup alone ran 48 times on the laptop with
  the new sweep and 48 times with the old, all green; the laptop has the key already.
- **Not proven.** The runner's log does not hold the reason, because the sweep prints the errors of cases and
  not those of the run around them. So this is the likely cause, not a seen one.

**Longest first makes it likelier.** It put two Pester files in the opening group seven times in dry runs 6
to 9, 10 to 50 ms apart, and one of the seven failed. In dry run 5, in path order, the closest two were 1.4 s
apart. Path order makes the collision rarer and does not rule it out. The new case notes are not on the path
that failed, and c7daf42a0 has the same weakness although its dry run was green.

## Dry run 10: the key race closed, green

Run 49962766186 on 0808f7c69, 17 December 02:51 to 03:26 UTC, `release_mode=dry-run`, one attempt. All 608
files passed, no file timed out, and every job succeeded. `publish-module` ended in `Publish-Module -WhatIf`
and published nothing. The whole run took 34.7 min.

| Shard | Result | Whole job | First start to last end | Path order, by replay | Runner speed |
| --- | --- | --- | --- | --- | --- |
| 1 | passed | 22.3 min | 19.3 min | 22.4 min | 1.29 |
| 2 | passed | 21.6 min | 18.8 min | 19.1 min | 0.91 |
| 3 | passed | 34.2 min | 31.0 min | 36.6 min | 1.48 |
| 4 | passed | 26.6 min | 22.7 min | 24.5 min | 1.14 |

- **The pair of dry run 9 met again.** On shard 3 `review-budget-loop` and `review-loop-stops` were the first
  two Pester files and started 21 ms apart. Both passed, in 293 and 324 s.
- **This does not prove that the race is gone.** The same pair also passed before the fix, in dry runs 6, 7
  and 8. The checks in `full-sweep-direct-exit` carry that claim.
- **Limits.** The only file above 60 % of its limit was `validator-hardening-iteration2-approval-reuse`:
  1,320 of 1,700 s, 78 %, on a runner at 1.48.

## Dry run 11: the download retries, green

Run 50021653069 on 0c3300db1, 17 December 09:33 to 10:09 UTC, `release_mode=dry-run`, one attempt. All 609
files passed, no file timed out, and every job succeeded. `publish-module` ended in `Publish-Module -WhatIf`
and published nothing. The whole run took 36.2 min.

| Shard | Result | Whole job | First start to last end | Runner speed |
| --- | --- | --- | --- | --- |
| 1 | passed | 15.5 min | 12.3 min | 0.84 |
| 2 | passed | 35.7 min | 32.5 min | 1.50 |
| 3 | passed | 32.8 min | 30.0 min | 1.45 |
| 4 | passed | 34.1 min | 30.7 min | 1.52 |

- **The harness image** was built through the retry script. No server failed, so no retry was needed. The run
  shows that the script does no harm, not that it helps.
- **The new placement** holds. Three of the four runners were slow ones, and the longest shard took 32.5 min.
- **Limits.** Four files were above 60 %: `approval-reuse` 1,314 of 1,700 s (77 %), `presented-check` 316 of
  420 (75 %), `over-claim` 1,261 of 1,700 (74 %) and `start-command` 565 of 900 (63 %, on a runner at 1.50).

## Dry run 12: the census in its own file, green

Run 50034747633 on 0e49d7e7c, 17 December 10:45 to 11:13 UTC, `release_mode=dry-run`, one attempt. All 610
files passed, no file timed out, and every job succeeded. `publish-module` ended in `Publish-Module -WhatIf`
and published nothing. The whole run took 27.9 min, on faster runners than dry run 11.

| Shard | Result | Whole job | First start to last end | Runner speed |
| --- | --- | --- | --- | --- |
| 1 | passed | 17.2 min | 14.2 min | 0.87 |
| 2 | passed | 27.3 min | 24.0 min | 1.19 |
| 3 | passed | 23.8 min | 21.1 min | 1.08 |
| 4 | passed | 22.4 min | 19.5 min | 1.01 |

What the reviewer asked to confirm after the move to `release-census.yml`:

- **The shards ran through that file, on the pushed commit.** GitHub lists `release-census.yml` at 0e49d7e7c as
  the workflow the run called, and the checkout of every shard shows that commit.
- **The artifacts keep their names:** `full-test-census-timings-shard-1` to `-4`.
- **Publishing waited for all four.** The last shard ended at 11:13:04 and `publish-module` started at 11:13:06.
- **`update-census-durations.ps1` still finds the jobs**, whose names now start with the caller's. It read dry runs
  11 and 12 into a scratch file: 610 files, four shards each. `census-durations.json` was not changed.
- **The census token reads only:** "Contents: read" in the log of every shard.
- **Nothing was lost.** Each shard ran the files it lists, except the two beta42 exceptions.

No file was above 60 % of its limit.

## Dry run 13: the beta43 candidate, red on one file

Run 50539755382 on 43b0ecf89 (207 at e252e2134 merged), 19 December 21:06 to 21:43 UTC, `release_mode=dry-run`.
620 files ran and 619 passed. `publish-module` was skipped and nothing was published. No rerun.

| Shard | Result | First start to last end | Runner speed |
| --- | --- | --- | --- |
| 1 | failed: 1 file | 23.4 min | 1.48 |
| 2 | passed | 25.7 min | 1.35 |
| 3 | passed | 33.7 min | 1.46 |
| 4 | passed | 33.2 min | 1.50 |

The speeds are the median ratio of each file's time to `census-durations.json`. All four runners were slow.

- **The red.** `workshop-question-marker.tests.ps1`, new in 207, was stopped at the default 420 s, after 47 of its
  60 checks, all passed. It was not hanging. Alone on a laptop it passes in 244 s. At an even pace it needs about
  536 s on that runner and about 565 s at 1.56, by estimate. No push workflow runs it; 207's lane runs it alone.
- **The other nine new files** passed, the longest in 210.5 s (`specify-workshop-evidence`, 52 % of 420 at 1.56).
- **Each shard ran exactly its listed files**, except the two start files left out for beta43.
- **Nothing else came within 80 %** of its limit. The highest were `approval-reuse` at 77 % and `over-claim` at 73 %.

## Dry run 14: the limit for workshop-question-marker, green

Run 50549481039 on 9851cd702 (207 at e252e2134 and the limit), 19 December 22:43 to 23:16 UTC,
`release_mode=dry-run`, one attempt. All 620 files passed, and every job succeeded. `publish-module` ended in
`Publish-Module -WhatIf` and published nothing. The whole run took 32.6 min.

| Shard | Result | First start to last end | Runner speed |
| --- | --- | --- | --- |
| 1 | passed | 16.9 min | 1.22 |
| 2 | passed | 28.7 min | 1.46 |
| 3 | passed | 27.6 min | 1.21 |
| 4 | passed | 25.3 min | 1.08 |

- **The slow file** passed in 387.0 s in shard 4, on a runner at 1.08: 43 % of its 900 s. At 1.56 that is about
  559 s, 62 %, close to the estimate of 565 s.
- **The new split** held: each shard ran exactly its listed files, except the two start files left out for beta43.
- **Nothing came within 80 %** of its limit. The highest were `presented-check` at 68 % (287 of 420) and
  `codex-capture-line-agrees-with-record` at 61 %.

## Dry run 15: 207's final head, green

Run 50571848253 on b9b8b89f5 (207 at 7e935f5fe merged on top of the dry run 14 tree), 20 December 02:43 to
03:23 UTC, `release_mode=dry-run`, one attempt. All 620 files passed, and every job succeeded. `publish-module`
ended in `Publish-Module -WhatIf` and published nothing. The whole run took 39.4 min, the longest green run of the
split so far, because shard 3 met a slow runner.

| Shard | Result | First start to last end | Runner speed |
| --- | --- | --- | --- |
| 1 | passed | 21.2 min | 1.61 |
| 2 | passed | 29.6 min | 1.56 |
| 3 | passed | 35.6 min | 1.51 |
| 4 | passed | 26.1 min | 1.11 |

- **The merge** changed no workflow, census, sweep or limit file and added no test file. Each shard ran exactly
  its listed files, except the two start files left out for beta43.
- **Shard 1's runner, at 1.61,** is the slowest seen so far (the earlier slowest was 1.56).
- **The slow file** `workshop-question-marker` passed in 385.2 s in shard 4, on a runner at 1.11: 43 % of its 900 s.
- **Nothing came within 80 %** of its limit. The highest was `validator-hardening-iteration2-approval-reuse` at
  77 % (1305 of 1700 s, shard 3, runner at 1.51). Its earlier highest was 1320 s. At 1.61 it would be about
  1390 s, 82 %. It is the file to watch, and it is named here for the closeout. This record changes no limit.
- **Next highest:** `presented-check` at 71 % (298 of 420), `start-command` at 62 %, and
  `codex-capture-line-agrees-with-record` at 61 %.

## The beta43 release run, green

The maintainer pushed the tag `v0.40.0-beta43` on b9b8b89f5 at about 09:48 UTC on 20 December (11:48 local).
Its run, 50609452404, went from 09:47 to 10:26 UTC on one attempt, and every job succeeded. The four census
shards took 21.6, 27.4, 38.5 and 31.6 minutes from job start to job end. `publish-module` resolved the mode
`publish-prerelease`, stamped the build b9b8b89f, ran a live `Publish-Module` for 0.40.0-beta43, and created the
GitHub release. The PowerShell Gallery lists 0.40.0-beta43 as Specrew's newest version.

## The beta44 dry run, green

Run 51818976967 tested a13df67ab, the merge of 207's final head a8b363c25 into this branch, from 17:04 to 17:46 UTC on
25 December (19:04 to 19:46 local). Every job succeeded on the first attempt, and `publish-module` ran `Publish-Module -WhatIf`,
which uploads nothing and does not test the Gallery key. Specrew CI 51818993040, Test 51818993046 and Cross-Platform
Validation 51818993160 are green on the same commit.

| Shard | Files run | Files listed | Job time |
| --- | --- | --- | --- |
| 1 | 146 | 147 | 20.8 min |
| 2 | 158 | 159 | 26.3 min |
| 3 | 160 | 160 | 32.9 min |
| 4 | 157 | 157 | 41.1 min |

- **Coverage:** 621 files ran and passed. The two listed files that did not run are the start files of the beta44
  exception; no other listed file is missing.
- **`review-stop-answers`** took 263.5 of 600 s with 119 cases (change 15 in the risk and rollback plan).
- **`message-identity`** took 723.5 of 1200 s, its longest yet (476.1 and 561.0 s in the two beta43 runs). It would
  have been stopped at the 600 s that main's copy of the sweep still gives it.
- **`deployed-engine-launch`** took 574.9 of 1400 s, **`validator-hardening-iteration2-approval-reuse`** 1080.1 of 1700 s.
- **Nothing came within 80 %** of its limit. The highest were `validator-hardening-iteration2-over-claim` at 74 %
  (1254.4 of 1700 s) and `presented-check` at 70 % (295.2 of 420 s).

## The beta44 release run, green

The tag `v0.40.0-beta44` was pushed on a13df67ab at 20:23 local on 25 December by the reviewer session, at the
maintainer's request: "i am not at home, using the phone to write this. can you tag it for me?" (about 20:22 local,
relayed by the reviewer session). Run 51828696385 went from 18:23 to 18:58 UTC on one attempt, and every job succeeded.
The four census shards took 25.4, 33.2, 26.0 and 23.2 minutes. The PowerShell Gallery lists 0.40.0-beta44 as Specrew's
newest version, published at 18:57:42 UTC, and the GitHub release followed at 18:58:07 UTC with the module zip.

- **Coverage:** the same 621 of 623 listed files ran and passed; the other two are the beta44 exception.
- **To watch:** `review-loop-stops` took 495.3 of 600 s, 83 % of its limit and the only file above 80 % (375.5 s in the
  dry run on the same commit). `review-stop-answers` took 368.4 of 600 s (263.5 s in the dry run).
- **No limit is changed by this record.**
