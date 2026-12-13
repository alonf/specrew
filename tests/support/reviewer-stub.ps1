# Feature 207 (the stub-guard E entry): A TEST'S REVIEWER STUB IS THE ONLY REVIEWER IT CAN START.
#
# The review runtime resolves a reviewer command on Windows by taking any native .exe/.com on PATH before a .cmd/.bat shim,
# whatever the PATH order (Resolve-ReviewWindowsProcessLaunch), so a stub put first on PATH lost to an installed reviewer and a
# real one ran from a test (12 Dec, 22:02 local). A suite that installs a reviewer stub builds it here, runs its child with the
# PATH this helper gives, and calls Assert-SpecrewTestReviewerStubResolves before anything that could launch: the check uses the
# runtime's own resolver, and a case that cannot prove every reviewer command resolves to its stub fails without launching.

# Every reviewer host's executable, as the reviewer-host catalog names them, and the names other hosts are known by.
$script:SpecrewTestReviewerCommands = @('claude', 'codex', 'copilot', 'cursor-agent', 'cursor', 'agy', 'antigravity', 'gemini')
$script:SpecrewTestReviewerExtensions = @('', '.exe', '.com', '.cmd', '.bat', '.ps1')

function New-SpecrewTestReviewerStub {
    # Writes a stub for each named reviewer command into -Directory. Started, it appends its command name to -Marker and exits
    # with -ExitCode. On Windows it is the one shim shape the runtime launches (a bounded Windows PowerShell line running the
    # script beside it); elsewhere an executable sh script. Returns the directory.
    param([Parameter(Mandatory)][string]$Directory, [Parameter(Mandatory)][string]$Marker, [string[]]$CommandName = @('codex'), [int]$ExitCode = 3)
    $utf8 = [Text.UTF8Encoding]::new($false)
    [IO.Directory]::CreateDirectory($Directory) | Out-Null
    foreach ($name in $CommandName) {
        if ($IsWindows) {
            [IO.File]::WriteAllLines((Join-Path $Directory ($name + '.cmd')), [string[]]@('@echo off', 'set "SCRIPT_DIR=%~dp0"',
                    ('%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%\{0}.ps1" %*' -f $name)), $utf8)
            [IO.File]::WriteAllText((Join-Path $Directory ($name + '.ps1')), ("Add-Content -LiteralPath '{0}' -Value '{1}'`nexit {2}`n" -f ($Marker -replace "'", "''"), $name, $ExitCode), $utf8)
        }
        else {
            $stub = Join-Path $Directory $name
            [IO.File]::WriteAllText($stub, (@('#!/bin/sh', ("echo '{0}' >> '{1}'" -f $name, ($Marker -replace "'", "'\''")), ('exit {0}' -f $ExitCode), '') -join "`n"), $utf8)
            $null = & chmod +x $stub
        }
    }
    return $Directory
}

function Get-SpecrewTestReviewerSafePath {
    # The PATH a child gets: the stub directory first, then -BasePath without any directory holding a reviewer command of its
    # own, so only the stub can be found.
    param([Parameter(Mandatory)][string]$StubDirectory, [string]$BasePath = $env:PATH)
    $separator = [string][IO.Path]::PathSeparator
    $kept = [Collections.Generic.List[string]]::new()
    foreach ($dir in @($BasePath -split [regex]::Escape($separator))) {
        if ([string]::IsNullOrWhiteSpace($dir)) { continue }
        $holdsReviewer = $false
        foreach ($name in $script:SpecrewTestReviewerCommands) {
            foreach ($extension in $script:SpecrewTestReviewerExtensions) {
                if ([IO.File]::Exists([IO.Path]::Combine($dir, $name + $extension))) { $holdsReviewer = $true; break }
            }
            if ($holdsReviewer) { break }
        }
        if (-not $holdsReviewer) { $kept.Add($dir) }
    }
    return ((@($StubDirectory) + $kept.ToArray()) -join $separator)
}

function Assert-SpecrewTestReviewerStubResolves {
    # With -Path as PATH, resolves every reviewer command the way the runtime launches it and throws unless each one that
    # resolves at all resolves into -StubDirectory, and each of -CommandName resolves there. Launches nothing.
    param([Parameter(Mandatory)][string]$StubDirectory, [Parameter(Mandatory)][string]$Path, [string[]]$CommandName = @('codex'), [string]$RepoRoot)
    if ([string]::IsNullOrWhiteSpace($RepoRoot)) { $RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path }
    if ($IsWindows -and -not (Get-Command -Name 'Resolve-ReviewWindowsProcessLaunch' -ErrorAction SilentlyContinue)) {
        . (Join-Path $RepoRoot 'scripts/internal/continuous-co-review/review-windows-runtime-port.ps1')
    }
    $stub = [IO.Path]::GetFullPath($StubDirectory).TrimEnd([IO.Path]::DirectorySeparatorChar)
    $saved = $env:PATH
    $problems = [Collections.Generic.List[string]]::new()
    try {
        $env:PATH = $Path
        foreach ($name in $script:SpecrewTestReviewerCommands) {
            $from = $null
            if ($IsWindows) {
                try {
                    $launch = Resolve-ReviewWindowsProcessLaunch -CommandName $name
                    $from = if ([string]$launch.resolution -ceq 'native') { [string]$launch.file } else { [string]@($launch.pre_arguments)[-1] }
                }
                catch { $from = $null }
            }
            else {
                $first = Get-Command -Name $name -CommandType Application -All -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($null -ne $first) { $from = [string]$first.Source }
            }
            if ($null -eq $from) {
                if ($CommandName -contains $name) { $problems.Add(('{0}: does not resolve' -f $name)) }
                continue
            }
            $dir = [IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($from)).TrimEnd([IO.Path]::DirectorySeparatorChar)
            if (-not [string]::Equals($dir, $stub, $(if ($IsWindows) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }))) {
                $problems.Add(('{0}: would start {1}' -f $name, $from))
            }
        }
    }
    finally { $env:PATH = $saved }
    if ($problems.Count -gt 0) { throw ('reviewer-stub-not-resolved: ' + ($problems -join '; ')) }
}
