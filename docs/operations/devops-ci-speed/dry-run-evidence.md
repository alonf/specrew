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
