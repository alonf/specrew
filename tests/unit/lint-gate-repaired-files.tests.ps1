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

    # Round 2 finding-711a4cc7460f83fa (F3): plain `git status --porcelain` quotes a path with a space and escapes a
    # non-ASCII one ("docs/my guide.md", "docs/na\303\257ve.md"), so the gate preflight and the closeout gate, which read
    # it, never matched the lint step's literal repaired paths, and classified such a governance record as product work.
    # Rename records: the lint gate's -z read took a rename's source record for another "XY path" entry.
    Write-Host 'Case 6: paths with a space or a non-ASCII character, and renames, read the same in every check'
    $spaced = @('docs/my guide.md', ('docs/na' + [char]0x00EF + 've.md'))
    New-LintFixtureProject -Relatives (@('README.md') + $spaced)
    $recordSpaced = '.specrew/my notes.md'
    $recordAccented = 'specs/001-na' + [char]0x00EF + 've/iterations/001/state.md'
    Write-FixtureFile $recordSpaced "notes`n"
    Write-FixtureFile $recordAccented "# State`n"
    Write-FixtureFile 'docs/old name.md' "# Old`n"
    Invoke-FixtureGit add -A
    Invoke-FixtureGit commit --quiet -m records
    $script:NpxMode = 'normal'; $script:NpxFixCalls = 0
    $gate6 = $null; $err6 = $null
    try { $gate6 = Invoke-PreBoundaryMarkdownLintGate -ProjectPath $project 3>$null 2>$null } catch { $err6 = $_.Exception.Message }
    $repaired6 = @(if ($null -ne $gate6) { @($gate6.RepairedCleanPaths) })
    Assert-True ($null -eq $err6 -and (@($repaired6 | Sort-Object) -join '|') -eq (@(@('README.md') + $spaced | Sort-Object) -join '|')) ("fixture: the lint gate returns the three repaired paths literally (got: '{0}'; {1})" -f ($repaired6 -join '|'), $err6)

    $pre6 = $null; $preErr6 = $null
    try { $pre6 = Get-WorkingTreeCheck (Invoke-SpecrewGatePreflight -ProjectRoot $project -BoundaryType plan -LintRepairedPaths $repaired6) } catch { $preErr6 = $_.Exception.Message }
    Assert-True ($null -ne $pre6 -and $pre6.status -eq 'pass') ("the gate preflight exempts the repaired paths with a space and a non-ASCII character (got: {0})" -f $(if ($pre6) { "$($pre6.status): $($pre6.message)" } else { $preErr6 }))
    $closeErr6 = $null
    $closeOut6 = @(try { Invoke-PreFeatureCloseoutWorkingTreeGate -ProjectPath $project -BoundaryType 'feature-closeout' -LintRepairedPaths $repaired6 3>&1 2>&1 | ForEach-Object { [string]$_ } } catch { $closeErr6 = $_.Exception.Message })
    Assert-True ($null -eq $closeErr6 -and ($closeOut6 -join "`n").Contains($spaced[0]) -and ($closeOut6 -join "`n").Contains($spaced[1])) ("the closeout gate exempts them too and names them literally (got: {0})" -f $(if ($closeErr6) { $closeErr6 } else { $closeOut6 -join ' | ' }))

    Write-FixtureFile $recordSpaced "notes changed`n"
    Write-FixtureFile $recordAccented "# State changed`n"
    $pre6r = $null
    try { $pre6r = Get-WorkingTreeCheck (Invoke-SpecrewGatePreflight -ProjectRoot $project -BoundaryType plan -LintRepairedPaths $repaired6) } catch { $preErr6 = $_.Exception.Message }
    $recordRows = @(if ($null -ne $pre6r) { @($pre6r.evidence) | Where-Object { [string]$_.path -ceq $recordSpaced -or [string]$_.path -ceq $recordAccented } })
    Assert-True ($recordRows.Count -eq 2 -and @($recordRows | Where-Object { $_.writer -ne 'governance-record' }).Count -eq 0) ("governance records with a space and a non-ASCII character are read literally and classed as records ({0} of 2: {1})" -f $recordRows.Count, (@($(if ($pre6r) { @($pre6r.evidence) }) | ForEach-Object { "$($_.path)=$($_.writer)" }) -join '; '))
    Assert-True ($null -ne $pre6r -and $pre6r.status -eq 'pass') ("and the check still passes with only lint repairs and records uncommitted (got: {0})" -f $(if ($pre6r) { "$($pre6r.status): $($pre6r.message)" } else { $preErr6 }))
    Invoke-FixtureGit checkout --quiet -- $recordSpaced $recordAccented

    Invoke-FixtureGit mv 'docs/old name.md' 'docs/new name.md'
    $pre6m = $null
    try { $pre6m = Get-WorkingTreeCheck (Invoke-SpecrewGatePreflight -ProjectRoot $project -BoundaryType plan -LintRepairedPaths $repaired6) } catch { $preErr6 = $_.Exception.Message }
    $renameRows = @(if ($null -ne $pre6m) { @($pre6m.evidence) | Where-Object { ([string]$_.status).StartsWith('R') } })
    Assert-True ($null -ne $pre6m -and $pre6m.status -eq 'fail' -and $renameRows.Count -eq 1 -and [string]$renameRows[0].path -ceq 'docs/new name.md') ("a staged rename of crew work is counted once, under its new path (got: {0})" -f $(if ($pre6m) { "$($pre6m.status); " + ((@($pre6m.evidence) | ForEach-Object { "[$($_.status)]$($_.path)" }) -join ' ') } else { $preErr6 }))
    $readerCmd = Get-Command -Name 'Get-SpecrewGitStatusEntries' -ErrorAction SilentlyContinue
    $read6 = if ($null -ne $readerCmd) { Get-SpecrewGitStatusEntries -ProjectRoot $project } else { $null }
    $renamed = @(if ($null -ne $read6) { @($read6.Entries) | Where-Object { ([string]$_.Status).StartsWith('R') } })
    Assert-True ($null -ne $read6 -and $read6.Ok -and @($read6.Entries).Count -eq 4 -and $renamed.Count -eq 1 -and [string]$renamed[0].Path -ceq 'docs/new name.md' -and [string]$renamed[0].SourcePath -ceq 'docs/old name.md') ("the shared status reader returns a rename as one entry with its source ({0})" -f $(if ($read6) { (@($read6.Entries) | ForEach-Object { "[$($_.Status)]$($_.Path)<$($_.SourcePath)" }) -join ' ' } else { 'reader absent' }))
    Invoke-FixtureGit reset --quiet --hard

    Write-Host 'Case 7: the three checks read status through the shared reader, never plain porcelain'
    $gpAst = [Management.Automation.Language.Parser]::ParseFile((Join-Path $repoRoot 'scripts/internal/gate-preflight.ps1'), [ref]$null, [ref]$null)
    $readers = @(
        @{ Name = 'Get-SpecrewGatePreflightStatus'; Ast = $gpAst }
        @{ Name = 'Invoke-PreFeatureCloseoutWorkingTreeGate'; Ast = $ast }
        @{ Name = 'Invoke-PreBoundaryMarkdownLintGate'; Ast = $ast }
    )
    foreach ($reader in $readers) {
        $fn = $reader.Ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $reader.Name }, $true)
        $body = if ($null -ne $fn) { $fn.Body.Extent.Text } else { '' }
        Assert-True ($body -match 'Get-SpecrewGitStatusEntries' -and $body -notmatch 'status\s+--porcelain') ("{0} reads status through Get-SpecrewGitStatusEntries" -f $reader.Name)
    }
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
