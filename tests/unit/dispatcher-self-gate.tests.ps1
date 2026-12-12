# Feature 207 E81 (the reviewer session's rulings, 12 Dec): A HOOK FIRED OUTSIDE A SPECREW PROJECT IS A SILENT NO-OP, AND
# THE SPECREW USER HOME IS NEVER TAKEN AS A PROJECT.
#
# The dispatcher resolves its project root by walking up for a .specrew folder and exits silently when it finds none. Two
# defects defeated that self-gate. The result was stored in $projectRoot, which in PowerShell is the [string]$ProjectRoot
# parameter: $null became "", the `$null -eq` gate never fired, and the run went on with an empty root until a Join-Path
# failed, so a SessionStart in a bare folder showed the degraded governed block and PROVIDER_FAILED on stderr. And the walk
# did not stop at the user's home, which holds the Specrew user store (~/.specrew): any folder under the home resolved the
# home itself as the project and the hooks wrote their state into the user store.
#
# After this change the walk ends at the Specrew user home (SPECREW_USER_HOME_OVERRIDE, else the OS profile folder) and at
# the OS profile folder, taking neither as the root and going no higher; a project below the home still resolves because its
# own .specrew is found first. An explicit root (the launcher's -ProjectRoot) that is either folder is declined the same way.
# A home folder governed as a project is no longer supported.
#
# Every case runs each of the three dispatcher copies in its own process from a temp folder, with HOME, USERPROFILE and
# SPECREW_USER_HOME_OVERRIDE pointing at a private home that holds its own .specrew, and no host session variables. Which
# root a run resolved is read from the hook-health receipt the dispatcher writes under that root's .specrew/runtime. The real
# home's hook files are hashed before and after.
[CmdletBinding()]
param([string]$ModuleRoot = (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent))
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:failures = 0
function Check([bool]$Condition, [string]$Label) {
    if ($Condition) { Write-Host "PASS: $Label" }
    else { $script:failures++; Write-Host "FAIL: $Label" }
}

$copies = [ordered]@{
    'scripts/internal' = Join-Path $ModuleRoot 'scripts/internal/specrew-hook-dispatcher.ps1'
    'extensions'       = Join-Path $ModuleRoot 'extensions/specrew-speckit/scripts/specrew-hook-dispatcher.ps1'
    '.specify'         = Join-Path $ModuleRoot '.specify/extensions/specrew-speckit/scripts/specrew-hook-dispatcher.ps1'
}

function Get-HomeHookHashes {
    # The real home's hook files (hooks, hook bindings, the launcher, the codex, cursor and copilot hook files).
    $h = [Environment]::GetFolderPath('UserProfile')
    $files = [Collections.Generic.List[string]]::new()
    foreach ($dir in '.specrew/hooks', '.specrew/hook-bindings', '.copilot/hooks') {
        $full = Join-Path $h $dir
        if (Test-Path -LiteralPath $full) { Get-ChildItem -LiteralPath $full -Recurse -File | ForEach-Object { $files.Add($_.FullName) } }
    }
    foreach ($f in '.specrew/specrew-hook-launch.ps1', '.codex/hooks.json', '.cursor/hooks.json') {
        $full = Join-Path $h $f
        if (Test-Path -LiteralPath $full -PathType Leaf) { $files.Add($full) }
    }
    return (@($files | Sort-Object | ForEach-Object { '{0} {1}' -f (Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash, $_ }) -join "`n")
}

function Get-Files([string]$Root) {
    if (-not (Test-Path -LiteralPath $Root)) { return @() }
    return @(Get-ChildItem -LiteralPath $Root -Recurse -File -Force | ForEach-Object { $_.FullName.Substring($Root.Length) } | Sort-Object)
}

function Test-AncestorHoldsSpecrew([string]$Folder) {
    $candidate = [IO.Path]::GetFullPath($Folder)
    while (-not [string]::IsNullOrWhiteSpace($candidate)) {
        if ([IO.Directory]::Exists((Join-Path $candidate '.specrew'))) { return $true }
        $parent = Split-Path -Parent $candidate
        if ($parent -eq $candidate) { break }
        $candidate = $parent
    }
    return $false
}

function Invoke-Dispatcher {
    # One hook event through a copy of the dispatcher placed at -Folder (or -DispatcherFolder), with -Folder as the cwd.
    param([string]$Source, [string]$Folder, [string]$HomeDir, [string]$DispatcherFolder = $Folder, [string]$Event = 'SessionStart', [string]$ExplicitRoot)
    New-Item -ItemType Directory -Path $DispatcherFolder -Force | Out-Null
    $dispatcher = Join-Path $DispatcherFolder 'specrew-hook-dispatcher.ps1'
    Copy-Item -LiteralPath $Source -Destination $dispatcher -Force
    $psi = [Diagnostics.ProcessStartInfo]::new('pwsh')
    foreach ($a in @('-NoProfile', '-NonInteractive', '-File', $dispatcher, '-Event', $Event)) { $psi.ArgumentList.Add($a) }
    # The launcher's explicit root (the host's project directory), as it passes it to a pinned dispatcher.
    if (-not [string]::IsNullOrWhiteSpace($ExplicitRoot)) { $psi.ArgumentList.Add('-ProjectRoot'); $psi.ArgumentList.Add($ExplicitRoot) }
    $psi.WorkingDirectory = $Folder
    $psi.RedirectStandardInput = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true; $psi.UseShellExecute = $false
    foreach ($key in @($psi.Environment.Keys)) {
        if ($key -match '^(CLAUDE|CODEX|COPILOT|CURSOR|GEMINI|ANTIGRAVITY|SPECREW_)') { [void]$psi.Environment.Remove($key) }
    }
    # No real host CLI can run: a SessionStart in a resolved project probes the host's version by its bare name, so every
    # PATH directory that holds a host executable of its own is left out (the probe then records 'unknown').
    $hostNames = @('claude', 'codex', 'copilot', 'cursor-agent', 'cursor', 'agy', 'antigravity', 'gemini')
    $extensions = @('', '.exe', '.com', '.cmd', '.bat', '.ps1')
    $kept = foreach ($dir in @(([string]$psi.Environment['PATH']) -split [regex]::Escape([string][IO.Path]::PathSeparator))) {
        if ([string]::IsNullOrWhiteSpace($dir)) { continue }
        $holdsHost = $false
        foreach ($n in $hostNames) { foreach ($e in $extensions) { if ([IO.File]::Exists([IO.Path]::Combine($dir, $n + $e))) { $holdsHost = $true } } }
        if (-not $holdsHost) { $dir }
    }
    $psi.Environment['PATH'] = (@($kept) -join [IO.Path]::PathSeparator)
    $psi.Environment['SPECREW_USER_HOME_OVERRIDE'] = $HomeDir
    # The receipt helper is found in this checkout, the same way on every platform (not in an installed module).
    $psi.Environment['SPECREW_MODULE_PATH'] = $ModuleRoot
    $psi.Environment['HOME'] = $HomeDir
    $psi.Environment['USERPROFILE'] = $HomeDir
    $payload = [ordered]@{ hook_event_name = $Event; session_id = 'f207-e81'; cwd = $Folder } | ConvertTo-Json -Compress
    $p = [Diagnostics.Process]::Start($psi)
    $p.StandardInput.Write($payload); $p.StandardInput.Close()
    $out = $p.StandardOutput.ReadToEndAsync(); $err = $p.StandardError.ReadToEndAsync()
    if (-not $p.WaitForExit(120000)) { try { $p.Kill($true) } catch { $null = $_ }; return [pscustomobject]@{ ExitCode = 'timeout'; Out = ''; Err = '' } }
    Remove-Item -LiteralPath $dispatcher -Force
    return [pscustomobject]@{ ExitCode = $p.ExitCode; Out = [string]$out.Result; Err = [string]$err.Result }
}

# The receipt a SessionStart leaves under the root it resolved, as Get-Files names it.
$receipt = [IO.Path]::DirectorySeparatorChar + (Join-Path (Join-Path 'runtime' 'hook-health') 'claude-cli-sessionstart.json')
$homeBefore = Get-HomeHookHashes
$work = Join-Path ([IO.Path]::GetTempPath()) ('f207-e81-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
try {
    foreach ($name in $copies.Keys) {
        $source = $copies[$name]
        $root = Join-Path $work ($name -replace '[^a-z]', '')
        $homeDir = Join-Path $root 'home'
        $homeStore = Join-Path $homeDir '.specrew'
        New-Item -ItemType Directory -Path $homeStore -Force | Out-Null

        # 1 and 4. A bare folder under the home: the home is not taken as the project, nothing is written, no degraded block.
        $bare = Join-Path $homeDir 'bare'
        New-Item -ItemType Directory -Path $bare -Force | Out-Null
        $run = Invoke-Dispatcher -Source $source -Folder $bare -HomeDir $homeDir
        Check ($run.ExitCode -eq 0) "[$name] 1: a SessionStart in a bare folder under the home exits 0"
        Check (@(Get-Files $homeStore).Count -eq 0) "[$name] 1: nothing is written into the Specrew user home ($((Get-Files $homeStore) -join ', '))"
        Check (-not (Test-Path -LiteralPath (Join-Path $bare '.specrew'))) "[$name] 1: nothing is written into the bare folder"
        Check ($run.Out -notmatch 'degraded governed fallback') "[$name] 4: a SessionStart in a bare folder shows no degraded block"
        Check ($run.Err -notmatch 'PROVIDER_FAILED') "[$name] 1: no provider fails ($($run.Err.Trim()))"

        # Each case starts from an empty user store.
        Get-ChildItem -LiteralPath $homeStore -Force | Remove-Item -Recurse -Force

        # 6. The same bare folder with the dispatcher in a deployed extension layout inside it, which walks from its own folder first.
        $deployedDir = Join-Path $bare '.specify/extensions/specrew-speckit/scripts'
        $run = Invoke-Dispatcher -Source $source -Folder $bare -HomeDir $homeDir -DispatcherFolder $deployedDir
        Check (@(Get-Files $homeStore).Count -eq 0) "[$name] 6: a deployed-layout copy in a bare folder under the home writes nothing into the home"
        Check ($run.Out -notmatch 'degraded governed fallback' -and $run.Err -notmatch 'PROVIDER_FAILED') "[$name] 6: and shows no degraded block or provider failure"
        Remove-Item -LiteralPath (Join-Path $bare '.specify') -Recurse -Force

        Get-ChildItem -LiteralPath $homeStore -Force | Remove-Item -Recurse -Force

        # 2. A real project under the home resolves to the project, from a folder inside it.
        $project = Join-Path $homeDir 'project'
        $inside = Join-Path $project 'src'
        New-Item -ItemType Directory -Path (Join-Path $project '.specrew'), $inside -Force | Out-Null
        $run = Invoke-Dispatcher -Source $source -Folder $inside -HomeDir $homeDir
        Check ((Get-Files (Join-Path $project '.specrew')) -contains $receipt) "[$name] 2: a project under the home resolves to the project"
        Check (@(Get-Files $homeStore).Count -eq 0) "[$name] 2: and nothing is written into the home"

        # 3. A project outside the home resolves as it does today.
        $outside = Join-Path $root 'outside-project'
        $outsideInside = Join-Path $outside 'src'
        New-Item -ItemType Directory -Path (Join-Path $outside '.specrew'), $outsideInside -Force | Out-Null
        $run = Invoke-Dispatcher -Source $source -Folder $outsideInside -HomeDir $homeDir
        Check ((Get-Files (Join-Path $outside '.specrew')) -contains $receipt) "[$name] 3: a project outside the home resolves to the project"

        # 8. An explicit root that is the Specrew user home (a host opened in the home folder itself) is declined like a walk
        # that reaches it: no project, nothing written under the home, no degraded block, no provider failure.
        Get-ChildItem -LiteralPath $homeStore -Force | Remove-Item -Recurse -Force
        $run = Invoke-Dispatcher -Source $source -Folder $homeDir -HomeDir $homeDir -DispatcherFolder (Join-Path $root 'launcher-copy') -ExplicitRoot $homeDir
        Check ($run.ExitCode -eq 0) "[$name] 8: an explicit root that is the Specrew user home exits 0"
        Check (@(Get-Files $homeStore).Count -eq 0) "[$name] 8: and nothing is written under the home ($((Get-Files $homeStore) -join ', '))"
        Check ($run.Out -notmatch 'degraded governed fallback' -and $run.Err -notmatch 'PROVIDER_FAILED') "[$name] 8: and shows no degraded block or provider failure"

        # 9. An explicit root that is a project under the home, holding its own .specrew, is still governed.
        Get-ChildItem -LiteralPath $homeStore -Force | Remove-Item -Recurse -Force
        Get-ChildItem -LiteralPath (Join-Path $project '.specrew') -Force | Remove-Item -Recurse -Force
        $run = Invoke-Dispatcher -Source $source -Folder $homeDir -HomeDir $homeDir -DispatcherFolder (Join-Path $root 'launcher-copy') -ExplicitRoot $project
        Check ((Get-Files (Join-Path $project '.specrew')) -contains $receipt) "[$name] 9: an explicit root that is a project under the home is governed"
        Check (@(Get-Files $homeStore).Count -eq 0) "[$name] 9: and nothing is written under the home"
        # 5. A bare folder with no .specrew above it: the empty root never reaches the catalog. Run only where no ancestor of
        # the temp folder holds a .specrew (a CI runner, or Linux /tmp); elsewhere today's walk would reach that ancestor -
        # on a developer machine the real home - so the case is skipped and says why.
        $lone = Join-Path $root 'lone'
        New-Item -ItemType Directory -Path $lone -Force | Out-Null
        if (Test-AncestorHoldsSpecrew $lone) {
            Write-Host "SKIP: [$name] 5: an ancestor of $([IO.Path]::GetTempPath()) holds a .specrew, so a bare folder here is not outside every project"
        }
        else {
            $run = Invoke-Dispatcher -Source $source -Folder $lone -HomeDir $homeDir
            Check ($run.ExitCode -eq 0) "[$name] 5: a SessionStart in a bare folder outside every project exits 0"
            Check ($run.Err -notmatch 'PROVIDER_FAILED|empty string') "[$name] 5: the empty root never reaches the catalog ($($run.Err.Trim()))"
            Check ($run.Out -notmatch 'degraded governed fallback') "[$name] 5: and shows no degraded block"
            Check (-not (Test-Path -LiteralPath (Join-Path $lone '.specrew'))) "[$name] 5: and writes nothing"
        }
    }

    # 7. The walk itself, in process, with the OS profile folder supplied: it stops at the Specrew user home and at the OS
    # profile folder, takes neither, and still finds a project below either. Extracted from the dispatcher's own text.
    $ast = [Management.Automation.Language.Parser]::ParseFile($copies['scripts/internal'], [ref]$null, [ref]$null)
    $wanted = @('Find-DispatcherSpecrewRoot', 'Get-DispatcherWalkStops')
    $defs = @($ast.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $wanted -contains $n.Name }, $true))
    Check ($defs.Count -eq $wanted.Count) ("7: the dispatcher defines the walk ({0} of {1} functions: {2})" -f $defs.Count, $wanted.Count, (($defs | ForEach-Object Name) -join ', '))
    if ($defs.Count -eq $wanted.Count) {
        foreach ($d in $defs) { . ([scriptblock]::Create($d.Extent.Text)) }
        $profileDir = Join-Path $work 'os-profile'
        $specrewHome = Join-Path $work 'specrew-home'
        New-Item -ItemType Directory -Path (Join-Path $profileDir '.specrew'), (Join-Path $profileDir 'bare'), (Join-Path $specrewHome '.specrew'), (Join-Path $specrewHome 'bare'), (Join-Path $profileDir 'proj/.specrew'), (Join-Path $profileDir 'proj/src') -Force | Out-Null
        $stops = @(Get-DispatcherWalkStops -UserHomeOverride $specrewHome -OsProfile $profileDir)
        Check ($null -eq (Find-DispatcherSpecrewRoot -Start (Join-Path $profileDir 'bare') -Stops $stops)) '7: a walk from under the OS profile folder stops there and takes nothing'
        Check ($null -eq (Find-DispatcherSpecrewRoot -Start (Join-Path $specrewHome 'bare') -Stops $stops)) '7: a walk from under the Specrew user home stops there and takes nothing'
        Check ((Find-DispatcherSpecrewRoot -Start (Join-Path $profileDir 'proj/src') -Stops $stops) -eq (Join-Path $profileDir 'proj')) '7: a project under the OS profile folder resolves'
        Check ($null -eq (Find-DispatcherSpecrewRoot -Start $profileDir -Stops $stops)) '7: the OS profile folder itself is not a project'
        $noOverride = @(Get-DispatcherWalkStops -UserHomeOverride '' -OsProfile $profileDir)
        Check ($noOverride.Count -ge 1 -and ($noOverride -contains [IO.Path]::GetFullPath($profileDir).TrimEnd([IO.Path]::DirectorySeparatorChar))) '7: with no override the Specrew user home is the OS profile folder'
    }
}
finally {
    if ($work.StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()), [StringComparison]::OrdinalIgnoreCase)) {
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    }
}
Check ((Get-HomeHookHashes) -ceq $homeBefore) 'no case changed the real home hook files'

if ($script:failures -gt 0) { throw ('dispatcher-self-gate: {0} assertion(s) failed' -f $script:failures) }
Write-Host 'dispatcher-self-gate: all assertions passed' -ForegroundColor Green
