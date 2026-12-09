# specrew-test-home: not-a-writer - runs specrew-start.ps1 only, which never deploys hooks (it refuses an uninitialized project) (census 2026-11-11, docs/beta5-findings.md B5F-039)
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Write-Pass { param([string]$Message) Write-Host "PASS: $Message" -ForegroundColor Green }
function Write-Fail { param([string]$Message) Write-Host "FAIL: $Message" -ForegroundColor Red }

function Invoke-TestScript {
    param(
        [Parameter(Mandatory = $true)][string]$ScriptPath,
        [Parameter(Mandatory = $true)][string[]]$ArgumentList
    )

    $output = @(& pwsh -NoProfile -ExecutionPolicy Bypass -File $ScriptPath @ArgumentList 2>&1)
    return @{
        Output   = @($output | ForEach-Object { [string]$_ })
        ExitCode = $LASTEXITCODE
    }
}

function New-MinimalProject {
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)

    $null = New-Item -ItemType Directory -Path $ProjectRoot -Force
    $null = & git -C $ProjectRoot init --quiet 2>&1
    $null = & git -C $ProjectRoot config user.email 'test@specrew.local' 2>&1
    $null = & git -C $ProjectRoot config user.name 'Test User' 2>&1

    foreach ($relativeDirectory in @('.specrew', '.specify', '.squad', '.github\agents', 'specs\022-hotfix-schema-tests\iterations\001')) {
        $null = New-Item -ItemType Directory -Path (Join-Path $ProjectRoot $relativeDirectory) -Force
    }

    [System.IO.File]::WriteAllText((Join-Path $ProjectRoot '.specrew\config.yml'), "project_name: sample`nspecrew_version: `"0.0.0`"`nbootstrap_date: `"2026-01-01`"`n", [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllText((Join-Path $ProjectRoot '.specify\feature.json'), "{`n  `"feature_directory`": `"specs/022-hotfix-schema-tests`"`n}", [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllText((Join-Path $ProjectRoot '.squad\team.md'), "# Team`n", [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllText((Join-Path $ProjectRoot '.squad\config.json'), "{}`n", [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllText((Join-Path $ProjectRoot '.squad\decisions.md'), "# Decisions`n", [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllText((Join-Path $ProjectRoot '.github\agents\squad.agent.md'), "# Squad Agent`n", [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllText((Join-Path $ProjectRoot 'specs\022-hotfix-schema-tests\spec.md'), "# Spec`n", [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllText((Join-Path $ProjectRoot 'README.md'), "# Test Repo`n", [System.Text.UTF8Encoding]::new($false))

    $null = & git -C $ProjectRoot add -A 2>&1
    $null = & git -C $ProjectRoot commit -m 'Seed project' --quiet 2>&1
    $null = & git -C $ProjectRoot branch -M main 2>&1
    $null = & git -C $ProjectRoot checkout -b 022-hotfix-schema-tests 2>&1
}

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
# THE HARNESS RUNS AGAINST A PACKAGE AS WELL AS THE SELF-HOST REPO (the stage-demo audit of ef80591d ran it
# against the installed module and it exited 1 expecting `.specify/` INSIDE the module - which no package
# has). The module under test is $repoRoot (the repo, or an installed module's base). The DEPLOYED project
# assets it is compared against are, in order: $env:SPECREW_DEPLOYED_PROJECT (a project bootstrapped from
# the package - the census sets it when running against a package), else the self-host repo's own `.specify/`
# mirror. The sync wrapper is the deployed project's when one exists, else the module's own extension copy.
$deployedProjectRoot = if (-not [string]::IsNullOrWhiteSpace($env:SPECREW_DEPLOYED_PROJECT) -and (Test-Path -LiteralPath (Join-Path $env:SPECREW_DEPLOYED_PROJECT '.specify\extensions\specrew-speckit') -PathType Container)) {
    (Resolve-Path -LiteralPath $env:SPECREW_DEPLOYED_PROJECT).Path
}
elseif (Test-Path -LiteralPath (Join-Path $repoRoot '.specify\extensions\specrew-speckit') -PathType Container) { $repoRoot }
else { $null }
$deployedExtensionRoot = if ($null -ne $deployedProjectRoot) { Join-Path $deployedProjectRoot '.specify\extensions\specrew-speckit' } else { $null }
$syncScript = if ($null -ne $deployedExtensionRoot -and (Test-Path -LiteralPath (Join-Path $deployedExtensionRoot 'scripts\sync-boundary-state.ps1') -PathType Leaf)) {
    Join-Path $deployedExtensionRoot 'scripts\sync-boundary-state.ps1'
}
else { Join-Path $repoRoot 'extensions\specrew-speckit\scripts\sync-boundary-state.ps1' }
$startScript = Join-Path $repoRoot 'scripts\specrew-start.ps1'
. (Join-Path $repoRoot 'scripts/internal/continuous-co-review/_load.ps1')

function Add-LifecycleCampaignResult {
    param([Parameter(Mandatory)][string]$ProjectRoot)
    $identity = Resolve-ReviewCampaignPublicIdentity -RepoRoot $ProjectRoot -FeatureId '022-hotfix-schema-tests' -IterationNumber '001' -RunId 'run-lifecycle-sync'
    $campaignId = [string]$identity.campaign_id
    $targetLineage = [string]$identity.target_lineage
    $runId = 'run-lifecycle-sync'
    $store = Join-Path $ProjectRoot '.specrew/review/authority'
    $digest = [string](Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $ProjectRoot).tree_id
    Request-ReviewAuthorityClaim -StoreRoot $store -CampaignId $campaignId -RunId $runId -TargetLineage $targetLineage -ObservedAt '2026-08-15T00:00:00Z' | Out-Null
    $fact = [pscustomobject][ordered]@{
        schema_version = '1.0'; campaign_id = $campaignId; run_id = $runId; target_digest = $digest
        harness_id = 'fixture'; completion = 'complete'; verdict = 'pass'; runtime_outcome = 'completed'
        termination_verified = $true; containment = 'verified'; currentness = 'current'; validation = 'valid'
        can_approve_current = $true; failure_reason = $null; summary = 'mechanical lifecycle sync fixture'
        findings = @(); started_at = '2026-08-15T00:00:00Z'; ended_at = '2026-08-15T00:00:01Z'; duration_ms = 1000
    }
    Publish-ReviewRunResultFact -StoreRoot $store -CampaignId $campaignId -RunId $runId -Fact $fact | Out-Null
    Complete-ReviewAuthorityClaim -StoreRoot $store -CampaignId $campaignId -RunId $runId -TargetLineage $targetLineage -Disposition released -ObservedAt '2026-08-15T00:00:01Z' | Out-Null
}

$scratchRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('lifecycle-boundary-sync-' + [guid]::NewGuid().ToString('N'))
try {
    $null = New-Item -ItemType Directory -Path $scratchRoot -Force

    # Ordered nine-boundary sync scenario
    $orderedProject = Join-Path $scratchRoot 'ordered'
    New-MinimalProject -ProjectRoot $orderedProject
    foreach ($boundary in @('specify', 'clarify', 'plan', 'tasks', 'before-implement', 'review-signoff', 'retro', 'iteration-closeout')) {
        if ($boundary -eq 'review-signoff') { Add-LifecycleCampaignResult -ProjectRoot $orderedProject }
        $syncResult = Invoke-TestScript -ScriptPath $syncScript -ArgumentList @('-ProjectPath', $orderedProject, '-BoundaryType', $boundary, '-FeatureRef', '022-hotfix-schema-tests', '-IterationNumber', '001')
        if ($syncResult.ExitCode -ne 0) {
            Write-Fail ("Boundary sync failed for '{0}':`n{1}" -f $boundary, ($syncResult.Output -join [Environment]::NewLine))
            exit 1
        }
    }

    # Feature-closeout enforces the feature-closeout-working-tree-gate (sync-boundary-state.ps1): all
    # implementation surfaces — including the artifacts auto-rendered/written during the preceding boundary
    # syncs (e.g. the iteration-closeout dashboard) — must be committed before feature-closeout. Mirror the
    # real lifecycle's boundary-commit discipline by committing the scratch project before closing out.
    $null = & git -C $orderedProject add -A 2>&1
    $null = & git -C $orderedProject commit -m 'Commit iteration artifacts before feature closeout' --quiet 2>&1

    $featureCloseoutResult = Invoke-TestScript -ScriptPath $syncScript -ArgumentList @('-ProjectPath', $orderedProject, '-BoundaryType', 'feature-closeout', '-FeatureRef', '022-hotfix-schema-tests', '-IterationNumber', '001')
    if ($featureCloseoutResult.ExitCode -ne 0) {
        Write-Fail ("Feature closeout sync failed:`n{0}" -f ($featureCloseoutResult.Output -join [Environment]::NewLine))
        exit 1
    }

    $decisionsContent = Get-Content -LiteralPath (Join-Path $orderedProject '.squad\decisions.md') -Raw -Encoding UTF8
    $boundaryMatches = [regex]::Matches($decisionsContent, 'Boundary sync:\s*(specify|clarify|plan|tasks|before-implement|review-signoff|retro|iteration-closeout|feature-closeout)')
    $actualOrder = @($boundaryMatches | ForEach-Object { $_.Groups[1].Value })
    $expectedOrder = @('specify', 'clarify', 'plan', 'tasks', 'before-implement', 'review-signoff', 'retro', 'iteration-closeout', 'feature-closeout')
    if ($actualOrder.Count -ne $expectedOrder.Count -or (($actualOrder -join ',') -ne ($expectedOrder -join ','))) {
        Write-Fail ("Expected ordered boundary sync entries '{0}' but found '{1}'." -f ($expectedOrder -join ', '), ($actualOrder -join ', '))
        exit 1
    }

    if ($decisionsContent -match 'Auth Commit Hash\*\*:\s*HEAD') {
        Write-Fail 'Boundary sync ledger recorded the literal HEAD instead of a durable commit hash.'
        exit 1
    }

    # 202 T032 (B4F-146's class): the feature-closeout sync ASKS for the closeout, so the pointer still names the feature;
    # the human's approval clears it.
    $featureJson = Get-Content -LiteralPath (Join-Path $orderedProject '.specify\feature.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([string]::IsNullOrWhiteSpace([string]$featureJson.feature_directory)) {
        Write-Fail 'Asking for the feature closeout already cleared .specify\feature.json; it is cleared by the approval.'
        exit 1
    }
    . (Join-Path $repoRoot 'extensions\specrew-speckit\scripts\shared-governance.ps1')
    . (Join-Path $PSScriptRoot '..\support\cited-typed-turn.ps1')
    $closeoutContext = Get-Content -LiteralPath (Join-Path $orderedProject '.specrew\start-context.json') -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 20 -AsHashtable
    $pendingCrossing = if ($closeoutContext.Contains('boundary_enforcement') -and $closeoutContext['boundary_enforcement'] -is [System.Collections.IDictionary] -and $closeoutContext['boundary_enforcement'].Contains('pending_crossing')) { $closeoutContext['boundary_enforcement']['pending_crossing'] } else { $null }
    $fromBoundary = if ($pendingCrossing -is [System.Collections.IDictionary] -and $pendingCrossing.Contains('from_boundary') -and $pendingCrossing['from_boundary']) { [string]$pendingCrossing['from_boundary'] } else { 'iteration-closeout' }
    $oob = Get-SpecrewFixtureOutOfBandSplat -Reason 'fixture: no recorded crossing waits for the closeout verdict; this suite tests the boundary sync ordering around an approval'
    $closeoutVerdict = Add-SpecrewBoundaryAuthorization -ProjectRoot $orderedProject -CurrentBoundary $fromBoundary -AuthorizedBoundary 'feature-closeout' -AuthorizingHuman 'Test User' -VerdictText 'approved for feature-closeout' @oob
    if ($null -eq $closeoutVerdict -or [string]$closeoutVerdict.AuthorizedBoundary -ne 'feature-closeout') {
        Write-Fail 'The feature-closeout approval was not recorded.'
        exit 1
    }
    $featureJson = Get-Content -LiteralPath (Join-Path $orderedProject '.specify\feature.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    if (-not [string]::IsNullOrWhiteSpace([string]$featureJson.feature_directory)) {
        Write-Fail 'The feature-closeout approval should clear .specify\feature.json.'
        exit 1
    }

    Write-Pass 'All nine lifecycle boundaries recorded ordered sync entries with durable commit hashes'

    # Drift visibility scenario
    $driftProject = Join-Path $scratchRoot 'drift'
    New-MinimalProject -ProjectRoot $driftProject
    foreach ($boundary in @('specify', 'clarify', 'plan', 'tasks')) {
        $syncResult = Invoke-TestScript -ScriptPath $syncScript -ArgumentList @('-ProjectPath', $driftProject, '-BoundaryType', $boundary, '-FeatureRef', '022-hotfix-schema-tests', '-IterationNumber', '001')
        if ($syncResult.ExitCode -ne 0) {
            Write-Fail ("Boundary sync failed for drift setup '{0}':`n{1}" -f $boundary, ($syncResult.Output -join [Environment]::NewLine))
            exit 1
        }
    }

    # NOTE: keep this fixture markdown lint-clean (single trailing newline below) so the F-033
    # pre-boundary markdownlint gate does not auto-fix + HALT the drift iteration-closeout sync.
    [System.IO.File]::WriteAllText((Join-Path $driftProject 'specs\022-hotfix-schema-tests\iterations\001\review.md'), @'
# Review: Iteration 001

**Schema**: v1

**Overall Verdict**: accepted

'@, [System.Text.UTF8Encoding]::new($false))

    $staleResult = Invoke-TestScript -ScriptPath $startScript -ArgumentList @('-ProjectPath', $driftProject, '-NoLaunch', '-RecoveryChoice', 'C')
    $staleOutput = $staleResult.Output -join [Environment]::NewLine
    if ($staleOutput -notmatch 'Stale state detected' -or $staleOutput -notmatch 'Late boundary sync mismatch' -or $staleOutput -notmatch 'review-signoff') {
        Write-Fail ("Restart validation did not expose the late-boundary drift clearly:`n{0}" -f $staleOutput)
        exit 1
    }

    # Commit the start-generated session artifacts (.specrew/*.md etc.) before the out-of-order
    # iteration-closeout sync, mirroring real boundary-commit discipline so the F-033 pre-boundary
    # markdownlint gate does not auto-fix generated files and HALT. This does not affect the stale /
    # out-of-order drift detection the sync still records below.
    $null = & git -C $driftProject add -A 2>&1
    $null = & git -C $driftProject commit -m 'Commit session artifacts before out-of-order closeout' --quiet 2>&1

    $warningResult = Invoke-TestScript -ScriptPath $syncScript -ArgumentList @('-ProjectPath', $driftProject, '-BoundaryType', 'iteration-closeout', '-FeatureRef', '022-hotfix-schema-tests', '-IterationNumber', '001')
    if ($warningResult.ExitCode -ne 0) {
        Write-Fail ("Out-of-order iteration closeout sync failed:`n{0}" -f ($warningResult.Output -join [Environment]::NewLine))
        exit 1
    }

    $warningContent = Get-Content -LiteralPath (Join-Path $driftProject '.squad\decisions.md') -Raw -Encoding UTF8
    if ($warningContent -notmatch 'Boundary sync warning:\s*iteration-closeout' -or $warningContent -notmatch 'Expected next boundary ''before-implement''') {
        Write-Fail 'Lifecycle evidence did not record the out-of-order late-boundary warning.'
        exit 1
    }

    Write-Pass 'Late-boundary drift remains visible through restart validation and ledger evidence'

    # F-054: enforce the authoritative lifecycle placement of the surfaced lifecycle-adjacent commands.
    # checklist -> before-plan, analyze -> before-implement (after a complete tasks.md), taskstoissues -> deferred.
    $extensionMetadata = Get-Content -LiteralPath (Join-Path $repoRoot 'extensions\specrew-speckit\extension.yml') -Raw -Encoding UTF8
    if ($null -ne $deployedExtensionRoot) {
        # The module's extension.yml against the DEPLOYED project's copy - the repo's own mirror on a self-host
        # run, the bootstrapped project's on a package run. A package with no deployed project to compare against
        # skips the comparison and says so, rather than failing on a directory packages never carry.
        $extensionMetadataMirror = Get-Content -LiteralPath (Join-Path $deployedExtensionRoot 'extension.yml') -Raw -Encoding UTF8
        if ($extensionMetadata -ne $extensionMetadataMirror) {
            Write-Fail ("extension.yml in the module and in the deployed project ({0}) have drifted; lifecycle-adjacent metadata must stay identical." -f $deployedExtensionRoot)
            exit 1
        }
        Write-Pass ("extension.yml in the module matches the deployed project's copy ({0})" -f $deployedExtensionRoot)
    }
    else {
        Write-Host '[info] no deployed project to compare extension.yml against (set SPECREW_DEPLOYED_PROJECT to a project bootstrapped from this package); comparison skipped.'
    }
    foreach ($placement in @(
            @{ Command = 'speckit.checklist'; Placement = 'before-plan' },
            @{ Command = 'speckit.analyze'; Placement = 'before-implement' },
            @{ Command = 'speckit.taskstoissues'; Placement = 'deferred' }
        )) {
        $pattern = "name:\s*$([regex]::Escape($placement.Command))\s*[\r\n]+\s*placement:\s*$([regex]::Escape($placement.Placement))"
        if ($extensionMetadata -notmatch $pattern) {
            Write-Fail ("extension.yml does not record the authoritative placement '{0}' for '{1}'." -f $placement.Placement, $placement.Command)
            exit 1
        }
    }

    $beforePlanSurface = Get-Content -LiteralPath (Join-Path $repoRoot 'extensions\specrew-speckit\commands\speckit.specrew-speckit.before-plan.md') -Raw -Encoding UTF8
    if ($beforePlanSurface -notlike '*/speckit.checklist*') {
        Write-Fail 'before-plan command surface does not surface /speckit.checklist.'
        exit 1
    }

    $beforeImplementSurface = Get-Content -LiteralPath (Join-Path $repoRoot 'extensions\specrew-speckit\commands\speckit.specrew-speckit.before-implement.md') -Raw -Encoding UTF8
    if ($beforeImplementSurface -notlike '*/speckit.analyze*') {
        Write-Fail 'before-implement command surface does not surface /speckit.analyze.'
        exit 1
    }
    if ($beforeImplementSurface -notmatch '(?i)return at the before-implement') {
        Write-Fail 'before-implement command surface does not redirect premature /speckit.analyze use back to the before-implement boundary.'
        exit 1
    }
    if (($beforeImplementSurface -notmatch '(?i)complete[d]?\s+`?tasks\.md') -and ($beforeImplementSurface -notmatch '(?i)after\s+`?/?speckit\.tasks')) {
        Write-Fail 'before-implement command surface does not gate /speckit.analyze on a complete tasks.md produced by /speckit.tasks.'
        exit 1
    }
    # Premature analyze guidance must not appear at the before-plan boundary (placement discipline).
    if ($beforePlanSurface -like '*/speckit.analyze*') {
        Write-Fail 'before-plan command surface must not surface /speckit.analyze (analyze belongs at before-implement after tasks.md).'
        exit 1
    }

    Write-Pass 'Lifecycle-adjacent command placements (checklist=before-plan, analyze=before-implement, taskstoissues=deferred) are authoritative and consistent'
    exit 0
}
finally {
    # The root is removed only when it is this run's own temp folder: non-empty, under the temp folder (the platform's
    # comparison, undetermined read as distinct), and named <name>-<32 hex>. Anything else is left in place, with a warning.
    if (-not (Get-Command -Name 'Get-ContinuousCoReviewPathComparison' -ErrorAction SilentlyContinue)) { . (Join-Path $repoRoot 'scripts/internal/continuous-co-review/path-identity.ps1') }
    $scratchTempRoot = [System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath())
    $scratchRootFull = if ([string]::IsNullOrEmpty([string]$scratchRoot)) { '' } else { [System.IO.Path]::GetFullPath([string]$scratchRoot) }
    $scratchTempComparison = Get-ContinuousCoReviewPathComparison -Path $scratchTempRoot -WhenUndetermined 'distinct'
    if (-not [string]::IsNullOrEmpty($scratchRootFull) -and $scratchRootFull.StartsWith($scratchTempRoot, $scratchTempComparison) -and [System.IO.Path]::GetFileName($scratchRootFull) -cmatch '^lifecycle-boundary-sync-[0-9a-f]{32}$') {
        Remove-Item -LiteralPath $scratchRootFull -Recurse -Force -ErrorAction SilentlyContinue
    }
    else { Write-Warning ("the scratch root '{0}' is not this run's own temp folder; it was not removed" -f [string]$scratchRoot) }
}
