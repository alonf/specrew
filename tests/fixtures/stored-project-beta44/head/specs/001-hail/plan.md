# Implementation Plan: Hail script

**Branch**: `001-hail` | **Date**: 2026-12-27 | **Spec**: file:///C:/specrew-seed-tmp/specrew-walk-layer1-claude-ad073f03/project/specs/001-hail/spec.md

## Summary

One PowerShell script, `hail.ps1`, prints `Hello, <name>!` and exits 1 for an empty name. The design is Option A.

## Technical Context

- **Language/Version**: PowerShell 7
- **Primary Dependencies**: none added
- **Testing**: one test script, `tests/hail.tests.ps1`
- **Target Platform**: the owner's machine

## Constitution Check

Spec first, one human approval per boundary, no new dependency: met.

## Project Structure

```text
hail.ps1
tests/hail.tests.ps1
```

## Requirement to Test Mapping

| Requirement | Test | Evidence |
| ----------- | ---- | -------- |
| FR-001 | prints one hail line | SC-001 |
| FR-002 | an empty name exits 1 | SC-002 |

## Effort

2 story points of a capacity of 20: T001 (1) and T002 (1).

## Review budget

```yaml
iteration-001:
  rounds: 2
  host_order: [claude]
  infra_failure_cap: 2
```
