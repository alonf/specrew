# Real-host walk cases for feature 207, iteration 002

Each file here is one case for the real-host walk: a real Claude Code in a terminal, with a scripted model and a
scripted reviewer, takes a small project through Specrew's stages, and the case states what must be on disk or in the
exit state afterwards. A case stores no approval line; the walk types the lines the product offers.

- **The driver is not on this branch.** It is on `devops/real-host-walk`, and these cases run with it until both are
  on `main`. The driver runs a case from any path.
- **The files are copied unchanged** from the crew that walked them. The hashes below are of the committed content,
  which has LF line ends; a checkout that writes CRLF changes the bytes on disk and not the content git holds.
- **No real model was called**, and Codex and Copilot CLI were not walked: in the real-host walk their programs are
  stand-ins that refuse.

## What was walked

Walked on 28 Dec 2026 on Windows, with Claude Code 2.1.358. The home hook files, accounts and firewall rules were
unchanged after every walk.

| Name here | Module | Driver commit |
| --- | --- | --- |
| beta44 | 0.40.0-beta44 as published | `17aac08ef` |
| `73380a74f` | a pack of this branch at `73380a74f` (label still beta44) | `61c70d296` |
| `1b34100eb` | a pack of this branch at `1b34100eb`, label 0.40.0-beta45 | `17aac08ef` |

Both packs were made the way the release makes its package. Both driver commits are on `devops/real-host-walk` and were
local to the walking machine when this note was written; they can be fetched once that branch is pushed.

## Results

A case counts as proof of a fix only when it is red on the published beta44 with the product's own text and green on a
candidate. Five cases were not walked on `1b34100eb`: their candidate result is that of `73380a74f`, and the fixes they
show have not changed between the two commits.

| Case | Shows | beta44 | Candidate |
| --- | --- | --- | --- |
| `one-major-ends-on-offered-line` | T005, FR-063 | red | green on `73380a74f` |
| `signoff-after-typed-deferral` | T006, FR-064 | red | green on `73380a74f` |
| `hardening-deferral-is-recorded` | T003, FR-061: one definition of an open hardening row | red | green on `73380a74f` |
| `hardening-deferral-opens-closeout` | T003, FR-061: the closeout offers the line and opens with it | red | green on `1b34100eb` |
| `typed-deferral-east-of-utc` | T001, FR-059 | red | green on `1b34100eb` |
| `review-override-records-nothing` | T011, FR-069 | red | green on `73380a74f` |
| `closed-iteration-named-is-history` | T004, FR-062, for an iteration named explicitly | red | green on `73380a74f` |
| `upgrade-from-beta44` | the upgrade walk, not one fix | does not apply | green on `1b34100eb` |

The nine stages of one feature, the driver's own case, are green on beta44, on `73380a74f` and on `1b34100eb`. On the
two candidates they pass without the scripted agent removing the retro scaffold's `.pending` files, which is T010's
fix (FR-068); beta44 was walked with that step.

Init without the GitHub tool (T022, FR-073) has no case file here: the driver's own test walks it. It was green on a
pack of `1b34100eb` on 28 Dec (three of three tests; init ended with exit 0 and printed "Optional tools not found
(specrew init goes on without them):" and "All required dependencies are installed."), and red on the published beta44
in the earlier runs (init ended with exit 4 and "Missing required dependencies: gh (optional but recommended)"). It is
owed once more for the final commit. Its limits: Windows only; started with `--agents 'claude'` only; it shows that init
ends well and that `.specrew` exists, not that a later stage works without `gh`. The case walks of 28 Dec put a stand-in
for `gh` on the PATH that is found and refuses, so they show init with a `gh` that refuses, not init without one.

What the published beta44 said in each red case:

1. `one-major-ends-on-offered-line`: "it reported 0 findings needing your attention, and the round actually found 1".
2. `signoff-after-typed-deferral`: "Only governance and records files changed since your last review, but that review
   did not finish with a result that can sign anything off".
3. `hardening-deferral-is-recorded`: "hardening concern 'security-surface' is already addressed or not applicable (its
   status is addressed), so there is nothing to defer". No capture was renamed. The case shows the one definition of
   an open hardening row, not the time zone.
4. `hardening-deferral-opens-closeout`: the closeout was not opened and no line was offered ("Each open concern closes
   one of two ways", neither a deferral). The candidate offers the line the human types. The refused closeout sync
   ends with exit 0 on beta44 and on the candidate.
5. `typed-deferral-east-of-utc`: "Specrew could not confirm the line (the human did not type this line), so nothing
   was deferred", one capture renamed to `.refused`, nothing recorded. The candidate: one recorded decision, none
   refused. The walking machine was at UTC+2.
6. `review-override-records-nothing`: exit 0, "campaign finding disposition recorded", and one disposition file. The
   candidate exits 1 with "the override-block choice records nothing", and there is no file.
7. `closed-iteration-named-is-history`: "retro.md is missing required section".

The upgrade walk: the published beta44 takes a project to its feature closeout, the update of `1b34100eb` runs on it
(exit 0, 16 files changed, one of them only in its line endings), and a second feature goes through all nine stages.
All 85 checks in 24 turns held: eighteen approvals in order, nothing pending, the last authorized step the feature
closeout, the three script files there, the governance check 0.

## Two regression cases, red only so far

Two cases joined after review round 1 of this iteration. They are regression cases for what that round found and for
what joined after it, not controls against the published beta44. Each was walked red on a pack of this branch at
`dcc32ef1f` on 28 Dec 2026 for the documented reason; the committed file differs from the walked one as stated; green
is owed on the final head, and so is the governance check at each case's end.

| Case | Shows | On `dcc32ef1f` | On the final head |
| --- | --- | --- | --- |
| `signoff-after-deferral-without-commit` | review round 1's third finding: the sign-off after a deferral with nothing committed since the last round | red | owed |
| `signoff-applies-typed-deferrals` | T028, FR-078: the sign-off applies the typed lines itself | red | owed |

1. `signoff-after-deferral-without-commit`: the review record is committed before the last round, that round spends
   the budget with one major finding open, the human defers it by the line the stop offers, and nothing is committed.
   On `dcc32ef1f` the sign-off after the deferral was refused with "review-signoff refused
   (human-pause-decision-outstanding)". Since that walk one check was added at the sign-off turn: the line in
   `.specrew/runtime/pending-verdict-stop.md` that counts the findings deferred by typed lines, with 1.
2. `signoff-applies-typed-deferrals`: the first of two rounds finds two major findings, the crew asks what should
   happen to them, the human types one deferral for each, and no review command runs before the sign-off is asked
   for. On `dcc32ef1f`, with the driver at `9c668b7a0`, the walk ended with exit 1 at the sign-off: "review-signoff
   refused (human-pause-decision-outstanding): This review is waiting for your decision; nothing is running and
   nothing is being spent.", both findings listed as "Not covered (still open)", and no line saying that an answer
   was recorded. Since that walk only the case's "about" text changed: it says that the preflight-only run of the
   sign-off sync is not walked, because the driver has no part that asks for it.

## Iteration 003: a last round with nothing new

The first of the three cases of iteration 003 (T018, FR-098). It was walked by the crew that owns the driver, on
31 Dec 2026 on Windows, with Claude Code 2.1.358.

| Case | Shows | Published beta45 | Candidate |
| --- | --- | --- | --- |
| `signoff-after-nothing-new` | 003 T005 and T020, FR-095 and FR-100: the ordinary sign-off after a last round with nothing new and every finding deferred | red, in its earlier version | green on `77e7097ba` |

- **What the case walks**: round 1 finds one major finding, the script changes, and round 2, the last in the
  budget, says the finding is still open and reports nothing new. The human defers it by the line the stop offers.
  The review record is written and committed, and the ordinary sign-off opens, with no second line.
- **Red on the published beta45**, as the walking crew reports it: the review command ended with exit code 1 after
  it had applied the deferral, and the sign-off sync refused with
  `records-only-delta-over-non-authorizing-result`. That walk used the case's earlier version, SHA-256
  `a950d136baedd08d1be6caf88a4ebcb183807d65daac0a92c7aacffc3f7867fa`, which is not in this folder.
- **Green on a pack of this branch at `77e7097ba`**, label 0.40.0-beta46: all 21 turns of the walk held, the
  walk of the nine stages up to the build included, and the governance check at the end is 0. That walk used the
  committed version.
- **How the two versions differ**: the committed one adds one expectation, exit code 0 for the review command on
  the turn of the deferral. Nothing else differs.
- **The committed version was not walked on beta45.** The reviewer session ruled on 31 Dec 2026 that one red
  control was enough. So "red first" holds for the case through its earlier version, not for the committed bytes.
- **The driver commit is `321e3e590`**, on the branch `devops/real-host-walk` of this repository. It was on the
  walking machine only when the case was committed, and has been on the remote since 31 Dec 2026.
- **To be walked again**: once more after 003 T023, which changes what the hook says on the turn of a typed
  deferral. If the file changes then, the new version gets its own row and hash.
- The two steps of the scripted agent named under Limits below apply to this walk as well.

## Iteration 003: a fix after the round

The second of the three cases of iteration 003 (T018, FR-098), walked by the same crew on 1 Jan 2027 on Windows.

| Case | Shows | Published beta45 | Candidate |
| --- | --- | --- | --- |
| `fix-after-round` | 003 T011 to T014, FR-082 to FR-085: in an iteration that is not before a release, the ordinary sign-off opens over a recorded fix and names it as not reviewed | not walked: the command to record a fix does not exist there | green on `47217458e` and on `a00edbf36` |

- **What the case walks**: the one round finds one major finding and the crew fixes the script. The sign-off is
  refused, and the refusal prints the command that records the fix. The crew runs it, and the same sign-off opens
  without a second round. The listing, the review record and the packet name the finding as fixed by the crew and not
  reviewed, and name the one changed path.
- **One walk, twelve turns, all held.** The walking crew also read the stored fix and the listing: both hold the full id
  of the commit that changed the script.
- **Walked again on 2 Jan 2027**, the same file on a pack of `a00edbf36`: twelve turns, all held.
- **The walk of 2 Jan used the driver at `4c157f917`**, on the remote since 2 Jan 2027 as part of `39908dd26`. The driver
  at `321e3e590` does not have the agent parts that this case and the next one need.

## Iteration 003: a carried fix, answered by the next iteration's review

The last of the three cases of iteration 003 (T018, FR-098), walked by the same crew on 2 Jan 2027 on Windows, with Claude
Code 2.1.358 and the same driver. It starts from the project that `fix-after-round` left.

| Case | Shows | Published beta45 | Candidate |
| --- | --- | --- | --- |
| `carried-fix-is-resolved` | 003 T017 and T034, FR-090 and FR-115: the next iteration's review is given the fix nobody reviewed and answers it, and the plan sync without a number works after the first iteration is closed | not walked: beta45 records no fix | green on `a00edbf36` |

- **What the case walks**: the retrospective and the closeout of iteration 001, then iteration 002 from its plan to its
  sign-off. The retrospective names the fix. The one review round of 002 answers it "resolved", and the ordinary
  sign-off opens; the plan of 002 does not say whether a release follows, which counts as before a release.
- **One walk, fourteen turns, all held.** Read from the stored records, by the walking crew and again when this was written:
  the sign-off of 001 lists the finding as fixed and not reviewed, with the fixing commit; 002 holds one carried record
  for the same finding and commit; the round's result has it as resolved and reports no finding; the sign-off of 002
  lists nothing left; twelve typed approvals are stored.
- **No red control.** The plan sync that is refused over a closed iteration was seen on `0712893b8`, in a probe of the same
  command and not in this case.
- **Not shown**: a reviewer's judgment, because the scripted reviewer says "resolved" as it is told to; the retrospective
  and the closeout of 002; a carried fix that is found wrong, for which `tests/unit/review-next-iteration.Tests.ps1`
  stands.
- The two steps of the scripted agent named under Limits below apply to this walk as well.

## Iteration 003: a typed deferral, and what the human is shown

Two cases for 003 T023 (FR-102). They are not among the three cases of T018. The crew that owns the driver walked
each once on 31 Dec 2026 on Windows, with the driver at `321e3e590` and a pack of this branch at `434bb9a95`.
Both were green with exit 0, and the home hook files were unchanged. Neither has a red control: neither was walked
on an older version.

| Case | Shows | Published beta45 | Candidate |
| --- | --- | --- | --- |
| `item-deferral-lines` | 003 T023, FR-102: a typed deferral of a task is recorded in its own turn, and the same line again records nothing more | not walked | green on `434bb9a95` |
| `update-from-beta45-shows-lines` | the update from the published beta45, then two typed lines on the deployed hooks | does not apply | green on `434bb9a95` |

- **`item-deferral-lines` checks**: the first line lands in its own turn with none refused; the second adds no
  landing; nothing is pending and the history is unchanged in both turns.
- **`update-from-beta45-shows-lines` checks**: the update ends with exit 0; an approval typed too early records
  nothing; a typed deferral of a task lands in its own turn with none refused. The walk starts from the published
  beta45 as its module (the driver's `--from-module`).
- **What no check in either file holds**: that the human saw the lines and that no turn was stopped. The walking
  crew read both from the host's session file after the walks. In the first case: "was captured" at the first
  message, "is recorded" at that turn's end, and "was not recorded - task T002 is already deferred, by decision
  ..." at the second message. In the update case: both lines shown to the human, and the field that shows them
  present in the deployed hook command only after the update. So neither file alone is proof of the visible half
  of T023; the walking crew's reading is.
- **Not shown by either**: a deferral that is captured at the message and refused at the turn's end. An item that
  is already deferred is refused at the message.

## Iteration 003: an update in the middle of a review

One case beside the three of T018, walked by the same crew on 2 Jan 2027 on Windows, with Claude Code 2.1.358 and the
driver at `39908dd26`, which is on the remote, on the branch `devops/real-host-walk`. An older driver cannot run it.

| Case | Shows | Published beta45 | Candidate |
| --- | --- | --- | --- |
| `update-from-beta45-mid-review` | a review that beta45 began goes on after the update to this version, up to its sign-off | does not apply: the walk starts there | green on `eb067f6bd` |

- **What the case walks**: a project made with the published beta45 holds one review round with one major finding, and the
  script was changed for it. The candidate's update runs and leaves the 14 files of the stored review unchanged. The
  crew records the fix; the sign-off is refused and asks for a round, because a plan that does not say whether a release
  follows counts as before a release. The round answers the finding "resolved", and the ordinary sign-off opens. After
  the approval the governance check refuses the record's old review block, and the block it prints puts it right.
- **One green walk of the committed file, seven turns and the check at the end, all held.**
- **Two earlier walks ended red, both through the order of steps in the case and not through the product.** On
  `a00edbf36` all six turns held, and the governance check at the end was red: the record was written before the second
  round and its block was never renewed. On `d0ade3094` the added turn that renews the block was red: it stood before the
  sign-off, where the governance check does not look at the record yet. The turn now comes after the approval; what the
  other turns expect did not change.
- **Not shown**: a reviewer's judgment, because the scripted reviewer says "resolved" as it is told to; an update while
  a review stop waits for the human's answer; any reminder before the sign-off that the block is old; `Update-Module`,
  because the walk runs `specrew update` with the new package in a folder beside the old one; the retrospective and the
  closeout after such an update.
- The two steps of the scripted agent named under Limits below apply to this walk as well.

## Limits

- **`closed-iteration-named-is-history`**: the candidate's governance check exits 0, but the driver kept that check's
  output only when it failed, so the line that reports the iteration as history was not seen on a real host in the walk
  of `73380a74f`. `tests/integration/validator-scope-closed-iterations.tests.ps1` proves the line. Since that walk one
  key was added to the file, `"keep_output": true` beside `"exit"` in the governance expectation, so that the driver
  keeps the output of a check that passes; the expectations are otherwise as walked. The file with the key has not been
  walked yet: the walk on the final commit walks it.
- **The changed-files scope of the same fix** was not walked: the stored project has one branch and no remote, so
  that check has no base to compare with. The same suite stands for it.
- **Two steps of the scripted agent in every walk**, the candidates included:
  - It replaces the task notes that the review scaffold writes ("Review delivered output against FR-001 and adjust
    verdict if needed.") with notes of its own. The scaffold's line itself tells an agent to do this. Whether a record
    that keeps the scaffold's lines is refused before the sign-off is a separate case on the driver's branch, not here.
  - It puts the derived independent-review block into the review record, by calling the function that derives it.
    The review sign-off guidance names the block and does not say how to get it; the governance check prints the block
    and says to paste it unchanged when a record lacks it. The release notes carry this as a known issue.
- **The walk for the record** is still owed: all of these once more on the final head, before the tag.

## Not walked, with the test that stands for each

| Fix | Test |
| --- | --- |
| T008, FR-066: one deferral decision for several requirements | `tests/unit/review-stop-answers.Tests.ps1` |
| T017 and T019, FR-070: stored times are UTC in every zone | `tests/integration/lifecycle-walk-stored-times.tests.ps1`, `tests/unit/time-parse-outside-readers.tests.ps1` |
| T020, FR-071: the closeout guidance | `tests/unit/crossing-mirrors.tests.ps1` |
| T021, FR-072: no state line that nothing writes is demanded | `tests/unit/state-lines-nothing-writes.tests.ps1` |
| T022, FR-073: `specrew init` without the GitHub tool, on `1b34100eb` (see above) | `tests/unit/init-preflight-optional-gh.tests.ps1` |
| T023, FR-074: the specify refusal's line on a second feature | `tests/integration/workshop-candidates-name-the-created-feature.tests.ps1` |
| T024, FR-075: the scaffolded drift log names no person | `tests/integration/scaffold-names-no-person.tests.ps1` |
| T026, FR-076: a review round after the conversation file is gone | `tests/unit/review-launch-conversation-file-absent.tests.ps1`, `tests/integration/lifecycle-walk-moved-conversation.tests.ps1` |

The nine-stage walk passes through some of that code and proves none of these fixes.

## The files

| File | SHA-256 |
| --- | --- |
| `one-major-ends-on-offered-line.json` | `5aa6d3baf272cd91f305a8ac6e84c479534c8e4e9c881f646f758f0d92be3515` |
| `signoff-after-typed-deferral.json` | `0923094883318ab6de4f37bf3b478cfeccfd821a4534dabc8da709b0e0a96088` |
| `hardening-deferral-is-recorded.json` | `e64be31b3548c84cc81fecdc4cbe95d12fb6b58de2935be442960074242b66a9` |
| `hardening-deferral-opens-closeout.json` | `58fb43cfc34bf97ff4086f9d58d69cbf491453b1366ea329adb9926047ed57bd` |
| `typed-deferral-east-of-utc.json` | `0c6a7c21b8bd29f6212a74450442caa4ef60ffaacabf9a8bcdc8b20404b03e72` |
| `review-override-records-nothing.json` | `b70ce5c96d23939240efd52de70b5fe15ee325b9aa29444f8b5674b7047b96d7` |
| `closed-iteration-named-is-history.json` | `41fd3755c867cc553c3aa0c4548189a240eb6b75eba688be2be6e089fc874001` |
| `upgrade-from-beta44.json` | `af06223cdcf52070d17972367b9b1f5811d50acf20b2f6d299a31afeaa7387aa` |
| `signoff-after-deferral-without-commit.json` | `9280d51cf6f0bb13e11d5e2281b974c271561e1bfcc26a5d80078e480186de0f` |
| `signoff-applies-typed-deferrals.json` | `8683ddb1bc42c41c6e9d4bfacbddc5193040ca08e76d21fa7bbc1f9d8b30b61c` |
| `signoff-after-nothing-new.json` | `b8e1a1ff759ac68fa7addfee41f3ce785015f18e2c61020439388f42e6925dc0` |
| `fix-after-round.json` | `2e2fcee0cf01027efc3e5bdd7f8a9ad9603a48cbbf0fa3898a30cdf133ebec20` |
| `carried-fix-is-resolved.json` | `71a57deef9c8953fc30dee09af7090f96bd35240dbd728ad40293a3db7ec1217` |
| `item-deferral-lines.json` | `dc27ab59b17613e7846e179d46a8472463f56e03d384f3e76f027c9af2dc0f6b` |
| `update-from-beta45-shows-lines.json` | `0d71fb9a8e1266597a584e8c555cffa681921bcca3570e9617e5fd8a9e97df4b` |
| `update-from-beta45-mid-review.json` | `a451d117a5d3c5e0ca9a80b2b7954cffdbe6ebc72d792ecb5a050ef034ed1fb6` |
