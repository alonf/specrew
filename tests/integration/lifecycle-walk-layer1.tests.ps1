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
# One process per host. The suite starts a child process for each host and the two walks run at the same time; each
# child builds its own project and its own private home, and changes only its own environment.
#
# The zone. On Linux and macOS the Codex walk's process is started with TZ=Etc/GMT-2 (UTC+2, no daylight saving) and
# fails when it did not take the zone; the Claude Code walk runs in the zone the suite was started in. On Windows the
# zone is the machine's; each walk prints its offset.
[CmdletBinding()]
param(
    [ValidateSet('claude', 'codex')][string[]]$HostKind = @('claude', 'codex'),
    # Set by the suite on the processes it starts: run the walk of the one host named, in this process.
    [switch]$InProcess,
    [switch]$ExpectEastOfUtc
)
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
function Get-Shortened { param([string]$Text, [int]$Length = 400) $flat = ($Text -replace '\s+', ' ').Trim(); return $flat.Substring(0, [Math]::Min($Length, $flat.Length)) }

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
    $children = @(foreach ($kind in $HostKind) {
            $info = [Diagnostics.ProcessStartInfo]::new()
            $info.FileName = 'pwsh'
            foreach ($argument in @('-NoProfile', '-NonInteractive', '-File', $PSCommandPath, '-HostKind', $kind, '-InProcess')) { $info.ArgumentList.Add($argument) }
            $east = ($kind -eq 'codex' -and -not $IsWindows)
            if ($east) { $info.ArgumentList.Add('-ExpectEastOfUtc'); $info.Environment['TZ'] = 'Etc/GMT-2' }
            $info.WorkingDirectory = $repoRoot
            $info.UseShellExecute = $false; $info.CreateNoWindow = $true
            $info.RedirectStandardOutput = $true; $info.RedirectStandardError = $true
            $process = [Diagnostics.Process]::Start($info)
            [pscustomobject]@{ Kind = $kind; East = $east; Process = $process; Out = $process.StandardOutput.ReadToEndAsync(); Err = $process.StandardError.ReadToEndAsync() }
        })
    foreach ($child in $children) {
        $child.Process.WaitForExit()
        $name = if ($child.East) { "[$($child.Kind), started with TZ=Etc/GMT-2]" } else { "[$($child.Kind)]" }
        Write-Host "===== $name"
        foreach ($line in @(($child.Out.Result + "`n" + $child.Err.Result) -split "`r?`n" | Where-Object { $_.Trim() })) { Write-Host ($line -replace '\x1b\[[0-9;]*m', '') }
        $summary = [regex]::Match($child.Out.Result, 'lifecycle walk, layer 1 \S+ all (\d+) assertions pass')
        Assert-True ($child.Process.ExitCode -eq 0 -and $summary.Success) "$name the walk passes in its own process (exit $($child.Process.ExitCode); $(if ($summary.Success) { $summary.Groups[1].Value + ' assertions' } else { 'no passing summary line' }))"
    }
    if ($script:Failures.Count -gt 0) {
        Write-Host ("lifecycle walk, layer 1: {0} of {1} hosts failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
        exit 1
    }
    Write-Host ("lifecycle walk, layer 1: the walk passes on all {0} hosts" -f $script:AssertionCount) -ForegroundColor Green
    exit 0
}

$offset = [TimeZoneInfo]::Local.GetUtcOffset([DateTime]::UtcNow)
Write-Host ("zone of this walk: {0}, {1:+00;-00}:{2:00} from UTC" -f [TimeZoneInfo]::Local.Id, [int][Math]::Truncate($offset.TotalHours), [Math]::Abs($offset.Minutes))
if ($ExpectEastOfUtc) { Assert-True ($offset.TotalMinutes -ge 30) ("this process took the zone it was started with, east of UTC (offset {0})" -f $offset) }

foreach ($kind in $HostKind) {
    $label = "[$kind]"
    $walk = $null
    try {
        Write-Host "--- $label a new project: specrew start without a launch, and the real hook deployer"
        $walk = New-SpecrewWalk -RepoRoot $repoRoot -HostKind $kind -Label "layer1-$kind"
        $before = Get-SpecrewWalkRecords -Walk $walk
        Assert-True ($before.HasContext -and -not $before.LastAuthorized -and $before.History.Count -eq 0) "$label specrew start wrote a session record with no approval in it"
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
            Assert-True ($open.StopArtifact -and $open.PendingTo -eq 'specify' -and $open.Marker -match 'intake -> specify @ crossing-[0-9a-f]{64}') (
                "$label the approval is open in the records: the pending-verdict artifact and the waiting crossing name intake -> specify (artifact: $($open.StopArtifact); crossing: '$($open.PendingTo)'; marker: '$($open.Marker)')")
            Assert-True ($open.History.Count -eq 0 -and -not $open.LastAuthorized) "$label and nothing is approved yet"
            Assert-True ($specify.PacketHasMarker) "$label the turn-end script returns the waiting crossing's marker for the packet"
            Assert-True ($specify.BoundaryStopExit -eq 0 -and $specify.BoundaryStopText -notmatch '"decision"\s*:\s*"block"') "$label the turn-end hook accepts the boundary stop (exit $($specify.BoundaryStopExit); $(Get-Shortened $specify.BoundaryStopText 300))"
            Assert-True ($specify.RecordsAfterStop.PendingTo -eq 'specify' -and $specify.RecordsAfterStop.History.Count -eq 0) "$label the turn end approves nothing by itself"
            Assert-True ($specify.OfferedApproval -match 'specify$') "$label the pending-verdict artifact offers the approval line ('$($specify.OfferedApproval)')"
        }
        if ($specify.OfferedSkipLine -and $specify.OfferedApproval) {
            $after = $specify.RecordsAfterApproval
            Assert-True ($specify.ApprovalPromptExit -eq 0) "$label the prompt hook exits 0 on the approval line"
            Assert-True ($after.LastAuthorized -eq 'specify' -and ($after.History -join ',') -eq 'specify') "$label the typed approval is recorded at the prompt hook: specify is the last approved boundary (last: '$($after.LastAuthorized)'; history: $($after.History -join ','))"
            $newest = $after.Newest
            Assert-True ($null -ne $newest -and [string]$newest.evidence_source -match '^hook-captured' -and [string]$newest.host_kind -eq $kind -and -not [string]::IsNullOrWhiteSpace([string]$newest.turn_identity)) (
                "$label the approval record names the hook as its source, this host and the message's identity ($($newest | ConvertTo-Json -Compress -Depth 4))")
            Assert-True ($null -ne $newest -and [string]$newest.crossing_id -and $specify.RecordsAfterOpen.Marker.Contains([string]$newest.crossing_id)) "$label and it is bound to the crossing the packet showed"
            Assert-True (-not $after.StopArtifact -and -not $after.PendingTo) "$label nothing waits after the approval"
            $ended = Complete-SpecrewWalkTurn -Walk $walk -Kind in-flight -Summary 'read the approval' -Pending 'the clarify stage' -Reply "Your approval is recorded. The clarify stage is next.`n`n{declared}"
            Assert-True ($ended.Stop.ExitCode -eq 0) "$label the turn after the approval ends (exit $($ended.Stop.ExitCode))"
        }

        $times = @($walk.HookTimes)
        $slowest = $times | Sort-Object Milliseconds -Descending | Select-Object -First 1
        Write-Host ("{0} hook times: {1} hooks; slowest {2} at {3} ms; by event: {4}" -f $label, $times.Count, $slowest.Event, $slowest.Milliseconds,
            (($times | Group-Object Event | ForEach-Object { '{0} x{1} mean {2} ms' -f $_.Name, $_.Count, [int](($_.Group | Measure-Object Milliseconds -Average).Average) }) -join '; '))
        Assert-True (@($times | Where-Object { $_.ExitCode -ne 0 }).Count -eq 0) "$label every hook of the walk exited 0"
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
Write-Host ("lifecycle walk, layer 1 {0} all {1} assertions pass" -f $who, $script:AssertionCount) -ForegroundColor Green
exit 0
