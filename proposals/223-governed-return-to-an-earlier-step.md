---
proposal: 223
title: Governed Return - Go Back to an Earlier Step, Replan, or Reopen a Workshop Without Losing History
status: candidate
phase: phase-2
estimated-sp: 18-28
priority-tier: 1
discussion: maintainer conversation 2026-12-27, after two downstream projects met the gap in one night - "I think we must have a way to go back, I mean it is reasonable to find an issue that will force us to go back and replan, even reopen a workshop."
---

# Governed Return - Go Back to an Earlier Step, Replan, or Reopen a Workshop Without Losing History

## Why

Specrew's lifecycle only moves forward. Each step is approved once, and the next step may then be recorded.
Real work does not always go that way. A review of the task list finds a hole in the plan. Field evidence
changes a product decision made in the workshop months ago. An owner looks at a stop and sees that the
problem is one step earlier. Going back is then the right thing to do, and today Specrew has no supported
way to do it. The human is left with an approval they should not give, a hand edit they should not make, or
a stop that cannot move.

### Empirical motivation

All references are to the code at tag `v0.40.0-beta44`.

- **A recorded later stop blocks every earlier step.** `Invoke-SpecrewBoundaryRatchetGate`
  (`extensions/specrew-speckit/scripts/shared-governance.ps1`) lets one thing through while a step waits for
  its verdict: a sync of that same step. A downstream project had a tasks stop waiting when an independent
  review asked for changes to the plan. A plan sync would be refused. The supported route was to amend the
  plan under the tasks stop, which works only because nothing locks `plan.md` after its approval.
- **The refusal names a way out that does not exist.** Its text offers two ways forward: approve the waiting
  step, or "roll back to the last approved point". No command performs that roll-back. It is a git operation
  the agent is left to improvise, and it discards the unapproved work.
- **The correction machinery has no entry point.** `Add-SpecrewBoundaryAuthorizationCorrection` and the
  `correction_history` field are validated in the same file, and nothing calls the function.
- **The replan mode only reports.** The iteration-resume skill's `replan` mode returns a `needs-replan`
  status. It does not change which step is waiting.
- **The send-back reply records nothing.** The third of the four response lines at a stop
  (`changes needed: <what to change>`, `turn-end-store.ps1`) is read as a send-back
  (`scripts/internal/bootstrap/ConversationCaptureAccessor.ps1`) and is only a non-approval. The stop stays
  where it is; where the change belongs is not asked and not stored.
- **A finished workshop cannot be reopened.** A second downstream project, four iterations into its first
  feature, held a new round of product questions with its owner. `Resolve-SpecrewWorkshopQuestionPause`
  (`specrew-conformance-provider.ps1`) recognises a feature-level workshop only while the spec is still the
  unauthored stub; with an iteration named in the start context it looks at the iteration's file, and a
  feature with numbered iterations returns `workshop-feature-scope-after-lifecycle-activation`. No question
  was registered, so none of the owner's fourteen answers received a receipt.
- **The failure was silent, and two parts of Specrew disagreed.** `Get-SpecrewWorkshopOpenTopic`
  (`workshop-authority-store.ps1`) decides from the files alone, so the turn-end script printed the two
  question lines on every turn. The Stop hook decided from the lifecycle and registered nothing. The receipt
  writer then classed each reply as `no-open-workshop-question`, an outcome that is neither stored nor shown.
  The repair command answered `workshop-repair-not-required`.
- **The session worked around it by hand.** `initialize-workshop-controller-state.ps1` refuses to overwrite
  an existing controller file, so the agent moved the committed workshop records aside to start a new one.
  The recovery was manual: preserve the answers as a planning note, restore the records from git.
- **An approval was recorded against documents the stop did not show** (added 2026-12-27, from a downstream
  project's records). A tasks stop was recorded from one commit; the session then committed an amendment to
  the tasks file without a new sync. The human answered the stop, and the approval was recorded with the
  later commit as its commit, because the capture passes no commit and the writer takes the head at that
  moment (`shared-governance.ps1`, the capture's call in `HumanAuthorityStore.ps1`). With no supported return,
  amending under the waiting stop is the route a session takes, and the record then says more was approved
  than was shown.
- **A stop the session itself called superseded stayed answerable** (added 2026-12-27, same project). Its drift
  log said the stop must not be approved; nothing in the product could withdraw it, and it was approved twenty
  minutes later. After that approval, a sync of a step at or behind the last approval opens no stop and a
  backward approval is refused, so the human had no supported way to get the corrected documents in front of
  a fresh plan or tasks approval.

### What already works in our favour

- Approvals are append-only records bound to a commit and a tree. A return does not need to delete or edit
  any of them; it needs one more entry that says where the work went back to and why.
- The human already has a reply that means "not this, change something": the send-back line. No new typed
  form is needed.
- The crossing identity is hashed from the step, the commit and the tree, so an approval given before a
  return cannot be mistaken for an approval of the changed work.
- The workshop controller already keeps a record per lens with a `moved_on` flag, and receipts are bound to
  a question that was shown. Reopening a lens is a new state of an existing record, not a new mechanism.
- Proposal 162 already calls the product-level workshop "re-openable", and proposal 220 names the dead stop
  when a later lens needs an earlier lens changed.

## What - Four Pillars

### Pillar 1 - Return between lifecycle steps

At any stop, and during implementation, the work can go back to an earlier step of the same iteration:
from tasks to plan, from before-implement to tasks or plan, from implementation or review to plan (a
replan of the remaining work). Specrew clears the waiting stop, records the return, and allows the sync of
the step returned to. From there the lifecycle runs forward again and each later step is asked again.

A return to the spec (specify or clarify) for a spec amendment is the same operation with a wider reach,
and is the second slice.

### Pillar 2 - Reopen a workshop on a feature that is already running

The owner can reopen one lens, or the product questions, of a completed workshop on a feature with an
authored spec and closed iterations. Specrew does it: the earlier record of that lens is kept as history,
the lens is marked open again, questions are registered and answers receive receipts exactly as in the
first workshop. Nothing is moved by hand. When the lens is closed again, Specrew says what the answers
feed: a spec amendment, or owner input to the next iteration's plan.

### Pillar 3 - One decision in words the human already has

The human does not learn a command. They answer a stop with the send-back line they already know, or the
agent proposes a return when a review finds an earlier-step problem. Specrew then asks one short question
that names the step it would go back to and what will be asked again, and the human confirms. The command
that performs the return is run by the agent and is refused without that confirmation.

### Pillar 4 - Nothing silent, nothing offered that does not exist

One rule decides whether a workshop question is open, and the turn-end script and the Stop hook both use
it. A question is never shown with its marker lines when it cannot be registered; the human is told why
instead, and what will work. A typed reply to a marked question that is not recorded is said in the same
turn. A refusal offers only ways forward that Specrew can perform.

### Functional requirements (candidate level)

- **FR-1**: `specrew return --to <step> --reason <text>` (agent-run) moves the working step of the active
  iteration back to an earlier step, clears a waiting stop, and appends a return entry carrying: from, to,
  reason, the commit, the confirming human turn, and the time in UTC.
- **FR-2**: The command is refused unless a human turn in this session confirmed that return. The
  confirmation is an ordinary short reply to Specrew's own question, not a new phrase family.
- **FR-3**: After a return, a sync of the step returned to is allowed, and syncs of later steps are refused
  until the steps between are approved again.
- **FR-4**: Earlier approvals are never edited or removed. Approvals of steps after the return point are
  shown as "given before the return of <date>" in status output and do not authorise the changed work.
- **FR-5**: Each stop after a return shows what changed since that step was last approved.
- **FR-6**: A send-back reply at a stop makes the agent ask where the change belongs. When it belongs to
  the waiting step, nothing else happens (today's behaviour). When it belongs to an earlier step, the agent
  proposes the return.
- **FR-7**: A return during implementation keeps finished tasks finished. The replan covers the remaining
  work, and the capacity check counts finished effort as spent.
- **FR-8**: `specrew workshop reopen --lens <name>` and `--product` (agent-run, after the owner's
  confirmation) reopen one lens or the product questions on a feature with an authored spec. The earlier
  lens record is kept under the lens's history; the lens is open until it is moved on again.
- **FR-9**: A reopened lens is recognised as an open workshop question whatever the spec's state and
  whatever iteration the start context names. Receipts are written as for an intake workshop.
- **FR-10**: The answers of a reopened lens are recorded as a dated amendment to the lens record, never by
  replacing the earlier text.
- **FR-11**: The turn-end script and the Stop hook decide "a workshop question is open" through one shared
  function.
- **FR-12**: When a marked question cannot be registered, or a reply to a marked question is not recorded,
  the human is told in that turn, with the cause in plain words.
- **FR-13**: The ratchet's refusal names the return as the second way forward, in place of the roll-back
  it names today.

## How

1. **Slice 1 - nothing silent (FR-11, FR-12, FR-13).** Small, removes a contradiction, adds no rule. It
   makes the next downstream meeting with this gap visible instead of silent.
2. **Slice 2 - return inside an iteration (FR-1 to FR-7).** The return entry reuses the shape and the
   validation of `correction_history` where it fits. The ratchet reads the newest return entry when it
   decides which step is waiting.
3. **Slice 3 - workshop reopen (FR-8 to FR-10).** The resolve gains a third path beside the intake
   candidate and the start-context path: a lens whose record says it is reopened.
4. **Slice 4 - return to the spec.** A spec amendment during an iteration, with the same entry and the
   same forward re-approval.

Every slice is proved by a case in the lifecycle walk on both host shapes before it ships.

## Acceptance criteria

- **AC-1**: With a tasks stop waiting, the human sends it back and confirms a return to plan. The plan sync
  records a new stop on the current commit. Plan, then tasks, are approved again. The earlier plan approval
  is still in the history, and governance validation passes.
- **AC-2**: The same from before-implement, and from the middle of implementation with two tasks done:
  the two stay done and the replanned iteration passes the capacity check.
- **AC-3**: An approval typed for the stop that was waiting before the return is refused after it, with a
  message that names the return.
- **AC-4**: On a feature with an authored spec and two closed iterations, the product questions are
  reopened, one answer is typed, and a receipt is written. The earlier product record is unchanged in the
  lens history.
- **AC-5**: With no reopen performed, a question written with marker lines on that same feature produces a
  visible message in the same turn, and the turn-end script prints no question lines.
- **AC-6**: In every case above, what the human types is the existing send-back line, plain answers, and
  one short confirmation. No new phrase is required of them.
- **AC-7**: All cases pass on the Claude Code and Codex shapes in the lifecycle walk, in a time zone east of
  UTC.

## Out of scope

- Reopening a closed iteration or a merged feature. Post-merge findings open a new work item, as the
  work-kind methodology says.
- Undoing code. A return changes which step is waiting; the tree is whatever the crew commits next.
- Multi-step approval in one typed line.
- The process doctor (proposals 211 and 142). The doctor repairs broken state; a return is a normal move.

## Composition

- **Proposal 162** (two-tier workshop): its "re-openable" product tier is delivered by Pillar 2.
- **Proposal 220** (lens order and consistency): its open item, the governed way to reopen an earlier lens,
  is the same operation as FR-8.
- **Proposal 222** (bind approvals to the answered packet): AC-3 depends on the same binding.
- **Proposal 221** (idea inbox): an idea that cannot wait may end in a return.
- **Proposal 166** (per-feature records): the return entry is per feature from the start.

## Open questions

1. After a return, must every later step be approved again, or may a step whose owed artifacts did not
   change be carried forward with a line in the packet saying so? Recommendation: carry forward, shown
   plainly, because asking again for an unchanged step is the kind of bureaucracy the maintainer asked to
   remove on 25 December.
2. Should slice 1 ship in the release that is in preparation? It adds no gate and no typed line.
3. Does a reopened product record update the spec by itself, or always through a spec amendment step?
4. Is a return allowed while an independent review round is running, or only between rounds?

## Risks

- **A return used to escape a review.** Mitigation: review findings stay open across a return, and the
  return entry is visible in status and in the closeout packet.
- **History that reads as two truths.** Mitigation: FR-4 and FR-5; one status line says which approvals
  stand for the current work.
- **More states in the ratchet.** Mitigation: the return is one entry kind read at one place, and the walk
  cases are written first.

## Effort

- Slice 1: 2-4 points.
- Slice 2: 8-12 points.
- Slice 3: 6-9 points.
- Slice 4: 2-3 points on top of slice 2.

## Phase placement

The release after 0.40.0-beta45, as its own feature. Slice 1 may move earlier on the maintainer's word.

## Status history

- 2026-12-27: candidate, drafted by the reviewer session on the maintainer's request.
- 2026-12-27: two more observations from a downstream project added to the empirical motivation (an approval
  recorded against a later commit than its stop; a superseded stop that stayed answerable).

## Cross-references

- `extensions/specrew-speckit/scripts/shared-governance.ps1` - `Invoke-SpecrewBoundaryRatchetGate`,
  `Add-SpecrewBoundaryAuthorizationCorrection`
- `extensions/specrew-speckit/scripts/specrew-conformance-provider.ps1` -
  `Resolve-SpecrewWorkshopQuestionPause`
- `extensions/specrew-speckit/scripts/workshop-authority-store.ps1` - `Get-SpecrewWorkshopOpenTopic`,
  `Write-SpecrewWorkshopAuthorityReceipt`
- `extensions/specrew-speckit/scripts/initialize-workshop-controller-state.ps1`,
  `repair-workshop-controller-state.ps1`
- `extensions/specrew-speckit/scripts/turn-end-store.ps1` - the four response lines
- Proposals 142, 162, 166, 211, 220, 221, 222
