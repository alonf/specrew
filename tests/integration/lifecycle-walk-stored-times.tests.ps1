#requires -Version 7.0
# Feature 207 iteration 002 T017 (FR-070): a time Specrew stores is UTC, in every zone.
#
# Driven through the walk's first-layer driver (tests/support/lifecycle-walk.ps1): a temporary project with a private
# home, `specrew start` without a launch, the real hook deployer, and the deployed hook commands with the host's recorded
# payload. Nothing here calls a product function directly; what is asserted is the text of the stored record.
#
# The case: the hook-output health record. While the hook journal cannot be appended to, the hook dispatcher writes a
# "degraded" line with the time the outage was first seen; on the next good append it writes a "recovered" line that
# carries that time forward. The time carried forward must be the same instant, stored as UTC.
#
# The zone. On Linux and macOS the suite starts one process east of UTC (TZ=Etc/GMT-2), one west (TZ=Etc/GMT+5) and one
# at UTC, side by side, and each fails when it did not take its zone. On Windows a process cannot be given a zone, so
# one process runs in the machine's zone and prints its offset.
[CmdletBinding()]
param(
    # Set by the suite on the processes it starts: run the case in this process.
    [switch]$InProcess,
    # The offset from UTC, in hours, that this process must have. 99: not checked.
    [int]$ExpectOffsetHours = 99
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

if (-not $InProcess) {
    # The parent: one child process for each zone, started together, each read to its end.
    $zones = if ($IsWindows) { @([pscustomobject]@{ Name = "the machine's zone"; Tz = ''; Hours = 99 }) }
    else {
        @([pscustomobject]@{ Name = 'east of UTC, TZ=Etc/GMT-2'; Tz = 'Etc/GMT-2'; Hours = 2 },
            [pscustomobject]@{ Name = 'west of UTC, TZ=Etc/GMT+5'; Tz = 'Etc/GMT+5'; Hours = -5 },
            [pscustomobject]@{ Name = 'UTC, TZ=UTC'; Tz = 'UTC'; Hours = 0 })
    }
    $failedLines = [Collections.Generic.List[string]]::new()
    $children = @(foreach ($zone in $zones) {
            $info = [Diagnostics.ProcessStartInfo]::new()
            $info.FileName = 'pwsh'
            foreach ($argument in @('-NoProfile', '-NonInteractive', '-File', $PSCommandPath, '-InProcess', '-ExpectOffsetHours', [string]$zone.Hours)) { $info.ArgumentList.Add($argument) }
            if ($zone.Tz) { $info.Environment['TZ'] = $zone.Tz }
            $info.WorkingDirectory = $repoRoot
            $info.UseShellExecute = $false; $info.CreateNoWindow = $true
            $info.RedirectStandardOutput = $true; $info.RedirectStandardError = $true
            $process = [Diagnostics.Process]::Start($info)
            [pscustomobject]@{ Zone = $zone; Process = $process; Out = $process.StandardOutput.ReadToEndAsync(); Err = $process.StandardError.ReadToEndAsync() }
        })
    foreach ($child in $children) {
        $child.Process.WaitForExit()
        $name = "[$($child.Zone.Name)]"
        Write-Host "===== $name"
        foreach ($line in @(($child.Out.Result + "`n" + $child.Err.Result) -split "`r?`n" | Where-Object { $_.Trim() })) { Write-Host ($line -replace '\x1b\[[0-9;]*m', '') }
        $summary = [regex]::Match($child.Out.Result, 'stored times, in process: all (\d+) assertions pass')
        $failedLines.AddRange([string[]]@(($child.Out.Result -split "`r?`n") | Where-Object { $_ -match '^FAIL: ' } | ForEach-Object { $_.Substring(0, [Math]::Min(400, $_.Length)) }))
        Assert-True ($child.Process.ExitCode -eq 0 -and $summary.Success) "$name the stored times are UTC (exit $($child.Process.ExitCode); $(if ($summary.Success) { $summary.Groups[1].Value + ' assertions' } else { 'no passing summary line' }))"
    }
    if ($script:Failures.Count -gt 0) {
        # The failed assertions again, as the last lines: a lane keeps only a failed suite's last lines.
        $failedLines | Select-Object -First 8 | ForEach-Object { Write-Host $_ -ForegroundColor Red }
        Write-Host ("lifecycle walk, stored times: {0} of {1} zones failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
        exit 1
    }
    Write-Host ("lifecycle walk, stored times: UTC in all {0} zones" -f $script:AssertionCount) -ForegroundColor Green
    exit 0
}

# The child: the case, in this process's zone.
. (Join-Path $repoRoot 'tests/support/lifecycle-walk.ps1')
$offset = [TimeZoneInfo]::Local.GetUtcOffset([DateTime]::UtcNow)
Write-Host ("zone of this process: {0}, {1:+00;-00}:{2:00} from UTC" -f [TimeZoneInfo]::Local.Id, [int][Math]::Truncate($offset.TotalHours), [Math]::Abs($offset.Minutes))
if ($ExpectOffsetHours -ne 99) { Assert-True ($offset.TotalHours -eq $ExpectOffsetHours) ("this process took the zone it was started with (offset {0}, expected {1} h)" -f $offset, $ExpectOffsetHours) }

function Read-HealthLines {
    # The health record as stored: each line's state and its first-seen time as TEXT. Not through ConvertFrom-Json, which
    # would turn the time into a date and hide what was written.
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return @() }
    return @([IO.File]::ReadAllLines($Path) | Where-Object { $_.Trim() } | ForEach-Object {
            [pscustomobject]@{
                State     = [regex]::Match($_, '"state"\s*:\s*"([^"]*)"').Groups[1].Value
                FirstSeen = [regex]::Match($_, '"first_seen"\s*:\s*"([^"]*)"').Groups[1].Value
                Line      = $_
            }
        })
}
function ConvertTo-StoredInstant {
    # A stored time read as the rule says it is stored: UTC where the text names no zone.
    param([string]$Text)
    $parsed = [DateTimeOffset]::MinValue
    $styles = [Globalization.DateTimeStyles]::AssumeUniversal -bor [Globalization.DateTimeStyles]::AdjustToUniversal
    if ([DateTimeOffset]::TryParse($Text, [Globalization.CultureInfo]::InvariantCulture, $styles, [ref]$parsed)) { return $parsed }
    return $null
}

$walk = $null
$held = $null
try {
    Write-Host '--- a new project: specrew start without a launch, and the real hook deployer'
    $walk = New-SpecrewWalk -RepoRoot $repoRoot -HostKind claude -Label 'stored-times'
    $runtime = Join-Path $walk.Root '.specrew/runtime'
    $health = Join-Path $runtime 'hook-output-health.jsonl'
    $journal = Join-Path $runtime 'hook-output-authority.jsonl'

    Write-Host '--- one message with the hook journal held by another writer, then one message with it free'
    $null = [IO.Directory]::CreateDirectory($runtime)
    # Another writer holds the journal and its lock file: on Windows the append opens the journal itself, off Windows it
    # takes the lock file first. Either way this hook's append fails, and the hook buffers its record.
    $held = @($journal, ($journal + '.lock')) | ForEach-Object { [IO.File]::Open($_, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None) }
    $before = [DateTimeOffset]::UtcNow
    $outage = Start-SpecrewWalkTurn -Walk $walk -Line 'Where does this project stand?'
    $held | ForEach-Object { $_.Dispose() }; $held = $null
    $during = @(Read-HealthLines -Path $health)
    $degraded = @($during | Where-Object { $_.State -eq 'degraded' })
    Assert-True ($outage.Prompt.ExitCode -eq 0 -and $degraded.Count -eq 1) (
        "with the journal held, the prompt hook still exits 0 and writes one degraded health line (exit $($outage.Prompt.ExitCode); lines: $(($during | ForEach-Object { $_.State }) -join ', '); $(Get-Shortened $outage.Prompt.Text 200))")

    $ended = Complete-SpecrewWalkTurn -Walk $walk -Kind conversational -Summary 'said where the project stands' -Reply "Nothing has started yet: no feature is open.`n`n{declared}"
    # The episode closes at the next hook whose output is journaled: the next message's prompt hook.
    $next = Start-SpecrewWalkTurn -Walk $walk -Line 'Thanks.'
    $null = Complete-SpecrewWalkTurn -Walk $walk -Kind conversational -Summary 'acknowledged' -Reply "You are welcome.`n`n{declared}"
    $after = @(Read-HealthLines -Path $health)
    $recovered = @($after | Where-Object { $_.State -eq 'recovered' })
    Assert-True ($recovered.Count -eq 1 -and $after[-1].State -eq 'recovered') (
        "with the journal free again, the next message's hooks write one recovered health line, the last (turn-end hook exit $($ended.Stop.ExitCode); next prompt hook exit $($next.Prompt.ExitCode); " +
        "lines: $(($after | ForEach-Object { $_.State }) -join ', '))")

    if ($degraded.Count -eq 1 -and $recovered.Count -eq 1) {
        $first = ConvertTo-StoredInstant -Text $degraded[0].FirstSeen
        $carried = ConvertTo-StoredInstant -Text $recovered[0].FirstSeen
        $now = [DateTimeOffset]::UtcNow
        Assert-True ($null -ne $first -and $first -ge $before.AddSeconds(-1) -and $first -le $now -and $degraded[0].FirstSeen -match '(Z|\+00:00)$') (
            "the degraded line stores the time the outage was first seen as UTC ('$($degraded[0].FirstSeen)')")
        Assert-True ($recovered[0].FirstSeen -match '^\d{4}-\d{2}-\d{2}T[\d:.]+(Z|\+00:00)$') (
            "the recovered line stores that time as UTC, with its zone written ('$($recovered[0].FirstSeen)')")
        Assert-True ($null -ne $first -and $null -ne $carried -and [Math]::Abs(($carried - $first).TotalSeconds) -lt 1) (
            "the recovered line carries the same instant forward (first seen '$($degraded[0].FirstSeen)'; carried '$($recovered[0].FirstSeen)'; " +
            "apart by $(if ($null -ne $first -and $null -ne $carried) { [int]($carried - $first).TotalSeconds } else { 'an unreadable time' }) s; this process is $([int]$offset.TotalHours) h from UTC)")
    }
    Assert-True (@($walk.HookTimes | Where-Object { $_.ExitCode -ne 0 }).Count -eq 0) 'every hook exited 0'
}
catch {
    Assert-True $false "the case ran to its end: $($_.Exception.Message) ($(Get-Shortened ([string]$_.ScriptStackTrace) 300))"
}
finally {
    if ($null -ne $held) { $held | ForEach-Object { $_.Dispose() } }
    Close-SpecrewWalk $walk
}

if ($script:Failures.Count -gt 0) {
    Write-Host ("stored times, in process: {0} of {1} assertions failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
    exit 1
}
Write-Host ("stored times, in process: all {0} assertions pass" -f $script:AssertionCount) -ForegroundColor Green
exit 0
