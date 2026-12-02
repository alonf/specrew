# Lens: data-storage (light)

**Feature**: 207-show-stopper-fixes
**Confirmation**: human-delegated / explicit-delegation. The maintainer typed "you decide all remaining lenses" in the
crew's session at 21:21:42 local on 2026-12-02; this lens's receipt is
`a56bb559c05d672881c627c16ecc9e38302d564bdcdc2038e41b58cbb7d6095e`.
**Decided by**: the crew, under that delegation. The defaults below were sent to the reviewer session at 20:20 local,
and its reply changed nothing in them. The maintainer was not asked; the decisions are shown to them at the specify
boundary.
**Question**: whether stored records are read tolerantly or migrated.

## The Records This Feature Touches

```text
 specs/<feature>/iterations/<NNN>/
   plan.md ................ Tasks table, Status column  \  two records of one fact today;
   tasks-progress.yml ..... the task ledger             /  the task-status command writes both (E07)
   state.md ............... written only when a task entry changes (E13)
   review.md .............. gap lines cite a defer entry (E11); a deferred task row passes the retro (E09)
   .specrew-iteration-seal.json ... joins the list of execution records (E16)

 .squad/decisions.md ...... defer entries; either slash accepted in paths (E11)
 .squad/active-features.yml ... claims of merged features are released (E21)

 .specrew/review/ (per machine, not in git)
   signoff-gate/pending-override.json ... cleared once spent; read only for the active campaign (E15)
   signoff listing ........ gains a kind for deferred and dropped findings (E33)
   allowance-reset/ ....... the typed line's tail is read as the reason (E17)
```

## Decisions

1. **No new store.** Every record stays the file it is today (Markdown, YAML, JSON, JSON lines).
2. **Tolerant reading, no migration.** A reader ignores or clears a leftover request from another campaign, accepts
   either slash in a defer entry, and treats a listing without the new kind as it does today. No project is asked to
   convert a file. *(crew default)*
3. **One fact, two records, one writer.** A task's status lives in the ledger and in `plan.md`'s Status column; the
   task-status command writes both in one step, with the plan's status words. *(crew default)*
4. **Retention.** A spent sign-off request is removed when its sign-off uses it. A superseded authorization is not
   kept as a separate copy. *(reviewer session, 20:14)*
5. **Data inventory**: the data the spec's entities name. **Sensitivity**: no sensitive data stated. **Volume and
   growth**: not stated.
6. **Consistency**: the atomic write-then-rename the stores use today; no lock framework is added.

## Handed Forward From Earlier Lenses

- Data residency: not stated (product-domain: not stated).
- Systems and data carried over: projects deployed by 0.40.0-beta41 and by 0.40.0 keep working through
  `specrew update`, with their existing hook settings, workshop state and sign-off stores (product-domain).

## Plan Obligations

Each tolerant reader gets a test with an old-shape file from the release. No task writes a migration.
