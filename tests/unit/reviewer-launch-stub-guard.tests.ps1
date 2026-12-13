#requires -Version 7.0
# specrew-test-home: not-a-writer - parses test files and small fixture scripts it writes to a temp folder; runs no Specrew entry point
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Feature 207 E87 (the reviewer session's rulings, 13 Dec): A TEST THAT CAN START A REVIEWER OR A HOST SESSION PROVES FIRST
# THAT ONLY ITS STUB CAN BE STARTED.
#
# On 12 Dec at 22:02 local an E86 control run started the real Codex as its reviewer: the suite put a stub first on PATH, but
# the review runtime takes a native .exe on PATH before a .cmd shim whatever the PATH order (Resolve-ReviewWindowsProcessLaunch),
# so the installed codex.exe won. Other suites were guarded only by accident: a refusal that happened to come before the launch.
# tests/support/reviewer-stub.ps1 is the guard: it writes the stub, gives the child a PATH with no other reviewer on it, and
# Assert-SpecrewTestReviewerStubResolves proves with the runtime's own resolver, before anything launches, that every reviewer
# command resolves to the stub.
#
# This test finds every test file that can start one, and fails naming each that does not use the guard. In scope (the ruling):
#   - a reviewer launch: the review command's live flag passed as an argument ('--live' as an argument string, or -Live);
#   - a host-session launch: a `start` invocation of the Specrew entry point without --no-launch.
# The quota-free --version probes (init detection, the SessionStart dispatcher's host-version receipt) are iteration 4's half.
#
# WHY THE PARSER, NOT A TEXT MATCH: suites quote `specrew review --live` in prose, in typed-phrase fixtures and in regexes. Only a
# string that is itself the argument counts: '--live' or '-Live' as a whole string, or a -Live parameter. A string that is the
# operand of a comparison (-match, -eq, -like, ...) is text being checked and is not counted. A `start` counts when it is an
# element of an argument array whose elements carry no --no-launch, or inside a command template that passes --project-path
# without --no-launch, in a file that names the entry point. A guarded file dot-sources tests/support/reviewer-stub.ps1 and calls
# Assert-SpecrewTestReviewerStubResolves.

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
. (Join-Path $repoRoot 'tests/support/test-census.ps1')

$script:AssertionCount = 0
$script:Failures = [Collections.Generic.List[string]]::new()
function Assert-True {
    param([bool] $Condition, [string] $Message)
    $script:AssertionCount++
    if (-not $Condition) { $script:Failures.Add($Message); Write-Host "FAIL: $Message" -ForegroundColor Red; return }
    Write-Host "PASS: $Message" -ForegroundColor Green
}

function Get-SpecrewTestLaunchSite {
    # Returns the launch sites of one test file ('review-launch line N' / 'host-launch line N') and whether it uses the guard.
    param([Parameter(Mandatory)][string] $Path)
    $tokens = $null; $parseErrors = $null
    $ast = [Management.Automation.Language.Parser]::ParseFile($Path, [ref]$tokens, [ref]$parseErrors)
    $text = [IO.File]::ReadAllText($Path)
    $namesEntryPoint = $text -match 'specrew-start\.ps1|specrew\.ps1|\$entryScript'
    $comparison = '^[IC]?(eq|ne|gt|ge|lt|le|match|notmatch|like|notlike|contains|notcontains|in|notin|replace|split)$'
    $sites = [Collections.Generic.List[string]]::new()
    $strings = $ast.FindAll({ param($n) $n -is [Management.Automation.Language.StringConstantExpressionAst] -or $n -is [Management.Automation.Language.ExpandableStringExpressionAst] }, $true)
    foreach ($node in $strings) {
        $parent = $node.Parent
        if ($parent -is [Management.Automation.Language.BinaryExpressionAst] -and $parent.Operator.ToString() -match $comparison) { continue }
        if ($parent -is [Management.Automation.Language.InvokeMemberExpressionAst]) { continue }
        $value = [string]$node.Value
        $trimmed = $value.Trim()
        if ($trimmed -ceq '--live' -or $trimmed -ceq '-Live') { $sites.Add(('review-launch line {0}' -f $node.Extent.StartLineNumber)); continue }
        if (-not $namesEntryPoint) { continue }
        if ($trimmed -ceq 'start' -and $parent -is [Management.Automation.Language.ArrayLiteralAst]) {
            $elements = (@($parent.Elements) | ForEach-Object { $_.Extent.Text }) -join ' '
            if ($elements -notmatch 'no-launch|NoLaunch|--help') { $sites.Add(('host-launch line {0}' -f $node.Extent.StartLineNumber)) }
            continue
        }
        if ($value -match '"\s+start\s+"' -and $value -match '--project-path' -and $value -notmatch 'no-launch') {
            $sites.Add(('host-launch line {0}' -f $node.Extent.StartLineNumber))
        }
    }
    foreach ($parameter in $ast.FindAll({ param($n) $n -is [Management.Automation.Language.CommandParameterAst] -and $n.ParameterName -ceq 'Live' }, $true)) {
        $sites.Add(('review-launch line {0}' -f $parameter.Extent.StartLineNumber))
    }
    $commandNames = @($ast.FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() })
    $guarded = ($text -match 'reviewer-stub\.ps1') -and ($commandNames -contains 'Assert-SpecrewTestReviewerStubResolves')
    return [pscustomobject]@{ Sites = @($sites | Select-Object -Unique); Guarded = $guarded }
}

# --- The check proves it can see each shape, and passes the shapes that are not launches ------------------------------------
$fixtureRoot = Join-Path ([IO.Path]::GetTempPath()) ('f207-e87-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
[IO.Directory]::CreateDirectory($fixtureRoot) | Out-Null
try {
    $utf8 = [Text.UTF8Encoding]::new($false)
    $guard = ". (Join-Path `$repo 'tests/support/reviewer-stub.ps1')`nAssert-SpecrewTestReviewerStubResolves -StubDirectory `$stub -Path `$safe`n"
    $cases = @(
        @{ Name = 'an argument array passing --live'; Body = "`$a = @('-File', `$cli, '--live', '--host', 'codex')`n"; Launch = $true }
        @{ Name = 'a -Live parameter'; Body = "& `$cli -ProjectPath `$root -Live`n"; Launch = $true }
        @{ Name = 'a command string with --live in it'; Body = "`$c = 'pwsh -File ' + `$cli + `" --live `" + `$rest`n"; Launch = $true }
        @{ Name = 'a start array without --no-launch'; Body = "`$entryScript = 'x'`n`$a = @('start', 'Build a thing', '--project-path', `$p)`n"; Launch = $true }
        @{ Name = 'a start command template without --no-launch'; Body = "`$entryScript = 'x'`n`$c = '& `"{1}`" start `"Build`" --project-path `"{2}`"'`n"; Launch = $true }
        @{ Name = 'prose quoting the live command'; Body = "`$l = 'PS> pwsh -File scripts/specrew-review.ps1 --live   # attempt 1'`n"; Launch = $false }
        @{ Name = 'a regex checking for --live'; Body = "if (`$text -match '--live') { 'seen' }`n"; Launch = $false }
        @{ Name = 'a start array with --no-launch'; Body = "`$entryScript = 'x'`n`$a = @('start', 'Build a thing', '--no-launch')`n"; Launch = $false }
        @{ Name = 'a start array asking for help'; Body = "`$entryScript = 'x'`n`$a = @('start', '--help')`n"; Launch = $false }
    )
    foreach ($case in $cases) {
        $bare = Join-Path $fixtureRoot 'bare.tests.ps1'
        [IO.File]::WriteAllText($bare, $case.Body, $utf8)
        $result = Get-SpecrewTestLaunchSite -Path $bare
        if ($case.Launch) {
            Assert-True (@($result.Sites).Count -gt 0 -and -not $result.Guarded) ("fixture: $($case.Name) is a launch, and unguarded it is named ($(@($result.Sites) -join '; '))")
            $withGuard = Join-Path $fixtureRoot 'guarded.tests.ps1'
            [IO.File]::WriteAllText($withGuard, ($guard + $case.Body), $utf8)
            Assert-True ((Get-SpecrewTestLaunchSite -Path $withGuard).Guarded) "fixture: $($case.Name) with the helper dot-sourced and its check called is guarded"
        }
        else {
            Assert-True (@($result.Sites).Count -eq 0) ("fixture: $($case.Name) is not a launch ($(@($result.Sites) -join '; '))")
        }
    }
    $dotSourceOnly = Join-Path $fixtureRoot 'dot-source-only.tests.ps1'
    [IO.File]::WriteAllText($dotSourceOnly, (". (Join-Path `$repo 'tests/support/reviewer-stub.ps1')`n`$a = @('--live')`n"), $utf8)
    Assert-True (-not (Get-SpecrewTestLaunchSite -Path $dotSourceOnly).Guarded) 'fixture: dot-sourcing the helper without calling its resolution check is not guarded'
}
finally { Remove-Item -LiteralPath $fixtureRoot -Recurse -Force -ErrorAction SilentlyContinue }

# --- Every test in the census that can start a reviewer or a host session uses the guard ------------------------------------
$self = [IO.Path]::GetFullPath($PSCommandPath)
$launching = [Collections.Generic.List[string]]::new()
$unguarded = [Collections.Generic.List[string]]::new()
foreach ($entry in @(Get-SpecrewTestCensus -RepoRoot $repoRoot | Where-Object { $_.Included })) {
    $full = [IO.Path]::GetFullPath((Join-Path $repoRoot $entry.Path))
    if ($full -ceq $self) { continue }
    $result = Get-SpecrewTestLaunchSite -Path $full
    if (@($result.Sites).Count -eq 0) { continue }
    $launching.Add($entry.Path)
    if (-not $result.Guarded) { $unguarded.Add(('{0} ({1})' -f $entry.Path, (@($result.Sites) -join '; '))) }
}
Assert-True ($launching.Count -gt 0) "the census holds test files that start a reviewer or a host session ($($launching.Count) found), so the scan reached them"
Assert-True ($unguarded.Count -eq 0) ("every test that can start a reviewer or a host session proves first that only its stub can start; unguarded ({0}): {1}" -f $unguarded.Count, ($unguarded -join ', '))

if ($script:Failures.Count -gt 0) { Write-Host ("reviewer-launch-stub-guard: {0} of {1} assertions failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red; exit 1 }
Write-Host ("reviewer-launch-stub-guard: all {0} assertions passed" -f $script:AssertionCount) -ForegroundColor Green
