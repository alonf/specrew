Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Describe 'Drift-log class closure contract' {
    BeforeAll {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
        $validatorPath = Join-Path $repoRoot 'extensions/specrew-speckit/scripts/validate-governance.ps1'
        $tokens = $null
        $parseErrors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($validatorPath, [ref]$tokens, [ref]$parseErrors)
        @($parseErrors).Count | Should -Be 0

        foreach ($name in @('Get-MarkdownContent', 'Get-MarkdownMetadataValue', 'Test-DriftLogClassClosure')) {
            $definition = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $true)
            $null = . ([scriptblock]::Create($definition.Extent.Text))
        }

        function Invoke-ClassClosureFixture {
            param([Parameter(Mandatory)][string]$Content)
            $path = Join-Path $TestDrive ([guid]::NewGuid().ToString('n') + '.md')
            Set-Content -LiteralPath $path -Value $Content -Encoding UTF8
            $errors = [System.Collections.Generic.List[string]]::new()
            Test-DriftLogClassClosure -DriftPath $path -Errors $errors
            return @($errors)
        }

        # The log as the iteration scaffold writes it (E117), read from the scaffolder, with one event in place of its
        # "no drift" line. A template comment that names the Class closure line follows the event.
        $scaffolderAst = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $repoRoot 'extensions/specrew-speckit/scripts/scaffold-iteration-artifacts.ps1'), [ref]$tokens, [ref]$parseErrors)
        $template = @($scaffolderAst.FindAll({ param($node) $node -is [System.Management.Automation.Language.ExpandableStringExpressionAst] -and $node.Value -like '# Drift Log:*' }, $true))
        $template.Count | Should -Be 1
        $script:ScaffoldedLog = ([string]$template[0].Value).Replace("`r`n", "`n")
        function New-ScaffoldedLog {
            param([Parameter(Mandatory)][string]$EventText)
            $parts = [regex]::Split($script:ScaffoldedLog, '(?m)^No specification drift detected during .*$')
            $parts.Count | Should -Be 2
            $parts[1] | Should -Match '(?s)<!--.*\n\s*- \*\*Class closure\*\*: \S.*-->'
            return $parts[0] + $EventText + $parts[1]
        }
    }

    It 'grandfathers v1 drift logs' {
        @(Invoke-ClassClosureFixture "# Drift Log`n`n**Schema**: v1`n`n### DRIFT-OLD`n`n- **Resolution**: FIXED").Count | Should -Be 0
    }

    It 'accepts a v2 zero-event log' {
        @(Invoke-ClassClosureFixture "# Drift Log`n`n**Schema**: v2`n`nNo specification drift detected.").Count | Should -Be 0
    }

    It 'rejects a v2 event without class closure' {
        $errors = @(Invoke-ClassClosureFixture "# Drift Log`n`n**Schema**: v2`n`n### DRIFT-NEW`n`n- **Resolution**: FIXED")
        $errors.Count | Should -Be 1
        $errors[0] | Should -Match 'DRIFT-NEW.*missing required Class closure'
    }

    It 'accepts an executable class-closure mechanism' {
        @(Invoke-ClassClosureFixture "# Drift Log`n`n**Schema**: v2`n`n### DRIFT-NEW`n`n- **Class closure**: AST discovery derives every consumer and fails on an empty set.").Count | Should -Be 0
    }

    It 'rejects a bare NONE disposition' {
        $errors = @(Invoke-ClassClosureFixture "# Drift Log`n`n**Schema**: v2`n`n### DRIFT-NEW`n`n- **Class closure**: NONE")
        $errors.Count | Should -Be 1
        $errors[0] | Should -Match 'NONE without a reason'
    }

    It 'rejects the newest event without class closure in a log as the scaffold writes it (E117)' {
        $errors = @(Invoke-ClassClosureFixture (New-ScaffoldedLog "### DRIFT-001`n`n- **Class closure**: a guard.`n`n### DRIFT-002`n`n- **Resolution**: FIXED"))
        $errors.Count | Should -Be 1
        $errors[0] | Should -Match 'DRIFT-002.*missing required Class closure'
    }

    It 'rejects the newest event when only a later section has a class closure line (E117)' {
        $errors = @(Invoke-ClassClosureFixture "# Drift Log`n`n**Schema**: v2`n`n### DRIFT-NEW`n`n- **Resolution**: FIXED`n`n### Notes`n`n- **Class closure**: the line every event needs.")
        $errors.Count | Should -Be 1
        $errors[0] | Should -Match 'DRIFT-NEW.*missing required Class closure'
    }

    It 'accepts the newest event with its class closure in a log as the scaffold writes it' {
        @(Invoke-ClassClosureFixture (New-ScaffoldedLog "### DRIFT-001`n`n- **Class closure**: a guard.")).Count | Should -Be 0
    }

    It 'accepts events that follow a comment' {
        @(Invoke-ClassClosureFixture "# Drift Log`n`n**Schema**: v2`n`n<!--`n  - **Class closure**: what to write`n-->`n`n### DRIFT-NEW`n`n- **Class closure**: a guard.").Count | Should -Be 0
    }

    It 'reads on past a heading quoted in a code block and past a comment marker in the text' {
        @(Invoke-ClassClosureFixture "# Drift Log`n`n**Schema**: v2`n`n### DRIFT-A`n`n- The file began:`n`n  ``````text`n## Notes`n  ```````n`n- **Class closure**: a guard.`n`n### DRIFT-B`n`n- The parser stopped at ``<!--`` in the text.`n- **Class closure**: a guard.`n`n<!-- a template note -->").Count | Should -Be 0
    }

    It 'accepts NONE only with a reason' {
        @(Invoke-ClassClosureFixture "# Drift Log`n`n**Schema**: v2`n`n### DRIFT-NEW`n`n- **Class closure**: NONE — external host behavior cannot be made unreachable in this repository.").Count | Should -Be 0
    }
}
