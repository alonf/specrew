#requires -Version 7.0
# specrew-test-home: not-a-writer - runs the sync's lint gate, the gate preflight and the closeout working-tree gate in a temp git repository with a recording stand-in for npx; runs no npm and no Specrew entry point
#
# Feature 207 T011 (E20, FR-009). Files the lint step repaired in the same sync, and that were clean before it, MUST NOT
# make that sync's working-tree checks refuse; the output MUST name them. A file that was already uncommitted before the
# lint step is the crew's own work and still refuses.
#
# Measured before the fix: Invoke-PreBoundaryMarkdownLintGate (scripts/internal/sync-boundary-state.ps1) returned
# nothing, so the sync could not tell its own repairs from uncommitted work; the gate preflight's working-tree check
# (scripts/internal/gate-preflight.ps1) and, at feature-closeout, Invoke-PreFeatureCloseoutWorkingTreeGate then refused
# on the files the lint step had just repaired.
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:AssertionCount = 0
$script:Failures = [Collections.Generic.List[string]]::new()
function Assert-True {
    param([bool] $Condition, [string] $Message)
    $script:AssertionCount++
    if (-not $Condition) { $script:Failures.Add($Message); Write-Host "FAIL: $Message" -ForegroundColor Red; return }
    Write-Host "PASS: $Message" -ForegroundColor Green
}

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
. (Join-Path $repoRoot 'scripts/internal/sync-boundary-state.ps1')

$work = Join-Path ([IO.Path]::GetTempPath()) ('f207-t011-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$project = Join-Path $work 'project'
[IO.Directory]::CreateDirectory($project) | Out-Null

# The stand-in: the fix pass repairs "#Heading" to "# Heading" in every file it is given; the check pass finds nothing.
# Round 2 F2 modes: 'check-throws' (the check launch cannot start), 'fix-throws-after-first' and 'fix-enoent-after-first'
# (the first fix batch runs, a later one cannot start or prints ENOENT).
$script:NpxMode = 'normal'
$script:NpxFixCalls = 0
function npx {
    $argList = @($args | ForEach-Object { [string]$_ })
    $global:LASTEXITCODE = 0
    if ($argList -contains '--fix') {
        $script:NpxFixCalls++
        if ($script:NpxMode -eq 'fix-throws-after-first' -and $script:NpxFixCalls -gt 1) { throw 'stand-in: a later fix launch could not start' }
        if ($script:NpxMode -eq 'fix-enoent-after-first' -and $script:NpxFixCalls -gt 1) { return 'npm ERR! code ENOENT' }
        foreach ($rel in @($argList | Where-Object { $_ -match '\.md$' })) {
            $path = Join-Path (Get-Location).Path $rel
            $text = [IO.File]::ReadAllText($path)
            $fixed = $text -replace '(?m)^#(?=[A-Za-z])', '# '
            if ($fixed -cne $text) { [IO.File]::WriteAllText($path, $fixed, [Text.UTF8Encoding]::new($false)) }
        }
    }
    elseif ($script:NpxMode -eq 'check-throws') { throw 'stand-in: the check launch could not start' }
}

function Invoke-FixtureGit { param([Parameter(ValueFromRemainingArguments)][string[]]$GitArgs) $null = & git -C $project @GitArgs 2>&1; if ($LASTEXITCODE -ne 0) { throw "git $($GitArgs -join ' ') failed" } }
function Write-FixtureFile { param([string]$Relative, [string]$Text) $p = Join-Path $project $Relative; [IO.Directory]::CreateDirectory((Split-Path -Parent $p)) | Out-Null; [IO.File]::WriteAllText($p, $Text, [Text.UTF8Encoding]::new($false)) }
function Get-WorkingTreeCheck { param([object]$Result) return @($Result.checks | Where-Object { $_.name -eq 'working-tree' })[0] }

try {
    Invoke-FixtureGit init --quiet -b main
    Invoke-FixtureGit config user.email 'test@example.com'
    Invoke-FixtureGit config user.name 'Test'
    Invoke-FixtureGit config core.autocrlf false
    Write-FixtureFile 'README.md' "#Fixable readme`n"
    Write-FixtureFile 'docs/guide.md' "#Fixable guide`n"
    Write-FixtureFile 'docs/crew-note.md' "# Note`n"
    Write-FixtureFile 'scripts/tool.ps1' "'tool'`n"
    Invoke-FixtureGit add -A
    Invoke-FixtureGit commit --quiet -m fixture
    # The crew's own uncommitted work, dirty BEFORE the lint step: a Markdown file the lint step also repairs.
    Write-FixtureFile 'docs/crew-note.md' "# Note`n`n#Fixable crew edit`n"

    $changed = @('README.md', 'docs/guide.md', 'docs/crew-note.md') | ForEach-Object { Join-Path $project $_ }
    function Get-ChangedMarkdownFiles { param([string]$ProjectRoot) return $changed }

    Write-Host 'Case 1: the lint gate returns the files it repaired that were clean before it'
    $gate = $null
    $gateError = $null
    try { $gate = Invoke-PreBoundaryMarkdownLintGate -ProjectPath $project 2>$null } catch { $gateError = $_.Exception.Message }
    Assert-True ($null -eq $gateError) ("the gate runs ({0})" -f $gateError)
    $repaired = @(if ($null -ne $gate -and $gate.PSObject.Properties['RepairedCleanPaths']) { @($gate.RepairedCleanPaths) })
    Assert-True ((@($repaired | Sort-Object) -join ',') -eq 'docs/guide.md,README.md') ("it returns README.md and docs/guide.md, relative to the project root (got: '{0}')" -f ($repaired -join ','))
    Assert-True ($repaired -notcontains 'docs/crew-note.md') 'it does not return a file that was uncommitted before the lint step'
    Assert-True ([IO.File]::ReadAllText((Join-Path $project 'README.md')) -match '^# Fixable') 'the stand-in did repair the files (fixture sanity)'

    Write-Host 'Case 2: the gate preflight''s working-tree check exempts those files and names them'
    Invoke-FixtureGit checkout --quiet -- docs/crew-note.md
    $control = Get-WorkingTreeCheck (Invoke-SpecrewGatePreflight -ProjectRoot $project -BoundaryType plan)
    Assert-True ($control.status -eq 'fail') ("without the repaired list the check refuses on the lint step's repairs (control; got {0})" -f $control.status)
    $withList = $null
    $paramError = $null
    try { $withList = Get-WorkingTreeCheck (Invoke-SpecrewGatePreflight -ProjectRoot $project -BoundaryType plan -LintRepairedPaths @('README.md', 'docs/guide.md')) } catch { $paramError = $_.Exception.Message }
    Assert-True ($null -eq $paramError) ("the preflight takes the lint step's repaired files ({0})" -f $paramError)
    if ($null -ne $withList) {
        Assert-True ($withList.status -eq 'pass') ("with only the lint step's repairs uncommitted, the check passes (got {0}: {1})" -f $withList.status, $withList.message)
        Assert-True ($withList.message -match 'README\.md' -and $withList.message -match 'docs/guide\.md' -and $withList.message -match '(?i)lint') ("its message names the repaired files as the lint step's (got: {0})" -f $withList.message)
    }
    Write-FixtureFile 'scripts/tool.ps1' "'tool changed'`n"
    $product = $null
    try { $product = Get-WorkingTreeCheck (Invoke-SpecrewGatePreflight -ProjectRoot $project -BoundaryType plan -LintRepairedPaths @('README.md', 'docs/guide.md')) } catch { $paramError = $_.Exception.Message }
    Assert-True ($null -ne $product -and $product.status -eq 'fail' -and $product.message -match '\b1\b') ("uncommitted product work still refuses, and only it is counted (got: {0})" -f $(if ($product) { "$($product.status): $($product.message)" } else { $paramError }))
    Invoke-FixtureGit checkout --quiet -- scripts/tool.ps1

    Write-Host 'Case 3: at feature-closeout, the working-tree gate exempts them too'
    $closeoutControl = $null
    try { Invoke-PreFeatureCloseoutWorkingTreeGate -ProjectPath $project -BoundaryType 'feature-closeout' 3>$null } catch { $closeoutControl = $_.Exception.Message }
    Assert-True ($null -ne $closeoutControl -and $closeoutControl -match 'README\.md') 'without the repaired list the closeout gate refuses on README.md (control)'
    $closeoutError = $null
    $closeoutOut = @(try { Invoke-PreFeatureCloseoutWorkingTreeGate -ProjectPath $project -BoundaryType 'feature-closeout' -LintRepairedPaths @('README.md', 'docs/guide.md') 3>&1 2>&1 | ForEach-Object { [string]$_ } } catch { $closeoutError = $_.Exception.Message })
    Assert-True ($null -eq $closeoutError) ("with the repaired list the closeout gate does not refuse (got: {0})" -f $closeoutError)
    Assert-True ((($closeoutOut -join "`n") -match 'README\.md') -and (($closeoutOut -join "`n") -match 'docs/guide\.md')) ("and it names the files it exempted (got: {0})" -f ($closeoutOut -join ' | '))
    Write-FixtureFile 'docs/crew-note.md' "# Note`n`nA crew edit`n"
    $crewError = $null
    try { Invoke-PreFeatureCloseoutWorkingTreeGate -ProjectPath $project -BoundaryType 'feature-closeout' -LintRepairedPaths @('README.md', 'docs/guide.md') 3>$null 2>$null } catch { $crewError = $_.Exception.Message }
    Assert-True ($null -ne $crewError -and $crewError -match 'docs/crew-note\.md' -and $crewError -notmatch 'README\.md') ("the crew's own uncommitted file still refuses, and is the only one named (got: {0})" -f $crewError)

    Write-Host 'Case 4: the sync hands the lint gate''s list to both working-tree checks'
    $ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $repoRoot 'scripts/internal/sync-boundary-state.ps1'), [ref]$null, [ref]$null)
    $sync = $ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Invoke-SpecrewBoundaryStateSync' }, $true)
    $calls = @($sync.FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] }, $true))
    $gateAssign = @($sync.FindAll({ param($n) $n -is [Management.Automation.Language.AssignmentStatementAst] -and $n.Right.Extent.Text -match '^Invoke-PreBoundaryMarkdownLintGate\b' }, $true))
    $gateVar = if ($gateAssign.Count -eq 1) { $gateAssign[0].Left.Extent.Text } else { $null }
    Assert-True ($null -ne $gateVar) 'the sync keeps the lint gate''s result'
    foreach ($consumer in 'Invoke-PreFeatureCloseoutWorkingTreeGate', 'Invoke-SpecrewGatePreflight') {
        $call = @($calls | Where-Object { $_.GetCommandName() -eq $consumer })
        $bound = @($call | Where-Object { $_.Extent.Text -match '-LintRepairedPaths\s' })
        Assert-True ($call.Count -ge 1 -and $bound.Count -eq $call.Count) ("every call of {0} in the sync passes -LintRepairedPaths ({1} of {2})" -f $consumer, $bound.Count, $call.Count)
    }

    # Round 2 finding-a7f9180d3f20d020 (F2): the repairs are kept when a LATER launch fails. Before: a check-pass launch
    # failure returned the gate's empty result before the repaired list was derived, and a later fix batch that threw or
    # printed ENOENT returned before the earlier batches' repairs were known at all; the working-tree checks then counted
    # the lint step's own repairs as crew work.
    function New-LintFixtureProject {
        param([string[]]$Relatives)
        $script:project = Join-Path $work ('p-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
        [IO.Directory]::CreateDirectory($script:project) | Out-Null
        Invoke-FixtureGit init --quiet -b main
        Invoke-FixtureGit config user.email 'test@example.com'
        Invoke-FixtureGit config user.name 'Test'
        Invoke-FixtureGit config core.autocrlf false
        foreach ($rel in $Relatives) { Write-FixtureFile $rel "#Fixable $rel`n" }
        Invoke-FixtureGit add -A
        Invoke-FixtureGit commit --quiet -m fixture
        $script:changed = @($Relatives | ForEach-Object { Join-Path $script:project $_ })
    }
    function Get-RepairedOnDisk { param([string[]]$Relatives) return @($Relatives | Where-Object { [IO.File]::ReadAllText((Join-Path $project $_)) -match '^# Fixable' }) }

    Write-Host 'Case 5a: the check launch cannot start after the fix pass repaired clean files'
    New-LintFixtureProject -Relatives @('README.md', 'docs/guide.md')
    $script:NpxMode = 'check-throws'; $script:NpxFixCalls = 0
    $gate5a = $null; $err5a = $null
    try { $gate5a = Invoke-PreBoundaryMarkdownLintGate -ProjectPath $project 3>$null 2>$null } catch { $err5a = $_.Exception.Message }
    $repaired5a = @(if ($null -ne $gate5a) { @($gate5a.RepairedCleanPaths) })
    Assert-True ($null -eq $err5a -and (@(Get-RepairedOnDisk @('README.md', 'docs/guide.md')).Count -eq 2)) ("fixture: the gate goes on and the fix pass repaired both files ({0})" -f $err5a)
    Assert-True ((@($repaired5a | Sort-Object) -join ',') -eq 'docs/guide.md,README.md') ("the gate still returns the files it repaired (got: '{0}')" -f ($repaired5a -join ','))

    # 90 files of about 110 characters each: two fix batches within the 8,000-character limit.
    $many = @(1..90 | ForEach-Object { 'docs/long/{0}-{1:D2}.md' -f ('n' * 96), $_ })
    foreach ($case in @(@{ Name = '5b'; Mode = 'fix-throws-after-first'; Says = 'a later fix batch cannot start' }, @{ Name = '5c'; Mode = 'fix-enoent-after-first'; Says = 'a later fix batch reports ENOENT (the unavailable return)' })) {
        Write-Host ("Case {0}: {1} after the first batch repaired clean files" -f $case.Name, $case.Says)
        New-LintFixtureProject -Relatives $many
        $script:NpxMode = $case.Mode; $script:NpxFixCalls = 0
        $direct = Invoke-MarkdownLintAutoFix -MarkdownFiles $changed -ProjectRoot $project
        $onDisk = @(Get-RepairedOnDisk $many)
        Assert-True ($script:NpxFixCalls -ge 2 -and $onDisk.Count -gt 0 -and $onDisk.Count -lt $many.Count) ("fixture: {0} fix launches, the first batch repaired {1} of {2} files" -f $script:NpxFixCalls, $onDisk.Count, $many.Count)
        $directFixed = @($direct.AutoFixedFiles | ForEach-Object { [IO.Path]::GetRelativePath($project, [string]$_).Replace('\', '/') })
        Assert-True ((@($directFixed | Sort-Object) -join ',') -eq (@($onDisk | Sort-Object) -join ',')) ("the lint step's result names the first batch's repairs ({0} of {1})" -f $directFixed.Count, $onDisk.Count)
        Invoke-FixtureGit checkout --quiet -- .
        $script:NpxFixCalls = 0
        $gate5 = $null; $err5 = $null
        try { $gate5 = Invoke-PreBoundaryMarkdownLintGate -ProjectPath $project 3>$null 2>$null } catch { $err5 = $_.Exception.Message }
        $repaired5 = @(if ($null -ne $gate5) { @($gate5.RepairedCleanPaths) })
        $onDisk5 = @(Get-RepairedOnDisk $many)
        Assert-True ($null -eq $err5 -and $onDisk5.Count -gt 0 -and (@($repaired5 | Sort-Object) -join ',') -eq (@($onDisk5 | Sort-Object) -join ',')) ("the gate returns every file the first batch repaired ({0} returned, {1} repaired; {2})" -f $repaired5.Count, $onDisk5.Count, $err5)
    }
    $script:NpxMode = 'normal'
}
finally {
    Remove-Item Function:\npx -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($script:Failures.Count -gt 0) {
    Write-Host ("lint gate repaired files: {0} of {1} assertions failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
    exit 1
}
Write-Host ("lint gate repaired files: all {0} assertions pass" -f $script:AssertionCount) -ForegroundColor Green
exit 0
