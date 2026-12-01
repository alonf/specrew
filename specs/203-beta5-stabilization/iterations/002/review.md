# Review: Iteration 002

**Schema**: v1
**Reviewed**: 2026-12-01
**Overall Verdict**: accepted: T015 to T023, T025, T026 and T028 to T031 pass; T027 moves to the follow-up feature; the sign-off is a partial one, because round 6's one major finding, which fails closed, was deferred by the maintainer to the show-stopper fix feature after 203

This record covers the review campaign of iteration 002, rounds 1 to 6, and the fixes between them. It is written
after the last round and before the review-signoff sync, as a records-only change on the reviewed tree `f4a218411`.

The sign-off is a partial one. The maintainer deferred round 6's one gating finding with their typed line, and the
sign-off gate does not count a defer as an answer on any route that releases (DRIFT-061; the hand-back records it).
So the sign-off goes through `approved for partial review signoff - <reason>`, typed by the maintainer after the
first sync refuses, and then `approved for review-signoff`.

This record has no evidence marker and no derived independent-review block, by the maintainer's decision: "203
iteration 002: the review record stays without the derived block; that one local item is excepted, any other failure
still stops the push" (relayed, about 13:07 local on 2026-11-26). Its independence rests on the campaign record named
below: every round was run by the review engine with Codex as the reviewer, and Claude wrote the code.

## Independent review

Campaign `cmp-203-beta5-stabilization-i002`, reviewer Codex, code writer Claude, on the whole tree at each round's
head, launched from the pinned engine (`da78b600`, then `f0578d86d` from 2026-11-26 00:30 local). Budget: the
feature plan's 4 rounds, then 2 more after the maintainer's typed `approved for allowance reset` (2026-11-23 22:56
local). Home hook files were hashed before and after every round: 0 changed.

| Round | Run | Head | Findings | Outcome |
| --- | --- | --- | --- | --- |
| 1 | `run-20261123-005022241-ca19123a` | | 2 major | Both fixed, each test first (DRIFT-052) |
| 2 | `run-20261123-023134738-abef8e9c` | | 1 major | Fixed test first; its class closed by kind and by named place (DRIFT-052) |
| 3 | `run-20261123-043119068-76e7d09f` | `23a32b6dc` | 2 major, 1 minor | One major and the minor fixed test first; the other major decided by the maintainer as a scope change, fixed in the parts that work, the remainder deferred (DRIFT-053 to DRIFT-055) |
| 4 | `run-20261123-134408010-091a7db2` | `b797c6ab9` | 2 major, 1 minor | All fixed test first (DRIFT-056) |
| 5, verification | `run-20261124-001634923-89bd2f3a` | `f0578d86d` | 1 minor | Round 4's majors resolved; the minor moved to the follow-up feature (DRIFT-057) |
| 6, last | `run-20261130-174204521-e5052b4d` | `f4a218411` | 1 major, 1 minor | Both deferred by the maintainer: the major to the show-stopper fix feature after 203, the minor to the follow-up feature (DRIFT-061) |

Two launches failed in their preflight and used no round: round 1's first (`run-20261122-231259995-e86323e5`,
DRIFT-052) and round 6's first (`run-20261126-111015607-230b650c`, 4,759 s, DRIFT-061). Neither failure can be read
from the record; the hand-back keeps that.

Between rounds 5 and 6, fix 5 (`31f0a7aa4`, test first, DRIFT-059) made the capture's outcome come from the record,
not from the writer's return, after a Codex hook said "Verdict captured" with nothing recorded; `f49b3bf51` pinned its
boundary with the by-design second capture (DRIFT-060). Round 6 reviewed both.

## Round 6

Run `run-20261130-174204521-e5052b4d`, launched at 19:42 local on 2026-11-30 from the pin `f0578d86d`, on
`f4a218411`. The preflight passed in 1,855 s and the run ended at 2,238.6 s: completion complete, currentness current,
verdict findings, 2 of 2 rounds used. Home hook files: 0 changed.

| ID | Location | Finding | Fail mode | Placement |
| --- | --- | --- | --- | --- |
| `finding-15dd36faa8e90cb6` (major) | `HumanAuthorityStore.ps1:2135` | A review-stop answer the prompt hook missed is reserved by the recovery path, then lost without a report when the stop-answer writer fails: T021's fallback reaches only the earlier reservation-failure branch | Closed: nothing is saved and nothing is said | Deferred by the maintainer to the show-stopper fix feature after 203 |
| `finding-feabee023d9ebef3` (minor) | `HandoverStore.ps1:939` | For the alias `approved for review`, a `verdict-not-recorded` refusal returns before its disclosure, so the human gets no retype line | Closed: nothing is recorded; the explanation is missing | Deferred by the maintainer to the follow-up feature |

Both were read against the code and are real. Neither allows an act: each loses or fails to explain a refusal. The
maintainer typed `defer finding finding-15dd36faa8e90cb6 to the show-stopper fix feature after 203` at 21:13:25 local
on 2026-11-30; it was spent into `disp-62563c70e24653372a0a`.

## What This Sign-off Claims, and What It Does Not

- **It claims** every finding of rounds 1 to 5 is fixed behind a test committed red first, or moved by the
  maintainer's words in the Gap Ledger; that fix 5 and its pinning tests were reviewed by round 6; and that the full
  sweep of `f4a218411` (21:15 to 22:10 local on 2026-11-30) passed 339 of 339 suites and all eleven lanes, with the
  home hook files unchanged.
- **It claims** the live hooks run the reviewed code. The pin moved from `f0578d86d` to `f4a218411` at 22:57 local on
  2026-11-30, on the maintainer's typed `advance the pin`, after that sweep (DRIFT-062).
- **It claims** the capture walk (T028) recorded the typed verdict once, refused the quoted and pasted phrases, and
  recorded nothing for the repeated phrase, with the real project untouched, on Copilot and on Codex alike
  (DRIFT-062).
- **It does not claim** `finding-15dd36faa8e90cb6` or `finding-feabee023d9ebef3` is fixed.
- **It does not claim** the live `stop the review here` check (T027) was made; the maintainer moved it to the
  follow-up feature.
- **It does not claim** the hook launcher was redeployed (T025's launcher half; DRIFT-041 and the hardening row).

## Task Verdicts

| Task | Requirement | Verdict | Notes |
| ---- | ----------- | ------- | ----- |
| T015 | Gap Ledger: B5F-051 site 13 | pass | `co-review-service` 7 of 7; the per-suite limit in CI (DRIFT-025). |
| T016 | the rerun rule, 2026-11-16 02:56 | pass | HookRenderDedupe I3a and I4b without the wall clock. |
| T017 | the rerun exception | pass | The invoker waits for both reads after exit. |
| T018 | FR-007, FR-043 | pass | `review-budget-loop`, the second top-up fixture. |
| T019 | Gap Ledger: B5F-077 | pass | The tracked link removed and ignored. |
| T020 | FR-019, FR-022 | pass | Round E's `finding-cf1fe81e0398f883`; rounds 1 and 3's lookup findings fixed (DRIFT-052, DRIFT-053). |
| T021 | FR-026, FR-027 | pass | Round E's `finding-a537d3f72672e5f5` on the reservation-failure branch; round 6's `finding-15dd36faa8e90cb6` on the later branches is deferred (Gap Ledger). |
| T022 | FR-005, FR-006, FR-011; B5F-087 | pass | The records-only gate, the one-approval review end; the coverage statement deferred (DRIFT-032). |
| T023 | Gap Ledger: B5F-050, B5F-059, B5F-083 | pass | 206's T034 rule; the sync and check sequence test. |
| T025 | Gap Ledger: DRIFT-073; FR-027 | pass | The navigator reorder; stores load once per provider; one process deferred (B5F-092). The launcher half not redeployed. |
| T026 | Gap Ledger: DRIFT-087 | pass | Measured, no limit moved (DRIFT-023 to DRIFT-026). |
| T027 | FR-045, FR-011 | deferred | The live `stop the review here`: to the follow-up feature, the maintainer's "203 T027: check it live in the follow-up feature" (relayed, about 13:07 local on 2026-11-26); decision f203-i002-gap-ledger-deferrals. |
| T028 | FR-042, FR-045 | pass | Copilot: walked 2026-12-01 01:14 to 02:17 local in the scratch copy `cop`; Codex: 10:26 to 10:41 local in `cdx`. Each recorded the typed verdict once and nothing from the quoted, pasted or repeated phrase (DRIFT-062). |
| T029 | TG-003 | pass | The spec amendment, applied with the plan. |
| T030 | `f203-i002-merge-main-before-review` | pass | Main merged in before the campaign; the full sweep (DRIFT-051). |
| T031 | B5F-093 | pass | The feature-aware boundary sync reader. |

## Gap Ledger

- Deferred to the show-stopper fix feature after 203: round 6's `finding-15dd36faa8e90cb6`, a review-stop answer lost after a successful recovery reservation gets no report (DRIFT-061); the maintainer's typed defer, 2026-11-30 21:13:25 local (.squad\decisions.md, f203-i002-gap-ledger-deferrals).
- Deferred to the follow-up feature: round 6's `finding-feabee023d9ebef3`, no retype line for the alias spelling after `verdict-not-recorded` (DRIFT-061); the maintainer's "yes, move it to the follow-up feature", relayed, 11:18 local on 2026-12-01 (.squad\decisions.md, f203-i002-gap-ledger-deferrals).
- Deferred to the follow-up feature: round 5's `finding-2f9ca15060fe18b2`, the partial-landing failure message (DRIFT-057); the maintainer's "203 minor finding 2f9ca150: move it to the follow-up feature", relayed, about 13:07 local on 2026-11-26 (.squad\decisions.md, f203-i002-gap-ledger-deferrals).
- Deferred to bug bash 2: round 3's `finding-9cc1155f2c83f5f7`, the host-tool-folder remainder (DRIFT-055, DRIFT-056); the maintainer's typed defer, 2026-11-23 20:04:56 local (.squad\decisions.md, f203-i002-gap-ledger-deferrals).
- Deferred to the follow-up feature: T027, the live `stop the review here` owed from T014; the maintainer's "203 T027: check it live in the follow-up feature", relayed, about 13:07 local on 2026-11-26 (.squad\decisions.md, f203-i002-gap-ledger-deferrals).
- Deferred to the follow-up feature by the plan: T024 (B5F-075), B5F-076, B5F-073, B5F-072, the rest of B5F-051's census, B5F-080 and B5F-092; the maintainer's decisions cited in plan.md, Notes, Moved out (.squad\decisions.md, f203-i002-gap-ledger-deferrals).

## Notes

- The parked hand-back entries (DRIFT-057 to DRIFT-063) land after the sign-off, in the hand-back note.
- DRIFT-063 records a partial-sign-off line typed before the first sync, which was recorded against iteration 001's
  request of 2026-11-15; iteration 002's sign-off is not affected by it.
