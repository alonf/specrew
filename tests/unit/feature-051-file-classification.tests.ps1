[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Feature 051 Iteration 1 (US2) acceptance tests — file classification, gitignore, git-rm-cached.
# Plain-PowerShell test convention (Assert-* helpers, exit 1 on failure).
# T014 (FR-005): gitignore generation excludes all per-session patterns, idempotent, preserves existing.
# T015 (FR-006): previously tracked per-session files removed from git index WITHOUT deleting working copy.
# Also covers FR-004 classification rule set (4 categories + canonical patterns).

function Write-Pass { param([string]$Message) Write-Host "PASS: $Message" -ForegroundColor Green }
function Write-Fail { param([string]$Message) Write-Host "FAIL: $Message" -ForegroundColor Red }
function Assert-True {
    param([Parameter(Mandatory = $true)][bool]$Condition, [Parameter(Mandatory = $true)][string]$Message)
    if (-not $Condition) { Write-Fail $Message; exit 1 }
    Write-Pass $Message
}

$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$helper = Join-Path $repoRoot 'scripts/internal/file-classification.ps1'
Assert-True (Test-Path -LiteralPath $helper) "file-classification.ps1 exists at $helper"
. $helper

function New-TempDir {
    $dir = Join-Path ([System.IO.Path]::GetTempPath()) ("specrew-f051-fc-{0}" -f ([System.Guid]::NewGuid().ToString('N')))
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    return $dir
}

$canonicalPerSession = @(
    '.specrew/last-*', '.specify/feature.json', '.specrew/start-context.json',
    '.specrew/host-history.json', '.specrew/.cache/', '.specrew/version-check-cache.json',
    '.specrew/handover/', '.specrew/runtime/',
    '.specrew/review/authority/', '.specrew/review/inline/', '.specrew/review/pending/',
    '.specrew/review/runs/', '.specrew/review/signoff-gate/', '.specrew/review/test-evidence/',
    '.squad/sessions/',
    '.squad/decisions/inbox/', '.specrew/last-validator-summary.json',
    '.specrew/active-sessions.yml',  # added in Iteration 2a (T020c, FR-005 gap fix)
    '.agents/hooks.json',            # Antigravity hook config carries per-developer launcher paths.
    '.claude/settings.local.json'    # Claude hook config carries machine-local project paths.
)

# --- FR-004: classification rule set has all four categories + canonical per-session patterns ---
$rules = Get-FileClassification
$categories = @($rules | ForEach-Object { $_.category } | Sort-Object -Unique)
foreach ($cat in @('shared', 'per-session', 'append-only-shared', 'regenerable')) {
    Assert-True ($categories -contains $cat) "FR-004: classification includes category '$cat'"
}
$perSessionPatterns = @($rules | Where-Object { $_.category -eq 'per-session' } | ForEach-Object { $_.pattern })
foreach ($p in $canonicalPerSession) {
    Assert-True ($perSessionPatterns -contains $p) "FR-004: per-session rule set includes '$p'"
}

# --- T014 (FR-005): gitignore generation ---
$projA = New-TempDir
try {
    $gitignore = Join-Path $projA '.gitignore'
    # Pre-existing content with a comment + one already-present per-session pattern.
    Set-Content -LiteralPath $gitignore -Value @('# existing user rules', 'node_modules/', '.specrew/last-*') -Encoding UTF8

    Update-GitignoreForSession -ProjectRoot $projA
    $content1 = Get-Content -LiteralPath $gitignore -Raw

    foreach ($p in $canonicalPerSession) {
        Assert-True ($content1 -match [regex]::Escape($p)) "T014: .gitignore contains per-session pattern '$p'"
    }
    Assert-True ($content1 -match '# existing user rules') "T014: pre-existing comment preserved"
    Assert-True ($content1 -match 'node_modules/') "T014: pre-existing unrelated entry preserved"

    # Idempotent: re-run adds no duplicates.
    Update-GitignoreForSession -ProjectRoot $projA
    $content2 = Get-Content -LiteralPath $gitignore -Raw
    $occurrences = ([regex]::Matches($content2, [regex]::Escape('.specrew/last-*'))).Count
    Assert-True ($occurrences -eq 1) "T014: re-run does not duplicate '.specrew/last-*' (count=$occurrences)"
}
finally {
    Remove-Item -LiteralPath $projA -Recurse -Force -ErrorAction SilentlyContinue
}

# --- T015 (FR-006): git rm --cached removes from index, keeps working copy ---
$projB = New-TempDir
try {
    Push-Location $projB
    git init --quiet 2>$null
    git config user.email "test@example.com" 2>$null
    git config user.name "Test" 2>$null

    New-Item -ItemType Directory -Path (Join-Path $projB '.specrew') -Force | Out-Null
    $tracked = Join-Path $projB '.specrew/last-start-prompt.md'
    Set-Content -LiteralPath $tracked -Value 'session prompt' -Encoding UTF8
    $runtime = Join-Path $projB '.specrew/runtime/navigator.jsonl'
    $reviewPending = Join-Path $projB '.specrew/review/pending/run.json'
    $reviewContract = Join-Path $projB '.specrew/review/contracts/review-request.schema.json'
    $handover = Join-Path $projB '.specrew/handover/session-handover.md'
    New-Item -ItemType Directory -Path (Split-Path -Parent $runtime) -Force | Out-Null
    New-Item -ItemType Directory -Path (Split-Path -Parent $handover) -Force | Out-Null
    New-Item -ItemType Directory -Path (Split-Path -Parent $reviewPending) -Force | Out-Null
    New-Item -ItemType Directory -Path (Split-Path -Parent $reviewContract) -Force | Out-Null
    Set-Content -LiteralPath $runtime -Value '{}' -Encoding UTF8
    Set-Content -LiteralPath $handover -Value '# handover' -Encoding UTF8
    Set-Content -LiteralPath $reviewPending -Value '{}' -Encoding UTF8
    Set-Content -LiteralPath $reviewContract -Value '{}' -Encoding UTF8
    $keep = Join-Path $projB 'README.md'
    Set-Content -LiteralPath $keep -Value '# project' -Encoding UTF8
    git add -A 2>$null
    git commit --quiet -m "initial (per-session file tracked)" 2>$null

    $beforeTracked = @(git ls-files)
    Assert-True ($beforeTracked -contains '.specrew/last-start-prompt.md') "T015: per-session file is initially tracked"

    $removed = Remove-TrackedPerSessionFiles -ProjectRoot $projB

    $afterTracked = @(git ls-files)
    Assert-True ($afterTracked -notcontains '.specrew/last-start-prompt.md') "T015: per-session file removed from git index"
    Assert-True ($afterTracked -notcontains '.specrew/runtime/navigator.jsonl') "T015: runtime evidence removed from git index"
    Assert-True ($afterTracked -notcontains '.specrew/handover/session-handover.md') "T015: handover evidence removed from git index"
    Assert-True ($afterTracked -notcontains '.specrew/review/pending/run.json') "T015: review runtime evidence removed from git index"
    Assert-True ($afterTracked -contains '.specrew/review/contracts/review-request.schema.json') "T015: shipped review contracts remain tracked"
    Assert-True ($afterTracked -contains 'README.md') "T015: unrelated tracked file (README.md) untouched"
    Assert-True (Test-Path -LiteralPath $tracked) "T015: working-tree copy of per-session file still present (not deleted)"
    Assert-True (Test-Path -LiteralPath $runtime) "T015: working-tree runtime evidence remains present"
    Assert-True (Test-Path -LiteralPath $handover) "T015: working-tree handover evidence remains present"
    Assert-True (Test-Path -LiteralPath $reviewPending) "T015: working-tree review evidence remains present"
    Assert-True ($removed -contains '.specrew/last-start-prompt.md') "T015: function reports the removed path"
}
finally {
    Pop-Location
    Remove-Item -LiteralPath $projB -Recurse -Force -ErrorAction SilentlyContinue
}

# Feature 207 E211 (reopened by round 11): on Linux and macOS a Specrew lock file is never unlinked on release, so the
# managed .gitignore names each of Specrew's lock files exactly. Never a bare '*.lock': that would hide a user's own
# committed yarn.lock, Cargo.lock, poetry.lock or flake.lock.
$specrewLockPatterns = @('.squad/decisions.md.lock', '.squad/config.json.lock', '.specrew/closed-iterations.yml.lock',
    '.specrew/iteration-config.yml.lock', '.specrew/reviewer-regression-log.md.lock', '.specrew/quality/known-traps.md.lock',
    'specs/*/iterations/*/state.md.lock')
foreach ($p in $specrewLockPatterns) { Assert-True ($script:SpecrewPerSessionPatterns -contains $p) "207 E211: the managed .gitignore names Specrew's lock '$p'" }
Assert-True (@($script:SpecrewPerSessionPatterns | Where-Object { [string]$_ -match '(?:^|/)\*+\.lock$' }).Count -eq 0) '207 E211: no bare *.lock pattern in the managed .gitignore'
$projL = New-TempDir
try {
    $null = & git -C $projL init --quiet 2>&1
    Update-GitignoreForSession -ProjectRoot $projL | Out-Null
    foreach ($name in '.squad/decisions.md.lock', 'specs/001-x/iterations/001/state.md.lock', '.specrew/iteration-config.yml.lock') {
        $null = & git -C $projL check-ignore -q --no-index -- $name 2>&1
        Assert-True ($LASTEXITCODE -eq 0) "207 E211: a project's generated .gitignore ignores '$name'"
    }
    foreach ($name in 'yarn.lock', 'Cargo.lock', 'docs/notes.md.lock', 'specs/001-x/state.md.lock') {
        $null = & git -C $projL check-ignore -q --no-index -- $name 2>&1
        Assert-True ($LASTEXITCODE -eq 1) "207 E211: a project's generated .gitignore leaves '$name' visible"
    }
    foreach ($name in '.squad/decisions.md.lock', 'specs/207-show-stopper-fixes/iterations/001/state.md.lock') {
        $null = & git -C $repoRoot check-ignore -q --no-index -- $name 2>&1
        Assert-True ($LASTEXITCODE -eq 0) "207 E211: this repository's .gitignore ignores '$name'"
    }
    $global:LASTEXITCODE = 0
}
finally {
    Remove-Item -LiteralPath $projL -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ""
Write-Host "All Feature-051 file-classification (US2) acceptance tests passed." -ForegroundColor Green
exit 0
