# The honesty registry in shards (devops/ci-speed, 22 Dec 2026)

## Why

After the Deterministic gate split, its honesty registry part was the longest job in Specrew CI: 13.0 min on this
branch (Specrew CI 51021707281, the registry 741.6 s of it) and 16.1 min on 207, where the whole run took 16 min. The
reviewer session's brief of 22 Dec asked for the part in 2 or 3 shards, balanced by measured time, with Specrew CI under
11 min as the target. The brief puts this under the user's approval of the split, "Split it, bring to 207 now", whose
description named sharding the honesty suite as the way to get nearer 10 minutes.

## What changed

- **The runner** (`tests/f198-regression-suite.ps1`) takes `-ShardIndex` and `-ShardCount`, both 1-based; the default,
  1 of 1, is the whole registry as before. Every suite is assigned to exactly one shard. Suites are taken longest first
  by their measured seconds (`tests/support/f198-registry-durations.json`, unchanged), and each goes to the shard whose
  estimated wall time it raises least. A shard's estimate is its longest parallel suite or its parallel seconds shared
  over a pool of four, whichever is larger, plus its serial seconds. The partition depends on the commit alone, not on
  `-MaxParallel` or any other switch, so every shard job computes the same one. Within a shard, the dispatch is as
  before: longest first in the pool, serial-tagged suites alone after it. `-ListDispatchOrder` prints a `SHARD` line,
  and the timing record names its shard.
- **The workflow** (`specrew-ci.yml`) runs the part as a matrix, `shard: [1, 2, 3]`, with `fail-fast: false`. Each job
  passes its own `matrix.shard` and the matrix size, `strategy.job-total`, as the count. A shard taken out of the list
  therefore changes the partition instead of dropping suites. Each shard uploads its timing record as
  `f198-registry-timing-shard-<n>`. The job keeps its key, its bounds (60 min, step 30 min) and its setup steps.
  `Deterministic gate` still needs it, and a matrix job succeeds only when every shard does.
- **The durations builder** (`tests/support/update-registry-durations.ps1 -RunId`) downloads every
  `f198-registry-timing*` artifact of a run. It counts a sharded run only when it has every shard's record, each once,
  with no suite in two of them, and merges them into one record of the registry. An older unsharded run reads as before.
- **A new suite**, `tests/unit/f198-registry-shards.tests.ps1`, in the registry. It lists the registry and the shards
  without running a suite and checks:
  - for every shard count from 1 to 4, the shards together are the registry, each suite in one shard, none empty;
  - the serial-tagged suites stay serial;
  - shard 1 of 1 is the unsharded run, in the same order;
  - the partition does not change with `-MaxParallel`;
  - shard 4 of 3 is refused.

  In the workflow it checks:
  - one job runs the registry, as a matrix over shard 1..N, each once and nothing else;
  - `fail-fast: false`;
  - the step passes `matrix.shard` and `strategy.job-total`;
  - each shard uploads its own record;
  - `Deterministic gate` needs the job.

## The shards

Measured seconds from the committed durations file:

| Shard | Suites | Estimate (committed prices) | Simulated on the CI timing of 51021707281 |
| --- | --- | --- | --- |
| 1 | 1 (conformance-detection) | 556.7 s | 453 s |
| 2 | 72 | 533.0 s | 348 s |
| 3 | 67 | 533.2 s | 284 s |

conformance-detection alone took 452.7 s on CI and sets the floor. A third shard gives it a shard of its own. With two
shards the simulation gives 512 s and 400 s. Its shard does not depend on dispatch order, so 207, whose runner starts
suites in registry order, gets the same floor. The expected part is about 8.2 min (453 s and about 40 s of setup). The
census script suites part, 7.2 min, is then nearly as long. That puts Specrew CI near 8.5 to 9 min, against the 11-min
target. The first CI run is the measurement.

## How the same tests are proved to run

- The old registry (139 suites, read from `HEAD`) against the three shards' dispatched suites: 140 dispatched, 140
  distinct. Every old suite is in exactly one shard. The one added is `tests/unit/f198-registry-shards.tests.ps1`.
- The new suite is green on the change. A scratch copy, one fault at a time, turned it red for each of seven planted
  faults, with the clean copy green:
  - the runner drops the longest suite;
  - the runner puts a suite in two shards;
  - the runner moves the serial suites into the pool;
  - the matrix repeats shard 1 and skips 2;
  - the count is hard-coded as 3;
  - `Deterministic gate` no longer needs the job;
  - `fail-fast: true`.
- The workflow parses with js-yaml, and these suites are green:
  - `f198-registry-dispatch-order`;
  - `every-suite-is-named-by-a-lane`;
  - `ci-registry-lane-tooling`, 4 of 4;
  - `release-script-refuses-unasked-publish`, 12 of 12;
  - `github-actions-node-runtime-pins`.
- The builder read the unsharded run 51021707281 into a scratch file: 139 suites from 1 run. Its sharded path is
  checked against the first sharded run's artifacts.

## Result (Specrew CI 51056826063 on a4e93d228)

Green, with Test 51056826123 and Cross-Platform Validation 51056826657. The run took 8.2 min, 12:25:03 to 12:33:13
UTC, against 13.3 before the shards and 39.3 before the split.

| Job | Time | Registry |
| --- | --- | --- |
| Honesty registry shard 1 of 3 | 4.9 min | 1 suite in 252.9 s |
| Honesty registry shard 2 of 3 | 5.6 min | 72 suites in 296.9 s |
| Honesty registry shard 3 of 3 | 7.0 min | 67 suites in 384.0 s |
| Census script suites | 7.9 min | |
| Workshop, structural and integration steps | 7.3 min | |
| Bootstrap suite | 5.6 min | |

The shards ran 1 + 72 + 67 = 140 of the 140 registry suites, and the shard suite passed in shard 2. The durations
builder merged the run's three timing records into one record of 140 suites, none in two shards. conformance-detection
took 252 s alone against 453 s beside three other suites, so the shard estimate overstates shard 1. The longest part is
now the census script suites.

## Cost

Two more jobs each pay the setup (checkout, Node, markdownlint, uv, the specify CLI, the squad pair): about 1 to 2 runner
minutes more a push. The registry's suites run once each, as before.

## Rollback

Revert the commit. The part is one job again, the runner has no shard switch, and the builder reads one artifact.
