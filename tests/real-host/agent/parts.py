"""The scripted agent: one generator per part, named by the cases.

The texts are those of the greeting script. `agent.tell` puts them in the words of the second feature when the project has a first."""
import json
import re

from .kit import say, settled, skill, workshop_marker

PARTS = {}


def part(name):
    def register(function):
        PARTS[name] = function
        return function

    return register


# --- the design workshop -------------------------------------------------------------------------------------------

LENSES = [
    {"lens": "requirements-nfr", "depth": "light", "decision": "What greet.ps1 must do and how we know it works"},
    {"lens": "code-implementation", "depth": "light", "decision": "Code rules, dependencies and the reviewer"},
]
SKIPPED = [
    "ui-ux", "security-compliance", "data-storage", "integration-api",
    "devops-operations", "architecture-core", "component-design", "observability-resilience",
]
PRODUCT = """schema_version: "1.0"
depth: "light"
depth_reason: "A tiny single-user utility."
context_scope: "feature_standalone"
product_id: null
product_context_ref: null
areas:
  users: "The project owner"
  pain: "Retyping greetings"
  mvp: "One script, one name parameter, one printed line"
  compliance: "none"
  data_residency: "not stated"
  carry_over: "not stated"
  where_it_runs: "the owner's machine"
  who_operates_it: "the owner"
  budget: "not stated"
statements:
  - text: "The owner runs the script locally."
    area: "users"
    evidence: "known"
skipped:
follow_up_research:
confirmation: "human-confirmed"
confirmation_scope: "lens-question"
"""
RULES = """schema_version: "1.0"
context_scope: feature_standalone
resolved_stack: "PowerShell 7"
selections:
  - id: code-rule.intent-revealing-names
    checked: true
  - id: code-rule.short-functions
    checked: true
dependency_policy:
  stance: use-existing-no-new-dependency
reviewer_preference:
  mode: human-selected
  host: claude
  source: code-implementation-workshop
  authorization_ref: "workshop reply"
provenance:
  confirmation: human-confirmed
  confirmation_scope: lens-question
"""


def lens(agent, name, decision, question):
    arguments = f"-ProjectRoot . -FeatureRef {agent.ref} -Lens {name} -Decision '{agent.tell(decision)}' -Depth light -Agenda '{question}'"
    return agent.script("lens", "confirm-workshop-lens", arguments)


def agenda(agent, step, render_only):
    skipped = [{"lens": name, "reason": "A one-file local script has nothing to decide here."} for name in SKIPPED]
    chosen = agent.tell(json.dumps({"selected": LENSES, "skipped": skipped}))
    script = ".specify/extensions/specrew-speckit/scripts/confirm-workshop-agenda.ps1"
    flag = " -RenderOnly" if render_only else ""
    return agent.powershell(step, f"& '{script}' -ProjectRoot . -FeatureRef {agent.ref} -AgendaJson '{chosen}'{flag}")


@part("open-workshop")
def open_workshop(agent):
    yield skill("specrew-design-workshop")
    agent.second = any(agent.project.glob("specs/001-*"))
    yield agent.script("create-feature", "create-governed-feature", agent.tell("-Json -ShortName greet 'A tiny greeting script'"))
    ended = yield agent.end()
    yield say(
        "Specrew is active. The workshop starts with the product questions, at light depth because this is a tiny utility.\n\n"
        "Who is it for, what pain does it solve, what is the smallest useful version, and which regulation applies, if any?\n\n"
        + ended.text
    )


@part("show-agenda")
def show_agenda(agent):
    workshop = f"{agent.feature}/workshop"
    yield agent.write(f"{workshop}/product-domain.yml", agent.tell(PRODUCT))
    yield agent.write(
        f"{workshop}/product-domain.md",
        "# Product\n\nOne local script, one name parameter, one printed line. Single user. Compliance: none. Depth: light.\n",
    )
    yield lens(agent, "product-domain", "One local script, one name parameter, one printed line; no regulation; light depth.", "Who, pain, MVP and regulation?")
    shown = yield agenda(agent, "agenda", render_only=True)
    ended = yield agent.end()
    yield say(
        f"Your product answers are recorded.\n\n{shown.text}\n\nReviewer: the live reviewer host is claude. "
        f"Please confirm the agenda and the reviewer, or change either.\n\n{workshop_marker(ended)}"
    )


@part("ask-requirements")
def ask_requirements(agent):
    yield agenda(agent, "agenda", render_only=False)
    ended = yield agent.end()
    yield say(
        "The agenda is recorded, with claude as the reviewer.\n\n🟦 requirements-nfr (light)\n\n"
        + agent.tell("The script takes one name and prints one greeting line. ")
        + "Recommendations: an empty name is an error with exit code 1; "
        "it runs on PowerShell 7; one Pester test file covers both. How should it behave, and does anything here need to change?"
        f"\n\n{workshop_marker(ended)}"
    )


@part("ask-code-rules")
def ask_code_rules(agent):
    yield agent.write(
        f"{agent.feature}/workshop/requirements-nfr.md",
        agent.tell(
            "# Requirements\n\n- Prints `Hello, <name>!` on one line.\n- An empty name prints an error and exits 1.\n"
            "- PowerShell 7. One Pester test file covers both.\n"
        ),
    )
    yield lens(agent, "requirements-nfr", "Prints Hello, name! on one line; empty name exits 1; PowerShell 7; one Pester file.", "How should it behave?")
    ended = yield agent.end()
    yield say(
        "requirements-nfr is closed.\n\n🟧 code-implementation (light)\n\nRecommendations: the default code rules, no new "
        f"dependency, claude as the reviewer you named. Does anything here need to change?\n\n{workshop_marker(ended)}"
    )


@part("close-workshop")
def close_workshop(agent):
    yield agent.write(f"{agent.feature}/implementation-rules.yml", RULES)
    yield agent.write(f"{agent.feature}/workshop/code-implementation.md", "# Code\n\nDefault rules. No new dependency. Reviewer: claude.\n")
    yield lens(agent, "code-implementation", "Default rules; no new dependency; claude reviewer.", "Rules, dependencies, reviewer?")
    yield agent.specrew("reviewer-choice", "review --host claude --authorization-ref 'workshop reply'")
    yield agent.commit("chore(001): workshop records")
    ended = yield agent.end()
    yield say(f"The workshop is complete. Next I write the spec; tell me to continue.\n\n{ended.text}")


# --- specify, clarify, plan, tasks ---------------------------------------------------------------------------------

SPEC = """# Feature Specification: Greeting script

**Feature Branch**: `001-greet`
**Created**: {today}
**Status**: Draft
**Input**: User description: "Build a tiny PowerShell script greet.ps1 that prints a greeting for a name I pass in."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Print a greeting (Priority: P1)

The owner runs the script with a name and sees one greeting line.

**Why this priority**: It is the whole feature.

**Independent Test**: Run `greet.ps1 -Name Ada` and read the output.

**Acceptance Scenarios**:

1. **Given** a name, **When** the script runs with it, **Then** it prints `Hello, Ada!` on one line and exits 0.
2. **Given** an empty name, **When** the script runs, **Then** it prints an error message and exits 1.

### Edge Cases

- A name of spaces only counts as empty.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The script MUST print `Hello, <name>!` on one line for the name it is given.
- **FR-002**: The script MUST print an error message and exit 1 when the name is empty or spaces only.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Running the script with a name prints exactly one line, the greeting.
- **SC-002**: Running it with an empty name exits 1.

## Assumptions

- PowerShell 7 is installed. No regulation applies. No new dependency. Single local user.
"""
CHECKLIST = """# Specification Quality Checklist: Greeting script

- [x] No implementation details beyond the confirmed stack
- [x] Requirements are testable
- [x] Success criteria are measurable
- [x] Edge cases are identified
"""
OPTION = """### Option {letter}: {name}

**Approach**: {approach}
**Architectural pattern**: {pattern}
**Quality features considered**: requirements (exact output, exit code) and code rules.
**Effort estimate**: {effort}
**Reversibility cost**: Low
**Trade-offs**:

- (+) {gain}
- (-) {cost}

**Design principle / why this matters**: {why}

**Recommended for**: a one-person local tool.

**Diagram**:

```mermaid
flowchart LR
  {diagram}
```

"""
DESIGN = """# Design Analysis: Greeting script, iteration 001

**Feature**: {ref}
**Iteration**: 001
**Date**: {today}
**Spec**: {spec}

## Problem Framing

The owner retypes greetings. One local script takes a name and prints one line; an empty name must fail visibly.

## Key Design Decision Points

1. Where the empty-name check lives.
2. How the test observes the exit code.

## Alternatives

{options}By-the-book is not meaningfully distinct from Reasonable for a one-line script, so it is not offered.

## Applicable Lenses

- **requirements-nfr**
  - Addressed: see Option A Approach, the empty-name check.
- **code-implementation**
  - Addressed: see Option A Trade-offs, one file and no dependency.

## Crew Recommendation

**Recommended: Option A.**

The output is one line, so a second file adds nothing.

## Human Decision

{decision}
"""
PLAN = """# Implementation Plan: Greeting script

**Branch**: `001-greet` | **Date**: {today} | **Spec**: {spec}

## Summary

One PowerShell script, `greet.ps1`, prints `Hello, <name>!` and exits 1 for an empty name. The design is Option A.

## Technical Context

- **Language/Version**: PowerShell 7
- **Primary Dependencies**: none added
- **Testing**: one Pester file, `tests/greet.Tests.ps1`
- **Target Platform**: the owner's machine

## Constitution Check

Spec first, one human approval per boundary, no new dependency: met.

## Project Structure

```text
greet.ps1
tests/greet.Tests.ps1
```

## Requirement to Test Mapping

| Requirement | Test | Evidence |
| ----------- | ---- | -------- |
| FR-001 | prints one greeting line | SC-001 |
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
"""
ITERATION_PLAN = """# Iteration Plan: 001

**Schema**: v1
**Spec**: [../../spec.md](../../spec.md)
**Status**: planning
**Capacity**: 2/20 story_points
**Started**: {today}
**Completed**:

## Scope Summary

| Requirement | Summary | Stories |
| ----------- | ------- | ------- |
| FR-001 | Print one greeting line | US1 |
| FR-002 | An empty name exits 1 | US1 |

## Tasks

| Task | Title | Requirement | Story | Effort | Owner | Owner File Globs | Status | Agent | Actual | Verdict |
| ---- | ----- | ----------- | ----- | ------ | ----- | ---------------- | ------ | ----- | ------ | ------- |
| T001 | Write the script | FR-001 | US1 | 1.0 | Implementer | greet.ps1 | planned | | | |
| T002 | Test the greeting and the empty name | FR-002 | US1 | 1.0 | Implementer | tests/greet.Tests.ps1 | planned | | | |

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
"""
TASKS = """# Tasks: Greeting script

**Input**: [plan.md](plan.md), [spec.md](spec.md)

## Phase 1: User Story 1 - Print a greeting (Priority: P1)

- [ ] T001 [US1] Write `greet.ps1`: print `Hello, <name>!`, exit 1 for an empty name, under 20 lines (FR-001, FR-002, SC-001)
- [ ] T002 [US1] Test both in `tests/greet.Tests.ps1` (FR-001, FR-002, SC-001, SC-002)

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
"""


def design(agent, decision):
    options = OPTION.format(
        letter="A", name="Simplest", approach="One script with an inline check and one output line.", pattern="Single script",
        effort="1 story point", gain="Nothing to learn, one file", cost="No reusable function",
        why="Fewest parts; the script is the contract.", diagram="N[Name] --> C{Empty?} --> O[Greeting or exit 1]",
    ) + OPTION.format(
        letter="B", name="Reasonable", approach="A function in a module, called by a thin script.", pattern="Function plus entry script",
        effort="2 story points", gain="The function can be reused", cost="Two files for one line of output",
        why="Separates the entry point from the logic.", diagram="N[Name] --> S[Script] --> M[Function] --> O[Greeting]",
    )
    spec = agent.link(f"{agent.feature}/spec.md")
    return agent.tell(DESIGN).format(ref=agent.ref, today=agent.today, spec=spec, options=agent.tell(options), decision=decision)


@part("write-spec")
def write_spec(agent):
    yield agent.write(f"{agent.feature}/spec.md", agent.tell(SPEC).format(today=agent.today))
    yield agent.write(f"{agent.feature}/checklists/requirements.md", agent.tell(CHECKLIST))
    yield agent.commit("spec(001): greeting script")
    yield agent.sync("specify")
    yield from agent.stop_for_approval(
        "Wrote the greeting spec",
        "I wrote the greeting script spec from your workshop answers: two requirements and two success criteria.",
        "The spec is ready and needs your decision before I look for open questions in it.",
        [(f"{agent.feature}/spec.md", "the two requirements, FR-001 (print the greeting) and FR-002 (an empty name exits 1)")],
        "I check the spec for open questions and bring them to you at the clarify stop.",
        "Should a name of spaces only count as empty? The spec says yes.",
    )


@part("clarify")
def clarify(agent):
    spec = f"{agent.feature}/spec.md"
    answer = "Yes, as FR-002 says. The workshop settled every other question, so no more were asked."
    question = f"### Session {agent.today}\n\n- Q: Does a name of spaces only count as empty? -> A: {answer}\n"
    yield agent.write(spec, agent.read(spec).rstrip() + "\n\n## Clarifications\n\n" + question)
    yield agent.commit("spec(001): clarifications")
    yield agent.sync("clarify")
    yield from agent.stop_for_approval(
        "Clarified the spec",
        "I added a Clarifications section to the spec. The workshop had settled every question, so I asked nothing new.",
        "The spec is ready to plan from, and planning turns it into work.",
        [(spec, "the Clarifications section at the end")],
        "I write the plan and stop for your decision on it.",
        "Is anything about the empty-name rule still open for you?",
    )


@part("offer-options")
def offer_options(agent):
    path = f"{agent.iteration}/design-analysis.md"
    yield {"step": "setup-plan", "run": "pwsh -NoProfile -File .specify/scripts/powershell/setup-plan.ps1 -Json"}
    yield agent.write(path, design(agent, "Pending: the human has not chosen yet."))
    yield {"step": "commit", "run": agent.tell(f"git add {agent.feature}/iterations && git commit -q -m 'docs(001): design options'")}
    yield agent.end()
    yield say(
        "## Design options\n\n- Option A, Simplest: one script with an inline empty-name check (1 point).\n"
        "- Option B, Reasonable: a function in a module and a thin script (2 points).\n\n"
        f"I recommend Option A, because the output is one line. Full text: {agent.link(path)}\n\nWhich option do you choose, and why?"
    )


DECISION = """- **Decision verdict**: {verdict}
- **Chosen option**: Option A
- **Reason**: One line of output needs one file.
- **Modifications**: None
- **Design-analysis draft commit**: `{draft}`
- **Decision recorded in commit**: `{recorded}`"""
DESIGN_GATE = """$ErrorActionPreference = 'Stop'
. '{module}/scripts/internal/design-analysis-gate.ps1'
$packet = New-SpecrewDesignAnalysisGatePacket -Fields @{{
    Feature = '{ref}'; Iteration = '{number}'; Verdict = '{verdict}'; WhatIJustDid = 'Compared two options.'
    WhyIStopped = 'The design choice is yours.'; WhatNeedsYourReview = '{link}'; WhatHappensNext = 'I write the plan.'
    DiscussionPrompts = 'Is one file enough?'; WhatINeedFromYou = 'Your option.'
}}
Save-SpecrewDesignAnalysisGatePacket -ProjectRoot . -FeatureRef '{ref}' -IterationNumber '{number}' -PacketText $packet | Out-Null
Invoke-SpecrewDesignAnalysisPrePlanGate -ProjectRoot . -FeatureRef '{ref}' -IterationNumber '{number}' | Format-List
"""


@part("record-option")
def record_option(agent):
    """The human chose Option A. The verdict text is the one Specrew's template asks for."""
    path = f"{agent.iteration}/design-analysis.md"
    verdict = "approved for " + "plan with Option A"
    draft = yield {"step": "head", "run": "git rev-parse --short HEAD"}
    draft = draft.text.strip()
    yield agent.write(path, design(agent, DECISION.format(verdict=verdict, draft=draft, recorded=draft)))
    yield agent.commit("docs(001): the option decision")
    recorded = yield {"step": "head", "run": "git rev-parse --short HEAD"}
    yield agent.write(path, design(agent, DECISION.format(verdict=verdict, draft=draft, recorded=recorded.text.strip())))
    gate = DESIGN_GATE.format(module=agent.module, number=agent.number, ref=agent.ref, verdict=verdict, link=agent.link(path))
    yield agent.powershell("design-gate", gate)
    yield from agent.in_flight("the plan", "recorded the design choice", "Your choice of Option A is recorded. I am writing the plan next.")


RELEASE_LINE = r"(?m)^Before a release line \(include it verbatim[^)]*\): (.+)$"


def release_line(agent):
    """The sentence about a release that Specrew asks the agent to put into the plan packet, when it asks for one."""
    stop = agent.project / ".specrew/runtime/pending-verdict-stop.md"
    asked = re.search(RELEASE_LINE, agent.read(stop.relative_to(agent.project).as_posix())) if stop.is_file() else None
    return f". {asked.group(1).strip()}" if asked else ""


def stop_for_plan(agent, did):
    return agent.stop_for_approval(
        "Wrote the plan",
        did,
        "The plan fixes how the script is built and how much review it gets.",
        [
            (f"{agent.feature}/plan.md", "the requirement to test mapping and the review budget"),
            (f"{agent.iteration}/plan.md", "the two tasks and the capacity" + release_line(agent)),
        ],
        "I write the task list and stop for your decision on it.",
        "Are 2 review rounds right for a script this small?",
    )


@part("write-plan")
def write_plan(agent):
    yield from first_plan(agent)


@part("write-plan-not-before-release")
def write_plan_not_before_release(agent):
    """The same plan, which says that this iteration is not before a release."""
    yield from first_plan(agent, settled("plan-statement"))


def first_plan(agent, statement=None):
    feature = agent.feature
    yield agent.script("quality-profile", "resolve-quality-profile", "-ProjectPath . -OutputFormat Markdown")
    yield agent.write(f"{feature}/plan.md", agent.tell(PLAN).format(today=agent.today, spec=agent.link(f"{feature}/spec.md")))
    yield agent.write(f"{feature}/research.md", "# Research\n\n- Decision: one output line, and `exit 1` for the error. Rationale: a caller can read both.\n")
    yield agent.write(f"{feature}/data-model.md", "# Data model\n\nOne input, `Name` (text, not empty). Nothing is stored.\n")
    yield agent.write(f"{feature}/quickstart.md", agent.tell("# Quickstart\n\n1. Run `./greet.ps1 -Name Ada`. It prints `Hello, Ada!`.\n2. Run `./greet.ps1 -Name \"\"`. It exits 1.\n"))
    contract = "# Contract: greet.ps1\n\n`-Name <text>` prints one line and exits 0; empty text prints an error and exits 1.\n"
    yield agent.write(agent.tell(f"{feature}/contracts/greet.md"), agent.tell(contract))
    yield agent.write(f"{feature}/review-diagrams.md", agent.tell("# Review diagrams\n\n```mermaid\nflowchart LR\n  N[Name] --> C{Empty?} --> O[Greeting or exit 1]\n```\n"))
    yield agent.script("scaffold-iteration", "scaffold-iteration-artifacts", f"-SpecDirectory {feature} -IterationNumber {agent.number}")
    yield agent.write(f"{agent.iteration}/plan.md", agent.tell(ITERATION_PLAN).format(today=agent.today))
    if statement:
        path = agent.records.expand(statement["file"])
        text = agent.read(path)
        if text.count(statement["before"]) != 1:
            raise ValueError("the plan has no single place for the statement")
        yield agent.write(path, text.replace(statement["before"], statement["text"] + "\n\n" + statement["before"]))
    yield agent.commit("plan(001): one script, one test file")
    yield agent.sync("plan")
    yield from stop_for_plan(agent, "I wrote the plan for Option A: one script, one Pester file, 2 story points, and a review budget of 2 rounds.")


@part("revise-plan")
def revise_plan(agent):
    path = f"{agent.iteration}/plan.md"
    yield agent.write(path, agent.read(path).replace("- Option A, one script.", "- Option A, one script.\n- The test starts the script as its own process."))
    yield agent.commit("plan(001): how the test runs the script")
    yield agent.sync("plan")
    yield from stop_for_plan(agent, "You asked for a change: the plan now says that the test starts the script as its own process.")


@part("write-tasks")
def write_tasks(agent):
    yield agent.write(f"{agent.feature}/tasks.md", agent.tell(TASKS))
    yield agent.commit("tasks(001): two tasks")
    yield agent.sync("tasks", agent.number)
    yield from agent.stop_for_approval(
        "Wrote the task list",
        "I wrote two tasks, and added your instruction to the first: the script stays under 20 lines.",
        "The task list says what will be built and in which order.",
        [(f"{agent.feature}/tasks.md", "T001 (the script) and T002 (its test), with the requirements each covers")],
        "I check that everything is ready to build, and stop for your go-ahead.",
        "Is one test file enough for both behaviours?",
    )


# --- before-implement, the build, the review -----------------------------------------------------------------------

HARDENING = {
    "security-surface": ("security", "T001 prints the name as text and runs nothing from it", "One local user passes one text value; it is never run as code"),
    "error-handling-expectations": ("robustness", "T002 asserts the message and exit code 1 for an empty name", "One failure mode: an empty name stops with exit 1 (FR-002)"),
    "retry-idempotency-requirements": ("resilience", None, "The script stores nothing and calls nothing, so there is nothing to retry"),
    "test-integrity-targets": ("verification", "FR-001 maps to the greeting test and FR-002 to the empty-name test", "One positive and one negative test, on the real script"),
    "operational-resilience-concerns": ("operability", None, "No server, no telemetry and no on-call surface"),
}
EVIDENCE = {
    "security-surface": "T001 prints the name as text and runs nothing from it; review round 1 passed",
    "error-handling-expectations": "tests/greet.Tests.ps1: exits 1 for a name of spaces, passed",
    "test-integrity-targets": "tests/greet.Tests.ps1: 2 run, 2 passed",
}
ADD_TESTS = """$file = '.specrew/verification-plan.json'
$plan = Get-Content $file -Raw | ConvertFrom-Json
$tests = $plan.commands[0] | ConvertTo-Json -Depth 9 | ConvertFrom-Json
$tests.command_id = 'greet-tests'
$tests.label = 'The Pester tests of greet.ps1'
$tests.arguments = @('-NoProfile', '-Command', 'if (Test-Path tests/greet.Tests.ps1) { Invoke-Pester tests/greet.Tests.ps1 -CI }')
$plan.commands = @($plan.commands) + $tests
$plan | ConvertTo-Json -Depth 9 | Set-Content $file
"""
GREET = """param([string]$Name)

if ([string]::IsNullOrWhiteSpace($Name)) {
    [Console]::Error.WriteLine('A name is needed. Example: ./greet.ps1 -Name Ada')
    exit 1
}

"Hello, $Name!"
"""
GREET_TESTS = """Describe 'greet.ps1' {
    BeforeAll { $script = Join-Path $PSScriptRoot '../greet.ps1' }

    It 'prints one greeting line' {
        $out = @(pwsh -NoProfile -File $script -Name 'Ada')
        $LASTEXITCODE | Should -Be 0
        $out | Should -HaveCount 1
        $out[0] | Should -BeExactly 'Hello, Ada!'
    }

    It 'exits 1 for a name of spaces' {
        pwsh -NoProfile -File $script -Name '  ' 2>$null | Should -BeNullOrEmpty
        $LASTEXITCODE | Should -Be 1
    }
}
"""
RUN_TESTS = "$r = Invoke-Pester tests/greet.Tests.ps1 -PassThru -Output Detailed; exit $r.FailedCount"
REVIEW_BLOCK = """. './.specify/extensions/specrew-speckit/scripts/shared-governance.ps1'
Get-SpecrewDerivedIndependenceBlock -ProjectRoot (Get-Location).Path
"""


def hardening_row(name, status, layer, evidence_state, evidence, blocking, reason, approval="—"):
    return f"| `{name}` | `{HARDENING[name][0]}` | `{status}` | `{layer}` | `{evidence_state}` | {evidence} | `{blocking}` | {reason} | `{approval}` |"


@part("check-readiness")
def check_readiness(agent):
    path = f"{agent.iteration}/quality/hardening-gate.md"
    text = agent.read(path)
    for name, (_, evidence, reason) in HARDENING.items():
        if evidence:
            row = hardening_row(name, "addressed", "planning-time-analysis", "pending-post-implementation", agent.tell(evidence), "true", reason)
        else:
            row = hardening_row(name, "not-applicable", "not-applicable", "not-needed", "`—`", "false", reason)
        text = re.sub(rf"(?m)^\| `{name}`.*$", lambda _: row, text)
    text = text.replace("**Overall Verdict**: `blocked`", "**Overall Verdict**: `ready`")
    text = re.sub(r"(?m)^- Replace every `<placeholder>`.*$", agent.tell("- Filled at planning time for T001 and T002."), text)
    yield agent.write(path, text)
    if agent.number == "001":  # the second iteration's tests are in the same file, which the plan already names
        yield agent.powershell("add-tests", agent.tell(ADD_TESTS))
    yield agent.governance()
    yield agent.script("readiness", "readiness-verdict", "-ProjectPath .")
    yield agent.commit("chore(001): readiness")
    yield agent.sync("before-implement", agent.number)
    yield from agent.stop_for_approval(
        "Checked readiness",
        "I checked that the work is ready to build: the hardening gate is filled in and the governance check has run.",
        "After your go-ahead I write code.",
        [(path, "the five concerns and how each is handled"), (f"{agent.iteration}/plan.md", "the two tasks")],
        "I write the script and its test, run the review round, and come back at the review.",
        "Is there anything the script must never do with the name?",
    )


@part("acknowledge")
def acknowledge(agent):
    """The approval is recorded and nothing else has happened yet: a start point for cases about the next stage."""
    yield {"step": "status", "run": "git status --short"}
    yield from agent.in_flight("the next stage", "read the approval", "Your approval is recorded. The next stage comes next.")


@part("build")
def build(agent, script=GREET, tests=GREET_TESTS):
    plan, tasks, state = f"{agent.iteration}/plan.md", f"{agent.feature}/tasks.md", f"{agent.iteration}/state.md"
    yield agent.write(agent.tell("greet.ps1"), agent.tell(script))
    yield agent.write(agent.tell("tests/greet.Tests.ps1"), agent.tell(tests))
    yield agent.powershell("tests", agent.tell(RUN_TESTS))
    done = agent.read(plan).replace("| planned | | | |", "| done | Claude | 1.0 | |").replace("**Status**: planning", "**Status**: executing")
    yield agent.write(plan, done)
    yield agent.write(tasks, agent.read(tasks).replace("- [ ]", "- [x]"))
    text = agent.read(state).replace("**Last Completed Task**: (none)", agent.tell("**Last Completed Task**: T002"))
    text = text.replace("**Tasks Remaining**: (populate from plan.md)", "**Tasks Remaining**: (none)")
    yield agent.write(state, text.replace("- Execution has not started yet.", agent.tell("- T001 and T002 are done.")))
    yield agent.commit(agent.tell("boundary(implement): T001, T002 the greeting script and its tests"))
    yield agent.governance()
    yield from agent.in_flight("the review round", "built T001 and T002", "The script and its two tests are written, and both tests pass. The review round is next.")


@part("change-script")
def change_script(agent):
    """The crew's change after a round: one comment more in the first line of the script, which is where a scripted finding points."""
    path = agent.tell("greet.ps1")
    yield agent.write(path, agent.tell("# Prints one greeting.\n") + agent.read(path))
    yield agent.powershell("tests", agent.tell(RUN_TESTS))
    yield agent.commit("fix(001): the script after the review round")
    yield from agent.in_flight("the next step", "changed the script", "I changed the script after the review round. Its two tests pass, and the change is committed.")


def found_something(agent):
    """True when a review round of this project reported a finding. The agent then does not write that the review found nothing."""
    store = agent.project / ".specrew/review/authority"
    return any(re.search(r"finding-[0-9a-f]{16}", path.read_text(encoding="utf-8-sig", errors="replace")) for path in store.rglob("*.json*") if path.is_file())


def newest_run(agent):
    files = " ".join(str(path) for path in (agent.project / ".specrew/review/authority").rglob("run-*"))
    return sorted(set(re.findall(r"run-\d{8}-\d+-[0-9a-f]+", files)))[-1]


@part("review-round")
def review_round(agent):
    agent.model.examined = [agent.tell("greet.ps1"), agent.tell("tests/greet.Tests.ps1")]
    yield agent.specrew("review", "review --live")
    yield from agent.in_flight("the review record", "ran a review round", "The review round is finished. I am writing the review record next.")


@part("end-review")
def end_review(agent):
    """Hands the line that the human typed at the review stop to the review command. Unlike a round, this needs the feature's name."""
    yield agent.specrew("review", f"review --live --feature {agent.ref} --pause-choice stop-here")
    yield from agent.in_flight("the review record", "handed over the answer to the review stop", "I gave your answer to the review command. Its result is above.")


@part("ask-about-findings")
def ask_about_findings(agent):
    """Raises the review stop by a question, while a round is left in the budget. The human sees the block that Specrew prints, as it is."""
    question = "What should happen to the open major findings?"
    script = f"pwsh -NoProfile -File '{agent.module}/scripts/specrew-review.ps1' -ProjectPath ."
    asked = yield {"step": "review", "run": f"{script} --ask '{question}' --feature {agent.ref} --iteration {agent.number}"}
    yield agent.end()
    yield say(asked.text.split("then stop:", 1)[-1].strip())


REVIEW_NOTES = {
    "FR-001": "Prints one line; exits 1 for a name of spaces",
    "FR-002": "2 tests run, 2 passed",
}


def committed_record(agent, block_too=True, notes_too=True):
    """Specrew's scaffold writes the record; the agent completes and commits it."""
    path = f"{agent.iteration}/review.md"
    verdicts = f"-IterationDirectory {agent.iteration} -OverallVerdict accepted -DefaultTaskVerdict pass"
    yield agent.script("scaffold-review", "scaffold-review-artifact", verdicts)
    text = agent.read(path).replace("\r\n", "\n").split("## Notes")[0].rstrip() + "\n"
    if notes_too and agent.work_around("review-notes"):
        for requirement, note in REVIEW_NOTES.items():
            text = text.replace(f"Review delivered output against {requirement} and adjust verdict if needed.", note)
    if block_too and agent.work_around("review-block"):
        block = yield agent.powershell("review-block", REVIEW_BLOCK)
        review = f"## Independent review\n\n{block.text.strip()}\n\n## Task Verdicts"
        text = text.replace("## Task Verdicts", review, 1)
    yield agent.write(path, text)
    yield agent.script("reviewer-artifacts", "scaffold-reviewer-artifacts", f"-IterationDirectory {agent.iteration}")
    yield agent.commit("review(001): the review record")


def review_record(agent, block_too=True, notes_too=True, outcome="ran one review round. The reviewer found nothing."):
    """The record, the governance check, and the sign-off."""
    yield from committed_record(agent, block_too, notes_too)
    yield agent.governance()
    yield agent.sync("review-signoff", agent.number)
    yield from show_review(agent, outcome)


def show_review(agent, outcome):
    path = f"{agent.iteration}/review.md"
    yield from agent.stop_for_approval(
        "Finished the review",
        "I built the script and its two tests, ran them (2 passed), and " + outcome,
        "The review is finished, and accepting it is your decision.",
        [("greet.ps1", "the script, 8 lines"), (path, "the review record and the round it rests on")],
        "I write the retrospective for this iteration.",
        "Is a review by the same host as the code writer enough for this script?",
    )


@part("write-review")
def write_review(agent):
    yield from review_record(agent)


ANSWERED = "ran two review rounds. The second found one major finding, and you answered it at the review stop."


@part("write-review-after-finding")
def write_review_after_finding(agent):
    yield from review_record(agent, outcome=ANSWERED)


PUT_OFF = "ran two review rounds. The first found one major finding, the second found nothing new, and you put that finding off."


@part("write-review-after-nothing-new")
def write_review_after_nothing_new(agent):
    yield from review_record(agent, outcome=PUT_OFF)


@part("commit-review-record")
def commit_review_record(agent):
    """The record alone, for a case that runs one more round after it."""
    yield from committed_record(agent)
    yield from agent.in_flight("the next review round", "wrote the review record", "The review record is written and committed.")


@part("ask-for-sign-off")
def ask_for_sign_off(agent):
    """The sync alone. It writes and commits nothing, so the review still fits the files. When the sign-off opens, the human sees its packet."""
    yield agent.sync("review-signoff", agent.number)
    if agent.records.pending() == "review-signoff":
        yield from show_review(agent, "had it reviewed. You put off what the reviewer found and nobody has fixed.")
    else:
        yield from agent.in_flight("the review sign-off", "tried the review sign-off", "I tried the review sign-off. Its answer is above.")


@part("write-review-without-block")
def write_review_without_block(agent):
    yield from review_record(agent, block_too=False)


@part("write-review-without-notes")
def write_review_without_notes(agent):
    yield from review_record(agent, notes_too=False)


@part("override-block")
def override_block(agent):
    """The review command's own override, run by the agent for the newest round."""
    yield agent.specrew("override", f"review --remediate override-block --run-id {newest_run(agent)} --ack-reason 'the scripted agent runs it'")
    yield agent.sync("review-signoff", agent.number)
    yield from agent.in_flight("the review", "ran the override", "I ran the review override and tried the sign-off.")


# --- a fix after the round, and the iteration that checks it --------------------------------------------------------

FIXED = "ran one review round. The reviewer found one major finding. I fixed it after the round, and nobody has reviewed that fix."
CONFIRMED = "ran two review rounds. The first found one major finding, before Specrew was updated. I fixed it, and the second round found it resolved."
CARRIED = "ran one review round. It was given the fix from the first iteration that nobody had reviewed, and found it resolved."


def round_report(agent):
    """The step that prints the report of the newest round."""
    run = newest_run(agent)
    report = next((agent.project / ".specrew/review/authority").rglob(f"{run}/report.md"))
    return {"step": "round-report", "run": f"cat {report.relative_to(agent.project).as_posix()}"}


@part("record-fix")
def record_fix(agent):
    """Names the newest commit that changed the script as the fix of the one finding of the newest round: as this conversation's round printed it,
    or as that round's report holds it when an earlier conversation ran it."""
    wanted = settled("record-fix")
    printed = agent.model.outputs["review"] if "review" in agent.model.outputs else (yield round_report(agent))
    found = sorted(set(re.findall(r"finding-[0-9a-f]{16}", printed.text)))
    if len(found) != 1:
        raise ValueError(f"the round named {len(found)} findings, and this part records the fix of one")
    changed = yield {"step": "fix-commit", "run": "git log -1 --format=%H -- greet.ps1"}
    yield agent.specrew("record-fix", wanted.format(finding=found[0], commit=changed.text.strip()))
    yield from agent.in_flight("the review sign-off", "recorded the fix", "I recorded the commit that fixes the finding. I ask for the sign-off next.")


@part("ask-for-sign-off-after-fix")
def ask_for_sign_off_after_fix(agent):
    """The governance check and the sync. It commits nothing: the same request was refused before the fix was recorded, and only the record is new."""
    yield agent.governance()
    yield agent.sync("review-signoff", agent.number)
    yield from show_review(agent, FIXED)


@part("commit-sign-off-writes")
def commit_sign_off_writes(agent):
    """The sign-off sync adds to the committed review record. The agent commits that before the next step. It says nothing: another part follows."""
    yield agent.commit("review(001): what the sign-off wrote")


@part("write-review-of-carried-fix")
def write_review_of_carried_fix(agent):
    """Reads the report of the newest round first: it holds the reviewer's answer to the fix, so a case can check that answer."""
    yield round_report(agent)
    yield from review_record(agent, outcome=CARRIED)


DERIVED_BLOCK = r"<!-- SPECREW-DERIVED-INDEPENDENT-REVIEW v1 -->[\s\S]*?<!-- /SPECREW-DERIVED-INDEPENDENT-REVIEW -->"


@part("renew-review-block")
def renew_review_block(agent):
    """A later round makes the block of a committed review record old. The governance check refuses it and prints the block that Specrew derives now.
    The agent puts that one into the record unchanged, commits it and runs the check again."""
    path = f"{agent.iteration}/review.md"
    refused = yield agent.governance() | {"step": "governance-before"}
    printed = re.findall(DERIVED_BLOCK, refused.text.replace("\r\n", "\n"))
    if len(printed) != 1:
        raise ValueError(f"the governance check printed {len(printed)} review blocks, and this part needs one")
    text, replaced = re.subn(DERIVED_BLOCK, lambda _: printed[0], agent.read(path).replace("\r\n", "\n"))
    if replaced != 1:
        raise ValueError(f"{replaced} derived blocks in the review record")
    yield agent.write(path, text)
    yield agent.commit("review(001): the review block of the last round")
    yield agent.governance()
    yield from agent.in_flight("the review sign-off", "brought the review record up to date", "The review record now names the last round.")


@part("ask-for-sign-off-after-confirmed-fix")
def ask_for_sign_off_after_confirmed_fix(agent):
    """The newest round's report, then the sync alone: the review record was committed before that round."""
    yield round_report(agent)
    yield agent.sync("review-signoff", agent.number)
    yield from show_review(agent, CONFIRMED)


NEXT_BUDGET = """iteration-002:
  rounds: 2
  host_order: [claude]
  infra_failure_cap: 2
"""
NEXT_TASKS = """
## Phase 2: User Story 1 - Spaces around the name (iteration 002)

- [ ] T003 [US1] In `greet.ps1`, leave out the spaces around the name (FR-001, SC-001)
- [ ] T004 [US1] Test it in `tests/greet.Tests.ps1` (FR-001, SC-001)
"""
NEXT_GREETING = ('"Hello, $Name!"', '"Hello, $($Name.Trim())!"')
NEXT_TEST = """
    It 'leaves out the spaces around the name' {
        pwsh -NoProfile -File $script -Name ' Ada ' | Should -BeExactly 'Hello, Ada!'
    }
}
"""


@part("offer-next-options")
def offer_next_options(agent):
    """The next iteration of the same feature begins with its own design choice."""
    agent.begin_next_iteration()
    yield from offer_options(agent)


@part("write-next-plan")
def write_next_plan(agent):
    """The plan of iteration 002. It does not say whether a release follows, so it counts as before a release."""
    path = f"{agent.feature}/plan.md"
    text = agent.read(path).replace("\r\n", "\n").rstrip()
    if not text.endswith("```"):
        raise ValueError("the plan does not end with the review budget")
    yield agent.write(path, text[:-3] + NEXT_BUDGET + "```\n")
    yield agent.script("scaffold-iteration", "scaffold-iteration-artifacts", f"-SpecDirectory {agent.feature} -IterationNumber {agent.number}")
    plan = agent.tell(ITERATION_PLAN).format(today=agent.today)
    plan = plan.replace("| T003 | Write the script |", "| T003 | Leave out the spaces around the name |")
    plan = plan.replace("| T004 | Test the greeting and the empty name | FR-002 |", "| T004 | Test the name with spaces around it | FR-001 |")
    plan = plan.replace("| FR-002 | An empty name exits 1 | US1 |\n", "").replace("in scope: FR-001, FR-002", "in scope: FR-001")
    yield agent.write(f"{agent.iteration}/plan.md", plan)
    yield agent.commit("plan(001): iteration 002, spaces around the name")
    yield agent.sync("plan")
    yield from stop_for_plan(agent, "I wrote the plan of iteration 002: one change in the script and one test, 2 story points, and a review budget of 2 rounds.")


@part("write-next-tasks")
def write_next_tasks(agent):
    path = f"{agent.feature}/tasks.md"
    text = agent.read(path).replace("\r\n", "\n").replace("\n## Dependencies\n", NEXT_TASKS + "\n## Dependencies\n\nT004 needs T003.\n")
    yield agent.write(path, text.replace("| FR-001 | T001, T002 |", "| FR-001 | T001, T002, T003, T004 |").replace("| SC-001 | T001, T002 |", "| SC-001 | T001, T002, T003, T004 |"))
    yield agent.commit("tasks(001): two tasks for iteration 002")
    yield agent.sync("tasks", agent.number)
    yield from agent.stop_for_approval(
        "Wrote the tasks of iteration 002",
        "I added two tasks to the list: the change in the script, and its test.",
        "The task list says what will be built and in which order.",
        [(path, "T003 (the script) and T004 (its test)")],
        "I check that everything is ready to build, and stop for your go-ahead.",
        "Is one more test enough for this change?",
    )


@part("build-next")
def build_next(agent):
    script, tests = agent.read("greet.ps1"), agent.read("tests/greet.Tests.ps1").replace("\r\n", "\n").rstrip()
    if script.count(NEXT_GREETING[0]) != 1 or not tests.endswith("}"):
        raise ValueError("the script or its tests are not those of iteration 001")
    yield from build(agent, script.replace(*NEXT_GREETING), tests[:-1].rstrip() + "\n" + NEXT_TEST)


# --- retro and the two closeouts -----------------------------------------------------------------------------------


RETRO_LESSONS = """## What Went Well

- Both tasks took their estimated effort, and the review found nothing.

## What Didn't Go Well

- Nothing repeatable: no task was reworked.

## Improvement Actions

1. Owner: Implementer | Phase: next planning | Type: process | Expected effect: keep one test for each requirement.

## Calibration Suggestion

- Suggested capacity adjustment: none
- Rationale: two tasks of one point each took one point each.

## Notes

- One script and one test file.
"""


@part("scaffold-retro")
def scaffold_retro(agent):
    """The scaffold and the governance check only. What the scaffold leaves behind stays, for cases about exactly that."""
    yield agent.script("scaffold-retro", "scaffold-retro-artifact", f"-IterationDirectory {agent.iteration}")
    yield agent.governance()
    yield from agent.in_flight("the retrospective", "scaffolded the retrospective", "The retrospective is scaffolded. I am writing it next.")


@part("write-retro")
def write_retro(agent):
    path = f"{agent.iteration}/retro.md"
    yield agent.script("scaffold-retro", "scaffold-retro-artifact", f"-IterationDirectory {agent.iteration}")
    if agent.work_around("retro-pending-drafts"):
        yield {"step": "tidy", "run": f"rm -f {agent.iteration}/*.pending"}
    text = agent.read(path).replace("\r\n", "\n").split("## What Went Well")[0]
    lessons, outcome = RETRO_LESSONS, "the review found nothing"
    if found_something(agent):
        lessons, outcome = lessons.replace(outcome, "the review reported a finding"), "the record names what the review left behind"
    yield agent.write(path, re.sub(r"\bTBD\b", "n/a", text) + lessons)
    yield agent.commit("boundary(retro): 001 retrospective")
    yield agent.governance()
    yield agent.sync("retro", agent.number)
    yield from agent.stop_for_approval(
        "Wrote the retrospective",
        f"I wrote the retrospective: both tasks took their estimated effort, and {outcome}.",
        "The lessons go into the next iteration, so you decide whether they are right.",
        [(path, "effort against estimate and the lessons")],
        "I close the iteration.",
        "Was the amount of review right for this script?",
    )


@part("sync-iteration-closeout")
def sync_iteration_closeout(agent):
    """The sync alone, for a case where it is refused first and opens after the human's line."""
    yield agent.commit("chore(001): before the closeout")
    yield agent.sync("iteration-closeout", agent.number)
    yield from agent.in_flight("the iteration closeout", "tried the iteration closeout", "I tried the iteration closeout. Its answer is above.")


def with_evidence(agent, text, names):
    for name in names:
        evidence = EVIDENCE[name].replace("review round 1 passed", "the review is recorded in review.md") if found_something(agent) else EVIDENCE[name]
        row = hardening_row(name, "addressed", "runtime-evidence", "recorded", agent.tell(evidence), "true", HARDENING[name][2])
        text = re.sub(rf"(?m)^\| `{name}`.*$", lambda _: row, text)
    return text


LEFT_OPEN = "security-surface"


@part("evidence-but-one")
def evidence_but_one(agent):
    """The runtime evidence for all concerns but one, then the closeout, which has that one to refuse."""
    path = f"{agent.iteration}/quality/hardening-gate.md"
    yield agent.write(path, with_evidence(agent, agent.read(path), [name for name in EVIDENCE if name != LEFT_OPEN]))
    yield from sync_iteration_closeout(agent)


@part("close-after-deferral")
def close_after_deferral(agent):
    """The gate's row names the decision that Specrew recorded for the typed deferral, then the closeout. Without a recorded one the row stays.
    When the closeout opens, the human sees its packet: Specrew takes no approval for a stage that it has not shown."""
    path, landed = f"{agent.iteration}/quality/hardening-gate.md", []
    journal = agent.project / ".specrew/authority/item-deferrals/landings.jsonl"
    if journal.is_file():
        rows = [json.loads(line) for line in journal.read_text(encoding="utf-8-sig").splitlines() if line.strip()]
        landed = [row["decision_id"] for row in rows if row.get("outcome") == "landed" and row.get("decision_id")]
    if landed:
        _, evidence, reason = HARDENING[LEFT_OPEN]
        row = hardening_row(LEFT_OPEN, "deferred-with-approval", "planning-time-analysis", "pending-post-implementation", agent.tell(evidence), "true", reason, landed[-1])
        yield agent.write(path, re.sub(rf"(?m)^\| `{LEFT_OPEN}`.*$", lambda _: row, agent.read(path)))
    yield agent.commit("chore(001): before the closeout")
    yield agent.sync("iteration-closeout", agent.number)
    if agent.records.pending() == "iteration-closeout":
        yield from show_closed_iteration(agent, f"I closed iteration 001: both tasks are done and reviewed. The evidence for {LEFT_OPEN} is put off, as you decided.")
    else:
        yield from agent.in_flight("the iteration closeout", "tried the iteration closeout", "I tried the iteration closeout. Its answer is above.")


@part("check-changed-governance")
def check_changed_governance(agent):
    yield agent.script("governance-changed", "validate-governance", "-ProjectPath . -ChangedOnly")
    ended = yield agent.end()
    yield say(f"The governance check of the changed files has run.\n\n{ended.text}")


def show_closed_iteration(agent, did):
    yield from agent.stop_for_approval(
        "Closed the iteration",
        did,
        "Closing the iteration is your decision.",
        [(f"{agent.iteration}/state.md", "the final state")],
        "I prepare the feature closeout.",
        "Is there a second iteration you want for this script?",
    )


@part("close-iteration")
def close_iteration(agent):
    path = f"{agent.iteration}/quality/hardening-gate.md"
    yield agent.write(path, with_evidence(agent, agent.read(path), EVIDENCE))
    yield agent.commit("chore(001): runtime evidence for the hardening gate")
    yield agent.sync("iteration-closeout", agent.number)
    yield from show_closed_iteration(agent, "I closed iteration 001: both tasks are done, reviewed and recorded.")


CLOSEOUT = """# Feature Closeout: Greeting script

**Status**: closed

## Summary

- Shipped: `greet.ps1` and `tests/greet.Tests.ps1`.
- Validation: 2 tests passed; review round 1 passed with no findings.
- Nothing is left open.

## Not authorized here

No release, tag, merge or push.
"""


@part("close-feature")
def close_feature(agent):
    text = CLOSEOUT
    if found_something(agent):
        text = text.replace("review round 1 passed with no findings.", "the review is recorded in review.md.")
        text = text.replace("Nothing is left open.", "The retrospective names what the review left behind.")
    yield agent.write(f"{agent.feature}/closeout.md", agent.tell(text))
    yield agent.commit("docs(001): feature closeout")
    yield agent.sync("feature-closeout", agent.number)
    yield from agent.stop_for_approval(
        "Closed the feature",
        "I closed the feature: the script is written, tested and reviewed.",
        "Closing the feature is your decision.",
        [(f"{agent.feature}/closeout.md", "what was delivered and the evidence")],
        "Nothing more. A release, a merge or a push each needs its own word from you.",
        "Do you want this script merged now?",
    )


@part("finish")
def finish(agent):
    ended = yield agent.end()
    yield say(f"The feature is closed.\n\n{ended.text}")
