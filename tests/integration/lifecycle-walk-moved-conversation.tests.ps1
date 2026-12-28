#requires -Version 7.0
# Feature 207 iteration 002 T026 (FR-076): the walk when the conversation file is gone in the middle of an iteration.
#
# A second feature is walked on the stored older project (tests/fixtures/beta44, as
# tests/integration/lifecycle-walk-older-beta.tests.ps1 walks it) to the end of its build. Then the conversation file
# is moved away and a new conversation starts, as when a conversation is cleaned away or the project is opened where
# the file is not. Everything after that is done in the new conversation: the review round, the review record, and the
# four crossings to the feature closeout, each approval typed as the stop offers it.
#
# Before FR-076 the review round did not start: the launch could not confirm who typed the before-implement approval its
# budget comes from, and typing that approval again recorded nothing, because the boundary was already crossed. No
# review meant no sign-off and no closeout (iteration 002's drift log, DRIFT-036 and DRIFT-043).
#
# What is asserted:
#   - before the move, the approval is one the full check accepts: captured from a typed turn, with its row in the
#     ledger of typed turns, and the conversation file that row names at its path;
#   - after the move, the full check (the one the boundary matcher and the stop lines call) refuses that approval;
#   - the review round starts all the same, and the approval is journaled as unverified with the reason
#     conversation-file-absent;
#   - on Windows: the round completes, and review-signoff, retro, iteration-closeout and feature-closeout are each
#     approved by a line typed in the new conversation.
#
# Where no review can run (a Linux with no cgroup the review runtime may use: an ordinary CI runner, WSL), the product
# refuses the round for its runtime, after the approval was accepted. The walk asserts that this, and not the approval,
# is what stopped the round, and ends there; it prints what it did not reach.
#
# Not asserted, and printed when seen: in a project whose conversation file is gone, a turn end that is not a boundary
# stop can carry the workshop's block about product answers with no typed reply behind them. FR-076 does not change
# that.
#
# The home: the walk's driver gives this process a private home (tests/support/lifecycle-walk.ps1,
# New-SpecrewWalk) before any program of the product runs, and puts the environment back when the walk is closed.
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:AssertionCount = 0
$script:Failures = [Collections.Generic.List[string]]::new()
function Assert-True {
    param([bool] $Condition, [string] $Message)
    $script:AssertionCount++
    if (-not $Condition) { $script:Failures.Add($Message); Write-Host "FAIL: $Message" -ForegroundColor Red; return }
    Write-Host "PASS: $Message" -ForegroundColor Green
}
function Get-Shortened { param([AllowNull()][string]$Text, [int]$Length = 400) $flat = (([string]$Text) -replace '\s+', ' ').Trim(); return $flat.Substring(0, [Math]::Min($Length, $flat.Length)) }

$repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
$stored = Join-Path $repoRoot 'tests/fixtures/beta44'
. (Join-Path $repoRoot 'tests/support/lifecycle-walk.ps1')
. (Join-Path $repoRoot 'tests/support/lifecycle-walk-stages.ps1')

function Get-ApprovalCheck {
    # The product's own read-only form of the full sender check, run in the project as an agent's shell would run it, on
    # the newest before-implement approval. Prints one line: True or False.
    param($Walk, [Parameter(Mandatory)][string]$Name)
    $bootstrap = (Join-Path $Walk.RepoRoot 'scripts/internal/bootstrap').Replace("'", "''")
    $code = @"
`$ErrorActionPreference = 'Stop'
. '$bootstrap/ConversationCaptureAccessor.ps1'
. '$bootstrap/HumanAuthorityStore.ps1'
`$context = Get-Content -LiteralPath '.specrew/start-context.json' -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 32
`$entry = @(`$context['boundary_enforcement']['verdict_history'] | Where-Object { [string]`$_['to_boundary'] -eq 'before-implement' })[-1]
[string][bool](Test-SpecrewAuthorizationRecordSender -ProjectRoot (Get-Location).Path -Record `$entry -Purpose 'approval' -ReadOnly)
"@
    $step = Invoke-SpecrewWalkAgentCode -Walk $Walk -Name $Name -Code $code
    return [pscustomobject]@{ ExitCode = $step.ExitCode; Answer = [string](@($step.Lines | Where-Object { $_ -match '^(True|False)$' }) | Select-Object -Last 1); Text = $step.Text }
}
function Get-AbsentRows {
    param($Walk)
    $path = Join-Path $Walk.Root '.specrew/runtime/authorization-sender-unverified.jsonl'
    if (-not (Test-Path -LiteralPath $path)) { return @() }
    return @(Get-Content -LiteralPath $path | Where-Object { $_.Trim() } | ForEach-Object { $_ | ConvertFrom-Json } | Where-Object { [string]$_.reason -ceq 'conversation-file-absent' })
}
function Assert-Crossing {
    # A crossing after the move: the sync opens the approval, the stop offers the line, and the line typed in the new
    # conversation is recorded. Returns whether the boundary is approved.
    param($Crossing, [Parameter(Mandatory)][string]$Boundary, [Parameter(Mandatory)][string[]]$Expected)
    $open = $Crossing.Open
    Assert-True ($Crossing.SyncExit -eq 0 -and $open.StopArtifact -and $open.PendingTo -eq $Boundary) (
        "[$Boundary] with the conversation file gone, the sync opens the approval (sync exit $($Crossing.SyncExit); waiting crossing: '$($open.PendingTo)'$(if ($Crossing.SyncExit -ne 0) { '; ' + (Get-Shortened $Crossing.SyncText 700) }))")
    Assert-True ($Crossing.StopExit -eq 0 -and $Crossing.OfferedApproval -match ([regex]::Escape($Boundary) + '$')) (
        "[$Boundary] the boundary stop ends and offers the approval line (exit $($Crossing.StopExit); offered: '$($Crossing.OfferedApproval)'; $(Get-Shortened (@($Crossing.StopBlocks) -join ' | ') 300))")
    if ($null -eq $Crossing.After) { Assert-True $false "[$Boundary] the approval line was typed"; return $false }
    $after = $Crossing.After
    Assert-True ($Crossing.ApprovalPromptExit -eq 0 -and $after.LastAuthorized -eq $Boundary -and ($after.History -join ',') -eq ($Expected -join ',') -and
        $null -ne $after.Newest -and [string]$after.Newest.evidence_source -match '^hook-captured' -and -not [string]::IsNullOrWhiteSpace([string]$after.Newest.turn_identity) -and -not $after.PendingTo) (
        "[$Boundary] the line typed in the new conversation is recorded as the approval, and nothing waits after it (last approved: '$($after.LastAuthorized)'; approved: $($after.History -join ', '))")
    return ($after.LastAuthorized -eq $Boundary)
}

$walk = $null
$reach = 'nothing'
try {
    Write-Host '--- the stored older project, and a second feature walked to the end of its build'
    $walk = New-SpecrewWalk -RepoRoot $repoRoot -HostKind claude -Label 'moved' -StoredProject $stored
    $baseline = @((Get-SpecrewWalkRecords -Walk $walk).History)
    $null = Invoke-SpecrewWalkSpecifyStage -Walk $walk
    $null = Invoke-SpecrewWalkClarifyStage -Walk $walk
    $null = Invoke-SpecrewWalkPlanStage -Walk $walk
    $null = Invoke-SpecrewWalkTasksStage -Walk $walk
    $null = Invoke-SpecrewWalkBeforeImplementStage -Walk $walk
    $build = Invoke-SpecrewWalkBuildStage -Walk $walk
    $built = Get-SpecrewWalkRecords -Walk $walk
    $walked = [Collections.Generic.List[string]]::new()
    $walked.AddRange([string[]]@('specify', 'clarify', 'plan', 'tasks', 'before-implement'))
    Assert-True ($built.LastAuthorized -eq 'before-implement' -and ($built.History -join ',') -eq ((@($baseline) + @($walked)) -join ',') -and $build.TestsExit -eq 0 -and $build.GovernanceExit -eq 0) (
        "the second feature is built: five boundaries approved, the last one before-implement, its tests and the governance check pass (last approved: '$($built.LastAuthorized)'; approved: $($built.History -join ', '); " +
        "tests exit $($build.TestsExit); governance exit $($build.GovernanceExit))")
    $go = ($built.LastAuthorized -eq 'before-implement')

    if ($go) {
        Write-Host '--- the before-implement approval, with the conversation file in place'
        $approval = $built.Newest
        $turn = [string]$approval.turn_identity
        $ledger = Join-Path $walk.Root '.specrew/authority/exhausted-turns.jsonl'
        $ledgerRows = @(if (Test-Path -LiteralPath $ledger) { Get-Content -LiteralPath $ledger | Where-Object { $_.Trim() } | ForEach-Object { $_ | ConvertFrom-Json } })
        $row = @($ledgerRows | Where-Object { [string]$_.turn_id -ceq $turn -and $_.PSObject.Properties['transcript_path'] }) | Select-Object -Last 1
        $named = if ($null -ne $row) { [string]$row.transcript_path } else { '' }
        Assert-True ([string]$approval.to_boundary -eq 'before-implement' -and [string]$approval.evidence_source -match '^hook-captured' -and $turn -and $named -and
            [IO.Path]::GetFullPath($named) -eq [IO.Path]::GetFullPath($walk.Transcript) -and [IO.File]::Exists($named)) (
            "the approval was captured from a typed turn, the turn has its row in the ledger of typed turns, and the conversation file the row names is at its path (source: $($approval.evidence_source); row found: $($null -ne $row))")
        $inPlace = Get-ApprovalCheck -Walk $walk -Name 'approval-check-in-place'
        Assert-True ($inPlace.ExitCode -eq 0 -and $inPlace.Answer -eq 'True') "the full check accepts the approval while the file is in place (exit $($inPlace.ExitCode); answer: '$($inPlace.Answer)'; $(if ($inPlace.Answer -ne 'True') { Get-Shortened $inPlace.Text 400 }))"

        Write-Host '--- the conversation file is moved away, and a new conversation starts'
        $away = Join-Path $walk.Work 'moved-away'
        [IO.Directory]::CreateDirectory($away) | Out-Null
        $first = $walk.Transcript
        [IO.File]::Move($first, (Join-Path $away (Split-Path -Leaf $first)))
        $walk.Transcript = Join-Path $walk.Work 'conversation-claude-second.jsonl'
        [IO.File]::WriteAllText($walk.Transcript, '', (Get-SpecrewWalkEncoding))
        $walk.Session = [guid]::NewGuid().ToString()
        $started = Invoke-SpecrewWalkHook -Walk $walk -HookEvent SessionStart
        Assert-True (-not [IO.File]::Exists($first) -and $started.ExitCode -eq 0) "the first conversation's file is not at its path any more, and the session-start hook of the new conversation exits 0 (exit $($started.ExitCode))"
        $gone = Get-ApprovalCheck -Walk $walk -Name 'approval-check-file-gone'
        Assert-True ($gone.ExitCode -eq 0 -and $gone.Answer -eq 'False') "the full check, which the boundary matcher and the stop lines call, refuses the approval now (exit $($gone.ExitCode); answer: '$($gone.Answer)')"

        Write-Host '--- the review round and the review record, in the new conversation'
        $review = Invoke-SpecrewWalkReviewStage -Walk $walk
        $results = @($review.Results)
        $good = @($results | Where-Object { [string]$_.completion -eq 'complete' -and [string]$_.validation -eq 'valid' })
        $noRuntime = ((-not $IsWindows) -and $review.Route -eq 'no-runtime')
        Assert-True ($review.RoundText -notmatch 'review-budget-verdict-not-confirmed' -and $review.RoundText -notmatch 'could not confirm that you typed') (
            "the review launch does not refuse for the approval it cannot check ($(Get-Shortened $review.RoundText 500))")
        $absent = @(Get-AbsentRows -Walk $walk)
        Assert-True ($absent.Count -ge 1 -and @($absent | Where-Object { [string]$_.turn_identity -cne $turn -or [string]$_.sender -cne 'unverified' -or -not [bool]$_.accepted }).Count -eq 0) (
            "the approval is journaled as unverified, reason conversation-file-absent, under its own turn (rows: $($absent.Count))")
        if ($noRuntime) {
            Assert-True ($review.RoundExit -ne 0 -and $results.Count -eq 1 -and $review.ReviewerStarts.Count -eq 0 -and $review.RoundText -match 'no round of the review budget was used') (
                "no review can run on this machine: the product stores one result that says its runtime cannot start, after the approval was accepted (exit $($review.RoundExit); results: $($results.Count); " +
                "$(($results | ForEach-Object { [string]$_.failure_reason }) -join '; '))")
            $reach = 'the review launch past its approval check; NOT REACHED on this machine: the round, review-signoff, retro, iteration-closeout, feature-closeout'
            Write-Host "NOT REACHED on this machine: the round, review-signoff, retro, iteration-closeout, feature-closeout - the product's review runtime cannot start here"
            $go = $false
        }
        else {
            Assert-True ($review.RoundExit -eq 0 -and $results.Count -eq 1 -and $good.Count -eq 1 -and $review.ReviewerStarts.Count -eq 1) (
                "the review round runs with the conversation file gone: one result, complete and valid, from the walk's stand-in reviewer (exit $($review.RoundExit); results: $($results.Count); " +
                "$(($results | ForEach-Object { 'completion=' + $_.completion + ' validation=' + $_.validation }) -join '; ') $(if ($good.Count -ne 1) { Get-Shortened $review.RoundText 700 }))")
            $roundBlock = Get-SpecrewWalkBlockReason -Text ([string]$review.RoundStopText)
            if ($roundBlock) { Write-Host ("seen, not asserted: the turn of the round ended with a block: {0}" -f (Get-Shortened $roundBlock 240)) }
            $go = ($good.Count -eq 1 -and $review.ScaffoldReviewExit -eq 0 -and $null -ne $review.PSObject.Properties['Crossing'])
            Assert-True ($review.ScaffoldReviewExit -eq 0 -and $review.GovernanceExit -eq 0) "the review record is written and the governance check passes (exits $($review.ScaffoldReviewExit), $($review.GovernanceExit))"
            if ($go) {
                $go = Assert-Crossing -Crossing $review.Crossing -Boundary review-signoff -Expected (@($baseline) + @($walked) + 'review-signoff')
                if ($go) { $walked.Add('review-signoff') }
            }
        }
    }
    if ($go) {
        Write-Host '--- retro, iteration-closeout and feature-closeout, in the new conversation'
        $retro = Invoke-SpecrewWalkRetroStage -Walk $walk -KeepPendingDrafts
        Assert-True ($retro.ScaffoldRetroExit -eq 0 -and $retro.GovernanceExit -eq 0) "the retrospective is written and the governance check passes (exits $($retro.ScaffoldRetroExit), $($retro.GovernanceExit))"
        $go = ($retro.ScaffoldRetroExit -eq 0 -and $null -ne $retro.PSObject.Properties['Crossing'])
        if ($go) { $go = Assert-Crossing -Crossing $retro.Crossing -Boundary retro -Expected (@($baseline) + @($walked) + 'retro') }
        if ($go) { $walked.Add('retro') }
    }
    if ($go) {
        $go = Assert-Crossing -Crossing (Invoke-SpecrewWalkIterationCloseoutStage -Walk $walk) -Boundary iteration-closeout -Expected (@($baseline) + @($walked) + 'iteration-closeout')
        if ($go) { $walked.Add('iteration-closeout') }
    }
    if ($go) {
        $closed = Invoke-SpecrewWalkFeatureCloseoutStage -Walk $walk
        $go = Assert-Crossing -Crossing $closed.Crossing -Boundary feature-closeout -Expected (@($baseline) + @($walked) + 'feature-closeout')
        if ($go) { $walked.Add('feature-closeout') }
    }
    if ($null -ne $walk -and $reach -eq 'nothing') {
        $reach = if (($walked -join ',') -eq 'specify,clarify,plan,tasks,before-implement,review-signoff,retro,iteration-closeout,feature-closeout') { 'all nine boundaries, four of them after the move' } else { 'approved: ' + ($walked -join ', ') }
        $end = Get-SpecrewWalkRecords -Walk $walk
        Assert-True ($end.LastAuthorized -eq 'feature-closeout' -and -not $end.PendingTo -and $walked.Count -eq 9) (
            "the feature is closed with the conversation file gone since the build: nine boundaries approved, four of them in the new conversation (last approved: '$($end.LastAuthorized)'; walked: $($walked -join ', '))")
    }
    if ($null -ne $walk) {
        $failedHooks = @($walk.HookTimes | Where-Object { $_.ExitCode -ne 0 })
        Assert-True ($failedHooks.Count -eq 0) ("no hook of the walk exits with an error ({0} of {1} did)" -f $failedHooks.Count, $walk.HookTimes.Count)
    }
}
finally {
    Close-SpecrewWalk $walk
}

if ($script:Failures.Count -gt 0) {
    $script:Failures | Select-Object -First 8 | ForEach-Object { Write-Host ('FAIL: ' + $_.Substring(0, [Math]::Min(400, $_.Length))) -ForegroundColor Red }
    Write-Host ("lifecycle walk with the conversation file moved away: {0} of {1} assertions failed; reached: {2}" -f $script:Failures.Count, $script:AssertionCount, $reach) -ForegroundColor Red
    exit 1
}
Write-Host ("lifecycle walk with the conversation file moved away: all {0} assertions pass; reached: {1}" -f $script:AssertionCount, $reach) -ForegroundColor Green
exit 0
