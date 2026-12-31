#requires -Version 7.0
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# DRIFT-007 (2026-08-22): W38 AND W34-A HAD NO MUTUALLY SATISFIABLE STATE, AND THE CAUSE WAS UNIVERSAL.
#
#   derived block present -> W38 fails: the cited run's tree is not the current tree.
#   derived block absent  -> W34-A's absence arm hard-fails for any record with observed authorship.
#
# Each check's only offered remedy was the state the other refused.
#
# The cause: the reviewed-state digest excludes `.specrew/`, `.specify/`, `.squad/`, `.scratch/` and six
# named `.pending` byproducts - but not `specs/`. review.md, drift-log.md, state.md and every closeout
# artifact are inside the digest, so RECORDING a review moves the tree the review is measured against.
# Every run went stale at its own recording commit. It shipped four days before it first met a project
# that committed a result.
#
# WHY A FULL SUITE MISSED IT: nothing in the W38 suite ever committed the record it had just written.
# Every case checked a citation against a tree, correctly, in isolation - the third defect this week
# proven right in isolation and never exercised through the sequence a real project follows.
#
# So these cases run the sequence: real git repo, real reviewed-state digest, real authority-store
# result, real derived block, a real commit of the record, and only then validation.

BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
    . (Join-Path $script:RepoRoot 'extensions\specrew-speckit\scripts\shared-governance.ps1')
    . (Join-Path $script:RepoRoot 'scripts\internal\continuous-co-review\reviewed-state-digest.ps1')

    # The check under test, lifted from the shipped validator rather than reimplemented.
    $t = $null; $e = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile(
        (Join-Path $script:RepoRoot 'extensions\specrew-speckit\scripts\validate-governance.ps1'), [ref]$t, [ref]$e)
    foreach ($name in @('Test-ReviewCitedRunEvidence', 'Write-TrustHardeningWarning')) {
        $fn = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                $n.Name -eq $name }, $true) | Select-Object -First 1
        if (-not $fn) { throw "$name not found in the shipped validator" }
        . ([scriptblock]::Create($fn.Extent.Text))
    }

    function script:Invoke-Git {
        param([Parameter(Mandatory)][string]$Root, [Parameter(Mandatory)][string[]]$GitArgs)
        $out = & git -C $Root @GitArgs 2>&1
        if ($LASTEXITCODE -ne 0) { throw ("git {0} failed: {1}" -f ($GitArgs -join ' '), ($out -join '; ')) }
        return $out
    }

    function script:New-ReviewedProject {
        # A project with source, a governed iteration, and a committed history - the shape the digest
        # and the store both assume. Nothing here is mocked: the tree-ids come from the real digest.
        $root = Join-Path ([IO.Path]::GetTempPath()) ('drift007-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path (Join-Path $root 'src') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $root 'specs/001-fixture/iterations/001') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $root 'src/app.ts') -Value 'export const hello = () => "hi";' -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root 'src/util.ts') -Value 'export const add = (a: number, b: number) => a + b;' -Encoding UTF8
        Invoke-Git -Root $root -GitArgs @('init', '--quiet') | Out-Null
        Invoke-Git -Root $root -GitArgs @('config', 'user.email', 'fixture@example.invalid') | Out-Null
        Invoke-Git -Root $root -GitArgs @('config', 'user.name', 'Fixture') | Out-Null
        Invoke-Git -Root $root -GitArgs @('add', '-A') | Out-Null
        Invoke-Git -Root $root -GitArgs @('commit', '--quiet', '-m', 'the code under review') | Out-Null
        return $root
    }

    function script:Write-StoreResult {
        # A real ReviewResult in the real store layout, frozen against the tree that exists NOW.
        param(
            [Parameter(Mandatory)][string]$Root,
            [Parameter(Mandatory)][string]$TargetDigest,
            [string]$RunId = 'run-20260822-101500000-abcdef01'
        )
        $runDir = Join-Path $Root ".specrew/review/authority/campaigns/cmp-drift007/runs/$RunId"
        New-Item -ItemType Directory -Path $runDir -Force | Out-Null
        $result = [ordered]@{
            schema_version = '1.0'; campaign_id = 'cmp-drift007'; run_id = $RunId
            target_digest = $TargetDigest; harness_id = 'fixture-harness'
            completion = 'complete'; verdict = 'pass'; runtime_outcome = 'completed'
            termination_verified = $true; containment = 'verified'; currentness = 'current'
            validation = 'valid'; can_approve_current = $true; failure_reason = $null
            summary = 'Reviewed the fixture source.'; findings = @()
            started_at = '2026-08-22T10:15:00Z'; ended_at = '2026-08-22T10:16:00Z'; duration_ms = 60000
            examined_paths = @('src/app.ts', 'src/util.ts')
        }
        [IO.File]::WriteAllText((Join-Path $runDir 'result.json'),
            (($result | ConvertTo-Json -Depth 12) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
        return $RunId
    }

    function script:Write-ReviewRecord {
        # The record as a real closeout writes it: prose plus the derived block, which is where the run
        # id the validator reads actually comes from.
        param([Parameter(Mandatory)][string]$Root)
        $block = Get-SpecrewDerivedIndependenceBlock -ProjectRoot $Root
        $body = @(
            '# Review: Iteration 001'
            ''
            '**Overall Verdict**: accepted'
            ''
            '## Independence'
            ''
            $block
            ''
        ) -join [Environment]::NewLine
        $path = Join-Path $Root 'specs/001-fixture/iterations/001/review.md'
        [IO.File]::WriteAllText($path, $body, [Text.UTF8Encoding]::new($false))
        return $path
    }

    function script:Get-StaleErrors {
        param([Parameter(Mandatory)][string]$Root)
        $reviewPath = Join-Path $Root 'specs/001-fixture/iterations/001/review.md'
        $errors = [System.Collections.Generic.List[string]]::new()
        $script:ValidatorSoftWarnings = 0
        Test-ReviewCitedRunEvidence -ProjectRoot $Root -ReviewLines @(Get-Content -LiteralPath $reviewPath -Encoding UTF8) -Errors $errors
        return @($errors)
    }

    function script:Get-CurrentTree {
        param([Parameter(Mandatory)][string]$Root)
        $state = Get-ContinuousCoReviewReviewedStateDigest -RepoRoot $Root
        if ($null -eq $state -or -not [bool]$state.ok) { throw 'the fixture digest did not compute' }
        return [string]$state.tree_id
    }
}

Describe 'DRIFT-007 a project that records a review can still validate' {
    It 'ACCEPTANCE: write the record, COMMIT it, and validation passes' {
        # The case the W38 suite never had. Everything before the commit was already green; the commit
        # is what moved the tree, and the commit is what every real project does next.
        $root = New-ReviewedProject
        try {
            $reviewed = Get-CurrentTree -Root $root
            $null = Write-StoreResult -Root $root -TargetDigest $reviewed
            $null = Write-ReviewRecord -Root $root
            Invoke-Git -Root $root -GitArgs @('add', '-A') | Out-Null
            Invoke-Git -Root $root -GitArgs @('commit', '--quiet', '-m', 'record the review') | Out-Null

            (Get-CurrentTree -Root $root) | Should -Not -Be $reviewed -Because 'recording the review DOES move the digest; that is the premise, not the bug'
            @(Get-StaleErrors -Root $root) | Should -BeNullOrEmpty -Because 'only records moved, and records are not the reviewed surface'
        }
        finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'goes stale the moment source changes, and names what moved' {
        # The guarantee W38 exists for, kept. If this ever passes, the fix has become a hole.
        $root = New-ReviewedProject
        try {
            $reviewed = Get-CurrentTree -Root $root
            $null = Write-StoreResult -Root $root -TargetDigest $reviewed
            $null = Write-ReviewRecord -Root $root
            Set-Content -LiteralPath (Join-Path $root 'src/app.ts') -Value 'export const hello = () => "CHANGED";' -Encoding UTF8
            Invoke-Git -Root $root -GitArgs @('add', '-A') | Out-Null
            Invoke-Git -Root $root -GitArgs @('commit', '--quiet', '-m', 'change the code after the review') | Out-Null

            $errors = @(Get-StaleErrors -Root $root)
            @($errors).Count | Should -Be 1
            $errors[0] | Should -Match 'source file\(s\) have changed since'
            $errors[0] | Should -Match 'src/app\.ts'
        }
        finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'still goes stale when source and records move together' {
        # The realistic rework shape - a fix plus its drift entry - must not hide behind the records.
        $root = New-ReviewedProject
        try {
            $reviewed = Get-CurrentTree -Root $root
            $null = Write-StoreResult -Root $root -TargetDigest $reviewed
            $null = Write-ReviewRecord -Root $root
            Set-Content -LiteralPath (Join-Path $root 'src/util.ts') -Value 'export const add = (a: number, b: number) => a + b + 0;' -Encoding UTF8
            Set-Content -LiteralPath (Join-Path $root 'specs/001-fixture/iterations/001/drift-log.md') -Value "# Drift`n`n- something" -Encoding UTF8
            Invoke-Git -Root $root -GitArgs @('add', '-A') | Out-Null
            Invoke-Git -Root $root -GitArgs @('commit', '--quiet', '-m', 'fix plus its record') | Out-Null

            $errors = @(Get-StaleErrors -Root $root)
            @($errors).Count | Should -Be 1
            $errors[0] | Should -Match 'src/util\.ts'
        }
        finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'E157: a plan written after the round still goes stale, is called a reviewed file, and the message says where notes go' {
        # Feature 207 E157 (found in a downstream project on beta42): bookkeeping written into an iteration's plan.md after
        # the last round counts against the review - that stays - but the message called it "source file(s)" and said
        # nothing about where such notes belong. A code change beside it is still named as source.
        $root = New-ReviewedProject
        try {
            $plan = 'specs/001-fixture/iterations/001/plan.md'
            New-Item -ItemType Directory -Path (Join-Path $root '.specify'), (Join-Path $root '.specrew') -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $root 'specs/001-fixture/spec.md') -Value "# Feature Specification: Fixture`n`nBody." -Encoding UTF8
            Set-Content -LiteralPath (Join-Path $root $plan) -Value "# Iteration Plan: 001`n`n**Status**: executing`n**Capacity**: 3/10 points`n" -Encoding UTF8 -NoNewline
            Set-Content -LiteralPath (Join-Path $root '.specify/feature.json') -Value '{"feature":"001-fixture","feature_directory":"specs/001-fixture"}' -Encoding UTF8
            Set-Content -LiteralPath (Join-Path $root '.specrew/start-context.json') -Value '{"schema":"v2","session_state":{"active":true,"feature_ref":"001-fixture","iteration_number":"001","boundary_type":"review"}}' -Encoding UTF8
            Invoke-Git -Root $root -GitArgs @('add', '-A') | Out-Null
            Invoke-Git -Root $root -GitArgs @('commit', '--quiet', '-m', 'the active feature and its plan') | Out-Null
            $reviewed = Get-CurrentTree -Root $root
            $null = Write-StoreResult -Root $root -TargetDigest $reviewed
            $null = Write-ReviewRecord -Root $root
            Invoke-Git -Root $root -GitArgs @('add', '-A') | Out-Null
            Invoke-Git -Root $root -GitArgs @('commit', '--quiet', '-m', 'record the review') | Out-Null

            Set-Content -LiteralPath (Join-Path $root $plan) -Value "# Iteration Plan: 001`n`n**Status**: executing`n**Capacity**: 3/10 points (used: 3)`n`nReview round 2: done.`n" -Encoding UTF8 -NoNewline
            Invoke-Git -Root $root -GitArgs @('add', '-A') | Out-Null
            Invoke-Git -Root $root -GitArgs @('commit', '--quiet', '-m', 'bookkeeping after the last round') | Out-Null
            $errors = @(Get-StaleErrors -Root $root)
            @($errors).Count | Should -Be 1 -Because 'the changed plan still counts against the review'
            $errors[0] | Should -Match ([regex]::Escape("1 reviewed file(s) (the iteration's plan.md) have changed since"))
            $errors[0] | Should -Not -Match 'source file' -Because 'a plan is not product source'
            $errors[0] | Should -Match ([regex]::Escape('belong in state.md, drift-log.md or the quality/ folder'))
            $errors[0] | Should -Match ([regex]::Escape('restoring plan.md to its reviewed content clears that change'))

            Set-Content -LiteralPath (Join-Path $root 'src/app.ts') -Value 'export const hello = () => "CHANGED";' -Encoding UTF8
            Invoke-Git -Root $root -GitArgs @('add', '-A') | Out-Null
            Invoke-Git -Root $root -GitArgs @('commit', '--quiet', '-m', 'and a code change') | Out-Null
            $both = @(Get-StaleErrors -Root $root)
            @($both).Count | Should -Be 1
            $both[0] | Should -Match ([regex]::Escape("1 source file(s) and the iteration's plan.md have changed since")) -Because 'a code change is never described as only a plan change'
            $both[0] | Should -Match 'src/app\.ts'

            # Restoring the plan to its reviewed content clears the plan's part, as the advice says; the code change stays.
            Invoke-Git -Root $root -GitArgs @('checkout', 'HEAD~2', '--', $plan) | Out-Null
            Invoke-Git -Root $root -GitArgs @('commit', '--quiet', '-m', 'restore the plan') | Out-Null
            $restored = @(Get-StaleErrors -Root $root)
            @($restored).Count | Should -Be 1
            $restored[0] | Should -Match '1 source file\(s\) have changed since'
            $restored[0] | Should -Not -Match 'plan\.md'
        }
        finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'W48: a review recorded alongside a bundle refresh still validates' {
        # PINS EXISTING PROTECTION, found by a failed mutation proof: this detector needs no machinery
        # overlay, because both tree-ids are reviewed-state DIGEST trees and the digest's machinery
        # strip removes the deployed bundle from both sides before the diff exists. If this case ever
        # reds, that strip has regressed - the overlay belongs in the no-code guard, not here.
        $root = New-ReviewedProject
        try {
            # The full bundle, as deployed - worktree-reviewer dot-sources siblings at load.
            New-Item -ItemType Directory -Path (Join-Path $root 'scripts/internal') -Force | Out-Null
            Copy-Item -LiteralPath (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review') `
                -Destination (Join-Path $root 'scripts/internal/continuous-co-review') -Recurse -Force
            $bundle = Join-Path $root 'scripts/internal/continuous-co-review'
            Invoke-Git -Root $root -GitArgs @('add', '-A') | Out-Null
            Invoke-Git -Root $root -GitArgs @('commit', '--quiet', '-m', 'deploy the bundle') | Out-Null

            $reviewed = Get-CurrentTree -Root $root
            $null = Write-StoreResult -Root $root -TargetDigest $reviewed
            $null = Write-ReviewRecord -Root $root
            Set-Content -LiteralPath (Join-Path $bundle 'hook-health-receipt.ps1') -Value '# refreshed by update' -Encoding UTF8
            Invoke-Git -Root $root -GitArgs @('add', '-A') | Out-Null
            Invoke-Git -Root $root -GitArgs @('commit', '--quiet', '-m', 'record review; specrew update refresh') | Out-Null

            @(Get-StaleErrors -Root $root) | Should -BeNullOrEmpty -Because 'the human updating Specrew is not the code moving past its review'
        }
        finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'refuses rather than passes when the reviewed tree can no longer be found' {
        # Fail-open would be wrong here: the tree moved, and "I cannot tell what changed" is a weaker
        # claim than staleness but it is not a clean bill. It is reported as exactly what it is.
        $root = New-ReviewedProject
        try {
            $null = Write-StoreResult -Root $root -TargetDigest ('0' * 40)
            $null = Write-ReviewRecord -Root $root
            Invoke-Git -Root $root -GitArgs @('add', '-A') | Out-Null
            Invoke-Git -Root $root -GitArgs @('commit', '--quiet', '-m', 'record the review') | Out-Null

            $errors = @(Get-StaleErrors -Root $root)
            @($errors).Count | Should -Be 1
            $errors[0] | Should -Match 'no longer in this repository''s object store'
        }
        finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'the general property: after recording a review, a project validates' {
        # Stated as the property rather than the instance, because the instance was already true before
        # the commit. Two consecutive record-only commits, the shape a closeout actually produces.
        $root = New-ReviewedProject
        try {
            $reviewed = Get-CurrentTree -Root $root
            $null = Write-StoreResult -Root $root -TargetDigest $reviewed
            $null = Write-ReviewRecord -Root $root
            Invoke-Git -Root $root -GitArgs @('add', '-A') | Out-Null
            Invoke-Git -Root $root -GitArgs @('commit', '--quiet', '-m', 'record the review') | Out-Null
            Set-Content -LiteralPath (Join-Path $root 'specs/001-fixture/iterations/001/retro.md') -Value "# Retro`n" -Encoding UTF8
            Set-Content -LiteralPath (Join-Path $root 'specs/001-fixture/iterations/001/code-map.md') -Value "# Code Map`n" -Encoding UTF8
            Invoke-Git -Root $root -GitArgs @('add', '-A') | Out-Null
            Invoke-Git -Root $root -GitArgs @('commit', '--quiet', '-m', 'closeout artifacts') | Out-Null

            @(Get-StaleErrors -Root $root) | Should -BeNullOrEmpty
        }
        finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Describe 'W39 scoping: the preflight exemption belongs to ONE project (DRIFT-199-I001-117)' {
    # Found by five failed review launches: the engine marks its own preflight with
    # SPECREW_REVIEW_PREFLIGHT, the marker deliberately reaches every verification child, and the
    # validator disarmed the staleness rule on ANY non-empty value - so the fixture projects THIS
    # suite builds inherited a disarmed detector, and its armed cases red only inside a review
    # launch, the most expensive place to find out. The marker now names the one project whose
    # preflight is running, and the exemption applies to that project alone.

    BeforeEach {
        $script:PriorPreflight = $env:SPECREW_REVIEW_PREFLIGHT
    }
    AfterEach {
        if ($null -eq $script:PriorPreflight) { Remove-Item Env:SPECREW_REVIEW_PREFLIGHT -ErrorAction SilentlyContinue }
        else { $env:SPECREW_REVIEW_PREFLIGHT = $script:PriorPreflight }
    }

    function script:New-StaleReviewedProject {
        # The armed shape all three original cases share: reviewed, then source moved, then committed.
        $root = New-ReviewedProject
        $reviewed = Get-CurrentTree -Root $root
        $null = Write-StoreResult -Root $root -TargetDigest $reviewed
        $null = Write-ReviewRecord -Root $root
        Set-Content -LiteralPath (Join-Path $root 'src/app.ts') -Value 'export const hello = () => "MOVED";' -Encoding UTF8
        Invoke-Git -Root $root -GitArgs @('add', '-A') | Out-Null
        Invoke-Git -Root $root -GitArgs @('commit', '--quiet', '-m', 'change the code after the review') | Out-Null
        return $root
    }

    It 'staleness still fires inside ANOTHER project''s review preflight - the engine world' {
        $root = New-StaleReviewedProject
        try {
            # The exact ambient shape a verification child sees: the marker names the engine's
            # verification copy, which is never the fixture this suite just built.
            $env:SPECREW_REVIEW_PREFLIGHT = Join-Path ([IO.Path]::GetTempPath()) 'specrew-review-targets/rt-someone-elses-preflight'
            $errors = @(Get-StaleErrors -Root $root)
            @($errors).Count | Should -Be 1 -Because 'another project being preflighted is not a licence to stop watching this one'
            $errors[0] | Should -Match 'src/app\.ts'
        }
        finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'the exemption still holds for the project whose preflight it is - W39 kept' {
        $root = New-StaleReviewedProject
        try {
            $env:SPECREW_REVIEW_PREFLIGHT = $root
            @(Get-StaleErrors -Root $root) | Should -BeNullOrEmpty -Because 'the round being preflighted is what refreshes exactly this citation'
        }
        finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'the legacy bare marker still disarms, so an older engine cannot resurrect the W38 wedge' {
        # ''1'' is what a pre-scoping engine sends. Deleting this branch would arm staleness during
        # that engine's preflight and bring back the exact wedge W39 closed; this case pins the
        # compat branch so removing it is a decision, not an accident.
        $root = New-StaleReviewedProject
        try {
            $env:SPECREW_REVIEW_PREFLIGHT = '1'
            @(Get-StaleErrors -Root $root) | Should -BeNullOrEmpty
        }
        finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Describe 'B5F-049 one review record passes in the project and in a clean clone of the same commit' {
    # Feature 207 iteration 003. The review store (.specrew/review/authority/) is never committed, so a clean
    # checkout of the commit that holds the record - CI, a fresh clone - has none. The block check derived a
    # block from that empty place ("No run ... qualifies"), compared it with the record's and refused. So a
    # record WITH its block failed in CI, and a record WITHOUT it failed in the project, where the record's
    # authorship was observed. No record passed both.
    #
    # These cases run the sequence a project follows: the store is ignored by git, the record is committed, the
    # commit is cloned, and both checkouts judge the same record.
    BeforeAll {
        $t = $null; $e = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile(
            (Join-Path $script:RepoRoot 'extensions\specrew-speckit\scripts\validate-governance.ps1'), [ref]$t, [ref]$e)
        $fn = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                $n.Name -eq 'Test-ReviewDerivedIndependenceBlock' }, $true) | Select-Object -First 1
        if (-not $fn) { throw 'Test-ReviewDerivedIndependenceBlock not found in the shipped validator' }
        . ([scriptblock]::Create($fn.Extent.Text))

        $script:RecordPath = 'specs/001-fixture/iterations/001/review.md'

        function script:New-RecordedProject {
            # The reviewed project with its store ignored by git, a real result in the store, and the record
            # with its derived block committed.
            $root = New-ReviewedProject
            Set-Content -LiteralPath (Join-Path $root '.gitignore') -Value '.specrew/review/authority/' -Encoding UTF8
            Invoke-Git -Root $root -GitArgs @('add', '-A') | Out-Null
            Invoke-Git -Root $root -GitArgs @('commit', '--quiet', '-m', 'the review store is not committed') | Out-Null
            $null = Write-StoreResult -Root $root -TargetDigest (Get-CurrentTree -Root $root)
            $null = Write-ReviewRecord -Root $root
            Invoke-Git -Root $root -GitArgs @('add', '-A') | Out-Null
            Invoke-Git -Root $root -GitArgs @('commit', '--quiet', '-m', 'record the review') | Out-Null
            return $root
        }

        function script:New-CleanClone {
            param([Parameter(Mandatory)][string]$Root)
            $clone = Join-Path ([IO.Path]::GetTempPath()) ('b5f049-clone-' + [guid]::NewGuid().ToString('N'))
            $out = & git clone --quiet $Root $clone 2>&1
            if ($LASTEXITCODE -ne 0) { throw ("git clone failed: {0}" -f ($out -join '; ')) }
            return $clone
        }

        function script:Get-BlockOutcome {
            # The block check on the record as the checkout holds it, or on the lines given.
            param([Parameter(Mandatory)][string]$Root, [string[]]$Lines)
            if (-not $Lines) { $Lines = @(Get-Content -LiteralPath (Join-Path $Root $script:RecordPath) -Encoding UTF8) }
            $errors = [System.Collections.Generic.List[string]]::new()
            $script:ValidatorSoftWarnings = 0
            $shown = @(& {
                    Test-ReviewDerivedIndependenceBlock -ReviewLines $Lines -ProjectRoot $Root `
                        -IterationDirectory (Join-Path $Root 'specs/001-fixture/iterations/001') -Errors $errors
                } 6>&1 | ForEach-Object { [string]$_ })
            return [pscustomobject]@{ errors = @($errors); warnings = [int]$script:ValidatorSoftWarnings; shown = ($shown -join "`n") }
        }

        function script:Get-EditedRecordLines {
            # The record with its block edited by hand: it names a run nobody ran.
            param([Parameter(Mandatory)][string]$Root)
            $text = [IO.File]::ReadAllText((Join-Path $Root $script:RecordPath))
            $edited = $text.Replace('run-20260822-101500000-abcdef01', 'run-20260822-235959000-0badc0de')
            if ($edited -ceq $text) { throw 'the fixture record does not name the fixture run' }
            return @($edited.Replace("`r`n", "`n") -split "`n")
        }
    }

    It 'ACCEPTANCE: the record with its block passes in the project and in a clean clone of the same commit' {
        $root = New-RecordedProject
        $clone = New-CleanClone -Root $root
        try {
            (Invoke-Git -Root $clone -GitArgs @('rev-parse', 'HEAD')) | Should -Be (Invoke-Git -Root $root -GitArgs @('rev-parse', 'HEAD'))
            (Test-Path -LiteralPath (Join-Path $root '.specrew/review/authority/campaigns') -PathType Container) | Should -BeTrue
            (Test-Path -LiteralPath (Join-Path $clone '.specrew/review/authority')) | Should -BeFalse -Because 'the store is never committed; that is the premise, not the bug'
            (Get-SpecrewEmbeddedIndependenceBlock -ReviewLines @(Get-Content -LiteralPath (Join-Path $clone $script:RecordPath) -Encoding UTF8)) |
                Should -Match 'run-20260822-101500000-abcdef01' -Because 'the clone holds the same record, block included'

            $inProject = Get-BlockOutcome -Root $root
            @($inProject.errors) | Should -BeNullOrEmpty -Because 'the project holds the store the block was derived from'
            $inProject.warnings | Should -Be 0
            @(Get-StaleErrors -Root $root) | Should -BeNullOrEmpty

            $inClone = Get-BlockOutcome -Root $clone
            @($inClone.errors) | Should -BeNullOrEmpty -Because 'a checkout with no review store has nothing to compare the block with'
            @(Get-StaleErrors -Root $clone) | Should -BeNullOrEmpty
        }
        finally {
            Remove-Item -LiteralPath $clone -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'in the clean clone the block is reported as not recomputed here: one warning, which names the missing store' {
        $root = New-RecordedProject
        $clone = New-CleanClone -Root $root
        try {
            $inClone = Get-BlockOutcome -Root $clone
            $inClone.warnings | Should -Be 1
            $inClone.shown | Should -Match '^WARN '
            $inClone.shown | Should -Match 'not recomputed here'
            $inClone.shown | Should -Match '\.specrew/review/authority'
            $inClone.shown | Should -Not -Match '(?i)paste' -Because 'nothing is refused, so no remedy is offered'
        }
        finally {
            Remove-Item -LiteralPath $clone -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'with a store nothing changes: a block edited by hand is still refused in the project' {
        $root = New-RecordedProject
        try {
            $outcome = Get-BlockOutcome -Root $root -Lines (Get-EditedRecordLines -Root $root)
            @($outcome.errors).Count | Should -Be 1
            $outcome.errors[0] | Should -Match 'does not match what this project'
        }
        finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It 'THE LIMIT, stated: without a store a block edited by hand is not refused, only reported as not recomputed' {
        # What the loosening costs. A block edited by hand is refused only where a review store exists.
        $root = New-RecordedProject
        $clone = New-CleanClone -Root $root
        try {
            $outcome = Get-BlockOutcome -Root $clone -Lines (Get-EditedRecordLines -Root $clone)
            @($outcome.errors) | Should -BeNullOrEmpty
            $outcome.warnings | Should -Be 1
            $outcome.shown | Should -Match 'not recomputed here'
        }
        finally {
            Remove-Item -LiteralPath $clone -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'a store folder with no run in it is still a store: the block is compared as before' {
        # The narrow reading, pinned: only a checkout with no store folder at all is left uncompared.
        $root = New-RecordedProject
        $clone = New-CleanClone -Root $root
        try {
            New-Item -ItemType Directory -Path (Join-Path $clone '.specrew/review/authority/campaigns') -Force | Out-Null
            $outcome = Get-BlockOutcome -Root $clone
            @($outcome.errors).Count | Should -Be 1
            $outcome.errors[0] | Should -Match 'does not match what this project'
        }
        finally {
            Remove-Item -LiteralPath $clone -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'the rule for a record WITHOUT a block is unchanged in the clean clone: it warns that the block is absent' {
        $root = New-RecordedProject
        $clone = New-CleanClone -Root $root
        try {
            $outcome = Get-BlockOutcome -Root $clone -Lines @('# Review: Iteration 001', '', '**Overall Verdict**: accepted')
            @($outcome.errors) | Should -BeNullOrEmpty
            $outcome.warnings | Should -Be 1
            $outcome.shown | Should -Match 'carries no derived independent-review block'
            $outcome.shown | Should -Not -Match 'not recomputed here'
        }
        finally {
            Remove-Item -LiteralPath $clone -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}
