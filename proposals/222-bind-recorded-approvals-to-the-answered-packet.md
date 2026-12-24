---
proposal: 222
title: Bind Recorded Approvals to the Answered Packet
status: candidate
phase: phase-2
estimated-sp: 4-6
priority-tier: 1
release-gate: before 0.40.0 stable (with feature 204)
discussion: split out of feature 207 (show-stopper fixes) by the maintainer on 20 Dec 2026, in their words "Split it", after the cost of finding E169 grew from about 3.5-4.5 to about 6-7.5 points; the maintainer also answered that they approve boundaries on other hosts, not only Claude and Codex
---

# Bind Recorded Approvals to the Answered Packet

## Why

A boundary approval is recorded as an entry in the lifecycle ledger (`verdict_history` in the start context). Readers
later ask whether a recorded approval covers a crossing. Today an entry is bound only to the words the human typed: the
readers check that a human typed the cited message and that the entry says what the message said. They do not check
which question the message answered.

Feature 207's finding E169 (drift record DRIFT-070) showed what that leaves open. A typed "approved for before-implement"
that answered an earlier cycle's packet can stand behind an entry for a later crossing to the same boundary. An entry
written by hand, with an evidence source other than the hook's, skips the typed-message check altogether. Eight readers
take entries on trust:

1. the cycle-scoped authorization read behind the boundary gate and the unreconciled-crossing check;
2. the review launch floor (the before-implement approval a review budget comes from);
3. the ratchet shortcut on the last authorized boundary, and the correction-history invalidations;
4. the unauthorized source-drift guard (the Stop hook's source-write guard and the validator's stop);
5. the readiness verdict line;
6. the approved feature-status evidence check;
7. the closed-feature reference;
8. a forged crossing id (deny direction only).

### What feature 207 already built

- **The host-order guard is fast enough to run on every read.** On a 106,031-line (260 MB) transcript it took 10.8 s;
  after a one-pass line filter and a per-process shared result it takes 2.5 to 3.6 s, and 19 ms when shared.
- **E185 is fixed.** The old line filter matched the marker case-sensitively and skipped JSON-escaped characters, so a
  newer packet could be skipped and an approval accepted against the wrong one. The new filter holds for every line the
  full parser accepts, including a letter written as the escape of either of its cases.
- **The answered mode exists as a tested function with no caller.** `Test-SpecrewCitedVerdictAfterPacket -Mode answered`
  finds the newest packet marker for the boundary before the cited message and requires it to name the entry's crossing.
  It reads a transcript path from a stored record only where the host keeps its sessions:
  - Claude: `<CLAUDE_CONFIG_DIR or ~/.claude>/projects/<folder>/<session id>.jsonl`;
  - Codex: `<CODEX_HOME or ~/.codex>/sessions/**/rollout-*-<session id>.jsonl`;
  - never inside the project, judged on the real path after `..` and links are resolved.

  It refuses with a named reason: `no-transcript`, `entry-names-no-crossing`, `no-answered-packet`,
  `answered-packet-names-no-crossing`, `answered-another-crossing`, `turn-not-in-transcript`, or
  `transcript-location:<why>`.

## What

### The binding point

Bind once, at the check every store reader already runs: `Test-SpecrewAuthorizationRecordSender`. Readers 1 and 2 both
reach it today, and any later reader gets the binding by calling it. Three conditions:

1. **Every record with a `to_boundary` passes the answered mode, whatever its evidence source.** Today the sender check
   runs only for evidence sources starting with `hook-captured`, so a hand-written entry with another source skips it.
   The review launch's own gate has the same shape (`Test-ReviewCampaignVerdictSender` returns early for a non-hook
   source). Both early returns go.
2. **One typed turn backs at most one entry.** Two entries citing the same turn (by turn identity, or by the message id
   it resolves to) are both refused, with a red case where two entries cite one turn.
3. **The shared result covers these calls.** The check runs often, so the per-process shared result keys on everything
   the answered decision reads: mode, host, turn ids, boundary, crossing, session id, the host folder, and each readable
   transcript's length and last write.

Readers 3 to 8 then get their own checks, each red first.

### What Specrew writes today

Boundary entries are written only by `Add-SpecrewBoundaryAuthorization`. Its engine callers are the hook capture and the
typed-act writer, with three evidence sources:

| Source | Written when |
|---|---|
| `hook-captured-from-transcript` | Claude and Codex, the hook's payload naming a transcript |
| `hook-captured-from-transcript-pending-artifact` | the pending-artifact fallback of the capture |
| `hook-captured-user-prompt` | a prompt event with no transcript path (Copilot, and any host without one) |

Any other source needs `-OutOfBandReason` and a direct call. No engine script makes one; it is the documented
remediation route.

### The decision groups

Answered mode needs a transcript the host keeps and an entry that names its crossing. Four groups of legitimate entries
have neither, and each needs a decision. The options, for every group, are: (1) refused; (2) accepted, marked unchecked,
with a visible warning in status and in packets; (3) grandfathered. The default in code, until the decision is made, is
refused.

**A. Hosts with no readable transcript:** Copilot (`hook-captured-user-prompt`), Grok Build (formerly Cursor), and
Antigravity.

- (1) refuses every boundary approval on these hosts, so no boundary can be crossed on them. The maintainer approves
  boundaries on other hosts, so **(1) is not acceptable, and (2)-style handling is the starting point.**
- (2) reuses the existing "unverified" sender journal and the status health line that Copilot already gets for the sender
  check. The unchecked route should still require the turn-ledger row the prompt hook wrote with the boundary writer
  minted from it, so a hand-written entry naming one of these hosts is not enough on its own. Weak spot: on these hosts
  the E169 hole stays open by design, with a visible mark. About 0.75 point, about 100 lines.
- (3) does not help new work on these hosts: every new approval on them would be refused after the upgrade.
- **Grok Build is a candidate checkable host, not a transcript-less one** (Grok Build 2.0.25 user guide; open question 2).
  It keeps a local JSONL log per session, which its hooks name in `transcript_path`, with the turn's prompt id. It needs a
  reader for its own format and a location rule of its own before answered mode can check it. Until then it sits here.
  Today its approvals are recorded as Claude approvals (finding E186), and answered mode's Claude location rule refuses
  them, because the log is not under Claude's projects folder.

**B. Recorded entries whose transcript is gone:** deleted, removed by the host's own cleanup (Claude Code removes session
transcripts after its `cleanupPeriodDays` setting, 30 days by default), or written on another machine.

- (1) refuses an approval whose transcript is gone. An iteration that outlives the cleanup window loses its earlier
  approvals; readers that walk older history meet it sooner. Re-presenting a packet for a crossing already passed is not
  a supported step today.
- (2) keeps approvals working, with a status mark naming the ones that could not be checked. It needs the same
  turn-ledger narrowing as A(2), or a forged entry citing a missing path takes the unchecked route. About 0.5 point on top
  of A(2).
- (3) covers entries present at the upgrade only; later entries still expire with the cleanup window.

**C. Entries written before `crossing_id` existed, and entries already consumed by a crossing before the upgrade.**
`turn_identity` first shipped in beta42 (written since 4 Nov); `host_kind` and `crossing_id` shipped in beta42 (16 Dec).
An entry from beta41 or earlier, or one answering a crossing opened before the upgrade, has no `crossing_id`.

- (1) stops every project upgrading mid-iteration at the next reader check. Once reader 4 is bound, the Stop's
  source-write guard blocks code writes in an implementing iteration. Specrew's own repository is in this group today:
  all 5 entries its current iteration rests on predate `crossing_id`.
- (2) alone is the E169 hole itself: a forger leaves `crossing_id` out. Not offered on its own.
- (3) **the grandfather list**:
  - **Written once.** `specrew update` to the release that ships this records a committed list of the entries already
    present: the authorization id and a SHA-256 of the canonical entry. A later update only reports the list.
  - **Read with a hash check.** A listed entry whose hash still matches is accepted unchecked and marked so in status.
    Every later entry must pass answered mode, and an edited entry loses its place.
  - **Tracked.** The list lives in a tracked path, so review diffs show it.
  - **Weak spots.**
    - It accepts anything forged before the update runs.
    - An agent can run the update itself, so a forge-then-update sequence lands on the list; the committed diff shows
      it, but nothing prevents it.
    - A project that runs the new engine without running the update in it gets no list and falls to (1).
    - The writer sits in the update path, whose suites write the home hook files, so its tests run only in a private
      test home.
  - **Cost.** About 1.5 to 2 points, about 180 lines.

**D. The out-of-band route.** `-OutOfBandReason` writes `out_of_band = true` and a bypass record, and is used by hand when
capture missed a real approval. Under condition 1 such an entry has no turn and is refused, so remediation stops working.
The options are as for A: (1) refused, and remediation means re-typing at a fresh packet; (2) accepted, marked
out-of-band, as today plus a status and packet warning (the bypass record already exists); (3) grandfathered entries
only.

### Test fixtures

`tests/support/cited-typed-turn.ps1` is dot-sourced by 42 suites:

- its typed-turn helpers (used by 27) write transcripts under the system temporary folder, with a non-session id and no
  packet;
- its ledger-verdict helper (used by 5) hand-writes an entry with no `crossing_id`;
- its out-of-band splat (used by 7), plus 4 suites passing `-OutOfBandReason` directly, record entries with no turn.

The plan changes the helpers, not the suites. They point `CLAUDE_CONFIG_DIR` and `CODEX_HOME` at a private folder for
the process, write each transcript as the host would (a session-id-named file in the host's session folder), write a
packet line carrying the project's pending crossing marker before the typed record, and store the matching `crossing_id`.
The helper change lands as its own commit, with every touched suite green, before the binding. The lane-coverage census,
the lane guard and a full sweep run first. The CI crew's own support files are not touched.

### The Stop timing check

Reader 4 runs in the Stop hook. Once it is bound, measure the Stop's total time on a 260 MB transcript copy. Above 5 s,
the design is revisited before the change ships. The boundary sync is the enforcement point; the Stop is the early
warning, so a Stop that cannot afford the check must say so rather than skip it silently.

### Out of scope

- Renaming Specrew's Cursor detection for Grok Build, and telling Grok from Claude in the hooks (finding E186; see the open
  questions and the host-support follow-up).
- Any change to how approvals are captured: this proposal changes how recorded entries are read.

## Effort

- **Binding and readers 1 and 2 (~1.5 SP)**: conditions 1 to 3 at the sender check, red first.
- **Fixture helpers (~1 SP)**: the 42-suite helper change, its own commit.
- **Readers 3 to 8 (~1-1.5 SP)**: each with its own red case.
- **The chosen options for groups A to D (~0.5-2 SP)**: A(2) and B(2) about 1.25; C(3) about 1.5 to 2.
- **Total**: ~4-6 SP.

## Phase placement

Phase 2, Tier 1, and **required before 0.40.0 stable**, next to feature 204. The decision on groups A to D comes first,
because it decides what an upgrading project experiences.

## Open questions

1. Groups A to D: which option for each? Known so far: A(1) is not acceptable, because the maintainer approves boundaries
   on other hosts.
2. **Grok Build (formerly Cursor).** Facts from the Grok Build 2.0.25 user guide (hooks, sessions, configuration and status
   line chapters):
   - **Hooks**:
     - Grok runs a project's `.claude/settings.json` hooks and the user's `~/.claude/settings.json` hooks by default (its
       Claude compatibility, `[compat.claude] hooks = true`), and `.cursor/hooks.json` matcher groups.
     - Project hooks and the user's own hooks run only in a trusted folder (`/hooks-trust` or `--trust`); in an untrusted
       folder they are skipped silently.
     - So in a trusted Specrew project Specrew's Claude hooks run under Grok, and in an untrusted one no Specrew gate runs
       at all.
   - **Payload**:
     - Grok sends camelCase keys plus Claude's snake_case aliases: `session_id`, `transcript_path`, and `hook_event_name`
       carrying Claude's event names (`UserPromptSubmit`, `Stop`).
     - It sets `CLAUDE_PROJECT_DIR`, and also `GROK_SESSION_ID`, `GROK_HOOK_EVENT` and `GROK_WORKSPACE_ROOT`.
     - Specrew's hooks will most likely take Grok for Claude Code; the `GROK_*` variables are how to tell them apart.
   - **Transcript**:
     - `transcript_path` names Grok's own session log, `~/.grok/sessions/<url-encoded working folder>/<session id>/updates.jsonl`
       (`GROK_HOME` overrides the base). The guide calls it Grok's own update stream, which a parser for another tool's
       transcript format will not read.
     - Sessions are local JSONL: `updates.jsonl` is the authoritative conversation log and `chat_history.jsonl` holds the
       raw messages. Session ids are UUIDv7.
   - **Also**: Grok loads `.claude` skills and `CLAUDE.md` through the same compatibility, so Specrew's skills appear in
     Grok.

   Consequences:
   - **(a)** The wrong-host-identity risk is real: captured approvals are recorded as Claude approvals, with a transcript in
     another format (finding E186).
   - **(b)** Answered mode's Claude location rule refuses such an entry, because the log is not under Claude's projects
     folder.
   - **(c)** Grok Build can become a checkable host, given a reader for `updates.jsonl` and a location rule for
     `<GROK_HOME or ~/.grok>/sessions/<encoded folder>/<session id>/updates.jsonl`.
   - **(d)** An untrusted folder runs no Specrew hook, so nothing is captured or gated there; the status and the session
     orientation should say so.

   **Probe plan**: in a scratch folder with a private home, never a governed project, record one Grok session's hook
   payloads and `updates.jsonl`, confirm where a typed prompt and an assistant packet sit in it, and run a draft reader
   against it. A probe that needs the maintainer's own Grok sign-in is run by the maintainer.
3. Is the turn-ledger narrowing for A(2) and B(2) enough, or should the unchecked route also need a hook-written receipt
   at capture time?
4. Where should the grandfather list live so that every downstream `.gitignore` template keeps it tracked?

## Risks

- **Mid-iteration stops.** Whatever the defaults, an upgrading project must not be stopped without a way on. The release
  that ships this needs a walk on a project mid-iteration from an older beta.
- **Fixture churn.** 42 suites change behaviour through one helper. The helper commit lands green on its own, before any
  product change.
- **Time.** The check runs on every read. The shared result must cover it, and the Stop timing check gates the release.

## Cross-references

- Feature 207 (show-stopper fixes): finding E169 (DRIFT-070, DRIFT-072), E185; the host-order guard and its answered mode
  in `scripts/internal/bootstrap/HumanAuthorityStore.ps1`; tests in `tests/unit/review-replay-host-order.tests.ps1`
  (cases HF1 to HF10 and AN1 to AN13).
- Feature 204 (init and bootstrap, dependency upgrades): the other before-stable item.
- Composes with: 218 (Destructive-Operation Guard), for the shared concern of what an agent can do to its own records.

## Status history

- 2026-12-25: feature 207's survey after review round 14 (DRIFT-089) confirms the scope: an entry's `from_boundary`,
  `to_boundary` and `feature_ref` are not checked against the words the human typed.
- 2026-12-20: created as candidate. Split out of feature 207 by the maintainer; feature 207 keeps the guard speed-up, E185,
  the escape fix and the answered mode as a tested function with no caller.
