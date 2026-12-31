# Quality Evidence: Iteration 003

**Profile Ref**: `quality-profile.custom-composition.v1`
**Preset Refs**: none (no preset matched this repository's stack; the feature plan's Phase 1 Quality Planning)
**Findings Ref**: `specs/207-show-stopper-fixes/iterations/003/quality/mechanical-findings.json`
**Reviewed By**: Reviewer (pending)
**Reviewed At**: 2026-12-30T22:42:36Z

## Gate Matrix

| Gate | Requirement | Evidence Source | Status | Exception |
| --- | --- | --- | --- | --- |
| `dead-field` | mechanical quality bar, unused-state hygiene | `specs/207-show-stopper-fixes/iterations/003/quality/mechanical-findings.json` | `planned` | `—` |
| `anti-pattern` | mechanical quality bar, deterministic anti-pattern scan | `specs/207-show-stopper-fixes/iterations/003/quality/mechanical-findings.json` | `planned` | `—` |
| `test-integrity` | mechanical quality bar, assertion-driven tests | `specs/207-show-stopper-fixes/iterations/003/quality/mechanical-findings.json` | `planned` | `—` |
| `stack-tooling-evidence` | stack tooling evidence | `specs/207-show-stopper-fixes/iterations/003/quality/quality-evidence.md` | `planned` | `—` |
| `quality-lens-review` | quality-lens review | `specs/207-show-stopper-fixes/iterations/003/quality/quality-evidence.md` | `planned` | `—` |

## Measurements Owed by This Iteration

- **T001**: the two files of the split hardening test and the boundary-discipline test timed with the switch,
  each against its own limit in the release check.
- **T002**: each new lane measured once in the review layout, and its limit sized from that run.

They are recorded here when measured.

- **T001, measured on 2026-12-31 on the crew's machine, on the committed tree at `9b819d616`, one suite at a time**:
  `tests/integration/validator-hardening-iteration2-approval-reuse.ps1` 409.9 seconds against its limit of 2400;
  `tests/integration/validator-hardening-iteration2-over-claim.ps1` 400.3 seconds against its limit of 2400;
  `tests/integration/substantive-interaction-model-boundary-discipline-test.ps1` 17.9 seconds against the release
  check's general limit. All three green. A CI runner is slower than this machine, and the release check runs four
  files at once, so these figures are not what the release check will see; the two limits were sized for that by
  the CI speed crew's estimate.
- **T002, measured on 2026-12-31 in the review layout on `87c7ea34a`, each lane once, one after the other**:
  `f203-i001-t008-suites` exit 0 in 392 seconds, limit 810; `f203-i001-t008-suites-b` exit 0 in 426 seconds, limit
  870; `f203-i001-t008-suites-c` exit 0 in 226 seconds, limit 480. Each limit is twice the measured time, rounded up
  to the next 30 seconds. The three together took 1044 seconds; the one lane they replace took 1152 to 1268 seconds
  in its four recorded runs under a limit of 1500.
- **T003, run on 2026-12-31 at the fix commit `dcd616086`** (the red test is `54a7fad2b`): the two suites with the
  new cases, 16 of 16 and 23 of 23 (before the fix 13 and 3, 22 and 1); the same two on Linux in WSL, 16 of 16 and
  23 of 23; 33 more neighbour and structural suites one at a time on the committed tree, all green; the three
  lifecycle walk lanes in the review layout, exit 0 in 1066, 882 and 965 seconds while other runs loaded the
  machine. The whole-repository run of the check with `-IncludeClosed` in a clean clone: 150 iterations, 124 pass
  and 26 fail, the same iterations with the same messages before the fix (1282 seconds) and after it (1275). The
  same run in the project, where the review store is: 4902 seconds, 9 pass and 141 fail, 139 of them with the
  message that the active campaign has no completed result; DRIFT-009 says why that is not this fix.
- **T004, run on 2026-12-31**: the first of the four commits (`090f7672d`) on its own commit, 48 checks pass and
  5 fail, the five it was written to show; at the tip (`fdefcd0f7`) the three test files pass with 56, 34 and 37
  checks, and the structural set passes. In the review layout at the tip, each lane alone, one after the other:
  `f207-i002-suites` exit 0 in 448 seconds of 720; `f207-i002-suites-b` 313 of 570; `f207-i002-suites-c` 197 of
  370; `f207-i002-walk` 767 of 1500; `f207-i002-walk-older` 577 of 1500; `f207-i002-walk-moved` 601 of 1320.
- **T005, run on 2026-12-31**: `tests/unit/review-end-one-approval.Tests.ps1` on the test commit (`366925a01`), 48
  cases pass and 4 fail, the four it was written to show; on the fix (`6e89edda3`) 52 of 52, with fourteen
  neighbouring suites and the structural set. In the review layout at the fix, each lane alone, one after the
  other: `f203-i001-suites`, which holds the suite and its ten new cases, exit 0 in 868 seconds of 1620;
  `f207-i002-suites-b` 311 of 570; `f207-i002-suites-c` 195 of 370; `f207-i002-walk` 765 of 1500;
  `f207-i002-walk-older` 579 of 1500; `f207-i002-walk-moved` 597 of 1320.
- **T020, run on 2026-12-31**: `tests/unit/review-stop-answers-launcher.Tests.ps1` on the test commit
  (`4b37bf943`), 12 cases pass and 1 fails, the one it was written to show; on the fix (`a11e1c032`) 13 of 13,
  with twelve neighbouring suites and the structural set. In the review layout at the fix, each lane alone, one
  after the other: `f203-i001-t008-suites-b`, which holds the suite and its four new cases, exit 0 in 559
  seconds of 870; `f207-i002-suites` 498 of 720; `f207-i002-suites-b` 352 of 570; `f207-i002-suites-c`
  227 of 370; `f207-i002-walk` 877 of 1500; `f207-i002-walk-older` 781 of 1500;
  `f207-i002-walk-moved` 652 of 1320.
- **T022, run on 2026-12-31**: `tests/integration/skipped-provider-marker.tests.ps1` on the test commit
  (`04b960f8a`), 12 assertions pass and 15 fail, of the 16 the task added (the sixteenth holds what must not
  change, and passed); on the fix (`dc0cebe66`) 27 of 27, with twenty-six neighbouring suites that drive the hook
  dispatcher and the structural set, 42 green of 42. In the review layout at the fix, each lane alone, one after
  the other, with a redirected home: `f207-i001-turns`, which holds the suite, exit 0 in 719 seconds of 1260;
  `f203-i001-carried` 267 of 570; `f203-i001-t008-suites-c` 301 of 480; `f203-i001-suites` 922 of
  1620. The last three hold the suites that run the hook deployer, which are not run outside a redirected home.
