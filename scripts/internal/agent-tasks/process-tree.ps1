# Cross-platform graceful process-TREE kill, shared by the isolated-task supervisor (the async watchdog)
# AND the inline reviewer spawn (continuous-co-review/worktree-reviewer.ps1) - ONE kill mechanism, not two
# divergent ones (T091/FR-037, "consolidate on the supervisor"). The reviewer (claude -p / codex exec) may
# be a GRANDCHILD of the spawned process, so a single-pid kill orphans it; this snapshots the descendant
# tree and does graceful SIGTERM -> flush window -> SIGKILL so an in-flight finding (R1) can flush first.
Set-StrictMode -Version Latest

# --- E114 (feature 207): identity before every kill ------------------------------------------------
# Windows never updates a process's ParentProcessId when its parent exits, and it gives a freed PID to the
# next process that starts. A parent PID alone therefore names whoever was a parent once, and a bare PID names
# whoever holds the number now: a walk or a kill built on numbers alone reached processes Specrew never started
# (in the field, any program whose launcher had exited - explorer.exe among them - and everything under it).
# Every kill below is decided on identity, the PID AND the start time:
#   - the walk starts only from a root that is running and, when the caller recorded it, started when recorded;
#   - below the root a process counts as a child only if it started after its parent - the rule .NET's own
#     Process.Kill(entireProcessTree) applies (Process.IsParentOf) - which is provable while the parent runs;
#   - a kill opens the process, compares its start time with the one the decision was made on, and kills that
#     same handle, so the number cannot change hands between the check and the kill;
#   - taskkill is never asked for a tree: it builds its own, and nothing proves it checks start times.
# Each kill, and each process spared, is journaled (event, pid, image, start time, reason, root pid, mode) to the
# caller's list and/or JSONL file, so a wrong kill can never again be silent.
# The tolerance only absorbs the different clock resolutions of the readers (CIM microseconds, .NET 100 ns, Linux
# clock ticks); a reused PID belongs to a process that started after the original exited, far outside it.
$script:SpecrewProcessIdentityToleranceMs = 50

function ConvertTo-SpecrewUtcTime {
    param([AllowNull()]$Value)
    if ($null -eq $Value) { return $null }
    if ($Value -is [datetime]) { return $Value.ToUniversalTime() }
    if ($Value -is [DateTimeOffset]) { return $Value.UtcDateTime }
    $text = [string]$Value
    if ([string]::IsNullOrWhiteSpace($text)) { return $null }
    try { return ([DateTimeOffset]::Parse($text, [Globalization.CultureInfo]::InvariantCulture)).UtcDateTime } catch { return $null }
}

function Test-SpecrewProcessStartMatch {
    param([AllowNull()]$Observed, [AllowNull()]$Expected)
    $o = ConvertTo-SpecrewUtcTime -Value $Observed
    $e = ConvertTo-SpecrewUtcTime -Value $Expected
    if ($null -eq $o -or $null -eq $e) { return $false }
    return ([Math]::Abs(($o - $e).TotalMilliseconds) -lt $script:SpecrewProcessIdentityToleranceMs)
}

function Get-SpecrewProcessStartTime {
    # The running process's start time (UTC) and image name; $null when it is not running or cannot be read.
    param([Parameter(Mandatory)][int]$ProcessId)
    $p = $null
    try {
        $p = Get-Process -Id $ProcessId -ErrorAction Stop
        return [pscustomobject]@{ pid = $ProcessId; started_at = $p.StartTime.ToUniversalTime(); image = [string]$p.ProcessName }
    }
    catch { return $null }
    finally { if ($null -ne $p) { $p.Dispose() } }
}

function Test-SpecrewProcessNumberHeld {
    # Whether a running process holds the number at all, whatever can be read about it. Get-SpecrewProcessStartTime
    # gives $null both when no process has the number and when one does but its start time cannot be read (macOS
    # proc_pidinfo on another user's process); a caller that would act on "not running" asks this first (E196).
    param([Parameter(Mandatory)][int]$ProcessId)
    $p = $null
    try { $p = Get-Process -Id $ProcessId -ErrorAction Stop; return ($null -ne $p) }
    catch { return $false }
    finally { if ($null -ne $p) { try { $p.Dispose() } catch { $null = $_ } } }
}

function Write-SpecrewProcessKillRecord {
    # One journal record to the caller's list and/or JSONL file. Never throws: a journal failure cannot change a kill.
    param(
        [AllowNull()][System.Collections.IList]$Journal,
        [AllowNull()][string]$JournalPath,
        [Parameter(Mandatory)][string]$EventName,
        [int]$ProcessId,
        [AllowNull()][string]$Image,
        [AllowNull()]$StartedAt,
        [Parameter(Mandatory)][string]$Reason,
        [int]$RootPid,
        [AllowNull()][string]$Mode
    )
    if ($null -eq $Journal -and [string]::IsNullOrWhiteSpace($JournalPath)) { return }
    $start = ConvertTo-SpecrewUtcTime -Value $StartedAt
    $record = [pscustomobject][ordered]@{
        event      = $EventName
        at         = [datetime]::UtcNow.ToString('o')
        pid        = $ProcessId
        image      = $Image
        started_at = $(if ($null -ne $start) { $start.ToString('o') } else { $null })
        reason     = $Reason
        root_pid   = $RootPid
        mode       = $Mode
    }
    if ($null -ne $Journal) { try { $null = $Journal.Add($record) } catch { $null = $_ } }
    if (-not [string]::IsNullOrWhiteSpace($JournalPath)) {
        try {
            $dir = [IO.Path]::GetDirectoryName($JournalPath)
            if ($dir -and -not [IO.Directory]::Exists($dir)) { $null = [IO.Directory]::CreateDirectory($dir) }
            [IO.File]::AppendAllText($JournalPath, (($record | ConvertTo-Json -Compress) + "`n"), [Text.UTF8Encoding]::new($false))
        }
        catch { $null = $_ }
    }
}

function Get-SpecrewProcessSnapshot {
    # Windows: one Win32_Process enumeration -> @{ pid; ppid; started_at (UTC, $null when unreadable); image }.
    # The one seam the walk reads the process table through.
    $rows = [System.Collections.Generic.List[object]]::new()
    foreach ($p in @(Get-CimInstance Win32_Process -ErrorAction Stop)) {
        $start = $null
        try {
            $created = $p.PSObject.Properties['CreationDate']
            if ($null -ne $created -and $null -ne $created.Value) { $start = ([datetime]$created.Value).ToUniversalTime() }
        }
        catch { $start = $null }
        $name = $p.PSObject.Properties['Name']
        $rows.Add([pscustomobject]@{ pid = [int]$p.ProcessId; ppid = [int]$p.ParentProcessId; started_at = $start; image = $(if ($null -ne $name) { [string]$name.Value } else { $null }) })
    }
    return , ($rows.ToArray())
}

function Get-SpecrewProcessTreeMembers {
    <#
        The root and its real descendants, each with its start time; descendants deepest-first.
        root is $null (and reason says why) when the root is not running, its start cannot be read, or it is not
        the process the caller recorded (-RootStartedAt). A process whose recorded parent PID points into the tree
        but which started before that parent is not a descendant: it is journaled as spared ('parent-pid-reused').
        Unix: `pgrep -P` of a RUNNING parent is exact (the kernel re-parents orphans, so a parent PID never goes
        stale while the parent runs); the root-identity check is what keeps a reused root PID out.
    #>
    param(
        [Parameter(Mandatory)][int]$RootPid,
        [AllowNull()]$RootStartedAt,
        [AllowNull()][System.Collections.IList]$Journal,
        [AllowNull()][string]$JournalPath,
        [string]$Mode = 'walk'
    )
    $result = [pscustomobject]@{ root = $null; descendants = @(); reason = $null }
    if ($IsWindows) {
        $snapshot = $null
        # Assigned, not wrapped in @(): the seam returns its array whole (`return , ...`), and @() would nest it.
        try { $snapshot = Get-SpecrewProcessSnapshot } catch { $result.reason = 'process-snapshot-failed'; return $result }
        $byPid = @{}
        $byParent = @{}
        foreach ($r in $snapshot) {
            $byPid[[int]$r.pid] = $r
            $pp = [int]$r.ppid
            if (-not $byParent.ContainsKey($pp)) { $byParent[$pp] = [System.Collections.Generic.List[object]]::new() }
            $byParent[$pp].Add($r)
        }
        $root = if ($byPid.ContainsKey($RootPid)) { $byPid[$RootPid] } else { $null }
        if ($null -eq $root) { $result.reason = 'root-not-running'; return $result }
        if ($null -eq $root.started_at) { $result.reason = 'root-start-unreadable'; return $result }
        if ($null -ne $RootStartedAt -and -not (Test-SpecrewProcessStartMatch -Observed $root.started_at -Expected $RootStartedAt)) {
            $result.reason = 'identity-mismatch'
            return $result
        }
        $ordered = [System.Collections.Generic.List[object]]::new()
        $seen = [System.Collections.Generic.HashSet[int]]::new()
        $null = $seen.Add($RootPid)
        $frontier = @($root)
        while ($frontier.Count -gt 0) {
            $next = [System.Collections.Generic.List[object]]::new()
            foreach ($parent in $frontier) {
                if (-not $byParent.ContainsKey([int]$parent.pid)) { continue }
                foreach ($child in $byParent[[int]$parent.pid]) {
                    if ($seen.Contains([int]$child.pid)) { continue }
                    if ($null -ne $child.started_at -and $child.started_at -gt $parent.started_at) {
                        $null = $seen.Add([int]$child.pid)
                        $ordered.Add($child)
                        $next.Add($child)
                    }
                    else {
                        $null = $seen.Add([int]$child.pid)
                        Write-SpecrewProcessKillRecord -Journal $Journal -JournalPath $JournalPath -EventName 'process-spared' -ProcessId ([int]$child.pid) `
                            -Image $child.image -StartedAt $child.started_at -Reason 'parent-pid-reused' -RootPid $RootPid -Mode $Mode
                    }
                }
            }
            $frontier = $next.ToArray()
        }
        $ordered.Reverse()
        $result.root = $root
        $result.descendants = $ordered.ToArray()
        return $result
    }

    $rootInfo = Get-SpecrewProcessStartTime -ProcessId $RootPid
    if ($null -eq $rootInfo) { $result.reason = 'root-not-running'; return $result }
    if ($null -ne $RootStartedAt -and -not (Test-SpecrewProcessStartMatch -Observed $rootInfo.started_at -Expected $RootStartedAt)) {
        $result.reason = 'identity-mismatch'
        return $result
    }
    $ordered = [System.Collections.Generic.List[object]]::new()
    $seen = [System.Collections.Generic.HashSet[int]]::new()
    $null = $seen.Add($RootPid)
    $frontier = @($RootPid)
    while ($frontier.Count -gt 0) {
        $next = [System.Collections.Generic.List[int]]::new()
        foreach ($p in $frontier) {
            $kids = @()
            try {
                $raw = & pgrep -P $p 2>$null
                $kids = @($raw | ForEach-Object { $i = 0; if ([int]::TryParse(($_.ToString().Trim()), [ref]$i)) { $i } } | Where-Object { $_ -gt 0 })
            }
            catch { $kids = @() }
            foreach ($k in $kids) {
                if (-not $seen.Add([int]$k)) { continue }
                $info = Get-SpecrewProcessStartTime -ProcessId $k
                if ($null -eq $info) { continue }
                $ordered.Add($info)
                $next.Add([int]$k)
            }
        }
        $frontier = $next.ToArray()
    }
    $ordered.Reverse()
    $result.root = $rootInfo
    $result.descendants = $ordered.ToArray()
    return $result
}

function Get-SpecrewProcessTreeDescendants {
    # The PIDs of the root's real descendants, deepest-first (NOT the root). Empty when the root is not running or
    # is not the process recorded (-RootStartedAt). See Get-SpecrewProcessTreeMembers for the identity rules.
    param(
        [Parameter(Mandatory)][int]$RootPid,
        [AllowNull()]$RootStartedAt,
        [AllowNull()][System.Collections.IList]$Journal,
        [AllowNull()][string]$JournalPath
    )
    $members = Get-SpecrewProcessTreeMembers -RootPid $RootPid -RootStartedAt $RootStartedAt -Journal $Journal -JournalPath $JournalPath
    $ids = [System.Collections.Generic.List[int]]::new()
    foreach ($m in @($members.descendants)) { $ids.Add([int]$m.pid) }
    return , ($ids.ToArray())
}

function Stop-SpecrewVerifiedProcess {
    # Kill ONE process, and only if it is still the process the decision was made on: open it, compare its start
    # time with -ExpectedStartedAt, and kill that same handle (on Windows the handle is opened first and held through
    # the kill, E193). -Graceful asks it to close instead (Windows: `taskkill /PID` without /T or /F, while the handle
    # is held; Unix: SIGTERM). Journals the kill, the spare or the failure. Never throws.
    param(
        [Parameter(Mandatory)][int]$ProcessId,
        [AllowNull()]$ExpectedStartedAt,
        [AllowNull()][string]$Image,
        [Parameter(Mandatory)][string]$Reason,
        [int]$RootPid,
        [AllowNull()][string]$Mode,
        [AllowNull()][System.Collections.IList]$Journal,
        [AllowNull()][string]$JournalPath,
        [switch]$Graceful
    )
    $p = $null
    try {
        try { $p = Get-Process -Id $ProcessId -ErrorAction Stop } catch { return }
        # Feature 207 E193: the handle first, held until this function returns. A Process found by its number holds no
        # handle: reading StartTime opens one and closes it, Kill() opens another by the number, and taskkill acts on the
        # number, so a process that exits between the check and the kill can hand its number to another, which would be
        # killed. Windows does not reuse a number while a handle to the process is open, and once SafeHandle is read .NET
        # answers StartTime and Kill() through it. A process whose handle cannot be opened cannot be proven: it is spared.
        # PowerShell turns an exception in a property getter into $null on member access, so the value is checked, not
        # only the catch (measured: (Get-Process -Id 4).SafeHandle is $null with no error when not elevated).
        if ($IsWindows) {
            $heldHandle = $null
            try { $heldHandle = $p.SafeHandle } catch { $heldHandle = $null }
            if ($null -eq $heldHandle -or ($heldHandle -is [System.Runtime.InteropServices.SafeHandle] -and $heldHandle.IsInvalid)) {
                $spareImage = $Image
                if ([string]::IsNullOrWhiteSpace($spareImage)) { try { $spareImage = [string]$p.ProcessName } catch { $spareImage = $null } }
                Write-SpecrewProcessKillRecord -Journal $Journal -JournalPath $JournalPath -EventName 'process-spared' -ProcessId $ProcessId -Image $spareImage -StartedAt $null -Reason 'handle-unavailable' -RootPid $RootPid -Mode $Mode
                return
            }
        }
        $observed = $null
        try { $observed = $p.StartTime.ToUniversalTime() } catch { $observed = $null }
        $img = $Image
        if ([string]::IsNullOrWhiteSpace($img)) { try { $img = [string]$p.ProcessName } catch { $img = $null } }
        if ($null -eq $ExpectedStartedAt) {
            Write-SpecrewProcessKillRecord -Journal $Journal -JournalPath $JournalPath -EventName 'process-spared' -ProcessId $ProcessId -Image $img -StartedAt $observed -Reason 'identity-unproven' -RootPid $RootPid -Mode $Mode
            return
        }
        if (-not (Test-SpecrewProcessStartMatch -Observed $observed -Expected $ExpectedStartedAt)) {
            Write-SpecrewProcessKillRecord -Journal $Journal -JournalPath $JournalPath -EventName 'process-spared' -ProcessId $ProcessId -Image $img -StartedAt $observed -Reason 'identity-mismatch' -RootPid $RootPid -Mode $Mode
            return
        }
        if ($Graceful) {
            if ($IsWindows) { try { & taskkill /PID $ProcessId 2>&1 | Out-Null } catch { $null = $_ } }
            else {
                $killBin = Get-Command -Name 'kill' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($killBin) { try { & $killBin.Source -TERM $ProcessId 2>$null } catch { $null = $_ } }
            }
            Write-SpecrewProcessKillRecord -Journal $Journal -JournalPath $JournalPath -EventName 'process-close-requested' -ProcessId $ProcessId -Image $img -StartedAt $observed -Reason $Reason -RootPid $RootPid -Mode $Mode
            return
        }
        try {
            $p.Kill()
            Write-SpecrewProcessKillRecord -Journal $Journal -JournalPath $JournalPath -EventName 'process-kill' -ProcessId $ProcessId -Image $img -StartedAt $observed -Reason $Reason -RootPid $RootPid -Mode $Mode
        }
        catch {
            $exited = $false
            try { $exited = $p.HasExited } catch { $exited = $false }
            if (-not $exited) {
                Write-SpecrewProcessKillRecord -Journal $Journal -JournalPath $JournalPath -EventName 'process-kill-failed' -ProcessId $ProcessId -Image $img -StartedAt $observed -Reason ('{0}: {1}' -f $Reason, $_.Exception.Message) -RootPid $RootPid -Mode $Mode
            }
        }
    }
    finally { if ($null -ne $p) { $p.Dispose() } }
}

function Write-SpecrewUnprovenRootRecord {
    # The root itself was not killed because it could not be proven to be the process recorded: journal it, if the
    # number is held by a running process at all.
    param([int]$RootPid, [AllowNull()]$RootStartedAt, [AllowNull()][string]$WalkReason, [AllowNull()][System.Collections.IList]$Journal, [AllowNull()][string]$JournalPath, [AllowNull()][string]$Mode)
    $live = Get-SpecrewProcessStartTime -ProcessId $RootPid
    if ($null -eq $live) { return }
    $why = if ($null -eq $RootStartedAt) { 'identity-unproven' } elseif ($WalkReason) { $WalkReason } else { 'identity-mismatch' }
    Write-SpecrewProcessKillRecord -Journal $Journal -JournalPath $JournalPath -EventName 'process-spared' -ProcessId $RootPid -Image $live.image -StartedAt $live.started_at -Reason $why -RootPid $RootPid -Mode $Mode
}

function Initialize-SpecrewProcessContainmentRuntime {
    # T091 root-cause fix: the Job Object P/Invoke type compiles on FIRST use (Add-Type, 1-3s). If that
    # first use happens AFTER the child spawn (inside New-SpecrewProcessContainment), the child can fork
    # a grandchild DURING the compile - before job assignment - and escape containment (the empirically
    # caught pre-assignment window). Call this BEFORE spawning: the compile happens while no child
    # exists, so assignment lands within ms of the spawn. No-op on Unix and on repeat calls.
    if ($IsWindows) { try { Initialize-SpecrewJobObjectType } catch { $null = $_ } }
}

function Stop-SpecrewProcessTree {
    # Kill the root AND its real descendants, gracefully (close request -> flush window) then hard, each by identity.
    # -RootStartedAt is required to kill anything: a root whose start was not recorded cannot be told apart from a
    # later holder of its PID, so it is journaled as spared instead. Cross-platform; never throws.
    param(
        [Parameter(Mandatory)][int]$RootPid,
        [int]$GraceSeconds = 5,
        [AllowNull()]$RootStartedAt,
        [AllowNull()][System.Collections.IList]$Journal,
        [AllowNull()][string]$JournalPath,
        [string]$Reason = 'tree-stop'
    )
    $mode = 'tree-kill'
    if ($null -eq $RootStartedAt) {
        Write-SpecrewUnprovenRootRecord -RootPid $RootPid -RootStartedAt $null -Journal $Journal -JournalPath $JournalPath -Mode $mode
        return
    }
    $members = Get-SpecrewProcessTreeMembers -RootPid $RootPid -RootStartedAt $RootStartedAt -Journal $Journal -JournalPath $JournalPath -Mode $mode
    if ($null -eq $members.root) {
        Write-SpecrewUnprovenRootRecord -RootPid $RootPid -RootStartedAt $RootStartedAt -WalkReason $members.reason -Journal $Journal -JournalPath $JournalPath -Mode $mode
        return
    }
    $all = [System.Collections.Generic.List[object]]::new()
    foreach ($m in @($members.descendants)) { $all.Add($m) }
    if ($GraceSeconds -gt 0) {
        foreach ($m in @($all.ToArray() + @($members.root))) {
            Stop-SpecrewVerifiedProcess -ProcessId ([int]$m.pid) -ExpectedStartedAt $m.started_at -Image $m.image -Reason ($Reason + ' (graceful)') -RootPid $RootPid -Mode $mode -Journal $Journal -JournalPath $JournalPath -Graceful
        }
        Start-Sleep -Seconds $GraceSeconds
        # A descendant can appear during the grace window, and once the root dies it is out of reach (a dead root
        # names no tree). Re-walk while the root is still the recorded process; earlier members stay in the list.
        $again = Get-SpecrewProcessTreeMembers -RootPid $RootPid -RootStartedAt $RootStartedAt -Mode $mode
        if ($null -ne $again.root) {
            $known = [System.Collections.Generic.HashSet[int]]::new()
            foreach ($m in $all) { $null = $known.Add([int]$m.pid) }
            $late = @($again.descendants | Where-Object { -not $known.Contains([int]$_.pid) })
            for ($i = $late.Count - 1; $i -ge 0; $i--) { $all.Insert(0, $late[$i]) }
        }
    }
    # Deepest first, the root last: killing the root earlier would orphan a late descendant out of reach.
    foreach ($m in @($all.ToArray() + @($members.root))) {
        Stop-SpecrewVerifiedProcess -ProcessId ([int]$m.pid) -ExpectedStartedAt $m.started_at -Image $m.image -Reason $Reason -RootPid $RootPid -Mode $mode -Journal $Journal -JournalPath $JournalPath
    }
}

# --- T100/FR-039 (design N2, Option A): OS-native atomic containment ------------------------------
# The poll-then-kill walk above is a best-effort SNAPSHOT - a grandchild forked between snapshot and
# kill escapes it (the 1h12m field hang). These primitives make the tree die by OS construct instead:
#   Windows - a Job Object with JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE: every descendant is IN the job by
#             inheritance; TerminateJobObject is atomic, and if the supervisor itself dies the closed
#             handle kills the whole job (no orphan even on supervisor crash - by construction).
#   Unix    - the child is spawned as its own session/process-group leader (setsid exec, see the
#             supervisor's spawn); `kill -- -PGID` then reaches every descendant that did not itself
#             setsid. The snapshot walk stays as the belt-and-suspenders second pass. A cgroup kill
#             would also catch setsid escapees, but cgroup-v2 delegation is not available to an
#             unprivileged supervisor on stock WSL/dev boxes - documented seam, not built.
# Stop-SpecrewProcessTree stays the universal fallback (mode 'tree-kill') when neither is available.

function Initialize-SpecrewJobObjectType {
    # Compile the kernel32 P/Invoke surface once per process. Windows-only caller.
    if ('SpecrewJobNative' -as [type]) { return }
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class SpecrewJobNative
{
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    public static extern IntPtr CreateJobObject(IntPtr lpJobAttributes, string lpName);

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool SetInformationJobObject(IntPtr hJob, int infoClass, IntPtr lpInfo, uint cbInfo);

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool AssignProcessToJobObject(IntPtr hJob, IntPtr hProcess);

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool TerminateJobObject(IntPtr hJob, uint uExitCode);

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool CloseHandle(IntPtr hObject);

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern IntPtr OpenProcess(uint dwDesiredAccess, bool bInheritHandle, int dwProcessId);

    [StructLayout(LayoutKind.Sequential)]
    public struct JOBOBJECT_BASIC_LIMIT_INFORMATION
    {
        public long PerProcessUserTimeLimit;
        public long PerJobUserTimeLimit;
        public uint LimitFlags;
        public UIntPtr MinimumWorkingSetSize;
        public UIntPtr MaximumWorkingSetSize;
        public uint ActiveProcessLimit;
        public UIntPtr Affinity;
        public uint PriorityClass;
        public uint SchedulingClass;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct IO_COUNTERS
    {
        public ulong ReadOperationCount;
        public ulong WriteOperationCount;
        public ulong OtherOperationCount;
        public ulong ReadTransferCount;
        public ulong WriteTransferCount;
        public ulong OtherTransferCount;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct JOBOBJECT_EXTENDED_LIMIT_INFORMATION
    {
        public JOBOBJECT_BASIC_LIMIT_INFORMATION BasicLimitInformation;
        public IO_COUNTERS IoInfo;
        public UIntPtr ProcessMemoryLimit;
        public UIntPtr JobMemoryLimit;
        public UIntPtr PeakProcessMemoryUsed;
        public UIntPtr PeakJobMemoryUsed;
    }

    public const int JobObjectExtendedLimitInformation = 9;
    public const uint JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE = 0x00002000;
    public const uint PROCESS_SET_QUOTA = 0x0100;
    public const uint PROCESS_TERMINATE = 0x0001;
}
'@
}

function Get-SpecrewProcessGroupId {
    # Unix: the PGID of $TargetPid via `ps` (POSIX; present on Linux/WSL/macOS). $null on any failure.
    param([Parameter(Mandatory)][int]$TargetPid)
    if ($IsWindows) { return $null }
    try {
        $raw = (& ps -o pgid= -p $TargetPid 2>$null | Out-String).Trim()
        $pgid = 0
        if ([int]::TryParse($raw, [ref]$pgid) -and $pgid -gt 0) { return $pgid }
    }
    catch { $null = $_ }
    return $null
}

function New-SpecrewProcessContainment {
    <#
        Wrap a just-spawned child in OS-native containment. Returns a descriptor consumed by
        Stop-/Close-SpecrewProcessContainment:
          @{ mode; child_pid; child_pgid; job_handle }
        mode: 'job-object' (Win, atomic) | 'pgid' (Unix, child is its own group leader) |
              'tree-kill' (fallback: snapshot walk only - containment could not be established).
        NEVER throws - a containment failure degrades to 'tree-kill' so the spawn still proceeds
        (the walk is the iter-009 behavior; containment is strictly additive).
    #>
    param([Parameter(Mandatory)][int]$ChildPid)

    # E114: the child's start time, read now - the caller has just spawned the child and still holds it, so this
    # number is the child's. Every later kill of this tree is decided against it (child_started_at).
    $childStart = $null
    try { $cp = Get-Process -Id $ChildPid -ErrorAction Stop; try { $childStart = $cp.StartTime.ToUniversalTime() } finally { $cp.Dispose() } } catch { $childStart = $null }

    if ($IsWindows) {
        $job = [IntPtr]::Zero
        $proc = [IntPtr]::Zero
        try {
            Initialize-SpecrewJobObjectType
            $job = [SpecrewJobNative]::CreateJobObject([IntPtr]::Zero, $null)
            if ($job -eq [IntPtr]::Zero) { throw 'CreateJobObject failed' }

            # KILL_ON_JOB_CLOSE: the last handle closing (incl. supervisor death) kills the whole job.
            # VALUE-TYPE TRAP: `$info.BasicLimitInformation.LimitFlags = ...` sets the flag on a COPY
            # of the nested struct (silently lost - verified: flags stay 0). Copy out, set, copy back.
            $info = New-Object SpecrewJobNative+JOBOBJECT_EXTENDED_LIMIT_INFORMATION
            $basic = $info.BasicLimitInformation
            $basic.LimitFlags = [SpecrewJobNative]::JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
            $info.BasicLimitInformation = $basic
            $size = [System.Runtime.InteropServices.Marshal]::SizeOf($info)
            $buf = [System.Runtime.InteropServices.Marshal]::AllocHGlobal($size)
            try {
                [System.Runtime.InteropServices.Marshal]::StructureToPtr($info, $buf, $false)
                if (-not [SpecrewJobNative]::SetInformationJobObject($job, [SpecrewJobNative]::JobObjectExtendedLimitInformation, $buf, [uint32]$size)) {
                    throw 'SetInformationJobObject failed'
                }
            }
            finally { [System.Runtime.InteropServices.Marshal]::FreeHGlobal($buf) }

            $proc = [SpecrewJobNative]::OpenProcess(([SpecrewJobNative]::PROCESS_SET_QUOTA -bor [SpecrewJobNative]::PROCESS_TERMINATE), $false, $ChildPid)
            if ($proc -eq [IntPtr]::Zero) { throw "OpenProcess($ChildPid) failed" }
            if (-not [SpecrewJobNative]::AssignProcessToJobObject($job, $proc)) { throw 'AssignProcessToJobObject failed' }

            # Children the harness spawns from here on are in the job by inheritance. The only escape
            # window is a grandchild forked BEFORE this assignment (~ms after spawn, vs pwsh's ~100ms+
            # boot) - covered by the belt-and-suspenders walk in Stop-SpecrewProcessContainment.
            return [pscustomobject]@{ mode = 'job-object'; child_pid = $ChildPid; child_pgid = $null; job_handle = $job; child_started_at = $childStart; degraded_reason = $null }
        }
        catch {
            $why = $_.Exception.Message
            if ($job -ne [IntPtr]::Zero) { try { $null = [SpecrewJobNative]::CloseHandle($job) } catch { $null = $_ } }
            # degraded_reason: WHY containment fell back - recorded so a field report can distinguish
            # "job objects unavailable here" from a code defect (never silently degrade).
            return [pscustomobject]@{ mode = 'tree-kill'; child_pid = $ChildPid; child_pgid = $null; job_handle = $null; child_started_at = $childStart; degraded_reason = $why }
        }
        finally {
            if ($proc -ne [IntPtr]::Zero) { try { $null = [SpecrewJobNative]::CloseHandle($proc) } catch { $null = $_ } }
        }
    }

    # Unix: the SPAWN (setsid exec, supervisor-side) made the child a session/group leader; here we
    # only VERIFY it. pgid == pid proves leadership; anything else (setsid absent, probe failure,
    # child already exited) degrades honestly to the snapshot walk.
    $pgid = Get-SpecrewProcessGroupId -TargetPid $ChildPid
    if ($null -ne $pgid -and $pgid -eq $ChildPid) {
        return [pscustomobject]@{ mode = 'pgid'; child_pid = $ChildPid; child_pgid = $pgid; job_handle = $null; child_started_at = $childStart; degraded_reason = $null }
    }
    return [pscustomobject]@{ mode = 'tree-kill'; child_pid = $ChildPid; child_pgid = $null; job_handle = $null; child_started_at = $childStart; degraded_reason = 'not-a-group-leader-or-pgid-probe-failed' }
}

# --- E116 (feature 207): a process group is signalled only while it is provably the run's --------------------------
# A group's number is the number of its first process (the leader). The operating system does not give that number out
# while the group exists (POSIX fork()), so two things prove that a group is still ours, and nothing else does:
#   - its leader is running and started when we recorded it;
#   - a process that was in the group when it was ours is still in it: then the group never ended in between, and every
#     process that is in it now is ours too.
# Once the group has ended, its number can belong to anyone.

function Get-SpecrewProcessGroupTable {
    # Unix: every process with the number of its group, from one `ps`. ok is $false when the list could not be read: that
    # says nothing about any group. A list without our own process is not a readable one, whatever its exit code says.
    # One short failure must not leave a reviewer running, so it asks up to three times.
    for ($try = 1; $try -le 3; $try++) {
        if ($try -gt 1) { Start-Sleep -Milliseconds 100 }
        $rows = [System.Collections.Generic.List[object]]::new(); $self = $false
        try {
            $lines = @(& ps -axo 'pid=,pgid=' 2>$null)
            if ($LASTEXITCODE -ne 0) { continue }
            foreach ($line in $lines) {
                if ([string]$line -notmatch '^\s*(?<pid>\d+)\s+(?<pgid>\d+)\s*$') { continue }
                $rows.Add([pscustomobject]@{ pid = [int]$Matches['pid']; pgid = [int]$Matches['pgid'] })
                if ([int]$Matches['pid'] -eq $PID) { $self = $true }
            }
        }
        catch { continue }
        if ($self) { return [pscustomobject]@{ ok = $true; rows = $rows.ToArray() } }
    }
    return [pscustomobject]@{ ok = $false; rows = @() }
}

function Get-SpecrewProcessGroupMembers {
    # Unix: the processes in the group now, each with its name and start time ($null when it cannot be read). ok and rows
    # are the list they were read from (Get-SpecrewProcessGroupTable).
    param([Parameter(Mandatory)][int]$ProcessGroupId)
    $table = if ($ProcessGroupId -lt 1) { [pscustomobject]@{ ok = $false; rows = @() } } else { Get-SpecrewProcessGroupTable }
    $members = [System.Collections.Generic.List[object]]::new()
    foreach ($row in @($table.rows)) {
        if ([int]$row.pgid -ne $ProcessGroupId) { continue }
        $image = $null; $start = $null; $p = $null
        try {
            $p = Get-Process -Id ([int]$row.pid) -ErrorAction Stop
            $image = [string]$p.ProcessName
            $start = $p.StartTime.ToUniversalTime()
        }
        catch { $start = $null }
        finally { if ($null -ne $p) { $p.Dispose() } }
        $members.Add([pscustomobject]@{ pid = [int]$row.pid; image = $image; started_at = $start })
    }
    return [pscustomobject]@{ ok = [bool]$table.ok; members = $members.ToArray(); rows = @($table.rows) }
}

function Test-SpecrewProcessGroupUnbroken {
    # $true when a process of the first look is also in the second one: same number AND same start time.
    param([AllowEmptyCollection()][object[]]$Before, [AllowEmptyCollection()][object[]]$Now)
    foreach ($b in @($Before)) {
        foreach ($n in @($Now)) {
            if ([int]$b.pid -eq [int]$n.pid -and (Test-SpecrewProcessStartMatch -Observed $n.started_at -Expected $b.started_at)) { return $true }
        }
    }
    return $false
}

function Stop-SpecrewProcessGroup {
    <#
        Ask the group to end (TERM), watch it for the grace time, and end it (KILL) only if it is still provably the
        same group. The caller has established that the group is the run's when this is called; -Leader (pid and
        started_at) says it did so by a living leader, which the first look must then show. -KnownMembers (E194) says it
        did so by processes it saw in the group while its leader lived: one of them, with its start time, must be in the
        first look, or nothing is sent ('group-not-provable'). An empty -KnownMembers proves nothing.
        -SendSignal receives the group's number and 'TERM' or 'KILL'.
        Returns @{ ended; asked; reason; look }: ended is $true only when the group was seen empty; asked, when TERM was
        sent; look is the last one taken.
          reason: 'empty' | 'ended-on-term' | 'killed' | 'list-unreadable' | 'leader-not-running' | 'group-not-provable'
    #>
    param(
        [Parameter(Mandatory)][int]$ProcessGroupId,
        [ValidateRange(0, 60)][int]$GraceSeconds = 5,
        [Parameter(Mandatory)][scriptblock]$SendSignal,
        [AllowNull()]$Leader,
        [AllowNull()][AllowEmptyCollection()][object[]]$KnownMembers
    )
    $asked = $false
    $answer = { param($ended, $why, $look) [pscustomobject]@{ ended = $ended; asked = $asked; reason = $why; look = $look } }
    $before = Get-SpecrewProcessGroupMembers -ProcessGroupId $ProcessGroupId
    if (-not $before.ok) { return (& $answer $false 'list-unreadable' $before) }
    if (@($before.members).Count -eq 0) { return (& $answer $true 'empty' $before) }
    if ($null -ne $Leader -and -not (Test-SpecrewProcessGroupUnbroken -Before @($Leader) -Now $before.members)) { return (& $answer $false 'leader-not-running' $before) }
    if ($PSBoundParameters.ContainsKey('KnownMembers') -and -not (Test-SpecrewProcessGroupUnbroken -Before @($KnownMembers) -Now $before.members)) { return (& $answer $false 'group-not-provable' $before) }

    & $SendSignal $ProcessGroupId 'TERM'
    $asked = $true
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $graceMs = $GraceSeconds * 1000
    while ($true) {
        if ($graceMs -gt 0) { Start-Sleep -Milliseconds 100 }
        $now = Get-SpecrewProcessGroupMembers -ProcessGroupId $ProcessGroupId
        if ($now.ok) {
            if (@($now.members).Count -eq 0) { return (& $answer $true 'ended-on-term' $now) }
            if (-not (Test-SpecrewProcessGroupUnbroken -Before $before.members -Now $now.members)) { return (& $answer $false 'group-not-provable' $now) }
            $before = $now
        }
        if ($watch.ElapsedMilliseconds -lt $graceMs) { continue }
        # KILL follows a look that has just succeeded, never an older one.
        if (-not $now.ok) { return (& $answer $false 'list-unreadable' $now) }
        & $SendSignal $ProcessGroupId 'KILL'
        return (& $answer $false 'killed' $now)
    }
}

function Write-SpecrewGroupSparedRecord {
    # A group that was left alone: one journal record for each of its processes. When the process list could not be read
    # there is nobody to name, so one record names the group itself.
    param([Parameter(Mandatory)]$Look, [Parameter(Mandatory)][int]$ProcessGroupId, [Parameter(Mandatory)][string]$Reason, [AllowNull()][System.Collections.IList]$Journal, [AllowNull()][string]$JournalPath)
    if (-not $Look.ok) {
        Write-SpecrewProcessKillRecord -Journal $Journal -JournalPath $JournalPath -EventName 'process-spared' -ProcessId $ProcessGroupId -Reason 'list-unreadable' -RootPid $ProcessGroupId -Mode 'pgid'
        return
    }
    foreach ($m in @($Look.members)) {
        Write-SpecrewProcessKillRecord -Journal $Journal -JournalPath $JournalPath -EventName 'process-spared' -ProcessId ([int]$m.pid) -Image $m.image -StartedAt $m.started_at -Reason $Reason -RootPid $ProcessGroupId -Mode 'pgid'
    }
}

function Set-SpecrewGroupHandled {
    # A stop that has looked and acted is the last one for this descriptor: the group has ended, or can no longer be
    # proven, and a caller that closes after it stopped must not signal whoever has the number next.
    param([Parameter(Mandatory)][psobject]$Descriptor)
    $Descriptor | Add-Member -NotePropertyName 'group_handled' -NotePropertyValue $true -Force
}

function Test-SpecrewGroupHandled {
    param([Parameter(Mandatory)][psobject]$Descriptor)
    return ($null -ne $Descriptor.PSObject.Properties['group_handled'] -and [bool]$Descriptor.group_handled)
}

function Stop-SpecrewProcessContainment {
    # The ONE kill: graceful (flush window for an in-flight finding, R1) -> atomic OS kill -> the identity-checked
    # walk as the final sweep. Safe on any descriptor state; never throws. E114: the descriptor's child_started_at
    # (captured by New-SpecrewProcessContainment while the caller held the new child) is what proves the root; a
    # descriptor without it kills only through the OS construct (the job, or a group whose leader is ours).
    # E116: -StartedByThisRun is the caller's word that its own run started this process, so that the group is still its
    # own when the leader has just ended. Without it the numbers are taken as read from a record, and a group is
    # signalled only behind its living, matching leader. It is never read from the descriptor.
    param(
        [Parameter(Mandatory)][psobject]$Containment,
        [int]$GraceSeconds = 5,
        [AllowNull()][System.Collections.IList]$Journal,
        [AllowNull()][string]$JournalPath,
        [string]$Reason = 'containment-stop',
        [switch]$StartedByThisRun
    )
    $rootPid = [int]$Containment.child_pid
    $startProp = $Containment.PSObject.Properties['child_started_at']
    $rootStart = if ($null -ne $startProp) { ConvertTo-SpecrewUtcTime -Value $startProp.Value } else { $null }
    $mode = [string]$Containment.mode

    if ($mode -eq 'job-object' -and $Containment.job_handle -and ($Containment.job_handle -ne [IntPtr]::Zero)) {
        # Walk WHILE THE ROOT IS ALIVE: a grandchild forked in the pre-assignment window is outside the job and is
        # unreachable once its parent dies. Only a proven root is walked.
        $members = $null
        if ($null -ne $rootStart) { $members = Get-SpecrewProcessTreeMembers -RootPid $rootPid -RootStartedAt $rootStart -Journal $Journal -JournalPath $JournalPath -Mode $mode }
        $all = @()
        if ($null -ne $members -and $null -ne $members.root) { $all = @(@($members.descendants) + @($members.root)) }
        if ($GraceSeconds -gt 0) {
            foreach ($m in $all) {
                Stop-SpecrewVerifiedProcess -ProcessId ([int]$m.pid) -ExpectedStartedAt $m.started_at -Image $m.image -Reason ($Reason + ' (graceful)') -RootPid $rootPid -Mode $mode -Journal $Journal -JournalPath $JournalPath -Graceful
            }
            Start-Sleep -Seconds $GraceSeconds
        }
        # The ATOMIC job kill: every job member dies in one kernel call. The job holds only processes we assigned
        # and their children, so it cannot reach anyone else's.
        $terminated = $false
        try { $terminated = [bool][SpecrewJobNative]::TerminateJobObject($Containment.job_handle, 137) } catch { $terminated = $false }
        Write-SpecrewProcessKillRecord -Journal $Journal -JournalPath $JournalPath -EventName $(if ($terminated) { 'job-terminated' } else { 'job-terminate-failed' }) `
            -ProcessId $rootPid -Image $(if ($null -ne $members -and $null -ne $members.root) { $members.root.image } else { $null }) -StartedAt $rootStart -Reason $Reason -RootPid $rootPid -Mode $mode
        # Belt for a process forked before the job assignment: each walked member still running, by identity.
        foreach ($m in $all) {
            Stop-SpecrewVerifiedProcess -ProcessId ([int]$m.pid) -ExpectedStartedAt $m.started_at -Image $m.image -Reason $Reason -RootPid $rootPid -Mode $mode -Journal $Journal -JournalPath $JournalPath
        }
        return
    }

    if ($mode -eq 'pgid' -and $Containment.child_pgid) {
        $killBin = Get-Command -Name 'kill' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($killBin) {
            if (Test-SpecrewGroupHandled -Descriptor $Containment) { return }
            $pgid = [int]$Containment.child_pgid
            # A running process that has the leader's number and is not the leader we recorded stops the signal.
            $leader = Get-SpecrewProcessStartTime -ProcessId $pgid
            if ($null -ne $leader -and -not (Test-SpecrewProcessStartMatch -Observed $leader.started_at -Expected $rootStart)) {
                Write-SpecrewProcessKillRecord -Journal $Journal -JournalPath $JournalPath -EventName 'process-spared' -ProcessId $pgid -Image $leader.image -StartedAt $leader.started_at `
                    -Reason $(if ($null -eq $rootStart) { 'identity-unproven' } else { 'identity-mismatch' }) -RootPid $rootPid -Mode $mode
                return
            }
            # E196: a process holds the leader's number but its start time cannot be read. That is not our ended
            # leader, so the number is not closed as ours (R11 applies only when no process holds it): missed, never
            # misdirected.
            if ($null -eq $leader -and (Test-SpecrewProcessNumberHeld -ProcessId $pgid)) {
                Write-SpecrewProcessKillRecord -Journal $Journal -JournalPath $JournalPath -EventName 'process-spared' -ProcessId $pgid -Image $null -StartedAt $null -Reason 'identity-unreadable' -RootPid $rootPid -Mode $mode
                return
            }
            if ($null -eq $leader -and -not $StartedByThisRun) {
                Write-SpecrewGroupSparedRecord -Look (Get-SpecrewProcessGroupMembers -ProcessGroupId $pgid) -ProcessGroupId $pgid -Reason 'leader-not-running' -Journal $Journal -JournalPath $JournalPath
                return
            }
            $members = $null
            if ($null -ne $leader) { $members = Get-SpecrewProcessTreeMembers -RootPid $rootPid -RootStartedAt $rootStart -Journal $Journal -JournalPath $JournalPath -Mode $mode }
            $all = @()
            if ($null -ne $members -and $null -ne $members.root) { $all = @(@($members.descendants) + @($members.root)) }
            # TERM to the whole group (the session flushes), then KILL if it is still there and still provably ours.
            $leaderImage = if ($null -ne $leader) { $leader.image } else { $null }
            $send = {
                param($group, $signal)
                try { & $killBin.Source "-$signal" -- "-$group" 2>$null } catch { $null = $_ }
                Write-SpecrewProcessKillRecord -Journal $Journal -JournalPath $JournalPath -EventName 'group-signal' -ProcessId $group -Image $leaderImage -StartedAt $rootStart -Reason ('{0} ({1})' -f $Reason, $signal) -RootPid $rootPid -Mode $mode
            }
            $stopped = Stop-SpecrewProcessGroup -ProcessGroupId $pgid -GraceSeconds $GraceSeconds -SendSignal $send -Leader $(if ($StartedByThisRun) { $null } else { $leader })
            if ($stopped.reason -ne 'list-unreadable') { Set-SpecrewGroupHandled -Descriptor $Containment }
            if ($stopped.reason -in @('leader-not-running', 'group-not-provable', 'list-unreadable')) { Write-SpecrewGroupSparedRecord -Look $stopped.look -ProcessGroupId $pgid -Reason $stopped.reason -Journal $Journal -JournalPath $JournalPath }
            # Belt: a walked member that left the group (setsid) and is still running, by identity.
            foreach ($m in $all) {
                Stop-SpecrewVerifiedProcess -ProcessId ([int]$m.pid) -ExpectedStartedAt $m.started_at -Image $m.image -Reason $Reason -RootPid $rootPid -Mode $mode -Journal $Journal -JournalPath $JournalPath
            }
            return
        }
    }

    # Fallback ('tree-kill' / no handle / no kill binary): the identity-checked walk.
    Stop-SpecrewProcessTree -RootPid $rootPid -GraceSeconds $GraceSeconds -RootStartedAt $rootStart -Journal $Journal -JournalPath $JournalPath -Reason $Reason
}

function Close-SpecrewProcessContainment {
    # Finally-time straggler reap after the child ENDED (either way): a background process the
    # harness left behind must not outlive the run ("no orphans" applies to clean exits too).
    #   Windows: closing the last job handle IS the reap (KILL_ON_JOB_CLOSE).
    #   Unix: one silent group-KILL sweep, skipped when a running process holds the leader's number and is not
    #         the leader recorded (E114), when the group is already empty or was already stopped, and, without
    #         -StartedByThisRun, when the leader is gone (E116, see Stop-SpecrewProcessContainment).
    param(
        [Parameter(Mandatory)][psobject]$Containment,
        [AllowNull()][System.Collections.IList]$Journal,
        [AllowNull()][string]$JournalPath,
        [switch]$StartedByThisRun
    )
    if ($Containment.mode -eq 'job-object' -and $Containment.job_handle -and ($Containment.job_handle -ne [IntPtr]::Zero)) {
        try { $null = [SpecrewJobNative]::CloseHandle($Containment.job_handle) } catch { $null = $_ }
        return
    }
    if ($Containment.mode -eq 'pgid' -and $Containment.child_pgid) {
        $killBin = Get-Command -Name 'kill' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $killBin -or (Test-SpecrewGroupHandled -Descriptor $Containment)) { return }
        $pgid = [int]$Containment.child_pgid
        $startProp = $Containment.PSObject.Properties['child_started_at']
        $rootStart = if ($null -ne $startProp) { ConvertTo-SpecrewUtcTime -Value $startProp.Value } else { $null }
        $leader = Get-SpecrewProcessStartTime -ProcessId $pgid
        if ($null -ne $leader -and -not (Test-SpecrewProcessStartMatch -Observed $leader.started_at -Expected $rootStart)) {
            Write-SpecrewProcessKillRecord -Journal $Journal -JournalPath $JournalPath -EventName 'process-spared' -ProcessId $pgid -Image $leader.image -StartedAt $leader.started_at `
                -Reason $(if ($null -eq $rootStart) { 'identity-unproven' } else { 'identity-mismatch' }) -RootPid ([int]$Containment.child_pid) -Mode 'pgid'
            return
        }
        # E196: the number is held by a process whose start time cannot be read; not our ended leader.
        if ($null -eq $leader -and (Test-SpecrewProcessNumberHeld -ProcessId $pgid)) {
            Write-SpecrewProcessKillRecord -Journal $Journal -JournalPath $JournalPath -EventName 'process-spared' -ProcessId $pgid -Image $null -StartedAt $null -Reason 'identity-unreadable' -RootPid ([int]$Containment.child_pid) -Mode 'pgid'
            return
        }
        $left = Get-SpecrewProcessGroupMembers -ProcessGroupId $pgid
        if ($left.ok -and @($left.members).Count -eq 0) { return }
        if (-not $left.ok -or ($null -eq $leader -and -not $StartedByThisRun)) {
            Write-SpecrewGroupSparedRecord -Look $left -ProcessGroupId $pgid -Reason 'leader-not-running' -Journal $Journal -JournalPath $JournalPath
            return
        }
        try { & $killBin.Source -KILL -- "-$pgid" 2>$null } catch { $null = $_ }
        Set-SpecrewGroupHandled -Descriptor $Containment
    }
}
