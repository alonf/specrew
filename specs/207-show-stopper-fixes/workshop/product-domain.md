# Product-Domain Record: 207-show-stopper-fixes

**Depth**: Light · **Confirmed**: by the maintainer's typed replies, 2026-12-02 (21:00:52 and 21:03:24 local) ·
**Scope**: feature_standalone

**Why Light**: a fix feature in a known product. Every item was found and diagnosed before the feature existed, and
nothing changes who Specrew is for, so alternatives, competition and business-model discovery have nothing to decide.
The depth was proposed by the crew and shown twice; the maintainer did not change it. *(assumed)*

## The Maintainer's Words

Typed in the crew's session at 21:00:52 local on 2026-12-02, in answer to the product-domain question:

> Same product as before: Specrew itself. This feature fixes the bugs we found, makes the user experience better and the
> SDLC smooth. No compliance regime applies.

The crew folded these words into the summary below, showed it, and the maintainer closed the stage with "move on"
(21:03:24 local).

## Who Is Affected

- The product is Specrew itself, the same product as the earlier features. *(known: the maintainer's words)*
- People running a project on the released version (0.40.0-beta41 and 0.40.0), above all on Windows with Claude Code,
  and with Codex as the writer. *(known: the sightings in the feature 203 hand-back note)*
- The agent that has to act on a refusal. *(known)*
- The maintainer, as release owner. *(known)*
- Crews working on Specrew itself. *(known)*

## Pain and Current Workaround

A project on the release stops, or goes on only at a cost: a hand edit of a governed record, an internal script run by
hand, a workaround supplied by the Specrew crews, or a misleading record. *(known)*

The purpose, in the maintainer's words: fix the bugs that were found, make the user experience better, and make the
development lifecycle smooth. So the scope covers annoyances as well as outright show stoppers. *(known)*

## Scope

Every row of the reviewer session's list of nineteen open problems except rows 14 and 15. The maintainer's words,
typed in the reviewer session at 20:06 local on 2026-12-02 and relayed: "so I would do all but 14 and 15, and maybe
18". Row 18 stays out on the reviewer session's recommendation unless the maintainer says otherwise. *(known)*

The entries, re-read against main at `52d8c3ef1` and given ids E01 to E34, are in `workshop/scope-evidence.md`. The
exact set is approved at the specify boundary.

That the scope fits three iterations of about twenty points each is *assumed*: the crew's sizes total 63.5 to 66.5
points before review rework.

## Non-Goals

- Machine names and local paths in tracked files (row 14: "I do not care so much, we can postponde"). *(known)*
- The journal fault-injection concurrency sighting (row 15: "we can leave with it"). *(known)*
- The Codex claim step with the early-phrase entry (row 18: "explain"; pending). *(known)*
- An interim beta before this feature ("beta: wait for the fix", 20:10 local, relayed). *(known)*
- A full backward returned-to-execution route: the review-record deadlock is fixed with corrected advice and a
  validator exception. This is the reviewer session's choice under the maintainer's delegation of 20:14 local, shown to
  the maintainer at the specify boundary. *(assumed)*
- The follow-up feature's and bug bash 2's items. *(known)*

## Constraints

- The maintainer's home hook files never change; they are hashed before and after anything that could write them.
- The installed module's start, update and init are never run in this worktree.
- Local only until the maintainer says push; never main; no pull request without their word.
- Public repository: no profile paths, machine names, addresses or downstream project names in anything committed.
- Failing test first, one bug per fix commit. No rerun exceptions.
- The pin decision comes before the first engine edit.

All *(known: the maintainer's start rules for this feature, 2026-12-02)*.

## Rollout

The fixes reach projects through the next beta, cut only after this feature merges, and then through `specrew update`.
The release notes say that every Windows project hosted on Claude Code must update. *(known for the beta; assumed for
the update path until the replay test proves it)*

## Handed Forward to Later Lenses

| Area | Answer | Source |
| --- | --- | --- |
| Compliance or regulatory regime | none | the maintainer's words |
| Data residency | not stated | recommended, shown, not changed |
| Systems and data to carry over | projects deployed by 0.40.0-beta41 and by 0.40.0 keep working through `specrew update`, with their existing hook settings, workshop state and sign-off stores | recommended, shown, not changed |
| Where it must run | Windows, Linux and macOS on PowerShell 7; Claude Code, Codex, Copilot, Cursor and Antigravity | recommended, shown, not changed |
| Who operates it, and when | not stated | recommended, shown, not changed |
| Budget | not stated | recommended, shown, not changed |

## Skipped at Light Depth

- Alternatives and competitors: a fix feature has no alternative product to beat.
- Outcomes and metrics: defined by the spec's success criteria and by the end-to-end replay of a sign-off, retro and
  closeout with no workaround.
