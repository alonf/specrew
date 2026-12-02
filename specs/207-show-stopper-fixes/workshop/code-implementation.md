# Lens: code-implementation (light)

**Feature**: 207-show-stopper-fixes
**Confirmation**: human-delegated / explicit-delegation. The maintainer typed "you decide all remaining lenses" in the
crew's session at 21:21:42 local on 2026-12-02; this lens's receipt is
`74fa3b858e09997694c1825344541caad3d5c6b495138411a852f887f88af3d9`.
**Decided by**: the crew, under that delegation. The reviewer host is the maintainer's own choice, typed with the
agenda confirmation at 21:08:58 local. The rest was sent to the reviewer session at 20:20 local as the crew's
default, and its reply changed nothing in it.
**Question**: the coding rules for the fixes, and the reviewer host.

## Source of the Code Rules

No new guideline and no example project. Feature 207 inherits feature 203's manifest
(`specs/203-beta5-stabilization/implementation-rules.yml`); its own manifest is
`specs/207-show-stopper-fixes/implementation-rules.yml`. The stack is unchanged: PowerShell 7, Markdown, YAML and
JSON, with GitHub Actions YAML for CI. No new dependency.

```text
 203 manifest (catalog rules and their decisions)
   |-- carried unchanged: naming, small functions, composition without a framework, closed records,
   |                      immutable facts, create-new writes, StrictMode errors, validation at the
   |                      boundary, no secret retries, no new dependency
   '-- custom rules for 207: 10 (seven carried from 203 and reworded for this feature, three new)
```

## Custom Rules for This Feature

Carried from feature 203:

1. **Mirror parity**: a change to a script under `extensions/specrew-speckit` syncs its `.specify` mirror and the
   mirror's hash record in the same commit.
2. **Shipped file list**: every new shipped file joins the module's file list in the commit that creates it.
3. **Born clean**: every template, prompt, skill or refocus text touched passes the self-leak lint from its first
   commit.
4. **Scratch probes only**: host and init command-line probes run in scratch folders, never in a governed folder.
5. **Paired tests for honesty rules**: the legitimate path works and the abuse path fails, with the message text
   asserted.
6. **Wording for people**: text shown to a person shows ids with their titles and passes the banned-noun check; text a
   hook blocks with is written for a human.
7. **Test files are classified**: every new test file is a census suite named in a lane, or joins the reviewed
   non-suite list, in the same commit.

New for this feature:

1. **Failing test first, one bug per fix commit**: the test commit states its red count; the fix follows.
2. **Private home in tests**: a test that reaches the updater, init, start, the hooks command or the deployer runs
   with a private home; npm is never called against the real cache.
3. **Sibling branches**: a fix that adds a report or a fallback on one branch lists every branch that reaches the same
   writer and covers each (feature 203 iteration 002's retro, lesson 4).

## Dependency Policy

Use the existing tools. No new dependency.

## Reviewer

Codex, chosen by the maintainer ("confirm, codex", typed at 21:08:58 local on 2026-12-02; the agenda receipt
`99e17c9e6f3ca3ca7fe2ee61db3187181cf4af135283a4f239ce218a6bce7d5a` is the authorization reference). The writer is
Claude, so the reviewer is a different host. Known from earlier features: codex delivers its findings in a file with
an empty console, which the engine may label partial while still harvesting them.
