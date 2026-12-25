#requires -Version 7.0
# specrew-test-home: not-a-writer - reads the Claude host manifest and the length test's text; runs no process and writes nothing
#
# Feature 207 T006 (E01, FR-002). The hook-command bound is MEASURED on the current Claude Code on Windows, with a
# margin, and recorded in the Claude host manifest; the length test and the hook health check read it from there.
#
# Measured before the fix: hosts/claude/host.psd1 records no bound; tests/unit/hook-command-length.tests.ps1 asserts
# half of cmd.exe's 8,191 characters (4,095), a number nobody measured against Claude Code, which refused an 8,052-
# character command and accepted a 1,620-character one.
#
# The shape (the reviewer session's ruling of 7 Dec): the bound is floor(0.8 x the largest accepted length) measured
# with this session's real environment plus one 8,000-character padding variable - the conservative one - and the
# record states both measurements, both environment sizes, the Claude Code version, the date and the refusal text.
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
$manifest = Import-PowerShellDataFile -LiteralPath (Join-Path $repoRoot 'hosts/claude/host.psd1')

Assert-True ($manifest.ContainsKey('HookCommandBound') -and $manifest.HookCommandBound -is [hashtable]) 'hosts/claude/host.psd1 records HookCommandBound'
if ($manifest.ContainsKey('HookCommandBound') -and $manifest.HookCommandBound -is [hashtable]) {
    $b = $manifest.HookCommandBound
    foreach ($field in 'Characters', 'Measure', 'FormulaLimit', 'ClaudeCodeVersion', 'MeasuredOn', 'Platform', 'Margin', 'LargestAccepted', 'SmallestRefused', 'EnvironmentCharacters', 'RealEnvironmentLargestAccepted', 'RealEnvironmentCharacters', 'RefusalText', 'HookShape', 'QuoteBackslashProbe') {
        Assert-True ($b.ContainsKey($field) -and -not [string]::IsNullOrWhiteSpace([string]$b[$field])) "HookCommandBound.$field is recorded"
    }
    if ($b.ContainsKey('Characters') -and $b.ContainsKey('LargestAccepted') -and $b.ContainsKey('Margin')) {
        Assert-True ([double]$b.Margin -eq 0.2) ("the margin is 20% (got {0})" -f $b.Margin)
        Assert-True ([int]$b.Characters -eq [int][math]::Floor(0.8 * [int]$b.LargestAccepted)) ("the bound is floor(0.8 x the largest accepted length at the padded environment): {0} = floor(0.8 x {1})" -f $b.Characters, $b.LargestAccepted)
    }
    if ($b.ContainsKey('LargestAccepted') -and $b.ContainsKey('SmallestRefused')) {
        Assert-True ([int]$b.SmallestRefused -gt [int]$b.LargestAccepted -and ([int]$b.SmallestRefused - [int]$b.LargestAccepted) -le 16) ("the padded search converged within 16 characters ({0} accepted, {1} refused)" -f $b.LargestAccepted, $b.SmallestRefused)
    }
    if ($b.ContainsKey('EnvironmentCharacters') -and $b.ContainsKey('RealEnvironmentCharacters')) {
        Assert-True ([int]$b.EnvironmentCharacters -gt [int]$b.RealEnvironmentCharacters) 'the bound comes from the padded environment, the larger of the two'
    }
    # The reviewer session's ruling after the binary read (7 Dec): the hook path checks "UTF-8 bytes + count of '"' +
    # count of '\' <= 8000", so the bound is on that measure, and the measurement must have found the boundary there.
    if ($b.ContainsKey('FormulaLimit') -and $b.ContainsKey('LargestAccepted') -and $b.ContainsKey('SmallestRefused')) {
        Assert-True ([int]$b.LargestAccepted -le [int]$b.FormulaLimit -and [int]$b.SmallestRefused -gt [int]$b.FormulaLimit) ("the measured boundary sits at the formula's limit ({0} accepted, {1} refused, limit {2})" -f $b.LargestAccepted, $b.SmallestRefused, $b.FormulaLimit)
    }
    if ($b.ContainsKey('Measure')) {
        Assert-True ([string]$b.Measure -match '(?i)utf-?8' -and [string]$b.Measure -match '"' -and [string]$b.Measure -match '\\') ("the bound's measure names UTF-8 bytes, quotes and backslashes (got '{0}')" -f $b.Measure)
    }
    if ($b.ContainsKey('MeasuredOn')) {
        Assert-True ([string]$b.MeasuredOn -match '^\d{4}-\d{2}-\d{2}$') ("MeasuredOn is a date (got '{0}')" -f $b.MeasuredOn)
    }
    if ($b.ContainsKey('Platform')) {
        Assert-True ([string]$b.Platform -eq 'windows') ("the bound was measured on Windows (got '{0}')" -f $b.Platform)
    }
}

$lengthTest = [IO.File]::ReadAllText((Join-Path $repoRoot 'tests/unit/hook-command-length.tests.ps1'))
Assert-True ($lengthTest -match 'HookCommandBound') 'tests/unit/hook-command-length.tests.ps1 reads the recorded bound from the host manifest'
Assert-True ($lengthTest -match 'Get-HookCommandMeasure' -and $lengthTest -match "hostKind -eq 'claude'") 'tests/unit/hook-command-length.tests.ps1 checks the Claude host''s commands on the bound''s measure (Get-HookCommandMeasure), not on raw characters'

if ($script:Failures.Count -gt 0) {
    Write-Host ("hook-command bound: {0} of {1} assertions failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
    exit 1
}
Write-Host ("hook-command bound: all {0} assertions pass" -f $script:AssertionCount) -ForegroundColor Green
exit 0
