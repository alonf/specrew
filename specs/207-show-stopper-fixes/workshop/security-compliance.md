# Lens: security-compliance (medium)

**Feature**: 207-show-stopper-fixes
**Confirmation**: human-delegated / explicit-delegation. The maintainer typed "you decide all remaining lenses" in the
crew's session at 21:21:42 local on 2026-12-02; this lens's receipt is
`f8ee05dd00fd98ff3172159d591d0095acac4022f09fad4b3cbc9fdd633aaed6`.
**Decided by**: the crew, under that delegation, with the sources named on each decision. The maintainer asked the
reviewer session to run the workshop (typed in the reviewer session at 20:14 local, relayed); its decisions are marked
*reviewer session*. The maintainer was not asked the lens's questions in the crew's session; the decisions are shown
to them at the specify boundary.
**Question**: how approvals, defers and resets are bound to the right request and reported, and what a
failed-preflight diagnosis may show.

## Trust Boundaries

```text
   the human, typing in the session                 another session / the host itself
                 |                                               |
                 v                                               v
        +---------------------------------------------------------------+
        | prompt hook: where did this turn come from?                   |
        |   typed by the human ......... may become a record            |
        |   a peer session's message ... never a record, no notice      |  <- E24, E36
        |   text the host put in ....... never a record, no notice      |
        +---------------------------------------------------------------+
                 |
                 v
        +---------------------------------------------------------------+
        | authority stores (hashes and turn identities, never the text) |
        |   a line binds only to a request of the active campaign  E15  |
        |   a write that fails is reported to the human            E19  |
        +---------------------------------------------------------------+
                 |  when a record is used
                 v
        +---------------------------------------------------------------+
        | sender check against the transcript: was the turn typed?      |
        +---------------------------------------------------------------+

   verification commands --> sealed run records (no command output kept)
                         '-> console: engine-owned facts only            <- E14
```

## Problem Answers

- **Sensitive data**: none stated. The authority records keep hashes and turn identities, not the typed text.
- **Actions that need a record**: every typed act that changes what a review or a boundary may do: an approval, a
  partial sign-off line, a reset, a defer or drop, a stop answer.
- **Threat actors**: not a hostile person. The risk is text the human did not type being taken for their line (a peer
  session's message, a turn the host injected), and a line being bound to a request it was not typed for.
- **Never logged** (`never_logged`): secrets; the text of a typed reply; the output of a verification command, unless
  a human authorised its disclosure for that one command.

## Decisions

1. **A partial sign-off line binds only to a request of the active campaign, and a spent request is cleared** (E15).
   The superseded authorization is not kept as a separate copy. *(reviewer session, 20:14)*
2. **A defer at a budget stop: the light form** (E18). The defer line and the sign-off refusal say that the partial
   sign-off line is still needed, and "run a fresh review" is said only when a round can be reached. The release
   routes of the gate are not changed. *(the maintainer: "defer and sign-off: light", typed at 20:55:47 in the 203
   crew's session by mistake, recorded by that crew and relayed by the reviewer session)*
3. **The sign-off listing names deferred and dropped findings** (E33), so a deferred major is not lost from the
   record the human signs.
4. **The reset line** (E17): a notice at capture that a reason and a run are still owed; the reason is read from the
   typed line's own tail; the menu offers the line with its reason. No withdrawal and no expiry in this feature.
   *(crew default)*
5. **A stop answer that cannot be written is reported** at every site that reaches the writer, the prompt path
   included (E19, feature 203's deferred major). It keeps failing closed.
6. **A turn the human did not type gets neither a record nor a notice** (E24), and an updated project's host setting
   carries the peer-message rule (E36). *(reviewer session, 21:06)*
7. **A failed preflight shows only what the engine itself knows** (E14): which command, its exit code, whether it
   timed out. The sealed run records and the result contract are not changed, and no command output is printed.
   *(crew default)*
8. **The Codex claim step, with the early-phrase entry (row 18), is deferred**: it fails safe, affects mixed-host
   projects only, and must land with the early-phrase entry in the approval-capture code. *(reviewer session, on its
   recommendation; the maintainer asked for an explanation and has not decided otherwise)*
9. **Identity and authorization model**: unchanged. Identity is established at the typed turn in the session; an
   authorization is local, bound to its campaign and tree.

## Handed Forward From Earlier Lenses

- Compliance regime: none (product-domain: none).
- Data residency: not stated (product-domain: not stated).

## Plan Obligations

Every binding and every report above ships as a paired test: the legitimate path works, and the wrong sender, the
wrong request or the failed write is refused or reported, with the message text asserted.
