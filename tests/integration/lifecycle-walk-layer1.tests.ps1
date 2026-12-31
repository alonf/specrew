#requires -Version 7.0
# Feature 207 iteration 002 T012 (FR-048, SC-003): the walk's first layer.
#
# One tiny feature is taken through the lifecycle in a temporary project with a private home, on Claude Code's and on
# Codex's record shapes. The driver (tests/support/lifecycle-walk.ps1) plays the host and the agent around the product's
# own programs: `specrew start` without a launch, the real hook deployer, the deployed hook commands with each host's
# recorded payload, in the hosts' real order (the prompt hook, then the host's record, then the agent's steps, then the
# turn end), and the project's deployed scripts. The human's approval line is typed as the product offers it.
#
# What is asserted is read from stored records only: the session record's approvals and waiting crossing, and the
# pending-verdict artifact. A sync's printed "success" is never the evidence that an approval was opened, and a
# preflight-only run is never the evidence that a sync passes.
#
# The stages: specify (the request, the product answers, the refused sync, the line the refusal offers), clarify, plan
# (two design options, the human's choice in the template's words, the design gate), tasks, before-implement (the
# hardening gate, the governance check, the readiness verdict), the build, review-signoff (a review round by the
# product's review command, whose reviewer is the walk's stand-in, and the review record), retro, iteration-closeout and
# feature-closeout. No real host or reviewer program can start: the driver proves it before anything runs.
#
# Where no review can run. The product's review runtime needs a cgroup it may use on Linux; an ordinary CI runner and
# WSL have none, and the product then refuses the round before a reviewer starts. Off Windows the walk takes that from
# the product's stored result, asserts the refusal of the sign-off (no approval opened, the review command named), and
# ends there: five boundaries, the build and the refusal. It prints what it did not reach, and the last line says it.
# On Windows the round is required.
#
# One process per host. The suite starts a child process for each host and the two walks run at the same time; each
# child builds its own project and its own private home, and changes only its own environment.
#
# The zone (002 T019, FR-070). On Linux and macOS the Codex walk's process is started with TZ=Etc/GMT-2 (UTC+2, no
# daylight saving) and the Claude Code walk's with TZ=Etc/GMT+5 (UTC-5), so the lifecycle is walked east and west of
# UTC on every push; each fails when it did not take the zone. On Windows the zone is the machine's (.NET on Windows
# takes none from the environment); each walk prints its offset.
[CmdletBinding()]
param(
    [ValidateSet('claude', 'codex')][string[]]$HostKind = @('claude', 'codex'),
    # Set by the suite on the processes it starts: run the walk of the one host named, in this process.
    [switch]$InProcess,
    # 002 T015: walk a stored project of an older release (tests/support/lifecycle-walk.ps1, Copy-SpecrewWalkStoredProject)
    # in place of a new one. The walked feature is then the project's second, and its approvals follow the older
    # feature's in the step record. The stages are the same, in the same order: the spec is written, the sync is
    # refused for the workshop, and the line the refusal offers is typed (002 T023, FR-074: that line must work on a
    # second feature too). Used by tests/integration/lifecycle-walk-older-beta.tests.ps1.
    [string]$StoredProject = '',
    [switch]$ExpectEastOfUtc,
    [switch]$ExpectWestOfUtc
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:AssertionCount = 0
$script:Failures = [Collections.Generic.List[string]]::new()
$script:Reach = 'nothing'
# The approvals the step record held before the walk's first boundary: none in a new project, the older feature's in a
# stored one. Every comparison of the approved boundaries is made after these.
$script:Baseline = @()
function Assert-True {
    param([bool] $Condition, [string] $Message)
    $script:AssertionCount++
    if (-not $Condition) { $script:Failures.Add($Message); Write-Host "FAIL: $Message" -ForegroundColor Red; return }
    Write-Host "PASS: $Message" -ForegroundColor Green
}
function Get-Shortened { param([string]$Text, [int]$Length = 400) $flat = ($Text -replace '\s+', ' ').Trim(); return $flat.Substring(0, [Math]::Min($Length, $flat.Length)) }

function Assert-WalkCrossing {
    # What every boundary must show in the stored records, from the sync to the approval. Returns whether the boundary is
    # approved, so that the walk goes on only from an approved boundary.
    param([string]$Label, $Crossing, [Parameter(Mandatory)][string]$Boundary, [string[]]$Earlier = @(), [string]$HostKind, [int]$ExpectedBlocks = 0)
    $name = "$Label [$Boundary]"
    $earlierText = (@($script:Baseline) + @($Earlier)) -join ','
    $open = $Crossing.Open
    Assert-True ($Crossing.SyncExit -eq 0 -and $open.StopArtifact -and $open.PendingTo -eq $Boundary -and $open.Marker -match (' -> ' + [regex]::Escape($Boundary) + ' @ crossing-[0-9a-f]{64}') -and ($open.History -join ',') -eq $earlierText) (
        "$name the sync opens the approval in the records and approves nothing: the pending-verdict artifact and the waiting crossing name the boundary (sync exit $($Crossing.SyncExit); artifact: $($open.StopArtifact); " +
        "crossing: '$($open.PendingTo)'; marker: '$($open.Marker)'; approved so far: $($open.History -join ', ')$(if ($Crossing.SyncExit -ne 0) { '; ' + (Get-Shortened $Crossing.SyncText 700) }))")
    $blocks = @($Crossing.StopBlocks)
    Assert-True ($Crossing.PacketHasMarker -and $Crossing.StopExit -eq 0 -and $Crossing.StopText -notmatch '"decision"\s*:\s*"block"' -and $blocks.Count -eq $ExpectedBlocks -and
        $Crossing.AfterStop.PendingTo -eq $Boundary -and ($Crossing.AfterStop.History -join ',') -eq $earlierText) (
        "$name the turn-end script returns the crossing's marker for the packet, the turn-end hook lets the stop end, and the turn end approves nothing (marker in the packet: $($Crossing.PacketHasMarker); " +
        "exit $($Crossing.StopExit); blocked $($blocks.Count) time(s), expected $ExpectedBlocks; $(Get-Shortened (($blocks + $Crossing.StopText) -join ' | ') 400))")
    Assert-True ($Crossing.OfferedApproval -match ([regex]::Escape($Boundary) + '$')) "$name the pending-verdict artifact offers the approval line ('$($Crossing.OfferedApproval)')"
    if ($null -eq $Crossing.After) { return $false }
    $after = $Crossing.After
    $newest = $after.Newest
    Assert-True ($Crossing.ApprovalPromptExit -eq 0 -and $after.LastAuthorized -eq $Boundary -and ($after.History -join ',') -eq ((@($script:Baseline) + @($Earlier) + $Boundary) -join ',')) (
        "$name the approval, typed as offered, is recorded at the prompt hook (exit $($Crossing.ApprovalPromptExit); last approved: '$($after.LastAuthorized)'; approved: $($after.History -join ', '); $(Get-Shortened $Crossing.ApprovalPromptText 300))")
    Assert-True ($null -ne $newest -and [string]$newest.to_boundary -eq $Boundary -and [string]$newest.evidence_source -match '^hook-captured' -and [string]$newest.host_kind -eq $HostKind -and
        -not [string]::IsNullOrWhiteSpace([string]$newest.turn_identity) -and [string]$newest.crossing_id -and $open.Marker.Contains([string]$newest.crossing_id) -and -not $after.StopArtifact -and -not $after.PendingTo) (
        "$name the approval record names the hook as its source, this host, the message's identity and the crossing the packet showed, and nothing waits after it ($($newest | ConvertTo-Json -Compress -Depth 4))")
    return ($after.LastAuthorized -eq $Boundary)
}

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..')).Path
foreach ($support in 'tests/support/lifecycle-walk.ps1', 'tests/support/lifecycle-walk-stages.ps1') {
    $supportPath = Join-Path $repoRoot $support
    if (-not (Test-Path -LiteralPath $supportPath)) {
        Assert-True $false "the walk's driver file exists: $support"
        continue
    }
    . $supportPath
}
if ($script:Failures.Count -gt 0) {
    Write-Host ("lifecycle walk, layer 1: {0} of {1} assertions failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
    exit 1
}

if (-not $InProcess) {
    # The parent: one child process per host, started together, each read to its end.
    $failedLines = [Collections.Generic.List[string]]::new()
    $reached = [Collections.Generic.List[string]]::new()
    $children = @(foreach ($kind in $HostKind) {
            $info = [Diagnostics.ProcessStartInfo]::new()
            $info.FileName = 'pwsh'
            foreach ($argument in @('-NoProfile', '-NonInteractive', '-File', $PSCommandPath, '-HostKind', $kind, '-InProcess')) { $info.ArgumentList.Add($argument) }
            if ($StoredProject) { $info.ArgumentList.Add('-StoredProject'); $info.ArgumentList.Add($StoredProject) }
            $zone = if ($IsWindows) { '' } elseif ($kind -eq 'codex') { 'Etc/GMT-2' } else { 'Etc/GMT+5' }
            if ($zone) { $info.ArgumentList.Add($(if ($kind -eq 'codex') { '-ExpectEastOfUtc' } else { '-ExpectWestOfUtc' })); $info.Environment['TZ'] = $zone }
            $info.WorkingDirectory = $repoRoot
            $info.UseShellExecute = $false; $info.CreateNoWindow = $true
            $info.RedirectStandardOutput = $true; $info.RedirectStandardError = $true
            $process = [Diagnostics.Process]::Start($info)
            [pscustomobject]@{ Kind = $kind; Zone = $zone; Process = $process; Out = $process.StandardOutput.ReadToEndAsync(); Err = $process.StandardError.ReadToEndAsync() }
        })
    foreach ($child in $children) {
        $child.Process.WaitForExit()
        $name = if ($child.Zone) { "[$($child.Kind), started with TZ=$($child.Zone)]" } else { "[$($child.Kind)]" }
        Write-Host "===== $name"
        foreach ($line in @(($child.Out.Result + "`n" + $child.Err.Result) -split "`r?`n" | Where-Object { $_.Trim() })) { Write-Host ($line -replace '\x1b\[[0-9;]*m', '') }
        $summary = [regex]::Match($child.Out.Result, 'lifecycle walk, layer 1 \S+ all (\d+) assertions pass; reached: (?<reach>[^\r\n]+)')
        if ($summary.Success) { $reached.Add("$name $($summary.Groups['reach'].Value.Trim())") }
        $failedLines.AddRange([string[]]@(($child.Out.Result -split "`r?`n") | Where-Object { $_ -match '^FAIL: ' } | ForEach-Object { $_.Substring(0, [Math]::Min(400, $_.Length)) }))
        Assert-True ($child.Process.ExitCode -eq 0 -and $summary.Success) "$name the walk passes in its own process (exit $($child.Process.ExitCode); $(if ($summary.Success) { $summary.Groups[1].Value + ' assertions' } else { 'no passing summary line' }))"
    }
    if ($script:Failures.Count -gt 0) {
        # The failed assertions again, as the last lines: a lane keeps only a failed suite's last lines.
        $failedLines | Select-Object -First 8 | ForEach-Object { Write-Host $_ -ForegroundColor Red }
        Write-Host ("lifecycle walk, layer 1: {0} of {1} hosts failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
        exit 1
    }
    Write-Host ("lifecycle walk, layer 1: the walk passes on all {0} hosts; reached: {1}" -f $script:AssertionCount, ($reached -join '; ')) -ForegroundColor Green
    exit 0
}

$offset = [TimeZoneInfo]::Local.GetUtcOffset([DateTime]::UtcNow)
Write-Host ("zone of this walk: {0}, {1:+00;-00}:{2:00} from UTC" -f [TimeZoneInfo]::Local.Id, [int][Math]::Truncate($offset.TotalHours), [Math]::Abs($offset.Minutes))
if ($ExpectEastOfUtc) { Assert-True ($offset.TotalMinutes -ge 30) ("this process took the zone it was started with, east of UTC (offset {0})" -f $offset) }
if ($ExpectWestOfUtc) { Assert-True ($offset.TotalMinutes -le -30) ("this process took the zone it was started with, west of UTC (offset {0})" -f $offset) }

foreach ($kind in $HostKind) {
    $label = "[$kind]"
    $walk = $null
    try {
        if ($StoredProject) {
            Write-Host "--- $label a stored project of an older release: this tree's deployed scripts put over it, specrew start without a launch, and the real hook deployer"
            $walk = New-SpecrewWalk -RepoRoot $repoRoot -HostKind $kind -Label "older-$kind" -StoredProject $StoredProject
            $before = Get-SpecrewWalkRecords -Walk $walk
            $script:Baseline = @($before.History)
            $older = [string]$walk.Stored.Branch
            Write-Host ("{0} the stored project: written by {1}; feature and branch {2}; {3} files at its first commit, {4} at its last, {5} uncommitted or ignored" -f $label, $walk.Stored.Release, $older,
                $walk.Stored.MainFiles, $walk.Stored.HeadFiles, $walk.Stored.WorktreeFiles)
            Assert-True ($before.HasContext -and $before.LastAuthorized -eq 'feature-closeout' -and ($before.History -join ',') -eq 'specify,clarify,plan,tasks,before-implement,review-signoff,retro,iteration-closeout,feature-closeout') (
                "$label specrew start keeps the older release's step record: the older feature's nine approvals, the last one its feature closeout (last: '$($before.LastAuthorized)'; approved: $($before.History -join ', '))")
            $stepRecord = Get-Content -LiteralPath (Join-Path $walk.Root '.specrew/start-context.json') -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 30
            $namedFeature = Split-Path -Leaf ([string]$stepRecord.session_state.feature_ref)
            Assert-True ($namedFeature -eq $older) "$label the step record names the older, closed feature when the session starts ('$namedFeature')"
            $closedIndex = [IO.File]::ReadAllText((Join-Path $walk.Root '.specrew/closed-iterations.yml'))
            $onMain = @(& git -C $walk.Root ls-tree --name-only main)
            $ahead = [int](@(& git -C $walk.Root rev-list --count "main..$older")[0])
            Assert-True ($closedIndex -match ('feature:\s*' + [regex]::Escape($older) + '\s+iteration:\s*001') -and $ahead -ge 1 -and $onMain -notcontains 'specs') (
                "$label the older feature's iteration is closed and its branch is not merged: main holds no feature folder and is $ahead commit(s) behind $older")
        }
        else {
            Write-Host "--- $label a new project: specrew start without a launch, and the real hook deployer"
            $walk = New-SpecrewWalk -RepoRoot $repoRoot -HostKind $kind -Label "layer1-$kind"
            $before = Get-SpecrewWalkRecords -Walk $walk
            Assert-True ($before.HasContext -and -not $before.LastAuthorized -and $before.History.Count -eq 0) "$label specrew start wrote a session record with no approval in it"
        }
        $baselineText = $script:Baseline -join ','
        $baselineLast = [string]$before.LastAuthorized
        # A new project's first crossing starts at 'intake'. A second feature's is asserted as a crossing to specify,
        # with no name pinned for where it starts.
        $fromPattern = if ($StoredProject) { '\S+' } else { 'intake' }
        Assert-True (@($walk.HookTimes | Where-Object { $_.Event -eq 'SessionStart' -and $_.ExitCode -eq 0 }).Count -eq 1) "$label the deployed session-start hook ran and exited 0"

        Write-Host "--- $label specify: the request, the product answers, the refused sync, the offered line, the approval"
        $specify = Invoke-SpecrewWalkSpecifyStage -Walk $walk
        Assert-True ($specify.FirstPromptExit -eq 0 -and $specify.FirstToken) "$label the prompt hook hands the agent a turn token (exit $($specify.FirstPromptExit))"
        Assert-True ($specify.CreateExit -eq 0 -and $walk.FeatureRef) "$label the governed feature is created by the project's own script ($($walk.FeatureRef))"
        Assert-True ($specify.QuestionMarkerShown) "$label the turn-end script gives the agent the open workshop question's marker for its reply"
        Assert-True ($specify.AnswerReceipts -ge 1) "$label the human's typed answer to the product questions leaves a receipt (found $($specify.AnswerReceipts))"
        Assert-True ($specify.LensExit -eq 0) "$label the product answers are recorded through the lens script ($(Get-Shortened $specify.LensText 200))"
        Assert-True ($specify.RefusedSyncExit -ne 0 -and $specify.RefusedSyncText -match 'Nothing written is lost') "$label with no workshop recorded the specify sync refuses and says nothing is lost"
        Assert-True (-not $specify.RecordsAfterRefusal.StopArtifact -and -not $specify.RecordsAfterRefusal.PendingTo) "$label the refused sync opens no approval: no pending-verdict artifact and no waiting crossing"
        Assert-True ([bool]$specify.OfferedSkipLine) "$label the refusal offers exactly one line to type ($(Get-Shortened $specify.RefusedSyncText 300))"
        if ($specify.OfferedSkipLine) {
            $open = $specify.RecordsAfterOpen
            Assert-True ($specify.OpenSyncExit -eq 0) "$label after the human typed the offered line the specify sync exits 0 ($(Get-Shortened $specify.OpenSyncText 300))"
            Assert-True ($open.StopArtifact -and $open.PendingTo -eq 'specify' -and $open.Marker -match ($fromPattern + ' -> specify @ crossing-[0-9a-f]{64}')) (
                "$label the approval is open in the records: the pending-verdict artifact and the waiting crossing name the crossing to specify (artifact: $($open.StopArtifact); crossing: '$($open.PendingTo)'; marker: '$($open.Marker)')")
            Assert-True (($open.History -join ',') -eq $baselineText -and [string]$open.LastAuthorized -eq $baselineLast) "$label and nothing is approved yet"
            Assert-True ($specify.PacketHasMarker) "$label the turn-end script returns the waiting crossing's marker for the packet"
            Assert-True ($specify.BoundaryStopExit -eq 0 -and $specify.BoundaryStopText -notmatch '"decision"\s*:\s*"block"') "$label the turn-end hook accepts the boundary stop (exit $($specify.BoundaryStopExit); $(Get-Shortened $specify.BoundaryStopText 300))"
            Assert-True ($specify.RecordsAfterStop.PendingTo -eq 'specify' -and ($specify.RecordsAfterStop.History -join ',') -eq $baselineText) "$label the turn end approves nothing by itself"
            Assert-True ($specify.OfferedApproval -match 'specify$') "$label the pending-verdict artifact offers the approval line ('$($specify.OfferedApproval)')"
        }
        if ($specify.OfferedSkipLine -and $specify.OfferedApproval) {
            $after = $specify.RecordsAfterApproval
            Assert-True ($specify.ApprovalPromptExit -eq 0) "$label the prompt hook exits 0 on the approval line"
            Assert-True ($after.LastAuthorized -eq 'specify' -and ($after.History -join ',') -eq ((@($script:Baseline) + 'specify') -join ',')) "$label the typed approval is recorded at the prompt hook: specify is the last approved boundary (last: '$($after.LastAuthorized)'; history: $($after.History -join ','))"
            $newest = $after.Newest
            Assert-True ($null -ne $newest -and [string]$newest.evidence_source -match '^hook-captured' -and [string]$newest.host_kind -eq $kind -and -not [string]::IsNullOrWhiteSpace([string]$newest.turn_identity)) (
                "$label the approval record names the hook as its source, this host and the message's identity ($($newest | ConvertTo-Json -Compress -Depth 4))")
            Assert-True ($null -ne $newest -and [string]$newest.crossing_id -and $specify.RecordsAfterOpen.Marker.Contains([string]$newest.crossing_id)) "$label and it is bound to the crossing the packet showed"
            Assert-True (-not $after.StopArtifact -and -not $after.PendingTo) "$label nothing waits after the approval"
        }

        # The rest of the lifecycle. Each stage begins in the turn its predecessor's approval opened. The walk goes on only
        # while each boundary is approved in the records; where it stops, the assertions above it say why.
        $walked = [Collections.Generic.List[string]]::new()
        $noRuntime = $false
        if ($specify.OfferedSkipLine -and $specify.OfferedApproval -and $specify.RecordsAfterApproval.LastAuthorized -eq 'specify') { $walked.Add('specify') }
        $go = ($walked.Count -eq 1)

        if ($go) {
            Write-Host "--- $label clarify"
            $go = Assert-WalkCrossing -Label $label -Crossing (Invoke-SpecrewWalkClarifyStage -Walk $walk) -Boundary clarify -Earlier $walked -HostKind $kind
            if ($go) { $walked.Add('clarify') }
        }
        if ($go) {
            Write-Host "--- $label plan: two design options, the human's choice, the design gate, the plans"
            $plan = Invoke-SpecrewWalkPlanStage -Walk $walk
            Assert-True ($plan.SetupPlanExit -eq 0 -and $plan.OptionsStopExit -eq 0 -and $plan.OptionsStopText -notmatch '"decision"\s*:\s*"block"') "$label [plan] the design options are offered and the turn ends (setup-plan exit $($plan.SetupPlanExit); turn end exit $($plan.OptionsStopExit); $(Get-Shortened $plan.OptionsStopText 300))"
            Assert-True ([bool]$plan.DecisionShape) "$label [plan] the design-analysis template gives the words of the decision ('$($plan.DecisionShape)')"
            $go = [bool]$plan.DecisionShape
            if ($go) {
                Assert-True ($plan.ChoicePromptExit -eq 0 -and $plan.ChoiceApprovedNothing) "$label [plan] the human's choice of an option, typed while no approval waits, approves nothing (prompt hook exit $($plan.ChoicePromptExit))"
                Assert-True ($plan.DesignGateExit -eq 0) "$label [plan] the recorded choice passes the design gate (exit $($plan.DesignGateExit); $(if ($plan.DesignGateExit -ne 0) { Get-Shortened $plan.DesignGateText 600 }))"
                Assert-True ($plan.QualityProfileExit -eq 0 -and $plan.ScaffoldExit -eq 0) "$label [plan] the quality profile resolves and the iteration is scaffolded by the project's scripts (exits $($plan.QualityProfileExit), $($plan.ScaffoldExit); $(if ($plan.ScaffoldExit -ne 0) { Get-Shortened $plan.ScaffoldText 400 }))"
                # The choice was typed in an approval's words while no approval waited. The human must be told that it approved
                # nothing, and the agent must know it too. Feature 207 iteration 003 T023 (FR-102): the turn's end is stopped
                # for a line only when the agent has not been given it.
                # - A host whose binding names a field shown to the human: the message's own hook output carries the line in
                #   that field AND in the context the model gets, so both have it there, and the plan stop is not stopped
                #   for it again (before T023 the deployed command lacked the field and the turn's end blocked once).
                # - A host that names no such field: the turn ends at the plan stop, and the turn-end hook asks the agent
                #   for the words there, once.
                $hostManifest = Import-PowerShellDataFile -LiteralPath (Join-Path $repoRoot ("hosts/{0}/host.psd1" -f $kind))
                $hostRuntime = if ($hostManifest.Contains('RefocusHookBindings') -and $hostManifest['RefocusHookBindings'].Contains('DispatcherRuntime')) { $hostManifest['RefocusHookBindings']['DispatcherRuntime'] } else { @{} }
                $shownField = if ($hostRuntime.Contains('VisibleLineField')) { [string]$hostRuntime['VisibleLineField'] } else { '' }
                $told = @($plan.Crossing.StopBlocks)
                if ($shownField) {
                    $choiceOut = $null
                    $choiceText = [string]$plan.ChoicePromptText
                    $from = $choiceText.IndexOf('{'); $to = $choiceText.LastIndexOf('}')
                    if ($from -ge 0 -and $to -gt $from) { try { $choiceOut = $choiceText.Substring($from, $to - $from + 1) | ConvertFrom-Json -ErrorAction Stop } catch { $choiceOut = $null } }
                    $inField = if ($null -ne $choiceOut -and $choiceOut.PSObject.Properties[$shownField]) { [string]$choiceOut.$shownField } else { '' }
                    $inContext = if ($null -ne $choiceOut -and $choiceOut.PSObject.Properties['hookSpecificOutput']) { [string]$choiceOut.hookSpecificOutput.additionalContext } else { '' }
                    $refusal = @($inField -split "`r?`n" | Where-Object { $_ -match 'NO crossing is pending' -and $_ -match 'Nothing you wrote is lost' })
                    Assert-True ($refusal.Count -eq 1) (
                        "$label [plan] at the choice's message the human is shown, in the field this host shows ($shownField), that the choice's words approved nothing and that nothing is lost (field: $(Get-Shortened $inField 400))")
                    Assert-True ($refusal.Count -eq 1 -and $inContext.Contains([string]$refusal[0])) (
                        "$label [plan] and the same output gives the agent that line word for word, in the context the model gets (context: $(Get-Shortened $inContext 500))")
                    Assert-True ($told.Count -eq 0) (
                        "$label [plan] so the turn's end is not stopped to have the agent repeat it (blocked $($told.Count) time(s): $(Get-Shortened ($told -join ' | ') 400))")
                }
                else {
                    Assert-True ($told.Count -eq 1 -and $told[0] -match 'NO crossing is pending' -and $told[0] -match 'Nothing you wrote is lost') (
                        "$label [plan] the turn-end hook has the agent tell the human that the choice's words approved nothing, and that nothing is lost (blocked $($told.Count) time(s): $(Get-Shortened ($told -join ' | ') 400))")
                }
                $go = Assert-WalkCrossing -Label $label -Crossing $plan.Crossing -Boundary plan -Earlier $walked -HostKind $kind -ExpectedBlocks $(if ($shownField) { 0 } else { 1 })
                if ($go) { $walked.Add('plan') }
            }
        }
        if ($go) {
            Write-Host "--- $label tasks"
            $go = Assert-WalkCrossing -Label $label -Crossing (Invoke-SpecrewWalkTasksStage -Walk $walk) -Boundary tasks -Earlier $walked -HostKind $kind
            if ($go) { $walked.Add('tasks') }
        }
        if ($go) {
            Write-Host "--- $label before-implement: the hardening gate, the governance check, the readiness verdict"
            $ready = Invoke-SpecrewWalkBeforeImplementStage -Walk $walk
            Assert-True ($ready.AddTestsExit -eq 0 -and $ready.GovernanceExit -eq 0 -and $ready.ReadinessExit -eq 0) (
                "$label [before-implement] the project's tests join its verification plan, and the governance check and the readiness verdict pass (exits $($ready.AddTestsExit), $($ready.GovernanceExit), $($ready.ReadinessExit); " +
                "$(if ($ready.GovernanceExit -ne 0) { Get-Shortened $ready.GovernanceText 600 }) $(if ($ready.ReadinessExit -ne 0) { Get-Shortened $ready.ReadinessText 400 }))")
            $go = Assert-WalkCrossing -Label $label -Crossing $ready.Crossing -Boundary before-implement -Earlier $walked -HostKind $kind
            if ($go) { $walked.Add('before-implement') }
        }
        if ($go) {
            Write-Host "--- $label the build: the script, its tests, the records"
            $build = Invoke-SpecrewWalkBuildStage -Walk $walk
            Assert-True ($build.TestsExit -eq 0) "$label [build] the feature's own tests pass (exit $($build.TestsExit); $(if ($build.TestsExit -ne 0) { Get-Shortened $build.TestsText 500 }))"
            Assert-True ($build.GovernanceExit -eq 0) "$label [build] the governance check passes on the built iteration (exit $($build.GovernanceExit); $(if ($build.GovernanceExit -ne 0) { Get-Shortened $build.GovernanceText 600 }))"
            Assert-True ($build.BuildStopExit -eq 0 -and $build.BuildStopText -notmatch '"decision"\s*:\s*"block"') "$label [build] the turn ends in flight, with the review round pending (exit $($build.BuildStopExit); $(Get-Shortened $build.BuildStopText 300))"
            $go = ($build.TestsExit -eq 0 -and $build.GovernanceExit -eq 0)
        }
        if ($go) {
            Write-Host "--- $label review-signoff: the review round with the stand-in reviewer, the review record"
            $review = Invoke-SpecrewWalkReviewStage -Walk $walk
            $results = @($review.Results)
            $good = @($results | Where-Object { [string]$_.completion -eq 'complete' -and [string]$_.validation -eq 'valid' })
            # Only the product decides that no review can run here, and only off Windows: a Linux process with no cgroup it
            # may use (an ordinary CI runner, WSL) is refused by the review runtime before any reviewer starts.
            $noRuntime = ((-not $IsWindows) -and $review.Route -eq 'no-runtime')
            if ($noRuntime) {
                Assert-True ($review.RoundExit -ne 0 -and $results.Count -eq 1 -and $review.ReviewerStarts.Count -eq 0 -and $review.RoundText -match 'no round of the review budget was used') (
                    "$label [review-signoff] no review can run on this machine: the product's review command stores one result that says its runtime cannot start, starts no reviewer and spends no round " +
                    "(exit $($review.RoundExit); results: $($results.Count); $(($results | ForEach-Object { [string]$_.failure_reason }) -join '; '); candidate results the stand-in wrote: $($review.ReviewerStarts.Count))")
            }
            else {
                Assert-True ($review.RoundExit -eq 0 -and $results.Count -eq 1 -and $good.Count -eq 1) (
                    "$label [review-signoff] the product's review command runs one round and stores one result, complete and valid (exit $($review.RoundExit); results: $($results.Count); " +
                    "$(($results | ForEach-Object { 'completion=' + $_.completion + ' validation=' + $_.validation }) -join '; ') $(if ($good.Count -ne 1) { Get-Shortened $review.RoundText 700 }))")
                Assert-True ($review.ReviewerStarts.Count -eq 1) "$label [review-signoff] the reviewer the round started was the walk's stand-in, once (candidate results it wrote: $($review.ReviewerStarts.Count))"
            }
            Assert-True ($review.RoundStopExit -eq 0 -and $review.RoundStopText -notmatch '"decision"\s*:\s*"block"') "$label [review-signoff] the turn of the round ends in flight (exit $($review.RoundStopExit); $(Get-Shortened $review.RoundStopText 300))"
            $go = (($good.Count -eq 1 -or $noRuntime) -and $review.ScaffoldReviewExit -eq 0)
            Assert-True ($review.ScaffoldReviewExit -eq 0) "$label [review-signoff] the review record is scaffolded by the project's script (exit $($review.ScaffoldReviewExit); $(if ($review.ScaffoldReviewExit -ne 0) { Get-Shortened $review.ScaffoldReviewText 400 }))"
            if ($go) {
                Assert-True ($review.ReviewBlockExit -eq 0 -and $review.ReviewerArtifactsExit -eq 0 -and $review.GovernanceExit -eq 0) (
                    "$label [review-signoff] the independent-review block, the reviewer artifacts and the governance check (exits $($review.ReviewBlockExit), $($review.ReviewerArtifactsExit), $($review.GovernanceExit); " +
                    "$(if ($review.GovernanceExit -ne 0) { Get-Shortened $review.GovernanceText 600 }))")
                if ($noRuntime) {
                    $kept = $review.RecordsAfterRefusal
                    Assert-True ($review.RefusedSyncExit -ne 0 -and $review.RefusedSyncText -match 'no-authoritative-campaign-result' -and $review.RefusedSyncText -match 'specrew review --live' -and
                        (-not $kept.StopArtifact) -and (-not $kept.PendingTo) -and $kept.LastAuthorized -eq 'before-implement' -and ($kept.History -join ',') -eq ((@($script:Baseline) + @($walked)) -join ',')) (
                        "$label [review-signoff] with no review, the sign-off sync refuses, names the review command, and opens no approval (exit $($review.RefusedSyncExit); pending: '$($kept.PendingTo)'; " +
                        "pending-verdict artifact: $($kept.StopArtifact); last authorized: $($kept.LastAuthorized); $(Get-Shortened $review.RefusedSyncText 400))")
                    Assert-True ($review.RefusedStopExit -eq 0 -and $review.RefusedStopText -notmatch '"decision"\s*:\s*"block"') (
                        "$label [review-signoff] the agent tells the human, and the turn ends (exit $($review.RefusedStopExit); $(Get-Shortened $review.RefusedStopText 300))")
                    $go = $false
                }
                else {
                    $go = Assert-WalkCrossing -Label $label -Crossing $review.Crossing -Boundary review-signoff -Earlier $walked -HostKind $kind
                    if ($go) { $walked.Add('review-signoff') }
                }
            }
        }
        if ($go) {
            Write-Host "--- $label retro"
            $retro = Invoke-SpecrewWalkRetroStage -Walk $walk -KeepPendingDrafts
            Assert-True ($retro.ScaffoldRetroExit -eq 0) "$label [retro] the retrospective is scaffolded by the project's script (exit $($retro.ScaffoldRetroExit); $(if ($retro.ScaffoldRetroExit -ne 0) { Get-Shortened $retro.ScaffoldRetroText 400 }))"
            $go = ($retro.ScaffoldRetroExit -eq 0)
            if ($go) {
                # Feature 207 iteration 002 T010 (FR-068, the walk's finding (d)): the walk's agent removes nothing here.
                Assert-True (@($retro.PendingDrafts).Count -eq 0) "$label [retro] the retro scaffold leaves no draft beside the review's accepted artifacts (found: $(if (@($retro.PendingDrafts).Count) { $retro.PendingDrafts -join ', ' } else { 'none' }))"
                Assert-True ($retro.GovernanceExit -eq 0) "$label [retro] the governance check passes with the retrospective written (exit $($retro.GovernanceExit); $(if ($retro.GovernanceExit -ne 0) { Get-Shortened $retro.GovernanceText 600 }))"
                $go = Assert-WalkCrossing -Label $label -Crossing $retro.Crossing -Boundary retro -Earlier $walked -HostKind $kind
                if ($go) { $walked.Add('retro') }
            }
        }
        if ($go) {
            Write-Host "--- $label iteration-closeout: the runtime evidence of the hardening gate"
            $go = Assert-WalkCrossing -Label $label -Crossing (Invoke-SpecrewWalkIterationCloseoutStage -Walk $walk) -Boundary iteration-closeout -Earlier $walked -HostKind $kind
            if ($go) { $walked.Add('iteration-closeout') }
        }
        if ($go) {
            Write-Host "--- $label feature-closeout"
            $closed = Invoke-SpecrewWalkFeatureCloseoutStage -Walk $walk
            $go = Assert-WalkCrossing -Label $label -Crossing $closed.Crossing -Boundary feature-closeout -Earlier $walked -HostKind $kind
            if ($go) {
                $walked.Add('feature-closeout')
                Assert-True ($closed.LastStopExit -eq 0 -and $closed.LastStopText -notmatch '"decision"\s*:\s*"block"') "$label [feature-closeout] the last turn ends (exit $($closed.LastStopExit); $(Get-Shortened $closed.LastStopText 300))"
            }
        }
        if ($noRuntime) {
            $script:Reach = 'five boundaries and the sign-off refusal; NOT REACHED on this machine: review-signoff, retro, iteration-closeout, feature-closeout'
            Write-Host "$label NOT REACHED on this machine: review-signoff, retro, iteration-closeout, feature-closeout - the product's review runtime cannot start here, so no review round ran and the sign-off stays refused"
            Assert-True (($walked -join ',') -eq 'specify,clarify,plan,tasks,before-implement') (
                "$label the walk reaches the sign-off's refusal: five boundaries, each approved by a line typed as the product offered it, then the build (approved: $($walked -join ', '))")
        }
        else {
            $script:Reach = 'all nine boundaries'
            Assert-True (($walked -join ',') -eq 'specify,clarify,plan,tasks,before-implement,review-signoff,retro,iteration-closeout,feature-closeout') (
                "$label the walk reaches the end of the lifecycle: nine boundaries, each approved by a line typed as the product offered it (approved: $($walked -join ', '))")
        }

        $times = @($walk.HookTimes)
        $slowest = $times | Sort-Object Milliseconds -Descending | Select-Object -First 1
        Write-Host ("{0} hook times: {1} hooks; slowest {2} at {3} ms; by event: {4}" -f $label, $times.Count, $slowest.Event, $slowest.Milliseconds,
            (($times | Group-Object Event | ForEach-Object { '{0} x{1} mean {2} ms' -f $_.Name, $_.Count, [int](($_.Group | Measure-Object Milliseconds -Average).Average) }) -join '; '))
        Assert-True (@($times | Where-Object { $_.ExitCode -ne 0 }).Count -eq 0) "$label every hook of the walk exited 0"
        # 002 T015: the turn-end hook's review navigator can start a review of its own, as a detached process. On Windows
        # such a process is not given the caller's environment, so it would not see the walk's private home. The walk
        # must never reach that start; the navigator's journal says what it decided at each turn end.
        $navigatorJournal = Join-Path $walk.Root '.specrew/runtime/co-review-navigator-journal.jsonl'
        $navigatorDecisions = @(if ([IO.File]::Exists($navigatorJournal)) { [IO.File]::ReadAllLines($navigatorJournal) | Where-Object { $_.Trim() } | ForEach-Object { $_ | ConvertFrom-Json } })
        $fired = @($navigatorDecisions | Where-Object { [string]$_.action -ceq 'fired' })
        Assert-True ($fired.Count -eq 0) ("$label the turn-end hook's review navigator started no review of its own ({0} decisions on record, {1} of them a started review)" -f $navigatorDecisions.Count, $fired.Count)
    }
    catch {
        Assert-True $false "$label the walk ran to its end: $($_.Exception.Message) ($(Get-Shortened ([string]$_.ScriptStackTrace) 300))"
    }
    finally {
        Close-SpecrewWalk $walk
    }
}

$who = "[$($HostKind -join ', ')]"
if ($script:Failures.Count -gt 0) {
    Write-Host ("lifecycle walk, layer 1 {0} {1} of {2} assertions failed" -f $who, $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
    exit 1
}
Write-Host ("lifecycle walk, layer 1 {0} all {1} assertions pass; reached: {2}" -f $who, $script:AssertionCount, $script:Reach) -ForegroundColor Green
exit 0
