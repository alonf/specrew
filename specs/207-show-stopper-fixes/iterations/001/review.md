# Review: Iteration 001

**Schema**: v1
**Reviewed**: 2026-12-07
**Overall Verdict**: needs-rework: round 1's three findings are ruled to be fixed in this iteration; the review campaign continues

This record covers the review campaign of iteration 001 while it runs. It is written after each round, as a
records-only change; the sign-off section is added after the last round.

## Independent review

Campaign `cmp-207-show-stopper-fixes-i001`, reviewer Codex, code writer Claude, on the whole tree at each round's
head, launched from the pinned engine (`52d8c3ef1`). Budget: the feature plan's 3 rounds (grant
`grant-4160102612f15ff3775e`, from the before-implement verdict `auth-565c77dbf…`). Home hook files are hashed before
and after every round.

| Round | Run | Head | Findings | Outcome |
| --- | --- | --- | --- | --- |
| 1, checkpoint after T004 | `run-20261206-223507301-4a950128` | `9486ff6d9` | 2 major, 1 minor | All three to be fixed in this iteration, red first, in the order below (the reviewer session's rulings, 7 Dec) |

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
