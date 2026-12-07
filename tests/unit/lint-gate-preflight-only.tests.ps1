#requires -Version 7.0
# specrew-test-home: not-a-writer - runs the boundary sync in preflight-only mode, and the lint gate, in a temp git repository with a recording stand-in for npx; runs no npm and no Specrew entry point
#
# Feature 207 T012 (E44, FR-050). A boundary sync run in its preflight-only mode MUST change no file; its lint step MUST
# report and repair nothing in that mode.
#
# Measured before the fix: Invoke-SpecrewBoundaryStateSync ran Invoke-PreBoundaryMarkdownLintGate - markdownlint with
# --fix - BEFORE its preflight-only return, so a preflight-only run repaired Markdown files in the project.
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
. (Join-Path $repoRoot 'scripts/internal/sync-boundary-state.ps1')

$work = Join-Path ([IO.Path]::GetTempPath()) ('f207-t012-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$project = Join-Path $work 'project'
[IO.Directory]::CreateDirectory($project) | Out-Null

# The stand-in: the fix pass repairs "#Heading" to "# Heading"; the check pass reports each "#Heading" line as MD018.
$script:Calls = [Collections.Generic.List[object]]::new()
function npx {
    $argList = @($args | ForEach-Object { [string]$_ })
    $script:Calls.Add([pscustomobject]@{ Args = $argList })
    $global:LASTEXITCODE = 0
    $files = @($argList | Where-Object { $_ -match '\.md$' })
    if ($argList -contains '--fix') {
        foreach ($rel in $files) {
            $path = Join-Path (Get-Location).Path $rel
            $text = [IO.File]::ReadAllText($path)
            $fixed = $text -replace '(?m)^#(?=[A-Za-z])', '# '
            if ($fixed -cne $text) { [IO.File]::WriteAllText($path, $fixed, [Text.UTF8Encoding]::new($false)) }
        }
        return
    }
    foreach ($rel in $files) {
        $lines = [IO.File]::ReadAllLines((Join-Path (Get-Location).Path $rel))
        for ($n = 0; $n -lt $lines.Count; $n++) {
            if ($lines[$n] -match '^#[A-Za-z]') { Write-Output ('{0}:{1} error MD018/no-missing-space-atx No space after hash on atx style heading' -f $rel, ($n + 1)); $global:LASTEXITCODE = 1 }
        }
    }
}

function Invoke-FixtureGit { param([Parameter(ValueFromRemainingArguments)][string[]]$GitArgs) $null = & git -C $project @GitArgs 2>&1; if ($LASTEXITCODE -ne 0) { throw "git $($GitArgs -join ' ') failed" } }
function Write-FixtureFile { param([string]$Relative, [string]$Text) $p = Join-Path $project $Relative; [IO.Directory]::CreateDirectory((Split-Path -Parent $p)) | Out-Null; [IO.File]::WriteAllText($p, $Text, [Text.UTF8Encoding]::new($false)) }
function Get-TreeSnapshot {
    # Every file and folder under the project except .git, with each file's hash: a created folder is a change too.
    $entries = foreach ($item in Get-ChildItem -LiteralPath $project -Recurse -Force | Where-Object { $_.FullName -notmatch '[\\/]\.git([\\/]|$)' }) {
        $rel = [IO.Path]::GetRelativePath($project, $item.FullName).Replace('\', '/')
        if ($item.PSIsContainer) { "dir  $rel" } else { "file $rel $((Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256).Hash)" }
    }
    return (@($entries | Sort-Object) -join "`n")
}

try {
    Invoke-FixtureGit init --quiet -b main
    Invoke-FixtureGit config user.email 'test@example.com'
    Invoke-FixtureGit config user.name 'Test'
    Invoke-FixtureGit config core.autocrlf false
    Write-FixtureFile 'README.md' "#Fixable readme`n"
    Write-FixtureFile 'docs/guide.md' "# Guide`n`n#Fixable section`n"
    Invoke-FixtureGit add -A
    Invoke-FixtureGit commit --quiet -m fixture
    $changed = @('README.md', 'docs/guide.md') | ForEach-Object { Join-Path $project $_ }
    function Get-ChangedMarkdownFiles { param([string]$ProjectRoot) return $changed }

    Write-Host 'Case 1: a preflight-only sync changes no file'
    $before = Get-TreeSnapshot
    $syncError = $null
    $syncResult = $null
    try { $syncResult = Invoke-SpecrewBoundaryStateSync -ProjectPath $project -BoundaryType clarify -PreflightOnly 3>$null 2>$null } catch { $syncError = $_.Exception.Message }
    Assert-True ($null -eq $syncError) ("the preflight-only sync completes (got: {0})" -f $syncError)
    $after = Get-TreeSnapshot
    $diff = @(Compare-Object @($before -split "`n") @($after -split "`n") | ForEach-Object { '{0} {1}' -f $_.SideIndicator, $_.InputObject })
    Assert-True ($diff.Count -eq 0) ("no file or folder in the project changed (changes: {0})" -f ($diff -join '; '))
    Assert-True (@($script:Calls | Where-Object { $_.Args -contains '--fix' }).Count -eq 0) ("no lint launch carried --fix ({0} did)" -f @($script:Calls | Where-Object { $_.Args -contains '--fix' }).Count)
    Assert-True ($null -ne $syncResult -and $syncResult.PSObject.Properties['preflight_only'] -and $syncResult.preflight_only) 'the sync returned as a preflight-only run'

    Write-Host 'Case 2: in preflight-only mode the lint step reports what it found, and repairs nothing'
    $script:Calls.Clear()
    $reportError = $null
    $reportOut = @()
    try { $reportOut = @(Invoke-PreBoundaryMarkdownLintGate -ProjectPath $project -ReportOnly 3>&1 2>&1 | ForEach-Object { if ($_ -is [Management.Automation.WarningRecord]) { $_.Message } else { $_ } }) } catch { $reportError = $_.Exception.Message }
    Assert-True ($null -eq $reportError) ("the report-only lint step runs and does not refuse (got: {0})" -f $reportError)
    $reportText = (@($reportOut | Where-Object { $_ -is [string] }) -join "`n")
    Assert-True ($reportText -match 'README\.md:1' -and $reportText -match 'docs/guide\.md:3') ("it names what it found (got: {0})" -f $reportText)
    Assert-True ($reportText -match '(?i)nothing was repaired|repaired nothing') ("it says nothing was repaired (got: {0})" -f $reportText)
    Assert-True (@($script:Calls | Where-Object { $_.Args -contains '--fix' }).Count -eq 0 -and $script:Calls.Count -ge 1) ("it launched the check only ({0} launches, {1} with --fix)" -f $script:Calls.Count, @($script:Calls | Where-Object { $_.Args -contains '--fix' }).Count)
    $gateObject = @($reportOut | Where-Object { $_ -isnot [string] -and $_.PSObject.Properties['RepairedCleanPaths'] }) | Select-Object -First 1
    Assert-True ($null -ne $gateObject -and @($gateObject.RepairedCleanPaths).Count -eq 0) 'it returns no repaired files'
    Assert-True ((Get-TreeSnapshot) -eq $before) 'the project is unchanged after it'

    Write-Host 'Case 3: the sync passes preflight-only to its lint step'
    $ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $repoRoot 'scripts/internal/sync-boundary-state.ps1'), [ref]$null, [ref]$null)
    $sync = $ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Invoke-SpecrewBoundaryStateSync' }, $true)
    $lintCalls = @($sync.FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'Invoke-PreBoundaryMarkdownLintGate' }, $true))
    Assert-True ($lintCalls.Count -eq 1 -and $lintCalls[0].Extent.Text -match '-ReportOnly:\s*\$PreflightOnly') ("the sync's one lint call passes -ReportOnly:`$PreflightOnly (got: {0})" -f (@($lintCalls | ForEach-Object { $_.Extent.Text }) -join ' | '))

    Write-Host 'Case 4: a full sync''s lint step still repairs (control)'
    $script:Calls.Clear()
    $null = Invoke-PreBoundaryMarkdownLintGate -ProjectPath $project 2>$null
    Assert-True ([IO.File]::ReadAllText((Join-Path $project 'README.md')) -match '^# Fixable') 'without preflight-only the lint step repairs the file'
}
finally {
    Remove-Item Function:\npx -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($script:Failures.Count -gt 0) {
    Write-Host ("lint gate preflight only: {0} of {1} assertions failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
    exit 1
}
Write-Host ("lint gate preflight only: all {0} assertions pass" -f $script:AssertionCount) -ForegroundColor Green
exit 0
