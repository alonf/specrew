# Lens: architecture-core (light)

**Feature**: 207-show-stopper-fixes
**Confirmation**: human-delegated / explicit-delegation. The maintainer typed "you decide all remaining lenses" in the
crew's session at 21:21:42 local on 2026-12-02; this lens's receipt is
`db036b780e8f1a39a43887c688b68417529d455d4d1d52540f1a5f2ee9d2c5f4`.
**Decided by**: the crew, under that delegation, with the sources named on each decision. The maintainer was not
asked; the decisions are shown to them at the specify boundary, and the structure of each iteration's fixes is
designed with them at that iteration's design-analysis step.
**Question**: where collected refusals live, and making the read of task progress stop writing.

## The Structure the Fixes Sit In

```text
 host (Claude Code, Codex, Copilot, Cursor, Antigravity)
     |  hook command  -> project launcher -> dispatcher            E01, E36
     v
 hook providers:  bootstrap (session start) .... reads state, writes nothing     E13, E29
                  conformance (Stop) ........... one instruction per block       E28
                  handover / authority stores .. typed turns only                E15, E17, E19, E24-E26
     |
     v
 governed commands
   boundary sync:  lint gate -> working-tree and task checks -> state-truth      E05, E06, E20, E12, E22
   validator ....  review record, deferred task, defer entry, review block       E08-E11, E23
   task status ..  the one writer of the ledger and plan.md's Status             E07
   review .......  preflight diagnosis, sign-off gate and listing                E14, E18, E33
   update, hook health                                                           E01
```

## Decisions

1. **Design method: the existing structure is kept.** The engine is a layered set of scripts: host hooks, a
   dispatcher, providers and stores, and the governed commands. Every fix is made inside the module that owns the
   behaviour. No new layer and no new decomposition style. *(crew default)*
2. **Refusals collected: the light form** (E22). The state-truth gate's issues are joined to the list the preflight
   already collects, and the state-truth check runs before the preflight-only return. The other gates keep stopping
   on their own failure. *(reviewer session, 21:06)*
3. **The read of task progress stops writing** (E13). Asking for a summary no longer rewrites the ledger or stamps
   `state.md`; only a change to a task entry writes. This one change ends the session-start faces of the three
   reported defects. It changes what one function promises, so its callers are listed and covered. *(crew default)*
4. **Volatile things stay data**: the list of execution records, the managed paths the lint step leaves alone, and the
   host settings are lists or manifests, not conditions spread through the code.
5. **One helper for one question.** Where two sites ask the same thing (is this path managed; did every gating finding
   get an answer; is this turn typed), they call one function.
6. **The simplest reversible option wins** where two would do: an exclusion in the engine before a scaffolded ignore
   file (E06); changed texts before a changed route (E18).

## Carried From Feature 203's Retro

A fix that adds a report or a fallback on one branch lists, in its commit, every branch that reaches the same
writer, and covers each.

## Plan Obligations

Each iteration's design analysis names the functions whose contract changes (the task-progress read, the task-status
writer) and every caller of each.
