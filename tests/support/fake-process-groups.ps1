#requires -Version 7.0
# Feature 207, E116: a process table that the test owns, for the code that stops a process group by its number.
#
# No operating system lets a test choose which program gets a freed process number, so the one thing a test must be able
# to say - "the group ended, and its number now belongs to someone else" - is said here in a table. The product code is
# real: the macOS port (recover and stop) and the shared Stop-/Close-SpecrewProcessContainment. What it asks the
# operating system is answered from the table: `ps`, Get-Process, the kill program and killpg. Nothing here can reach a
# real process: a signal only changes the table.
#
# Run as its own process, because it replaces commands for everything that runs with it:
#   pwsh -NoProfile -File tests/support/fake-process-groups.ps1 -RepoRoot <root>
# It prints one JSON object: for each scenario the signals that were sent, whom each one reached, who is left, and what
# the product returned.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$RepoRoot)

$ErrorActionPreference = 'Stop'

# The product compiles this type only when it does not exist yet, so the one below takes its place.
Add-Type -TypeDefinition @'
using System;
public static class SpecrewReviewMacSignalNative
{
    public static Func<int, int, int> Handler;
    public static int killpg(int pgrp, int sig) { return Handler(pgrp, sig); }
}
'@

. (Join-Path $RepoRoot 'scripts/internal/agent-tasks/process-tree.ps1')
. (Join-Path $RepoRoot 'scripts/internal/continuous-co-review/review-posix-runtime-common.ps1')
. (Join-Path $RepoRoot 'scripts/internal/continuous-co-review/review-macos-runtime-port.ps1')

$global:World = $null

function global:New-FakeProcess {
    # Dies: the process ends when it is asked to (TERM). Unreadable: its start time cannot be read. Unlisted: `ps` does
    # not show it, though it runs.
    param([int]$Id, [int]$Group, [string]$Name, [datetime]$Start, [bool]$Dies = $true, [bool]$Unreadable = $false, [bool]$Unlisted = $false)
    return [pscustomobject]@{ id = $Id; group = $Group; name = $Name; start = $Start; dies = $Dies; unreadable = $Unreadable; unlisted = $Unlisted }
}

function global:Send-FakeSignal {
    param([int]$Group, [int]$Signal)
    $reached = @($global:World.table | Where-Object { $_.group -eq $Group })
    $global:World.signals.Add([pscustomobject]@{ signal = $(if ($Signal -eq 9) { 'KILL' } else { 'TERM' }); reached = @($reached | ForEach-Object { $_.name }) })
    foreach ($p in $reached) { if ($Signal -eq 9 -or $p.dies) { $null = $global:World.table.Remove($p) } }
    if ($Signal -ne 9 -and $null -ne $global:World.after_term) { & $global:World.after_term }
    return 0
}

[SpecrewReviewMacSignalNative]::Handler = { param($pgrp, $sig) return (Send-FakeSignal -Group $pgrp -Signal $sig) }

if (Test-Path Alias:\ps) { Remove-Item Alias:\ps -Force }
function global:ps {
    $global:LASTEXITCODE = 0
    $line = $args -join ' '
    if ($line -match '-p (\d+)') {
        foreach ($p in @($global:World.table | Where-Object { $_.id -eq [int]$Matches[1] })) { ' {0}' -f $p.group }
        return
    }
    $global:World.looks++
    if ($null -ne $global:World.on_look) { & $global:World.on_look $global:World.looks }
    if ($global:World.ps_fails -ne 0) { $global:World.ps_fails--; $global:LASTEXITCODE = 1; return }   # a negative count never ends
    if ($global:World.ps_blank) { return }                                                             # no output, exit code 0
    if ($global:World.ps_cut) { ' {0} {0}' -f $PID; $global:LASTEXITCODE = 1; return }                    # stopped half way, with an error
    ' {0} {0}' -f $PID                                                                                 # a real list always shows the one who asks
    foreach ($p in @($global:World.table)) { if (-not $p.unlisted) { ' {0} {1}' -f $p.id, $p.group } }
}

function global:Get-Process {
    [CmdletBinding()]
    param([int]$Id)
    if ($null -eq $global:World -or $Id -eq $PID) { return (Microsoft.PowerShell.Management\Get-Process @PSBoundParameters) }
    $found = $global:World.table | Where-Object { $_.id -eq $Id } | Select-Object -First 1
    if ($null -eq $found) { Write-Error "no process with the number $Id"; return }
    $seen = [pscustomobject]@{ Id = $found.id; ProcessName = $found.name; HasExited = $false; fake = $found }
    $seen | Add-Member -MemberType ScriptProperty -Name StartTime -Value { if ($this.fake.unreadable) { throw 'access denied' }; $this.fake.start }
    $seen | Add-Member -MemberType ScriptMethod -Name Dispose -Value { }
    $seen | Add-Member -MemberType ScriptMethod -Name Kill -Value { $null = $global:World.table.Remove($this.fake) }
    return $seen
}

function global:Invoke-FakeKillProgram {
    $words = @($args | ForEach-Object { [string]$_ } | Where-Object { $_ -ne '--' })
    $target = [int]$words[1]
    if ($target -ge 0) { throw "the kill program was given one process ($target), not a group" }
    $null = Send-FakeSignal -Group (-$target) -Signal $(if ($words[0] -eq '-KILL') { 9 } else { 15 })
}

function global:Get-Command {
    [CmdletBinding()]
    param([string]$Name, [string]$CommandType)
    if ($Name -eq 'kill') { return [pscustomobject]@{ Source = 'Invoke-FakeKillProgram' } }
    return (Microsoft.PowerShell.Core\Get-Command @PSBoundParameters)
}

$leader = 900001                                   # the number of the reviewer's first process, and of its group
$started = [datetime]::UtcNow.AddHours(-2)         # when it started
$later = $started.AddMinutes(90)                   # when a stranger started, long after

function New-World {
    param([object[]]$Table, [scriptblock]$AfterTerm, [scriptblock]$OnLook, [switch]$PsFails, [int]$PsFailsFirst, [switch]$PsBlank, [switch]$PsCut)
    $list = [System.Collections.Generic.List[object]]::new()
    foreach ($p in @($Table)) { if ($null -ne $p) { $list.Add($p) } }
    $global:World = [pscustomobject]@{ table = $list; signals = [System.Collections.Generic.List[object]]::new(); looks = 0; after_term = $AfterTerm; on_look = $OnLook; ps_fails = $(if ($PsFails) { -1 } else { $PsFailsFirst }); ps_blank = [bool]$PsBlank; ps_cut = [bool]$PsCut }
}

$results = [ordered]@{}
function Invoke-Scenario {
    param([string]$Name, [scriptblock]$Run)
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $returned = $null; $failure = $null
    try { $returned = & $Run } catch { $failure = $_.Exception.Message + ' @ ' + $_.ScriptStackTrace }
    $results[$Name] = [ordered]@{
        signals = @($global:World.signals); sent = (@($global:World.signals | ForEach-Object { $_.signal }) -join ' ')
        left = @($global:World.table | ForEach-Object { $_.name }); returned = $returned; error = $failure; seconds = $watch.Elapsed.TotalSeconds
    }
}

$receipt = [pscustomobject]@{
    runtime_id = 'macos-process-group-runtime'; platform = 'macos'; containment_kind = 'process-group'
    containment_id = [string]$leader; process_id = $leader; process_started_at = $started.ToString('o')
}
$port = New-ReviewMacOSRuntimePort -TerminationGraceSeconds 1
$recover = { & $port.recover $receipt }

# --- macOS, recovery of an interrupted review ----------------------------------------------------------------------
New-World -Table @((New-FakeProcess -Id 900002 -Group $leader -Name 'stranger' -Start $later))
Invoke-Scenario 'recover-leader-gone-group-not-empty' $recover

New-World -Table @()
Invoke-Scenario 'recover-leader-gone-group-empty' $recover

New-World -Table @((New-FakeProcess -Id $leader -Group $leader -Name 'stranger' -Start $later), (New-FakeProcess -Id 900003 -Group $leader -Name 'strangers-child' -Start $later.AddSeconds(5)))
Invoke-Scenario 'recover-number-held-by-another' $recover

New-World -Table @((New-FakeProcess -Id $leader -Group $leader -Name 'reviewer-host' -Start $started.AddMilliseconds(30)))
Invoke-Scenario 'recover-start-differs-a-little' $recover

New-World -Table @((New-FakeProcess -Id $leader -Group $leader -Name 'reviewer-host' -Start $started -Unreadable $true))
Invoke-Scenario 'recover-start-unreadable' $recover

New-World -Table @((New-FakeProcess -Id 900002 -Group $leader -Name 'stranger' -Start $later)) -PsFails
Invoke-Scenario 'recover-group-unreadable' $recover

New-World -Table @((New-FakeProcess -Id $leader -Group $leader -Name 'reviewer-host' -Start $started), (New-FakeProcess -Id 900002 -Group $leader -Name 'reviewer' -Start $started.AddSeconds(2) -Dies $false), (New-FakeProcess -Id 900009 -Group 900009 -Name 'bystander' -Start $later))
Invoke-Scenario 'recover-leader-alive' $recover

# The leader is seen running and in its group; before the stop looks, it has ended and a stranger has the number.
New-World -Table @((New-FakeProcess -Id $leader -Group $leader -Name 'reviewer-host' -Start $started)) -OnLook {
    param($look)
    if ($look -eq 2) { $global:World.table.Clear(); $global:World.table.Add((New-FakeProcess -Id 900002 -Group 900001 -Name 'stranger' -Start ([datetime]::UtcNow))) }
}
Invoke-Scenario 'recover-leader-ends-before-the-stop' $recover

# Another process has the leader's number, and the list shows it in a group of its own: our group has ended.
New-World -Table @((New-FakeProcess -Id $leader -Group 900777 -Name 'stranger' -Start $later))
Invoke-Scenario 'recover-number-held-and-group-empty' $recover

New-World -Table @((New-FakeProcess -Id $leader -Group 900777 -Name 'stranger' -Start $later -Unlisted $true))
Invoke-Scenario 'recover-number-held-but-not-listed' $recover

# The leader itself, running with the recorded start time, but the list does not show it in its group: a contradiction.
New-World -Table @((New-FakeProcess -Id $leader -Group 900777 -Name 'reviewer-host' -Start $started))
Invoke-Scenario 'recover-leader-alive-but-group-empty' $recover

# An answer without our own process is no list, whatever its exit code says.
New-World -Table @((New-FakeProcess -Id 900002 -Group $leader -Name 'reviewer' -Start $later)) -PsBlank
Invoke-Scenario 'recover-blank-list' $recover

New-World -Table @((New-FakeProcess -Id 900002 -Group $leader -Name 'reviewer' -Start $later)) -PsCut
Invoke-Scenario 'recover-list-cut-short' $recover

New-World -Table @((New-FakeProcess -Id $leader -Group $leader -Name 'reviewer-host' -Start $started -Dies $false)) -AfterTerm { $global:World.ps_blank = $true }
Invoke-Scenario 'recover-blank-list-after-term' $recover

# The review's processes end when asked, and a stranger has the number before the next look.
New-World -Table @((New-FakeProcess -Id $leader -Group $leader -Name 'reviewer-host' -Start $started)) -AfterTerm { $global:World.table.Add((New-FakeProcess -Id 900002 -Group 900001 -Name 'stranger' -Start ([datetime]::UtcNow))) }
Invoke-Scenario 'recover-number-goes-to-a-stranger-after-term' $recover

# --- macOS, every stop: what happens between TERM and KILL ----------------------------------------------------------
# E194: a running review's descriptor carries what was seen of its group while the host led it: the host itself, and the
# reviewer, seen in the last look.
function New-Descriptor {
    [pscustomobject]@{
        pgid = $leader; mode = 'process-group'; leader = [pscustomobject]@{ pid = $leader; started_at = $started }
        known_members = @([pscustomobject]@{ pid = $leader; started_at = $started }, [pscustomobject]@{ pid = 900002; started_at = $started.AddSeconds(2) })
        journal = [System.Collections.Generic.List[object]]::new()
    }
}
$ours = { param([bool]$Dies = $true) New-FakeProcess -Id 900002 -Group $leader -Name 'reviewer' -Start $started.AddSeconds(2) -Dies $Dies }
$strangerArrives = { $global:World.table.Add((New-FakeProcess -Id 900050 -Group 900001 -Name 'stranger' -Start ([datetime]::UtcNow))) }

New-World -Table @((& $ours))
Invoke-Scenario 'stop-group-ends-on-term' { Stop-ReviewMacProcessGroup -Descriptor (New-Descriptor) -GraceSeconds 5 }

New-World -Table @((& $ours)) -AfterTerm $strangerArrives
Invoke-Scenario 'stop-number-goes-to-a-stranger' { Stop-ReviewMacProcessGroup -Descriptor (New-Descriptor) -GraceSeconds 1 }

# The stranger also has the number of a process of ours that just ended.
New-World -Table @((& $ours)) -AfterTerm { $global:World.table.Add((New-FakeProcess -Id 900002 -Group 900001 -Name 'stranger' -Start ([datetime]::UtcNow))) }
Invoke-Scenario 'stop-stranger-has-a-members-number' { Stop-ReviewMacProcessGroup -Descriptor (New-Descriptor) -GraceSeconds 1 }

New-World -Table @((& $ours $false))
Invoke-Scenario 'stop-member-ignores-term' { Stop-ReviewMacProcessGroup -Descriptor (New-Descriptor) -GraceSeconds 1 }

New-World -Table @((& $ours $false))
Invoke-Scenario 'stop-member-ignores-term-no-grace' { Stop-ReviewMacProcessGroup -Descriptor (New-Descriptor) -GraceSeconds 0 }

New-World -Table @((& $ours $false)) -PsFails
Invoke-Scenario 'stop-list-unreadable' { Stop-ReviewMacProcessGroup -Descriptor (New-Descriptor) -GraceSeconds 0 }

New-World -Table @((& $ours $false)) -AfterTerm { $global:World.ps_fails = -1 }
Invoke-Scenario 'stop-list-unreadable-after-term' { Stop-ReviewMacProcessGroup -Descriptor (New-Descriptor) -GraceSeconds 1 }

New-World -Table @((& $ours $false)) -PsFailsFirst 2
Invoke-Scenario 'stop-list-readable-at-the-third-try' { Stop-ReviewMacProcessGroup -Descriptor (New-Descriptor) -GraceSeconds 0 }

# After TERM: a child is born (look 1 after it), then the only process of the first look ends (look 2). The child is ours.
$script:lookAtTerm = 0
New-World -Table @((& $ours $false)) -AfterTerm { $script:lookAtTerm = $global:World.looks } -OnLook {
    param($look)
    if (-not $script:lookAtTerm) { return }
    if ($look -eq $script:lookAtTerm + 1) { $global:World.table.Add((New-FakeProcess -Id 900004 -Group 900001 -Name 'late-child' -Start ([datetime]::UtcNow) -Dies $false)) }
    if ($look -eq $script:lookAtTerm + 2) { $null = $global:World.table.Remove(($global:World.table | Where-Object { $_.name -eq 'reviewer' })) }
}
Invoke-Scenario 'stop-child-born-during-the-wait' { Stop-ReviewMacProcessGroup -Descriptor (New-Descriptor) -GraceSeconds 1 }

# The run's own clean-up can ask twice: once at the end, once more when a later step failed.
New-World -Table @((& $ours)) -AfterTerm $strangerArrives
Invoke-Scenario 'stop-twice-number-goes-to-a-stranger' { $d = New-Descriptor; Stop-ReviewMacProcessGroup -Descriptor $d -GraceSeconds 0; Stop-ReviewMacProcessGroup -Descriptor $d -GraceSeconds 0 }

# --- macOS, E194: the run's own stop, after its host has ended and been reaped -------------------------------------------
# Everything the review started has ended, and a stranger's new group now has the number. Nobody the run saw is in it.
$strangerGroup = { @((New-FakeProcess -Id $leader -Group $leader -Name 'stranger' -Start $later), (New-FakeProcess -Id 900060 -Group $leader -Name 'strangers-child' -Start $later.AddSeconds(1))) }
New-World -Table (& $strangerGroup)
Invoke-Scenario 'stop-group-recycled-after-the-host-ended' { $d = New-Descriptor; $s = Stop-ReviewMacProcessGroup -Descriptor $d -GraceSeconds 1; [pscustomobject]@{ reason = $s.reason; journal = @($d.journal) } }

# The same, with a group that keeps the review's processes too young to have been seen: the descriptor proves nothing.
New-World -Table @((New-FakeProcess -Id 900061 -Group $leader -Name 'unknown' -Start $later))
Invoke-Scenario 'stop-no-member-was-seen' { $d = New-Descriptor; $s = Stop-ReviewMacProcessGroup -Descriptor $d -GraceSeconds 0; [pscustomobject]@{ reason = $s.reason; journal = @($d.journal) } }

# A descriptor that carries no look at all proves nothing either.
New-World -Table @((& $ours $false))
Invoke-Scenario 'stop-descriptor-without-a-look' { $d = [pscustomobject]@{ pgid = $leader; mode = 'process-group'; journal = [System.Collections.Generic.List[object]]::new() }; $s = Stop-ReviewMacProcessGroup -Descriptor $d -GraceSeconds 0; [pscustomobject]@{ reason = $s.reason; journal = @($d.journal) } }

# --- macOS, E194: what the run keeps seeing while its host leads the group ----------------------------------------------
# The host leads, and a child of the reviewer was born after the first look: the next look counts it.
New-World -Table @((New-FakeProcess -Id $leader -Group $leader -Name 'reviewer-host' -Start $started), (& $ours), (New-FakeProcess -Id 900070 -Group $leader -Name 'late-child' -Start $started.AddMinutes(5)))
Invoke-Scenario 'look-while-the-host-leads' { $d = New-Descriptor; Update-ReviewMacProcessGroupKnownMembers -Descriptor $d; @($d.known_members | ForEach-Object { [int]$_.pid } | Sort-Object) }

# The host has ended and a stranger has the number: the look proves nothing, so what was seen before stays.
New-World -Table (& $strangerGroup)
Invoke-Scenario 'look-after-the-host-ended' { $d = New-Descriptor; Update-ReviewMacProcessGroupKnownMembers -Descriptor $d; @($d.known_members | ForEach-Object { [int]$_.pid } | Sort-Object) }

# The host's last word: the processes it saw in its group, after it asked them to end, while it still led the group.
New-World -Table @((New-FakeProcess -Id 900080 -Group $leader -Name 'stubborn' -Start $started.AddMinutes(7) -Dies $false))
Invoke-Scenario 'host-reports-a-stubborn-member' {
    $d = New-Descriptor
    Update-ReviewMacProcessGroupKnownMembers -Descriptor $d -HostReport ([pscustomobject]@{ members = @([pscustomobject]@{ pid = 900080; started_at = $started.AddMinutes(7).ToString('o') }) })
    $s = Stop-ReviewMacProcessGroup -Descriptor $d -GraceSeconds 0
    [pscustomobject]@{ reason = $s.reason; known = @($d.known_members | ForEach-Object { [int]$_.pid }) }
}

# The host said its group was empty when it ended; whoever is in a group with that number now is not the review's.
New-World -Table (& $strangerGroup)
Invoke-Scenario 'host-reports-an-empty-group' {
    $d = New-Descriptor
    Update-ReviewMacProcessGroupKnownMembers -Descriptor $d -HostReport ([pscustomobject]@{ members = @() })
    $s = Stop-ReviewMacProcessGroup -Descriptor $d -GraceSeconds 0
    [pscustomobject]@{ reason = $s.reason; known = @($d.known_members | ForEach-Object { [int]$_.pid }) }
}

# --- the shared path: the caller says whether its own run started the process ---------------------------------------
$ownRun = @{}
if ((Microsoft.PowerShell.Core\Get-Command Stop-SpecrewProcessContainment).Parameters.ContainsKey('StartedByThisRun')) { $ownRun = @{ StartedByThisRun = $true } }
function New-Containment { [pscustomobject]@{ mode = 'pgid'; child_pid = $leader; child_pgid = $leader; job_handle = $null; child_started_at = $started } }
$stranger = { New-FakeProcess -Id 900002 -Group $leader -Name 'stranger' -Start $later }

$journal = [System.Collections.Generic.List[object]]::new()
New-World -Table @((& $stranger))
Invoke-Scenario 'shared-stop-from-a-record-leader-gone' { Stop-SpecrewProcessContainment -Containment (New-Containment) -GraceSeconds 0 -Journal $journal; , @($journal) }

New-World -Table @((& $stranger))
Invoke-Scenario 'shared-close-from-a-record-leader-gone' { Close-SpecrewProcessContainment -Containment (New-Containment) }

# A record is data that anyone may have written; a field in it cannot say that this run started the process.
New-World -Table @((& $stranger))
Invoke-Scenario 'shared-record-claims-own-run' {
    foreach ($name in @('StartedByThisRun', 'started_by_this_run')) {
        $record = New-Containment; $record | Add-Member -NotePropertyName $name -NotePropertyValue $true
        Stop-SpecrewProcessContainment -Containment $record -GraceSeconds 0; Close-SpecrewProcessContainment -Containment $record
    }
}

New-World -Table @((& $ours $false))
Invoke-Scenario 'shared-own-stop-leader-gone' { Stop-SpecrewProcessContainment -Containment (New-Containment) -GraceSeconds 0 @ownRun }

New-World -Table @((& $ours $false))
Invoke-Scenario 'shared-own-close-leader-gone' { Close-SpecrewProcessContainment -Containment (New-Containment) @ownRun }

New-World -Table @((New-FakeProcess -Id $leader -Group $leader -Name 'reviewer-host' -Start $started), (& $ours $false))
Invoke-Scenario 'shared-stop-from-a-record-leader-alive' { Stop-SpecrewProcessContainment -Containment (New-Containment) -GraceSeconds 1 }

New-World -Table @((New-FakeProcess -Id $leader -Group $leader -Name 'reviewer-host' -Start $started), (& $ours)) -AfterTerm $strangerArrives
Invoke-Scenario 'shared-own-stop-number-goes-to-a-stranger' { Stop-SpecrewProcessContainment -Containment (New-Containment) -GraceSeconds 1 @ownRun }

# The caller always closes after it stopped (its finally block).
New-World -Table @((New-FakeProcess -Id $leader -Group $leader -Name 'reviewer-host' -Start $started), (& $ours)) -AfterTerm $strangerArrives
Invoke-Scenario 'shared-own-stop-then-close-number-goes-to-a-stranger' { $c = New-Containment; Stop-SpecrewProcessContainment -Containment $c -GraceSeconds 0 @ownRun; Close-SpecrewProcessContainment -Containment $c @ownRun }

# The list cannot be read: nothing is signalled, and it is written down.
$journal = [System.Collections.Generic.List[object]]::new()
New-World -Table @((& $ours $false)) -PsFails
Invoke-Scenario 'shared-own-stop-list-unreadable' { Stop-SpecrewProcessContainment -Containment (New-Containment) -GraceSeconds 0 -Journal $journal @ownRun; , @($journal) }

$journal = [System.Collections.Generic.List[object]]::new()
New-World -Table @((& $ours $false)) -PsFails
Invoke-Scenario 'shared-own-close-list-unreadable' { Close-SpecrewProcessContainment -Containment (New-Containment) -Journal $journal @ownRun; , @($journal) }

$journal = [System.Collections.Generic.List[object]]::new()
New-World -Table @((& $stranger)) -PsFails
Invoke-Scenario 'shared-stop-from-a-record-list-unreadable' { Stop-SpecrewProcessContainment -Containment (New-Containment) -GraceSeconds 0 -Journal $journal; , @($journal) }

New-World -Table @((& $ours $false)) -PsFailsFirst 2
Invoke-Scenario 'shared-own-close-list-readable-at-the-third-try' { Close-SpecrewProcessContainment -Containment (New-Containment) @ownRun }

# E196: the leader's number is held by a process whose start time cannot be read (macOS proc_pidinfo on another user's
# process). That is not "our leader has ended": the run's own stop and close must not close the group by its number.
$unreadableHolder = { New-FakeProcess -Id $leader -Group $leader -Name 'unreadable-holder' -Start $later -Unreadable $true }
$journal = [System.Collections.Generic.List[object]]::new()
New-World -Table @((& $unreadableHolder))
Invoke-Scenario 'shared-own-stop-leader-number-unreadable' { Stop-SpecrewProcessContainment -Containment (New-Containment) -GraceSeconds 0 -Journal $journal @ownRun; , @($journal) }

$journal = [System.Collections.Generic.List[object]]::new()
New-World -Table @((& $unreadableHolder))
Invoke-Scenario 'shared-own-close-leader-number-unreadable' { Close-SpecrewProcessContainment -Containment (New-Containment) -Journal $journal @ownRun; , @($journal) }

$global:World = $null
'E116-RESULTS ' + ($results | ConvertTo-Json -Depth 8 -Compress)
