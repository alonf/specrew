# The nightly census

**The schedule works only once `.github/workflows/specrew-nightly-census.yml` is on `main`.** Until then GitHub
neither starts it at night nor offers to start it by hand.

Every night at 01:00 UTC it runs the release census, every test file in four shards, and takes about 35 minutes.
A failed night opens an issue with the label `nightly-census`. There is never a second open one: the next failed
night updates it when the failures change, and a green night closes it. It publishes nothing and reruns nothing,
and a release still needs its own green census.

## Set it up

1. Merge the branch to `main`.
2. Optional: choose the branch it tests, in the repository's Settings, "Secrets and variables", "Actions",
   "Variables": `NIGHTLY_CENSUS_BRANCH`, for example the current feature branch. Without it, it tests `main`. The
   branch needs the sharded sweep, so it has to contain `devops/ci-speed`.

## What is unproven until it is on `main`

These were tested outside GitHub only, by `tests/unit/nightly-census.tests.ps1` and with the results of two real runs.

- The schedule and the manual start.
- The choice of the branch and the commit, and the hand-over of that commit to the census.
- The download of the census results into the issue job, when the four shards ran for another workflow.
- The issue job's permission to open, comment on and close an issue, and to make the label.

The census itself is proven: the release workflow runs the same file, and its dry run tests it.

## Check on the first night

Start it once by hand after the merge ("Actions", "Specrew Nightly Census", "Run workflow", branch `main`).

1. The summary of "Choose the commit" names the branch and commit you expect.
2. Four `full-test-census` shards ran. The checkout step of a shard shows that same commit.
3. "Tracking issue" ran. Its last line is `opened` on a red night and `none` on a green one.
4. If the night was red: there is one open `nightly-census` issue, and it names the files that failed.
5. The next morning: a run with the event "schedule" is there.

A red first night needs no fix to the workflow if check 4 holds. Only a wrong branch, a missing issue or a missing
run does.

## When a night is red

- A file that failed: its reason is in the run's artifact `full-test-census-failures-shard-N`.
- "did not finish": the shard broke before its end. Its log says where.
- Every shard "did not finish" and "Choose the commit" is red: the branch in the variable does not exist.

## Known limits

- It leaves out the same files as the release census: today the two start-file exceptions, renewed for beta44, listed in
  `release-census.yml`. They are to be removed there once feature 207 has fixed them.
- GitHub may start a schedule late, and it pauses schedules after 60 days without activity in a public repository.
- A night that somebody cancels by hand counts as a failed night.

## Turn it off

Disable the workflow on its page in "Actions". To remove it, see change 9 in
`docs/operations/devops-ci-speed/risk-rollback-plan.md`.
