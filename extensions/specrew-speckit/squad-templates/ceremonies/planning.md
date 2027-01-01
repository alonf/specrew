# Specrew: Planning

**Type**: Ceremony  
**Schema**: v1  
**Status**: Active governance template

## Purpose

Turn approved scope into an executable iteration plan without breaking spec authority, traceability, or lifecycle rules.

## Trigger

- Start of an iteration
- Re-planning after an abandonment or review-driven re-entry to execution
- Any time scope changes require a new approved plan before execution continues

## Participants

| Role | Responsibility |
| ---- | -------------- |
| Planner | Leads decomposition, estimates effort, and drafts the task table |
| Spec Steward | Runs the spec-authority and traceability gates |
| Implementer | Flags execution risks, hidden dependencies, and sequencing issues |
| Project Owner (optional) | Approves plan exceptions, overcommit, and architectural trade-offs when a non-baseline approver is needed |

## Required Inputs

| Input | Source | Description |
| ----- | ------ | ----------- |
| Spec requirements | `specs/NNN-feature/spec.md` | Authoritative FRs, user stories, and constraints in scope |
| Iteration config | `.specrew/iteration-config.yml` | Capacity, effort unit, and overcommit threshold |
| Role assignments | `.specrew/role-assignments.yml` | Available owners for execution and review |
| Prior retro/review | Previous iteration artifacts | Calibration, carryover work, and process corrections |
| Pre-planning spike results | Research notes / decisions | Required architecture-risk answers before task assignment |

## Ceremony Method

### 1. Pre-planning gate

Before drafting tasks, confirm:

1. required architecture-risk spikes are complete
2. the scope is named explicitly by requirement ID
3. any carryover or deferred work is still valid against the current spec

If one of these is false, do not produce a plan.

### 2. Requirement slicing

For each in-scope requirement:

1. identify deliverables
2. identify enabling work that is still traceable to that requirement
3. note dependencies and ordering constraints
4. flag any work that belongs in a different iteration instead of sneaking it in

### 3. Task decomposition and ownership

Build a single `## Tasks` table in `plan.md`.

Initialize the artifact first when no plan exists yet:

```powershell
pwsh -File .\.specify\extensions\specrew-speckit\scripts\scaffold-iteration-plan.ps1 `
  -SpecPath .\specs\NNN-feature\spec.md `
  -IterationNumber NNN `
  -RequirementScope FR-001,FR-002
```

The scaffold creates a contract-aligned planning stub with:

- metadata prefilled from the spec and iteration config
- a scope summary table derived from the selected requirements
- an empty task table ready for decomposition
- an effort-model snapshot copied from `.specrew/iteration-config.yml`
- a phase-baseline section and traceability summary to complete during planning

Every task must include:

- task ID
- title
- requirement reference
- story reference
- effort
- owner
- initial status

Owners are role names, not agent nicknames.

### 4. Estimation and phase variance setup

Estimate effort twice:

1. **task level** for the task table
2. **phase level** for planning, discovery/spikes, implementation, review, and expected rework

This creates the baseline the retrospective will compare against.

### 5. Hard governance gates

The planning ceremony does not finish until all checks pass:

1. **Spec authority**: every task maps to an in-scope requirement
2. **Traceability**: no orphan tasks, no uncovered in-scope requirements
3. **Capacity**: total effort is within threshold or explicitly approved
4. **Lifecycle readiness**: the plan can transition to execution without missing required artifacts
5. **Review budget**: the feature plan's `## Review budget` section (`specs/NNN-feature/plan.md`, FR-001) states this
   iteration's rounds and reviewer host order, within `co_review_max_rounds`; the plan sync refuses a budget above it

Use `specrew-capacity-planning` to pressure-test estimates and `specrew-traceability-check` before approval.
If the plan is over capacity, record the explicit defer recommendation against the lowest-priority requirement slices before any approval decision is made.

### 6. Plan output

Write or update `iterations/NNN/plan.md` with:

- metadata (`Schema`, `Status`, `Capacity`, `Started`, `Completed`, `Before a Release`)
- `**Before a Release**: yes` when a release is cut from this iteration, `no` when it is not. The plan approval shows it.
  With `no`, the review can be signed off with recorded fixes that no round has seen. A plan that does not say is `yes`
- the task table
- an `## Effort Model` section that snapshots the current iteration-config values
- a `## Phase Baseline` section for planning, discovery/spikes, implementation, review, and expected rework
- traceability summary
- known risks, deferred work, and gate outcomes

The review budget is not written here: it lives in the feature plan's `## Review budget` section, one
`iteration-NNN:` entry per iteration (or one entry for all), and the before-implement approval records it for the
iteration. When this iteration needs a budget of its own, add its entry there before asking for that approval.

Set `Status: planning` until approval is recorded.

If you started from the scaffold helper, replace the stub sections with final planning content before approval.

## Outputs

| Output | Destination | Description |
| ------ | ----------- | ----------- |
| Iteration plan | `iterations/NNN/plan.md` | Approved task table and governance metadata |
| Traceability evidence | Embedded in `plan.md` | Requirement-to-task coverage and exceptions |
| Capacity baseline | Embedded in `plan.md` | Task and phase-level estimates for retro comparison |
| Sequencing notes | Embedded in `plan.md` | Architecture risks, dependencies, and approved deferrals |

## Escalation

| Condition | Escalation Path |
| --------- | --------------- |
| Requirement ambiguity | Route to the Spec Steward for clarification or a tracked change |
| Capacity breach | Route to the project owner for deferral or overcommit approval |
| Hidden architecture risk | Pause planning and run a pre-planning spike |
| Missing traceability | Revise the plan before any task assignment |

## Exit Condition

Planning ends only when the plan is approved and safe to transition from `planning` to `executing`.
