# devops/ci-speed: plans after beta42

Two plans for review, written on 16 December. Nothing here is built. New workflow jobs, suites leaving
the census and new limits each need the maintainer's word. Durations are at the median runner speed,
from `tests/support/census-durations.json`.

## Plan A: a nightly full census

**Why.** The whole census runs only at a release or on a dispatched dry run. The beta42 release
attempts met problems that had been in the tree for days. A nightly run shows them the next morning.

**What GitHub allows.** A scheduled workflow runs only from the default branch, `main`. `main` does not
have the sharded census yet, and this item never pushes there. So the schedule starts working only
after this branch reaches `main`. Until then, a nightly run would have to be dispatched by hand.

**Design.**

1. Move the census job, unchanged, into a reusable workflow with one input, the commit to test.
   `publish-module.yml` calls it for a release and a new `specrew-nightly-census.yml` calls it at
   night. One definition, so the two cannot drift apart. The release gate keeps `needs` on all shards.
2. The nightly tests the branch named in a repository variable that the maintainer sets, for example
   the current feature branch. With no variable it tests `main`.
3. It is skipped when that commit already has a green census, and says so in its summary.
4. A red night opens or updates one tracking issue, as the existing nightly truth-check does. It never
   reruns itself.
5. It is extra evidence. It does not replace the release gate and cannot satisfy it.

**Cost.** Four standard Windows runners for roughly 20 to 45 minutes a night. They are free for this
public repository, and use 4 of its 20 concurrent jobs.

**Risk.** Step 1 touches the release workflow, so it needs its own green dry run. Rollback is a revert.

**Decisions for the maintainer.** The new scheduled workflow, the tracking issue, and the branch
variable.

## Plan B: the slow suites

**Rules for every split.** Assertions move, none is dropped or weakened. The old and the new files run
on the same commit, and the number of assertions and their messages must match before the old file goes.
Each new file is shown to fail when the product behaviour it covers is broken. Measure per case first;
the cuts below are where the code divides, not yet where the time does.

| Order | File | Seconds | Proposal |
| --- | --- | --- | --- |
| 1 | `validation-contract-lane` | 476 | Take it out of the census, keep it in Specrew CI |
| 2 | `validator-hardening-iteration2` | 904 | Split in three: approval reuse, over-claim, classifier with `specrew start` |
| 3 | `conformance-detection` | 310 | Split by packet behaviour after a per-case measurement (86 fixtures) |
| 4 | `deployed-engine-launch` | 381 | Split in two: the review command, and the hook, gate and path cases |
| 5 | `message-identity` | 318 | Split in two: the recording cases, and the six round 1 findings |

**1. The census runs the contract lane's work twice.** `validation-contract-lane.ps1` only starts seven
other scripts, one after the other. All seven are census files already, so each runs on its own as well.
Leaving the wrapper out saves 476 of the census's 16,287 file seconds, and removes the longest file of
its shard. It stays the Contract lane job in Specrew CI, on every push. Guard: a check that reads the
wrapper's list and fails if one of the seven is missing from the census. Like every change to the list
of census files, each step here moves other files between shards, so each needs the placement check.

**2. `validator-hardening-iteration2`** is the longest file and sets the shortest possible shard. Its
nine validator fixtures, five classifier cases and three `specrew start` runs do not depend on each
other. The part with `specrew start` keeps its private home rules.

**3 to 5.** `conformance-detection` is in the F-198 registry, whose entry is split with it.
`deployed-engine-launch` is named in the verification plan, which belongs to the 207 crew, so those
lines change by agreement through the reviewer. `message-identity` is named in neither.

**Not proposed.** `overclaim-dirty-check-separator` (389 s) runs `validate-governance` over the same kind
of fixture as `validator-hardening-iteration2`. E107 records that validator as several times slower than
before, and that fix is 207's. Measuring both again after it may make a split unnecessary.

**E102, with E82's share-mode cases.** Two `typed-authority-capture` cases fake a failed write by holding
a file with a sharing mode that Linux ignores. The fix replaces the fake, so that the write fails on
every platform. It is a test change only. Running the suite in CI afterwards needs the maintainer's
word, as does `process-identity-kill` on every push, on Windows and Linux.

## Suggested order

Plan B step 1, then step 2, each with a dry run. They shorten the release check most. Then the
speed-corrected W7, because the splits change its inputs. Plan A can be built at any time, but its
schedule waits for `main`.
