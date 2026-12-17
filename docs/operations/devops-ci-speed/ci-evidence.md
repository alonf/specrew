# devops/ci-speed: CI evidence

## First push: a0bc167e7 (the sharded census, its partition suite and the risk plan)

| Workflow | Run | Trigger | Result |
| --- | --- | --- | --- |
| Specrew CI | 49419667865 | push | success: Lint, Self-leak firewall, Publish suite, Windows .cmd-shim suites, Deterministic gate, Contract lane |
| Test | 49419667878 | push | success |
| Cross-Platform Validation | 49419805780 | workflow_dispatch | success |

**Cross-Platform was dispatched, not pushed.** Its push filter names `main`, `feature/**` and the
numbered feature branches only, so a `devops/**` branch never runs it on push (a finding of the 202
DRIFT-018 class, recorded in `risk-rollback-plan.md`). The dispatch was this commit's first run of the
workflow, not a rerun.

### The expected Lint red that did not happen

Before the push, the governance step run locally with the wide scope (`origin/main`, the fallback a new
branch's first push takes) gave one failure, on a 207 record outside this item's scope:

```text
FAIL specs/207-show-stopper-fixes/iterations/001
  - plan.md status 'executing' is stale: review.md exists, so the iteration must be in reviewing, retro, or complete
```

On GitHub the same scope passed. The step resolved its base to `origin/main`, validated the same
iteration, and gave `PASS` with one warning: `.specrew/start-context.json` is absent there (it is not
committed), so whether the review-signoff approval is still pending cannot be read. The local red was a
local-context artefact: the check fails only when a local start context names a different feature from
the one being validated, and this worktree's session start wrote such a context. The 207 crew traced it;
it is product finding E110 for feature 207.

From here on, local governance runs in this worktree set `SPECREW_SCOPE_BASE_REF` to the branch's own
base, and a local result is read knowing this worktree's start context can change it.

Scoped to this branch's own commits (base 667ab10bc), the local governance step gave 5 files, 0
iterations, exit 0.

## Dry run of the sharded release gate

publish-module.yml, `workflow_dispatch` with `release_mode` dry-run, on `devops/ci-speed` at a0bc167e7:
run 49425946918. The results, per-shard wall times and slowest files are in `dry-run-evidence.md`.

## After beta42 (16 December)

| Commit | Content | Specrew CI | Test | Cross-Platform |
| --- | --- | --- | --- | --- |
| 300cf59fb | The beta42 candidate | 49755183180, success | 49755183073, success | 49755183070, success |
| 9451c0e1c | Records: dry run 5, the publish run, the timing comparison | 49838937258, success | 49838937259, success | 49838937187, success |
| c027fa855 | The census starts its longest files first | 49848059393, success | 49848059333, success | 49848059564, success on attempt 2 |

### The red job on c027fa855: a package server returned 404

In attempt 1 of 49848059564 the job "install.sh - shellcheck + detection + clean no-pwsh proof" failed.
In a clean Ubuntu 24.04 container, `install.sh` was installing PowerShell through apt, and
security.ubuntu.com returned "404 Not Found" for four python3.12 packages that its own index still
listed. apt stopped with exit code 100 before the step's own checks ran. The commit does not touch the
installer or that workflow.

The maintainer approved one rerun of that job ("Rerun the failed job", 16 December), and it passed. That
pass did not show the fault was gone: the rerun installed the older 3.12.3-1ubuntu0.18 packages from
archive.ubuntu.com and never asked for the new ones.

The same job failed again on the next push, 7d8ae646b (run 49858906750), on the same four packages at
version 3.12.3-1ubuntu0.19 and from the same server address, 91.189.91.83. The reviewer measured it at
about 19:30: that address still answered 404 for one of them, python3.12-minimal, while two other
addresses of security.ubuntu.com served it. So at least one server lags behind the others, and the
job's result depends on which one it gets.

### The limits and the registry order: 7d8ae646b

Specrew CI 49858906776 and Test 49858906727 succeeded. Cross-Platform 49858906750 was red in the
install.sh job only, as described above. The maintainer approved rerunning that job ("yes to all", 16
December), and the reviewer ran it. Attempt 2 at 21:28 failed on archive.ubuntu.com, whose noble-updates
index had an unexpected size ("Mirror sync in progress"). Attempt 3 at 21:32 passed, so 7d8ae646b is
green in all three workflows.

The reviewer measured the servers at 21:29: 91.189.91.81, .82 and .83 served a noble-updates index ten
hours older than nine other addresses did, and were behind on security.ubuntu.com too. Each failure of
the day whose address is recorded came from one of those three.

The F-198 registry ran longest first in CI for the first time: 137 suites green in 8.2 minutes. The run
before, on c027fa855 in registry order, took 9.1 minutes with 136 suites. The replay estimate was 7.3.
One run on one runner cannot separate the new order from that runner's speed, so this does not yet
measure the gain.

The timing artifact `f198-registry-timing` was read in full: suite descriptions, paths inside the
repository, kind, status, exit code, durations, limits, and start and end times. It holds no machine
name, profile path or other private data.

### The merge of 207 and the contract lane's removal: f06e6ed34, red

Test 49887335944 and Cross-Platform 49887335727 succeeded, install.sh included. Specrew CI 49887335660 is
red in the Deterministic gate: 136 of 137 suites passed, and `full-sweep-shard-partition` failed one check.
Nothing was rerun.

**Cause, a real fault.** In the fixture the serial file started beside three others. The sweep's tables
name files with backslashes, and the gate runs on Linux, where no path matched. So on Linux the sweep
found no serial file, no raised limit and no price. The release census runs on Windows and was not
affected. The heavy-file cap's own test showed it, the first to run the sweep on Linux with a serial file
and others in parallel. That change went up without the WSL run that path changes are supposed to get.

**Fix:** one function makes the key for every lookup (292389949). In WSL two checks are red without it and
none with it. Windows was green both ways, and the four shard lists are now the same on both platforms.

### The split, the path key and the order switch: dad3dd208, red in two jobs

Test 49897601591 succeeded. Nothing was rerun, and the dry run was not started.

- **Specrew CI 49897601138, Deterministic gate:** 136 of 137 suites passed, `full-sweep-shard-partition`
  among them. `test-home-isolation` failed: a test file that names `specrew-start.ps1` must give itself a
  private home or say in its first line why it needs none. The split's new support file names that script
  for the two files that load it, runs nothing itself, and had no such line. It has one now. The guard was
  not among the local gates; it is now.
- **Cross-Platform 49897601385, install.sh:** Docker Hub answered 429, "Too Many Requests", when the job
  fetched the `ubuntu:24.04` image. `install.sh` did not start. This is not the Ubuntu server fault of the
  runs above, so the approval to rerun for that fault does not cover it.

### The support file's header: 304c5d36c, red in two Cross-Platform jobs

Specrew CI 49903001828 (all 137 registry suites, Contract lane included) and Test 49903001680 succeeded.
Cross-Platform 49903001712 is red in two jobs. Nothing was rerun, and the dry run was not started.

- **install.sh, an outside service:** Docker Hub answered "authentication required - incorrect username or
  password" to the request for `ubuntu:24.04`. The job uses no account. `install.sh` did not start.
- **Deterministic review runtime on Ubuntu, a suspected flaky test:** `review-posix-runtime.Tests.ps1`, case
  "bounds transient macOS membership observation and still fails closed when it never stabilizes". It gives
  three quick probes 100 ms in all, by the clock, and got "not ready". The whole case ended after 125 ms.
  A pause of the runner would do that; the log does not prove that it did. The job was green in the 39 runs
  before this one, and this push changed records and one comment line. The case's second half already
  allows for a slow runner; this half does not. The test is not this item's to change.

**304c5d36c is green.** The maintainer agreed to one rerun of the two failed jobs, and the reviewer started it.
Attempt 2 of Cross-Platform 49903001712 succeeded at 22:11 UTC on 16 December, with install.sh and the Ubuntu
review runtime both passing. So all three push workflows are green on that commit. The first attempt's two
failures stay on record above. 207 has the suspected flaky test.

### The eight limits and start-command's case times: c7daf42a0, green

Specrew CI 49922897829, Test 49922898250 and Cross-Platform 49922897966 all succeeded on attempt 1. Dry run
49929119834 on the same commit is green too.

### The case times, the changed-hook checks and three limits: e3d49b274 and f1623387a, green

On e3d49b274: Specrew CI 49935762429, Test 49935762405 and Cross-Platform 49935762501. On f1623387a: Specrew CI
49943185968, Test 49943185889 and Cross-Platform 49943185877. All succeeded on attempt 1. The dry run on
f1623387a, 49948722861, is red (`dry-run-evidence.md`, dry run 9).

### Pester's registry key and the reason of a broken run: 0808f7c69, green

Specrew CI 49957984603, Test 49957984695 and Cross-Platform 49957984590 all succeeded on attempt 1. Dry run
49962766186 on the same commit is green too.

### The download retries: 0c3300db1, green

Specrew CI 50015230758, Test 50015230788 and Cross-Platform 50015230954 all succeeded on attempt 1. The log of the
install.sh job shows its three downloads going through the retry script; none needed a retry. Dry run 50021653069
on the same commit is green too.

### The nightly census and one census definition: 0e49d7e7c, green

Specrew CI 50028408631, Test 50028408524 and Cross-Platform 50028408613 all succeeded on attempt 1. Dry run
50034747633 on the same commit is green too.
