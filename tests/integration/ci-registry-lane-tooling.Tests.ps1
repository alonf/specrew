$ErrorActionPreference = 'Stop'

# Trace: T013 / FR-022 (198-carried chore, ruled in scope as release hygiene).
#
# `generator-markdown-parity` refuses to fake a pass: with markdownlint absent it exits 2 as
# INCONCLUSIVE (the third-outcome rule) rather than reporting green. It runs inside the F-198
# honesty registry, which CI executes in the `deterministic-gate` job — a DIFFERENT runner from
# the `lint` job that installs the tool. `needs:` orders jobs; it does not share their tools.
# The lane therefore reported INCONCLUSIVE on every run, which is the standing main red the beta2
# closeout carried as a chore.
#
# The rule this pins is general, not a one-off patch: ANY workflow job that runs the registry
# suite must install the tooling the registry needs, so the same silent inconclusive cannot
# return under a different job name.
Describe 'CI jobs running the honesty registry carry its tooling (T013 / FR-022)' {
    BeforeAll {
        $script:RepoRoot = (Resolve-Path "$PSScriptRoot/../..").Path
        $script:WorkflowPath = Join-Path $script:RepoRoot '.github/workflows/specrew-ci.yml'

        # Split the workflow into top-level job blocks (two-space indented keys under `jobs:`).
        function script:Get-WorkflowJobBlocks {
            param([Parameter(Mandatory)][string]$Path)
            $lines = @(Get-Content -LiteralPath $Path)
            $blocks = @{}
            $currentName = $null
            $current = [Collections.Generic.List[string]]::new()
            foreach ($line in $lines) {
                if ($line -match '^  (?<name>[A-Za-z0-9_-]+):\s*$') {
                    if ($null -ne $currentName) { $blocks[$currentName] = ($current -join "`n") }
                    $currentName = $Matches['name']
                    $current = [Collections.Generic.List[string]]::new()
                    continue
                }
                if ($null -ne $currentName) { $current.Add($line) }
            }
            if ($null -ne $currentName) { $blocks[$currentName] = ($current -join "`n") }
            return $blocks
        }
    }

    It 'the workflow parses into named job blocks' {
        $blocks = script:Get-WorkflowJobBlocks -Path $script:WorkflowPath
        $blocks.Keys | Should -Contain 'deterministic-gate'
        $blocks.Keys | Should -Contain 'lint'
    }

    It 'every job that runs the honesty registry also installs markdownlint-cli' {
        $blocks = script:Get-WorkflowJobBlocks -Path $script:WorkflowPath
        $registryJobs = @($blocks.Keys | Where-Object { $blocks[$_] -match 'f198-regression-suite\.ps1' })

        $registryJobs.Count | Should -BeGreaterThan 0
        foreach ($job in $registryJobs) {
            $blocks[$job] | Should -Match 'markdownlint-cli' -Because "job '$job' runs the registry, which needs markdownlint or it reports INCONCLUSIVE"
        }
    }

    It 'every registry job and step carry measured runtime headroom' {
        $blocks = script:Get-WorkflowJobBlocks -Path $script:WorkflowPath
        $registryJobs = @($blocks.Keys | Where-Object { $blocks[$_] -match 'f198-regression-suite\.ps1' })

        $registryJobs.Count | Should -BeGreaterThan 0
        foreach ($job in $registryJobs) {
            $jobTimeout = [regex]::Match($blocks[$job], '(?m)^    timeout-minutes:\s*(?<minutes>\d+)\s*$')
            $jobTimeout.Success | Should -BeTrue -Because "job '$job' must have a bounded timeout"
            [int]$jobTimeout.Groups['minutes'].Value | Should -BeGreaterOrEqual 60 -Because "the registry measured 19.22 minutes before setup and the remaining deterministic gates"

            $registryStep = [regex]::Match(
                $blocks[$job],
                '(?ms)^      - name: F-198 honesty regression suite.*?(?=^      - name:|\z)'
            )
            $registryStep.Success | Should -BeTrue
            $stepTimeout = [regex]::Match($registryStep.Value, '(?m)^        timeout-minutes:\s*(?<minutes>\d+)\s*$')
            $stepTimeout.Success | Should -BeTrue -Because 'the broad registry needs its own reviewable bound'
            [int]$stepTimeout.Groups['minutes'].Value | Should -BeGreaterOrEqual 30 -Because 'the measured registry runtime is 19.22 minutes'
        }
    }

    # Feature 207 (22 Dec 2026): the Deterministic gate runs in parallel parts, and branch protection names only the
    # job called "Deterministic gate". A part that job does not need could fail while the required check stays green,
    # so every part ("Deterministic gate - ...") must be in its needs, and it must run even when a part failed.
    It 'the required Deterministic gate job needs every part of the gate and runs always' {
        $blocks = script:Get-WorkflowJobBlocks -Path $script:WorkflowPath
        $named = @{}
        foreach ($key in $blocks.Keys) {
            $nameMatch = [regex]::Match($blocks[$key], '(?m)^    name:\s*(?<name>.+?)\s*$')
            if ($nameMatch.Success) { $named[$key] = $nameMatch.Groups['name'].Value.Trim('''"') }
        }
        $aggregators = @($named.Keys | Where-Object { $named[$_] -ceq 'Deterministic gate' })
        $aggregators.Count | Should -Be 1 -Because 'exactly one job carries the required check name'
        $parts = @($named.Keys | Where-Object { $named[$_].StartsWith('Deterministic gate - ', [StringComparison]::Ordinal) } | Sort-Object)
        $parts.Count | Should -BeGreaterThan 0

        $aggregator = $blocks[$aggregators[0]]
        $needsMatch = [regex]::Match($aggregator, '(?m)^    needs:\s*\[(?<list>[^\]]*)\]\s*$')
        $needsMatch.Success | Should -BeTrue -Because 'the required job lists its parts as needs'
        $needs = @($needsMatch.Groups['list'].Value -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        foreach ($part in $parts) {
            $needs | Should -Contain $part -Because "part '$part' ('$($named[$part])') must be needed by the required check, or it can fail unseen"
        }
        $aggregator | Should -Match '(?m)^    if:\s*always\(\)\s*$' -Because 'a failed or cancelled part must still reach the required check, which then reports red'
    }

    It 'the parity suite still refuses to fake a pass when the tool is absent' {
        # The third-outcome rule is the reason this chore matters; pin that it survives.
        $suite = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'tests/integration/generator-markdown-parity.tests.ps1') -Raw
        $suite | Should -Match 'Write-Inconclusive'
        $suite | Should -Match 'exit 2'
    }
}

# 207 E204: a test script a workflow step runs IN-PROCESS (`run: ./tests/<x>.ps1` under `shell: pwsh`) is judged
# by GitHub's wrapper, which ends the step with `exit $LASTEXITCODE`. A script that finishes without its own `exit`
# hands the step whatever the last native command it ran returned, so its green depends on that command, not on
# its assertions (the CI crew's sweep, 22 Dec). Every such script therefore ends in an explicit `exit 0`: as its
# last top-level statement, or as the last statement of the try body of a closing try/finally. A step run as
# `pwsh -File` is a child process whose normal end is exit 0 and is not affected.
Describe 'In-process workflow test steps end in an explicit exit (207 E204)' {
    It 'every script a workflow step runs in-process ends with exit 0' {
        $repoRoot = (Resolve-Path "$PSScriptRoot/../..").Path
        $workflows = @(Get-ChildItem -LiteralPath (Join-Path $repoRoot '.github/workflows') -File | Where-Object { $_.Extension -in '.yml', '.yaml' })
        $scripts = @($workflows | ForEach-Object {
                Select-String -LiteralPath $_.FullName -Pattern '^\s*run:\s*\./(?<path>tests/\S+\.ps1)\s*$' | ForEach-Object { $_.Matches[0].Groups['path'].Value }
            } | Sort-Object -Unique)
        $scripts.Count | Should -BeGreaterThan 0 -Because 'Specrew CI runs test scripts in-process'
        $missing = [Collections.Generic.List[string]]::new()
        foreach ($relative in $scripts) {
            $path = Join-Path $repoRoot $relative
            $tokens = $null; $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
            $statements = @($ast.EndBlock.Statements)
            $last = if ($statements.Count) { $statements[-1] } else { $null }
            if ($last -is [System.Management.Automation.Language.TryStatementAst] -and $null -ne $last.Finally) {
                $body = @($last.Body.Statements)
                $last = if ($body.Count) { $body[-1] } else { $null }
            }
            $isExitZero = $last -is [System.Management.Automation.Language.ExitStatementAst] -and $null -ne $last.Pipeline -and
                $last.Pipeline.Extent.Text.Trim() -ceq '0'
            if (-not $isExitZero) { $missing.Add($relative) }
        }
        ($missing -join ', ') | Should -BeNullOrEmpty -Because 'a script run in-process without its own exit 0 passes or fails on the last native command it ran'
    }
}
