#requires -Version 7.0
# Feature 207 iteration 003 T011 (FR-082): a plan says once whether its iteration is before a release. The planning step
# writes the line, the plan approval shows it, and one reader gives it to the gate. A plan that does not say, or whose line
# cannot be read, is before a release: that is how every project behaved before this line existed.

BeforeAll {
    $script:RepoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    . (Join-Path $script:RepoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
    $script:Utf8 = [Text.UTF8Encoding]::new($false)

    # A project with a feature plan, and an iteration plan for 002; either is left out when its text is empty.
    function script:New-PlanProject([string]$Name, [string]$FeaturePlan = '', [string]$IterationPlan = '') {
        $root = Join-Path $TestDrive $Name
        New-Item -ItemType Directory -Path (Join-Path $root 'specs/001-demo/iterations/002') -Force | Out-Null
        if ($FeaturePlan) { [IO.File]::WriteAllText((Join-Path $root 'specs/001-demo/plan.md'), $FeaturePlan, $script:Utf8) }
        if ($IterationPlan) { [IO.File]::WriteAllText((Join-Path $root 'specs/001-demo/iterations/002/plan.md'), $IterationPlan, $script:Utf8) }
        return $root
    }
    function script:Read-Plan([string]$Root, [string]$Iteration = '002') {
        return Get-SpecrewIterationBeforeRelease -ProjectRoot $Root -FeatureRef '001-demo' -IterationNumber $Iteration
    }
}

Describe 'the reader of the statement (FR-082)' {
    It '<Case>: before a release is <Before>, stated is <Stated>' -ForEach @(
        @{ Case = 'the iteration plan says yes'; Feature = ''; Plan = "# Plan`n`n**Before a Release**: yes`n"; Before = $true; Stated = $true }
        @{ Case = 'the iteration plan says no'; Feature = ''; Plan = "# Plan`n`n**Before a Release**: no`n"; Before = $false; Stated = $true }
        @{ Case = 'the iteration plan says no, with Windows line ends'; Feature = ''; Plan = "# Plan`r`n`r`n**Before a Release**: no`r`n"; Before = $false; Stated = $true }
        @{ Case = 'the iteration plan does not say'; Feature = ''; Plan = "# Plan`n`n**Status**: planning`n"; Before = $true; Stated = $false }
        @{ Case = 'there is no plan'; Feature = ''; Plan = ''; Before = $true; Stated = $false }
        @{ Case = 'the feature plan says no for this iteration'; Feature = "# Plan`n`n**Before a Release (iteration 002)**: no`n"; Plan = ''; Before = $false; Stated = $true }
        @{ Case = 'the feature plan says no for another iteration only'; Feature = "# Plan`n`n**Before a Release (iteration 001)**: no`n"; Plan = ''; Before = $true; Stated = $false }
        @{ Case = 'the feature plan says no and names no iteration'; Feature = "# Plan`n`n**Before a Release**: no`n"; Plan = ''; Before = $true; Stated = $false }
        @{ Case = 'the two plans disagree'; Feature = "**Before a Release (iteration 002)**: no`n"; Plan = "**Before a Release**: yes`n"; Before = $true; Stated = $true }
        @{ Case = 'the line is the template''s, not filled in'; Feature = "**Before a Release (iteration 002)**: [yes or no]`n"; Plan = ''; Before = $true; Stated = $false }
        @{ Case = 'the line says something else'; Feature = ''; Plan = "**Before a Release**: not sure`n"; Before = $true; Stated = $false }
        @{ Case = 'the line says no and something else'; Feature = ''; Plan = "**Before a Release**: no, or maybe yes`n"; Before = $true; Stated = $false }
        @{ Case = 'the line is in a comment'; Feature = ''; Plan = "<!--`n**Before a Release**: no`n-->`n"; Before = $true; Stated = $false }
        @{ Case = 'the line is in a code block'; Feature = ''; Plan = "``````text`n**Before a Release**: no`n```````n"; Before = $true; Stated = $false }
        @{ Case = 'one plan says both'; Feature = ''; Plan = "**Before a Release**: no`n`n**Before a Release**: yes`n"; Before = $true; Stated = $true }
    ) {
        $root = script:New-PlanProject -Name ('reader-' + [guid]::NewGuid().ToString('N').Substring(0, 8)) -FeaturePlan $Feature -IterationPlan $Plan
        $read = script:Read-Plan -Root $root
        $read.BeforeRelease | Should -Be $Before
        $read.Stated | Should -Be $Stated
    }

    It 'says in one sentence what the human approves' {
        (script:Read-Plan -Root (script:New-PlanProject -Name 'words-yes' -IterationPlan "**Before a Release**: yes`n")).Sentence |
            Should -BeExactly 'Iteration 002 is before a release: a product change after the last review round asks for another round.'
        (script:Read-Plan -Root (script:New-PlanProject -Name 'words-no' -IterationPlan "**Before a Release**: no`n")).Sentence |
            Should -BeExactly 'Iteration 002 is not before a release: its review can be signed off with fixes that no review round has seen, each one named.'
        (script:Read-Plan -Root (script:New-PlanProject -Name 'words-none')).Sentence |
            Should -BeExactly 'The plan does not say whether iteration 002 is before a release, so it is treated as before a release: a product change after the last review round asks for another round.'
    }
}

Describe 'the planning step writes the line (FR-082)' {
    BeforeAll {
        function script:Invoke-PlanScaffold([string]$Root) {
            [IO.File]::WriteAllText((Join-Path $Root 'specs/001-demo/spec.md'), "# Feature Specification: Demo`n`n## Requirements`n`n- **FR-001**: Do the thing.`n", $script:Utf8)
            $output = & pwsh -NoProfile -NonInteractive -File (Join-Path $script:RepoRoot 'extensions/specrew-speckit/scripts/scaffold-iteration-plan.ps1') -SpecPath (Join-Path $Root 'specs/001-demo/spec.md') -IterationNumber 002 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0 -Because $output
            return [IO.File]::ReadAllText((Join-Path $Root 'specs/001-demo/iterations/002/plan.md'))
        }
    }

    It 'the scaffold writes yes when the feature plan does not say' {
        $root = script:New-PlanProject -Name 'scaffold-yes'
        script:Invoke-PlanScaffold -Root $root | Should -Match '(?m)^\*\*Before a Release\*\*: yes\r?$'
        (script:Read-Plan -Root $root).Stated | Should -BeTrue
    }

    It 'the scaffold writes what the feature plan says for the iteration' {
        $root = script:New-PlanProject -Name 'scaffold-no' -FeaturePlan "**Before a Release (iteration 002)**: no`n"
        script:Invoke-PlanScaffold -Root $root | Should -Match '(?m)^\*\*Before a Release\*\*: no\r?$'
        (script:Read-Plan -Root $root).BeforeRelease | Should -BeFalse
    }

    It 'the plan template asks for it, in both copies, and reads as not filled in' {
        foreach ($copy in @('templates/specify/templates/plan-template.md', '.specify/templates/plan-template.md')) {
            $text = [IO.File]::ReadAllText((Join-Path $script:RepoRoot $copy))
            $text | Should -Match '(?m)^\*\*Before a Release \(iteration 001\)\*\*: \[yes or no\]\r?$' -Because $copy
            $root = script:New-PlanProject -Name ('template-' + ($copy -replace '\W', '-')) -FeaturePlan $text
            (script:Read-Plan -Root $root -Iteration '001').Stated | Should -BeFalse -Because $copy
        }
    }

    It 'the planning ceremony tells the planner to fill it in' {
        [IO.File]::ReadAllText((Join-Path $script:RepoRoot 'extensions/specrew-speckit/squad-templates/ceremonies/planning.md')) | Should -Match 'Before a Release'
    }
}
