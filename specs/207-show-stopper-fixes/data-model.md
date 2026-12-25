# Data Model: show-stopper fixes

**Feature**: 207-show-stopper-fixes
**Date**: 2026-12-05
**Purpose**: The records the fixes read and write. No new store is added and nothing is migrated: every record keeps
its file and its shape, and readers accept the shapes the released version wrote.

## Entity: Hook-Command Bound

**Purpose**: the length a hook command must stay under on a host, and the facts of its measurement (E01).

### Attributes

| Attribute | Type | Required | Validation Rules | Description |
| --- | --- | --- | --- | --- |
| `max_length` | integer | yes | positive; 20% under `largest_accepted` | the bound tests and the health check use |
| `largest_accepted` | integer | yes | below `smallest_refused` | the longest command proven to run |
| `smallest_refused` | integer | yes | above `largest_accepted` | the shortest command the host refused |
| `host_version` | string | yes | the host's reported version | what the measurement was made on |
| `measured_on` | date | yes | ISO date | when |

### Lifecycle / Relationships

Recorded once in the Claude host manifest from a measurement in a throwaway folder; read by the length test and the
hook health check. A host version other than `host_version` is named by the health check as not measured.

## Entity: Hook Entry and Host Setting

**Purpose**: a project's hook command for one event, and the per-host rules it runs with (E01, E36).

### Attributes

| Attribute | Type | Required | Validation Rules | Description |
| --- | --- | --- | --- | --- |
| command | string | yes | under the bound; names the project launcher | what the host runs |
| owner | Specrew or user | derived | Specrew when the command names the dispatcher or the launcher | decides whether the update may replace it |
| origin rules | list | yes | includes the peer-session rule | how a turn's sender is classed |

### Lifecycle / Relationships

Written by the update path, which replaces Specrew's own entries and keeps the user's; read by the hook health check.

## Entity: Lint Run

**Purpose**: one lint step of a boundary sync (E05, E06, E20, E44).

### Attributes

| Attribute | Type | Required | Validation Rules | Description |
| --- | --- | --- | --- | --- |
| changed files | list of relative paths | yes | the project's own changed Markdown | what is linted |
| left alone | count and reason | yes | from the managed-path set | reported once |
| batches | list | yes | each command line under 8,000 characters | how the tool is launched |
| repaired files | list | yes | empty in preflight-only mode | handed to the working-tree check |
| findings | list | yes | as one run would report them | what remains to fix |

### Lifecycle / Relationships

Transient: produced and consumed inside one sync. The repaired files that were clean before the run are exempt in
that sync's working-tree check.

## Entity: Task Ledger and Plan Status Column

**Purpose**: the two records of a task's status (E07, E13).

### Attributes

| Attribute | Type | Required | Validation Rules | Description |
| --- | --- | --- | --- | --- |
| task id | string | yes | an id in the iteration's plan | which task |
| status | enum | yes | planned, in-progress, done, needs-rework, deferred, blocked | the plan's own words |
| completed at | timestamp | when done | kept when the same status is set again | when it was done |

### Lifecycle / Relationships

Reading progress writes nothing. A status change writes the ledger and the plan's Status column together; a boundary
sync writes only when a task entry changed. An iteration with no ledger is read as "no ledger yet" and the first
write creates it.

## Entity: Iteration State Record

**Purpose**: the iteration's phase and progress (`state.md`) (E13).

### Lifecycle / Relationships

Written only when its content changes. The phase is never invented when none is set; the progress check accepts the
plan phase. A finished iteration stays finished at a session start.

## Entity: Verification Plan Command

**Purpose**: one command the review preflight runs (E03, E04).

### Attributes

| Attribute | Type | Required | Validation Rules | Description |
| --- | --- | --- | --- | --- |
| command id | string | yes | named by the lane guard | identity |
| arguments | string | yes | every test file named literally | what runs |
| label | string | yes | describes the suites it runs | what a reader sees |
| failure text | text | when red | the failed suite's last lines kept | what the result shows |

### Lifecycle / Relationships

The governance command finds the active iteration from the session state and, with none active, validates the
changed scope.

## Later Iterations

The sign-off request, the partial sign-off authorization, the sign-off listing, the reset approval, the stop answer,
the defer entry, the review record's independent-review block, the feature claim and the reviewer catalog row are
described at the design analysis of the iteration that changes them (iterations 2 to 4); in each, readers accept the
released shape and nothing is migrated.
