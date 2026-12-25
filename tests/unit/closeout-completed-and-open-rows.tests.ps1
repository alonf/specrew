# Feature 206, T036 (FR-018, SC-011, bug list item 44, design D4-a): the governance check failed a closed iteration
# twice. plan.md had no Completed date, and the hardening gate's rows were still open. The check applies only once
# plan.md is at complete, which happens after the closeout verdict, so the closeout packet was shown with both open.
#
# Two fixes, two places:
#   - the mirror write that moves plan.md to complete writes the Completed date, once: a date already there is kept;
#   - the retro -> iteration-closeout arrival names the hardening gate's open items in the pending-verdict artifact,
#     so the packet the human reads lists them before the verdict.
# The arrival cases drive the real boundary sync on a temp git project.

BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
    . (Join-Path $script:RepoRoot 'extensions\specrew-speckit\scripts\shared-governance.ps1')
    $script:SyncScript = Join-Path $script:RepoRoot '.specify\extensions\specrew-speckit\scripts\sync-boundary-state.ps1'
    $script:Roots = New-Object System.Collections.Generic.List[string]
    $script:Utf8 = [Text.UTF8Encoding]::new($false)

    function New-CloseoutFixture {
        param([string]$PlanBody, [string]$GateBody)
        $root = Join-Path ([IO.Path]::GetTempPath()) ('closeout-rows-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
        $script:Roots.Add($root) | Out-Null
        foreach ($d in @('.specrew', '.specify', '.squad', '.github\agents', 'specs\001-test-feature\iterations\001\quality')) { $null = New-Item -ItemType Directory -Path (Join-Path $root $d) -Force }
        [IO.File]::WriteAllText((Join-Path $root '.specrew\config.yml'), "project_name: sample`nspecrew_version: `"0.0.0`"`nbootstrap_date: `"2026-01-01`"`n", $script:Utf8)
        [IO.File]::WriteAllText((Join-Path $root '.specify\feature.json'), "{`n  `"feature_directory`": `"specs/001-test-feature`"`n}", $script:Utf8)
        [IO.File]::WriteAllText((Join-Path $root '.squad\team.md'), "# Team`n", $script:Utf8)
        [IO.File]::WriteAllText((Join-Path $root '.squad\config.json'), "{}`n", $script:Utf8)
        [IO.File]::WriteAllText((Join-Path $root '.squad\decisions.md'), "# Decisions`n", $script:Utf8)
        [IO.File]::WriteAllText((Join-Path $root '.github\agents\squad.agent.md'), "# Squad Agent`n", $script:Utf8)
        [IO.File]::WriteAllText((Join-Path $root 'specs\001-test-feature\spec.md'), "# Spec`n", $script:Utf8)
        [IO.File]::WriteAllText((Join-Path $root 'README.md'), "# Test Repo`n", $script:Utf8)
        $iter = Join-Path $root 'specs\001-test-feature\iterations\001'
        [IO.File]::WriteAllText((Join-Path $iter 'plan.md'), $PlanBody, $script:Utf8)
        [IO.File]::WriteAllText((Join-Path $iter 'state.md'), "# Iteration State: 001`n`n**Current Phase**: retro`n**Iteration Status**: retro`n", $script:Utf8)
        [IO.File]::WriteAllText((Join-Path $iter 'review.md'), "# Iteration Review: 001`n`n**Overall Verdict**: accepted`n", $script:Utf8)
        [IO.File]::WriteAllText((Join-Path $iter 'retro.md'), "# Iteration Retro: 001`n", $script:Utf8)
        if ($GateBody) { [IO.File]::WriteAllText((Join-Path $iter 'quality\hardening-gate.md'), $GateBody, $script:Utf8) }
        $ctx = [ordered]@{
            schema               = 'v2'
            feature_path         = (Join-Path $root 'specs\001-test-feature')
            generated_at_utc     = '2026-06-22T00:00:00Z'
            session_state        = [ordered]@{ active = $true; boundary_type = $null; feature_ref = '001-test-feature'; feature_path = (Join-Path $root 'specs\001-test-feature'); iteration_number = '001'; task_id = $null; auth_commit_hash = $null; recorded_at = '2026-06-22T00:00:00Z' }
            boundary_enforcement = [ordered]@{ enabled = $true; last_authorized_boundary = 'retro'; pending_next_boundary = $null; verdict_history = @(); bypass_history = @() }
        }
        [IO.File]::WriteAllText((Join-Path $root '.specrew\start-context.json'), ($ctx | ConvertTo-Json -Depth 12), $script:Utf8)
        return [pscustomobject]@{ Root = $root; Iteration = $iter; Plan = (Join-Path $iter 'plan.md') }
    }

    function Invoke-RetroArrival {
        param($Fixture)
        $root = $Fixture.Root
        $null = & git -C $root init --quiet 2>&1
        $null = & git -C $root add -A 2>&1
        $null = & git -C $root -c user.email=t@specrew.local -c user.name=T commit -m seed --quiet 2>&1
        $null = & git -C $root branch -M main 2>&1
        $null = & git -C $root checkout -q -b 001-test-feature 2>&1
        $null = & pwsh -NoProfile -File $script:SyncScript -ProjectPath $root -BoundaryType retro -FeatureRef 001-test-feature -IterationNumber 001 -AuthCommitHash HEAD 2>&1
        $LASTEXITCODE | Should -Be 0 -Because 'the retro arrival sync succeeds'
        $artifact = Join-Path $root '.specrew\runtime\pending-verdict-stop.md'
        Test-Path -LiteralPath $artifact -PathType Leaf | Should -BeTrue -Because 'the retro -> iteration-closeout crossing is open'
        return (Get-Content -LiteralPath $artifact -Raw -Encoding UTF8)
    }

    $script:OpenGate = @"
# Hardening Gate: 001

**Post-Implementation Verification**: pending
**Verified At**: pending

## Concern Review

| Concern | Category | Status | Evidence Basis | Runtime Evidence Status | Expected Controls | Blocking | Notes |
| ------- | -------- | ------ | -------------- | ----------------------- | ----------------- | -------- | ----- |
| ``security-surface`` | ``security`` | ``addressed`` | ``planning-time-analysis`` | ``pending-post-implementation`` | input validation | true | |
| ``test-integrity-targets`` | ``verification`` | ``addressed`` | ``runtime-evidence`` | ``recorded`` | named tests | true | |
"@ + "`n"
    $script:ClosedGate = @"
# Hardening Gate: 001

**Post-Implementation Verification**: recorded in review.md
**Verified At**: 2026-11-15T10:00:00Z

## Concern Review

| Concern | Category | Status | Evidence Basis | Runtime Evidence Status | Expected Controls | Blocking | Notes |
| ------- | -------- | ------ | -------------- | ----------------------- | ----------------- | -------- | ----- |
| ``test-integrity-targets`` | ``verification`` | ``addressed`` | ``runtime-evidence`` | ``recorded`` | named tests | true | |
"@ + "`n"
}

AfterAll {
    foreach ($root in $script:Roots) {
        if ((Split-Path -Leaf $root) -like 'closeout-rows-*') { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Describe 'The mirror write that moves plan.md to complete writes the Completed date (FR-018, SC-011)' {
    It 'fills a blank Completed line with the date of the verdict' {
        $f = New-CloseoutFixture -PlanBody "# Iteration Plan: 001`n`n**Status**: retro`n**Started**: 2026-11-10`n**Completed**:`n"
        $null = Sync-SpecrewCrossingMirrors -ProjectRoot $f.Root -AuthorizedBoundary 'iteration-closeout' -FeatureRef '001-test-feature' -IterationNumber '001' -NowUtc '2026-11-16T10:00:00Z'
        $plan = Get-Content -LiteralPath $f.Plan -Raw
        $plan | Should -Match '(?m)^\*\*Status\*\*:\s*complete\s*$'
        $plan | Should -Match '(?m)^\*\*Completed\*\*: 2026-11-16\s*$'
    }

    It 'adds the Completed line after Started when the plan has none' {
        $f = New-CloseoutFixture -PlanBody "# Iteration Plan: 001`n`n**Status**: retro`n**Started**: 2026-11-10`n`n## Tasks`n"
        $null = Sync-SpecrewCrossingMirrors -ProjectRoot $f.Root -AuthorizedBoundary 'iteration-closeout' -FeatureRef '001-test-feature' -IterationNumber '001' -NowUtc '2026-11-16T10:00:00Z'
        $plan = Get-Content -LiteralPath $f.Plan -Raw
        $plan | Should -Match '(?m)^\*\*Started\*\*: 2026-11-10\r?\n\*\*Completed\*\*: 2026-11-16\r?$'
        ([regex]::Matches($plan, '(?m)^\*\*Completed\*\*:')).Count | Should -Be 1
    }

    It 'keeps a Completed date already recorded, and a second write changes nothing' {
        $f = New-CloseoutFixture -PlanBody "# Iteration Plan: 001`n`n**Status**: retro`n**Started**: 2026-11-10`n**Completed**:`n"
        $null = Sync-SpecrewCrossingMirrors -ProjectRoot $f.Root -AuthorizedBoundary 'iteration-closeout' -FeatureRef '001-test-feature' -IterationNumber '001' -NowUtc '2026-11-16T10:00:00Z'
        $first = Get-Content -LiteralPath $f.Plan -Raw
        $null = Sync-SpecrewCrossingMirrors -ProjectRoot $f.Root -AuthorizedBoundary 'iteration-closeout' -FeatureRef '001-test-feature' -IterationNumber '001' -NowUtc '2026-11-20T10:00:00Z'
        Get-Content -LiteralPath $f.Plan -Raw | Should -BeExactly $first
    }

    It 'writes no Completed date for a boundary that does not move plan.md to complete' {
        $f = New-CloseoutFixture -PlanBody "# Iteration Plan: 001`n`n**Status**: review`n**Started**: 2026-11-10`n**Completed**:`n"
        $null = Sync-SpecrewCrossingMirrors -ProjectRoot $f.Root -AuthorizedBoundary 'retro' -FeatureRef '001-test-feature' -IterationNumber '001' -NowUtc '2026-11-16T10:00:00Z'
        Get-Content -LiteralPath $f.Plan -Raw | Should -Match '(?m)^\*\*Completed\*\*:\s*$'
    }
}

Describe 'The closeout crossing is not opened while the hardening gate has open items (207 E191)' {
    # Feature 207 E191: the governance check refuses these items only once plan.md is at complete, and complete is written
    # by the closeout verdict capture whose last act is the seal - so the gap showed only after the seal. T036 listed the
    # items in the pending-verdict artifact, but only as advice. Now the retro -> iteration-closeout crossing is not minted
    # while a concern row the check refuses at complete is open: no crossing, no marker, no capture, no seal. The refusal
    # names the file, each concern and both honest routes, and says the approvals already recorded are unchanged. The two
    # verification lines stay listed advice (reviewer ruling for beta44; E205 holds the design question for beta45).
    BeforeAll {
        function Invoke-RetroArrivalRaw {
            param($Fixture)
            $root = $Fixture.Root
            $null = & git -C $root init --quiet 2>&1
            $null = & git -C $root add -A 2>&1
            $null = & git -C $root -c user.email=t@specrew.local -c user.name=T commit -m seed --quiet 2>&1
            $null = & git -C $root branch -M main 2>&1
            $null = & git -C $root checkout -q -b 001-test-feature 2>&1
            $errFile = Join-Path $root '.sync-stderr.txt'
            $out = @(& pwsh -NoProfile -File $script:SyncScript -ProjectPath $root -BoundaryType retro -FeatureRef 001-test-feature -IterationNumber 001 -AuthCommitHash HEAD 2>$errFile | ForEach-Object { [string]$_ })
            $exit = $LASTEXITCODE
            $err = if (Test-Path -LiteralPath $errFile) { Get-Content -LiteralPath $errFile -Raw } else { '' }
            $artifact = Join-Path $root '.specrew\runtime\pending-verdict-stop.md'
            $journal = Join-Path $root '.specrew\runtime\handover-journal.jsonl'
            $ctx = Get-Content -LiteralPath (Join-Path $root '.specrew\start-context.json') -Raw | ConvertFrom-Json
            $crossing = $null
            if ($ctx.boundary_enforcement.PSObject.Properties.Name -contains 'pending_crossing') { $crossing = $ctx.boundary_enforcement.pending_crossing }
            return [pscustomobject]@{
                Output   = ($out -join "`n")
                Errors   = [string]$err
                Exit     = $exit
                Artifact = $(if (Test-Path -LiteralPath $artifact -PathType Leaf) { Get-Content -LiteralPath $artifact -Raw -Encoding UTF8 } else { '' })
                Refusals = @($(if (Test-Path -LiteralPath $journal -PathType Leaf) { Get-Content -LiteralPath $journal -Encoding UTF8 | Where-Object { $_ -match '"event":"closeout-crossing-not-minted-hardening-open"' } }))
                Crossing = $crossing
                Ledger   = $ctx.boundary_enforcement
            }
        }
        $script:Plan = "# Iteration Plan: 001`n`n**Status**: retro`n**Started**: 2026-11-10`n**Completed**:`n"
        $script:ConcernOnlyGate = $script:ClosedGate.Replace('| `test-integrity-targets` |', '| `security-surface` | `security` | `addressed` | `planning-time-analysis` | `pending-post-implementation` | input validation | true | |' + "`n" + '| `test-integrity-targets` |')
        $script:MetadataOnlyGate = $script:ClosedGate.Replace('**Verified At**: 2026-11-15T10:00:00Z', '**Verified At**: pending')
        $script:NotNeededGate = $script:ClosedGate.Replace('| `test-integrity-targets` |', '| `security-surface` | `security` | `addressed` | `planning-time-analysis` | `not-needed` | input validation | true | |' + "`n" + '| `test-integrity-targets` |')
        $script:ConcernOnlyGate.Contains('security-surface') | Should -BeTrue -Because 'the fixture adds the open concern'
        $script:NotNeededGate.Contains('not-needed') | Should -BeTrue -Because 'the fixture adds the not-needed concern'
    }

    It 'an open gate mints no retro -> iteration-closeout crossing, and the refusal names the file, each item and both routes' {
        $f = New-CloseoutFixture -PlanBody $script:Plan -GateBody $script:OpenGate
        $r = Invoke-RetroArrivalRaw -Fixture $f
        $r.Artifact | Should -Not -Match 'retro -> iteration-closeout' -Because 'no verdict is asked for while the gate is open'
        $r.Crossing | Should -BeNullOrEmpty -Because 'no crossing is minted'
        $r.Ledger.last_authorized_boundary | Should -Be 'retro' -Because 'the approvals already recorded are unchanged'
        $r.Output | Should -Match 'quality/hardening-gate\.md'
        $r.Output | Should -Match "concern 'security-surface'"
        $r.Output | Should -Not -Match "concern 'test-integrity-targets'"
        # Reviewer ruling for beta44 (B): the refusal covers the concern rows only - what Test-Phase2HardeningGate refuses at
        # complete. No check refuses a pending verification line today (E205), so the arrival does not either.
        $r.Output | Should -Not -Match 'Verified At' -Because 'the verification lines are listed advice, not refusals'
        $r.Output | Should -Match 'runtime-evidence' -Because 'route (i): record the runtime evidence'
        $r.Output | Should -Match 'not-needed' -Because 'route (ii): the closure the rule accepts without runtime proof'
        $r.Output | Should -Match 'unchanged'
        $r.Errors | Should -Match 'quality/hardening-gate\.md' -Because 'the refusal is on stderr too, the FR-024 way'
        $r.Exit | Should -Be 0 -Because 'a mint refusal keeps the FR-024 convention: the sync exits 0 with no crossing'
        $r.Refusals.Count | Should -Be 1 -Because 'the refusal is journaled once'
    }

    It 'one open concern alone is refused' {
        $f = New-CloseoutFixture -PlanBody $script:Plan -GateBody $script:ConcernOnlyGate
        $r = Invoke-RetroArrivalRaw -Fixture $f
        $r.Artifact | Should -Not -Match 'retro -> iteration-closeout'
        $r.Output | Should -Match "concern 'security-surface'"
        $r.Output | Should -Not -Match 'Verified At is not recorded'
    }

    It 'a pending Verified At alone arrives, and the artifact lists it for the packet (T036 advice; E205 for beta45)' {
        $f = New-CloseoutFixture -PlanBody $script:Plan -GateBody $script:MetadataOnlyGate
        $r = Invoke-RetroArrivalRaw -Fixture $f
        $r.Artifact | Should -Match 'Boundary to ask for: retro -> iteration-closeout' -Because 'no check refuses a pending verification line at complete'
        $r.Artifact | Should -Match 'Open in quality/hardening-gate\.md'
        $r.Artifact | Should -Match 'Verified At is not recorded'
        $r.Refusals.Count | Should -Be 0
    }

    It 'the closure the rule accepts without runtime proof (planning-time-analysis, not-needed) arrives' {
        $f = New-CloseoutFixture -PlanBody $script:Plan -GateBody $script:NotNeededGate
        $r = Invoke-RetroArrivalRaw -Fixture $f
        $r.Artifact | Should -Match 'Boundary to ask for: retro -> iteration-closeout'
        $r.Refusals.Count | Should -Be 0
    }

    It 'the constructor every minting path goes through (the approval-time rebind too) returns no scope while the gate is open' {
        $f = New-CloseoutFixture -PlanBody $script:Plan -GateBody $script:OpenGate
        $scope = New-SpecrewPendingCrossingScope -LastAuthorizedBoundary 'retro' -WorkingBoundary 'retro' -BoundaryCommitHash 'aaaaaaaa' -ArtifactStateId 'bbbbbbbb' `
            -OpenNextCrossingWhenBoundaryAuthorized -ProjectRoot $f.Root -FeatureRef '001-test-feature' -IterationNumber '001' 2>$null
        $scope | Should -BeNullOrEmpty
        $closed = New-CloseoutFixture -PlanBody $script:Plan -GateBody $script:ClosedGate
        $open = New-SpecrewPendingCrossingScope -LastAuthorizedBoundary 'retro' -WorkingBoundary 'retro' -BoundaryCommitHash 'aaaaaaaa' -ArtifactStateId 'bbbbbbbb' `
            -OpenNextCrossingWhenBoundaryAuthorized -ProjectRoot $closed.Root -FeatureRef '001-test-feature' -IterationNumber '001' 2>$null
        [string]$open['to_boundary'] | Should -Be 'iteration-closeout' -Because 'with the gate closed the same call opens the crossing'
        $metadataOnly = New-CloseoutFixture -PlanBody $script:Plan -GateBody $script:MetadataOnlyGate
        $listed = New-SpecrewPendingCrossingScope -LastAuthorizedBoundary 'retro' -WorkingBoundary 'retro' -BoundaryCommitHash 'aaaaaaaa' -ArtifactStateId 'bbbbbbbb' `
            -OpenNextCrossingWhenBoundaryAuthorized -ProjectRoot $metadataOnly.Root -FeatureRef '001-test-feature' -IterationNumber '001' 2>$null
        [string]$listed['to_boundary'] | Should -Be 'iteration-closeout' -Because 'a pending verification line alone does not stop the crossing'
    }

    It 'lists nothing when the gate is closed' {
        $f = New-CloseoutFixture -PlanBody "# Iteration Plan: 001`n`n**Status**: retro`n**Started**: 2026-11-10`n**Completed**:`n" -GateBody $script:ClosedGate
        $artifact = Invoke-RetroArrival -Fixture $f
        $artifact | Should -Match 'Boundary to ask for: retro -> iteration-closeout'
        $artifact | Should -Not -Match 'Open in quality/hardening-gate\.md'
    }
}

Describe 'An iteration sealed over the hardening gap names the governed way out (207 E191 a)' {
    # Feature 207 E191 (a): an iteration closed before the arrival refusal existed can carry the gap under its seal. The
    # governance check refuses it whenever the iteration is in scope, and a plain edit to the sealed gate is refused as seal
    # drift - so each concern refusal names the governed path: record what is true, re-seal with specrew reseal, note it in
    # the drift log. Two checks refuse an open concern: Test-Phase2HardeningGate at plan status complete (the downstream
    # case), and Test-IterationCloseoutEvidence when state.md says closed. Both run for real, pulled from
    # validate-governance.ps1 with every helper the validator defines and shared-governance does not. The wording covers
    # the concern refusals only (reviewer ruling for beta44); the verification lines are E205's, for beta45.
    BeforeAll {
        $validator = Join-Path $script:RepoRoot 'extensions\specrew-speckit\scripts\validate-governance.ps1'
        $parseTokens = $null; $parseErrors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($validator, [ref]$parseTokens, [ref]$parseErrors)
        $topLevel = @($ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] })
        foreach ($fn in $topLevel) {
            if (-not (Get-Command -Name $fn.Name -CommandType Function -ErrorAction SilentlyContinue)) { . ([scriptblock]::Create($fn.Extent.Text)) }
        }
        foreach ($name in 'Test-Phase2HardeningGate', 'Test-IterationCloseoutEvidence') { Get-Command $name -ErrorAction Stop | Out-Null }

        function Get-SealedGapErrors {
            param([string]$GateBody, [string]$StateStatus = 'complete', [switch]$Seal)
            # Features numbered 13 and above are held to the canonical state schema, so this fixture is 207's.
            $root = Join-Path ([IO.Path]::GetTempPath()) ('closeout-rows-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
            $script:Roots.Add($root) | Out-Null
            $iter = Join-Path $root 'specs\207-sealed-gap\iterations\001'
            $null = New-Item -ItemType Directory -Path (Join-Path $iter 'quality') -Force
            [IO.File]::WriteAllText((Join-Path $root 'specs\207-sealed-gap\spec.md'), "# Spec`n", $script:Utf8)
            $planBody = "# Iteration Plan: 001`n`n**Status**: complete`n**Started**: 2026-11-10`n**Completed**: 2026-11-16`n"
            [IO.File]::WriteAllText((Join-Path $iter 'plan.md'), $planBody, $script:Utf8)
            [IO.File]::WriteAllText((Join-Path $iter 'state.md'), ("# Iteration State: 001`n`n**Current Phase**: complete`n**Iteration Status**: {0}`n" -f $StateStatus), $script:Utf8)
            [IO.File]::WriteAllText((Join-Path $iter 'review.md'), "# Iteration Review: 001`n`n**Overall Verdict**: accepted`n", $script:Utf8)
            [IO.File]::WriteAllText((Join-Path $iter 'retro.md'), "# Iteration Retro: 001`n", $script:Utf8)
            [IO.File]::WriteAllText((Join-Path $iter 'quality\hardening-gate.md'), $GateBody, $script:Utf8)
            if ($Seal) { $null = Write-SpecrewIterationSeal -IterationDirectory $iter -Feature '207-sealed-gap' -Iteration '001' }
            # The closeout check reads the iteration's git state; everything is committed, so nothing reads as dirty.
            $null = & git -C $root init --quiet 2>&1
            $null = & git -C $root add -A 2>&1
            $null = & git -C $root -c user.email=t@specrew.local -c user.name=T commit -m seed --quiet 2>&1
            $phase2 = New-Object System.Collections.Generic.List[string]
            Test-Phase2HardeningGate -IterationDirectory $iter -ProjectRoot $root -PlanLines @($planBody -split "`n") -IterationStatus 'complete' -Errors $phase2
            $closeout = New-Object System.Collections.Generic.List[string]
            Test-IterationCloseoutEvidence -IterationDirectory $iter -ProjectRoot $root -StateLines @(Get-Content -LiteralPath (Join-Path $iter 'state.md')) -Errors $closeout
            return [pscustomobject]@{
                Iteration = $iter
                Phase2    = @($phase2 | Where-Object { $_ -match 'still requires runtime evidence' })
                Closeout  = @($closeout | Where-Object { $_ -match "hardening-gate concern '" })
            }
        }
        $script:Reseal = [regex]::Escape('specrew reseal --feature 207-sealed-gap --iteration 001')
    }

    It 'plan at complete, sealed: the runtime-evidence refusal names specrew reseal with its own feature and iteration, and the drift log' {
        $r = Get-SealedGapErrors -GateBody $script:OpenGate -Seal
        $r.Phase2.Count | Should -Be 1 -Because 'the open security-surface concern'
        $r.Phase2[0] | Should -Match $script:Reseal
        $r.Phase2[0] | Should -Match 'drift log'
        $r.Phase2[0] | Should -Match 'not-needed' -Because 'the same routes the arrival refusal names'
    }

    It 'state.md says closed, sealed: the open-concern refusal names specrew reseal and the drift log' {
        $r = Get-SealedGapErrors -GateBody $script:OpenGate -StateStatus 'closed' -Seal
        $r.Closeout.Count | Should -Be 1 -Because 'the open security-surface concern'
        $r.Closeout[0] | Should -Match $script:Reseal
        $r.Closeout[0] | Should -Match 'drift log'
    }

    It 'an iteration with no seal is not told to re-seal, on either check' {
        $r = Get-SealedGapErrors -GateBody $script:OpenGate -StateStatus 'closed'
        $r.Phase2.Count | Should -Be 1
        $r.Closeout.Count | Should -Be 1
        @(@($r.Phase2) + @($r.Closeout) | Where-Object { $_ -match 'reseal' }).Count | Should -Be 0
    }

    It 'the route applied and the iteration re-sealed, both checks are clean' {
        $r = Get-SealedGapErrors -GateBody $script:ClosedGate -StateStatus 'closed' -Seal
        $r.Phase2.Count | Should -Be 0
        $r.Closeout.Count | Should -Be 0
        (Test-SpecrewIterationSealIntegrity -IterationDirectory $r.Iteration).drifted.Count | Should -Be 0
    }
}
