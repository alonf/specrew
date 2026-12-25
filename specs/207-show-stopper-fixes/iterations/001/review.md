# Review: Iteration 001

**Schema**: v1
**Reviewed**: 2026-12-25
**Overall Verdict**: accepted: 17 rounds (rounds 11 and 12 collected no review). Every finding of rounds 1 to 16 was fixed failing-test first. Round 17 left one of them open in a narrower form and found one new major; the maintainer deferred both to beta45 by typed lines at a deferral stop (DRIFT-093, DRIFT-094). The review of the files as they were on `32ea6c594` ended with nothing open

This record covers the review campaign of iteration 001. It was written after each round, as a records-only change;
the sign-off sections at the end were added after round 17, the last round.

## Independent review

Campaign `cmp-207-show-stopper-fixes-i001`, reviewer Codex, code writer Claude, on the whole tree at each round's
head, launched from the pinned engine (`52d8c3ef1` for rounds 1 to 9; the later pins are under Rounds 6 to 17). Budget:
the feature plan's 3 rounds (grant `grant-4160102612f15ff3775e`, from the before-implement verdict `auth-565c77dbf…`),
then the maintainer's allowance resets. Home hook files are hashed before and after every round.

| Round | Run | Head | Findings | Outcome |
| --- | --- | --- | --- | --- |
| 1, checkpoint after T004 | `run-20261206-223507301-4a950128` | `9486ff6d9` | 2 major, 1 minor | All three to be fixed in this iteration, red first, in the order below (the reviewer session's rulings, 7 Dec) |
| 2, the whole iteration (T001 to T012, E54) | `run-20261207-035119890-b1b9a201` | `905bcaaad` | 3 major | All three to be fixed in this iteration, red first, in the order below (the reviewer session's rulings, 7 Dec) |
| 3, round 2's fixes, the sweep and the whole iteration | `run-20261207-074346993-f431e83a` | `790eb1fab` | 1 major, 1 minor | Budget spent with a finding open; the maintainer typed `approved for allowance reset`; both fixed, red first |
| 4, the reset's fix round | `run-20261207-172707743-143a68a7` | `5cc9f446f` | 1 major | Fixed as a class, red first (DRIFT-037) |
| 5, the reset's verification round | `run-20261207-191258774-a30d7647` | `d16110ec4` | 2 major | Budget spent with both open; the maintainer typed `approved for allowance reset` again; both fixed, red first, the second as a class (DRIFT-038) |
| 6 | `run-20261210-120808190-58e02572` | `8d55918ed` | 1 major | Fixed as a class, red first (DRIFT-039) |
| 7 | `run-20261211-130545121-5ca02130` | `45f61ee06` | 1 major | Fixed as a class, red first (DRIFT-041) |
| 8 | `run-20261219-034454205-03139db4` | `a0fb31653` | 5 major | All five fixed, red first (DRIFT-069 to DRIFT-071); an earlier launch, `run-20261218-171754431-cbbb7560`, failed in preflight and reached no reviewer (DRIFT-065) |
| 9 | `run-20261222-003050580-b27f8fec` | `9d6031de4` | 2 major, 1 still open | The finished review could not be stored (E192); closed by the reconcile as abandoned; all three fixed, red first (DRIFT-076) |
| 10 | `run-20261223-204703400-ed246c62` | `6c836ac2c` | 4 major | All four fixed, red first (DRIFT-082, DRIFT-083) |
| 11 | `run-20261224-001004687-699815ea` | `3fa80cb10` | none stored | The answer was refused as schema-invalid (E214); its unstored text reopened two findings, fixed red first (DRIFT-084) |
| 12 | `run-20261224-115006645-18a1e767` | `6a4326205` | none stored | Lost to a machine sleep (E215) and reconciled; its unstored leads reopened E210 and E214, fixed red first (DRIFT-087) |
| 13 | `run-20261224-182054805-9789aad4` | `edbdbad1c` | 2 major | Round 10's four resolved; both new findings fixed, red first (DRIFT-088) |
| 14 | `run-20261224-203303551-a920c106` | `721268eb4` | 2 major | Round 13's two resolved; both new findings fixed, red first, the first as a class (DRIFT-089) |
| 15 | `run-20261224-231728460-693b6595` | `c5a4ae703` | 1 major, 2 still open | Round 14's two still open, one new; all three fixed, red first (DRIFT-090) |
| 16 | `run-20261225-020901526-6c2dd74f` | `a859af214` | 1 minor, 1 still open | Two of round 15's three resolved; the open one and the new one fixed, red first, with a third defect the crew found (DRIFT-091, DRIFT-092); the fixes reached the branch with a new allowance reset and round 17 read them |
| 17 | `run-20261225-124628624-51a564ca` | `32ea6c594` | 1 major, 1 still open | Round 16's fixes raised nothing as far as they went; the open finding came back in a narrower form, with one new major. The maintainer deferred both to beta45 by typed lines at a deferral stop (DRIFT-093, DRIFT-094); nothing is open |

## Round 1

Run `run-20261206-223507301-4a950128`, launched at 00:35:03 local on 2026-12-07 from the pin `52d8c3ef1` with
`--live --host codex --design-context-ref docs/review-scope/207-i001-round-1.md`, on `9486ff6d9` (tree
`6e5fa24e0`). The preflight passed at 2,250.7 s, the reviewer ran from 2,250.9 s, and the run was terminal at
2,653.0 s: completion complete, currentness current, verdict findings, 1 of 3 rounds used (spend
`res-ff1cfad5472b19ec0015`). Home hook files: 10 hashed before and after, 0 changed.

| ID | Location | Finding | Ruling (the reviewer session's, 7 Dec) |
| --- | --- | --- | --- |
| `finding-b94d248194b78dff` (major) | `scripts/internal/task-progress.ps1:919` | The resume block reads progress twice: the summary's in-memory view, then `Get-SpecrewResumeFromDisk`, which reads an iteration-2+ ledger directly; a stale ledger then names a removed task as "Starting now" while the suggested actions name the right one. A regression from T004: the summary's old sync rewrote the ledger before the second read | Fix first, as rework on T004; `HandoverStore.ps1` may be touched; the reconciled view is passed in, no new load dependency; every direct reader of `tasks-progress.yml` listed; red covers iteration 002 and 001 with a stale ledger |
| `finding-22994225b0ccf301` (major) | `docs/review-scope/207-i001-verification-plan.diff:153` | Lanes fail only on Pester's `FailedCount`: a discovery error, an `AfterAll` failure or a missing result leaves it at zero and the lane exits 0; failed blocks are not printed | Fix second, as rework on T002 (inside FR-027): fail when `Result` is not `Passed` or the result is missing; print failed containers and blocks with their first error |
| `finding-bdcbccda04bb057d` (minor) | `scripts/internal/task-progress.ps1:863` | `Set-TaskStatus` writes the ledger and `state.md` even when the requested status changes no entry | Fix third, as rework on T004: skip both writes when the entry is unchanged |

Each was read against the code and is real. Round 2's timing is the reviewer session's decision once T005 to T009
are done; these fixes are in its focus file.

**The maintainer's standing word for every round of 207**, typed to the reviewer session at 01:24 local on
2026-12-07: "Yes, we will fix all finding always in 207 since this is the goal of 207 - to remove bugs". Every
validated finding is fixed in 207, none deferred or dropped; a finding that belongs to a task planned in a later
iteration of 207 moves there with its id. A finding the crew judges not to be a defect goes to the reviewer session
with the evidence, and the decision and its reason are recorded. Rework is recorded against its task with its actual
effort, and a rework that would pass the iteration's cap goes to the maintainer.

| Finding | Status | Red | Fix | Rework |
| --- | --- | --- | --- | --- |
| `finding-b94d248194b78dff` | fixed | `dc455475a`, `aa15cf0c0` | `e768483c4` | 0.75 on T004 (DRIFT-010) |
| `finding-22994225b0ccf301` | fixed | `0350b8aa3` | `69f8a48e0`, `165d71120` | 0.5 on T002 (DRIFT-011) |
| `finding-bdcbccda04bb057d` | fixed | `7ff43a475` | `4b31868a9` | 0.25 on T004 (DRIFT-012) |

Round 1's rework in all: 1.5 points. All three findings are fixed and await round 2, which reviews them.

## Round 2

Run `run-20261207-035119890-b1b9a201`, launched at 05:51:13 local on 2026-12-07 from the pin `52d8c3ef1` with
`--live --host codex --design-context-ref docs/review-scope/207-i001-round-2.md`, on `905bcaaad`. Before the launch,
all 12 plan lanes exited 0 at that head in the review layout (3,278 s). The preflight passed at 2,843.3 s, the reviewer
ran from 2,843.7 s, and the run was terminal at 3,192.9 s: completion complete, currentness current, verdict findings,
2 of 3 rounds used. Home hook files: 10 hashed before the lanes, before the launch and after the round, 0 changed.

| ID | Location | Finding | Ruling (the reviewer session's, 7 Dec) |
| --- | --- | --- | --- |
| `finding-2a908cb3530911fa` (major) | `scripts/internal/task-progress.ps1:869` | `Set-TaskStatus` refuses a closed iteration but reads only the sync's `Closed` flag; the sync's sealed return has `Sealed` and no `Closed`, so on a sealed and complete iteration the setter rewrites `tasks-progress.yml` and breaks the seal | Fix first, as rework on T005: refuse before any read-modify-write; list every caller of the sync and the ledger write that checks `Closed` but not `Sealed`, and fix any hit with its own red |
| `finding-a7f9180d3f20d020` (major) | `scripts/internal/sync-boundary-state.ps1:1591` | The lint step's repairs are lost when a later launch fails: a check-pass launch failure returns before the repaired list is derived, and a failing later fix batch returns before the earlier batches' repairs are known; the working-tree checks then count them as crew work | Fix second: three red cases (check-pass throw, later fix batch throw, the unavailable return); rework on T011 for the check-pass path, on T010 for the batch paths |
| `finding-711a4cc7460f83fa` (major) | `scripts/internal/gate-preflight.ps1:208` | The working-tree checks read `git status --porcelain` without `-z`, so a path with a space or a non-ASCII character is quoted and escaped and never matches the lint step's repaired list | Fix third, as rework on T011: one NUL-delimited status reader in `shared-governance.ps1` that consumes a rename's source record, used by the gate preflight, the closeout gate and the lint gate; red cases include a non-ASCII governance record; every other `git status --porcelain` reader in `scripts/` without `-z` listed for the reviewer session's ruling before any is changed |

Each was read against the code and is real. The quoting was measured in a temporary repository: `git status
--porcelain=v1` prints `"docs/my guide.md"` and `"docs/na\303\257ve.md"`, and with `-z` the literal paths. The crew
found two more in the same code: the closeout gate reads status the same way, and the lint gate's own `-z` read cut
the first three characters off a rename's source path. Both are fixed with the third finding.

| Finding | Status | Red | Fix | Rework |
| --- | --- | --- | --- | --- |
| `finding-2a908cb3530911fa` | fixed | `1ca01c5ef` | `235de798f` | 0.5 on T005 (DRIFT-024) |
| `finding-a7f9180d3f20d020` | fixed | `68329bda6` | `e3991e36b` | 0.25 on T011, 0.25 on T010 (DRIFT-025) |
| `finding-711a4cc7460f83fa` | fixed | `e53614c7b` | `36526136c` | 1.0 on T011 (DRIFT-026) |

The sweep the reviewer session ruled after the third finding: every other `git status` reader in `scripts/` and
`extensions/` that parses paths, fixed before round 3 through the one reader, which moved into its own shipped file
(DRIFT-027).

| Reader | Red | Fix |
| --- | --- | --- |
| 10, the review digest's key (a rename's source record) | `c0c43d77d` | `cadcc038d` |
| 2, the source-drift evidence (both sides) | `e3eff6c9d` | `663dbcabc` |
| 5, the validator's iteration dirty-artifact check | `7edf4fd96` | `dfdc41a27` |
| 6, the review navigator's coverage delta, with the move to `git-status-entries.ps1` | `59b3f9cf4` | `9c73346cd` |
| 3 with 4, the hook dispatcher's snapshot (schema 2) and every consumer, orientation's warning | `07f50dca7` | `8ffbeec7b` |
| 1, the turn snapshot's own read | `b41bf2b64` | `5e095ec04` |

`d5fefb210` repaired the plan file that `59b3f9cf4` left unparseable. Three readers parse no path and are recorded,
not changed.

The real-dispatcher harnesses then got one helper that stops the suite when the checkout's changes cannot apply,
instead of running the committed head (red `42e0603ac`, test-only fix `8f512d068`, fix `634686d84`; DRIFT-028).

Round 2's rework in all: 5.0 points, outside the cap: the three findings 2.0, the sweep 2.5, the harness 0.5. All three findings and
the sweep are fixed and await round 3, the last of the budget's three.

Review rework is outside the iteration's cap (`plan.md`, Phase Baseline: "Rework: outside the cap"). Round 3 is the
last of the budget's three. If it returns any finding, the crew stops and reports to the reviewer session before any
edit, and the next step goes to the maintainer.

## Round 3

Run `run-20261207-074346993-f431e83a`, launched at 09:43:41 local on 2026-12-07 from the pin `52d8c3ef1` with
`--live --host codex --design-context-ref docs/review-scope/207-i001-round-3.md`, on `790eb1fab`. Before the launch,
all 12 plan lanes exited 0 at that head. The preflight passed at 3,248.7 s, the reviewer ran from 3,249.0 s, and the
run was terminal at 3,615.0 s: completion complete, currentness current, verdict findings, 3 of 3 rounds used, target
digest `cfe54f28f`. The reviewer found all three round 2 findings resolved. Home hook files: 10 hashed before the
launch and after the round, 0 changed.

| ID | Location | Finding | Outcome |
| --- | --- | --- | --- |
| `finding-f2ddb1d3c354dc5f` (major) | `extensions/specrew-speckit/scripts/shared-governance.ps1:5379` | T010's batching passes relative paths straight after markdownlint's options: a root file named `--draft.md` stops the run with "unknown option" before any file of its batch is checked, and the check pass, which only collects file:line diagnostics, reads that exit as clean | Fixed, as rework on T010 (DRIFT-031) |
| `finding-779269bbfea70a87` (minor) | `scripts/internal/specrew-hook-health.ps1:465` | Every Specrew Claude hook command over the 6,400 warning bound is reported as one Claude Code "will not run", though the recorded refusal limit is 8,000 | Fixed, as rework on T007 (DRIFT-032) |

Both were read against the code and are real. The first was proven on the real tool, markdownlint-cli 0.50.1, in a
scratch project with npm's cache and prefix in a temporary folder: `npx --yes markdownlint-cli --draft.md README.md`
exits 1 with "error: unknown option '--draft.md'" and checks nothing; after `--`, both files are linted.

The budget was spent with the major finding open. The engine offered the maintainer four lines; the maintainer typed
`approved for allowance reset` in the crew's session at 14:00 local, and the stored record holds it
(`.specrew/review/allowance-reset/pending-allowance-reset.json`, captured from the typed prompt, not yet spent). It
grants one fix round and one verification round (DRIFT-030).

| Finding | Status | Red | Fix | Rework |
| --- | --- | --- | --- | --- |
| `finding-f2ddb1d3c354dc5f` | fixed | `d0153eede` | `f6bfb246d` | 0.75 on T010 (DRIFT-031) |
| `finding-779269bbfea70a87` | fixed | `88ab5377e` | `2f9172c8e` | 0.25 on T007 (DRIFT-032) |

The push of `d49caac0b` then turned Specrew CI red on a regression T010 introduced: the lint step linted Specrew's own
untracked `.specrew/runtime/pending-verdict-stop.md` and halted the tasks sync. It was fixed in the same fix round,
red first (red `b302b2a1a`, fix `7a08765c0`, 0.75 on T010, DRIFT-033). Cross-Platform's macOS red was a flake, green
on the maintainer's one rerun. The plan gained the lane `f207-honesty-suite` (`498ccc83a`), and the verification round
launches only on a pushed head with all three push workflows green.

The iteration's cap: the maintainer raised it from 20 to 22 for this iteration at 14:00 local on 2026-12-07 ("207:
raise iteration 1's cap to 22", relayed by the reviewer session); actual task effort is 21.0 (DRIFT-034).

Round 3's rework in all: 1.75 points, outside the cap. Both findings and the regression are fixed and await the
verification round.

## Round 4

The first launch, at 16:53 local on 2026-12-07 on `ba25ff35d`, failed its preflight on the lane `f207-honesty-suite`
(run `run-20261207-145329244-20c08ed9`, "verification-command-failed:f207-honesty-suite:diagnostics-require-command-scoped-disclosure")
and spent no round. The lane was removed (`b61e7100f`, DRIFT-035).

Run `run-20261207-172707743-143a68a7`, launched at 19:27:04 local on 2026-12-07 from the pin `52d8c3ef1` with
`--live --host codex --design-context-ref docs/review-scope/207-i001-round-4.md`, on `5cc9f446f`, pushed and green on
Specrew CI, Test and Cross-Platform Validation; by the reviewer session's ruling no pre-launch lane run, the engine's
preflight being the lane check. The preflight passed at 2,689.3 s (all 12 lanes in the engine's layout), the reviewer
ran from 2,689.5 s, and the run was terminal at 2,946.6 s: completion complete, currentness current, verdict findings,
target digest `db55dba2b`. The reviewer found round 3's two findings and the CI regression resolved. Home hook files:
10 hashed before the launch and after the round, 0 changed; the home npm cache unchanged.

| ID | Location | Finding | Outcome |
| --- | --- | --- | --- |
| `finding-47ea153bdf4733aa` (major) | `extensions/specrew-speckit/scripts/shared-governance.ps1:5412` | When check batch 1 reports a violation and batch 2's launch throws, the lint step returns without the violations, and the gate returns on the launch failure with a warning before looking at them, so the sync goes on past a known violation | Fixed as a class, as rework on T010 (DRIFT-037) |

It is the third finding of one shape in the same function: an early return dropped what earlier batches had
established (round 2 the repairs, round 3 the unexplained exits, now the violations). By the reviewer session's ruling
the fix covers the class: every return of the lint step carries every field gathered so far, built in one place, and
the gate refuses on established failures before any warning-only path. DRIFT-037 holds the table of every exit against
every field.

| Finding | Status | Red | Fix | Rework |
| --- | --- | --- | --- | --- |
| `finding-47ea153bdf4733aa` | fixed | `0b9a186fa` (13 of 53) | `6daf1ea3e` (53 of 53) | 1.0 on T010 (DRIFT-037) |

The reviewer session checked the run: no pending pause was recorded for it, so the reset's verification round is still
available. Round 5 is that round and the last under the reset. If it returns any finding, the crew stops before any
edit, and the next step goes to the maintainer.

A correction to the records: the lane runs before rounds 2, 3 and 4 read `run-lane.ps1`'s own exit code, which is
always 0; the engine's preflights are the real confirmation that the lanes passed (DRIFT-036).

## Round 5

Run `run-20261207-191258774-a30d7647`, launched at 21:12:54 local on 2026-12-07 from the pin `52d8c3ef1` with
`--live --host codex --design-context-ref docs/review-scope/207-i001-round-5.md`, on `d16110ec4`, pushed and green on
Specrew CI (run 47892037598), Test (47892037769) and Cross-Platform Validation (47892037719). As for round 4, the
engine's preflight was the lane check. The preflight passed at 3,401.2 s, the reviewer ran from 3,401.5 s, and the run
was terminal at 3,697.9 s: completion complete, currentness current, verdict findings, 2 of 2 rounds under the first
reset used, target digest `1c6d85016`. The reviewer found round 4's finding resolved. Home hook files: 10 hashed before
the launch and after the round, 0 changed.

| ID | Location | Finding | Outcome |
| --- | --- | --- | --- |
| `finding-1131cf538678c533` (major) | `extensions/specrew-speckit/scripts/shared-governance.ps1:5404` | The fix pass matches ENOENT, "command not found", "is not recognized" or "cannot find" anywhere in its output, so a file named like `docs/ENOENT.md` with an unfixable violation reads as the tool unavailable, and the gate warns and lets the sync go on past the violation | Fixed, as rework on T010 (DRIFT-038) |
| `finding-45e3fe48fba68bc6` (major) | `extensions/specrew-speckit/scripts/shared-governance.ps1:5207` | The lint file collector reads `git diff --name-only` and `git ls-files` as lines; under `core.quotePath=true` a name git quotes, such as `docs/naïve.md`, is looked up by its quoted spelling, not found, and never linted | Fixed as a class, as rework on T010 (DRIFT-038) |

Both were read against the code and are real. The maintainer's standing word of 01:24 local on 2026-12-07 ("we will
fix all finding always in 207", Round 1 above) made the second a class: every place Specrew reads a path from git. The
sweep, its readers and its structural guard are in DRIFT-038.

The budget was spent with both findings open. The engine offered the maintainer four lines; the maintainer typed
`approved for allowance reset` in the crew's session, captured from the typed prompt at 19:18 local on 2026-12-08,
and the reset was recorded at 19:22 local (`reset-ce38dfbb8dfa837192f0`). It grants one fix round and one
verification round: round 6 is that verification round. Home hook files: 10 hashed before and after the reset, 0
changed.

| Finding | Status | Red | Fix | Rework |
| --- | --- | --- | --- | --- |
| `finding-1131cf538678c533` | fixed | `061bddb61` (17 of 82) | `4326a296f` (82 of 82) | in round 5's 8.0 on T010 (DRIFT-038) |
| `finding-45e3fe48fba68bc6` | fixed | `87d1ae3e7` (7 of 94 on Windows, 11 of 98 on Linux) | `ecb89e0c0` (94 of 94, 98 of 98) | in round 5's 8.0 on T010 (DRIFT-038) |

Round 5's rework in all: 8.0 points on T010, outside the cap, for both findings and the sweep (DRIFT-038). The sweep's
last commit is `a2ffb1338`, pushed and green on Specrew CI (run 48431570330), Test (48431570367) and Cross-Platform
Validation (48431570429). Round 6 reviews both fixes and the sweep.

## Rounds 6 to 17

These rounds are recorded in the drift log as they ran; this section gives each finding's place, its commits and the round
that resolved it. Dates and times are local. Every finding of rounds 1 to 16 was fixed in 207, by the maintainer's standing
word (Round 1 above), and none was dropped. Round 17's two were deferred to beta45 by the maintainer's own later decision
(25 Dec, DRIFT-093); the Gap Ledger below lists them.

| Round | Finding | Location | Red | Fix | Resolved by |
| --- | --- | --- | --- | --- | --- |
| 6 | `finding-0df8fa627c2e5d36` (major) | `reviewed-state-digest.ps1:312` | `ed9deff26` | `388a2613c` | round 7 |
| 7 | `finding-cfee449e4a05f2cf` (major) | `reviewed-state-digest.ps1:300` | `3346d8b16` | `aba5cbc6f` | round 8 |
| 8 | E152, `finding-cb095654c75dc451` (major) | `HumanAuthorityStore.ps1:3272` | `8de8166d8`, `e2d5274b8` | `330463c20`, `d9d0a256b` | round 10 (still open in round 9) |
| 8 | E153, `finding-ee3563f12f35a484` (major) | `design-analysis-gate.ps1:1205` | `f1ea2195b` | `ec9728134` | round 9 |
| 8 | E154, `finding-1614c3b5cefa8e7f` (major) | `turn-end-store.ps1:142` | `db9f67243` | `2fdccfdf2` | round 9 |
| 8 | E155, `finding-0b6252889e9d4dd0` (major) | `turn-end-store.ps1:532` | `33b1fdeeb` | `cc135f18b` | round 9 |
| 8 | E156, `finding-904cecaf0412e15b` (major) | `shared-governance.ps1:5371` | `fb3cb1707` | `c2ec9db51` | round 9 |
| 9 | E193, `finding-5dd7f89e66c0f497` (major) | `process-tree.ps1:244` | `d330c1356` | `cd42f49f8` | round 10 |
| 9 | E194, `finding-b12e4d0acc8a8b30` (major) | `review-macos-runtime-port.ps1:173` | `d2d4e932c` | `abb80d61f` | round 10 |
| 10 | E210, `finding-aa6e22b543a0c98c` (major) | `shared-governance.ps1:6079` | `f6127994a`, `5289f856d`, `4fe420afd`, `07de99fcf` | `a200137f3`, `287e16937`, `703441d84` | round 13 |
| 10 | E211, `finding-a8fcaa7bca639b53` (major) | `HumanAuthorityStore.ps1:4826` | `451ae1fa3`, `41641d569`, `3bdf1c84c` | `aa9b6b5e4`, `8f2c20e98`, `353b5fb42` | round 13 |
| 10 | E212, `finding-31db007d43b0206d` (major) | `shared-governance.ps1:9372` | `5e71d0765` | `8d7ee84e8` | round 13 |
| 10 | E213, `finding-19c9a53186ac28cb` (major) | `shared-governance.ps1:4218` | `7fa2fc796` | `6495576ec` | round 13 |
| 13 | `finding-3ea8cce38126191d` (major) | `review-campaign-orchestrator.ps1:1694` | `4b6ffcbef` | `aacd58f23` | round 14 |
| 13 | `finding-2370a0ff933d4267` (major) | `review-run-reconciler.ps1:199` | `5ed766a25` | `617f4f0e6` | round 14 |
| 14 | `finding-9b4c3d28f313a987` (major) | `HumanAuthorityStore.ps1:4626` | `6a1322d29`, `d02a3006b`, `94d787467`, `7b7f5d7c3` | `9b444f6bd`, `bc54bf823`, `d61bc2812`, `881a2bca5` | still open in round 15 |
| 14 | `finding-83b48d8d4beb3719` (major) | `review-run-reconciler.ps1:116` | `69a172111` | `fc6583f42` | still open in round 15 |
| 15 | `finding-9b4c3d28f313a987`, still open | `HumanAuthorityStore.ps1:4213` | `120b027fa` | `3b4f8ed68` | still open in round 16 |
| 15 | `finding-83b48d8d4beb3719`, still open | `review-run-reconciler.ps1:116` | `bc7b9d569` | `182abfbe3` | round 16 |
| 15 | `finding-bb754a0a24901bce` (major) | `review-campaign-orchestrator.ps1:2462` | `03658f96a`, `18ffc0f54` | `b14965b69`, `b385e322c`, `39aaa528d` | round 16 |
| 16 | `finding-9b4c3d28f313a987`, still open | `HumanAuthorityStore.ps1:4626` | `a7fd8106d` | `13c01518e` | letter case holds in round 17; still open there in a narrower form |
| 16 | `finding-1bd7f6c402107dac` (minor) | `HumanAuthorityStore.ps1:4218` | `7a69cd349` | `9fe3d52ff` | round 17 read it and raised nothing |
| 16 | found by the crew, no finding id (major, DRIFT-092) | `HumanAuthorityStore.ps1`, `Get-SpecrewStopAnswerShape` | `cda49fcb8`, `5a7f8c7f9` | `b55004d23`, `458d898e6` | holds in round 17 for a stop line followed by ordinary words; the case it misses is `finding-09a99961e075ea9e` |
| 17 | `finding-9b4c3d28f313a987`, still open in a narrower form | `HumanAuthorityStore.ps1:4280` | none | none | deferred to beta45 (DRIFT-093) |
| 17 | `finding-09a99961e075ea9e` (major) | `HumanAuthorityStore.ps1:747` | none | none | deferred to beta45 (DRIFT-094) |

Three defects of the review engine itself were found by these rounds and are not campaign findings:

- **E192**: a long preflight made a finished review unstorable. `5ebc597ab` (red), `fa298a2be` (fix); DRIFT-076.
- **E214**: a complete review with no new findings and a still-open earlier finding was thrown away. `f0ee2afaa` (red),
  `0882a09a5` (fix); reopened, `1466eba52` (red), `e96dacdc5` (fix); DRIFT-084 and DRIFT-087.
- **E215**: a review that ran across a machine sleep was left with no terminal record. `e00c7e64d` (red), `236501d58` (fix);
  DRIFT-087.

**Budget**: the maintainer typed each allowance reset, and the engine recorded them: `reset-caa55ce799df0d64f981`
(11 Dec, 23:30), `reset-4c642d44adcaaa51ee52` (23 Dec, 22:46), `reset-b0bf4697aee52c50caf1` (24 Dec, 11:09) and
`reset-dc066f7e74927214fcfc` (25 Dec, 00:45) and `reset-7f5dbcae8e6aff5a42a6` (25 Dec, 14:46). Rounds 11 and
12 collected no review. The last reset gave two rounds; round 17 used one, and the other was not used.

**The engine**: rounds 6 to 9 ran from the pin at `52d8c3ef1`. The maintainer typed two pin moves, each after a full sweep:
to `6c836ac2c` for rounds 10 and 11, and to `41b99bfc5` for round 12 on.

## How the Review Ended

- Round 17 ran on `32ea6c594` with CI green on that head (Specrew CI 51785826880, Test 51785826895, Cross-Platform
  Validation 51785826874). All 17 lanes of the preflight passed. The round was stored complete and current, with two
  major findings open: one from round 14 in a narrower form, one new.
- The maintainer chose to defer both and release, at about 16:58 local on 25 Dec (relayed by the reviewer session with
  their words and the time; DRIFT-093). The crew raised a deferral stop, and the maintainer typed one deferral line for
  each finding in this session, each naming beta45.
- The engine applied both lines at 17:12 local and wrote one entry for each to `.squad\decisions.md`. With nothing open
  and the files as round 17 read them, it started no further round: "the review of these files has ended clean".
  Nothing was launched or spent, and the second round of the last allowance reset was not used.
- The home hook files hashed the same before and after round 17 and before and after the lines were applied.
- After that, only records changed: this file, the drift log, `CHANGELOG.md`, the beta44 release notes and the two
  ledger entries the engine wrote.

## What This Sign-off Claims, and What It Does Not

- **It claims** every finding of rounds 1 to 16 is fixed behind a test that failed first, and a later round read each
  fix. The table under Rounds 6 to 17 gives the commits.
- **It claims** tasks T001 to T012 are done, as the table below records, and the preflight's 17 lanes pass on
  `32ea6c594`, on which all three workflows passed.
- **It does not claim** round 17's two findings are fixed. Both are open in beta44, deferred to beta45, and listed in the
  release notes' known open issues with what to do.
- **It does not claim** a review of anything after `32ea6c594`. The commits after it change records only.
- **It does not claim** the entries filed for later iterations of 207 in the drift log, or the feature plan's later
  iterations. They are not part of iteration 001.
- **It does not claim** a full release sweep on the final head. That is the CI crew's dry run, before any tag.

## Task Verdicts

| Task | Requirement | Verdict | Notes |
| ---- | ----------- | ------- | ----- |
| T001 | FR-044 | pass | The sealed-iteration test runs on its own fixture feature, is counted by the census and is named in a lane (E02). |
| T002 | FR-027 | pass | Plan commands keep the failed suite's last lines; the four stale labels describe their suites (E03). |
| T003 | FR-045 | pass | The governance command finds the active iteration from the session state; this feature's suites have their lane, measured in the review layout (E04). |
| T004 | FR-013 | pass | The task-progress read writes nothing; an iteration with no ledger reads as "no ledger yet" (E13; round 1's findings fixed). |
| T005 | FR-014, FR-015 | pass | The writer invents no phase; the progress check accepts `plan`; a reserved evidence file name is named as the cause (E13). |
| T006 | FR-002 | pass | The Claude Code hook-command bound is measured and recorded in the host manifest with version, date and margin (E01). |
| T007 | FR-001, FR-003 | pass | A released-form settings file is replayed through the update with a private home; the health check names over-long commands and an unmeasured host version (E01, E32). |
| T008 | FR-004 | pass | The release notes tell Windows projects on Claude Code to update, and what is not a recovery (E01). |
| T009 | FR-005 | pass | After the update the host setting carries the peer-session rule; the health check names a setting without it (E36). |
| T010 | FR-006, FR-007 | pass | The lint step batches under 8,000 characters on relative paths; a launch that cannot start and an over-long path are named (E05). |
| T011 | FR-009 | pass | The lint step returns the files it repaired; the working-tree check exempts those clean before the run and names them (E20). |
| T012 | FR-050 | pass | In preflight-only mode the lint step reports and repairs nothing (E44). |

## Gap Ledger

Both entries are deferred by the maintainer's typed lines at the review stop of 25 Dec. The engine registered each with
its approving human in `.squad\decisions.md`, under the decision ids given.

- **Round 17, `finding-9b4c3d28f313a987`** (major, still open in a narrower form): deferred - beta45; the check that a
  stored review-stop line says what was typed does not see characters that display as nothing. Decision id
  `defer-finding-finding-9b4c3d28f313a987-a043e11d`. DRIFT-093.
- **Round 17, `finding-09a99961e075ea9e`** (major, new): deferred - beta45; in Claude Code a review-stop line with an
  approval line in the same message is dropped without notice. Decision id
  `defer-finding-finding-09a99961e075ea9e-561c2f82`. DRIFT-094.

## Independence

In plain words, this record's independence rests on:

- **The Codex rounds, for the heads they read.** The table under Independent review gives each round's head. Rounds 11
  and 12 collected no review, and round 9's finished review could not be stored.
- **The maintainer's typed lines.** Each allowance reset and both deferrals were typed by the maintainer and recorded by
  the engine from the typed text.
- **Not on the record itself.** The implementing session (Claude, the code writer) wrote this record, so it adds no
  independence of its own.
