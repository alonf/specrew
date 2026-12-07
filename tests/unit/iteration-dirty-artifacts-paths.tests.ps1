#requires -Version 7.0
# specrew-test-home: not-a-writer - extracts two validator functions from their AST and runs them on a temp git repository; runs no Specrew entry point
#
# Feature 207 round 2 sweep (reader 5; the reviewer session's ruling, with finding-711a4cc7460f83fa, rework on T011).
# Get-IterationDirtyCanonicalArtifacts (validate-governance.ps1) read plain `git status --porcelain`: a path with a space
# or a non-ASCII character came back quoted (and the non-ASCII part octal-escaped), so an iteration record under such a
# feature folder never matched its canonical path and its uncommitted change went unseen.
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
. (Join-Path $repoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
$validatorAst = [Management.Automation.Language.Parser]::ParseFile((Join-Path $repoRoot 'extensions/specrew-speckit/scripts/validate-governance.ps1'), [ref]$null, [ref]$null)
foreach ($name in 'Get-IterationCanonicalArtifactRelativePaths', 'Get-IterationDirtyCanonicalArtifacts') {
    $fn = $validatorAst.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name }, $true)
    if ($null -eq $fn) { Write-Host "FAIL: $name is not in the validator"; exit 1 }
    . ([scriptblock]::Create($fn.Extent.Text))
}

$work = Join-Path ([IO.Path]::GetTempPath()) ('f207-r5-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
try {
    [IO.Directory]::CreateDirectory($work) | Out-Null
    $null = & git -C $work init --quiet 2>&1
    $null = & git -C $work config user.email 'test@example.com'
    $null = & git -C $work config user.name 'Test'
    $null = & git -C $work config core.autocrlf false
    $features = [ordered]@{
        'ASCII feature folder (control)'          = 'specs/001-plain/iterations/001'
        'feature folder with a space and an i-diaeresis' = ('specs/002-my na' + [char]0x00EF + 've/iterations/001')
    }
    foreach ($relative in $features.Values) {
        $dir = Join-Path $work $relative
        [IO.Directory]::CreateDirectory($dir) | Out-Null
        foreach ($record in 'plan.md', 'state.md') { [IO.File]::WriteAllText((Join-Path $dir $record), "# $record`n", [Text.UTF8Encoding]::new($false)) }
    }
    $null = & git -C $work add -A 2>&1
    $null = & git -C $work commit --quiet -m fixture 2>&1
    foreach ($case in $features.GetEnumerator()) {
        $dir = Join-Path $work $case.Value
        [IO.File]::WriteAllText((Join-Path $dir 'state.md'), "# state.md changed`n", [Text.UTF8Encoding]::new($false))
        $dirty = @(Get-IterationDirtyCanonicalArtifacts -IterationDirectory $dir -ProjectRoot $work)
        $expected = $case.Value + '/state.md'
        Assert-True ($dirty.Count -eq 1 -and [string]$dirty[0].Path -ceq $expected) ("{0}: the uncommitted state.md is found under its literal path (got: {1})" -f $case.Key, ((@($dirty) | ForEach-Object { "[$($_.Status)]$($_.Path)" }) -join ' '))
    }
}
finally {
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($script:Failures.Count -gt 0) {
    Write-Host ("iteration dirty artifacts paths: {0} of {1} assertions failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
    exit 1
}
Write-Host ("iteration dirty artifacts paths: all {0} assertions pass" -f $script:AssertionCount) -ForegroundColor Green
exit 0
