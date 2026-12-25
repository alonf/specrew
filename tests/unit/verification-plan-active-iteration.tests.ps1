#requires -Version 7.0
# specrew-test-home: not-a-writer - runs the verification plan's governance command in a temp folder against a stand-in validator that records its arguments; runs no Specrew entry point
#
# Feature 207 T003 (E04, FR-045). The verification plan's governance command validates the active iteration, found
# from the project's session state (.specrew/start-context.json), and validates the changed scope when no iteration
# is active there or the file is absent (it is not committed, so a review copy and a sweep worktree have none).
#
# Measured before the fix: the command named one iteration by path, feature 203's iteration 001, which 203's closeout
# sealed; every plan since 199 has carried such a command, and each was re-pointed by hand after a round failed on it
# (203 DRIFT-008, 202 DRIFT-011).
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

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$planPath = Join-Path $repoRoot '.specrew/verification-plan.json'
$plan = [IO.File]::ReadAllText($planPath) | ConvertFrom-Json
$validatorPattern = 'validate-governance\.ps1'
$governance = @($plan.commands | Where-Object { (@($_.arguments) -join ' ') -match $validatorPattern })

Write-Host 'Case 1: the plan has one governance command, and it names no iteration by path'
Assert-True ($governance.Count -eq 1) ("the plan has exactly one command that runs validate-governance.ps1 (found {0})" -f $governance.Count)
foreach ($command in $governance) {
    $text = @($command.arguments) -join ' '
    Assert-True ($text -notmatch 'specs/[^ ''"]+/iterations/\d+') ("{0}: names no iteration by path (a fixed path turns red when that iteration is sealed)" -f $command.command_id)
    Assert-True ([string]$command.command_id -notmatch '\d{3}$') ("{0}: its id names no feature" -f $command.command_id)
    Assert-True ([string]$command.label -match 'start-context' -and [string]$command.label -match 'changed') ("{0}: its label says it reads the session state and falls back to the changed scope" -f $command.command_id)
}

$suiteRelative = 'tests/unit/verification-plan-active-iteration.tests.ps1'
$lane = @($plan.commands | Where-Object { $_.command_id -eq 'f207-i001-suites' })
Assert-True ($lane.Count -eq 1 -and (@($lane[0].arguments) -join ' ') -match [regex]::Escape($suiteRelative)) "lane f207-i001-suites runs this suite"

if ($governance.Count -ne 1) {
    Write-Host ("verification-plan active iteration: {0} of {1} assertions failed (the behaviour cases need one governance command)" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
    exit 1
}
$command = $governance[0]

# The stand-in sits at every path a governance command may name for the validator; it records the parameters it was
# given and exits with the code the case asks for.
$standIn = @'
param([string]$ProjectPath, [string[]]$IterationPath, [switch]$ChangedOnly, [switch]$FullRun, [switch]$NoCacheRead, [switch]$NoParallel)
$record = [ordered]@{ ProjectPath = $ProjectPath; IterationPath = @($IterationPath); ChangedOnly = [bool]$ChangedOnly; FullRun = [bool]$FullRun; NoCacheRead = [bool]$NoCacheRead }
[IO.File]::WriteAllText((Join-Path (Get-Location).Path 'standin-record.json'), ($record | ConvertTo-Json -Compress))
Write-Host 'stand-in validator ran'
exit ([int]$env:F207_T003_STANDIN_EXIT)
'@

$work = Join-Path ([IO.Path]::GetTempPath()) ('f207-t003-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
function Invoke-GovernanceCase {
    # $StartContext is an object so that $null means "no file": a [string] parameter turns $null into '', and the case
    # then wrote an empty file instead (found while making T003 green).
    param([string]$Name, [AllowNull()][object]$StartContext, [string[]]$IterationFolders = @(), [int]$ExitCode = 0)
    $root = Join-Path $work $Name
    foreach ($relative in 'extensions/specrew-speckit/scripts', '.specify/extensions/specrew-speckit/scripts') {
        $dir = Join-Path $root $relative
        [IO.Directory]::CreateDirectory($dir) | Out-Null
        [IO.File]::WriteAllText((Join-Path $dir 'validate-governance.ps1'), $standIn)
    }
    [IO.Directory]::CreateDirectory((Join-Path $root '.specrew')) | Out-Null
    $contextPath = Join-Path $root '.specrew/start-context.json'
    if ($null -ne $StartContext) { [IO.File]::WriteAllText($contextPath, [string]$StartContext) }
    if (($null -eq $StartContext) -ne (-not (Test-Path -LiteralPath $contextPath))) { throw "case ${Name}: the fixture's session state file is not as the case asks" }
    foreach ($folder in $IterationFolders) {
        $dir = Join-Path $root $folder
        [IO.Directory]::CreateDirectory($dir) | Out-Null
        [IO.File]::WriteAllText((Join-Path $dir 'plan.md'), "# Iteration Plan`n")
    }
    $env:F207_T003_STANDIN_EXIT = [string]$ExitCode
    Push-Location -LiteralPath $root
    try {
        $output = @(& ([string]$command.executable) @(@($command.arguments) | ForEach-Object { [string]$_ }) *>&1 | ForEach-Object { [string]$_ })
        $code = $LASTEXITCODE
    }
    finally {
        Pop-Location
        Remove-Item Env:F207_T003_STANDIN_EXIT -ErrorAction SilentlyContinue
    }
    $recordPath = Join-Path $root 'standin-record.json'
    $record = if (Test-Path -LiteralPath $recordPath) { [IO.File]::ReadAllText($recordPath) | ConvertFrom-Json } else { $null }
    return [pscustomobject]@{ Output = $output; ExitCode = $code; Record = $record }
}

function Get-StartContextJson([bool]$Active, [string]$Feature, [string]$Iteration) {
    return ([ordered]@{ schema = 'v1'; session_state = [ordered]@{ active = $Active; boundary_type = 'before-implement'; feature_ref = $Feature; iteration_number = $Iteration } } | ConvertTo-Json -Depth 4)
}

try {
    Write-Host 'Case 2: an active iteration in the session state is the one validated'
    $r = Invoke-GovernanceCase -Name 'active' -StartContext (Get-StartContextJson -Active $true -Feature '990-active-fixture' -Iteration '002') -IterationFolders @('specs/990-active-fixture/iterations/001', 'specs/990-active-fixture/iterations/002')
    Assert-True ($null -ne $r.Record) "active: the validator ran (output: $($r.Output -join ' | '))"
    if ($null -ne $r.Record) {
        Assert-True ((@($r.Record.IterationPath) -join ',') -eq 'specs/990-active-fixture/iterations/002') ("active: it validates specs/990-active-fixture/iterations/002 (got '{0}')" -f (@($r.Record.IterationPath) -join ','))
        Assert-True (-not $r.Record.ChangedOnly) 'active: not the changed scope'
        Assert-True ([bool]$r.Record.NoCacheRead) 'active: -NoCacheRead is kept'
        Assert-True ([string]$r.Record.ProjectPath -eq '.') 'active: the project is the working folder'
    }
    Assert-True ($r.ExitCode -eq 0) "active: exit 0 when the validator passes (got $($r.ExitCode))"
    Assert-True ((@($r.Output) -join "`n") -match '990-active-fixture/iterations/002' -and (@($r.Output) -join "`n") -match 'start-context') 'active: its output names the iteration and where it was found'

    Write-Host 'Case 3: no session state file (a review copy or a sweep worktree) validates the changed scope'
    $r = Invoke-GovernanceCase -Name 'absent' -StartContext $null -IterationFolders @('specs/203-sealed-fixture/iterations/001')
    Assert-True ($null -ne $r.Record) "absent: the validator ran (output: $($r.Output -join ' | '))"
    if ($null -ne $r.Record) {
        Assert-True ([bool]$r.Record.ChangedOnly) 'absent: -ChangedOnly'
        Assert-True (@($r.Record.IterationPath | Where-Object { $_ }).Count -eq 0) ("absent: no iteration path (got '{0}')" -f (@($r.Record.IterationPath) -join ','))
        Assert-True ([bool]$r.Record.NoCacheRead) 'absent: -NoCacheRead is kept'
    }
    Assert-True ((@($r.Output) -join "`n") -match 'changed scope' -and (@($r.Output) -join "`n") -match 'no \.specrew/start-context\.json') 'absent: its output says it validates the changed scope because there is no session state file'

    Write-Host 'Case 3b: an empty session state file validates the changed scope'
    $r = Invoke-GovernanceCase -Name 'empty' -StartContext '' -IterationFolders @()
    Assert-True ($null -ne $r.Record -and [bool]$r.Record.ChangedOnly -and (@($r.Output) -join "`n") -match 'changed scope') 'empty: -ChangedOnly, and its output says so'

    Write-Host 'Case 4: a session with no active iteration validates the changed scope'
    $r = Invoke-GovernanceCase -Name 'inactive' -StartContext (Get-StartContextJson -Active $false -Feature '990-active-fixture' -Iteration '001') -IterationFolders @('specs/990-active-fixture/iterations/001')
    Assert-True ($null -ne $r.Record -and [bool]$r.Record.ChangedOnly -and @($r.Record.IterationPath | Where-Object { $_ }).Count -eq 0) 'inactive: -ChangedOnly, no iteration path'

    Write-Host 'Case 5: an active iteration whose folder is not in the tree validates the changed scope and says so'
    $r = Invoke-GovernanceCase -Name 'missing' -StartContext (Get-StartContextJson -Active $true -Feature '990-active-fixture' -Iteration '003') -IterationFolders @('specs/990-active-fixture/iterations/001')
    Assert-True ($null -ne $r.Record -and [bool]$r.Record.ChangedOnly) 'missing: -ChangedOnly'
    Assert-True ((@($r.Output) -join "`n") -match '990-active-fixture/iterations/003') 'missing: its output names the iteration it could not find'

    Write-Host 'Case 6: an unreadable session state file validates the changed scope and says so'
    $r = Invoke-GovernanceCase -Name 'unreadable' -StartContext '{ not json' -IterationFolders @()
    Assert-True ($null -ne $r.Record -and [bool]$r.Record.ChangedOnly) 'unreadable: -ChangedOnly'
    Assert-True ((@($r.Output) -join "`n") -match 'could not be read') 'unreadable: its output says the file could not be read'

    Write-Host "Case 7: a feature reference that would leave the specs folder is not used"
    $r = Invoke-GovernanceCase -Name 'escape' -StartContext (Get-StartContextJson -Active $true -Feature '../outside' -Iteration '001') -IterationFolders @('outside/iterations/001')
    Assert-True ($null -ne $r.Record -and [bool]$r.Record.ChangedOnly) 'escape: -ChangedOnly, the reference is not followed'

    Write-Host "Case 8: the validator's exit code is the command's"
    $r = Invoke-GovernanceCase -Name 'red-active' -StartContext (Get-StartContextJson -Active $true -Feature '990-active-fixture' -Iteration '001') -IterationFolders @('specs/990-active-fixture/iterations/001') -ExitCode 3
    Assert-True ($r.ExitCode -eq 3) "red-active: exit 3 (got $($r.ExitCode))"
    $r = Invoke-GovernanceCase -Name 'red-changed' -StartContext $null -ExitCode 4
    Assert-True ($r.ExitCode -eq 4) "red-changed: exit 4 (got $($r.ExitCode))"
}
finally {
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($script:Failures.Count -gt 0) {
    Write-Host ("verification-plan active iteration: {0} of {1} assertions failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
    exit 1
}
Write-Host ("verification-plan active iteration: all {0} assertions pass" -f $script:AssertionCount) -ForegroundColor Green
exit 0
