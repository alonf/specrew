# Tasks: Hail script

**Input**: [plan.md](plan.md), [spec.md](spec.md)

## Phase 1: User Story 1 - Print a hail (Priority: P1)

- [x] T001 [US1] Write `hail.ps1`: print `Hello, <name>!`, exit 1 for an empty name (FR-001, FR-002, SC-001)
- [x] T002 [US1] Test both in `tests/hail.tests.ps1` (FR-001, FR-002, SC-001, SC-002)

## Dependencies

T002 needs T001.

## Traceability

| Requirement | Tasks |
| ----------- | ----- |
| FR-001 | T001, T002 |
| FR-002 | T001, T002 |
| SC-001 | T001, T002 |
| SC-002 | T002 |

Checked both ways: no task without a requirement and no requirement without a task.
