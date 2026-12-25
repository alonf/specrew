$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

if (-not (Get-Command -Name 'New-ReviewPosixRuntimePort' -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'review-posix-runtime-common.ps1')
}

function Initialize-ReviewMacSignalType {
    if ('SpecrewReviewMacSignalNative' -as [type]) { return }
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class SpecrewReviewMacSignalNative
{
    [DllImport("libc", SetLastError = true)]
    public static extern int killpg(int pgrp, int sig);
}
'@
}

function Get-ReviewMacProcessGroupPids {
    param([Parameter(Mandatory)][int]$ProcessGroupId)
    if ($ProcessGroupId -lt 1) { return [pscustomobject]@{ ok = $false; pids = @() } }
    $table = Get-SpecrewProcessGroupTable
    return [pscustomobject]@{ ok = [bool]$table.ok; pids = @($table.rows | Where-Object { [int]$_.pgid -eq $ProcessGroupId } | ForEach-Object { [int]$_.pid } | Select-Object -Unique) }
}

function Wait-ReviewMacProcessGroupEmpty {
    param([Parameter(Mandatory)]$Descriptor, [ValidateRange(100, 30000)][int]$TimeoutMilliseconds = 5000)
    $watch = [Diagnostics.Stopwatch]::StartNew()
    while ($watch.ElapsedMilliseconds -lt $TimeoutMilliseconds) {
        $observed = Get-ReviewMacProcessGroupPids -ProcessGroupId ([int]$Descriptor.pgid)
        if (-not $observed.ok) { return $false }
        if (@($observed.pids).Count -eq 0) { return $true }
        [Threading.Thread]::Sleep(25)
    }
    return $false
}

function Stop-ReviewMacProcessGroup {
    # E116: TERM, then KILL only while the group is still provably the same one (Stop-SpecrewProcessGroup).
    # -Leader: the recorded process, seen running (a recovery from a stored record).
    # E194: without -Leader, this is the run's own stop, which comes after its host (the leader) has ended and been reaped,
    # so the number is free. The group is the review's only when a process in the descriptor's known_members (seen in the
    # group while the host led it) is in it now, with its start time; otherwise nothing is sent, and each process left
    # alone is written to the descriptor's journal. Missed, never misdirected: a process the run never saw is left alone.
    # Returns what the stop saw; $null when an earlier stop already dealt with this group.
    param([Parameter(Mandatory)]$Descriptor, [ValidateRange(0, 10)][int]$GraceSeconds = 5, [AllowNull()]$Leader)
    $pgid = [int]$Descriptor.pgid
    if ($pgid -lt 1 -or (Test-SpecrewGroupHandled -Descriptor $Descriptor)) { return }
    Initialize-ReviewMacSignalType
    $send = { param($group, $signal) try { $null = [SpecrewReviewMacSignalNative]::killpg($group, $(if ($signal -eq 'KILL') { 9 } else { 15 })) } catch { $null = $_ } }
    if ($null -ne $Leader) {
        $stopped = Stop-SpecrewProcessGroup -ProcessGroupId $pgid -GraceSeconds $GraceSeconds -SendSignal $send -Leader $Leader
    }
    else {
        $known = @(if ($null -ne $Descriptor.PSObject.Properties['known_members']) { @($Descriptor.known_members) | Where-Object { $null -ne $_ } })
        $stopped = Stop-SpecrewProcessGroup -ProcessGroupId $pgid -GraceSeconds $GraceSeconds -SendSignal $send -KnownMembers $known
    }
    if (-not $stopped.asked -and $stopped.reason -ceq 'group-not-provable' -and $null -ne $Descriptor.PSObject.Properties['journal'] -and $Descriptor.journal -is [System.Collections.IList]) {
        Write-SpecrewGroupSparedRecord -Look $stopped.look -ProcessGroupId $pgid -Reason 'group-not-provable' -Journal $Descriptor.journal
    }
    if ($stopped.reason -ne 'list-unreadable') { Set-SpecrewGroupHandled -Descriptor $Descriptor }
    return $stopped
}

function Update-ReviewMacProcessGroupKnownMembers {
    # E194: what the run knows of its group, for its own stop. -HostReport is the host's last word, written while it still
    # led the group, after it asked the group to end: the processes it saw in it then, which replace what was known (an
    # empty list means the group had ended). Without it, a new look counts only while the descriptor's leader (the host,
    # with its start time) is in it, which proves that every process in that look is the review's. Never throws.
    param([Parameter(Mandatory)]$Descriptor, [AllowNull()]$HostReport)
    try {
        $leader = if ($null -ne $Descriptor.PSObject.Properties['leader']) { $Descriptor.leader } else { $null }
        $keep = {
            param($items)
            @(foreach ($m in @($items)) {
                    if ($null -eq $m) { continue }
                    $at = ConvertTo-SpecrewUtcTime -Value $m.started_at
                    [int]$id = 0
                    if ($null -eq $at -or -not [int]::TryParse([string]$m.pid, [ref]$id) -or $id -lt 1) { continue }
                    if ($null -ne $leader -and $id -eq [int]$leader.pid) { continue }
                    [pscustomobject]@{ pid = $id; started_at = $at }
                })
        }
        if ($null -ne $HostReport) {
            if ($null -eq $HostReport.PSObject.Properties['members']) { return }
            $Descriptor | Add-Member -NotePropertyName 'known_members' -NotePropertyValue @(& $keep $HostReport.members) -Force
            return
        }
        if ($null -eq $leader) { return }
        $look = Get-SpecrewProcessGroupMembers -ProcessGroupId ([int]$Descriptor.pgid)
        if (-not $look.ok -or -not (Test-SpecrewProcessGroupUnbroken -Before @($leader) -Now $look.members)) { return }
        $Descriptor | Add-Member -NotePropertyName 'known_members' -NotePropertyValue @(@($leader) + @(& $keep $look.members)) -Force
    }
    catch { $null = $_ }
}

function Get-ReviewMacRecoveryMessage {
    # What the person reads when an interrupted review cannot be closed yet. Names and numbers only: no command to end a
    # process is offered, because none was tested on a Mac. -Asked: the review's processes were already asked to end.
    param([ValidateSet('unproven', 'unreadable', 'still-running')][string]$Kind, [AllowEmptyCollection()][object[]]$Members = @(), [bool]$Asked)
    $names = @(foreach ($m in @($Members)) {
            $name = if ([string]::IsNullOrWhiteSpace([string]$m.image)) { '(name unknown)' } else { [string]$m.image }
            $since = ''
            if ($null -ne $m.started_at) {
                $local = ([datetime]$m.started_at).ToLocalTime()
                $since = ' (since {0})' -f $local.ToString($(if ($local.Date -eq [datetime]::Today) { 'HH:mm' } else { 'd MMM HH:mm' }), [Globalization.CultureInfo]::InvariantCulture)
            }
            '{0} {1}{2}' -f $m.pid, $name, $since
        }) -join ', '
    $round = 'This command used no review round. The interrupted round stays reserved until it is closed.'
    $done = if ($Asked) { 'Before that, Specrew asked the review''s processes to end.' } else { 'Nothing was changed.' }
    switch ($Kind) {
        'unproven' {
            return ('The interrupted review cannot be closed yet. These processes may belong to it, but Specrew cannot prove it, so it did not stop them: {0}. If they are left over from the review, close them, then run this command again. If they belong to another program, leave them: the review can be closed after they have ended. {1} {2}' -f $names, $done, $round)
        }
        'still-running' {
            return ('The interrupted review cannot be closed yet. Specrew asked its processes to end, but these are still running: {0}. Run this command again in a moment. {1}' -f $names, $round)
        }
        default {
            if ($Asked) { return ('The interrupted review cannot be closed yet. Specrew asked its processes to end, but could not read which of them are still running. Run this command again. {0}' -f $round) }
            return ('The interrupted review cannot be closed yet. Specrew could not read which of its processes are still running, so it did not stop anything. Run this command again. {0} {1}' -f $done, $round)
        }
    }
}

function Test-ReviewMacProcessGroupIdentity {
    param([Parameter(Mandatory)]$Descriptor, [Parameter(Mandatory)]$Ready, [Parameter(Mandatory)][int]$ProcessId)
    return ([int]$Descriptor.pgid -eq $ProcessId -and [int]$Ready.containment_id -eq $ProcessId)
}

function Test-ReviewMacProcessGroupLiveMembership {
    param([Parameter(Mandatory)]$Descriptor, [Parameter(Mandatory)]$Ready, [Parameter(Mandatory)][int]$ProcessId)
    $observed = Get-SpecrewProcessGroupId -TargetPid $ProcessId
    return $null -ne $observed -and [int]$observed -eq $ProcessId
}

function Test-ReviewMacProcessGroupMembership {
    param([Parameter(Mandatory)]$Descriptor, [Parameter(Mandatory)]$Ready, [Parameter(Mandatory)][int]$ProcessId)
    if (-not (Test-ReviewMacProcessGroupIdentity -Descriptor $Descriptor -Ready $Ready -ProcessId $ProcessId)) { return $false }
    return Test-ReviewMacProcessGroupLiveMembership -Descriptor $Descriptor -Ready $Ready -ProcessId $ProcessId
}

function Wait-ReviewMacProcessGroupMembership {
    param(
        [Parameter(Mandatory)]$Descriptor,
        [Parameter(Mandatory)]$Ready,
        [Parameter(Mandatory)][int]$ProcessId,
        [ValidateRange(25, 5000)][int]$TimeoutMilliseconds = 1000,
        [ValidateRange(1, 100)][int]$PollMilliseconds = 25,
        [scriptblock]$MembershipProbe
    )
    if (-not (Test-ReviewMacProcessGroupIdentity -Descriptor $Descriptor -Ready $Ready -ProcessId $ProcessId)) { return $false }
    if (-not $MembershipProbe) { $MembershipProbe = ${function:Test-ReviewMacProcessGroupLiveMembership} }
    $watch = [Diagnostics.Stopwatch]::StartNew()
    do {
        if (& $MembershipProbe -Descriptor $Descriptor -Ready $Ready -ProcessId $ProcessId) { return $true }
        [Threading.Thread]::Sleep($PollMilliseconds)
    } while ($watch.ElapsedMilliseconds -lt $TimeoutMilliseconds)
    return $false
}

function Test-ReviewMacProcessGroupAvailability {
    if (-not $IsMacOS) { return [pscustomobject]@{ ok = $false; reason = 'macos-process-group-wrong-platform' } }
    foreach ($name in @('ps')) {
        if ($null -eq (Get-Command -Name $name -CommandType Application -ErrorAction SilentlyContinue)) {
            return [pscustomobject]@{ ok = $false; reason = "macos-process-group-command-missing:$name" }
        }
    }
    $process = $null; $readyPath = Join-Path ([IO.Path]::GetTempPath()) ('specrew-macos-pgid-probe-' + [guid]::NewGuid().ToString('N') + '.json')
    try {
        $startInfo = [Diagnostics.ProcessStartInfo]::new(); $startInfo.FileName = [IO.Path]::GetFullPath((Get-Process -Id $PID).Path)
        foreach ($argument in @('-NoProfile', '-File', (Join-Path $PSScriptRoot 'review-posix-process-host.ps1'), '-Mode', 'process-group', '-ReadyPath', $readyPath)) { [void]$startInfo.ArgumentList.Add($argument) }
        $startInfo.UseShellExecute = $false; $startInfo.CreateNoWindow = $true
        $startInfo.RedirectStandardInput = $true; $startInfo.RedirectStandardOutput = $true; $startInfo.RedirectStandardError = $true
        $process = [Diagnostics.Process]::new(); $process.StartInfo = $startInfo
        if (-not $process.Start()) { throw 'macos-process-group-probe-start-failed' }
        $stdoutDrain = $process.StandardOutput.BaseStream.CopyToAsync([IO.Stream]::Null); $stderrDrain = $process.StandardError.BaseStream.CopyToAsync([IO.Stream]::Null)
        $ready = Wait-ReviewPosixReadyFile -Path $readyPath -ExpectedMode process-group -TimeoutMilliseconds $script:ReviewPosixContainmentHandshakeTimeoutMilliseconds
        $descriptor = [pscustomobject]@{ pgid = $process.Id; mode = 'process-group' }
        if ($null -eq $ready -or -not (Wait-ReviewMacProcessGroupMembership -Descriptor $descriptor -Ready $ready -ProcessId $process.Id)) { throw 'macos-process-group-probe-membership-failed' }
        $process.StandardInput.Close(); [void]$process.WaitForExit(5000)
        [void]$stdoutDrain.Wait(5000); [void]$stderrDrain.Wait(5000)
        if (-not (Wait-ReviewMacProcessGroupEmpty -Descriptor $descriptor -TimeoutMilliseconds 5000)) { throw 'macos-process-group-probe-cleanup-failed' }
        return [pscustomobject]@{ ok = $true; reason = 'macos-process-group-ready' }
    }
    catch { return [pscustomobject]@{ ok = $false; reason = ('macos-process-group-unavailable:' + $_.Exception.Message) } }
    finally {
        if ($null -ne $process) {
            try { if (-not $process.HasExited) { $process.Kill($true); [void]$process.WaitForExit(5000) } } catch { $null = $_ }
            try { $process.Dispose() } catch { $null = $_ }
        }
        try { Remove-Item -LiteralPath $readyPath -Force -ErrorAction SilentlyContinue } catch { $null = $_ }
    }
}

function New-ReviewMacOSRuntimePort {
    [CmdletBinding()]
    param(
        [ValidateRange(1, 7200)][int]$TimeoutSeconds = 900,
        [ValidateRange(0, 10)][int]$TerminationGraceSeconds = 5,
        [scriptblock]$CapabilityProbe
    )
    $membershipCommand = ${function:Wait-ReviewMacProcessGroupMembership}
    $stopCommand = ${function:Stop-ReviewMacProcessGroup}
    $waitCommand = ${function:Wait-ReviewMacProcessGroupEmpty}
    $getMembersCommand = ${function:Get-SpecrewProcessGroupMembers}
    $messageCommand = ${function:Get-ReviewMacRecoveryMessage}
    $updateKnownCommand = ${function:Update-ReviewMacProcessGroupKnownMembers}
    $startTimeCommand = ${function:Get-SpecrewProcessStartTime}
    if (-not $CapabilityProbe) { $CapabilityProbe = ${function:Test-ReviewMacProcessGroupAvailability} }
    # E194: the descriptor keeps the host's identity and the processes seen in its group while it led it, for the stop.
    $setup = { param($invocation) [pscustomobject]@{ pgid = 0; mode = 'process-group'; leader = $null; known_members = @(); journal = [System.Collections.Generic.List[object]]::new() } }
    $verify = {
        param($descriptor, $ready, $processId)
        $descriptor.pgid = $processId
        if (-not (& $membershipCommand -Descriptor $descriptor -Ready $ready -ProcessId $processId)) { return $false }
        $identity = & $startTimeCommand -ProcessId $processId
        if ($null -eq $identity -or $null -eq $identity.started_at) { return $false }
        $descriptor.leader = [pscustomobject]@{ pid = $processId; started_at = $identity.started_at }
        $descriptor.known_members = @($descriptor.leader)
        & $updateKnownCommand -Descriptor $descriptor
        return $true
    }.GetNewClosure()
    $refresh = { param($descriptor, $hostReport) & $updateKnownCommand -Descriptor $descriptor -HostReport $hostReport }.GetNewClosure()
    $stop = { param($descriptor, $grace) $null = & $stopCommand -Descriptor $descriptor -GraceSeconds $grace }.GetNewClosure()
    $wait = { param($descriptor, $timeout) & $waitCommand -Descriptor $descriptor -TimeoutMilliseconds $timeout }.GetNewClosure()
    $cleanup = { param($descriptor) & $waitCommand -Descriptor $descriptor -TimeoutMilliseconds 1000 }.GetNewClosure()
    $recover = {
        param($receipt)
        if ($null -eq $receipt -or [string]$receipt.runtime_id -cne 'macos-process-group-runtime' -or [string]$receipt.platform -cne 'macos' -or [string]$receipt.containment_kind -cne 'process-group') {
            return [pscustomobject]@{ termination_verified = $false; containment = 'unknown'; process_tree_live = $null; failure_reason = 'macos-recovery-receipt-mismatch' }
        }
        try {
            $pgid = 0
            if (-not [int]::TryParse([string]$receipt.containment_id, [ref]$pgid) -or $pgid -lt 1 -or $pgid -ne [int]$receipt.process_id) {
                return [pscustomobject]@{ termination_verified = $false; containment = 'unknown'; process_tree_live = $null; failure_reason = 'macos-recovery-process-group-invalid' }
            }
            # E116: this works from a stored record, so a group is signalled only behind its leader: running, with the
            # recorded start time. A leader that is gone proves nothing about a group with its number, and a process
            # that has the number with another start time is left alone too; both are named to the person instead.
            $blocked = {
                param($reason, $kind, $members, $asked = $false)
                [pscustomobject]@{ termination_verified = $false; containment = 'unknown'; process_tree_live = $null; failure_reason = $reason; message = (& $messageCommand -Kind $kind -Members @($members) -Asked $asked) }
            }
            $leader = $null; $doubt = 'macos-recovery-leader-gone'
            $root = Get-Process -Id ([int]$receipt.process_id) -ErrorAction SilentlyContinue
            if ($null -ne $root) {
                $start = try { $root.StartTime.ToUniversalTime() } catch { $null }
                $expectedStart = try { ([DateTimeOffset]$receipt.process_started_at).UtcDateTime } catch { $null }
                $holder = [pscustomobject]@{ pid = $pgid; image = [string]$root.ProcessName; started_at = $start }
                if ($null -eq $start -or $null -eq $expectedStart) { $doubt = 'macos-recovery-process-identity-unreadable' }
                elseif ($start.Ticks -ne $expectedStart.Ticks) { $doubt = 'macos-recovery-process-identity-reused' }
                else { $leader = $holder }
            }
            $observed = & $getMembersCommand -ProcessGroupId $pgid
            if (-not $observed.ok) { return (& $blocked 'macos-recovery-process-group-unreadable' 'unreadable' @()) }
            $empty = @($observed.members).Count -eq 0
            if ($null -ne $root) {
                # The reviewer's first process started its own session, so it cannot leave its group while it lives. When
                # this same list shows the number in another group and nobody in ours, that process is not the leader and
                # our group has ended. A leader that matches the record and is not in its group is a contradiction.
                $elsewhere = @($observed.rows | Where-Object { [int]$_.pid -eq $pgid -and [int]$_.pgid -ne $pgid }).Count -gt 0
                $over = $empty -and $elsewhere -and $doubt -ceq 'macos-recovery-process-identity-reused'
                if ($null -ne $leader -and $empty) { $leader = $null; $doubt = 'macos-recovery-leader-not-in-its-group' }
                if ($null -eq $leader -and -not $over) {
                    $others = @($observed.members | Where-Object { [int]$_.pid -ne $pgid })
                    return (& $blocked $doubt 'unproven' (@($holder) + $others))
                }
            }
            if ($empty) { return [pscustomobject]@{ termination_verified = $true; containment = 'verified'; process_tree_live = $false; failure_reason = $null } }
            if ($null -eq $leader) { return (& $blocked $doubt 'unproven' $observed.members) }
            $descriptor = [pscustomobject]@{ pgid = $pgid; mode = 'process-group' }
            $stopped = & $stopCommand -Descriptor $descriptor -GraceSeconds $TerminationGraceSeconds -Leader $leader
            if ([bool](& $waitCommand -Descriptor $descriptor -TimeoutMilliseconds 5000)) {
                return [pscustomobject]@{ termination_verified = $true; containment = 'verified'; process_tree_live = $false; failure_reason = $null }
            }
            $left = & $getMembersCommand -ProcessGroupId $pgid
            $asked = [bool]$stopped.asked
            if (-not $left.ok) { return (& $blocked 'macos-recovery-process-group-unreadable' 'unreadable' @() $asked) }
            $unproven = $stopped.reason -in @('leader-not-running', 'group-not-provable')
            $result = & $blocked 'macos-recovery-process-group-still-live' $(if ($unproven) { 'unproven' } else { 'still-running' }) $left.members $asked
            $result.process_tree_live = $true
            return $result
        }
        catch {
            return [pscustomobject]@{ termination_verified = $false; containment = 'unknown'; process_tree_live = $null; failure_reason = ('macos-recovery-failed:' + $_.Exception.Message) }
        }
    }.GetNewClosure()
    return New-ReviewPosixRuntimePort -RuntimeId 'macos-process-group-runtime' -Platform macos -Containment process-group -HostMode process-group `
        -TimeoutSeconds $TimeoutSeconds -TerminationGraceSeconds $TerminationGraceSeconds -CapabilityProbe $CapabilityProbe `
        -SetupContainment $setup -VerifyContainment $verify -StopContainment $stop -WaitContainmentEmpty $wait -CleanupContainment $cleanup -RecoverContainment $recover `
        -RefreshContainment $refresh
}
