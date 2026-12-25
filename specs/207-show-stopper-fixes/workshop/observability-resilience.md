# Lens: observability-resilience (light)

**Feature**: 207-show-stopper-fixes
**Confirmation**: human-delegated / explicit-delegation. The maintainer typed "you decide all remaining lenses" in the
crew's session at 21:21:42 local on 2026-12-02; this lens's receipt is
`7701ef9e8b821e8e68282f5b38e3532e15b0b0a579f583d6dba706e729429e74`.
**Decided by**: the crew, under that delegation. The defaults below were sent to the reviewer session at 20:20 local,
and its reply changed nothing in them. The maintainer was not asked; the decisions are shown to them at the specify
boundary.
**Question**: what a failed check shows on the console, and what the lane results keep.

## What a Failure Shows

```text
 a check fails
     |
     +-- review preflight ...... console: the command's id, its exit code, timed out or not,
     |                           the environment names the plan allowed          (E14)
     |                           saved run record: unchanged, no command output
     |
     +-- a plan or lane command  the failed suite's last lines are kept in the lane result  (E03)
     |
     +-- boundary sync ......... the refusal names its files; state-truth issues arrive with
     |                           the preflight's, in one list                    (E12, E22)
     |
     +-- lint launch ........... a launch that cannot start is caught and named, with the
     |                           step to take                                    (E05)
     |
     '-- a stop answer or other typed line that cannot be written: said to the human
                                 in that turn, never silent                      (E19)
```

## Decisions

1. **What must be reported**: every failure above, in the place the person is already looking. *(crew default)*
2. **Correlation**: the existing ids are used (campaign, run, command id, finding id). No new id.
3. **Health checks**: the hook health check gains the command-length check (E01). No other check is added.
4. **Expected errors** are a failed launch, a store that cannot be read, and a write that fails; each becomes a
   reported outcome. A contradiction between authority records stays an exceptional error that fails closed.
5. **Retries and timeouts**: no new retry. The lint step runs in batches; a batch that fails stops the step with its
   reason. The preflight timeout is sized from a measured run.
6. **Cost, and what is not logged**: the console gains a few lines per failure. The text of typed replies and the
   output of verification commands are not logged.

## Handed Forward From Earlier Lenses

- Who operates it, and when: not stated (product-domain).
- Budget: not stated (product-domain).
- Service level and alerting: none stated (requirements-nfr).
- Expected failures: a launch that fails, a store that cannot be read, an answer that cannot be written; each
  reported, never silent (requirements-nfr).
- Never logged: secrets, the text of a typed reply, and command output without an authorised disclosure
  (security-compliance).
- What an operator must diagnose: which check failed, whether it exited or timed out, and which files a refusal is
  about (devops-operations).

## Plan Obligations

Each report gets a test that makes the failure happen through the real entry point and asserts the text shown.
