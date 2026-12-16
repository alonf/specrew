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
