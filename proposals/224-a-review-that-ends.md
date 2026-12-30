---
proposal: 224
title: A Review That Ends - Fix Forward, a Reviewer Who Knows What Was Decided, and a Sign-Off That Opens
status: candidate
phase: phase-2
estimated-sp: 12.25
priority-tier: 1
discussion: maintainer conversation 2026-12-29, after two downstream projects were held in review loops on beta44 - "Push forward, after a review if it is not before a release, do a fix, but do not review them, postpond the review to the next iteration or next code update (if the review is in mid iteration)"
---

# A Review That Ends - Fix Forward, a Reviewer Who Knows What Was Decided, and a Sign-Off That Opens

## Why

A Specrew review is meant to end in one of two ways: the code is fixed, or the human decides what to do
with what is left. On beta44 and beta45 it often does neither. Every fix asks for another full round. Every
round is a fresh review that reports again what the human already closed. Every decision is one typed line
in its own message. The human waits for hours, types the same deferral three times, and still cannot reach
the sign-off without a special line.

The maintainer set the direction on 2026-12-29, in three rules:

1. "Push forward, after a review if it is not before a release, do a fix, but do not review them, postpond
   the review to the next iteration or next code update (if the review is in mid iteration)"
2. "rare cases or not blocking cases - always suggest to defer"
3. "make the UI/UX eisier to approve, defer or drop. I.E free foorm of writing: Defer 1,2,3. Approve 5,6.
   fix: four"

He added, the same night: "A fix of a blocking issue can be checked in the next round, but only if it is not
before relese."

This proposal is the first half: rule 1, and the two changes without which rule 1 does not hold (the
reviewer is told what was decided; a round that finds nothing new opens the ordinary sign-off). It adds no
typed line and no form. Rules 2 and 3 are the second half and get their own proposal (see Out of scope).

### Empirical motivation

All references are to the code at commit `e4738acce`, the head of feature 207 that the beta45 release
branch carries.
Paths are under `scripts/internal/continuous-co-review/`: "gate" is `review-signoff-evidence-gate.ps1`,
"orchestrator" is `review-campaign-orchestrator.ps1`, "core" is `review-authority-core.ps1`, "ingestor" is
`review-result-ingestor.ps1`. The claims were read against the code by the 207 crew on 2026-12-30.

- **Any product change after the last round asks for a new round.** The gate (1203 to 1316) opens the
  sign-off over a changed tree only when every changed path is a record. One changed product file ends in
  `latest-result-not-current`. So a fix, however small, costs a full review round.
- **Every round is a fresh review.** `Add-ReviewCampaignOpenFindingsToScope` (orchestrator 1951) gives the
  reviewer the open findings only. Nothing tells it what the human deferred or dropped.
- **The same finding always comes back under a new id.** A finding id is a hash of the run id, the index and
  the finding's text (core, about 1420), and the id is the finding's identity
  (`Get-ReviewCampaignFindingKey`, orchestrator 1712). A finding closed by a typed line and reported again
  in the next run is a new open finding, and needs a new line.
- **The matching half of the lineage function is unused.** `Resolve-ReviewFindingLineage` (core 1394) runs
  at every result intake (ingestor 422) and makes the finding id and a `lineage_id`. It can also fill
  `matched_prior_finding_id`, but no campaign caller passes the earlier findings, the field is not copied
  into the stored finding (ingestor 426 to 429) and nothing reads it. The `lineage_id` is a hash of place,
  title and description, the same in every run for the same text; today only the retrospective projection
  groups by it.
- **A decision does not remember what it was decided on.** `Add-ReviewCampaignFindingDisposition`
  (orchestrator 1741) stores the finding, the answer, a deferral's destination, the line it came from, the
  time and the turn. It stores no tree, so the engine cannot tell whether the place changed after the
  decision. It stores no reason either: the three typed forms have no place for one.
- **A decision ends with its campaign.** A campaign is one iteration, and the open and closed lists are per
  campaign. A deferral "to the next iteration" is unknown to the next iteration's review.
- **The round budget then stops the review** (`a-budget-spent`, raised at orchestrator 2878), and the human
  is asked for an allowance reset to buy more rounds of the same.
- **A round that finds nothing new does not open the sign-off.** The engine itself asks the reviewer for
  this shape: a verdict of findings with an empty list when an earlier finding is still open (orchestrator
  1959). When the human then defers that finding, the sign-off is still refused: on the reviewed tree as
  `findings-verdict-without-findings` (gate 1347 to 1348), and once the review record is committed as
  `records-only-delta-over-non-authorizing-result` (gate 1261 to 1285). A second, special line is asked for.
  Feature 207 met this at its own sign-off on 2026-12-30.
- **The line that should end a review is refused in two common states.** "Stop the review here" is offered
  and then refused at a crew-raised question stop (`stop-here-result-unavailable`, orchestrator 3067), and
  after any round that reported a blocking finding, also once that finding is deferred
  (`stop-here-refused-blocking-findings`, orchestrator 3096; the count is read from the round's own list,
  never from the ledger).
- **The approval does not name what the human closed.** The sign-off packet names the findings still open,
  one line each (orchestrator 2574 to 2596). What the human deferred or dropped is one sentence with counts
  (orchestrator 1936 to 1949). Under the partial line nothing is named at all: the gate returns before it
  reads the campaign (gate 1646 to 1648), the listing is written with no items, the packet does not say the
  sign-off is partial, and the retro then prints "The review left nothing behind".

What this cost, in three places:

- A downstream project's second iteration: more than seven rounds; sixteen, then eighteen deferral lines
  typed one per message, none of them recorded on the first attempt; findings the owner had deferred came
  back under new numbers.
- A second downstream project let the review run "until it finds nothing". One round ended with six new
  findings and twenty-one earlier ones still open.
- Feature 207's own first iteration: seventeen spent rounds and four allowance resets typed by the
  maintainer.

### What already works in our favour

- The gate already computes the paths changed between two trees
  (`Get-ReviewCampaignChangedPathsSinceResult`, gate 915). Fix forward lists them; it does not need a new
  comparison.
- The open list already has a closed half (`-ClosedByTypedLine` on `Get-ReviewCampaignOpenFindings`,
  orchestrator 1855 and 1868). Telling the reviewer what was closed is rendering a list that exists.
- The gate and the listing read one function for what is open (gate 1518 and 1583, orchestrator 2588), so a
  change to what counts as open reaches the sign-off without a second rule.
- The sign-off approval is already an approval of a packet. A packet that names the unreviewed fixes needs
  no new line: the human approves what the packet shows.
- Every stored finding already carries the tree it was reported on (`target_digest`, orchestrator 1888).
- The campaign id is built from the feature and the iteration number alone (orchestrator 884), so a review
  in the middle of an iteration shares its campaign with the review at the end, and a fix made after the
  first can be answered by the second. To confirm in clarify: that a review launched during implementation
  is a campaign round and not the older inline evidence.

One thing does not work in our favour and shapes FR-008. A sign-off round reviews from its baseline (the
last pass, or the merge-base with the trunk; `scripts/specrew-review.ps1` 160 to 162) to the frozen tree.
When a feature branch is merged to the trunk between iterations, a fix carried from the earlier iteration
lies before the next campaign's baseline and is outside its change set. The reviewer must therefore be
given the carried paths by name.

## What

One review round, then fixes, then the sign-off. The fixes are checked by the next review. The final code
before a release still gets its own review.

### Functional requirements

**Fix forward**

- **FR-001** A plan states once whether its iteration is before a release. The planning step fills it in and
  the plan approval shows it; nobody types anything for it later. A plan that does not say is treated as
  before a release, which is today's behaviour.
- **FR-002** When the iteration is not before a release, the last result is complete, valid and contained,
  and every open gating finding is either deferred or dropped by the human or has a fix recorded after the
  round, the sign-off opens over the changed tree. This includes a fix for a blocking finding.
- **FR-003** A fix is recorded by the crew as a stored fact, one per finding, naming the fixing commit,
  through the review command. It is a crew fact and not a typed line. The engine checks what it can: the
  named commit is an ancestor of the current head, and its tree differs from the round's reviewed tree in
  at least one path at the finding's place. (A stored result holds a tree and no commit, so this is one
  comparison of two trees.) A finding whose place names no tracked path is shown as "claimed by the crew,
  place not checkable".
- **FR-004** A finding closed this way has a third state beside open and closed: fixed by the crew, not
  reviewed. The round report, the sign-off packet, `review-signoff-listing.json`, the review record (as
  plain text) and the retro name each such finding and the product paths changed since the round. These
  facts stay out of the review record's derived block.
- **FR-005** When the iteration is before a release, nothing changes: a product change after the last round
  asks for a new round, as today.
- **FR-006** A gating finding with no deferral, no drop and no recorded fix stays open and holds the
  sign-off, as today.
- **FR-007** While a fix is still unreviewed, two steps are refused: the feature closeout, and the review
  sign-off of an iteration marked before a release. The refusal names the fixes and the one way to clear
  it, a review round. This is a new refusal, the only one in this proposal. The maintainer accepted it on
  2026-12-30 under the rule freeze of 2026-12-26.
- **FR-008** For a review in the middle of an iteration, a fixed, not reviewed finding stays in the list
  the same campaign's next round answers resolved or still open.

**The next review knows**

- **FR-009** The next campaign of the same feature is given the unreviewed fixes first, and the findings
  deferred to it. The carried paths are given by name, and the reviewer answers on the files as they are,
  resolved or not, the way it answers open findings today. A fix found wrong becomes an open finding of
  that campaign.
- **FR-010** The reviewer is given the findings the human closed in this campaign and those carried into it:
  id, title, place, what was decided and, for a deferral, where to. Its instruction: do not report these
  again unless the code at that place changed and made it worse; if you do, name the earlier id.
- **FR-011** A candidate finding may carry one optional field, `earlier_finding_id`. An unknown id is
  refused when the result is taken in. The engine never matches findings by text; only the reviewer's
  explicit id matches. `lineage_id` stays for display and never closes a finding.
- **FR-012** A finding that names a closed earlier id does not open while every path at the earlier
  finding's place is the same in the two trees compared. If a path differs, it opens as new with the note
  "reported again after a change; decided earlier as <id>". Which earlier tree is compared is open question
  5. One shared reader gives "the paths at a finding's place" to this rule and to FR-003.
- **FR-013** Reports, the packet and the listing say "reported again; decided earlier" for such a finding
  and do not show it as new. The round report counts re-reports kept closed against re-reports reopened.

**The sign-off opens**

- **FR-014** A last round that reports no new gating finding authorizes the ordinary sign-off when it
  answered the earlier findings and each one still open is deferred or dropped by the human. No second
  line. Both refusals named above change. A verdict of findings with an empty list and no answers stays
  refused as an inconsistent review.
- **FR-015** The sign-off packet, the listing and the retro name every finding the sign-off leaves behind,
  by state: deferred (with its destination), dropped, fixed and not reviewed. The partial-line path fills
  the listing too, and its packet says the sign-off is partial. The retro no longer says the review left
  nothing behind when it did.

**Bounds**

- **FR-016** No new typed line and no new form. Every line that works on beta45 keeps working.
- **FR-017** Every case below is a suite case. Three are also real-host walk cases and are green before
  release: a fix after the round opens the sign-off and is listed; a carried fix is resolved in the next
  campaign; a last round with nothing new opens the ordinary sign-off.

Cases: a fix after the round, not before a release, opens the sign-off and is listed; the same before a
release asks for a round; a gating finding with no recorded fix stays open; a recorded fix that touches no
path at the finding's place is not taken; a carried fix is given to the next campaign and resolved there; a
carried fix found wrong reopens there; a feature closeout and a before-release sign-off are refused with a
carried fix; a closed finding reported again with its earlier id and an unchanged place stays closed; the
same after a change at the place opens; a last round with nothing new and a deferred earlier finding opens
the ordinary sign-off; an empty list with no answers is refused.

### Prerequisite

The review record's derived block must first pass in both places (the known issue B5F-049: a record that
passes where the review store exists fails in a clean checkout, and the reverse). After a fix the block
truthfully says no run covers the current source, so every fix-forward sign-off would put its record in
that state. The repair is sized at about 0.5 point, is done first in the same iteration and is not counted
in this proposal's points.

### Out of scope

- **The free-form decision message and the group deferral** (the maintainer's rules 2 and 3): "Defer 1,2,3.
  Approve 5,6. Fix 4" read by fixed code, with an echo of what was understood, and "defer the rest" as one
  confirmation. Sized at about 10 points by reading; a second proposal, for the release after this one.
  Until then decisions stay one line per message. A reason for a decision, and accepting a single finding
  as a known limit, belong there too: neither has a typed form today.
- **A round that checks the fixes only.** Dropped. Fix forward replaces it, and it would add a kind of round
  where this proposal only loosens rules.
- **The line "stop the review here".** Whether it remains at all is decided with the second proposal, where
  per-finding decisions may make it unnecessary.
- **Going back to an earlier step** (proposal 223).
- **Minor and note findings repeated each round.** They do not gate. FR-010 reduces them; no separate work.

## Effort

Sized by the 207 crew on 2026-12-29 and 2026-12-30 by reading the code; nothing is built.

- **Iteration 1 (~12.25 SP)**:
  - Fix forward (FR-001, FR-002, FR-004 to FR-008): 4.5
  - The recorded fix: the stored fact, the command's switch and the check (FR-003): 0.5
  - The cross-campaign slice (FR-009, and the carried half of FR-010): 1.5
  - The reviewer is told, and a decision keeps while the place is unchanged (FR-010 to FR-013): 4
  - The sign-off after a round with nothing new (FR-014): 0.5
  - The packet, the listing and the retro name what is left behind (FR-015): 0.75
  - Three real-host walk cases (FR-017): 0.5
- **Total**: ~12.25 SP

Order inside the iteration: the prerequisite, then FR-014 with FR-012 (they change the same lines of the
gate and are designed together), then FR-010 and FR-011, then FR-015, then fix forward.

## Phase placement

phase-2, first item of the release after beta45. It is the largest remaining cause of blocked downstream
work, and it only loosens rules apart from FR-007.

## Open questions

1. **The one new refusal (FR-007).** Answered: the maintainer accepted it on 2026-12-30. Without it a wrong
   fix can ship with no review ever looking at it.
2. **Is the engine's check of a recorded fix (FR-003) the right strength?** A claim alone would open the
   gate for a blocking finding on the crew's word. Asking for a changed path at the place is the suggested
   middle; a finding with no checkable place then rests on the claim and is labelled so.
3. **The default for "before a release".** Suggested: a plan that does not say is before a release, so
   existing projects behave as today after an upgrade, and the planning step proposes "no" for an iteration
   the roadmap does not name as a release.
4. **A finding reported again at a higher severity than when it was decided.** Suggested: it opens.
5. **Which earlier tree FR-012 compares with.** Either the tree the decision was made on, which needs one
   new field and leaves decisions made before the upgrade to open; or the tree the finding was reported on,
   which every finding already carries, works for old decisions and costs perhaps half a point less. The
   price of the second: an edit at the place between the report and the decision reopens the finding once.
   Suggested: the reported tree, once the fact's contract is read.
6. **Per path is the loud side.** An unrelated edit in the same file reopens the finding, and in a file most
   commits touch the rule buys little. Suggested: accept it for the first version; no per-line rule, since
   the line is the reviewer's free text and lines shift.
7. **A listing written by the new engine and an older deployed retro scaffold.** The scaffold stops on a
   kind it does not know. Does the listing need a version, or is the deployed scaffold always updated with
   the engine?

## Risks

- **A wrong fix lives unreviewed until the next review.** Bounded by FR-007 and FR-009, and by FR-004: the
  human sees at the sign-off exactly which paths no reviewer has read.
- **A reviewer told to stay silent about something real.** Bounded two ways: the instruction keeps "report
  it if the code there got worse", and the engine reopens the finding whenever a path at its place changed.
- **"Before a release" set wrongly.** A wrong "no" postpones a review that should have run. FR-007 catches
  it at the feature closeout.
- **The numbers come from reading.** Nothing was run. The least certain are the governance check's
  acceptance of the new record text (FR-004), the store change behind FR-012, and the suites that count the
  store's writers and readers, which the new fact of FR-003 will meet.

## Cross-references

- Related proposals: 208 (decision-ready stop packets), 215 (review agenda bracketing), 222 (bind recorded
  approvals to the answered packet), 223 (governed return to an earlier step).
- Source artifacts: the 207 crew's sizing of 2026-12-29 and its reading of this draft on 2026-12-30; the
  real-host trials of ending a review on beta45; the beta45 release notes, known issues.
- Composability with: the second proposal named under Out of scope, which builds on the stored decisions
  and the cross-campaign slice of this one.

## Status history

- 2026-12-30: drafted as candidate on the maintainer's direction of 2026-12-29 and his agreement of
  2026-12-30 to split the work over two releases. Corrected the same day after the 207 crew read it against
  the code. The maintainer accepted the scope and the refusal of FR-007 the same day.
