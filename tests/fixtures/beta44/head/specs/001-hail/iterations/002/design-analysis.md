# Design Analysis: Hail script, iteration 002

**Feature**: 001-hail
**Iteration**: 002
**Date**: 2026-12-27
**Spec**: file:///C:/specrew-seed-tmp/specrew-walk-layer1-claude-ad073f03/project/specs/001-hail/spec.md

## Problem Framing

The owner retypes hails. One local script takes a name and prints one line; an empty name must fail visibly.

## Key Design Decision Points

1. Where the empty-name check lives.
2. How the test observes the exit code.

## Alternatives

### Option A: Simplest

**Approach**: One script with an inline check and one output line.
**Architectural pattern**: Single script
**Quality features considered**: requirements (exact output, exit code) and code rules.
**Effort estimate**: 1 story point
**Reversibility cost**: Low
**Trade-offs**:

- (+) Nothing to learn, one file
- (-) No reusable function

**Design principle / why this matters**: Fewest parts; the script is the contract.

**Recommended for**: a one-person local tool.

**Diagram**:

```mermaid
flowchart LR
  N[Name] --> C{Empty?} --> O[Hail or exit 1]
```
### Option B: Reasonable

**Approach**: A function in a module, called by a thin script.
**Architectural pattern**: Function plus entry script
**Quality features considered**: requirements (exact output, exit code) and code rules.
**Effort estimate**: 2 story points
**Reversibility cost**: Low
**Trade-offs**:

- (+) The function can be reused
- (-) Two files for one line of output

**Design principle / why this matters**: Separates the entry point from the logic.

**Recommended for**: a one-person local tool.

**Diagram**:

```mermaid
flowchart LR
  N[Name] --> S[Script] --> M[Function] --> O[Hail]
```
By-the-book is not meaningfully distinct from Reasonable for a one-line script, so it is not offered.

## Applicable Lenses

- **requirements-nfr**
  - Addressed: see Option A Approach, the empty-name check.
- **code-implementation**
  - Addressed: see Option A Trade-offs, one file and no dependency.

## Crew Recommendation

**Recommended: Option A.**

The output is one line, so a second file adds nothing.

## Human Decision

- **Decision verdict**: approved for plan with Option A
- **Chosen option**: Option A
- **Reason**: One line of output needs one file.
- **Modifications**: None
- **Design-analysis draft commit**: `8dbead7`
- **Decision recorded in commit**: `8c219d0`