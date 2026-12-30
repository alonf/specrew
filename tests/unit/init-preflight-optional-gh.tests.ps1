# Feature 207 iteration 002 T022 (FR-073, iteration 002's DRIFT-033): `specrew init` DOES NOT STOP BECAUSE THE GITHUB
# COMMAND-LINE TOOL (gh) IS NOT INSTALLED.
#
# What a person met on 0.40.0-beta44 with gh off the PATH: init printed "Missing required dependencies:", under it the
# gh line marked "(optional but recommended)", then "Install all required dependencies before running specrew init."
# and ended with exit 4. The documentation calls gh optional. The stop is as old as the 0.27.6 baseline.
#
# The decision was written inline in scripts/specrew-init.ps1, where no test could reach it without running init. It is
# now a function beside the dependency check, in scripts/init/preflight.ps1, and init calls it:
#   - Get-PreFlightDependencyVerdict: which results of the check stop init, and which are only reported;
#   - Write-PreFlightDependencyReport: prints the report and returns that verdict.
#
# This suite loads scripts/init/_utilities.ps1 and scripts/init/preflight.ps1 and calls the functions. It never runs
# init. Its groups:
#   1. a missing gh alone does not stop, is printed as optional and not under the required heading, and nothing throws
#      under strict mode when no tool is outdated (the inline comparison read the count of a filtered list that is
#      empty in exactly this case);
#   2. a missing required tool stops, with or without a missing gh, and gh is still printed as optional;
#   3. an outdated required tool stops; nothing missing and nothing outdated does not;
#   4. through the real check: with a PATH that holds no tool at all, the check lists gh as missing and the verdict
#      keeps it out of the required ones;
#   5. the init script calls the function and leaves init with exit 4 only on its verdict.
#
# What it does not show: that init as a whole goes through to its end without gh. That needs a run of init; CI's init
# steps run init with gh present, and the run with gh off the PATH is the real-host walk's.
#
# specrew-test-home: not-a-writer - loads scripts/init/preflight.ps1 and reads the text of scripts/specrew-init.ps1; it never runs init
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

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..')).Path
. (Join-Path $repoRoot 'scripts/init/_utilities.ps1')
. (Join-Path $repoRoot 'scripts/init/preflight.ps1')
Set-StrictMode -Version Latest   # as init runs: both helper files set it too

function New-Dep {
    param([string]$Tool, [string]$Current = 'not installed', [string]$Required = 'any')
    return [pscustomobject]@{ Tool = $Tool; Current = $Current; Required = $Required; Platform = 'Test'; InstallHint = "hint for $Tool" }
}
function New-Check {
    param([object[]]$Missing = @(), [object[]]$Outdated = @())
    return [pscustomobject]@{ MissingDeps = @($Missing); OutdatedDeps = @($Outdated); AllOk = (@($Missing).Count -eq 0 -and @($Outdated).Count -eq 0) }
}
function Get-Report {
    # The printed lines and the returned verdict of Write-PreFlightDependencyReport, or the error it threw.
    param($Check)
    $seen = [ordered]@{ Lines = @(); Verdict = $null; Error = '' }
    try {
        $all = @(& { Write-PreFlightDependencyReport -PreFlightCheck $Check } 6>&1)
        $seen.Lines = @($all | Where-Object { $_ -is [Management.Automation.InformationRecord] } | ForEach-Object { [string]$_.MessageData })
        $seen.Verdict = @($all | Where-Object { $_ -isnot [Management.Automation.InformationRecord] }) | Select-Object -Last 1
    }
    catch { $seen.Error = $_.Exception.Message }
    return [pscustomobject]$seen
}
function Get-Section {
    # The printed lines from a heading to the next heading (a line that ends with a colon) or the end.
    param([string[]]$Lines, [string]$Heading)
    $start = [Array]::IndexOf($Lines, $Heading)
    if ($start -lt 0) { return @() }
    $section = [Collections.Generic.List[string]]::new()
    for ($i = $start + 1; $i -lt $Lines.Count; $i++) {
        if ($Lines[$i].TrimEnd().EndsWith(':') -and -not $Lines[$i].StartsWith(' ')) { break }
        $section.Add($Lines[$i])
    }
    return $section.ToArray()
}

$required = 'Missing required dependencies:'
$stopLine = 'Install all required dependencies before running specrew init.'
$goLine = 'All required dependencies are installed.'
$have = [bool](Get-Command Get-PreFlightDependencyVerdict -ErrorAction SilentlyContinue) -and [bool](Get-Command Write-PreFlightDependencyReport -ErrorAction SilentlyContinue)
Assert-True $have 'the decision is a function beside the dependency check: Get-PreFlightDependencyVerdict and Write-PreFlightDependencyReport exist in scripts/init/preflight.ps1'

Write-Host '--- 1. a missing gh alone'
$report = Get-Report (New-Check -Missing @(New-Dep gh -Required 'any (optional)'))
Assert-True (-not $report.Error) "with gh missing and nothing outdated the report does not throw under strict mode ($($report.Error))"
Assert-True ($null -ne $report.Verdict -and -not [bool]$report.Verdict.Stops) 'a missing gh alone does not stop init'
Assert-True ($null -ne $report.Verdict -and @($report.Verdict.RequiredMissing).Count -eq 0 -and @(@($report.Verdict.OptionalMissing) | ForEach-Object { $_.Tool }) -join ',' -eq 'gh') 'the verdict lists gh as optional and nothing as required'
Assert-True ($report.Lines -notcontains $required -and $report.Lines -notcontains $stopLine) "nothing is printed under the required heading and init is not told to stop ($($report.Lines -join ' | '))"
$optionalHeading = @($report.Lines | Where-Object { $_ -match '^Optional tools not found' })
Assert-True ($optionalHeading.Count -eq 1 -and @(Get-Section -Lines $report.Lines -Heading $optionalHeading[0] | Where-Object { $_ -match '\bgh\b.*optional but recommended' }).Count -eq 1) 'gh is printed once, under a heading that calls it optional, with the words "optional but recommended"'
Assert-True (@($report.Lines | Where-Object { $_ -match 'hint for gh' }).Count -eq 1) 'the install hint for gh is still printed'
Assert-True ($report.Lines -contains $goLine) 'and the report ends with "All required dependencies are installed."'

Write-Host '--- 2. a missing required tool'
$report = Get-Report (New-Check -Missing @(New-Dep uv))
Assert-True (-not $report.Error -and $null -ne $report.Verdict -and [bool]$report.Verdict.Stops) "a missing required tool stops init ($($report.Error))"
Assert-True ($report.Lines -contains $required -and @(Get-Section -Lines $report.Lines -Heading $required | Where-Object { $_ -match '^\s+\[Test\] uv\b' }).Count -eq 1 -and $report.Lines -contains $stopLine -and $report.Lines -notcontains $goLine) (
    "it is printed under the required heading, and init is told to stop ($($report.Lines -join ' | '))")
$report = Get-Report (New-Check -Missing @((New-Dep uv), (New-Dep gh -Required 'any (optional)')))
Assert-True (-not $report.Error -and $null -ne $report.Verdict -and [bool]$report.Verdict.Stops) "a missing required tool with a missing gh stops init ($($report.Error))"
$requiredSection = @(Get-Section -Lines $report.Lines -Heading $required)
$optionalHeading = @($report.Lines | Where-Object { $_ -match '^Optional tools not found' })
Assert-True (@($requiredSection | Where-Object { $_ -match '^\s+\[Test\] uv\b' }).Count -eq 1 -and @($requiredSection | Where-Object { $_ -match '\[Test\] gh\b' }).Count -eq 0 -and $optionalHeading.Count -eq 1 -and
    @(Get-Section -Lines $report.Lines -Heading $optionalHeading[0] | Where-Object { $_ -match '\bgh\b.*optional but recommended' }).Count -eq 1) (
    "the required tool is under the required heading and gh is under the optional one, not under the required one ($($report.Lines -join ' | '))")

Write-Host '--- 3. outdated tools, and nothing to report'
$report = Get-Report (New-Check -Outdated @(New-Dep Node.js -Current 'v22.1.0' -Required '24.0+'))
Assert-True (-not $report.Error -and $null -ne $report.Verdict -and [bool]$report.Verdict.Stops -and $report.Lines -contains 'Outdated dependencies:' -and $report.Lines -contains $stopLine) (
    "an outdated required tool stops init and is printed under the outdated heading ($($report.Error) $($report.Lines -join ' | '))")
$report = Get-Report (New-Check -Outdated @(New-Dep gh -Current '1.0.0' -Required 'any (optional)'))
Assert-True (-not $report.Error -and $null -ne $report.Verdict -and -not [bool]$report.Verdict.Stops) "an outdated gh does not stop init, as before ($($report.Error))"
$report = Get-Report (New-Check)
Assert-True (-not $report.Error -and $null -ne $report.Verdict -and -not [bool]$report.Verdict.Stops -and ($report.Lines -join '|') -eq $goLine) (
    "with nothing missing and nothing outdated the report is the one line that all required dependencies are installed ($($report.Error) $($report.Lines -join ' | '))")

Write-Host '--- 4. through the real check, with a PATH that holds no tool'
$emptyPath = Join-Path ([IO.Path]::GetTempPath()) ('specrew-preflight-empty-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
[IO.Directory]::CreateDirectory($emptyPath) | Out-Null
$savedPath = $env:PATH
$real = $null; $realVerdict = $null; $realError = ''
try {
    $env:PATH = $emptyPath
    $real = Test-PreFlightDependencies -IncludeOptional
    if ($have) { $realVerdict = Get-PreFlightDependencyVerdict -PreFlightCheck $real }
}
catch { $realError = $_.Exception.Message }
finally {
    $env:PATH = $savedPath
    [IO.Directory]::Delete($emptyPath)
}
Assert-True (-not $realError -and $null -ne $real -and @($real.MissingDeps | Where-Object { $_.Tool -eq 'gh' }).Count -eq 1 -and @($real.MissingDeps | Where-Object { $_.Tool -eq 'uv' }).Count -eq 1) (
    "the check lists gh and uv as missing when no tool is on the PATH ($realError)")
Assert-True ($null -ne $realVerdict -and [bool]$realVerdict.Stops -and @($realVerdict.RequiredMissing | Where-Object { $_.Tool -eq 'gh' }).Count -eq 0 -and
    @($realVerdict.RequiredMissing | Where-Object { $_.Tool -eq 'uv' }).Count -eq 1 -and (@(@($realVerdict.OptionalMissing) | ForEach-Object { $_.Tool }) -join ',') -eq 'gh') (
    'the verdict on the real check stops for the required tools and keeps gh among the optional ones')

Write-Host '--- 5. the init script'
$initText = [IO.File]::ReadAllText((Join-Path $repoRoot 'scripts/specrew-init.ps1'))
Assert-True ([regex]::Matches($initText, 'Write-PreFlightDependencyReport\b').Count -eq 1 -and $initText -match '(?s)\$preFlightVerdict\s*=\s*Write-PreFlightDependencyReport\s+-PreFlightCheck\s+\$preFlightCheck.{0,200}?if\s*\(\s*\$preFlightVerdict\.Stops\s*\)\s*\{\s*exit 4\s*\}') (
    'scripts/specrew-init.ps1 calls the report once and leaves with exit 4 only when the verdict says stop')
Assert-True ($initText -notmatch 'MissingDeps\.Count' -and $initText -notmatch [regex]::Escape($required)) 'and it no longer decides inline from the count of missing tools, nor prints the required heading itself'

if ($script:Failures.Count -gt 0) {
    Write-Host ("init preflight, optional gh: {0} of {1} assertions failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
    exit 1
}
Write-Host ("init preflight, optional gh: all {0} assertions pass" -f $script:AssertionCount) -ForegroundColor Green
exit 0
