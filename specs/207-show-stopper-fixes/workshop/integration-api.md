# Lens: integration-api (medium)

**Feature**: 207-show-stopper-fixes
**Confirmation**: human-delegated / explicit-delegation. The maintainer typed "you decide all remaining lenses" in the
crew's session at 21:21:42 local on 2026-12-02; this lens's receipt is
`36e209776204ba59a8335cb737397aa9e4120f16ebf46e10c780b9ced075f6a2`.
**Decided by**: the crew, under that delegation. The command's shape was named to the reviewer session at 20:20 local
as a real choice with the crew's default; its reply did not change it. The maintainer was not asked; the decisions are
shown to them at the specify boundary.
**Question**: the shape of the new task-status command, and of the update path for projects on the released version.

## The Two Contracts

```text
 agent or human                    engine                              records
      |                               |                                   |
      |-- task-status <id> <status> ->|                                   |
      |                               |-- check the id is in the plan ---->|
      |                               |-- write the ledger and plan.md --->|  one step, both records
      |                               |-- write state.md if it changed --->|
      |<- what changed, in one line --|                                   |
      |   (a repeat of the same status changes nothing and says so)       |

 project on the release            specrew update (next beta)
      |                               |
      |-- long hook commands -------->|-- replaces Specrew's own entries, keeps the user's
      |                               |-- writes the short command and the project launcher
      |                               |-- the host setting carries the current rules (E36)
      |<- hook health: every command under the limit, or the update named as the fix
```

## Problem Answers

- **Who owns the contracts**: Specrew owns its commands, its files and its hook commands.
- **Outside systems whose limits must be honoured**: the host that runs the hook commands (Claude Code refuses a
  command it judges too long for Windows; its exact limit is not known, so the bound is main's own test bound of 4,095
  characters); the operating system's process launch (32,767 characters on Windows); the lint tool started through
  Node; git and the remote, for merge detection.
- **Their quotas and service levels**: not stated.

## Decisions

1. **The task-status command is an extension command**, registered beside the other lifecycle commands in both
   copies of the extension, not a new top-level `specrew` command. It finds the engine the way the boundary sync's
   wrapper does. *(crew default: fewer registration sites, and it is deployed with the commands an agent already
   uses)*
2. **Its contract**: it takes an iteration, a task id from the plan, and a status in the plan's own words (planned,
   in-progress, done, needs-rework, deferred, blocked). It writes the ledger and `plan.md`'s Status column together.
   A repeat of the same status changes nothing and keeps the earlier completion time. It is named in the state-truth
   refusal and in the before-implement packet (E07).
3. **The update path** (E01, E36): the update replaces Specrew's own hook entries, whatever their length, leaves the
   user's hooks alone, and leaves a host setting that carries the current rules. Projects reach it through the next
   beta.
4. **The hook health check** names an over-long command and gives the update as its fix (E01).
5. **The lint launch** (E05): file paths are passed relative to the project root, in batches sized by length; a
   launch that fails is caught and named. Deployed and managed files are left out (E06).
6. **Versioning**: additive. No existing command, flag or file shape changes its meaning.
7. **Compatibility is tested** by replaying a settings file in the released form through this tree's update.
8. **The workshop skill's checkpoint example runs as written** (E37), with a test that runs the example.

## Handed Forward From Earlier Lenses

- Systems and data carried over: projects deployed by 0.40.0-beta41 and by 0.40.0 (product-domain).

## Plan Obligations

The command's contract is written in `contracts/` before the tasks. The update replay and the command each get a
test through the real entry point, with a private home.
