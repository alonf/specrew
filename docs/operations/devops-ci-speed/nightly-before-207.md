# Can the nightly check start before 207 reaches main?

Looked at on 17 December, with `main` at 8ae823e6f. Nothing was built and no PR was opened.

**Yes, with four new files. It is useful only after this branch is in 207:** the tested branch must have the
sharded sweep, and today only `devops/ci-speed` has it. 207 and `main` do not.

## The files

- `.github/workflows/specrew-nightly-census.yml`
- `.github/workflows/release-census.yml`
- `.github/scripts/nightly-census-issue.ps1`
- `docs/operations/nightly-census.md`

Copy them unchanged. A later merge of this branch then has no conflict (tried in a scratch clone). A copy
that differs would conflict.

## What turns red on main

- **With the four files: nothing found.** Eight suites that guard workflows passed on a copy of `main` with the
  files, and so did markdownlint on the page. `main`'s full CI was not run.
- **With `nightly-census.tests.ps1` added: two suites.** It expects the release to use `release-census.yml` too,
  which `main` cannot do, and the lane guard finds a test that no lane names. So leave it out; it arrives with 207.
  Until then no test on `main` guards these files.

## The variable

| `NIGHTLY_CENSUS_BRANCH` | What happens |
| --- | --- |
| A branch with the sharded sweep | It is tested |
| Missing, so `main` | Every shard stops at the unknown parameter `ShardIndex`. One false issue: "did not finish", four times |
| A branch without the sharded sweep, 207 today | The same |
| A branch that does not exist | The census is skipped, and the same kind of issue opens |

Never silent, but a false alarm. So set the variable before the PR is merged, and remove it when 207 is on `main`.

## Risks

- **For a release from `main`: low.** `publish-module.yml` does not change and nothing in it calls the new files.
  The nightly cannot publish, gets no secrets, and only its issue job can write, only issues. It uses four
  Windows runners for about 35 minutes from 01:00 UTC, so a release at that hour may wait.
- **The census definition comes from `main`, not from 207.** When 207 removes the two exceptions or moves to a new
  Spec Kit or Squad version, the nightly keeps the old ones: it skips two files, or is red for a wrong reason. Today
  both use the same versions.
- **Two definitions on `main`** until 207 arrives: the release on one runner, the nightly in four shards.
- **The page says the release uses the same file.** On `main` that is true only after 207. Say so in the PR, not
  in the page, to keep the copies equal.

## Recommendation

Not before this branch is in 207. After that it is worth it if 207 still needs more than a few days to reach
`main`: it proves the schedule and the issue early, and tests 207 every night.
