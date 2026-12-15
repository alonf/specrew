# devops/ci-speed: honesty registry, parallel against serial on the laptop

The question, from the brief: the crews' local pre-push "honesty alone" (the F-198 registry,
`tests/f198-regression-suite.ps1`, run serial on the shared laptop) takes 14 to 24 minutes. Does
`-MaxParallel 4` give the same result faster?

The answer changed the question. The timing records show the crews' run was already 4-way parallel,
the registry's default, not serial. What the records do show is where the 25 minutes go (see Result).

## How it was run

- A temp clone of 60447671e in the crew's scratch area. Never the governed worktree.
- `tests/integration/distribution-module-update.ps1` was removed from the registry by a one-line edit,
  committed in the clone only, so both modes would cover the same 135 suites. It is on the crews'
  never-run list for local runs, although it enters a private home of its own.
- One private home for the whole process tree: `SPECREW_USER_HOME_OVERRIDE`, `HOME` and `USERPROFILE`
  pointed at one temp folder. This was needed because the registry check before the run found that
  `tests/integration/refocus-deploy.tests.ps1` calls the real hook deployer for the Claude host
  without a home override. The deployer falls back to the real profile folder for its hook store, so
  run on a laptop it can write the real `~/.specrew/hooks`. That finding went to the 207 crew. A copy
  of the git config sat in the private home so test commits kept an identity.
- The real home hook files were hashed by content and last-write time before and after:
  `~/.specrew/hooks/**`, `~/.specrew/hook-bindings/**`, `~/.specrew/specrew-hook-launch.ps1`,
  `~/.cursor/hooks.json`, `~/.codex/hooks.json` and `~/.copilot/hooks/**`. Result: **MATCH**.

## Result

| Run | Commit | Mode (from its timing record) | Suites | Result | Wall time | Sum of suite times |
| --- | --- | --- | --- | --- | --- | --- |
| This crew's run | 60447671e | bounded-parallel, 4 | 135 | all green | 1,528 s | 3,654 s |
| The 207 crew's "honesty alone" | 786777b91 | bounded-parallel, 4 | 135 | all green | 1,502 s | 3,585 s |
| The 207 crew's morning run | e499ddc74 | not recorded here | 135 | green | about 1,016 s | not seen |

**Correction: no serial run was measured.** The 207 crew's run was reported as serial, but its own
timing record says `mode: bounded-parallel`, `max_parallel: 4`. That is the registry's default: the
registry runs serially only when `-Serial` is passed. Its suite times add up to 3,585 s in a 1,502 s
wall, which a serial run cannot do. So both records are 4-way parallel runs, and the earlier
reading in this report, that 4-way parallel was slower than a 1,016 s serial run, compared two
parallel runs and does not stand. Whether the morning's 1,016 s run was serial is not known from the
records seen here.

### Like for like: the 134 suites both runs share

The two registries differ by one suite each. The 207 run includes `distribution-module-update`
(76.1 s), which this run excluded. This run includes `full-sweep-shard-partition`, which this branch
added and the 207 commit does not have. Compared over the 134 suites both runs ran:

- **Results:** identical. Every one of the 134 passed in both runs.
- **Time:** the suite times add up to 3,509 s (207 run) and 3,585 s (this run), a ratio of 1.02. No
  suite ran more than 1.3 times slower in one run than in the other, and those were suites under 20
  s. The slowest suites took the same time in both:

| Suite | 207 run | This run |
| --- | --- | --- |
| conformance-detection | 545.4 s | 568.0 s |
| review-public-campaign-command | 200.0 s | 203.2 s |
| verification-plan-end-to-end | 129.7 s | 128.3 s |
| review-campaign-verification | 110.2 s | 113.3 s |
| campaign-pause-wiring | 108.5 s | 109.8 s |
| HookVerdictCapture (serial-tagged) | 105.9 s | 99.7 s |

### Where the wall time goes: a late long pole

The registry starts its parallel suites in registry order and runs its 13 serial-tagged suites (334
to 339 s together) alone after the pool drains. `conformance-detection`, the longest suite at about
545 s, is the 106th of 136 entries. It starts near the end of the pool and runs on alone while the
other three slots sit idle. That matches the 207 crew's observation that the CPU was idle at the end
of its run.

A simulation of the registry's dispatch over the measured durations reproduces both wall times:

| Dispatch order | Pool | Serial-tagged | Total | Recorded wall |
| --- | --- | --- | --- | --- |
| Registry order, 207 record | 1,143 s | 339 s | 1,481 s | 1,502 s |
| Longest first, 207 record | 812 s | 339 s | 1,151 s | - |
| Registry order, this record | 1,171 s | 334 s | 1,505 s | 1,528 s |
| Longest first, this record | 830 s | 334 s | 1,165 s | - |

Started longest first, the pool reaches its lower bound (the sum of the parallel suites divided by 4,
812 s). The whole registry would drop from about 1,500 s to about 1,150 s, about 23% faster. Nothing
is removed and every suite still runs: only the order changes, in `tests/f198-regression-suite.ps1`,
which this item owns. The same gain applies to Specrew CI's Deterministic gate, which runs the
registry on every push. This is a proposal for the reviewer, not a change made here. The order would
come from the registry's own timing records, as the census partition's does.

**Launcher slip.** A serial run on the same clone was attempted first and never started. The crew's
launcher splatted a one-element argument array that PowerShell had flattened to the string `-Serial`.
Splatting a string passes its characters, so the registry received `-` for a numeric parameter and
exited after 3.1 s with no suite run. The slip was in the crew's scratch script, not in the product.
The reviewer then ruled out a separate serial run to give the shared laptop back.

**Working conclusion, revised:**

- Parallel and serial were not compared, because no serial run was recorded. Two 4-way runs on
  different commits agree suite by suite.
- The 207 crew's local "honesty alone" already runs 4-way parallel by default, so -MaxParallel 4 is not
  a speed-up still to be taken.
- Most of the 25 minutes is a dispatch-order tail plus the serial-tagged suites.
- Two real gains remain: longest-first dispatch (about 23%, locally and in CI), and relying on CI's
  Deterministic gate (13.5 min on run 49431679955, on a runner the crews do not share) instead of a
  local run.

## Proposal for the maintainer: local pre-push honesty replaced by local affected lanes plus CI

**Proposal:** pre-push local honesty is replaced by the affected lanes locally, plus the full registry
in CI before anything builds on the push.

- Before a push, a crew runs locally only the lanes its change affects, as the verification plan names
  them. This is minutes, not the 17 to 25 the full registry takes on the laptop.
- The full registry runs in CI on the push (Specrew CI's Deterministic gate, 13.5 min, on a runner the
  crews do not share).
- Nothing builds on the push until that CI run is green: no next push, no boundary, no tag. The
  crews' standing green-before-next-push rule already says this, and it keeps the guard that the local
  run gave.

**Risks:**

- **A red push costs a fix-forward commit.** A failure the local affected lanes missed is found in CI
  after the push, not before. The pushed commit stays in history and the fix comes as a new commit.
  Pushed history is never rewritten.
- **The 207 push rules would change.** Today they require the local serial honesty run before each
  push. The maintainer would have to change them, and the crews' records would need to say which rule
  each push followed.
- **The guard holds only if the green-before-next-push rule holds.** If a crew pushes again, or
  advances a boundary, before CI reports, a red registry can be built on. The rule is a standing rule
  for the crews today, and the proposal depends on it.
- **A gap in "affected lanes".** A suite the change affects that no lane names is caught only by the
  CI registry or the release census. The lane guard (every-suite-is-named-by-a-lane) keeps every suite
  named by some lane.

This is the maintainer's decision. The reviewer presents it with the 209 and 087 amendments.
