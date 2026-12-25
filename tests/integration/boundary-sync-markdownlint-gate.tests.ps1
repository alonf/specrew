[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Write-Pass { param([string]$Message) Write-Host "PASS: $Message" -ForegroundColor Green }
function Write-Fail { param([string]$Message) Write-Host "FAIL: $Message" -ForegroundColor Red; exit 1 }

$repoRoot = (Resolve-Path (Join-Path -Path $PSScriptRoot -ChildPath '..\..')).Path
$sharedGovernance = Join-Path -Path $repoRoot -ChildPath 'extensions\specrew-speckit\scripts\shared-governance.ps1'
$syncBoundaryScript = Join-Path -Path $repoRoot -ChildPath 'scripts\internal\sync-boundary-state.ps1'

# Structural tests (no git fixture required)

# Test 1: Get-ChangedMarkdownFiles helper exists in shared-governance.ps1
$sharedContent = Get-Content -LiteralPath $sharedGovernance -Raw -Encoding UTF8
if ($sharedContent -notmatch 'function Get-ChangedMarkdownFiles\b') {
    Write-Fail 'Get-ChangedMarkdownFiles function not found in shared-governance.ps1'
}
Write-Pass 'Get-ChangedMarkdownFiles helper present in shared-governance.ps1'

# Test 2: Invoke-MarkdownLintAutoFix helper exists in shared-governance.ps1
if ($sharedContent -notmatch 'function Invoke-MarkdownLintAutoFix\b') {
    Write-Fail 'Invoke-MarkdownLintAutoFix function not found in shared-governance.ps1'
}
Write-Pass 'Invoke-MarkdownLintAutoFix helper present in shared-governance.ps1'

# Test 3: Mirror parity for shared-governance.ps1
$mirrorSharedGovernance = Join-Path -Path $repoRoot -ChildPath '.specify\extensions\specrew-speckit\scripts\shared-governance.ps1'
$primaryHash = (Get-FileHash -LiteralPath $sharedGovernance -Algorithm SHA256).Hash
$mirrorHash = (Get-FileHash -LiteralPath $mirrorSharedGovernance -Algorithm SHA256).Hash
if ($primaryHash -ne $mirrorHash) {
    Write-Fail "shared-governance.ps1 mirror parity failure: primary $primaryHash != mirror $mirrorHash"
}
Write-Pass 'shared-governance.ps1 mirror parity verified (SHA256 match)'

# Test 4: Invoke-PreBoundaryMarkdownLintGate function exists in sync-boundary-state.ps1
$syncBoundaryContent = Get-Content -LiteralPath $syncBoundaryScript -Raw -Encoding UTF8
if ($syncBoundaryContent -notmatch 'function Invoke-PreBoundaryMarkdownLintGate\b') {
    Write-Fail 'Invoke-PreBoundaryMarkdownLintGate function not found in sync-boundary-state.ps1'
}
Write-Pass 'Invoke-PreBoundaryMarkdownLintGate function present in sync-boundary-state.ps1'

# Test 5: Invoke-SpecrewBoundaryStateSync calls the gate BEFORE state mutation.
# The gate runs after read-only path resolution but BEFORE boundary resolution + state writes
# (`$latestBoundary = Get-LatestSpecrewBoundarySyncState` starts the record-and-write logic), so the
# span from the function start to that marker must contain the gate call.
$mainSyncBody = [regex]::Match($syncBoundaryContent, 'function Invoke-SpecrewBoundaryStateSync \{[\s\S]*?\$latestBoundary = Get-LatestSpecrewBoundarySyncState').Value
if ($mainSyncBody -notmatch 'Invoke-PreBoundaryMarkdownLintGate -ProjectPath \$ProjectPath') {
    Write-Fail "Invoke-SpecrewBoundaryStateSync does not call Invoke-PreBoundaryMarkdownLintGate before state mutation"
}
Write-Pass 'Invoke-SpecrewBoundaryStateSync calls Invoke-PreBoundaryMarkdownLintGate BEFORE state mutation'

# Functional tests via direct helper invocation

# Test 6: Invoke-MarkdownLintAutoFix on a clean .md file → no auto-fix, no violations
$fixtureRoot = Join-Path -Path $repoRoot -ChildPath '.scratch\boundary-sync-markdownlint-gate-fixture'
if (Test-Path -LiteralPath $fixtureRoot) {
    Remove-Item -LiteralPath $fixtureRoot -Recurse -Force
}
$null = New-Item -ItemType Directory -Path $fixtureRoot -Force
$null = & git -C $fixtureRoot init --quiet 2>&1
$null = & git -C $fixtureRoot config user.email 'test@example.com' 2>&1
$null = & git -C $fixtureRoot config user.name 'Test' 2>&1

$cleanMd = "# Heading$([Environment]::NewLine)$([Environment]::NewLine)Body paragraph.$([Environment]::NewLine)"
$cleanPath = Join-Path -Path $fixtureRoot -ChildPath 'clean.md'
[IO.File]::WriteAllText($cleanPath, $cleanMd, [System.Text.UTF8Encoding]::new($false))

$invokeHelpers = @"
. '$sharedGovernance'
`$result = Invoke-MarkdownLintAutoFix -MarkdownFiles @('$cleanPath') -ProjectRoot '$fixtureRoot'
[pscustomobject]@{
    AutoFixCount = `$result.AutoFixedFiles.Count
    UnfixableCount = `$result.UnfixableViolations.Count
    Unavailable = `$result.MarkdownLintUnavailable
} | ConvertTo-Json
"@
$cleanResult = pwsh -NoProfile -Command $invokeHelpers 2>&1 | Out-String

if ($cleanResult -notmatch '"AutoFixCount":\s*0' -or $cleanResult -notmatch '"UnfixableCount":\s*0') {
    Write-Fail "Clean .md file produced auto-fixes or violations. Result:`n$cleanResult"
}
Write-Pass 'Clean .md file produces no auto-fixes and no violations'

# Test 7: Auto-fixable violation (MD032 blanks-around-lists) → AutoFixedFiles populated
$dirtyMd = "# Heading$([Environment]::NewLine)Lists need blank lines:$([Environment]::NewLine)- item one$([Environment]::NewLine)- item two$([Environment]::NewLine)"
$dirtyPath = Join-Path -Path $fixtureRoot -ChildPath 'dirty.md'
[IO.File]::WriteAllText($dirtyPath, $dirtyMd, [System.Text.UTF8Encoding]::new($false))

$invokeDirty = @"
. '$sharedGovernance'
`$result = Invoke-MarkdownLintAutoFix -MarkdownFiles @('$dirtyPath') -ProjectRoot '$fixtureRoot'
[pscustomobject]@{
    AutoFixCount = `$result.AutoFixedFiles.Count
    UnfixableCount = `$result.UnfixableViolations.Count
    Unavailable = `$result.MarkdownLintUnavailable
} | ConvertTo-Json
"@
$dirtyResult = pwsh -NoProfile -Command $invokeDirty 2>&1 | Out-String

if ($dirtyResult -match '"Unavailable":\s*true') {
    Write-Pass 'markdownlint-cli not available in this environment; gate gracefully degrades (test skipped for auto-fix)'
}
else {
    if ($dirtyResult -notmatch '"AutoFixCount":\s*[1-9]') {
        # In some environments the auto-fix may not detect; still verify the file is now valid
        $afterContent = [IO.File]::ReadAllText($dirtyPath)
        if ($afterContent -notmatch '\r?\n\r?\n- item one') {
            Write-Fail "Auto-fix did not apply blank line before list. Result:`n$dirtyResult`nFile content:`n$afterContent"
        }
        Write-Pass 'Auto-fix applied blank line (verified via file content; AutoFixCount detection deferred)'
    }
    else {
        Write-Pass "Auto-fixable MD032 violation correctly detected and fixed (AutoFixCount=$($dirtyResult | Select-String -Pattern 'AutoFixCount\W+\d+'))"
    }
}

# Cleanup
Remove-Item -LiteralPath $fixtureRoot -Recurse -Force -ErrorAction SilentlyContinue

# Test 8: Get-ChangedMarkdownFiles excludes .squad/ append-only logs but keeps prose docs.
# Regression guard for the 2026-06-03 false-positive fix: the gate ran markdownlint on
# .squad/decisions.md (embedded YAML decision-blocks whose `---` separators markdownlint
# mis-reads as setext headings → unfixable MD003), which HALTED every feature closeout.
$squadFixtureRoot = Join-Path -Path $repoRoot -ChildPath '.scratch\boundary-sync-gate-squad-exclusion'
if (Test-Path -LiteralPath $squadFixtureRoot) { Remove-Item -LiteralPath $squadFixtureRoot -Recurse -Force }
$null = New-Item -ItemType Directory -Path $squadFixtureRoot -Force
$null = & git -C $squadFixtureRoot init --quiet 2>&1
$null = & git -C $squadFixtureRoot config user.email 'test@example.com' 2>&1
$null = & git -C $squadFixtureRoot config user.name 'Test' 2>&1
$null = New-Item -ItemType Directory -Path (Join-Path -Path $squadFixtureRoot -ChildPath '.squad') -Force
[IO.File]::WriteAllText((Join-Path -Path $squadFixtureRoot -ChildPath '.squad\decisions.md'), "# log$([Environment]::NewLine)", [System.Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllText((Join-Path -Path $squadFixtureRoot -ChildPath 'prose.md'), "# Doc$([Environment]::NewLine)", [System.Text.UTF8Encoding]::new($false))

$invokeChanged = @"
. '$sharedGovernance'
`$files = @(Get-ChangedMarkdownFiles -ProjectRoot '$squadFixtureRoot')
[pscustomobject]@{
    IncludesSquad = [bool](`$files | Where-Object { `$_ -match '[\\/]\.squad[\\/]' })
    IncludesProse = [bool](`$files | Where-Object { `$_ -match 'prose\.md$' })
} | ConvertTo-Json
"@
$squadResult = pwsh -NoProfile -Command $invokeChanged 2>&1 | Out-String
if ($squadResult -notmatch '"IncludesSquad":\s*false') {
    Write-Fail ".squad/ append-only logs were NOT excluded from the gate. Result:`n$squadResult"
}
if ($squadResult -notmatch '"IncludesProse":\s*true') {
    Write-Fail "Non-.squad prose .md was wrongly excluded from the gate. Result:`n$squadResult"
}
Write-Pass 'Get-ChangedMarkdownFiles excludes .squad/ logs but keeps prose docs (closeout-gate false-positive fix)'
Remove-Item -LiteralPath $squadFixtureRoot -Recurse -Force -ErrorAction SilentlyContinue

# Test 9: Feature 207 E182 (the reviewer session's ruling, 20 Dec): the Squad coordinator file the update composes,
# .github/agents/squad.agent.md, is skipped by its exact path, beside the machinery roots. It is Squad's file with
# Specrew's managed blocks in it, and a lint repair rewrites both; a downstream boundary sync stopped on its MD046. Every
# other agent file, and a file that only shares the name elsewhere, is still linted.
$agentFixtureRoot = Join-Path -Path $repoRoot -ChildPath '.scratch\boundary-sync-gate-agent-exclusion'
if (Test-Path -LiteralPath $agentFixtureRoot) { Remove-Item -LiteralPath $agentFixtureRoot -Recurse -Force }
$null = New-Item -ItemType Directory -Path (Join-Path -Path $agentFixtureRoot -ChildPath '.github\agents') -Force
$null = New-Item -ItemType Directory -Path (Join-Path -Path $agentFixtureRoot -ChildPath 'docs') -Force
$null = & git -C $agentFixtureRoot init --quiet 2>&1
foreach ($rel in @('.github\agents\squad.agent.md', '.github\agents\speckit.plan.agent.md', 'docs\squad.agent.md')) {
    [IO.File]::WriteAllText((Join-Path -Path $agentFixtureRoot -ChildPath $rel), "# Doc$([Environment]::NewLine)", [System.Text.UTF8Encoding]::new($false))
}
$invokeAgents = @"
. '$sharedGovernance'
`$files = @(Get-ChangedMarkdownFiles -ProjectRoot '$agentFixtureRoot')
[pscustomobject]@{
    IncludesCoordinator = [bool](`$files | Where-Object { `$_ -match '[\\/]\.github[\\/]agents[\\/]squad\.agent\.md$' })
    IncludesOtherAgent  = [bool](`$files | Where-Object { `$_ -match '[\\/]\.github[\\/]agents[\\/]speckit\.plan\.agent\.md$' })
    IncludesNameElsewhere = [bool](`$files | Where-Object { `$_ -match '[\\/]docs[\\/]squad\.agent\.md$' })
} | ConvertTo-Json
"@
$agentResult = pwsh -NoProfile -Command $invokeAgents 2>&1 | Out-String
Remove-Item -LiteralPath $agentFixtureRoot -Recurse -Force -ErrorAction SilentlyContinue
if ($agentResult -notmatch '"IncludesCoordinator":\s*false') {
    Write-Fail ".github/agents/squad.agent.md was NOT skipped by the gate. Result:`n$agentResult"
}
if ($agentResult -notmatch '"IncludesOtherAgent":\s*true' -or $agentResult -notmatch '"IncludesNameElsewhere":\s*true') {
    Write-Fail "another agent file, or a file sharing the coordinator's name elsewhere, was wrongly skipped. Result:`n$agentResult"
}
Write-Pass 'Get-ChangedMarkdownFiles skips the composed Squad coordinator file by its exact path and keeps every other .md (E182)'

Write-Host ''
Write-Host 'Boundary-sync markdownlint gate integration: all assertions pass'
exit 0
