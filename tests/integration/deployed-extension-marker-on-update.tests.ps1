#requires -Version 7.0

# B5F-039 / B5F-042 follow-up (maintainer ruling 2026-11-11): a private home for this run, so no hook file is written
# into the real home and no other suite's review preflight sees a change (tests/support/private-test-home.ps1). It is
# taken in the file's ONE root BeforeAll below: Pester runs only the last BeforeAll at a level (DRIFT-057).
AfterAll { Exit-SpecrewPrivateTestHome -State $script:PrivateTestHome }
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# DRIFT-005 (2026-08-22): A CONTROL THAT REFUSES MUST BE PROVEN TO FIRE ON THE PATH ITS OWN REMEDY
# NAMES.
#
# W43 added an integrity check for the deployed extension, and a suite that exercised it. Every case in
# that suite called `Write-SpecrewDeployedExtensionMarker` directly. None of them went through
# `specrew update` - the command the check's own refusal message names as the way back.
#
# On the real path the stamp sat AFTER `if ($PassThru) { ... return }` in deploy-speckit-extension.ps1,
# and both init and update invoke that script with -PassThru. So the marker was never written, the check
# fails open by design, and the guarantee was silently inactive for every project. Nothing crashed. The
# unit suite stayed green throughout, because it was proving the control in the shape I had invoked it
# rather than the shape a consumer reaches.
#
# So these cases drive the REAL commands end to end. They are slower than a unit suite on purpose: the
# defect lived exactly in the gap the fast version could not see.

BeforeAll {
    . (Join-Path $PSScriptRoot '../support/private-test-home.ps1')
    $script:PrivateTestHome = Enter-SpecrewPrivateTestHome -Label 'deployed-extension-marker-on-update.tests'
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
    $script:MarkerRelative = '.specify/extensions/specrew-speckit/.specrew-extension-runtime.json'

    function script:New-ManagedProject {
        # A project shaped like one that has been through init: Specrew-managed, with a deployed
        # extension directory already present. `specrew update` skips .specify entirely when it is
        # absent, so a fixture without one would pass this suite while proving nothing.
        $root = Join-Path ([IO.Path]::GetTempPath()) ('drift005-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path (Join-Path $root '.specrew') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $root '.specify/extensions/specrew-speckit/scripts') -Force | Out-Null
        # W52 aftermath: a MINIMAL Specrew-managed marker written inline, never copied from the repo's
        # own .specrew - that directory is machinery the reviewed-state digest strips, so a fixture
        # depending on it passes in the working tree and fails in the frozen tree a reviewer is handed
        # (method rule 5's world-gap, measured by two failed review launches).
        Set-Content -LiteralPath (Join-Path $root '.specrew/config.yml') -Value "specrew_version: `"0.40.0`"`nbootstrap_mode: `"fixture`"" -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root '.specify/extensions/specrew-speckit/scripts/placeholder.ps1') -Value '# pre-existing deployment' -Encoding UTF8
        return $root
    }

    function script:Get-MarkerPath {
        param([Parameter(Mandatory)][string]$Root)
        return (Join-Path $Root $script:MarkerRelative)
    }

    # The validator's check, lifted the same way the unit suite lifts it.
    . (Join-Path $script:RepoRoot 'extensions\specrew-speckit\scripts\shared-governance.ps1')
    $t = $null; $e = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile(
        (Join-Path $script:RepoRoot 'extensions\specrew-speckit\scripts\validate-governance.ps1'), [ref]$t, [ref]$e)
    $fn = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
            $n.Name -eq 'Test-DeployedExtensionIntegrity' }, $true) | Select-Object -First 1
    if (-not $fn) { throw 'Test-DeployedExtensionIntegrity not found' }
    . ([scriptblock]::Create($fn.Extent.Text))
}

Describe 'DRIFT-005 the marker is written by the command its own refusal names' {
    It 'ACCEPTANCE: after a real specrew update, the marker exists and a later hand-edit is refused' {
        # Both halves in one case, deliberately. "The marker exists" is not the guarantee; "an edit is
        # refused" is, and separating them would let the first pass while the second was never checked -
        # which is the shape of the defect this case exists to prevent.
        $root = New-ManagedProject
        try {
            & pwsh -NoProfile -File (Join-Path $script:RepoRoot 'scripts/specrew-update.ps1') -ProjectPath $root *> $null
            $LASTEXITCODE | Should -Be 0 -Because 'the update itself must succeed for the rest to mean anything'

            (Test-Path -LiteralPath (Get-MarkerPath -Root $root) -PathType Leaf) |
                Should -BeTrue -Because 'specrew update is the remedy the refusal names, so it must be the path that arms the check'

            $validator = Join-Path $root '.specify/extensions/specrew-speckit/scripts/validate-governance.ps1'
            (Test-Path -LiteralPath $validator -PathType Leaf) | Should -BeTrue
            Add-Content -LiteralPath $validator -Value '# hand-patched to clear a blocker' -Encoding UTF8

            $errors = [System.Collections.Generic.List[string]]::new()
            Test-DeployedExtensionIntegrity -ProjectRoot $root -Errors $errors
            @($errors).Count | Should -Be 1
            $errors[0] | Should -Match 'validate-governance\.ps1'
            $errors[0] | Should -Match 'specrew update --project-path'
        }
        finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'stamps on the -PassThru call shape, which is the one every caller uses' {
        # The defect in one case. init and update both invoke the deploy script with -PassThru; the stamp
        # sat below that early return. Deleting the stamp, or moving it back under the return, turns this
        # red - a string match on the file could not tell the difference.
        $root = New-ManagedProject
        try {
            $null = & pwsh -NoProfile -File (Join-Path $script:RepoRoot 'extensions/specrew-speckit/scripts/deploy-speckit-extension.ps1') `
                -ProjectPath $root -RefreshExisting -PassThru *> $null
            (Test-Path -LiteralPath (Get-MarkerPath -Root $root) -PathType Leaf) | Should -BeTrue
        }
        finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'stamps on the init path too, whichever of its two branches this machine takes' {
        # specrew init routes through Invoke-SpecKitExtensionDeployment rather than calling the deploy
        # script directly. It was never traced when W43 landed, so it is traced here rather than assumed.
        #
        # That helper branches: `specify extension add --dev` when the Spec Kit CLI is present, and the
        # deploy script with -PassThru when it is not. Which one runs depends on the machine, so this
        # case asserts the OUTCOME both must produce rather than the branch it happened to take - and
        # both were separately unstamped before this fix.
        $root = New-ManagedProject
        try {
            Remove-Item -LiteralPath (Join-Path $root '.specify/extensions/specrew-speckit') -Recurse -Force
            . (Join-Path $script:RepoRoot 'scripts/init/_utilities.ps1')
            . (Join-Path $script:RepoRoot 'scripts/init/spec-kit-deploy.ps1')
            $null = Invoke-SpecKitExtensionDeployment `
                -ProjectPath $root `
                -RepoRoot $script:RepoRoot `
                -FallbackScriptPath (Join-Path $script:RepoRoot 'extensions/specrew-speckit/scripts/deploy-speckit-extension.ps1') `
                -PreviewOnly:$false *> $null
            (Test-Path -LiteralPath (Get-MarkerPath -Root $root) -PathType Leaf) | Should -BeTrue
        }
        finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'writes no marker on a dry run, because a preview must not mint a fact' {
        $root = New-ManagedProject
        try {
            $null = & pwsh -NoProfile -File (Join-Path $script:RepoRoot 'extensions/specrew-speckit/scripts/deploy-speckit-extension.ps1') `
                -ProjectPath $root -RefreshExisting -PassThru -DryRun *> $null
            (Test-Path -LiteralPath (Get-MarkerPath -Root $root) -PathType Leaf) | Should -BeFalse
        }
        finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'the marker describes what is on disk, not what the package intended' {
        # Written after the copy, so its hashes match the deployed bytes. If it were written first, the
        # check would compare a deployment against a prediction of itself and drift would read clean.
        $root = New-ManagedProject
        try {
            $null = & pwsh -NoProfile -File (Join-Path $script:RepoRoot 'extensions/specrew-speckit/scripts/deploy-speckit-extension.ps1') `
                -ProjectPath $root -RefreshExisting -PassThru *> $null
            $errors = [System.Collections.Generic.List[string]]::new()
            Test-DeployedExtensionIntegrity -ProjectRoot $root -Errors $errors
            @($errors).Count | Should -Be 0 -Because 'a freshly deployed tree must verify against its own marker'
        }
        finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Describe 'E147 (feature 207): specrew update delivers the fix to both halves, and a half-updated project cannot mix them' {
    It 'replaces older copies of the three changed files with the module''s bytes, and both markers match what is on disk' {
        # The fix touches shared-governance.ps1 and validate-governance.ps1 (deployed under .specify) and
        # review-signoff-evidence-gate.ps1 (the review engine, deployed under scripts/internal/continuous-co-review when the
        # project has a .squad). An older copy of each must be replaced by `specrew update`, with both hash files restamped.
        $root = New-ManagedProject
        try {
            New-Item -ItemType Directory -Path (Join-Path $root '.squad') -Force | Out-Null
            & pwsh -NoProfile -File (Join-Path $script:RepoRoot 'scripts/specrew-update.ps1') -ProjectPath $root *> $null
            $LASTEXITCODE | Should -Be 0 -Because 'the first update deploys both halves'
            $pairs = [ordered]@{
                '.specify/extensions/specrew-speckit/scripts/shared-governance.ps1'   = 'extensions/specrew-speckit/scripts/shared-governance.ps1'
                '.specify/extensions/specrew-speckit/scripts/validate-governance.ps1' = 'extensions/specrew-speckit/scripts/validate-governance.ps1'
                'scripts/internal/continuous-co-review/review-signoff-evidence-gate.ps1' = 'scripts/internal/continuous-co-review/review-signoff-evidence-gate.ps1'
            }
            foreach ($target in $pairs.Keys) {
                (Test-Path -LiteralPath (Join-Path $root $target) -PathType Leaf) | Should -BeTrue -Because "$target is deployed"
                Set-Content -LiteralPath (Join-Path $root $target) -Value '# an older copy, before E147' -Encoding UTF8
            }
            & pwsh -NoProfile -File (Join-Path $script:RepoRoot 'scripts/specrew-update.ps1') -ProjectPath $root *> $null
            $LASTEXITCODE | Should -Be 0
            foreach ($target in $pairs.Keys) {
                $deployed = [IO.File]::ReadAllText((Join-Path $root $target)).Replace("`r`n", "`n")
                $module = [IO.File]::ReadAllText((Join-Path $script:RepoRoot $pairs[$target])).Replace("`r`n", "`n")
                $deployed | Should -BeExactly $module -Because "specrew update replaces the older $target with the module's copy"
            }
            $errors = [System.Collections.Generic.List[string]]::new()
            Test-DeployedExtensionIntegrity -ProjectRoot $root -Errors $errors
            @($errors).Count | Should -Be 0 -Because 'the .specify hash file was restamped from what is on disk'
            . (Join-Path $script:RepoRoot 'scripts/internal/review-engine-resolution.ps1')
            $engine = Resolve-SpecrewReviewEngineRoot -ProjectRoot $root -InstalledRuntimeRoot (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review')
            [string]$engine.source | Should -BeExactly 'project-deployed' -Because 'the engine hash file matches the deployed engine and the module'
        }
        finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'a project whose engine copy is older than the module refuses review until updated, and the validator reads only its own copy' {
        # The one split state: the new module installed, `specrew update` not yet run. The project's engine copy and its
        # hash file agree with each other (an older update wrote both), but not with the module: a review launch refuses
        # and names the update. The validator cannot mix halves either: it loads shared-governance from its own folder.
        $root = New-ManagedProject
        try {
            New-Item -ItemType Directory -Path (Join-Path $root '.squad') -Force | Out-Null
            & pwsh -NoProfile -File (Join-Path $script:RepoRoot 'scripts/specrew-update.ps1') -ProjectPath $root *> $null
            $LASTEXITCODE | Should -Be 0
            . (Join-Path $script:RepoRoot 'scripts/internal/review-engine-resolution.ps1')
            $runtime = Join-Path $root 'scripts/internal/continuous-co-review'
            $gate = Join-Path $runtime 'review-signoff-evidence-gate.ps1'
            $older = [IO.File]::ReadAllText($gate) -replace '(?s)function Test-ReviewCampaignPathIsIterationPlan \{.*?(?=function Test-ReviewCampaignPathIsRecordKind \{)', ''
            [IO.File]::WriteAllText($gate, $older, [Text.UTF8Encoding]::new($false))
            $markerPath = Join-Path $runtime '.specrew-runtime.json'
            $marker = Get-Content -LiteralPath $markerPath -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 12
            $managed = @(ConvertTo-SpecrewReviewRuntimeManagedFileManifest -RuntimeRoot $runtime -ManagedFiles $marker.managed_files)
            $marker.runtime_bundle_sha256 = Get-SpecrewReviewRuntimeBundleSha256 -RuntimeRoot $runtime -ManagedFiles $managed
            [IO.File]::WriteAllText($markerPath, ($marker | ConvertTo-Json -Depth 12), [Text.UTF8Encoding]::new($false))
            $refusal = $null
            try { $null = Resolve-SpecrewReviewEngineRoot -ProjectRoot $root -InstalledRuntimeRoot (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review') } catch { $refusal = $_.Exception.Message }
            $refusal | Should -BeLike 'review-engine-version-mismatch:*specrew update*' -Because 'an older engine copy never runs beside a newer module'
            $validatorText = [IO.File]::ReadAllText((Join-Path $root '.specify/extensions/specrew-speckit/scripts/validate-governance.ps1'))
            $validatorText | Should -Match ([regex]::Escape("Join-Path `$PSScriptRoot 'shared-governance.ps1'")) -Because 'the deployed validator loads the shared functions beside it, never the module''s'
            & pwsh -NoProfile -File (Join-Path $script:RepoRoot 'scripts/specrew-update.ps1') -ProjectPath $root *> $null
            $LASTEXITCODE | Should -Be 0
            [string](Resolve-SpecrewReviewEngineRoot -ProjectRoot $root -InstalledRuntimeRoot (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review')).source |
                Should -BeExactly 'project-deployed' -Because 'after the update both halves are the module''s'
        }
        finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
    }
}