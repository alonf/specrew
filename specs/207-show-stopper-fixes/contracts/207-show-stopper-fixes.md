# Contract: show-stopper fixes Public Surface

**Feature**: 207-show-stopper-fixes
**Stability**: pre-1.0 (the 0.40.0 beta line). Every change is additive: no command, flag or file shape changes its
meaning, and readers accept the shapes the released version wrote.

## Hook Commands and the Update (Iteration 1)

The update rewrites a project's hook entries; the hook health check reports on them.

### Exported Surface

| Symbol | Signature | Purpose | Errors |
| --- | --- | --- | --- |
| update (hook deploy step) | runs as today; no new flag | replaces every Specrew hook entry, whatever its length, with the short form; keeps the user's entries | a deploy failure is reported as today |
| `specrew-hook-health.ps1` | as today | adds: names each hook command over the recorded bound, a host version the bound was not measured on, and a host setting without the peer-session rule; the fix it names is the update | never throws on an unreadable settings file; reports it |
| Claude host manifest | a recorded bound value | the bound with its measured version, date and margin | — |

### Invariants

- After the update, no Specrew hook command is over the recorded bound, and no user hook changed.
- The health check never calls a host version safe that the bound was not measured on.

## The Lint Step of a Boundary Sync (Iteration 1)

### Exported Surface

| Symbol | Signature | Purpose | Errors |
| --- | --- | --- | --- |
| boundary sync | as today | lint runs in batches under 8,000 characters, on paths relative to the project root | a launch that cannot start: one message naming the reason and one step; a single path over the limit: named, not looped |
| boundary sync `-PreflightOnly` | as today | lint reports and repairs nothing | — |
| working-tree check | as today | exempts files the same run repaired that were clean before it, and names them; lists other paths, 20 at most, then "and N more" | — |

### Invariants

- The findings of a batched run equal those of a single run on the same files.
- A preflight-only run changes no file.

## Task Progress (Iteration 1 for Reading; Iteration 2 for the Command)

### Exported Surface

| Symbol | Signature | Purpose | Errors |
| --- | --- | --- | --- |
| task-progress read | as today | reports progress; writes nothing; an iteration without a ledger reads as "no ledger yet" | — |
| task-status command (iteration 2) | an iteration, a plan task id, a status in the plan's words | writes the ledger and the plan's Status column together; a repeat changes nothing | an unknown id or status word: refused, the valid ones named, nothing written |

### Invariants

- A session start on an active iteration changes no tracked file.
- The task-status command's line in the state-truth refusal runs as written from the project root on Windows, Linux
  and macOS.

## Later Iterations

The sign-off gate and listing, the typed lines (partial sign-off, reset, defer, stop answer), the notices, the
reviewer authorization and the next-step line are specified in the spec (FR-016 to FR-043, FR-053 to FR-057) and get
their contract sections at the design analysis of the iteration that changes them.
