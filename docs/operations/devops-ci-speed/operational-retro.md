# devops/ci-speed: operational retro

Work of 15 to 17 December, up to 0e49d7e7c. The figures come from `dry-run-evidence.md` and `ci-evidence.md`.

## Result

The release check took 87 minutes on one runner on 14 December, and the census alone took 117 in another run.
The last three dry runs were green in a row and took 34.7, 36.2 and 27.9 minutes.

The list of files is not quite the same. `validation-contract-lane` left the census and runs in Specrew CI on
every push instead, and one slow suite became two files with the same checks. The two beta42 exceptions were
there before this work and are still left out.

## What saved time

- **Four shards.** Nearly the whole gain.
- **Longest first.** 0.3 to 6 minutes a shard. Small, but it costs nothing now that it works.
- **A timing record from every shard.** Placement, limits and splits are decided on it, not on a guess.
- **The start and end line of each file.** It shows which file was running when a shard breaks.
- **Guards that were broken on purpose first.** A guard that had never been seen red was not trusted.

## What cost time

- **Five of the twelve dry runs were red**, at 30 to 51 minutes each, plus the diagnosis:

| Dry run | Cause |
| --- | --- |
| 1 | `position-key-identity` raced a 5-second window of the product (E111) |
| 3 | Two runners broke; the cause is unproven (E114 suspected) |
| 6 | The slow validator suite reached its 1,800 s limit on a slow runner |
| 7 | `start-command` reached its 420 s limit on a slow runner |
| 9 | Two Pester files started together on a fresh runner; likely, not proven |

- **Limits were raised in four steps**, because each run showed only the runners it happened to get.
- **Outside servers.** Six failed downloads on 16 December, each read by hand.
- **Two red gates that a local run would have caught:** one only on Linux, one in guards that read the whole
  `tests/` folder. Both checks are now gates before a push.
- **Pushes for records alone.** Each starts three workflows.

## Estimates that were wrong

| Who | Estimate | What happened |
| --- | --- | --- |
| Crew | Dry run 3: about 24 min a shard | 41.3 and 18.3 min; the other two shards broke |
| Crew | Dry run 6: longest shard 27.5 min, at most about 30.3 | 33.8 min |
| Crew | Dry run 7: longest shard 26.8 min, at most about 27.6 | 31.9 min |
| Crew | F-198 registry, longest first: 7.3 min | 8.2 min |
| Crew | The slow runners of dry runs 6 and 7 are slower than any before | Ordinary ones; two scales had been mixed |
| Crew | The rollback by revert, tested on 16 December, stays usable | It broke hours later; a switch replaced it |
| Crew | The gate run before the last push stays under 10 minutes | 13 minutes |
| Reviewer | The first push will be red on Lint | Green; the local red came from this laptop's own state |
| Reviewer | The beta42 candidate arrives in about 2.5 hours | Its dry run started 7 hours later |

The forecasts failed in one direction. They used a typical runner, but with four shards at least one slow
runner is the normal case. The first forecast as a range, 22 to 34 minutes, held in every run since.

## What we would do differently

1. Collect runner speeds first, and plan every limit for the slowest one from the start.
2. Give a range, never one number, and say which runner it assumes.
3. Run the Linux subset and the guards over the whole folder before the first push, not after the first red.
4. Put one risky change in each dry run. Dry run 6 tested several at once, which made its red harder to read.
5. Make the way back a switch with a test, not a revert. Check the rollback text again whenever a file moves:
   the switch moved to `release-census.yml` on 17 December and the plan still named the old file until this retro.
6. Hold records until the next change is pushed.
7. Split long local runs before starting them.

## Follow-ups

None is started. Each needs its own decision.

- After 207's E107: measure `approval-reuse` again, then decide on more splits.
- After the merge: build `census-durations.json` from new green runs.
- `full-sweep-direct-exit` waits 45 s in a fixture; that can be shorter.
- For 207: the two beta42 exceptions (E67, E105), and whether install.sh retries its own downloads.
- For the product: a work item has no place to declare its own work kind (B4F-006).
