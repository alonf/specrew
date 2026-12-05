# Design Analysis — Feature 207 / Iteration 001

**Feature**: 207-show-stopper-fixes
**Iteration**: 001 (a project on the release works again; Specrew's own checks; session start against state)
**Date**: 2026-12-04
**Spec**: `specs/207-show-stopper-fixes/spec.md` (relative to the repository root, so no local path is committed)

## Problem Framing

Iteration 001 takes the entries that stop a project on the released version before anything else can be reached, and
the entries that stop this feature's own crew. On Windows under the current Claude Code, a project deployed by the
release takes no input at all, because its hook commands are longer than the host will run (E01, E36). From a certain
number of changed Markdown files no boundary sync runs, because the lint step passes every path on one command line
(E05); the same step lints, repairs and then refuses on files the project may not edit (E06), and its own repairs make
the next check of the same sync refuse (E20). A session start alone rewrites a finished iteration to "not started",
invents a phase the state check then refuses, and leaves the tree dirty (E13). A refusal that knows the paths prints a
count (E12), and one validator message reads as an instruction the agent may not follow (E23).

Specrew's own checks fail on Specrew's own records: the sealed-iteration test turns red at every closeout (E02); the
inherited verification plan validates a sealed iteration of feature 203 and discards failure text (E03, E04); and the
workshop skill met two defects while this feature's own workshop ran (E37, E38).

Constraints carried from the workshop and the clarifications: the five design drivers in the spec's order (truthful
records first); no new dependency; no migration of stored files; the hook-command bound is measured, not assumed; the
lint step's batch limit sits under the smallest launch limit; the maintainer's home hook files never change; the
tracked hook launcher of this repository is not regenerated in this iteration. Requirements: FR-001 to FR-009, FR-013
to FR-015, FR-023, FR-025, FR-027, FR-044 to FR-047. Planned capacity 23.5 points.

## Key Design Decision Points

1. **The overall option**: fixes at their own sites only, fixes in the owning modules with three small shared seams,
   or a common refusal object and central registries.
2. **The task-progress read (E13)**: whether reading progress may write, and what then creates a new iteration's
   ledger.
3. **The phase label (E13)**: whether the writer may invent a phase, and whether the progress check accepts `plan`.
4. **The hook-command bound (E01)**: how it is measured, where it is recorded, and what the health check says about a
   host version it was not measured on.
5. **The lint batch limit (E05)**: one fixed limit for every launch, or a limit per detected launch path.
6. **The paths the lint step leaves alone (E06)**: where the set is defined, and how it stays in step with the review
   machinery's own list.
7. **The lint step's own repairs (E20)**: how the working-tree check tells them from the crew's uncommitted work.
8. **The cap on listed paths (E12).**
9. **The sealed-iteration test (E02)**: what it validates, so no real closeout can turn it red.
10. **The verification plan's governance command (E04)**: how it finds what to validate.
11. **E36 in this repository**: whether this repository's tracked launcher and settings are regenerated.
12. **The skill fixes (E37, E38)**: where the text changes and how it is proven.

## Alternatives

### Option A: Simplest — fix each defect where it shows

**Approach**: Each entry is fixed at the line that shows it, with no shared helper. The lint step gets a batch loop and
a hard-coded list of folders to skip; the health check gets its own length constant; the progress summary keeps
writing but skips the timestamp; the preflight prints its paths. Each fix gets its failing test first.
**Architectural pattern**: local patches inside the existing layered scripts.
**Quality features considered**: requirements-nfr (each threshold met locally); ui-ux (each text fixed alone);
observability (failures printed where they occur). Security, data and component lenses are not engaged beyond the
single site.
**Effort estimate**: about 20 points.
**Reversibility cost**: Low.
**Trade-offs**:

- (+) Fastest, and each change is small to review.
- (−) The skipped-folder list and the review machinery's list drift apart with the next host added; the length
  constant in the health check and the one in the test can disagree; nothing ties a new deployed folder to either.
- (−) A summary that still writes keeps the class alive: the next caller that reads progress can dirty the tree again.

**Design principle / why this matters**: cheapest now, but it couples each fix to a private copy of a rule that
changes with the hosts, so the defect returns when a host is added.

**Recommended for**: a hotfix to the released version, not a release whose first driver is truthful records.

**Diagram**:

```mermaid
flowchart LR
  L[lint step] -->|own skip list| X1[(list 1)]
  H[health check] -->|own length| X2[(constant 1)]
  T[length test] -->|own length| X3[(constant 2)]
  P[progress summary] -->|writes on read| S[(state.md, ledger)]
```

### Option B: Reasonable — fix inside the owning module, with three small shared seams

**Approach**: Each fix is made in the module that owns the behaviour, and three facts that more than one site reads
are held once:

- **The managed-path set** (E06) is one function in the shared governance script: the host tool folders Specrew
  deploys into, `.specify`, `.specrew`, `.squad`, and a scan for the managed marker. A parity test asserts that its
  host folder list matches the review machinery's list.
- **The hook-command bound** (E01) is one value in the Claude host manifest, with the Claude Code version it was
  measured on, its date and its margin; the length test and the health check both read it.
- **The task-progress read** (E13) writes nothing. A status change or a boundary sync writes, and only when a task
  entry really changed.

The lint step batches under one limit of 8,000 characters, passes relative paths, names a failed launch, leaves the
managed set alone and returns the files it repaired; the working-tree check exempts those that were clean before the
run. The preflight lists paths capped at 20. The plan's commands keep failure text; its governance command finds the
active iteration. The sealed-iteration test builds its own fixture feature.
**Architectural pattern**: the existing layered structure (host hooks, dispatcher, providers and stores, governed
commands), with data kept in one place and read by every consumer.
**Quality features considered**: all nine selected lenses; see Applicable Lenses for each.
**Effort estimate**: 23.5 points.
**Reversibility cost**: Medium for the read-only progress read (a function's promise changes and its callers are
covered); Low for the rest.
**Trade-offs**:

- (+) A host added later changes one list and one manifest value, and a parity test fails if the review machinery's
  list is not changed with it.
- (+) The class "reading state writes it" is closed, not one instance of it.
- (−) About 3.5 points more than A, mostly the parity test, the measurement and the caller coverage for the progress
  read.
- (−) The read-only progress read moves creation of a new iteration's ledger to the scaffold or the first write, so a
  project whose iteration has no ledger must still work: the summary reports that none exists.

**Design principle / why this matters**: one source for each fact that several consumers read (volatility kept in
data), and a GET that never writes; it keeps the fixes reversible without building a framework.

**Recommended for**: this iteration.

**Diagram**:

```mermaid
flowchart LR
  subgraph Data
    M[(managed-path set)]
    B[(hook-command bound + version)]
  end
  L[lint step] --> M
  R[review machinery list] -. parity test .- M
  H[health check] --> B
  T[length test] --> B
  P[progress read] -->|reads only| S[(state.md, ledger)]
  W[status change / sync] -->|writes on change| S
```

### Option C: By-the-book — a common refusal object and central registries

**Approach**: Every gate returns a structured refusal (what it found, the files, the next step) that one renderer
prints; the boundary sync collects all of them before refusing. A registry module holds managed paths, host limits
and reserved file names for every consumer. The progress read becomes a query object over an immutable task ledger.
**Architectural pattern**: a refusal model with a single renderer, and a configuration registry.
**Quality features considered**: all of B, plus one shape for every refusal.
**Effort estimate**: about 32 points.
**Reversibility cost**: High.
**Trade-offs**:

- (+) Every refusal has the same form, and collecting all of them is natural.
- (−) It is the refusal-collection work the reviewer session ruled into its light form for iteration 2 (E22), done
  early and in full; it touches every gate, not only this iteration's.
- (−) It exceeds the iteration's capacity by about a third, and the workshop bound no new subsystem.

**Design principle / why this matters**: premature for this iteration: it builds the general mechanism before the
light form has shown whether it is needed.

**Recommended for**: a later feature, if the light form of E22 proves insufficient.

**Diagram**:

```mermaid
flowchart LR
  G1[lint gate] --> RF[refusal object]
  G2[working-tree gate] --> RF
  G3[state-truth gate] --> RF
  RF --> RR[one renderer]
  REG[(registry: paths, limits, names)] --> G1
  REG --> G2
```

## The Reviewer Session's Answers

The design questions were answered by the reviewer session under the maintainer's delegation of 2026-12-02 (20:14
local, relayed), in its message of 16:40:58 local on 2026-12-04, unless marked. The option itself is the maintainer's
decision at this stop.

- **Before-plan**: accepted as stated, including retry and idempotency not applicable for this iteration and the
  stack's lint answer (PSScriptAnalyzer on changed scripts, markdownlint, Pester, the governance check). CI's lint job
  is the reference for which PSScriptAnalyzer settings apply, so that local and CI checks agree.
- **1, the option**: B. C is out because its refusal object is the later refusal-collection work, which the reviewer
  session ruled into its light form.
- **2, the progress read**: it computes in memory and writes nothing; the sync path writes only on a real change.
  Condition: a project whose iteration has no ledger yet must still work: the summary reports that no ledger exists,
  and the next status change or sync creates it, with a test on that shape, because projects on the release have such
  iterations.
- **3, the phase label**: the writer stops inventing a phase, and the progress check's exemptions gain `plan`.
- **4, the bound**: measured by the method feature 203's crew used, allowed by the reviewer session's ruling: Claude
  Code started in a throwaway folder with a private configuration folder and no login, a dummy hook command of growing
  length, the refusal text decides, by binary search. Conditions: no credential copied or read; the real home hashed
  before and after; the throwaway folder removed by exact path; the Claude Code version, the date, the largest
  accepted and the smallest refused lengths and the margin recorded. The margin is 20% under the largest proven
  length. The health check states the version the bound was measured on and names any host version it was not
  measured on rather than calling it safe.
- **5, the batch limit**: one limit of 8,000 characters for every launch. A single path longer than the limit is
  reported by name and does not loop.
- **6, the managed set**: one function in the shared governance script, with the parity test.
- **7, the lint step's repairs**: as proposed.
- **8, the cap**: 20 paths, then "and N more".
- **9, the sealed-iteration test**: its own fixture feature with one reviewing iteration, in a temp copy.
- **10, the governance command**: the active iteration from the session state; with none active, the changed scope.
- **11, E36 in this repository**: this repository's tracked launcher and settings are left alone in this iteration;
  the update replay test proves the fix in a temporary project. Regenerating them later is the maintainer's decision,
  because it means running the deployer here; the reviewer session takes it to them, with the fact that a fresh
  worktree of main classes a peer session's message as typed by the human until it is pinned or regenerated.
- **12, the skill**: the skill's source and its deployed copies change in one commit under the mirror-parity rule;
  the test runs the checkpoint example exactly as the shipped text shows it, and step 8 says to write the spec, then
  run the preflight.

## Applicable Lenses

Selected by the applicability questionnaire (recorded in `lens-applicability.json`):

- **requirements-nfr** - `extensions/specrew-speckit/knowledge/design-lenses/requirements-nfr.md`
  - Decision points: Which NFRs are design drivers for this slice?; Which constraints are mandatory rather than
    preferences?; Which requirements need a measurable threshold?; Which requirements are unknown enough to require
    clarification?; Which acceptance criteria prove the quality, not only the happy path?; What is deliberately out
    of scope for this iteration?; Which regulatory or compliance obligations become NFRs?; What SLO and alerting is
    expected?; Which failures does the domain expect?
  - Addressed: the thresholds shaped Option B's three seams: the measured hook bound with its 20% margin is one
    recorded value (decision 4), the 8,000-character batch limit sits under both launch limits (decision 5), the path
    cap is 20 (decision 8), and "a session start changes no tracked file" is the reason for B's read-only progress
    read (decision 2); A meets each threshold at one site only (A's trade-offs). No compliance obligation; no service
    level.
- **ui-ux** - `extensions/specrew-speckit/knowledge/design-lenses/ui-ux.md`
  - Decision points: What source of UX truth exists?; What are the primary user journeys and interruption/recovery
    paths?; What accessibility, localization, RTL, theming, or regulatory constraints apply?; Who are the UI's users?;
    Should data operations be client-side, server-side, streamed, or event-driven?; How are loading, empty, error,
    disabled, offline, and conflict states shown?; Which UI state belongs on the client, server, URL, cache, or
    durable store?
  - Addressed: the interface is terminal text; the refusal form from the workshop (what it found, the files, one next
    step) is applied in B to the working-tree refusal (E12), the lint launch failure (E05), the lint step's one-line
    report of files left alone (E06) and the validator message (E23); A fixes each text alone and C gives every
    refusal one renderer (C's trade-offs). The agreed text layout is in the Co-Design Record.
- **security-compliance** - `extensions/specrew-speckit/knowledge/design-lenses/security-compliance.md`
  - Decision points: What data is sensitive?; What actions need audit records?; Who are the threat actors?; What must
    never be logged?; Who authenticates, and where is identity established?; What authorization model applies?; How is
    sensitive data protected?; What threat surfaces are introduced by scripts, plugins, APIs, file writes, shell
    commands, generated code, or third-party dependencies?
  - Addressed: the threat is text the human did not type being taken for theirs; in this iteration E36 makes an
    updated project's host setting carry the peer-session rule, proven by the update replay in a temporary project
    (decision 11); the measurement of the hook bound launches a host only in a throwaway folder, copies and reads no
    credential, and hashes the real home before and after (decision 4). The lint step's batching passes paths as
    arguments, never through a shell string (B's approach).
- **data-storage** - `extensions/specrew-speckit/knowledge/design-lenses/data-storage.md`
  - Decision points: Is persistent storage required, or is derived/transient state enough?; What owns each data
    type?; How is retention handled?; What data exists?; How sensitive is it?; How much is there?; Which storage model
    fits?; What consistency model is required?; How are schema changes, migrations, backup, and restore handled?; How
    does the design avoid services talking directly to another service's private database?
  - Addressed: B's read-only progress read is a derived view over the ledger and `state.md`, and only the owner writes
    them (decision 2); an iteration with no ledger is read tolerantly, with no migration (the condition on decision
    2); the hook bound is one recorded value in the host manifest, not a new store (B's seams).
- **integration-api** - `extensions/specrew-speckit/knowledge/design-lenses/integration-api.md`
  - Decision points: What owns the contract?; Which outside systems exist, and whose contracts must be honoured?; What
    are their limits, quotas and SLAs?; What is the integration style?; How is the contract versioned?; Are operations
    synchronous, asynchronous, streaming, or eventually consistent?; Which requests are safe, idempotent, cacheable, or
    replayable?; How are authentication, authorization, throttling, and API management handled?; How are compatibility
    and schema evolution tested?
  - Addressed: the two outside limits shaped B: the host's command length (measured, decision 4) and the operating
    system's launch length (the batch limit, decision 5); compatibility is tested by replaying a settings file in the
    released form through this tree's update (E01), not assumed (B's trade-offs).
- **devops-operations** - `extensions/specrew-speckit/knowledge/design-lenses/devops-operations.md`
  - Decision points: Which environments must be equivalent?; What users, roles, service identities, and permissions
    are needed?; What do operators need to diagnose?; What is the hosting model?; What infrastructure is code-owned,
    manually configured, or external?; How are secrets, configuration hierarchy, and dynamic configuration handled?;
    What CI/CD stages, gates, rollout strategy, and rollback path are required?; Which CI lane belongs to this
    project's forge?
  - Addressed: the verification plan keeps its ten lanes, finds the active iteration for its governance command
    (decision 10), keeps failure text (E03) and gains one lane for this feature's suites, all in the existing GitHub
    Actions workflows; the release notes requirement (FR-004) names the recovery for a Windows project on Claude Code,
    because returning to the previous release is not one.
- **architecture-core** - `extensions/specrew-speckit/knowledge/design-lenses/architecture-core.md`
  - Decision points: Which design method / decomposition style governs the structure?; What are the major building
    blocks and their responsibilities?; Which areas are volatile and should be isolated behind data, interfaces, or
    extension points?; Which option best balances simplicity, reversibility, and future cost?
  - Addressed: the decomposition style is the existing layered structure, bound at the workshop; the volatile facts
    (host folders, host limits) are isolated as data in B and duplicated in A; C's registry and refusal object are
    rejected as premature (C's trade-offs); B is the balance (decision 1).
- **component-design** - `extensions/specrew-speckit/knowledge/design-lenses/component-design.md`
  - Decision points: What responsibilities belong together, and what should stay separate?; Which dependencies point
    inward vs outward?; Is the right abstraction a function, helper, module, service, plugin, engine, accessor, data
    file, generated artifact, or SDK?; Where should schemas be decoupled from internal models?; What extension
    mechanism fits?
  - Addressed: in B each new piece is a function or a data value inside its owning module (the managed-path set in
    the shared governance script; the bound in the host manifest); the lint step depends on the set, not the reverse;
    the review machinery's list stays in its own module and is tied by a test, not a call (decision 6). The component
    map is in the Co-Design Record.
- **observability-resilience** - `extensions/specrew-speckit/knowledge/design-lenses/observability-resilience.md`
  - Decision points: What must be logged, measured, traced, or reported to understand behavior?; What
    correlation/context should flow through logs or events?; What health checks, readiness checks, or validation
    commands are needed?; What errors are expected, and which are exceptional?; What retry, timeout, idempotency,
    circuit, compensation, or recovery pattern applies?; What is the cost of observability, and what should not be
    logged?
  - Addressed: B reports each expected failure where the person looks: a lint launch that cannot start is named with
    its reason and one step (E05), a path longer than the batch limit is named (decision 5), the health check names
    an over-long command and an unmeasured host version (decision 4), and a failed lane keeps its output's last lines
    (E03); no retry is added.

## Crew Recommendation

**Recommended: Option B.**

Option B keeps each fix in the module that owns the behaviour, which is the structure the workshop bound, and holds
once the three facts that several consumers read: the paths the lint step leaves alone, the measured hook-command
bound, and the rule that reading task progress writes nothing. Those are exactly the places where Option A would plant
the next defect: a host added later would change one copy of a folder list and not the other, and the next caller of
the progress read would dirty the tree again (decision points 2, 4 and 6).

Option C is the general version of decision point 1: a refusal object and central registries. It belongs to the
refusal-collection work that the reviewer session ruled into its light form for iteration 2, and it would take about a
third more than this iteration's capacity. Option A is cheaper by about 3.5 points and right for a hotfix to the
release, but this feature's first driver is truthful records, and B is what closes the classes instead of their
instances.

## Co-Design Record

**Status**: the component map and the flow below were agreed by the reviewer session under the maintainer's
delegation (its message of 16:40:58 local on 2026-12-04); the maintainer's decision on the option is the human
agreement this record waits for.

### Component map (responsibilities)

```text
 host (Claude Code ...) --runs--> hook command --> project launcher --> dispatcher        [unchanged in 001]
                                       ^
                                       | written by
 update path (hook deployer) ----------+-- replaces Specrew's own entries; keeps the user's     E01, E36
       ^                                   (proved by a replay test in a temporary project)
       | bound read by
 Claude host manifest: hook-command bound + measured version + margin                            E01
       |
       +--> hook health check: names an over-long command, an unmeasured host version,
       |                       a host setting without the peer-session rule; advice: update     E01, E32, E36
       +--> hook-command length test

 boundary sync
   lint step --> managed-path set (shared governance)  <-- parity test --> review machinery list E06
      |   batches <= 8,000 chars, relative paths, names a failed launch and an over-long path    E05
      |   returns the files it repaired
      v
   working-tree check (gate preflight): exempts repaired files that were clean before;
                                        lists paths, 20 then "and N more"                       E20, E12
   state check: accepts the plan phase; names a reserved evidence file name as the cause        E13

 task progress: the read writes nothing; a status change or a sync writes only on change;
                an iteration with no ledger reads as "no ledger yet"                             E13
 validator: the plan-status message says what it found and who changes it                       E23

 verification plan: ten lanes kept, failure text kept, governance command finds the active
                    iteration, one lane for this feature                                         E03, E04
 sealed-iteration test: its own fixture feature; census exclusion removed; named in a lane      E02
 workshop skill (source + deployed copies): checkpoint example runs as written; step order      E37, E38
```

Component responsibilities:

- **Update path**: owns rewriting a project's hook entries; responsible for replacing Specrew's own entries whatever
  their form and leaving the user's alone.
- **Claude host manifest**: owns the hook-command bound and the facts of its measurement.
- **Hook health check**: responsible for naming what is wrong with a project's hooks and giving the update as the fix.
- **Lint step**: responsible for linting the project's own changed Markdown within the launch limits, and for saying
  what it left alone and what it repaired.
- **Managed-path set**: owns which paths the lint step leaves alone; one definition.
- **Working-tree check**: responsible for refusing on the crew's uncommitted work, never on the sync's own repairs,
  and for naming the paths.
- **Task progress**: the read is responsible for reporting only; the writers own every change.
- **Verification plan, sealed-iteration test, workshop skill**: Specrew's own checks, each responsible for failing
  only on what it tests.

### Agreed flow: a boundary sync's lint step

1. The sync collects the project's changed Markdown files and removes every path in the managed-path set; the count
   removed is kept.
2. It splits the rest into batches whose command line stays under 8,000 characters, as paths relative to the project
   root. A single path longer than the limit is reported by name and left out of the batches.
3. It runs the lint tool's repair pass per batch. A launch that cannot start stops the step with one message: that
   lint could not start, why, and the one step to take.
4. It records which files the repair pass changed, then runs the check pass per batch and reports the remaining
   findings as one run would.
5. It prints once how many files it left alone and why, and the files it repaired.
6. The working-tree check runs. Paths the lint step repaired that were clean before the run are exempt and named;
   every other uncommitted path is listed, 20 at most, then "and N more".

### UI layout

The UI layout is terminal text. Every refusal this iteration changes takes this form:

```text
 <what could not be done, in the project's own terms>

 What I found:  <the state that caused it, with the files; a long list is cut, with "and N more">
 Your work:     <said only when true: answers and work are safe>
 Next step:     <one command to run, or one line to type>
```

- **Human-agreed**: yes — the maintainer's design decision for Option B (16:58:27 local on 2026-12-04, below) agreed
  to the option this record belongs to; the map, the flow and the layout were agreed by the reviewer session under
  their delegation and were shown to them in the design-analysis packet before they decided.

## After the Decision: Amendment 1

On 2026-12-05 (23:22:38 local) the maintainer took seven candidates into the feature ("take all seven"); three join
this iteration, which grows from 23.5 to 27.5 points. Each falls inside Option B as decided, so the decision is not
reopened:

- **E44 (FR-050)**: the lint step reports and repairs nothing when the sync runs in preflight-only mode. It is a flag
  on the same lint step as the agreed flow above, landing with E20.
- **E45 (FR-051)**: the design-analysis template, the start prompt's lifecycle text and the plan guidance name the
  design decision in the recorder's form. Text in the same skill and template family as E37 and E38.
- **E46 (FR-052)**: the iteration scaffold's two templates pass the project's lint. Text, with a test that lints a
  fresh scaffold.

The plan for this iteration carries them; the spec amendment is shown at the plan boundary.

## Human Decision

- **Chosen Option**: Option B (Reasonable — fix inside the owning module, with three small shared seams).
- **The maintainer's line**, typed in the crew's session at 16:58:27 local on 2026-12-04, verbatim: `design decision:
  option B`. The turn ledger classes it as typed by the user. It was recorded in the same turn by the governed
  recorder as decision `i001-design-option` in `specs/207-show-stopper-fixes/design-decisions.json`, with the three
  options as presented, `confirmation: typed-turn-verified` and the turn's identity.
- **Verdict shape**: this decision stands in for the shape "approved for plan with Option B" that this section's
  template names; the recorder accepts only the "design decision" form (candidate E45). The plan itself is approved
  later, at the plan boundary, with the plan approval phrase.
- **Reason**: the maintainer gave none of their own. The crew's recommendation they chose is in Crew Recommendation:
  each fix in its owning module, with the managed-path set, the measured hook-command bound and the read-only progress
  read held once.
- **Modifications**: none.
- **Instructions**: none on the decision's line.
- **Design-analysis draft commit**: `e3395693c06934665780c8a1ee8dd6e1e0c2d96b`
- **Decision recorded in commit**: `1f91362027155790c91f7420dca818ca407f4e5b` (written here by the commit after it).
