# Feature Specification: Hail script

**Feature Branch**: `001-hail`
**Created**: 2026-01-01
**Status**: Draft
**Input**: User description: "A tiny script that prints a hail."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Print a hail (Priority: P1)

The owner runs the script with a name and sees one hail line.

**Why this priority**: It is the whole feature.

**Independent Test**: Run `hail.ps1 -Name Ada` and read the output.

**Acceptance Scenarios**:

1. **Given** a name, **When** the script runs with it, **Then** it prints `Hello, Ada!` and exits 0.
2. **Given** an empty name, **When** the script runs, **Then** it prints an error and exits 1.

### Edge Cases

- A name of spaces only counts as empty.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The script MUST print `Hello, <name>!` on one line for the name it is given.
- **FR-002**: The script MUST print an error and exit 1 when the name is empty.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Running the script with a name prints exactly one line, the hail.
- **SC-002**: Running it with an empty name exits 1.

## Assumptions

- PowerShell 7 is installed. No regulation applies. No new dependency. Single local user.

## Clarifications

### Session 2026-12-27

- Q: Does a name of spaces only count as empty? -> A: Yes, as FR-002 says. Nothing else was open, so no more questions were asked.
