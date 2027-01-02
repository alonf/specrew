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
- **T023, run on 2026-12-31**, four parts, each red first, the counts taken on the same changes as commits in the
  crew's scratch clone with a temporary home. Part 1, the deployed command carries the visible field:
  `tests/integration/stopblock-deployed-binding.tests.ps1` 8 red of 42 on `ebaac32de`, 42 of 42 on
  `40b4ca68d`. Part 2, the sentence at the message: 53 red of 259 on `8ceada80a`
  (`tests/unit/item-deferral-real-order.tests.ps1` 42 of 84, `tests/unit/not-recorded-report.Tests.ps1` 9 of 30,
  `tests/unit/review-stop-answers.Tests.ps1` 2 of 145); all green on `0cdf62a3d`. Part 3, a line that was
  written does not stop the turn's end: 15 red of 139 on `9105de2ec` (9 of 49 and 6 of 90); 49 of 49 and 90 of
  90 on `9aa5fc1d9`. Part 4, a line that recorded nothing and first arises at the turn's end still stops it on a
  host that shows it: 5 red of 110 on `9fdc6a1f4` (2 of 52 and 3 of 58); 52 of 52 and 58 of 58 on
  `a58212464`, with the stop-answers suite 145 of 145. A test-only commit (`4d5f50c02`) corrects the lifecycle
  walk's plan stop and adds the deployed-command case for a line refused at a message; the walk passed 172 of 172
  with it. On the committed tree at `a58212464`: the structural set 16 of 16 and six suites that drive the
  dispatcher, 22 green of 22. In the review layout at that commit, each lane alone,
  one after the other, with a redirected home, all exit 0: the three lifecycle lanes `f207-i002-walk` 777 seconds
  of 1500, `f207-i002-walk-older` 592 of 1500 and `f207-i002-walk-moved` 609 of 1320; then `f203-i001-suites`
  936 of 1620, `f203-i001-carried` 257 of 570, `f207-i001-turns` 652 of 1260, `f207-i001-suites` 416 of 1200,
  `f203-i001-t008-suites-b` 540 of 870, `f207-i002-suites` 470 of 720 and `f203-i002-capture-line` 178 of 600.
  The home hook files were hashed before and after every run: unchanged. Not run locally: the five suites that
  start real host programs, the public review command's suite, and any Codex run.
- **T027, run on 2026-12-31 and in the first hour of 2027-01-01**, five parts, each red first, every run with a
  temporary home. Parts 1 and 2 were counted in the crew's scratch clone on the same changes as commits, parts 3
  to 5 on the commits themselves. Part 1, the look-up rule: `tests/unit/cited-turn-proof.tests.ps1` 1 red of 73
  on `a7e2a6ba9`; 73 of 73 on `990637ce7`, with `tests/unit/item-deferral-real-order.tests.ps1` 90 of 90. Part
  2, the message's own step does not land the capture it has just made: 4 red of 78 and 4 red of 97 in those two
  suites on `04466d163`; 78 of 78 and 97 of 97 on `9f7747e40`. The neighbour run on `9f7747e40` was red in one
  suite, `tests/unit/authorization-consumers.Tests.ps1`, 3 of 65; the other 19 neighbours and the structural
  set were green. Part 3, the cited message before a record found through the message ID: the proof suite 2 red
  of 82 on `d78498ad0`; 82 of 82 on `55b08a9bc`, with the consumers suite still red in 2 of 65. Part 4, the
  stored proof's version: 2 red of 85 on `5e89b770b`; 85 of 85 on `e8c333617`, with
  `tests/unit/cited-typed-act-proof.tests.ps1` 73 of 73. Part 5, the rule applies only to the prompt step's own
  row, with the guard: 2 red of 94 on `4b0dca8b8`; 94 of 94 on `7c5bd3d9c`, and the consumers suite 65 of 65
  with no change to it. The guard was tried on a scratch branch with the id added to a third call: 1 red of 94.
  On the committed tree at `7c5bd3d9c`: the 20 neighbours, four more suites whose conversations are longer than
  the tail (`tests/unit/review-launch-verdict-sender.Tests.ps1`,
  `tests/integration/workshop-typed-turn-authority.tests.ps1`, `tests/unit/review-launch-legacy-grant.tests.ps1`
  and `tests/unit/hook-transcript-tail.tests.ps1`) and the structural set, 40 green of 40. On `684aca539`, a
  comment-only commit: the proof suite and the structural set, 17 green of 17. In the review layout at
  `684aca539`, each lane alone, one after the other, with a redirected home, all exit 0: `f207-i002-walk` 507
  seconds of 1500, `f207-i002-walk-older` 477 of 1500 and `f207-i002-walk-moved` 511 of 1320. The home hook
  files were hashed before and after every run: unchanged. Not run locally: the five suites that start real
  host programs, the public review command's suite, and any Codex run.
- **T025, T026 and T024's first part, run on 2027-01-01**, each part red first, every run with a temporary
  home. The red and green counts are of `tests/unit/cited-turn-proof.tests.ps1`, taken in the crew's scratch
  clone on the same changes as commits; the text of the two changed files was compared with the project's
  commits each time. T025, the line rule and the chain: 23 red of 145 on `51e4f1c26`, 27 red of 159 on
  `3c4f9671b`, 14 red left on `bfb8991ba`, 159 of 159 on `1587e7fd9`. T025, read once in a process: 2 red of
  165 on `b2e72a542`; 165 of 165 on `1d04aad60`. T026: 3 red of 176 on `453aa32ed`; 176 of 176 on
  `2cb5f6993`. T024's first part: 4 red of 183 on `7268f37dd`; 183 of 183 on `04809562e`. With each green
  count, `tests/unit/cited-typed-act-proof.tests.ps1` 73 of 73, `tests/unit/authorization-consumers.Tests.ps1`
  65 of 65 and `tests/unit/authorization-sender.tests.ps1` 37 of 37. The 24 neighbour suites of the authority
  store, in the scratch clone on the same changes as `1587e7fd9`, `1d04aad60`, `2cb5f6993` and `04809562e`:
  24 green of 24 each time. On the project's committed tree at `1587e7fd9`, at `1d04aad60` and at `2cb5f6993`:
  the proof suite and the 16 suites of the structural set, 17 green of 17 each time. In the scratch clone one
  structural suite was red in 1 of 97 for two old probe files on that clone's disk (DRIFT-019). The timings
  are in DRIFT-019; they were taken in the scratch area on a built file, one run each. The home hook files
  were hashed before and after every run: unchanged. On the project's committed tree at `c9450df85`, the commit
  of these records with all of the code above: the 24 neighbours and the structural set, 40 green of 40. In the
  review layout at `c9450df85`, one lane after the other, with a redirected home, all exit 0: `f207-i002-walk`
  518 seconds of 1500, `f207-i002-walk-older` 486 of 1500 and `f207-i002-walk-moved` 498 of 1320; the home hook
  files unchanged. Not run locally: the five suites that start real host programs, the public review command's
  suite, and any Codex run.
- **T030, run on 2027-01-01**, red first, every run with a temporary home. In the crew's scratch clone on the
  same changes as commits, the text of every changed file compared with the project's commits:
  `tests/integration/skipped-provider-marker.tests.ps1` 2 red of 36 on the changes of `bbdc70ae4` (a stopped
  provider's marker does not reach the host; the provider's marker is line 3 of 3) and 36 of 36 on those of
  `436eb1514`; `tests/unit/authorization-sender.Tests.ps1`, which holds the queued line's case, 38 of 38 before
  and after. With the green count, seven neighbours green: `tests/bootstrap/DispatcherLargeStdout.Tests.ps1`,
  `tests/integration/dispatcher-stop-block.tests.ps1`, `tests/integration/hook-budget-workshop-record.tests.ps1`,
  `tests/unit/hook-output-journal.tests.ps1`, `tests/unit/twin-copy-parity.tests.ps1`,
  `tests/bootstrap/ProviderMirrorParity.Tests.ps1` and `tests/unit/deployed-extension-integrity.tests.ps1`. An
  earlier form of the fix, before the wait had its name and before the queued line's case, had 34 hook and
  handover suites and the 24 neighbours of the authority store green in the scratch clone, 58 of 58. On the
  project's committed tree at `436eb1514`: those 58 and the 16 suites of the structural set, 74 green of 74. In
  the review layout at `436eb1514`, one lane after the other, with a redirected home, all exit 0:
  `f207-i002-walk` 526 seconds of 1500, `f207-i002-walk-older` 484 of 1500 and `f207-i002-walk-moved` 468 of
  1320. The home hook files were hashed before and after every run: unchanged. Not run locally: the five suites
  that start real host programs, the public review command's suite, and any Codex run. The Linux subset, since
  the dispatcher's rule for the marker strips a carriage return: in WSL, in a fresh copy of `436eb1514` with its
  own home, the marker suite 36 of 36 and the sender suite 38 of 38.
- **T028, run on 2027-01-01**, red first, every run with a temporary home. In the crew's scratch clone on the
  same changes as commits, the text of each changed file compared with the project's commits:
  `tests/unit/item-deferral-real-order.tests.ps1` 15 red of 115 on the changes of `c42cf8993` and 115 of 115 on
  those of `79e902540`. There too, on the fix: the 34 hook and handover suites, the 24 neighbours of the
  authority store and the 16 suites of the structural set, 74 of 74; one of them,
  `tests/unit/every-suite-is-named-by-a-lane.tests.ps1`, was red on the run and green on a second, because two
  untracked probe files of the crew's were lying in the scratch clone and it counts files on disk; the project
  does not hold them. On the project's committed tree at `79e902540`: those 74, green of 74. On `db419cace`, which adds a comment to one case: the suite 115 of 115 and the census suite 99 of 99. In the review
  layout at `db419cace`, one lane after the other, with a redirected home, all exit 0: `f207-i002-walk` 510 seconds of 1500, `f207-i002-walk-older` 487 of 1500 and `f207-i002-walk-moved` 496 of 1320. The home hook
  files were hashed before and after every run: unchanged. The read that the slice cannot interrupt, measured
  alone, one run each: 0.31 seconds for 76.2 MB and 1.23 seconds for 518.8 MB; a single very large line was not
  measured. Not run locally: the five suites that start real host programs, the public review command's suite,
  and any Codex run. The Linux subset, since the new case starts a process of its own: in WSL, in a fresh copy
  of `db419cace` with its own home, the suite exit 0 with no failing line (there it runs its cases in two forced
  time zones, as it did before this task). In the hours of this task no turn end of the crew's session was judged
  by the turn-end check (DRIFT-023).
- **The repeated note of T028 (DRIFT-024) and T029, run on 2027-01-01**, red first, every run with a temporary
  home. In the crew's scratch clone on the same changes as commits, the text of each changed file compared with
  the project's commits. The note: `tests/unit/not-recorded-report.Tests.ps1` 3 red of 65 and
  `tests/unit/item-deferral-real-order.tests.ps1` 1 red of 115 on the changes of `7b1ddd97d`; 65 of 65 and 115
  of 115 on those of `ce82d9471`. T029: 8 red of 126 and 1 red of 65 on the changes of `1b9299ca0`; 126 of 126
  and 65 of 65 on those of `d189cfc1a`. There too, on the last: the 34 hook and handover suites, the 24
  neighbours of the authority store, the 16 suites of the structural set and
  `tests/integration/timestamp-read.tests.ps1`, which calls the dispatcher's delivery test, 75 of 75. On the
  project's committed tree at `d189cfc1a`: those 75, green of 75. In the review layout at `d189cfc1a`, one lane after the
  other, with a redirected home, all exit 0: `f207-i002-walk` 515 seconds of 1500, `f207-i002-walk-older` 486 of 1500 and `f207-i002-walk-moved` 496 of 1320. The home hook files were hashed before and after every
  run: unchanged. The Linux subset, since the census reads two product files by path: in WSL, in a fresh copy of
  `d189cfc1a` with its own home, `tests/unit/not-recorded-report.Tests.ps1` 65 of 65 and
  `tests/unit/item-deferral-real-order.tests.ps1` exit 0 with no failing line. Not run locally: the five suites
  that start real host programs, the public review command's suite, and any Codex run. An earlier form of T029,
  with its sentence in double quotes, was green in the scratch clone and was not landed. In the hours of this
  work no turn end of the crew's session was judged by the turn-end check (DRIFT-023).
- **T032, run on 2027-01-01**, red first, every run with a temporary home, on the project's committed tree.
  `tests/integration/workshop-candidates-name-the-created-feature.tests.ps1` 5 red of 65 at `8c0cf0f82` and 65 of
  65 at `b08bee1d7`; `tests/integration/conformance-detection.tests.ps1` exit 0 with no failing line before and
  after, its new case 16a5 among them. On the project's committed tree at `b08bee1d7`: 87 neighbours, the hook and handover suites, those of the
  authority store, the structural set and the workshop, conformance and design-gate suites, 87 green of 87. The
  first 81 ran on the machine's own PATH, so a session start in one of them may have started a real host program
  for its version at most; the last six and the lanes ran with no host program on the PATH. In the review
  layout at `b08bee1d7`, the three lanes side by side, with a redirected home, all exit 0: `f207-i002-walk` 869
  seconds of 1500, `f207-i002-walk-older` 804 of 1500 and `f207-i002-walk-moved` 817 of 1320; one after the
  other they had taken about 500 each. The home hook files were hashed before and after every
  run: unchanged. Not run locally: the five suites that start real host programs, the public review command's
  suite, and any Codex run. No Linux run: the change holds no path, launch or line-ending rule of its own.
- **T031, run on 2027-01-01**, red first. `tests/integration/update-replaces-released-hooks.tests.ps1` 45 red of 122
  at `82afd163a` and 122 of 122 at `28f9d2707`. On the project's committed tree at `28f9d2707`: 95 neighbours, those
  of T032 and the suites that name the dispatcher or the hook-health module, 95 green of 95, and the same in a
  scratch clone before. In the review layout at the same commit, the three lanes side by side, all exit 0:
  `f207-i002-walk` 933 seconds of 1500, `f207-i002-walk-older` 873 of 1500 and `f207-i002-walk-moved` 885 of 1320.
  Every one of these runs had a temporary home and no host program on its PATH; the home hook files were hashed
  before and after: unchanged. The five suites that start real host programs are not run on the development machine;
  they ran once under WSL at `28f9d2707`, with no host program resolved, and all five were green, with two
  cases skipped there by their own rule. Not run: the public review command's suite, and any Codex run.
- **T033, run on 2027-01-01**, red first. At `0979144e0`, 19 red of 124 in
  `tests/integration/specify-workshop-evidence.tests.ps1` and 1 red of 68 in
  `tests/unit/authorization-consumers.Tests.ps1`; at `f9a9ce320`, 124 of 124 and 68 of 68. With the guard that
  one typed message answers one question switched off, in a scratch clone, exactly its three cases fail. On the
  project's committed tree at `f9a9ce320`: 126 neighbours, 126 green of 126. In the review layout at the same commit,
  the three lanes side by side, all exit 0: `f207-i002-walk` 880 seconds of 1500, `f207-i002-walk-older` 818 of 1500
  and `f207-i002-walk-moved` 831 of 1320. Every one of these runs had a temporary home and no host program on its
  PATH; the home hook files were hashed before and after: unchanged. Not run: the five suites that start real host
  programs, `tests/integration/lifecycle-boundary-sync.tests.ps1` and
  `tests/integration/review-launch-stale-step-record.tests.ps1`, which are left to CI, the public review command's
  suite, and any Codex run.
- **T024's second part, run on 2027-01-01**, red first. At `fc6e63fa9`, 3 red of 24 in
  `tests/unit/coverage-is-a-decision.tests.ps1`; at `6d95bb703`, 24 of 24. On the project's committed tree at
  `6d95bb703`: 72 neighbours, 72 green of 72. In the review layout at the same commit, the three lanes, all exit 0:
  `f207-i002-walk` 853 seconds of 1500, `f207-i002-walk-older` 757 of 1500 and `f207-i002-walk-moved` 803 of 1320.
  Two of the lanes first stopped before they ran anything, because three runs started in the same second took the
  same folder name; the runner's folder names now carry its process id. Every run had a temporary home and no host
  program on its PATH; the home hook files were hashed before and after: unchanged. Not run: what T033's entry
  names.
- **T006 to T017, landed together on 2027-01-01** as 27 commits up to `c6823f5fd`, each pair red first and green at its
  fix; the red counts are in the test commits' subjects. In T014's test commit the sign-off suite stops at the first
  missing item and counts nothing more.
  - **The full neighbour run** on the project's committed tree at `c6823f5fd`: 249 suites, 244 green, 2626 seconds. The
    five red: `review-flag-whitelist-parity` and `advisory-names-the-humans-act` (T013) and
    `records-only-delta-survives-its-own-round` (T012), fixed in `025301eb7`, `d9150ae29` and `1d2ff3ba4`; and two that
    are red on `bbc8ffe0a`, the head before the landing, as well: `start-recovery-flow`, the known item E67, and
    `boundary-authorization-prompt-truth`, which on this machine is red on the released beta45 too. The cause of the
    last one was found on the same day: this crew's runs keep every host program off the PATH, and that removed `uv`
    and `specify` from it as well, so the fixture's init ended early. The run that shows it green with only those two put back is the
    final full run, still to come.
  - **After the three fixes**, at `1d2ff3ba4`: the 36 suites that touch what they changed, 36 green of 36.
  - **In the review layout** at `1d2ff3ba4`, all exit 0: `f207-i002-walk` 707 seconds of 1500, `f207-i002-walk-older` 656
    of 1500, `f207-i002-walk-moved` 656 of 1320. Before the three fixes, on the landing's tree: the new lane
    `f207-i003-suites` 357 of 720, `f207-i002-suites-b` 370 of 570, `f203-i001-t008-suites` 196 of 810.
  - **On Linux** (WSL, a clean copy of `1d2ff3ba4`, Linux-only PATH): the four new suites, `review-loop-stops`,
    `retro-reads-signoff-listing`, `signoff-after-typed-deferrals` and `review-flag-whitelist-parity` green.
    `plan-sync-target-iteration` has 2 red of 46, the same two as on `bbc8ffe0a`: PowerShell 7.4.6 cuts the error's line,
    so the case does not find its sentence; the sync is refused, as it must be.
  - Every run had a temporary home and no host program on its PATH; the home hook files were hashed before and after:
    unchanged. Not run: what T033's entry names.
- **The repair of the two red workflows, run on 2027-01-01** (DRIFT-031), red first. At `953591240` on Windows, 4 red of 40
  in `review-recorded-fixes` and 1 of 51 in `review-earlier-findings`. On Linux, with the product code of `47217458e`,
  `campaign-pause-core` had the 12 red of CI.
  - **On Windows**: at `ff30e63b0`, the fix before its last line changed, 116 suites, 115 green; the one red,
    `git-path-reads-sweep`, asked for that line. At `1ae230a5f`: that suite and the 6 that reach the line, 7 green of 7.
  - **In the review layout** at `ff30e63b0`, all exit 0: `f207-i002-walk` 648 seconds of 1500, `f207-i002-walk-older`
    596 of 1500, `f207-i002-walk-moved` 601 of 1320, `f207-i003-suites` 413 of 720, `f207-i002-suites-b` 457 of 570.
    They were not repeated for the one line, by the reviewer session's word; the final full run comes before the round.
  - **On Linux** (WSL, a clean copy, no host program): 232 suites, chosen by reading which
    suites of the two workflows name a changed file or a script that leads to one. The 75 nearest, at the fix before
    its last line changed: 73 green. The other 157 at `1ae230a5f`: 150 green. The nine red have the same message on
    `bbc8ffe0a`: six name a tool that is not on this Linux (`uv`, `npm` or markdownlint), one a switch of a newer
    PowerShell, one starts command files made for Windows, and for one, `brownfield-conflict-handling`, the cause was
    not looked for.
  - **Governance** in a clean copy of `1ae230a5f`, every iteration, nothing from the cache: exit 0, 13 passed.
  - Every Windows run had a temporary home and no host program on its PATH; the home hook files were hashed before and
    after: unchanged. Not run on Windows: what T033's entry names.
- **CI on `1ae230a5f`, the repair of the two red workflows**: all three workflows green at the first attempt, 2027-01-02.
- **T034, run on 2027-01-02** (DRIFT-033), red first. At `37aebceb6`, 9 red of 66 in `plan-sync-target-iteration` and 2 of 41
  in `crossing-mirrors`; at `6e9b78b11` all green. For the two texts, at `20ae10b58`: 6 red of 71, 1 of 42, and the
  refusal case of `design-analysis-gate`; at `cdbe20977` all green. The last code commit is `8b804bad7`.
  - **On Windows**: 160 suites at `6e9b78b11`, 157 green; then, at `e2c340762`, the 73 that reach the changed texts or
    guard the structure and CI, 71 green. The reds have three causes, none of them this change.
    `boundary-authorization-prompt-truth` needs `uv` and `specify`, which these runs leave out; with only those two
    added it is green at `e2c340762`. `start-recovery-flow` is red in the one case the release notes name as a known
    issue, and the same on `e4a3a0846`. `closeout-gate-git-warnings` was red in the first run only, because that run
    switched git's long paths on.
  - **In the review layout** at `e2c340762`, beside other suites, all exit 0: `f207-i002-walk` 951 seconds of 1500,
    `f207-i002-walk-older` 896 of 1500, `f207-i002-walk-moved` 904 of 1320, `f207-i003-suites` 404 of 720,
    `f207-i002-suites-b` 470 of 570.
  - **On Linux** (WSL, a clean copy of `e2c340762`, no host program): 227 suites, 217 green, `plan-sync-target-iteration`
    among them, whose two reds are gone. Nine reds are those named above for `1ae230a5f`. The tenth,
    `journal-fault-injection`, was red in case (e) only, one wait for the lock longer than its second while ten suites ran
    at once; no line was lost, and alone it is green.
  - **Governance** in a clean copy of `e2c340762`, every iteration, nothing from the cache: exit 0. The stale-state
    probe: nothing late, nothing stale.
  - Every Windows run had a temporary home and no host program on its PATH; the home hook files were hashed before and
    after: unchanged. Not run on Windows: what T033's entry names.
- **CI on `a00edbf36`, T034 and the four suites that joined the sharded registry**: all three workflows green at the first
  attempt, 2027-01-02. The four suites took 305, 191, 75 and 5 seconds there, 575 together against the 590 estimated;
  the longest shard ran 749 seconds of the step's 1800. The measured seconds stand in place of the estimates.
- **T018, the walks on a real host, 2027-01-02 on a pack of `a00edbf36`**: `fix-after-round` twelve turns and
  `carried-fix-is-resolved` fourteen, all held, one run each, by the CI speed crew. This crew read the stored records of
  both: the recorded fix, the two sign-off listings, the carried record, the round's result and the twelve typed
  approvals agree. What the walks do not show is in `tests/real-host/cases/207/README.md`.
- **The final full run, 2027-01-02, on `e9c579341`** (the release text, the last head before DRIFT-034): 263 suites on
  Windows, 262 green. The one red is `start-recovery-flow`, the known issue the release notes name (207 E67).
  `boundary-authorization-prompt-truth` is green with `uv` and `specify` available. `release-script-refuses-unasked-publish`
  was left to CI, because it runs the release script; not run on Windows besides: what T033's entry names.
  - On Linux, twelve suites that reach the version label and the plan step: ten green. `version-label-one-resolver` runs
    the real init, whose tools are not there; `design-analysis-gate` passes a Windows drive path (DRIFT-034).
- **After that run came one product change**, the refused ending line (DRIFT-034): red `355bcf725`, 2 of 5 new cases in
  `review-recorded-fixes` and 1 of 33 in `review-stop-here-after-major`; fix `4810c5882`, 45 of 45 and 33 of 33. On
  `d0ade3094`, the 42 suites that reach it or guard the structure: all green on Windows; 14 of 14 on Linux. The full run
  was not repeated for it, by the reviewer session's ruling.
- **The reminder built after it was reverted before any push** (DRIFT-034). The product and the tests are `d0ade3094`'s, file
  for file; what follows that commit is records and release text.
- **In the review layout, on `d0ade3094`, one lane after the other on a quiet machine**, all exit 0: `f207-i002-walk` 625
  seconds of 1500, `f207-i002-walk-older` 442 of 1500, `f207-i002-walk-moved` 455 of 1320, `f207-i003-suites` 394 of 720,
  `f207-i002-suites` 365 of 720, `f207-i002-suites-b` 401 of 570. Beside the full run the three walks had taken 1382, 1301
  and 1320 seconds on `e9c579341`; the review's own preflight runs its lanes one after the other.
- **Governance** in a clean copy of `d0ade3094`, every iteration, nothing from the cache: exit 0. The stale-state probe:
  nothing late, nothing stale.
- **CI on `d0ade3094`**: all three workflows green at the first attempt, no job skipped, 2027-01-02.
- Every Windows run had a temporary home and no host program on its PATH; the home hook files were hashed before and after:
  unchanged.
- **An update in the middle of a review, on a real host, 2027-01-02, on a pack of `eb067f6bd`**: seven turns and the
  governance check at the end, all held. A review that the published beta45 began goes on after the update, its 14 stored
  files unchanged, up to the sign-off. Two earlier walks were red through the order of steps in the case. Not proven: a
  reviewer's judgment, an update while a review stop waits for the human, a reminder that the record's block is old,
  `Update-Module`, and what follows the sign-off. The case and the full text are in `tests/real-host/cases/207/`.
- **CI on `eb067f6bd`, 2027-01-02**: Test and Specrew CI green at the first attempt. Cross-Platform Validation (run
  53266364496) green at the second: in the first, one Windows job of eight ended while it installed Pester, whose package
  file arrived damaged ("End of Central Directory record could not be found"), before any test ran. The maintainer
  allowed one rerun of that job, and only it was rerun.
- **T035, 2027-01-02** (DRIFT-035): red `4fca63783`, 2 of the 4 new cases; fix `19b42c99e`. Before and after through the
  real hook program, and the workshop's turn end, with their figures: DRIFT-035.
  - 93 suites that reach the changed function, guard the structure or read the verification plan, on Windows: all
    green, 69 on `19b42c99e` and 32 on `1fe1b0079`, which has the same product files. `start-command.ps1`, which only
    the publish workflow runs, was left out, beside the suites that are not run on this machine.
  - On Linux, 18 of 19 on `1fe1b0079`. `review-launch-stale-step-record` stops there on `ConvertFrom-Json -DateKind`, an
    option the PowerShell 7.4.6 of that system does not have. On Windows it ran inside `f207-i002-suites`.
  - Four lanes on `1fe1b0079` in the review's layout, one after the other, all green: `f207-i002-suites` 357 of 720
    seconds, `f207-i002-walk-moved` 498 of 1320, `f207-i002-walk-older` 468 of 1500, `f207-i002-walk` 525 of 1500. The
    temporary folder went from 46,442 to 46,453 entries over the four.
- **The first round's preflight ended on `f207-i003-suites`** on `6484ec5fc`, cause unknown (DRIFT-035). The lane alone
  on that commit: green, 330 and 312 seconds. Split in two: 216 and 243, 283 and 290 seconds, each of 720.
