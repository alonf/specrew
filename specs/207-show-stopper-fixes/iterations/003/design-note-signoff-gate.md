# Design note: the sign-off gate lines that 003 T005 and 003 T008 share

**Feature**: 207, iteration 003. **Written**: 2026-12-31, before either task's code. **Covers**: 003 T005 (the
sign-off after a round with nothing new, FR-095 and FR-097) and 003 T008 (a decision keeps while the place is
unchanged, FR-093), with what 003 T006 gives the reviewer (FR-091), because T008 rests on it.

Line numbers are those of `scripts/internal/continuous-co-review/review-signoff-evidence-gate.ps1` at `3a6bd35e3`
(the file last changed in `43bac511a`).

## 1. The two refusals, and how each changes

- **`findings-verdict-without-findings`** (lines 1347 to 1349, the review of the files exactly as they are): today
  a verdict of findings with an empty list is always refused. After T005 it is refused only when the stored
  answers do not explain the verdict (section 2); when they do, the result goes on to the lines below it, which
  release it as they release a round with follow-ups only.
- **`records-only-delta-over-non-authorizing-result`** (lines 1262, 1263, 1282 and the return at 1285, after the
  review record is committed): today `$emptyList` alone makes the result one that never authorized. After T005
  the same test as above stands in its place, so a records commit keeps what the round authorized on the
  reviewed files and still gives nothing the round did not have.

Both places call one new function, so they cannot differ. No reason code, route or sentence is added: the
released result carries the reasons it would carry today with a list of follow-ups
(`complete-current-follow-ups-only`, `records-only-delta-does-not-stale`).

## 2. "A round with nothing new", in stored terms

The latest claimed run's `result.json`, complete, valid, contained and terminated as today, where:

- no finding in `findings` is blocking or major, has `resolution` `open` and is held open by the campaign's
  ledger. This is `Test-ReviewCampaignResultHasGatingFindingOpen` (lines 981 to 999), unchanged;
- and, when `verdict` is `findings` and `findings` is empty: `finding_resolutions` holds at least one entry with
  `status` `still-open`, and every such entry's `finding_id` is a finding the ledger knows, either open or closed
  by the human's typed line. This is the rule the intake already applies to a candidate
  (`review-authority-core.ps1`, the E214 lines), read again at the gate against the ledger.

"Every open finding is decided" is not a new field: it is `Get-ReviewCampaignOpenFindings` returning none (the
check at line 1584, unchanged). A finding leaves that list by a `finding-dispositions` fact whose `answer` is
`defer` or `drop`, and only when that fact is the one a stored, applied typed line became. The gate is handed one
more set beside `LedgerOpenFindingKeys`: the keys the same reader returns with `-ClosedByTypedLine`.

**The known set grows with what the reviewer is shown** (the reviewer session's condition, 2026-12-31). When 003
T017 gives a campaign the findings carried into it (the fixes not yet reviewed and the findings deferred to it),
their ids belong to that campaign's known set. A reviewer that answers still-open on a finding it was shown must
never be the cause of this refusal.

## 3. What stays refused

- An empty list with no answers, or with answers that are all `resolved`: refused as an inconsistent review, with
  today's reason and sentence.
- An empty list where a `still-open` answer names an id the ledger does not know: refused the same way. The
  reviewer says something is open that Specrew cannot name.
- The ledger or the typed-line set not readable: refused, as every ledger rule fails today.
- A finding still open and not deferred or dropped (answered `fix`, or a decision with no stored typed line):
  `open-findings`, unchanged.
- A result that is partial, invalid, timed out or not contained; a `require-correction`; a change to reviewed
  files after the round: all unchanged. The fix made after the round is 003 T011 onwards, not this.
- The budget-stop release (lines 1166 to 1169) is not changed. It already reads an empty list as "nothing held
  open"; the inconsistent shape is still refused after it, by the lines of section 1.

## 4. T008: where the human's decisions are read, and what the reviewer is told

- **The record**: the `finding-dispositions` facts of the campaign (`finding_key`, `answer`, and `argument`, which
  for a deferral is where it was deferred to), counted only with their stored typed line. One reader already
  joins them to the finding: `Get-ReviewCampaignOpenFindings -ClosedByTypedLine` gives id, severity, title,
  place, the run that reported it and that run's `target_digest`. T006 writes the scope from this reader and
  from the fact's `answer` and `argument`; nothing new is stored for it. Findings carried from an earlier
  campaign come from the same reader over that campaign, in the task that carries them (FR-090).
- **The words**, under a heading of their own, after the open findings: "Findings the human already decided. Do
  not report any of these again unless the code at its place has changed and made it worse. If you report one
  again, give its id in earlier_finding_id." Then one line each: id, severity, title, place, and "deferred to
  (destination)" or "dropped".
- **Where T008's rule lives**: in the ledger, not in the gate. A reported finding that names a closed earlier id
  is not added to the open list while each path at the earlier finding's place is the same in the earlier run's
  `target_digest` and in the tree now reviewed. The gate needs no further line for it: it counts a listed
  finding only when the ledger holds it open, so a round whose list has only such findings is "a round with
  nothing new" by the same function as section 2. With the ledger not read, every listed gating finding counts.
- **Still owed by T008's first step**: that the two digests can be compared path by path, and what the shared
  reader takes from a place written as free text. If no path can be read from a place, the finding opens.

## 5. Where this note departs from proposal 224 or the plan's answers

It departs in nothing. It is narrower than 224's words in one place: "answered the earlier findings" is read as
"at least one still-open answer, and none that names an unknown finding". It does not ask for an answer to every
earlier finding, because a finding left unanswered stays open in the ledger and is held there until the human
decides it.
