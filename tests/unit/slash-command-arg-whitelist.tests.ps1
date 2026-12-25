[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Write-Pass {
    param([string]$Message)
    Write-Host "PASS: $Message" -ForegroundColor Green
}

function Write-Fail {
    param([string]$Message)
    Write-Host "FAIL: $Message" -ForegroundColor Red
}

function Assert-True {
    param(
        [Parameter(Mandatory = $true)][bool]$Condition,
        [Parameter(Mandatory = $true)][string]$Message
    )
    if (-not $Condition) {
        Write-Fail $Message
        exit 1
    }
    Write-Pass $Message
}

function Assert-Contains {
    param(
        [Parameter(Mandatory = $true)][string]$Text,
        [Parameter(Mandatory = $true)][string]$Substring,
        [Parameter(Mandatory = $true)][string]$Message
    )
    if ($Text -notlike "*$Substring*") {
        Write-Fail "$Message (expected '$Substring' in text)"
        exit 1
    }
    Write-Pass $Message
}

$repoRoot = (Resolve-Path (Join-Path -Path $PSScriptRoot -ChildPath '..\..')).Path
$specrew = Join-Path $repoRoot 'scripts\specrew.ps1'
. (Join-Path $repoRoot 'tests/support/reviewer-stub.ps1')

Write-Host ''
Write-Host '=== Slash-Command Argument Whitelist Unit Tests ===' -ForegroundColor Cyan
Write-Host "Repo root: $repoRoot"
Write-Host ''

# Helper: invoke specrew with command + args, capture output + exit code
function Invoke-Specrew {
    param([string[]]$CommandArgs)
    $output = & pwsh -NoProfile -ExecutionPolicy Bypass -File $specrew @CommandArgs 2>&1 | Out-String
    $exitCode = $LASTEXITCODE
    return [pscustomobject]@{
        ExitCode = $exitCode
        Output   = $output
    }
}

# --- Test 1: unsupported arg for 'update' is rejected ---
Write-Host '--- Test 1: update rejects unsupported argument ---'
$result = Invoke-Specrew -CommandArgs @('update', '--bogus')
Assert-True -Condition ($result.ExitCode -ne 0) -Message 'specrew update --bogus exits non-zero'
Assert-Contains -Text $result.Output -Substring 'Unsupported argument' -Message 'specrew update --bogus emits unsupported-argument error'
Assert-Contains -Text $result.Output -Substring '--help' -Message 'specrew update --bogus suggests --help'

# --- Test 2: unsupported arg for 'update' emits Write-Output WARNING ---
Write-Host ''
Write-Host '--- Test 2: update emits Write-Output WARNING on unsupported argument ---'
Assert-Contains -Text $result.Output -Substring 'WARNING:' -Message 'specrew update --bogus emits reviewer-visible WARNING prefix'

# --- Test 3: unsupported arg for 'where' is rejected ---
Write-Host ''
Write-Host '--- Test 3: where rejects unsupported argument ---'
$result = Invoke-Specrew -CommandArgs @('where', '--bogus-flag')
Assert-True -Condition ($result.ExitCode -ne 0) -Message 'specrew where --bogus-flag exits non-zero'
Assert-Contains -Text $result.Output -Substring 'Unsupported argument' -Message 'specrew where --bogus-flag emits unsupported-argument error'
Assert-Contains -Text $result.Output -Substring 'WARNING:' -Message 'specrew where --bogus-flag emits WARNING prefix'

# --- Test 4: unsupported arg for 'status' alias is rejected (parity with where) ---
Write-Host ''
Write-Host '--- Test 4: status alias rejects unsupported argument (same as where) ---'
$result = Invoke-Specrew -CommandArgs @('status', '--bogus-flag')
Assert-True -Condition ($result.ExitCode -ne 0) -Message 'specrew status --bogus-flag exits non-zero'
Assert-Contains -Text $result.Output -Substring 'WARNING:' -Message 'specrew status --bogus-flag emits WARNING prefix'

# --- Test 5: unsupported arg for 'version' is rejected ---
Write-Host ''
Write-Host '--- Test 5: version rejects unsupported argument ---'
$result = Invoke-Specrew -CommandArgs @('version', '--unknown-flag')
Assert-True -Condition ($result.ExitCode -ne 0) -Message 'specrew version --unknown-flag exits non-zero'
Assert-Contains -Text $result.Output -Substring 'WARNING:' -Message 'specrew version --unknown-flag emits WARNING prefix'

# --- Test 6: unsupported arg for 'review' is rejected ---
Write-Host ''
Write-Host '--- Test 6: review rejects unsupported argument ---'
$result = Invoke-Specrew -CommandArgs @('review', '--not-a-real-flag')
Assert-True -Condition ($result.ExitCode -ne 0) -Message 'specrew review --not-a-real-flag exits non-zero'
Assert-Contains -Text $result.Output -Substring 'WARNING:' -Message 'specrew review --not-a-real-flag emits WARNING prefix'

# --- Test 6b: the T094/T096 remediation/ack quartet passes the whitelist (downstream field bug 2026-07-09:
# the whitelist predated these flags, so the product's OWN printed commands were rejected as unsupported).
# Bare flags (no value) are used so the assertion is side-effect-free: the whitelist accepts them and the
# missing-value error proves routing continued past the whitelist ('requires a value', never 'Unsupported').
Write-Host ''
Write-Host '--- Test 6b: review whitelist accepts --ack-degraded/--ack-reason/--remediate/--scope ---'
foreach ($quartetFlag in @('--ack-degraded', '--ack-reason', '--remediate', '--scope')) {
    $result = Invoke-Specrew -CommandArgs @('review', $quartetFlag)
    Assert-True -Condition (-not ($result.Output -like '*Unsupported argument*')) -Message ("specrew review {0} passes the whitelist" -f $quartetFlag)
    Assert-Contains -Text $result.Output -Substring 'requires a value' -Message ("specrew review {0} reaches the missing-value validation (whitelist did not reject it)" -f $quartetFlag)
}

$result = Invoke-Specrew -CommandArgs @('review', '--reconcile-run')
Assert-True -Condition (-not ($result.Output -like '*Unsupported argument*')) -Message 'specrew review --reconcile-run passes the whitelist'
Assert-Contains -Text $result.Output -Substring 'requires a value' -Message 'specrew review --reconcile-run reaches missing-value validation'

# --- Test 7: live review args are accepted by the whitelist ---
Write-Host ''
Write-Host '--- Test 7: review accepts live-mode arguments ---'
# DETERMINISTIC + SIDE-EFFECT-FREE (fixed 2026-07-09): the old form ran --live against the CURRENT
# repo, so on any machine with an authorized reviewer it fired a REAL review (minutes of runtime,
# quota burn, evidence writes) - and its 'required for live review' assertion text predates the
# iter-008 worktree cutover (the refusal now reads no-authorized-reviewer-host). A pristine scratch
# project has an active feature/iteration but no verification plan, so the run is refused loudly
# at deterministic preflight with Invoked: False — before any provider or review evidence write.
$liveScratch = Join-Path ([System.IO.Path]::GetTempPath()) ('whitelist-live-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path (Join-Path $liveScratch '.specrew') -Force | Out-Null
$liveFeature = '001-whitelist-live'
$liveIteration = '001'
New-Item -ItemType Directory -Path (Join-Path $liveScratch "specs\$liveFeature\iterations\$liveIteration") -Force | Out-Null
Set-Content -LiteralPath (Join-Path $liveScratch '.specrew\config.yml') -Value 'project_name: whitelist-live' -Encoding UTF8
Set-Content -LiteralPath (Join-Path $liveScratch "specs\$liveFeature\spec.md") -Value '# Whitelist live fixture' -Encoding UTF8
Set-Content -LiteralPath (Join-Path $liveScratch "specs\$liveFeature\iterations\$liveIteration\state.md") -Value '# State' -Encoding UTF8
& git -C $liveScratch init --initial-branch=main 2>$null | Out-Null
& git -C $liveScratch config user.email 'specrew-test@example.invalid' 2>$null | Out-Null
& git -C $liveScratch config user.name 'Specrew Test' 2>$null | Out-Null
Set-Content -LiteralPath (Join-Path $liveScratch 'README.md') -Value 'scratch' -Encoding UTF8
& git -C $liveScratch add . 2>$null | Out-Null
& git -C $liveScratch commit -m baseline 2>$null | Out-Null
try {
    # Feature 203 T008 (FR-008, FR-010): a review round needs no approval of its own; the iteration's recorded
    # before-implement verdict earns the floor budget, which the launch spends. The fixture records that verdict, so the
    # case goes on measuring what its name says: the whitelist, and the preflight refusal behind it.
    $liveContext = [ordered]@{
        session_state = [ordered]@{ active = $true; boundary_type = 'before-implement'; feature_ref = $liveFeature; iteration_number = $liveIteration }
        boundary_enforcement = [ordered]@{ verdict_history = @([ordered]@{ from_boundary = 'tasks'; to_boundary = 'before-implement'; verdict_text = 'approved for before-implement'; feature_ref = $liveFeature; recorded_at = '2026-01-01T00:00:00Z'; authorization_id = 'auth-whitelist-live' }) }
    }
    Set-Content -LiteralPath (Join-Path $liveScratch '.specrew\start-context.json') -Value ($liveContext | ConvertTo-Json -Depth 8) -Encoding UTF8
    # Feature 207 E87: the preflight refusal was this case's only guard. The run now also gets a PATH on which only stubs can
    # be found, proven with the runtime's resolver before it runs; a run that starts a stub fails the case.
    $liveStubDir = $liveScratch + '-stub'
    $liveStubMarker = $liveStubDir + '-started.txt'
    $liveStubCommands = @('claude', 'codex', 'copilot', 'cursor-agent', 'agy')
    $null = New-SpecrewTestReviewerStub -Directory $liveStubDir -Marker $liveStubMarker -CommandName $liveStubCommands
    $liveSafePath = Get-SpecrewTestReviewerSafePath -StubDirectory $liveStubDir
    Assert-SpecrewTestReviewerStubResolves -StubDirectory $liveStubDir -Path $liveSafePath -CommandName $liveStubCommands -RepoRoot $repoRoot
    $livePathBefore = $env:PATH
    try {
        $env:PATH = $liveSafePath
        $result = Invoke-Specrew -CommandArgs @('review', '--live', '--project-path', $liveScratch, '--feature', $liveFeature, '--iteration', $liveIteration)
    }
    finally { $env:PATH = $livePathBefore }
    Assert-True -Condition (-not (Test-Path -LiteralPath $liveStubMarker)) -Message 'specrew review --live started no reviewer stub'
    Assert-True -Condition (-not ($result.Output -like '*Unsupported argument*')) -Message 'specrew review --live passes whitelist check'
    Assert-True -Condition ($result.ExitCode -ne 0) -Message 'specrew review --live with incomplete deterministic preflight exits non-zero'
    if ($result.Output -notlike '*verification-not-configured*' -or $result.Output -notlike '*Invoked: False*') {
        Write-Fail ("specrew review --live did not reach the expected provider-free preflight refusal. Output:`n{0}" -f $result.Output)
        exit 1
    }
    Write-Pass 'specrew review --live reaches deterministic preflight without invoking a reviewer'
}
finally {
    Remove-Item -LiteralPath $liveScratch -Recurse -Force -ErrorAction SilentlyContinue
    foreach ($stubLeftover in @(($liveScratch + '-stub'), ($liveScratch + '-stub-started.txt'))) { Remove-Item -LiteralPath $stubLeftover -Recurse -Force -ErrorAction SilentlyContinue }
}

# --- Test 8: --help is always accepted (whitelisted flag) ---
Write-Host ''
Write-Host '--- Test 8: --help flag is always accepted (not rejected by whitelist) ---'
$result = Invoke-Specrew -CommandArgs @('version', '--help')
# --help should pass through to the backend and get exit 0 with usage output
Assert-True -Condition ($result.ExitCode -eq 0) -Message 'specrew version --help exits 0'

# --- Test 9: valid update args are not rejected ---
Write-Host ''
Write-Host '--- Test 9: valid update arguments are not rejected by whitelist ---'
$result = Invoke-Specrew -CommandArgs @('update', '--info', '--skip-update-check')
# --info and --skip-update-check are both in the whitelist; should not produce whitelist rejection
Assert-True -Condition (-not ($result.Output -like '*Unsupported argument*')) -Message 'specrew update --info --skip-update-check passes whitelist check'

# Proposal 079: --upstream-latest is in the update whitelist
$result = Invoke-Specrew -CommandArgs @('update', '--info', '--upstream-latest', '--skip-update-check')
Assert-True -Condition (-not ($result.Output -like '*Unsupported argument*')) -Message 'specrew update --info --upstream-latest passes whitelist check'

# --- Test 10: help guidance includes /specrew-help reference ---
Write-Host ''
Write-Host '--- Test 10: whitelist rejection references /specrew-help catalog ---'
$result = Invoke-Specrew -CommandArgs @('update', '--totally-bogus')
Assert-Contains -Text $result.Output -Substring '/specrew-help' -Message 'Rejection message references /specrew-help catalog'

Write-Host ''
Write-Host '=== All whitelist unit tests passed ===' -ForegroundColor Green
Write-Host ''
