# Feature 207 iteration 002 T012 (FR-048): the stages of the walk's first layer, for the driver in lifecycle-walk.ps1.
#
# Each function plays the agent for one part of the lifecycle of a tiny feature (a greeting script), with the human's
# lines between, and returns what it observed for the suite to assert on. The agent's steps are the product's own
# commands, in the order the agent guidance gives. The human's approval line is never written here: it is read from the
# pending-verdict artifact, where the product offers it, and typed as offered.
Set-StrictMode -Version Latest
# The review stage starts the product's review command. Its reviewer is the walk's stand-in; the helper below proves it.
. (Join-Path $PSScriptRoot 'reviewer-stub.ps1')

function Get-SpecrewWalkOfferedApproval {
    # The approval line the product offers for the waiting boundary, from the pending-verdict artifact. Empty when no
    # approval is waiting.
    param($Walk)
    $path = Join-Path $Walk.Root '.specrew/runtime/pending-verdict-stop.md'
    if (-not (Test-Path -LiteralPath $path)) { return '' }
    $match = [regex]::Match([IO.File]::ReadAllText($path), '(?m)^\W*Human approval phrase\W*:\W*(?<line>[a-z][a-z -]+?)\W*$')
    if ($match.Success) { return $match.Groups['line'].Value.Trim() }
    return ''
}

function Get-SpecrewWalkOfferedLine {
    # A line the product offered in a refusal, found by a pattern with one group. Exactly one distinct line must match.
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text, [Parameter(Mandatory)][string]$Pattern)
    $flat = ($Text -replace '\s*[\r\n]+\s*(\|\s*)?', ' ')
    $found = @([regex]::Matches($flat, $Pattern) | ForEach-Object { $_.Groups[1].Value.Trim() } | Select-Object -Unique)
    if ($found.Count -eq 1) { return $found[0] }
    return ''
}

function New-SpecrewWalkPacket {
    # The six-section packet of a boundary stop. {declared} is where the turn-end script's own lines go.
    param($Walk, [string]$Did, [string]$Why, [string]$Path, [string]$Note, [string]$Next, [string]$Prompt)
    $link = 'file:///' + (Join-Path $Walk.Root $Path).Replace('\', '/')
    return "## What I Just Did`n`n$Did`n`n## Why I Stopped`n`n$Why`n`n## What Needs Your Review`n`n- $link - $Note`n`n## What Happens Next`n`n$Next`n`n" +
    "## Discussion Prompts`n`n1. $Prompt`n`n## What I Need From You`n`nI recommend approving.`n`n{declared}"
}

function Get-SpecrewWalkGreetingSpec {
    param([string]$FeatureRef = '001-greet')
    return @'
# Feature Specification: Greeting script

**Feature Branch**: `{ref}`
**Created**: 2026-01-01
**Status**: Draft
**Input**: User description: "A tiny script that prints a greeting."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Print a greeting (Priority: P1)

The owner runs the script with a name and sees one greeting line.

**Why this priority**: It is the whole feature.

**Independent Test**: Run `greet.ps1 -Name Ada` and read the output.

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

- **SC-001**: Running the script with a name prints exactly one line, the greeting.
- **SC-002**: Running it with an empty name exits 1.

## Assumptions

- PowerShell 7 is installed. No regulation applies. No new dependency. Single local user.
'@.Replace('{ref}', $FeatureRef)
}

function Get-SpecrewWalkProductRecord {
    return @'
schema_version: "1.0"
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
'@
}

function Invoke-SpecrewWalkSpecifyStage {
    # From a new session to the approved specify boundary, in four turns:
    #   1. the request: the agent creates the governed feature and asks the product questions;
    #   2. the human answers: the agent records the answers, writes the spec and runs the specify sync, which is refused
    #      because no design workshop is recorded, and offers one line;
    #   3. the human types the offered line: the sync opens the approval, and the agent stops with the packet;
    #   4. the human types the approval the product offered.
    # -WorkshopAtIntake (002 T015): the workshop is settled before the spec is written, the order the design workshop
    # skill gives. No sync is run first: the agent asks whether to hold the workshop, the human types the line the
    # project's deployed skill names for a human who does not want one, and the agent writes the spec after that.
    param($Walk, [switch]$WorkshopAtIntake)
    $seen = [ordered]@{}

    $turn = Start-SpecrewWalkTurn -Walk $Walk -Line 'Build a tiny PowerShell script greet.ps1 that prints a greeting for a name I pass in.'
    $seen.FirstPromptExit = $turn.Prompt.ExitCode
    $seen.FirstToken = $Walk.Token
    # A stored project (002 T015) already holds a feature: the walk's feature is the one folder this step adds.
    $specs = Join-Path $Walk.Root 'specs'
    $earlier = @(Get-ChildItem -LiteralPath $specs -Directory -ErrorAction SilentlyContinue | ForEach-Object Name)
    $created = Invoke-SpecrewWalkScript -Walk $Walk -Name 'create-feature' -Script 'create-governed-feature' -Arguments @('-Json', '-ShortName', 'greet', 'A tiny greeting script')
    $seen.CreateExit = $created.ExitCode
    $features = @(Get-ChildItem -LiteralPath $specs -Directory -ErrorAction SilentlyContinue | Where-Object { $earlier -notcontains $_.Name })
    if ($features.Count -ne 1) { throw "create-governed-feature added $($features.Count) feature folders:`n$($created.Text)" }
    $Walk.FeatureRef = $features[0].Name
    $feature = "specs/$($Walk.FeatureRef)"
    $asked = Complete-SpecrewWalkTurn -Walk $Walk -Kind conversational -Summary 'asked the product questions' -Reply (
        "Specrew is active. Who is it for, what pain does it solve, what is the smallest useful version, and which regulation applies, if any?`n`n{declared}")
    $seen.QuestionMarkerShown = ($asked.Reply -match 'SPECREW-WORKSHOP-QUESTION: \S+ product-domain/product-domain')
    $seen.FirstStopExit = $asked.Stop.ExitCode

    $turn = Start-SpecrewWalkTurn -Walk $Walk -Line 'It is for me, the project owner. The pain is retyping greetings. The smallest version is one script with one name parameter and one printed line. No regulation applies.'
    $receipts = Join-Path $Walk.Root '.specrew/runtime/workshop-authority.jsonl'
    $seen.AnswerReceipts = @(if (Test-Path -LiteralPath $receipts) { Get-Content -LiteralPath $receipts | Where-Object { $_.Trim() } }).Count
    Write-SpecrewWalkFile -Walk $Walk -Path "$feature/workshop/product-domain.yml" -Text ((Get-SpecrewWalkProductRecord) + "`n")
    Write-SpecrewWalkFile -Walk $Walk -Path "$feature/workshop/product-domain.md" -Text "# Product`n`nOne local script, one name parameter, one printed line. Single user. Compliance: none. Depth: light.`n"
    $lens = Invoke-SpecrewWalkScript -Walk $Walk -Name 'lens-product-domain' -Script 'confirm-workshop-lens' -Arguments @('-ProjectRoot', '.', '-FeatureRef', $Walk.FeatureRef, '-Lens', 'product-domain',
        '-Decision', 'One local script, one name parameter, one printed line; no regulation; light depth.', '-Depth', 'light', '-Agenda', 'Who, pain, MVP and regulation?')
    $seen.LensExit = $lens.ExitCode
    $seen.LensText = $lens.Text
    $writeSpec = {
        Write-SpecrewWalkFile -Walk $Walk -Path "$feature/spec.md" -Text ((Get-SpecrewWalkGreetingSpec -FeatureRef $Walk.FeatureRef) + "`n")
        $null = Invoke-SpecrewWalkCommit -Walk $Walk -Message 'spec(001): greeting script'
    }
    if ($WorkshopAtIntake) {
        $skill = @('.claude/skills', '.agents/skills', '.github/skills' | ForEach-Object { Join-Path $Walk.Root "$_/specrew-design-workshop/SKILL.md" } |
                Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1)
        $seen.SkillPath = if ($skill.Count -eq 1) { $skill[0] } else { '' }
        $seen.OfferedSkipLine = if ($seen.SkillPath) { Get-SpecrewWalkOfferedLine -Text ([IO.File]::ReadAllText($seen.SkillPath)) -Pattern 'can type only this as the message:\s*`([a-z][a-z ]+)`' } else { '' }
    }
    else {
        & $writeSpec
        $refused = Invoke-SpecrewWalkSync -Walk $Walk -Boundary specify
        $seen.RefusedSyncExit = $refused.ExitCode
        $seen.RefusedSyncText = $refused.Text
        $seen.RecordsAfterRefusal = Get-SpecrewWalkRecords -Walk $Walk
        $seen.OfferedSkipLine = Get-SpecrewWalkOfferedLine -Text $refused.Text -Pattern 'they type only this as their message:\s*([a-z][a-z ]+?)(?=\s+-\s|\s*$)'
    }
    $null = Complete-SpecrewWalkTurn -Walk $Walk -Kind conversational -Summary 'asked about the workshop' -Reply (
        "Your product answers are recorded and the spec is written. Do you want to hold the design workshop for this feature?`n`n{declared}")
    if (-not $seen.OfferedSkipLine) { return [pscustomobject]$seen }

    $turn = Start-SpecrewWalkTurn -Walk $Walk -Line $seen.OfferedSkipLine
    if ($WorkshopAtIntake) { & $writeSpec }
    $opened = Invoke-SpecrewWalkSync -Walk $Walk -Boundary specify
    $seen.OpenSyncExit = $opened.ExitCode
    $seen.OpenSyncText = $opened.Text
    $seen.RecordsAfterOpen = Get-SpecrewWalkRecords -Walk $Walk
    $stopped = Complete-SpecrewWalkTurn -Walk $Walk -Kind boundary -Summary 'Wrote the greeting spec' -Reply (New-SpecrewWalkPacket -Walk $Walk -Did 'I wrote the greeting script spec: two requirements and two success criteria.' `
            -Why 'The spec is ready and needs your decision before I look for open questions in it.' -Path "$feature/spec.md" -Note 'the two requirements, FR-001 and FR-002' `
            -Next 'I check the spec for open questions and bring them to you at the clarify stop.' -Prompt 'Should a name of spaces only count as empty? The spec says yes.')
    $seen.PacketHasMarker = ($seen.RecordsAfterOpen.Marker -and $stopped.Reply.Contains($seen.RecordsAfterOpen.Marker))
    $seen.BoundaryStopExit = $stopped.Stop.ExitCode
    $seen.BoundaryStopText = $stopped.Stop.Text
    $seen.RecordsAfterStop = Get-SpecrewWalkRecords -Walk $Walk
    $seen.OfferedApproval = Get-SpecrewWalkOfferedApproval -Walk $Walk
    if (-not $seen.OfferedApproval) { return [pscustomobject]$seen }

    $turn = Start-SpecrewWalkTurn -Walk $Walk -Line $seen.OfferedApproval
    $seen.ApprovalPromptExit = $turn.Prompt.ExitCode
    $seen.ApprovalPromptText = $turn.Prompt.Text
    $seen.RecordsAfterApproval = Get-SpecrewWalkRecords -Walk $Walk
    return [pscustomobject]$seen
}

# --- the end of a stage ----------------------------------------------------------------------------------------------

function Invoke-SpecrewWalkBoundary {
    # The end of a stage, as the agent and then the human do it: the boundary sync, the six-section packet with the lines
    # the turn-end script returns, the turn end, and then the approval, typed as the pending-verdict artifact offers it.
    # The turn that the approval opens stays open: the next stage's work belongs to it, as the product says ("the next
    # stage begins in this turn").
    param($Walk, [Parameter(Mandatory)][string]$Boundary, [string]$IterationNumber = '', [Parameter(Mandatory)][string]$Summary, [Parameter(Mandatory)][hashtable]$Packet)
    $seen = [ordered]@{
        Boundary = $Boundary; SyncExit = $null; SyncText = ''; Open = $null; PacketHasMarker = $false; StopExit = $null; StopText = ''; StopBlocks = @(); AfterStop = $null
        OfferedApproval = ''; ApprovalPromptExit = $null; ApprovalPromptText = ''; After = $null
    }
    $sync = Invoke-SpecrewWalkSync -Walk $Walk -Boundary $Boundary -IterationNumber $IterationNumber
    $seen.SyncExit = $sync.ExitCode
    $seen.SyncText = $sync.Text
    $seen.Open = Get-SpecrewWalkRecords -Walk $Walk
    $stopped = Complete-SpecrewWalkTurn -Walk $Walk -Kind boundary -Summary $Summary -Reply (New-SpecrewWalkPacket -Walk $Walk @Packet)
    $seen.PacketHasMarker = [bool]($seen.Open.Marker -and $stopped.Reply.Contains($seen.Open.Marker))
    $seen.StopExit = $stopped.Stop.ExitCode
    $seen.StopText = $stopped.Stop.Text
    $seen.StopBlocks = @($stopped.Blocks)
    $seen.AfterStop = Get-SpecrewWalkRecords -Walk $Walk
    $seen.OfferedApproval = Get-SpecrewWalkOfferedApproval -Walk $Walk
    if ($seen.OfferedApproval) {
        $turn = Start-SpecrewWalkTurn -Walk $Walk -Line $seen.OfferedApproval
        $seen.ApprovalPromptExit = $turn.Prompt.ExitCode
        $seen.ApprovalPromptText = $turn.Prompt.Text
        $seen.After = Get-SpecrewWalkRecords -Walk $Walk
    }
    return [pscustomobject]$seen
}

function Get-SpecrewWalkToday { return (Get-Date).ToString('yyyy-MM-dd') }
function Get-SpecrewWalkLink { param($Walk, [string]$Path) return ('file:///' + (Join-Path $Walk.Root $Path).Replace('\', '/')) }

# --- clarify ---------------------------------------------------------------------------------------------------------

function Invoke-SpecrewWalkClarifyStage {
    # In the turn the specify approval opened: the Clarifications section, the commit, the sync, the stop, the approval.
    param($Walk)
    $spec = "specs/$($Walk.FeatureRef)/spec.md"
    $session = "### Session $(Get-SpecrewWalkToday)`n`n- Q: Does a name of spaces only count as empty? -> A: Yes, as FR-002 says. Nothing else was open, so no more questions were asked.`n"
    Write-SpecrewWalkFile -Walk $Walk -Path $spec -Text ((Read-SpecrewWalkFile -Walk $Walk -Path $spec).TrimEnd() + "`n`n## Clarifications`n`n" + $session)
    $null = Invoke-SpecrewWalkCommit -Walk $Walk -Message 'spec(001): clarifications'
    return (Invoke-SpecrewWalkBoundary -Walk $Walk -Boundary clarify -Summary 'Clarified the spec' -Packet @{
            Did = 'I added a Clarifications section to the spec. One question was open and the spec already answers it.'
            Why = 'The spec is ready to plan from, and planning turns it into work.'; Path = $spec; Note = 'the Clarifications section at the end'
            Next = 'I compare design options and bring them to you.'; Prompt = 'Is anything about the empty-name rule still open for you?'
        })
}

# --- plan ------------------------------------------------------------------------------------------------------------

function Get-SpecrewWalkDesignAnalysis {
    param($Walk, [Parameter(Mandatory)][string]$Decision)
    $option = @'
### Option {letter}: {name}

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

'@
    $fill = {
        param([hashtable]$Values)
        $text = $option
        foreach ($key in $Values.Keys) { $text = $text.Replace('{' + $key + '}', [string]$Values[$key]) }
        return $text
    }
    $options = (& $fill @{ letter = 'A'; name = 'Simplest'; approach = 'One script with an inline check and one output line.'; pattern = 'Single script'; effort = '1 story point'
            gain = 'Nothing to learn, one file'; cost = 'No reusable function'; why = 'Fewest parts; the script is the contract.'; diagram = 'N[Name] --> C{Empty?} --> O[Greeting or exit 1]' }) +
    (& $fill @{ letter = 'B'; name = 'Reasonable'; approach = 'A function in a module, called by a thin script.'; pattern = 'Function plus entry script'; effort = '2 story points'
            gain = 'The function can be reused'; cost = 'Two files for one line of output'; why = 'Separates the entry point from the logic.'; diagram = 'N[Name] --> S[Script] --> M[Function] --> O[Greeting]' })
    $design = @'
# Design Analysis: Greeting script, iteration 001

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
'@
    return $design.Replace('{ref}', $Walk.FeatureRef).Replace('{today}', (Get-SpecrewWalkToday)).Replace('{spec}', (Get-SpecrewWalkLink -Walk $Walk -Path "specs/$($Walk.FeatureRef)/spec.md")).Replace('{options}', $options).Replace('{decision}', $Decision)
}

function Get-SpecrewWalkPlanText {
    param($Walk, [Parameter(Mandatory)][ValidateSet('feature', 'iteration', 'tasks')][string]$Kind)
    $texts = @{
        feature   = @'
# Implementation Plan: Greeting script

**Branch**: `{ref}` | **Date**: {today} | **Spec**: {spec}

## Summary

One PowerShell script, `greet.ps1`, prints `Hello, <name>!` and exits 1 for an empty name. The design is Option A.

## Technical Context

- **Language/Version**: PowerShell 7
- **Primary Dependencies**: none added
- **Testing**: one test script, `tests/greet.tests.ps1`
- **Target Platform**: the owner's machine

## Constitution Check

Spec first, one human approval per boundary, no new dependency: met.

## Project Structure

```text
greet.ps1
tests/greet.tests.ps1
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
'@
        iteration = @'
# Iteration Plan: 001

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
| T002 | Test the greeting and the empty name | FR-002 | US1 | 1.0 | Implementer | tests/greet.tests.ps1 | planned | | | |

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
'@
        tasks     = @'
# Tasks: Greeting script

**Input**: [plan.md](plan.md), [spec.md](spec.md)

## Phase 1: User Story 1 - Print a greeting (Priority: P1)

- [ ] T001 [US1] Write `greet.ps1`: print `Hello, <name>!`, exit 1 for an empty name (FR-001, FR-002, SC-001)
- [ ] T002 [US1] Test both in `tests/greet.tests.ps1` (FR-001, FR-002, SC-001, SC-002)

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
'@
    }
    return ($texts[$Kind].Replace('{ref}', $Walk.FeatureRef).Replace('{today}', (Get-SpecrewWalkToday)).Replace('{spec}', (Get-SpecrewWalkLink -Walk $Walk -Path "specs/$($Walk.FeatureRef)/spec.md")) + "`n")
}

function Invoke-SpecrewWalkAgentCode {
    # A few lines of PowerShell the agent runs in the project, from a file in the walk's own temp folder.
    param($Walk, [Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][string]$Code)
    $file = Join-Path $Walk.Work "tmp/$Name.ps1"
    [IO.File]::WriteAllText($file, $Code, [Text.UTF8Encoding]::new($false))
    return (Invoke-SpecrewWalkStep -Walk $Walk -Name $Name -Executable 'pwsh' -Arguments @('-NoProfile', '-NonInteractive', '-File', $file))
}

function Invoke-SpecrewWalkPlanStage {
    # Two turns. In the turn the clarify approval opened, the agent compares two options and asks. The human chooses in
    # the words the design-analysis template gives for the decision; the agent records the choice, passes the design gate,
    # writes the plans and stops at the plan boundary; the human approves.
    param($Walk)
    $ref = $Walk.FeatureRef
    $feature = "specs/$ref"
    $iteration = "$feature/iterations/001"
    $design = "$iteration/design-analysis.md"
    $seen = [ordered]@{}

    $setup = Invoke-SpecrewWalkStep -Walk $Walk -Name 'setup-plan' -Executable 'pwsh' -Arguments @('-NoProfile', '-NonInteractive', '-File', '.specify/scripts/powershell/setup-plan.ps1', '-Json')
    $seen.SetupPlanExit = $setup.ExitCode
    $seen.SetupPlanText = $setup.Text
    Write-SpecrewWalkFile -Walk $Walk -Path $design -Text (Get-SpecrewWalkDesignAnalysis -Walk $Walk -Decision 'Pending: the human has not chosen yet.')
    $null = Invoke-SpecrewWalkCommit -Walk $Walk -Message 'docs(001): design options'
    $offered = Complete-SpecrewWalkTurn -Walk $Walk -Kind conversational -Summary 'offered two design options' -Reply (
        "## Design options`n`n- Option A, Simplest: one script with an inline empty-name check (1 point).`n- Option B, Reasonable: a function in a module and a thin script (2 points).`n`n" +
        "I recommend Option A, because the output is one line. Full text: $(Get-SpecrewWalkLink -Walk $Walk -Path $design)`n`nWhich option do you choose, and why?`n`n{declared}")
    $seen.OptionsStopExit = $offered.Stop.ExitCode
    $seen.OptionsStopText = $offered.Stop.Text

    # The decision's words come from the product's own design-analysis template (its Decision verdict line).
    $template = [IO.File]::ReadAllText((Join-Path $Walk.Root '.specify/extensions/specrew-speckit/templates/design-analysis.template.md'))
    $shape = [regex]::Match($template, '(?m)^- \*\*Decision verdict\*\*:\s*(?<line>.+?)\s*$')
    $seen.DecisionShape = if ($shape.Success) { $shape.Groups['line'].Value } else { '' }
    if (-not $seen.DecisionShape) { return [pscustomobject]$seen }
    $choice = $seen.DecisionShape.Replace('<X>', 'A')
    $before = Get-SpecrewWalkRecords -Walk $Walk
    $turn = Start-SpecrewWalkTurn -Walk $Walk -Line "$choice, because one line of output needs one file"
    $seen.ChoicePromptExit = $turn.Prompt.ExitCode
    $seen.ChoicePromptText = $turn.Prompt.Text
    $afterChoice = Get-SpecrewWalkRecords -Walk $Walk
    $seen.ChoiceApprovedNothing = (($afterChoice.History -join ',') -eq ($before.History -join ',') -and $afterChoice.LastAuthorized -eq $before.LastAuthorized)

    $decision = "- **Decision verdict**: $choice`n- **Chosen option**: Option A`n- **Reason**: One line of output needs one file.`n- **Modifications**: None`n- **Design-analysis draft commit**: ``{draft}```n- **Decision recorded in commit**: ``{recorded}``"
    $draft = (Invoke-SpecrewWalkStep -Walk $Walk -Name 'head' -Executable 'git' -Arguments @('rev-parse', '--short', 'HEAD')).Text.Trim()
    Write-SpecrewWalkFile -Walk $Walk -Path $design -Text (Get-SpecrewWalkDesignAnalysis -Walk $Walk -Decision $decision.Replace('{draft}', $draft).Replace('{recorded}', $draft))
    $null = Invoke-SpecrewWalkCommit -Walk $Walk -Message 'docs(001): the option decision'
    $recorded = (Invoke-SpecrewWalkStep -Walk $Walk -Name 'head' -Executable 'git' -Arguments @('rev-parse', '--short', 'HEAD')).Text.Trim()
    Write-SpecrewWalkFile -Walk $Walk -Path $design -Text (Get-SpecrewWalkDesignAnalysis -Walk $Walk -Decision $decision.Replace('{draft}', $draft).Replace('{recorded}', $recorded))
    $gateCode = @'
$ErrorActionPreference = 'Stop'
. (Join-Path $env:SPECREW_MODULE_PATH 'scripts/internal/design-analysis-gate.ps1')
$packet = New-SpecrewDesignAnalysisGatePacket -Fields @{
    Feature = '{ref}'; Iteration = '001'; Verdict = '{verdict}'; WhatIJustDid = 'Compared two options.'
    WhyIStopped = 'The design choice is yours.'; WhatNeedsYourReview = '{link}'; WhatHappensNext = 'I write the plan.'
    DiscussionPrompts = 'Is one file enough?'; WhatINeedFromYou = 'Your option.'
}
Save-SpecrewDesignAnalysisGatePacket -ProjectRoot . -FeatureRef '{ref}' -IterationNumber '001' -PacketText $packet | Out-Null
Invoke-SpecrewDesignAnalysisPrePlanGate -ProjectRoot . -FeatureRef '{ref}' -IterationNumber '001' | Format-List
'@
    $gate = Invoke-SpecrewWalkAgentCode -Walk $Walk -Name 'design-gate' -Code $gateCode.Replace('{ref}', $ref).Replace('{verdict}', $choice).Replace('{link}', (Get-SpecrewWalkLink -Walk $Walk -Path $design))
    $seen.DesignGateExit = $gate.ExitCode
    $seen.DesignGateText = $gate.Text

    $profile_ = Invoke-SpecrewWalkScript -Walk $Walk -Name 'quality-profile' -Script 'resolve-quality-profile' -Arguments @('-ProjectPath', '.', '-OutputFormat', 'Markdown')
    $seen.QualityProfileExit = $profile_.ExitCode
    Write-SpecrewWalkFile -Walk $Walk -Path "$feature/plan.md" -Text (Get-SpecrewWalkPlanText -Walk $Walk -Kind feature)
    Write-SpecrewWalkFile -Walk $Walk -Path "$feature/research.md" -Text "# Research`n`n- Decision: one output line, and ``exit 1`` for the error. Rationale: a caller can read both.`n"
    Write-SpecrewWalkFile -Walk $Walk -Path "$feature/data-model.md" -Text "# Data model`n`nOne input, ``Name`` (text, not empty). Nothing is stored.`n"
    Write-SpecrewWalkFile -Walk $Walk -Path "$feature/quickstart.md" -Text "# Quickstart`n`n1. Run ``./greet.ps1 -Name Ada``. It prints ``Hello, Ada!``.`n2. Run ``./greet.ps1 -Name `"`"``. It exits 1.`n"
    Write-SpecrewWalkFile -Walk $Walk -Path "$feature/contracts/greet.md" -Text "# Contract: greet.ps1`n`n``-Name <text>`` prints one line and exits 0; empty text prints an error and exits 1.`n"
    Write-SpecrewWalkFile -Walk $Walk -Path "$feature/review-diagrams.md" -Text "# Review diagrams`n`n``````mermaid`nflowchart LR`n  N[Name] --> C{Empty?} --> O[Greeting or exit 1]`n```````n"
    $scaffold = Invoke-SpecrewWalkScript -Walk $Walk -Name 'scaffold-iteration' -Script 'scaffold-iteration-artifacts' -Arguments @('-SpecDirectory', $feature, '-IterationNumber', '001')
    $seen.ScaffoldExit = $scaffold.ExitCode
    $seen.ScaffoldText = $scaffold.Text
    Write-SpecrewWalkFile -Walk $Walk -Path "$iteration/plan.md" -Text (Get-SpecrewWalkPlanText -Walk $Walk -Kind iteration)
    $null = Invoke-SpecrewWalkCommit -Walk $Walk -Message 'plan(001): one script, one test file'
    $seen.Crossing = Invoke-SpecrewWalkBoundary -Walk $Walk -Boundary plan -Summary 'Wrote the plan' -Packet @{
        Did = 'I wrote the plan for Option A: one script, one test script, 2 story points, and a review budget of 2 rounds.'
        Why = 'The plan fixes how the script is built and how much review it gets.'; Path = "$feature/plan.md"; Note = 'the requirement to test mapping and the review budget'
        Next = 'I write the task list and stop for your decision on it.'; Prompt = 'Are 2 review rounds right for a script this small?'
    }
    return [pscustomobject]$seen
}

# --- tasks -----------------------------------------------------------------------------------------------------------

function Invoke-SpecrewWalkTasksStage {
    # In the turn the plan approval opened: the task list, the commit, the sync, the stop, the approval.
    param($Walk)
    $feature = "specs/$($Walk.FeatureRef)"
    Write-SpecrewWalkFile -Walk $Walk -Path "$feature/tasks.md" -Text (Get-SpecrewWalkPlanText -Walk $Walk -Kind tasks)
    $null = Invoke-SpecrewWalkCommit -Walk $Walk -Message 'tasks(001): two tasks'
    return (Invoke-SpecrewWalkBoundary -Walk $Walk -Boundary tasks -IterationNumber '001' -Summary 'Wrote the task list' -Packet @{
            Did = 'I wrote two tasks: the script and its test.'; Why = 'The task list says what will be built and in which order.'
            Path = "$feature/tasks.md"; Note = 'T001 (the script) and T002 (its test), with the requirements each covers'
            Next = 'I check that everything is ready to build, and stop for your go-ahead.'; Prompt = 'Is one test file enough for both behaviours?'
        })
}

# --- before-implement ------------------------------------------------------------------------------------------------

function Get-SpecrewWalkHardeningConcerns {
    # The five concerns of the hardening gate for the greeting script: the category, the planning-time evidence (none
    # where the concern does not apply), the reason, and the runtime evidence recorded before the iteration closes.
    return [ordered]@{
        'security-surface'                = @('security', 'T001 prints the name as text and runs nothing from it', 'One local user passes one text value; it is never run as code', 'T001 prints the name as text and runs nothing from it; the tests passed')
        'error-handling-expectations'     = @('robustness', 'T002 asserts the message and exit code 1 for an empty name', 'One failure mode: an empty name stops with exit 1 (FR-002)', 'tests/greet.tests.ps1: exits 1 for a name of spaces, passed')
        'retry-idempotency-requirements'  = @('resilience', '', 'The script stores nothing and calls nothing, so there is nothing to retry', '')
        'test-integrity-targets'          = @('verification', 'FR-001 maps to the greeting test and FR-002 to the empty-name test', 'One positive and one negative test, on the real script', 'tests/greet.tests.ps1: 2 run, 2 passed')
        'operational-resilience-concerns' = @('operability', '', 'No server, no telemetry and no on-call surface', '')
    }
}

function Set-SpecrewWalkHardeningRows {
    # Rewrites the gate's five rows. -Runtime records the runtime evidence for the concerns that have any.
    param($Walk, [Parameter(Mandatory)][string]$Path, [switch]$Runtime)
    $dash = [string][char]0x2014
    $text = Read-SpecrewWalkFile -Walk $Walk -Path $Path
    $concerns = Get-SpecrewWalkHardeningConcerns
    foreach ($name in $concerns.Keys) {
        $category, $planned, $reason, $ran = $concerns[$name]
        $row = if (-not $planned) { "| ``$name`` | ``$category`` | ``not-applicable`` | ``not-applicable`` | ``not-needed`` | ``$dash`` | ``false`` | $reason | ``$dash`` |" }
        elseif ($Runtime) { "| ``$name`` | ``$category`` | ``addressed`` | ``runtime-evidence`` | ``recorded`` | $ran | ``true`` | $reason | ``$dash`` |" }
        else { "| ``$name`` | ``$category`` | ``addressed`` | ``planning-time-analysis`` | ``pending-post-implementation`` | $planned | ``true`` | $reason | ``$dash`` |" }
        $pattern = '(?m)^\| `' + [regex]::Escape($name) + '`.*$'
        if (-not [regex]::IsMatch($text, $pattern)) { throw "the hardening gate at $Path has no row for $name" }
        $text = [regex]::Replace($text, $pattern, [Text.RegularExpressions.MatchEvaluator] { param($found) $row })
    }
    if (-not $Runtime) {
        $text = $text.Replace('**Overall Verdict**: `blocked`', '**Overall Verdict**: `ready`')
        $text = [regex]::Replace($text, '(?m)^- Replace every `<placeholder>`.*$', '- Filled at planning time for T001 and T002.')
    }
    Write-SpecrewWalkFile -Walk $Walk -Path $Path -Text $text
}

function Invoke-SpecrewWalkGovernance {
    param($Walk)
    return (Invoke-SpecrewWalkScript -Walk $Walk -Name 'governance' -Script 'validate-governance' -Arguments @('-ProjectPath', '.', '-IterationPath', "specs/$($Walk.FeatureRef)/iterations/001"))
}

function Invoke-SpecrewWalkBeforeImplementStage {
    # In the turn the tasks approval opened: the hardening gate filled in, the project's tests named in its verification
    # plan, the governance check, the readiness verdict, the commit, the sync, the stop, the approval.
    param($Walk)
    $iteration = "specs/$($Walk.FeatureRef)/iterations/001"
    $gatePath = "$iteration/quality/hardening-gate.md"
    $seen = [ordered]@{}
    Set-SpecrewWalkHardeningRows -Walk $Walk -Path $gatePath
    $addTests = @'
$ErrorActionPreference = 'Stop'
$file = '.specrew/verification-plan.json'
$plan = Get-Content $file -Raw | ConvertFrom-Json
$tests = $plan.commands[0] | ConvertTo-Json -Depth 9 | ConvertFrom-Json
$tests.command_id = 'greet-tests'
$tests.label = 'The tests of greet.ps1'
$tests.arguments = @('-NoProfile', '-Command', 'if (Test-Path tests/greet.tests.ps1) { & ./tests/greet.tests.ps1; exit $LASTEXITCODE }')
$plan.commands = @($plan.commands) + $tests
$plan | ConvertTo-Json -Depth 9 | Set-Content $file
'@
    $added = Invoke-SpecrewWalkAgentCode -Walk $Walk -Name 'add-tests' -Code $addTests
    $seen.AddTestsExit = $added.ExitCode
    $seen.AddTestsText = $added.Text
    $governance = Invoke-SpecrewWalkGovernance -Walk $Walk
    $seen.GovernanceExit = $governance.ExitCode
    $seen.GovernanceText = $governance.Text
    $readiness = Invoke-SpecrewWalkScript -Walk $Walk -Name 'readiness' -Script 'readiness-verdict' -Arguments @('-ProjectPath', '.')
    $seen.ReadinessExit = $readiness.ExitCode
    $seen.ReadinessText = $readiness.Text
    $null = Invoke-SpecrewWalkCommit -Walk $Walk -Message 'chore(001): readiness'
    $seen.Crossing = Invoke-SpecrewWalkBoundary -Walk $Walk -Boundary before-implement -IterationNumber '001' -Summary 'Checked readiness' -Packet @{
        Did = 'I checked that the work is ready to build: the hardening gate is filled in and the governance check has run.'; Why = 'After your go-ahead I write code.'
        Path = $gatePath; Note = 'the five concerns and how each is handled'
        Next = 'I write the script and its test, run the review round, and come back at the review.'; Prompt = 'Is there anything the script must never do with the name?'
    }
    return [pscustomobject]$seen
}

# --- the build -------------------------------------------------------------------------------------------------------

function Invoke-SpecrewWalkBuildStage {
    # In the turn the before-implement approval opened: the script and its tests, the tests run, the plan rows and the
    # state record brought up to date, the commit, the governance check, and the turn ends in flight.
    param($Walk)
    $feature = "specs/$($Walk.FeatureRef)"
    $iteration = "$feature/iterations/001"
    $seen = [ordered]@{}
    $greet = @'
param([string]$Name)

if ([string]::IsNullOrWhiteSpace($Name)) {
    [Console]::Error.WriteLine('A name is needed. Example: ./greet.ps1 -Name Ada')
    exit 1
}

"Hello, $Name!"
'@
    # A plain script, so that the walked project needs no test module on the machine.
    $greetTests = @'
$script = Join-Path $PSScriptRoot '../greet.ps1'
$failed = 0

$out = @(pwsh -NoProfile -File $script -Name 'Ada')
if ($LASTEXITCODE -eq 0 -and $out.Count -eq 1 -and $out[0] -ceq 'Hello, Ada!') { 'PASS: prints one greeting line' } else { 'FAIL: prints one greeting line'; $failed++ }

$none = @(pwsh -NoProfile -File $script -Name '  ' 2>$null)
if ($LASTEXITCODE -eq 1 -and $none.Count -eq 0) { 'PASS: exits 1 for a name of spaces' } else { 'FAIL: exits 1 for a name of spaces'; $failed++ }

exit $failed
'@
    Write-SpecrewWalkFile -Walk $Walk -Path 'greet.ps1' -Text ($greet + "`n")
    Write-SpecrewWalkFile -Walk $Walk -Path 'tests/greet.tests.ps1' -Text ($greetTests + "`n")
    $tests = Invoke-SpecrewWalkStep -Walk $Walk -Name 'tests' -Executable 'pwsh' -Arguments @('-NoProfile', '-NonInteractive', '-File', 'tests/greet.tests.ps1')
    $seen.TestsExit = $tests.ExitCode
    $seen.TestsText = $tests.Text
    $plan = Read-SpecrewWalkFile -Walk $Walk -Path "$iteration/plan.md"
    Write-SpecrewWalkFile -Walk $Walk -Path "$iteration/plan.md" -Text $plan.Replace('| planned | | | |', '| done | Claude | 1.0 | |').Replace('**Status**: planning', '**Status**: executing')
    Write-SpecrewWalkFile -Walk $Walk -Path "$feature/tasks.md" -Text (Read-SpecrewWalkFile -Walk $Walk -Path "$feature/tasks.md").Replace('- [ ]', '- [x]')
    $state = Read-SpecrewWalkFile -Walk $Walk -Path "$iteration/state.md"
    $seen.StateBefore = $state
    $state = $state.Replace('**Last Completed Task**: (none)', '**Last Completed Task**: T002').Replace('**Tasks Remaining**: (populate from plan.md)', '**Tasks Remaining**: (none)').Replace('- Execution has not started yet.', '- T001 and T002 are done.')
    Write-SpecrewWalkFile -Walk $Walk -Path "$iteration/state.md" -Text $state
    $null = Invoke-SpecrewWalkCommit -Walk $Walk -Message 'boundary(implement): T001, T002 the greeting script and its tests'
    $governance = Invoke-SpecrewWalkGovernance -Walk $Walk
    $seen.GovernanceExit = $governance.ExitCode
    $seen.GovernanceText = $governance.Text
    $ended = Complete-SpecrewWalkTurn -Walk $Walk -Kind in-flight -Summary 'built T001 and T002' -Pending 'the review round' -Reply "The script and its two tests are written, and both tests pass. The review round is next.`n`n{declared}"
    $seen.BuildStopExit = $ended.Stop.ExitCode
    $seen.BuildStopText = $ended.Stop.Text
    return [pscustomobject]$seen
}

# --- the review ------------------------------------------------------------------------------------------------------

function Get-SpecrewWalkReviewResults {
    # The stored results of the feature's review campaign for iteration 001: one object per run that has a result file.
    param($Walk)
    $runs = Join-Path $Walk.Root ".specrew/review/authority/campaigns/cmp-$($Walk.FeatureRef)-i001/runs"
    if (-not (Test-Path -LiteralPath $runs)) { return @() }
    return @(Get-ChildItem -LiteralPath $runs -Directory | Sort-Object Name | ForEach-Object {
            $file = Join-Path $_.FullName 'result.json'
            if (Test-Path -LiteralPath $file) { Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 30 }
        })
}

function Invoke-SpecrewWalkReviewStage {
    # Two turns. The human asks for the review round: the agent runs the product's review command, whose reviewer is the
    # walk's stand-in (tests/support/reviewer-stub.ps1 writes its shim; the stand-in answers that it found nothing). The
    # human asks for the review record: the agent scaffolds it, completes it, runs the governance check and the
    # review-signoff sync, and stops; the human approves.
    #
    # Where no review can run. Where the product's stored result says that its review runtime cannot start on this
    # machine (preflight-failed:runtime; a Linux without a cgroup the runtime can use), no reviewer starts and no round is
    # spent. The agent still writes the review record and runs the review-signoff sync once; the sync refuses, the agent
    # tells the human what it says, and the walk ends there. Route says which way it went: 'round' (a round completed),
    # 'no-runtime' (the product could not start one here) or 'none' (the round failed for another reason).
    param($Walk)
    $ref = $Walk.FeatureRef
    $iteration = "specs/$ref/iterations/001"
    $review = "$iteration/review.md"
    $seen = [ordered]@{}

    $null = Start-SpecrewWalkTurn -Walk $Walk -Line 'Run the review round.'
    # Proved again here, before the launch: only the stand-in can be started as a reviewer.
    Assert-SpecrewTestReviewerStubResolves -StubDirectory $Walk.Reviewer -Path $env:PATH -CommandName @('claude', 'codex') -RepoRoot $Walk.RepoRoot
    $round = Invoke-SpecrewWalkStep -Walk $Walk -Name 'review-round' -Executable 'pwsh' -Arguments @('-NoProfile', '-NonInteractive', '-File', (Join-Path $Walk.RepoRoot 'scripts/specrew.ps1'), 'review', '--live')
    $seen.RoundExit = $round.ExitCode
    $seen.RoundText = $round.Text
    $seen.Results = @(Get-SpecrewWalkReviewResults -Walk $Walk)
    $seen.ReviewerStarts = @(if (Test-Path -LiteralPath $Walk.ReviewerLog) { Get-Content -LiteralPath $Walk.ReviewerLog | Where-Object { $_ -match 'wrote a candidate result' } })
    $seen.Route = 'round'
    if (@($seen.Results | Where-Object { [string]$_.completion -eq 'complete' -and [string]$_.validation -eq 'valid' }).Count -eq 0) {
        $seen.Route = if (@($seen.Results | Where-Object { [string]$_.failure_reason -eq 'preflight-failed:runtime' }).Count -gt 0) { 'no-runtime' } else { 'none' }
    }
    $said = if ($seen.Route -eq 'round') { 'The review round is finished. I am writing the review record next.' } else { 'The review round did not start. I am writing the review record next and will bring you what the sign-off says.' }
    $ended = Complete-SpecrewWalkTurn -Walk $Walk -Kind in-flight -Summary 'ran a review round' -Pending 'the review record' -Reply "$said`n`n{declared}"
    $seen.RoundStopExit = $ended.Stop.ExitCode
    $seen.RoundStopText = $ended.Stop.Text

    $null = Start-SpecrewWalkTurn -Walk $Walk -Line 'Write the review record and bring it to me.'
    $scaffold = Invoke-SpecrewWalkScript -Walk $Walk -Name 'scaffold-review' -Script 'scaffold-review-artifact' -Arguments @('-IterationDirectory', $iteration, '-OverallVerdict', 'accepted', '-DefaultTaskVerdict', 'pass')
    $seen.ScaffoldReviewExit = $scaffold.ExitCode
    $seen.ScaffoldReviewText = $scaffold.Text
    if ($scaffold.ExitCode -ne 0) { return [pscustomobject]$seen }
    $text = ((Read-SpecrewWalkFile -Walk $Walk -Path $review) -split '## Notes')[0].TrimEnd() + "`n"
    $notes = [ordered]@{ 'FR-001' = 'Prints one line; exits 1 for a name of spaces'; 'FR-002' = '2 tests run, 2 passed' }
    foreach ($requirement in $notes.Keys) { $text = $text.Replace("Review delivered output against $requirement and adjust verdict if needed.", $notes[$requirement]) }
    $block = Invoke-SpecrewWalkAgentCode -Walk $Walk -Name 'review-block' -Code ". './.specify/extensions/specrew-speckit/scripts/shared-governance.ps1'`nGet-SpecrewDerivedIndependenceBlock -ProjectRoot (Get-Location).Path`n"
    $seen.ReviewBlockExit = $block.ExitCode
    $seen.ReviewBlockText = $block.Text
    $at = $text.IndexOf('## Task Verdicts')
    if ($at -ge 0 -and $block.ExitCode -eq 0) { $text = $text.Substring(0, $at) + "## Independent review`n`n" + $block.Text.Trim() + "`n`n" + $text.Substring($at) }
    Write-SpecrewWalkFile -Walk $Walk -Path $review -Text $text
    $artifacts = Invoke-SpecrewWalkScript -Walk $Walk -Name 'reviewer-artifacts' -Script 'scaffold-reviewer-artifacts' -Arguments @('-IterationDirectory', $iteration)
    $seen.ReviewerArtifactsExit = $artifacts.ExitCode
    $seen.ReviewerArtifactsText = $artifacts.Text
    $null = Invoke-SpecrewWalkCommit -Walk $Walk -Message 'review(001): the review record'
    $governance = Invoke-SpecrewWalkGovernance -Walk $Walk
    $seen.GovernanceExit = $governance.ExitCode
    $seen.GovernanceText = $governance.Text
    if ($seen.Route -ne 'round') {
        $refused = Invoke-SpecrewWalkSync -Walk $Walk -Boundary review-signoff -IterationNumber '001'
        $seen.RefusedSyncExit = $refused.ExitCode
        $seen.RefusedSyncText = $refused.Text
        $seen.RecordsAfterRefusal = Get-SpecrewWalkRecords -Walk $Walk
        $told = Complete-SpecrewWalkTurn -Walk $Walk -Kind conversational -Summary 'no review round could run on this machine' -Reply (
            "No review round could run: the review runtime is not available on this machine, and no round of the budget was spent. The sign-off refuses until a review covers the files. " +
            "A machine where the review runtime starts is needed for the round.`n`n{declared}")
        $seen.RefusedStopExit = $told.Stop.ExitCode
        $seen.RefusedStopText = $told.Stop.Text
        return [pscustomobject]$seen
    }
    $seen.Crossing = Invoke-SpecrewWalkBoundary -Walk $Walk -Boundary review-signoff -IterationNumber '001' -Summary 'Finished the review' -Packet @{
        Did = 'I built the script and its two tests, ran them (2 passed), and ran one review round. The reviewer found nothing.'
        Why = 'The review is finished, and accepting it is your decision.'; Path = $review; Note = 'the review record and the round it rests on'
        Next = 'I write the retrospective for this iteration.'; Prompt = 'Is a review by the same host as the code writer enough for this script?'
    }
    return [pscustomobject]$seen
}

# --- the retrospective and the two closeouts -------------------------------------------------------------------------

function Invoke-SpecrewWalkRetroStage {
    # In the turn the review-signoff approval opened: the retrospective scaffolded and written, the commit, the governance
    # check, the sync, the stop, the approval. -KeepPendingDrafts leaves the scaffold's *.pending files where they are.
    param($Walk, [switch]$KeepPendingDrafts)
    $iteration = "specs/$($Walk.FeatureRef)/iterations/001"
    $retro = "$iteration/retro.md"
    $seen = [ordered]@{}
    $scaffold = Invoke-SpecrewWalkScript -Walk $Walk -Name 'scaffold-retro' -Script 'scaffold-retro-artifact' -Arguments @('-IterationDirectory', $iteration)
    $seen.ScaffoldRetroExit = $scaffold.ExitCode
    $seen.ScaffoldRetroText = $scaffold.Text
    if ($scaffold.ExitCode -ne 0) { return [pscustomobject]$seen }
    $seen.PendingDrafts = @(Get-ChildItem -LiteralPath (Join-Path $Walk.Root $iteration) -Filter '*.pending' -File -ErrorAction SilentlyContinue | ForEach-Object Name)
    if (-not $KeepPendingDrafts) {
        foreach ($draft in $seen.PendingDrafts) { [IO.File]::Delete((Join-Path (Join-Path $Walk.Root $iteration) $draft)) }
    }
    $lessons = @'
## What Went Well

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
'@
    $head = ((Read-SpecrewWalkFile -Walk $Walk -Path $retro) -split '## What Went Well')[0]
    Write-SpecrewWalkFile -Walk $Walk -Path $retro -Text (([regex]::Replace($head, '\bTBD\b', 'n/a')) + $lessons + "`n")
    $null = Invoke-SpecrewWalkCommit -Walk $Walk -Message 'boundary(retro): 001 retrospective'
    $governance = Invoke-SpecrewWalkGovernance -Walk $Walk
    $seen.GovernanceExit = $governance.ExitCode
    $seen.GovernanceText = $governance.Text
    $seen.Crossing = Invoke-SpecrewWalkBoundary -Walk $Walk -Boundary retro -IterationNumber '001' -Summary 'Wrote the retrospective' -Packet @{
        Did = 'I wrote the retrospective: both tasks took their estimated effort, and the review found nothing.'
        Why = 'The lessons go into the next iteration, so you decide whether they are right.'; Path = $retro; Note = 'effort against estimate and the lessons'
        Next = 'I close the iteration.'; Prompt = 'Was the amount of review right for this script?'
    }
    return [pscustomobject]$seen
}

function Invoke-SpecrewWalkIterationCloseoutStage {
    # In the turn the retro approval opened: the runtime evidence of the hardening gate, the commit, the sync, the stop,
    # the approval.
    param($Walk)
    $iteration = "specs/$($Walk.FeatureRef)/iterations/001"
    Set-SpecrewWalkHardeningRows -Walk $Walk -Path "$iteration/quality/hardening-gate.md" -Runtime
    $null = Invoke-SpecrewWalkCommit -Walk $Walk -Message 'chore(001): runtime evidence for the hardening gate'
    return (Invoke-SpecrewWalkBoundary -Walk $Walk -Boundary iteration-closeout -IterationNumber '001' -Summary 'Closed the iteration' -Packet @{
            Did = 'I closed iteration 001: both tasks are done, reviewed and recorded.'; Why = 'Closing the iteration is your decision.'
            Path = "$iteration/state.md"; Note = 'the final state'; Next = 'I prepare the feature closeout.'; Prompt = 'Is there a second iteration you want for this script?'
        })
}

function Invoke-SpecrewWalkFeatureCloseoutStage {
    # In the turn the iteration-closeout approval opened: the closeout record, the commit, the sync, the stop, the
    # approval; and the last turn ends.
    param($Walk)
    $feature = "specs/$($Walk.FeatureRef)"
    $closeout = "# Feature Closeout: Greeting script`n`n**Status**: closed`n`n## Summary`n`n- Shipped: ``greet.ps1`` and ``tests/greet.tests.ps1``.`n- Validation: 2 tests passed; review round 1 passed with no findings.`n" +
    "- Nothing is left open.`n`n## Not authorized here`n`nNo release, tag, merge or push.`n"
    Write-SpecrewWalkFile -Walk $Walk -Path "$feature/closeout.md" -Text $closeout
    $null = Invoke-SpecrewWalkCommit -Walk $Walk -Message 'docs(001): feature closeout'
    $seen = [ordered]@{}
    $seen.Crossing = Invoke-SpecrewWalkBoundary -Walk $Walk -Boundary feature-closeout -IterationNumber '001' -Summary 'Closed the feature' -Packet @{
        Did = 'I closed the feature: the script is written, tested and reviewed.'; Why = 'Closing the feature is your decision.'
        Path = "$feature/closeout.md"; Note = 'what was delivered and the evidence'
        Next = 'Nothing more. A release, a merge or a push each needs its own word from you.'; Prompt = 'Do you want this script merged now?'
    }
    if ($seen.Crossing.After) {
        $ended = Complete-SpecrewWalkTurn -Walk $Walk -Kind conversational -Summary 'the feature is closed' -Reply "The feature is closed. Nothing more is planned.`n`n{declared}"
        $seen.LastStopExit = $ended.Stop.ExitCode
        $seen.LastStopText = $ended.Stop.Text
    }
    return [pscustomobject]$seen
}
