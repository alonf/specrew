# Feature 207 iteration 002 T012 (FR-048): the stages of the walk's first layer, for the driver in lifecycle-walk.ps1.
#
# Each function plays the agent for one part of the lifecycle of a tiny feature (a greeting script), with the human's
# lines between, and returns what it observed for the suite to assert on. The agent's steps are the product's own
# commands, in the order the agent guidance gives. The human's approval line is never written here: it is read from the
# pending-verdict artifact, where the product offers it, and typed as offered.
Set-StrictMode -Version Latest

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
    return @'
# Feature Specification: Greeting script

**Feature Branch**: `001-greet`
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
'@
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
    param($Walk)
    $seen = [ordered]@{}

    $turn = Start-SpecrewWalkTurn -Walk $Walk -Line 'Build a tiny PowerShell script greet.ps1 that prints a greeting for a name I pass in.'
    $seen.FirstPromptExit = $turn.Prompt.ExitCode
    $seen.FirstToken = $Walk.Token
    $created = Invoke-SpecrewWalkScript -Walk $Walk -Name 'create-feature' -Script 'create-governed-feature' -Arguments @('-Json', '-ShortName', 'greet', 'A tiny greeting script')
    $seen.CreateExit = $created.ExitCode
    $features = @(Get-ChildItem -LiteralPath (Join-Path $Walk.Root 'specs') -Directory -ErrorAction SilentlyContinue)
    if ($features.Count -ne 1) { throw "create-governed-feature left $($features.Count) feature folders:`n$($created.Text)" }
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
    Write-SpecrewWalkFile -Walk $Walk -Path "$feature/spec.md" -Text ((Get-SpecrewWalkGreetingSpec) + "`n")
    $null = Invoke-SpecrewWalkCommit -Walk $Walk -Message 'spec(001): greeting script'
    $refused = Invoke-SpecrewWalkSync -Walk $Walk -Boundary specify
    $seen.RefusedSyncExit = $refused.ExitCode
    $seen.RefusedSyncText = $refused.Text
    $seen.RecordsAfterRefusal = Get-SpecrewWalkRecords -Walk $Walk
    $seen.OfferedSkipLine = Get-SpecrewWalkOfferedLine -Text $refused.Text -Pattern 'they type only this as their message:\s*([a-z][a-z ]+?)(?=\s+-\s|\s*$)'
    $null = Complete-SpecrewWalkTurn -Walk $Walk -Kind conversational -Summary 'asked about the workshop' -Reply (
        "Your product answers are recorded and the spec is written. Do you want to hold the design workshop for this feature?`n`n{declared}")
    if (-not $seen.OfferedSkipLine) { return [pscustomobject]$seen }

    $turn = Start-SpecrewWalkTurn -Walk $Walk -Line $seen.OfferedSkipLine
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
