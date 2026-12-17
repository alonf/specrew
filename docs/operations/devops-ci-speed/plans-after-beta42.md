# devops/ci-speed: plans after beta42

Plans for review, first written on 16 December. The maintainer answered on 17 December: Plan A yes, more
splits under Plan B not now, Plan C yes. New workflow jobs, suites leaving the census and new limits each
needed the maintainer's word. Durations are at the median runner speed,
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
3. It is skipped only when that commit already has a green census with no file excluded, and says so in
   its summary. The beta42 census excluded two files, so it would not count.
4. A red night opens or updates one tracking issue, as the existing nightly truth-check does. It never
   reruns itself.
5. It is extra evidence. It does not replace the release gate and cannot satisfy it.

**Cost.** Four standard Windows runners for roughly 20 to 45 minutes a night. They are free for this
public repository, and use 4 of its 20 concurrent jobs.

**Risk.** Step 1 touches the release workflow, so it needs its own green dry run. Rollback is a revert.

**Decisions for the maintainer.** The new scheduled workflow, the tracking issue, and the branch
variable.

### Plan A as built

Tests in 625b5f981, the change in 55f4c9888. How to set it up, what stays unproven until it is on `main` and what to check
on the first night are in `docs/operations/nightly-census.md`.

- The census job moved unchanged from `publish-module.yml` into `release-census.yml`, with two differences: it
  checks out the commit it is given, and it may only read the repository. Both callers run it.
- `specrew-nightly-census.yml` picks the commit, calls the census, and writes the one tracking issue.

**Three changes from the design above.**

1. **No night is skipped.** Step 3 would skip a commit that was green before. A green commit can turn red without a
   change: the runner image, the package servers and the installed tools move. And today's census leaves two files
   out, so the rule would never have applied.
2. **A night without a verdict counts as failed.** The truth-check stays quiet when its job is cancelled. A census
   that runs out of time ends the same way, so here it opens the issue.
3. **It cannot be started by hand before the merge.** "Until then" above was wrong: GitHub offers the manual
   start only for a workflow file on the default branch.

**How a failed night was tested.** `nightly-census.tests.ps1` runs the issue script with a recorder in place of
GitHub: first failure, same failure, other failure, other branch, green, shards that did not finish, a cancelled or
skipped census, a cut-off results file, and values that must not reach a public issue. The script was also run on the
real results of dry run 9 (red) and dry run 10 (green): it opened an issue that names `review-loop-stops`, stayed
quiet on the same failure, and closed it.

## Plan B: the slow suites

**Rules for every split.** Assertions move, none is dropped or weakened. The old and the new files run
on the same commit, and the number of assertions and their messages must match before the old file goes.
Each new file is shown to fail when the product behaviour it covers is broken. Measure per case first;
the cuts below are where the code divides, not yet where the time does.

| Order | File | Seconds | Proposal |
| --- | --- | --- | --- |
| 1 | `validation-contract-lane` | 476 | Take it out of the census, keep it in Specrew CI |
| 2 | `validator-hardening-iteration2` | 904 | Split in two: approval reuse, and over-claim with the classifier and `specrew start` cases |
| 3 | `conformance-detection` | 310 | Split by packet behaviour after a per-case measurement (86 fixtures) |
| 4 | `deployed-engine-launch` | 381 | Split in two: the review command, and the hook, gate and path cases |
| 5 | `message-identity` | 318 | Split in two: the recording cases, and the six round 1 findings |

**Decided on 16 December:** the maintainer answered "yes to all" to steps 1 and 2. Both are built; see
"Steps 1 and 2 as built" below.

**1. The census runs the contract lane's work twice.** `validation-contract-lane.ps1` only starts seven
other scripts, one after the other. All seven are census files already, so each runs on its own as well.
Leaving the wrapper out saves 476 of the census's 16,287 file seconds, and removes the longest file of
its shard. It stays the Contract lane job in Specrew CI, on every push. Guard: a check that reads the
wrapper's list and fails if one of the seven is missing from the census. Like every change to the list
of census files, each step here moves other files between shards, so each needs the placement check.

All seven passed on their own in the beta42 publish run, 49802600045. The wrapper took 423 s there.

| Script in `tests/integration/` | Shard | Seconds |
| --- | --- | --- |
| `start-command.ps1` | 4 | 145 in attempt 1, 244 in attempt 2 |
| `lifecycle-trace-contract.ps1` | 1 | 63 |
| `review-command.ps1` | 3 | 39 |
| `discovery-surface-contract.ps1` | 2 | 3 |
| `handoff-governance-jargon-response-test.ps1` | 2 | 2 |
| `handoff-governance-plain-language-response-test.ps1` | 4 | 1 in attempt 1, 2 in attempt 2 |
| `handoff-governance-review-file-reference-test.ps1` | 3 | 1 |

**2. `validator-hardening-iteration2`** is the longest file and sets the shortest possible shard. Its
nine validator fixtures, five classifier cases and three `specrew start` runs do not depend on each
other. Measured per case on the laptop on 16 December, with other work on the machine, so the shares
count and not the seconds:

| Part | Cases | Seconds per case | Sum |
| --- | --- | --- | --- |
| Approval reuse, two iterations each | 3 | 199, 211, 239 | 649 |
| Over-claim | 6 | 138, 127, 131, 27, 129, 117 | 669 |
| Classifier | 5 | about 1 | 5 |
| `specrew start` with the classifier | 3 runs | about 13 | 40 |

Of the 1,363 s, 1,233 s (90 %) is one call per case to `validate-governance`. So the measurement changes
the cut: approval reuse in one file, over-claim in another, and the 45 s of classifier and start cases
kept with either. Two files of about equal length, not three. It also shows that E107's fix, in the
validator itself, would shorten this file more than any split.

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

### Steps 1 and 2 as built

The two halves ran on the laptop, case by case, on the same commit as the old file: 16 messages each way,
identical and in the same order.

| File | Laptop, sum of cases | Median runner, by replay | Slowest speed seen | Limit |
| --- | --- | --- | --- | --- |
| `...iteration2-approval-reuse` | 611 s | about 540 s | about 1,190 to 1,350 s | 1,700 s |
| `...iteration2-over-claim` | 605 s | about 540 s | about 1,190 to 1,350 s | 1,700 s |

"Slowest speed seen" is dry run 6, where the old file had finished five cases but not six at 1,800 s, so
all nine needed about 2,370 to 2,700 s there. The limit puts the higher figure at 80 %. **Neither half has
run start to end with the real validator.** The next census is that proof.

**Each half fails when its behaviour breaks.** In a scratch clone a stand-in validator gave each fixture
its right answer, then one wrong answer at a time. Both files passed with every answer right. Each of the
nine validator behaviours turned its file red on its own checks only. A classifier that always answers
"bookkeeping" turned the second file red.

**Placement, by replay:** 141, 156, 155 and 156 files; 15.1, 20.0, 19.9 and 19.8 minutes at median speed.
The longest shard with random runners is 26.8 min typical and 27.6 at the 90th percentile. That was the
kind of figure that proved too low in dry run 6: at that run's slowest speed, 1.48, the longest is 29.6.

Files that end processes, side by side by replay, both files in the review engine's own tests:
`inline-reviewer-containment` and `bounded-verification` for about 16 s, and `isolated-task-tree-kill` and
`review-windows-runtime` back to back. E120's fix is merged, so each ends only its own processes. Also
`process-identity-kill` beside `hook-binding-per-project` for about 7 s.

**After dry run 6.** `validator-hardening-iteration2` reached its 1,800 s limit, so its split comes
first. It does not cure a stall, if there is one. `conformance-detection` reached 86 % of its limit and
is in the next batch.

## Suggested order

Plan B step 1, then step 2, each with a dry run. They shorten the release check most. Then the
speed-corrected W7, because the splits change its inputs. Plan A can be built at any time, but its
schedule waits for `main`.

## Plan C: two jobs that fail when an Ubuntu server is out of step

**Answered on 17 December: yes.** At most three tries, always with a visible warning, and only the download is
retried, never a test. Built as described under "Plan C as built".

On 16 December two jobs failed while apt was fetching packages, before any of our own
checks ran:

- **The install.sh job** (`cross-platform-validation.yml`, on every push): 404 for four packages that
  the index listed, twice, from 91.189.91.83.
- **The Docker harness** (`publish-module.yml`, job `prepublish-validation`, which gates a release): the
  package index had an unexpected size, "Mirror sync in progress?", from 91.189.91.81.

A third cause came that evening: Docker Hub refused the install.sh job its `ubuntu:24.04` image with 429,
"Too Many Requests". The harness builds from a Docker Hub image too, so it can meet the same.

**Smallest remedy, in the workflows only.**

1. **Docker harness:** try `docker build` up to three times, 60 and then 120 seconds apart. A failed
   layer is not cached, so each try runs `apt-get update` again. Only the build is retried. The harness
   itself, `docker run`, still runs once.
2. **install.sh job:** run the container step up to three times, each in a fresh container, and only
   when the output of the failed try contains apt's "Failed to fetch". Any other failure is red at once.
3. Each retry writes a warning on the run that quotes the apt error, so a retry is never quiet.

**What it would not fix.**

- A server that stays behind, if the retry reaches it again. Waiting does not help: three servers
  (91.189.91.81, .82 and .83) were about ten hours behind on 16 December. Only another server helps.
- Docker Hub's 429. Step 1 retries it, because the image is fetched in the build. Step 2 does not, because
  it looks for apt's message only; it would have to accept this one as well. How long Docker Hub keeps
  refusing is not known.
- An outage of the Microsoft package feed, the PowerShell Gallery, npm or GitHub. The build retry covers
  a short one; the install.sh retry covers none of them.
- A real fault in the Dockerfile: it fails three times and costs a few minutes more.

**Does a retry reach another server?** A new apt command usually does; apt's own retry does not.
Measured on 16 December in Ubuntu 24.04 with apt 2.8.4, under WSL on the laptop:

- archive.ubuntu.com resolved to 12 IPv4 addresses, and the resolver moved the list on by one at each
  lookup. Twelve separate apt commands used twelve different addresses.
- With `Acquire::Retries=3`, a 404 was asked for once and not retried. So that setting is no remedy.

So the retry has to start `apt-get update` again and then the install, as both steps above do. With 3 of
12 servers behind, a try that picks one at random fails about one time in four. Three tries in a row can
still fail: the three are next to each other in the list. A hosted runner uses another resolver, which
was not measured.

**Not in this proposal: the product script.** `install.sh` runs `apt-get update` and `apt-get install`
once each time, so a user who meets such a server sees the same failure. Whether the script should retry
or explain it is for the 207 crew. The job's retry must not hide that question, which is why it warns.

### Plan C as built

Tests in c6ba0c259, the change in af6144c89. `.github/scripts/retry-download.sh` runs one command up to three times, 60
and then 120 seconds apart. It repeats it only when the last 60 lines of the output name a download failure,
and each repeat puts a warning on the run that quotes the failing line. Any other failure is red at once.

| Where | What goes through the script |
| --- | --- |
| Release workflow | `docker build` of the publish harness image |
| Cross-Platform, install.sh job | shellcheck's packages, the `ubuntu:24.04` image, the proof's own two packages |
| Cross-Platform, three jobs | PowerShell's packages, only when the runner has no PowerShell |
| Specrew CI, Lint | PowerShell's packages |

After the reviewer's reading, 4960303d4 ties a server's 5xx answer to its name, so a count such as "500 Tests" is not
taken for one. Fetches by curl, npm, uv and the PowerShell Gallery are outside Plan C and are not retried.

**One change from the proposal.** Step 2 proposed to run the whole install.sh container again. That would repeat
a test, so it was not built. Of the six download failures of 16 December, the script covers four. The other two
were the 404s inside `install.sh` itself (49848059564 and 49858906750, attempt 1). They would be red again: that is
what a user would see, and whether `install.sh` should retry is for the 207 crew.

**How a failed download was tested.**

- `retry-download.tests.ps1` runs the script over fake commands with the error texts of those runs, in Specrew
  CI on every push and in the release census. It also reads the workflows: every apt and docker fetch goes through
  the script, and no test does.
- With real apt on Linux, against a local package server with an index out of step: repaired during the wait, the
  second try passed after 60 s; never repaired, it was red after three tries and 180 s, with apt's exit code.
- Not tested: a real refusal by Docker Hub. Only its recorded text was used.

## Rule: plan every census limit for a slow runner

By the reviewer's ruling of 17 December, a census limit is planned for the slowest runner seen, and not for
the median runner. That was 1.52 at the ruling. Dry run 8 then met one at 1.56, so the figure is 1.56 now; a
slower one raises it again.

1. Take each time the file took in the census, divide it by that shard's speed, and multiply it by 1.56.
2. The highest of these is the planned time.
3. Aim for a limit with the planned time at about 60 % of it. Above 80 %, the file is due for a split or for
   a higher limit, which is the maintainer's decision.
4. Keep the file's price in the partition's price table, so that the placement does not move.

Speed is the median, over the shard's files of 5 to 100 s, of the time taken against `census-durations.json`.
The 51 timings on 17 December (dry run 3 recorded two shards; shard 4 of the publish run had two attempts):

| Run | Shard 1 | Shard 2 | Shard 3 | Shard 4 |
| --- | --- | --- | --- | --- |
| Dry run 1 | 1.43 | 0.86 | 1.43 | 1.06 |
| Dry run 2 | 1.33 | 0.90 | 1.03 | 1.36 |
| Dry run 3 | 1.38 | | 0.89 | |
| Dry run 4 | 1.36 | 0.97 | 1.14 | 0.90 |
| Dry run 5 | 0.80 | 0.97 | 1.42 | 0.92 |
| beta42 publish run | 0.98 | 1.35 | 0.95 | 0.94 and 1.52 |
| Dry run 6 | 1.35 | 1.48 | 1.08 | 1.11 |
| Dry run 7 | 0.84 | 1.50 | 1.51 | 1.09 |
| Dry run 8 | 1.17 | 1.56 | 1.11 | 1.46 |
| Dry run 9 | 0.94 | 1.52 | 1.32 | 0.77 |
| Dry run 10 | 1.29 | 0.91 | 1.48 | 1.14 |
| Dry run 11 | 0.84 | 1.50 | 1.45 | 1.52 |
| Dry run 12 | 0.87 | 1.19 | 1.08 | 1.01 |

**Files above 75 % by this rule, with the limits of c7daf42a0.** The maintainer answered "Yes to all" on
17 December to raising the first three: `deployed-engine-launch` to 1,400 s, `verdict-pairing` to 700 s and
`project-path-resolution-regression` to 600 s. Release census only, with the placement unchanged.

| File | Planned time | Limit | Share |
| --- | --- | --- | --- |
| `deployed-engine-launch` | 819 s | 900 s | 91 % |
| `verdict-pairing` | 380 s | 420 s | 90 % |
| `project-path-resolution-regression` | 346 s | 420 s | 82 % |
| `validator-hardening-iteration2-approval-reuse` | 1,346 s | 1,700 s | 79 % |
| `validator-hardening-iteration2-over-claim` | 1,313 s | 1,700 s | 77 % |
| `presented-check` | 316 s | 420 s | 75 % |

**After dry run 10, two files are above 80 % by this rule.** No limit was changed.

| File | Planned time | Limit | Share | Seen on a slow runner |
| --- | --- | --- | --- | --- |
| `validator-hardening-iteration2-approval-reuse` | 1,394 s | 1,700 s | 82 % | 1,320 s at 1.48 |
| `start-command` | 736 s | 900 s | 82 % | 578 s at 1.56 |

For `start-command` the rule is likely too careful: its figure comes from 428 s on a fast runner, carried to
1.56, and on the runner that really was at 1.56 the file took 578 s. Dry run 11 measured 565 s at 1.50, about
590 s at 1.56 or 65 % of the limit. `approval-reuse` is really near the line: 1,314 s at 1.45 there is 83 %.

## Which commit goes forward (17 December)

- **Goes forward:** 0e49d7e7c, with the download retries and the nightly census, green in dry run 50034747633 and
  in all three push workflows.
- **Earlier green commits:** 0c3300db1 (dry run 50021653069) and 0808f7c69 (dry run 49962766186).
- **Earlier still:** c7daf42a0, green in dry run 49929119834 and in all three push workflows. It
  passed, but it has the race described below, in either start order.

**What longest first gains.** By replay of dry run 8's own times, 1 to 3 minutes a shard against path order;
by dry runs 9 and 10, 0.3 to 6. The longest shard, which sets the time of the run, gained 1 and 6 minutes there.
Most of the gain over the old census comes from the four shards. On one runner a run took 87 minutes in all
on 14 December (49267989980), and the census alone took 117 in run 49391027630. Dry run 8 took 36.

### Two Pester files that start together on a fresh Windows machine

Pester 5.8.0 looks for its key `HKCU:\Software\Pester` and creates it when it is missing, in two steps.
Creating a key that exists is an error, so the later of two files that start together can break before its
first case. That this race caused the red file of dry run 9 is **likely, not proven**.

- **The race is real.** Six threads at once on the laptop: looking first and then creating failed in 97 of
  100 rounds, opening or creating in one step in none.
- **The fix** (ae27f73bd): the sweep opens or creates the key in one step before it starts the first file.
- **A green dry run does not prove that the race is gone**, because it is rare. The checks in
  `full-sweep-direct-exit` do: the key exists before the first file starts, and a key that appears at the
  same moment is no error.
- **Longest first stays.** The reviewer ruled on 17 December that the way back to path order was meant for
  files that run out of time under the load at the start. This fault exists in path order too.

Other places that start Pester files side by side on a fresh runner. Nothing was changed there:

| Workflow | Side by side | This race |
| --- | --- | --- |
| Release census | four at once, Windows | was open, closed by the fix |
| Specrew CI, regression registry | four at once, Linux | no, Pester has this key on Windows only |
| Cross-Platform, fault suites | one at a time, Windows and Linux | no |
| Specrew CI, two Windows jobs | no Pester files | no |
| Test | one at a time, Linux | no |

The registry runner starts four at once on Windows too when someone runs it there by hand. On a machine
that has ever run Pester the key exists.

Dry run 10 is green, so the start-order work is closed. The nightly census, further splits and the retries for
Ubuntu's servers and Docker Hub wait for the maintainer. No workflow changes before that.

**Known limit of the Pester case times.** They come through a hook that Pester may change. If the hook is
gone, hands over no case, no longer gives the error or never reports an end, the sweep says so, and the file's
colour and output stay the same. A hook that hands over plausible but wrong data would not show. So a Pester
file's exit code and failure output decide, never its case times.
