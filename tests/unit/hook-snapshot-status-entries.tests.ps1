#requires -Version 7.0
# specrew-test-home: not-a-writer - extracts the dispatcher's snapshot writer from its AST, writes snapshots into a temp folder, and reads orientation's session delta on temp git repositories; runs no Specrew entry point and no hook
#
# Feature 207 round 2 sweep (readers 3 and 4; the reviewer session's ruling, with finding-711a4cc7460f83fa, rework on
# T011). The hook dispatcher's one git snapshot carried `status --porcelain` lines (core.quotepath=false: a path with a
# space still quoted, a rename "old -> new"), and orientation (Get-SpecrewSessionDelta) stripped only the status letters,
# so its uncommitted-files list showed "docs/my guide.md" with its quotes and a rename as one "old -> new" name; its own
# fallback read escaped non-ASCII as well. The snapshot now carries the shared reader's entries (schema 2), every
# consumer reads them, and a dispatcher that cannot load the reader writes no listing and one warning orientation shows.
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
$readerFile = Join-Path $repoRoot 'extensions/specrew-speckit/scripts/git-status-entries.ps1'
. (Join-Path $repoRoot 'scripts/internal/bootstrap/ProjectMetadataAccessor.ps1')
$dispatcherAst = [Management.Automation.Language.Parser]::ParseFile((Join-Path $repoRoot 'scripts/internal/specrew-hook-dispatcher.ps1'), [ref]$null, [ref]$null)
$writer = $dispatcherAst.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'New-DispatcherHookGitSnapshot' }, $true)
. ([scriptblock]::Create($writer.Extent.Text))
$writerTakesReader = (Get-Command -Name 'New-DispatcherHookGitSnapshot').Parameters.ContainsKey('StatusReaderPath')
Assert-True $writerTakesReader 'the snapshot writer takes the reader file to load (-StatusReaderPath)'

$accented = 'docs/na' + [char]0x00EF + 've.md'
$expected = @('docs/my guide.md', $accented, 'docs/new name.md')
function Test-LiteralList {
    param([string]$Label, $Delta)
    $files = @($Delta.user_files | ForEach-Object { [string]$_ })
    $missing = @($expected | Where-Object { $files -cnotcontains $_ })
    $mangled = @($files | Where-Object { $_ -match '"|\\[0-7]{3}| -> ' })
    Assert-True ($missing.Count -eq 0 -and $mangled.Count -eq 0) ("{0}: orientation lists the space, non-ASCII and renamed paths literally (listed: {1})" -f $Label, ($files -join ' | '))
}

$work = Join-Path ([IO.Path]::GetTempPath()) ('f207-r34-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
try {
    $repo = Join-Path $work 'repo'
    [IO.Directory]::CreateDirectory((Join-Path $repo 'docs')) | Out-Null
    $null = & git -C $repo init --quiet 2>&1
    $null = & git -C $repo config user.email 'test@example.com'
    $null = & git -C $repo config user.name 'Test'
    $null = & git -C $repo config core.autocrlf false
    foreach ($name in 'docs/my guide.md', $accented, 'docs/old name.md') { [IO.File]::WriteAllText((Join-Path $repo $name), "one`n", [Text.UTF8Encoding]::new($false)) }
    $null = & git -C $repo add -A 2>&1
    $null = & git -C $repo commit --quiet -m base 2>&1
    foreach ($name in 'docs/my guide.md', $accented) { [IO.File]::WriteAllText((Join-Path $repo $name), "two`n", [Text.UTF8Encoding]::new($false)) }
    $null = & git -C $repo mv 'docs/old name.md' 'docs/new name.md' 2>&1

    Write-Host 'Case 1: orientation with no hook snapshot reads git itself'
    Remove-Item Env:\SPECREW_HOOK_GIT_SNAPSHOT -ErrorAction SilentlyContinue; $script:SpecrewHookGitSnapshotCache = $null
    Test-LiteralList -Label 'no snapshot' -Delta (Get-SpecrewSessionDelta -ProjectRoot $repo)

    Write-Host 'Case 2: the dispatcher''s snapshot carries the reader''s entries, and orientation reads them'
    $snapshotPath = if ($writerTakesReader) { New-DispatcherHookGitSnapshot -ProjectRoot $repo -StatusReaderPath $readerFile } else { New-DispatcherHookGitSnapshot -ProjectRoot $repo }
    try {
        $snapshot = Get-Content -LiteralPath $snapshotPath -Raw | ConvertFrom-Json
        $entries = @(if ($snapshot.PSObject.Properties['status_entries']) { @($snapshot.status_entries) })
        $renamed = @($entries | Where-Object { [string]$_.path -ceq 'docs/new name.md' })
        Assert-True ([string]$snapshot.schema -ceq '2' -and [bool]$snapshot.status_ok -and $entries.Count -eq 3 -and $renamed.Count -eq 1 -and [string]$renamed[0].source -ceq 'docs/old name.md') ("the snapshot is schema 2 and lists three entries, the rename with its source (schema {0}, {1} entries)" -f $snapshot.schema, $entries.Count)
        # Feature 207 E91: the writer leaves the SHA-256 of what it wrote, which the dispatcher hands over beside the path.
        $env:SPECREW_HOOK_GIT_SNAPSHOT = $snapshotPath; $env:SPECREW_HOOK_GIT_SNAPSHOT_SHA256 = $script:DispatcherHookGitSnapshotSha256; $script:SpecrewHookGitSnapshotCache = $null
        Assert-True ($null -ne (Get-SpecrewHookGitSnapshot -ProjectRoot $repo)) 'orientation''s snapshot reader takes the schema 2 snapshot'
        Test-LiteralList -Label 'from the snapshot' -Delta (Get-SpecrewSessionDelta -ProjectRoot $repo)
    }
    finally { Remove-Item Env:\SPECREW_HOOK_GIT_SNAPSHOT, Env:\SPECREW_HOOK_GIT_SNAPSHOT_SHA256 -ErrorAction SilentlyContinue; $script:SpecrewHookGitSnapshotCache = $null; if ($snapshotPath -and (Test-Path -LiteralPath $snapshotPath)) { Remove-Item -LiteralPath $snapshotPath -Force } }

    Write-Host 'Case 3: a dispatcher that cannot load the reader writes no listing and one warning, and orientation shows it'
    $missingReader = Join-Path $work 'absent/git-status-entries.ps1'
    $snapshotPath = if ($writerTakesReader) { New-DispatcherHookGitSnapshot -ProjectRoot $repo -StatusReaderPath $missingReader } else { $null }
    try {
        $snapshot = if ($snapshotPath) { Get-Content -LiteralPath $snapshotPath -Raw | ConvertFrom-Json } else { $null }
        $warning = if ($null -ne $snapshot -and $snapshot.PSObject.Properties['status_warning']) { [string]$snapshot.status_warning } else { '' }
        Assert-True ($null -ne $snapshot -and -not [bool]$snapshot.status_ok -and @($snapshot.status_entries).Count -eq 0 -and $warning -match 'git-status-entries\.ps1') ("the snapshot is still written, with no listing and a warning naming the missing file (warning: '{0}')" -f $warning)
        if ($snapshotPath) { $env:SPECREW_HOOK_GIT_SNAPSHOT = $snapshotPath; $env:SPECREW_HOOK_GIT_SNAPSHOT_SHA256 = $script:DispatcherHookGitSnapshotSha256; $script:SpecrewHookGitSnapshotCache = $null }
        $delta = Get-SpecrewSessionDelta -ProjectRoot $repo
        $deltaWarning = if ($delta.PSObject.Properties['status_warning']) { [string]$delta.status_warning } else { '' }
        Assert-True ($deltaWarning -ne '' -and $deltaWarning -ceq $warning) ("orientation's delta carries the dispatcher's warning (got: '{0}')" -f $deltaWarning)
    }
    finally { Remove-Item Env:\SPECREW_HOOK_GIT_SNAPSHOT, Env:\SPECREW_HOOK_GIT_SNAPSHOT_SHA256 -ErrorAction SilentlyContinue; $script:SpecrewHookGitSnapshotCache = $null; if ($snapshotPath -and (Test-Path -LiteralPath $snapshotPath)) { Remove-Item -LiteralPath $snapshotPath -Force } }

    Write-Host 'Case 4: the handover''s context line shows the warning'
    $handoverText = [IO.File]::ReadAllText((Join-Path $repoRoot 'scripts/internal/bootstrap/HandoverStore.ps1'))
    Assert-True ($handoverText -match '\$delta\.status_warning') 'the handover context line reads the delta''s status warning'
}
finally {
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($script:Failures.Count -gt 0) {
    Write-Host ("hook snapshot status entries: {0} of {1} assertions failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
    exit 1
}
Write-Host ("hook snapshot status entries: all {0} assertions pass" -f $script:AssertionCount) -ForegroundColor Green
exit 0
