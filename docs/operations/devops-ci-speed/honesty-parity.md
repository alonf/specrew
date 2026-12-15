# devops/ci-speed: honesty registry, parallel against serial on the laptop

The question, from the brief: the crews' local pre-push "honesty alone" (the F-198 registry,
`tests/f198-regression-suite.ps1`, run serial on the shared laptop) takes 14 to 24 minutes. Does
`-MaxParallel 4` give the same result faster?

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

| Mode | Suites | Result | Wall time | Sum of suite times |
| --- | --- | --- | --- | --- |
| `-MaxParallel 4` (this run, 60447671e) | 135 | all green | 1,528 s (25.5 min) | 3,654 s |
| serial (the 207 crew's run this morning, its own commit) | 136 | green | about 1,016 s | about 1,016 s |

The parallel run's suites took 3,654 s added together, so the effective parallelism was 2.4. Each
suite ran about 3.6 times slower than in the serial run. On this laptop the registry is bound by CPU
and process churn: four suites at once compete for the same cores and slow each other down, and the
total wall time grows instead of shrinking. The slowest suites under overlap were:

- conformance-detection: 568 s (about 4 minutes alone)
- review-public-campaign-command: 203 s
- verification-plan-end-to-end: 128 s
- review-campaign-verification: 113 s
- campaign-pause-wiring: 110 s

The 13 serial-tagged suites totalled 334 s.

**Caveat: the two runs are not on the same commit.** The serial figure is the 207 crew's own run of
the morning of 15 Dec 2026, on its commit, under its load. The per-suite comparison against their
serial timing record is added below when the reviewer passes it on. The parity of RESULTS (all
green in both) holds. The timing conclusion is a working conclusion, not a controlled measurement.

**Launcher slip.** A serial run on the same clone was attempted first and never started. The crew's
launcher splatted a one-element argument array that PowerShell had flattened to the string `-Serial`.
Splatting a string passes its characters, so the registry received `-` for a numeric parameter and
exited after 3.1 s with no suite run. The slip was in the crew's scratch script, not in the product.
The reviewer then ruled out a separate serial run to give the shared laptop back. The 207 crew's
hermetic serial run supplies that side instead.

**Working conclusion:** on the shared laptop, 4-way parallel does not speed up the registry. The same
registry already runs on every push in Specrew CI's Deterministic gate, at `-MaxParallel 4` on a
4-vCPU runner, in 13.5 min (run 49431679955 on 60447671e). The time saved is in relying on that run,
not in a faster local one.

## Per-suite comparison with the 207 crew's serial record

Pending: the reviewer is obtaining the 207 crew's `-TimingOutputPath` record from its hermetic serial
run.

## Proposal for the maintainer: local pre-push honesty replaced by local affected lanes plus CI

**Proposal:** pre-push local honesty is replaced by the affected lanes locally, plus the full registry
in CI before anything builds on the push.

- Before a push, a crew runs locally only the lanes its change affects, as the verification plan names
  them. This is minutes, not 14 to 24.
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
