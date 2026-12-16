# Feature 207, E120: A TEST ENDS ONLY A PROCESS IT CAN PROVE IS ITS OWN, AND FAILS WHEN ITS OWN SURVIVES.
#
# Several suites start a process two levels down, learn its number from a file, and end it at the end. By then the product
# has usually ended it already, so the number is free, and the operating system may have given it to any program on the
# developer's machine. Ending "process 1234" there is the defect E114 removed from the product.
#
#   - The script that starts the process records its number AND its start time (Get-OwnedProcessRecorder).
#   - Test-OwnedProcessAlive answers for that process only: a stranger under the same number is not ours, so it reads as gone.
#   - Stop-OwnedProcess ends it through the product's identity check (Stop-SpecrewVerifiedProcess) and never throws, so it
#     can stand in a finally block without hiding the test's own failure. A process still running afterwards is remembered.
#   - Assert-OwnedProcessesEnded, in the suite's AfterEach, fails the test for each one remembered.
#
# tests/continuous-co-review/unit/process-identity-kill.Tests.ps1 holds every test to it.

. (Join-Path $PSScriptRoot '../../scripts/internal/agent-tasks/process-tree.ps1')
$script:OwnedProcessSurvivors = [System.Collections.Generic.List[string]]::new()

function Get-OwnedProcessRecorder {
    # PowerShell text for the script that starts the process: it writes "<number> <start time>" to -Path. -Variable names
    # the variable that holds the Process object there; without it the script records itself. Single quotes only, so the
    # text survives a -Command argument.
    param([Parameter(Mandatory)][string]$Path, [string]$Variable)
    $source = if ($Variable) { '$' + $Variable } else { '(Get-Process -Id $PID)' }
    return '$owned = ' + $source + '; [IO.File]::WriteAllText(''' + ($Path -replace "'", "''") + ''', ($owned.Id.ToString() + '' '' + $owned.StartTime.ToUniversalTime().ToString(''o'')))'
}

function ConvertTo-OwnedProcess {
    # The same record for a process this test started itself and still holds, or for the two values a registry stored.
    param([System.Diagnostics.Process]$Process, [int]$Id, [AllowNull()]$StartedAt)
    if ($null -ne $Process) { $Id = $Process.Id; $StartedAt = $Process.StartTime }
    return [pscustomobject]@{ pid = $Id; started_at = (ConvertTo-SpecrewUtcTime -Value $StartedAt) }
}

function Read-OwnedProcess {
    # The record at -Path; $null when there is none. The writer may still be writing it, so an incomplete one gets 2 s.
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    $deadline = [DateTime]::UtcNow.AddSeconds(2)
    do {
        $text = ''
        try { $text = [IO.File]::ReadAllText($Path).Trim() } catch { $text = '' }
        if ($text -match '^(\d+) (\S+)$') { return (ConvertTo-OwnedProcess -Id ([int]$Matches[1]) -StartedAt $Matches[2]) }
        Start-Sleep -Milliseconds 50
    } while ([DateTime]::UtcNow -lt $deadline)
    throw "'$Path' holds no process record: '$text'"
}

function Test-OwnedProcessAlive {
    param([AllowNull()]$Owned)
    if ($null -eq $Owned) { return $false }
    $live = Get-SpecrewProcessStartTime -ProcessId $Owned.pid
    return ($null -ne $live -and (Test-SpecrewProcessStartMatch -Observed $live.started_at -Expected $Owned.started_at))
}

function Wait-OwnedProcessEnd {
    # $true once every process given is gone; $false when one is still running after -Seconds.
    param([AllowNull()][object[]]$Owned, [double]$Seconds = 5)
    $deadline = [DateTime]::UtcNow.AddSeconds($Seconds)
    while (@($Owned | Where-Object { Test-OwnedProcessAlive -Owned $_ }).Count -gt 0) {
        if ([DateTime]::UtcNow -ge $deadline) { return $false }
        Start-Sleep -Milliseconds 100
    }
    return $true
}

function Stop-OwnedProcess {
    param([AllowNull()][object[]]$Owned, [string]$RecordPath)
    $all = [System.Collections.Generic.List[object]]::new()
    foreach ($one in @($Owned)) { if ($null -ne $one) { $all.Add($one) } }
    if ($RecordPath) {
        try { $read = Read-OwnedProcess -Path $RecordPath; if ($null -ne $read) { $all.Add($read) } }
        catch { $script:OwnedProcessSurvivors.Add($_.Exception.Message) }
    }
    foreach ($one in $all) {
        if (-not (Test-OwnedProcessAlive -Owned $one)) { continue }
        Stop-SpecrewVerifiedProcess -ProcessId $one.pid -ExpectedStartedAt $one.started_at -Reason 'test-cleanup'
        if (-not (Wait-OwnedProcessEnd -Owned @($one))) { $script:OwnedProcessSurvivors.Add(('process {0}, started {1:o}, is still running' -f $one.pid, $one.started_at)) }
    }
}

function Assert-OwnedProcessesEnded {
    if ($script:OwnedProcessSurvivors.Count -eq 0) { return }
    $left = $script:OwnedProcessSurvivors -join '; '
    $script:OwnedProcessSurvivors.Clear()
    throw "This test left a process of its own behind: $left"
}
