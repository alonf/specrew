# Iteration Plan: 001

**Schema**: v1
**Spec**: [../../spec.md](../../spec.md)
**Status**: complete
**Capacity**: 2/20 story_points
**Started**: 2026-12-27
**Completed**: 2026-12-27

## Scope Summary

| Requirement | Summary | Stories |
| ----------- | ------- | ------- |
| FR-001 | Print one hail line | US1 |
| FR-002 | An empty name exits 1 | US1 |

## Tasks

| Task | Title | Requirement | Story | Effort | Owner | Owner File Globs | Status | Agent | Actual | Verdict |
| ---- | ----- | ----------- | ----- | ------ | ----- | ---------------- | ------ | ----- | ------ | ------- |
| T001 | Write the script | FR-001 | US1 | 1.0 | Implementer | hail.ps1 | done | Claude | 1.0 | |
| T002 | Test the hail and the empty name | FR-002 | US1 | 1.0 | Implementer | tests/hail.tests.ps1 | done | Claude | 1.0 | |

## Effort Model

| Setting | Value |
| ------- | ----- |
| Effort Unit | story_points |
| Capacity Per Iteration | 20 |
| Iteration Bounding | scope |
| Time Limit (hours) | n/a |
| Overcommit Threshold | 1.0 |
| Defer Strategy | manual |
| Calibration Enabled | true |

## Phase Baseline

| Phase | Estimated Effort | Notes |
| ----- | ---------------- | ----- |
| Planning | 0 | Not counted for two tasks |
| Implementation | 2 | T001 and T002 |
| Review | 0 | One round, not counted |

## Traceability Summary

- Requirements in scope: FR-001, FR-002
- User stories represented in current scope: US1

## Notes

- Option A, one script.
