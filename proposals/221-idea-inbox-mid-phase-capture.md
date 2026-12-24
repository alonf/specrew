---
proposal: 221
title: Idea Inbox - Capture New Requirements and Ideas Mid-Phase Without Moving Governed State
status: candidate
phase: phase-2
estimated-sp: 15-24
priority-tier: 2
discussion: maintainer conversation 2026-12-12, from a downstream trial in its design workshop - "Sometimes more requirements and ideas are coming while the project is in before-implement, or in the implementation or other state and it is not the time to change requirement. But even storing them changes the hash of the current files, for example we are in the middle of a review process. How can we handle it correctly?"; on routing - "if I will just ask the code agent to add an idea it will know to use this command?"; and "Draft a proposal, create a PR and merge to main".
---

# Idea Inbox - Capture New Requirements and Ideas Mid-Phase Without Moving Governed State

## Why

New requirements and ideas do not wait for the right boundary. They arrive while a project is in
before-implement, in the middle of implementation, during a review round, or halfway through a design
workshop's lenses. Most of them should not change the current work: the spec for the running iteration is
approved, the plan is fixed, and a review round is judging a specific tree. But the human wants them kept,
and today Specrew gives downstream projects no place to keep them that does not disturb the governed state.

### Empirical motivation

- **Every tracked place moves something.** A note added to the spec, the plan, a backlog file under `docs/`
  or `specs/`, or any source folder is part of the reviewed-state digest
  (`scripts/internal/continuous-co-review/reviewed-state-digest.ps1`). The digest is the identity a review
  round judges and the Stop hook compares against. Writing an idea there in the middle of a review makes the
  reviewed tree stale, and editing an approved spec can do worse. The human then has to choose between losing
  the idea and disturbing the phase.
- **Specrew's own repository works around it by hand.** Specrew has the proposals directory and a findings
  list, but the crew of Feature 207 (the beta5 show-stopper fixes) holds each newly found defect entry
  uncommitted until the iteration closes, because committing it mid-review would move the reviewed tree.
  Downstream projects have neither the convention nor the habit.
- **Agents improvise.** Asked to "note this for later", an agent picks a place on the spot: the spec, a
  scratch markdown file in the repo root, or only the chat. The first disturbs the phase, the second is
  reviewed as product content, and the third is lost when the session ends. Requirement answers given in
  chat only are already known to be lost on a session restart.

### What already works in our favour

The digest's denylist and strip list already keep `.specrew/**`, `.specify/**` and `.squad/**` out of the
reviewed identity (`Get-ContinuousCoReviewSecretAmbientDenylist`, `Get-ContinuousCoReviewDigestRuntimeStripList`).
A store under `.specrew/` does not move a review's tree. What is missing is the product around it: a
command, a defined store with provenance, routing from plain words, and a safe moment to sort what was
captured.

## What - Four Pillars

### Pillar 1 - Capture: one command and one store

- `specrew idea "<text>"` adds one entry to an append-only inbox (working location
  `.specrew/inbox/ideas.jsonl`; see open question 1 for worktrees). Each entry records:
  - an id short enough to say aloud (for example `I-014`);
  - the text, verbatim;
  - provenance: **human** (the text cites the human's typed turn, the same citation the typed-act records use)
    or **agent-suggested** (an agent's own idea, never promoted without the human's choice);
  - context: the feature, iteration, phase or boundary, and the workshop lens if one is open;
  - the time, the host and the session.
- Capture changes nothing else. It edits no spec, plan or task. It does not invalidate an approval, it does not
  count as a product change for the Stop hook, and it does not move the review digest.
- `specrew idea --list` shows the open entries; `specrew idea --drop <id> "<reason>"` withdraws one, with the
  reason kept.

### Pillar 2 - Routing from plain words, on every host

The human should not have to know the command. "Add this idea", "park this for later", "note this
requirement" and "remember to do X after this feature" must end up as an inbox entry.

- The host instructions that `specrew init` and `specrew update` deploy gain one rule: when the human brings a
  new idea or requirement during a phase, capture it with the inbox; do not edit the spec, plan or a tracked
  backlog file.
- A `specrew-idea` skill on every host that loads skills, with a description written for the everyday
  phrasings above. The direct forms stay available: a slash command in Claude Code, the `$` prefix in Codex.
- The agent confirms each capture in one line: the id and the text as recorded.
- **Safety net:** when an agent edits an approved spec, the plan or a tracked backlog file in the middle of a
  phase, and the edit reads like a new requirement rather than an authorized amendment, the hooks name the
  inbox as the place for it. The hint is advice, not a block; authorized amendments keep their own path.

### Pillar 3 - Sorting at safe points

Captured ideas are sorted only when sorting cannot disturb running work:

- **When:** at iteration close, at feature close, and at the start of the next specify or design workshop,
  where the inbox is offered as intake input. A human can also ask for sorting at any boundary.
- **How:** Specrew walks the human through each open entry, and the human chooses:
  - **schedule:** a later iteration of the current feature, or a new feature or proposal;
  - **fold in:** through Pillar 4's change request;
  - **drop:** with a reason.
- **Promotion to tracked state happens only here.** Kept entries move into a committed backlog (the project's
  roadmap surface if it has one, see Proposal 057; otherwise a backlog file) in the same commit as the
  closeout or the intake. That commit is part of the boundary's own records, so no review is in flight when
  it lands.
- Agent-suggested entries are labelled as such in the walk and are never promoted without the human's choice.

### Pillar 4 - The change-request path for what cannot wait

Some ideas really must change the current requirements. Those do not slip in through the inbox or through a
quiet spec edit:

- A change request names the inbox entry, the artifact it changes (spec, plan, tasks or a workshop lens), and
  why it cannot wait for the next safe point.
- It reopens the artifact through the existing amendment flow for active work. The human approves it at a
  boundary, and the approval cites the entry.
- If a review round is running, the change request says what happens to it: the round finishes on the current
  tree, or it is stopped and relaunched after the change. That is the human's choice, made explicit rather
  than discovered from a stale digest.

### Functional requirements (candidate level)

1. `specrew idea "<text>"` records an entry with id, verbatim text, provenance, context and time, in an
   append-only store outside the reviewed-state digest.
2. A capture moves no review digest, invalidates no approval, and does not count as product change for any
   hook or gate.
3. Plain-language requests to keep an idea are routed to the inbox on every supported host, through deployed
   instructions and a `specrew-idea` skill; the agent confirms the id.
4. A mid-phase agent edit to an approved spec, plan or tracked backlog that reads as a new requirement draws
   a hook hint naming the inbox.
5. Iteration close, feature close and the next intake offer a sorting walk; promotion to tracked state happens
   only in that walk's commit.
6. Agent-suggested entries are never promoted without the human's choice.
7. A change request names its entry, the artifact and the reason, goes through the existing amendment flow
   with the human's approval, and states its effect on a running review round.

## How

- **Slice A - capture and store (~5-8 SP):** the command, the store and its provenance (reusing the typed-turn
  citation), `--list` and `--drop`. A test proves that a capture made mid-review leaves the review digest, the
  approvals and the Stop hook's product-change check unchanged.
- **Slice B - routing (~5-8 SP):** the instruction rule and the `specrew-idea` skill for each host, the one-line
  confirmation, and the safety-net hint. Per-host evaluations check that the plain phrasings above produce an
  inbox entry, using the instruction-behaviour evaluation approach of Proposal 207.
- **Slice C - sorting and change requests (~5-8 SP):** the sorting walk at the three safe points, promotion in
  the boundary's commit, the intake hand-off to the design workshop, and the change-request path with its
  effect on a running review.

## Acceptance criteria

- **AC1:** In a test project mid-review, `specrew idea` adds an entry, and the reviewed-state digest, every
  approval record and the Stop hook's verdict are byte-for-byte the same as before.
- **AC2:** On each supported host, "add this idea: X" (and the other listed phrasings) produces exactly one
  inbox entry with the human's provenance, and the agent replies with its id.
- **AC3:** An entry written by an agent on its own initiative carries agent provenance and cannot be promoted
  without a human choice.
- **AC4:** At iteration close, the sorting walk lists every open entry; kept entries appear in the committed
  backlog in the closeout commit, and dropped entries keep their reason in the store.
- **AC5:** A change request that touches the approved spec goes through the amendment flow, its approval cites
  the entry, and a running review round is either finished or relaunched as the human chose.
- **AC6:** An agent's mid-phase edit to the approved spec that adds a requirement draws the inbox hint; an
  authorized amendment does not.

## Out of scope

- A general issue tracker. The inbox is a holding area between safe points, not a replacement for a forge's
  issues or Proposal 101's tracker sync; promotion can feed those.
- Changing Specrew's own repository process. Specrew keeps its proposals directory and findings list; it may
  adopt the inbox for its own mid-review findings later, as a separate decision.
- Prioritising ideas. Sorting decides keep, fold in or drop; ranking belongs to the roadmap surface.
- Capturing from outside the agent session (email, chat tools). The command can be run by hand; integrations
  are later work.

## Composition

| Proposal | Relationship |
|---|---|
| 057 Roadmap Spine + Input Adapter | Promotion target: kept entries feed the roadmap spine where a project has one. |
| 166 Concurrent Development Hygiene | Where the store lives when several worktrees or crews share a repository (open question 1). |
| 207 Agent-Instruction Behaviour Evaluation | Slice B's per-host routing evaluations use its approach. |
| 216 Temporal Spec Model | A folded-in change request is an authorized change to current intent; the inbox is the pre-intent holding area. |
| 210 Search-Before-Create | The sorting walk checks open entries against existing features and proposals before scheduling a new one. |
| 055 Always-In-Flow + Slice Types | A scheduled entry can become a slice of the right type. |

## Open questions

1. **Where does the store live with several worktrees?** `.specrew/` is per worktree, so two crews would keep
   two inboxes. Options: the repository's shared git directory (shared by all worktrees, never pushed), a
   user-level folder keyed by the project's identity, or per worktree with a merge at sorting time. Decided
   together with Proposal 166.
2. **Should the inbox travel between machines** before promotion? A store that is not tracked does not follow
   the human from desktop to laptop. One option is an explicit export and import; another is to promote
   earlier at any boundary the human picks.
3. **What is the backlog file's name and format** in a project with no roadmap surface?
4. **How strict is the safety net?** A hint only, or a block when the edit lands in an approved spec while a
   review round is running?
5. **Can a workshop answer be parked?** When the human answers a question for a lens that has already passed,
   should that answer go to the inbox, or reopen the lens through Pillar 4?

## Risks

- **The inbox becomes a junk drawer.** Mitigation: the sorting walk at every iteration close, open-entry counts
  in the status surface, and `--drop` with reasons.
- **Agents route real amendments into the inbox to avoid a boundary.** Mitigation: Pillar 4 is the only way an
  entry changes current work, and promotion happens only in the walk's commit.
- **Lost entries.** An untracked store can be deleted with a worktree. Mitigation: the store is among the state
  that Proposal 218's Pillar 4 backs up outside the worktree, and open question 1 may move it out of the
  worktree entirely.
- **Routing misses on some hosts.** Mitigation: Slice B's per-host evaluations, and the agent's confirmation
  line, which shows the human at once whether a capture happened.

## Effort

- **Slice A (~5-8 SP):** capture, store, provenance and the no-disturbance proof.
- **Slice B (~5-8 SP):** routing on every host, confirmation, the safety-net hint and the evaluations.
- **Slice C (~5-8 SP):** the sorting walk, promotion, the intake hand-off and change requests.
- **Total:** ~15-24 SP.

## Phase placement

Phase 2, next to state durability and concurrency hygiene. The maintainer's queue puts Feature 207 (the
beta5 show-stopper fixes) first, then the beta, then Proposals 166 and 142; this proposal is sequenced next to
those, and its store location is decided together with 166. Until it ships, a downstream project can keep
ideas in a plain file outside the repository, which no Specrew check reads.

## Status history

- 2026-12-12: created as candidate, on the maintainer's question from a downstream trial: how to keep new
  requirements and ideas that arrive mid-phase without disturbing a review or an approved spec.

## Cross-references

- Related proposals: 057, 166, 207, 210, 216, 218 (Pillar 4 backup covers the store), 055.
- Source artifacts: `scripts/internal/continuous-co-review/reviewed-state-digest.ps1` (the digest denylist and
  strip list that keep `.specrew/**` out of the reviewed identity).
- Index: [INDEX.md](INDEX.md).
