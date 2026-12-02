# Lens: ui-ux (light)

**Feature**: 207-show-stopper-fixes
**Confirmation**: human-delegated / explicit-delegation. The maintainer typed "you decide all remaining lenses" in the
crew's session at 21:21:42 local on 2026-12-02; this lens's receipt is
`c1b98b756ec4da2516a447861ceeea041d22bad62801454227212733a71ff0c7`.
**Decided by**: the crew, under that delegation. The default below was sent to the reviewer session at 20:20 local,
and its reply changed nothing in it. The maintainer was not asked; it is shown to them at the specify boundary.
**Question**: the standard that every changed refusal and notice text must meet.

## What the Interface Is

This feature has no screen. Its interface is text in a terminal: the refusals, notices and packets the engine prints,
and the lines a human types back. The readers are the people product-domain names and the agent that must act on a
refusal.

## The Form of a Refusal

```text
 +--------------------------------------------------------------------+
 | <what could not be done, in the project's own terms>               |
 |                                                                    |
 | What I found:   <the state that caused it, with the files;         |
 |                  a long list is cut, with "and N more">            |
 | Your work:      <said only when true: answers and work are safe>   |
 | Next step:      <one command to run, or one line to type>          |
 +--------------------------------------------------------------------+
```

## Decisions

1. **Source of truth for the texts**: text only. The standard is the project's existing rule for refusals shown to a
   human (they state what could not be completed, do not blame the tool, say the work is safe when that is true, and
   give one recovery action), with proposal 142's amendment: a refusal names what it found and its repair.
   *(crew default)*
2. **Every refusal this feature changes follows the form above**: what it found, the files by name, one next step. It
   never gives a bare code where a sentence is owed, and never a count where the paths are known (E12, E14, E23, E11,
   E17, E18).
3. **One block, one instruction**: a Stop block never carries two orders that cannot both be followed (E28).
4. **A notice is addressed only to the person who typed**: a turn the human did not type produces no "your reply was
   not recorded" notice (E24), and a notice names the peer session when one is known (E25).
5. **A capture line follows the approval's own instructions** instead of ordering the next stage (E26).
6. **Interruption and recovery**: a packet names the iteration it is about (E27); a dashboard and the identity file
   say what is true after a verdict (E30, E31).
7. **Accessibility and language**: plain words, no dependence on colour, task and requirement ids shown with their
   titles, and none of the machinery nouns the project's wording check bans.
8. **Users of the interface**: the users product-domain names, on the terminals the repository targets.

## Not Applicable

Client or server data operations, loading and offline states, and where UI state lives: there is no application
screen.

## Plan Obligations

Each changed text gets a message-content test. The wording check for banned nouns runs on every new or changed text.
