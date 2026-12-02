# Lens: requirements-nfr (medium)

**Feature**: 207-show-stopper-fixes
**Confirmation**: human-delegated / explicit-delegation. The maintainer typed "you decide all remaining lenses" in the
crew's session at 21:21:42 local on 2026-12-02; this lens's receipt is
`81b7ef7463550eb071d4226dee20a81bc74d76cd2819519d76a973336d69ad44`.
**Decided by**: the crew, under that delegation. The lens was presented to the maintainer in full before they
delegated it; nothing in it was changed by them.
**Question**: which qualities drive the design of every fix, and how each is proven.

## Quality Priorities

```text
 Priority  Quality that drives the design             Proven by
 --------  -----------------------------------------  ------------------------------------------
    1      Records stay true about who decided what   no fix lets a record name the wrong sender,
                                                      request or iteration; a test per binding
    2      Every refusal can be acted on              it says what it found, names the files,
                                                      gives one next step; a test per changed text
    3      Projects on the release keep working       an update replay from a released-form
                                                      project, with no hand migration
    4      Platform limits are respected              hook commands and lint launches stay under
                                                      the Windows length limits; measured in tests
    5      Reading state never writes it              a session start leaves git status unchanged
 --------  -----------------------------------------  ------------------------------------------
 Not driving: speed (no time budget changes), new capabilities
```

When two conflict the higher one wins: a smoother message never weakens a truthful record.

## Decisions

1. **Design drivers**: the five qualities above, in that order. *(crew default, shown to the maintainer)*
2. **Mandatory constraints**: the maintainer's home hook files never change; failing test first and one bug per fix
   commit; the same behaviour on Windows, Linux and macOS; nothing private in the public repository. *(the
   maintainer's start rules for this feature)*
3. **Measurable thresholds**: every host's hook command stays under 4,095 characters, the bound main's existing test
   uses; each lint launch stays under a stated limit below 32,767 characters; a refusal that lists paths caps the list
   and says how many more there are; a session start on an active iteration changes no tracked file. *(crew default)*
4. **Unknown enough to clarify**: which review run the derived independent-review block should name (E10), and how the
   next iteration picks up a carried task (E09). Both are settled at the design-analysis step of the iteration that
   holds them, not here.
5. **Proof beyond the happy path**: an end-to-end replay of a sign-off, retro and closeout on a project built from
   this feature's build, with a carried task and a deferred finding, and no workaround (E34). Each fix also has its own
   failing test first.
6. **Out of scope for the first iteration**: everything the scope record places in iterations 2 and 3.
7. **Expected failures** (`expected_failures`): a launch that fails, a store that cannot be read, and an answer that
   cannot be written. Each is reported to the human, never silent.
8. **Service level and alerting** (`slo_alerting`): none stated.

## Handed Forward From Earlier Lenses

- Compliance obligations that become requirements: none (product-domain: none).

## Plan Obligations

The plan lists the five drivers apart from the qualities that do not drive, turns each threshold into a success
criterion, and names the test or the replay step that proves it.
