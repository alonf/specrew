# specrew-test-home: not-a-writer - builds its repositories under the system temporary directory and reads the repository.
#
# Feature 207 E133: specrew init wrote core.autocrlf and core.safecrlf into the project's repository without looking, over the user's own
# choice, global or local. It sets a value now only when git has none at any level, each on its own, and says what it set and why. The
# function is taken from the script; init itself is not run. git reads its user and system settings from files this suite makes.
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:failures = 0; $script:checks = 0
function Check([bool]$Condition, [string]$Label) {
    $script:checks++
    if ($Condition) { Write-Host "PASS: $Label" } else { $script:failures++; Write-Host "FAIL: $Label" -ForegroundColor Red }
}
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$initPath = Join-Path $repoRoot 'scripts/specrew-init.ps1'
$ast = [Management.Automation.Language.Parser]::ParseFile($initPath, [ref]$null, [ref]$null)
$function = @($ast.FindAll({ param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -ceq 'Set-ProjectGitLineEndings' }, $true))
if ($function.Count -eq 1) { . ([scriptblock]::Create($function[0].Extent.Text)) }
else {
    # Before the function existed, the step was part of the script: the same lines, so that the checks below describe what it did.
    function Set-ProjectGitLineEndings([string]$ProjectPath, [switch]$DryRun) {
        if ($DryRun) { return 'would set local core.safecrlf + core.autocrlf to suppress CRLF warnings' }
        $value = if ($IsWindows) { 'true' } else { 'input' }
        & git -C $ProjectPath config --local core.safecrlf false 2>$null; & git -C $ProjectPath config --local core.autocrlf $value 2>$null; $global:LASTEXITCODE = 0
        return "set local core.safecrlf=false + core.autocrlf=$value to suppress harmless CRLF warnings on first commit"
    }
}
$base = Join-Path ([IO.Path]::GetTempPath()) ('e133g-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
$saved = @{}; foreach ($name in @('GIT_CONFIG_GLOBAL', 'GIT_CONFIG_SYSTEM')) { $saved[$name] = [Environment]::GetEnvironmentVariable($name) }
$default = if ($IsWindows) { 'true' } else { 'input' }
$script:made = 0
function Invoke-Case([string]$System = '', [string]$Global = '', [string]$Local = '', [switch]$DryRun, [switch]$Broken) {
    # One new repository. Each text holds lines for the [core] section of the system, the user's or the repository's settings.
    $script:made++; $root = Join-Path $base $script:made; $project = Join-Path $root 'project'
    [IO.Directory]::CreateDirectory($project) | Out-Null
    foreach ($row in @(@('GIT_CONFIG_SYSTEM', $System), @('GIT_CONFIG_GLOBAL', $Global))) {
        $file = Join-Path $root $row[0]; [IO.File]::WriteAllText($file, "[core]`n$($row[1])`n"); [Environment]::SetEnvironmentVariable($row[0], $file)
    }
    & git -C $project init --quiet 2>$null
    $config = Join-Path $project '.git/config'
    if ($Local) { [IO.File]::AppendAllText($config, "[core]`n$Local`n") }
    if ($Broken) { [IO.File]::AppendAllText($env:GIT_CONFIG_GLOBAL, "[broken`n") }
    $before = [IO.File]::ReadAllText($config)
    $says = (@(Set-ProjectGitLineEndings -ProjectPath $project -DryRun:$DryRun) | ForEach-Object { [string]$_ }) -join ' | '
    $left = $global:LASTEXITCODE; $unchanged = [IO.File]::ReadAllText($config) -ceq $before
    if ($Broken) { return [pscustomobject]@{ Says = $says; Unchanged = $unchanged } }
    return [pscustomobject]@{
        Says = $says; Unchanged = $unchanged; ExitCode = $left
        LocalAutocrlf = (@(& git -C $project config --local --get-all core.autocrlf) -join ','); LocalSafecrlf = (@(& git -C $project config --local --get-all core.safecrlf) -join ',')
        Autocrlf = (@(& git -C $project config --get core.autocrlf) -join ','); Safecrlf = (@(& git -C $project config --get core.safecrlf) -join ',')
    }
}
try {
    Write-Host '--- git has no value ---'
    $r = Invoke-Case
    Check ($r.LocalAutocrlf -ceq $default -and $r.LocalSafecrlf -ceq 'false') "both are set in the repository (autocrlf '$($r.LocalAutocrlf)', safecrlf '$($r.LocalSafecrlf)')"
    Check ($r.Says -match "core\.autocrlf=$default" -and $r.Says -match 'core\.safecrlf=false' -and $r.Says -match 'this repository only' -and $r.Says -match 'git had no value') "the message names both values, that they are for this repository only, and why ($($r.Says))"
    Check ($r.ExitCode -eq 0) "no exit code of git is left behind (got $($r.ExitCode))"
    $r = Invoke-Case -DryRun
    Check ($r.Unchanged -and $r.Says -match 'would set core\.autocrlf') "[dry run] nothing is written, and it says what it would set ($($r.Says))"

    Write-Host '--- The user has a value ---'
    foreach ($level in @('System', 'Global', 'Local')) {
        foreach ($value in @('false', 'input', 'true')) {
            $settings = @{ $level = "autocrlf = $value" }
            $r = Invoke-Case @settings
            $local = if ($level -ceq 'Local') { $value } else { '' }
            Check ($r.Autocrlf -ceq $value -and $r.LocalAutocrlf -ceq $local) "[core.autocrlf=$value, $level] it stays, and nothing is added to the repository (got '$($r.Autocrlf)', local '$($r.LocalAutocrlf)')"
            Check ($r.LocalSafecrlf -ceq 'false') "[core.autocrlf=$value, $level] core.safecrlf has no value and is set"
        }
        foreach ($value in @('true', 'warn')) {
            $settings = @{ $level = "safecrlf = $value" }
            $r = Invoke-Case @settings
            $local = if ($level -ceq 'Local') { $value } else { '' }
            Check ($r.Safecrlf -ceq $value -and $r.LocalSafecrlf -ceq $local) "[core.safecrlf=$value, $level] it stays, and nothing is added to the repository (got '$($r.Safecrlf)', local '$($r.LocalSafecrlf)')"
            Check ($r.LocalAutocrlf -ceq $default) "[core.safecrlf=$value, $level] core.autocrlf has no value and is set"
        }
    }
    $r = Invoke-Case -Global "autocrlf = input`nsafecrlf = warn"
    Check ($r.Unchanged) '[both have a value] the repository''s settings file is not touched'
    Check ($r.Says -match 'core\.autocrlf=input' -and $r.Says -match 'core\.safecrlf=warn' -and $r.Says -match 'left' -and $r.Says -notmatch '\bset core') "[both have a value] the message says they were left as they are ($($r.Says))"
    $r = Invoke-Case -Global 'autocrlf ='
    Check ($r.LocalAutocrlf -eq '') '[an empty value] it is a value too, and it stays'
    $r = Invoke-Case -Local "autocrlf = input`n`tautocrlf = false"
    Check ($r.LocalAutocrlf -ceq 'input,false') "[two values] both stay (got '$($r.LocalAutocrlf)')"

    Write-Host '--- git cannot read its settings ---'
    $r = Invoke-Case -Global 'autocrlf = true' -Broken
    Check ($r.Unchanged -and $r.Says -match 'could not read') "nothing is written, and it says so ($($r.Says))"

    $calls = @($ast.FindAll({ param($node) $node -is [Management.Automation.Language.CommandAst] }, $true))
    Check (@($calls | Where-Object { $_.GetCommandName() -ceq 'Set-ProjectGitLineEndings' }).Count -eq 1) 'init uses the function'
    Check (@($calls | Where-Object { $_.Extent.Text -match '(?s)^& git\b.*\bconfig\b.*crlf' }).Count -eq 0) 'init writes the two settings nowhere else'
}
finally {
    foreach ($name in $saved.Keys) { [Environment]::SetEnvironmentVariable($name, $saved[$name]) }
    if (Test-Path -LiteralPath $base) {
        Get-ChildItem -LiteralPath $base -Recurse -Force -File | Where-Object { $_.IsReadOnly } | ForEach-Object { $_.IsReadOnly = $false }
        Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
    }
}
Write-Host "$($script:checks) checks, $($script:failures) failed"
if ($script:failures -gt 0) { exit 1 }
exit 0
