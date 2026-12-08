#requires -Version 7.0
# specrew-test-home: not-a-writer - calls the lint step with a recording stand-in for npx (a PowerShell function, which runs before any executable of that name) on files in a temp folder; runs no npm and no Specrew entry point
#
# Feature 207 T010 (E05, FR-006, FR-007). The lint step of a boundary sync launches markdownlint in batches under 8,000
# characters, on paths relative to the project root (launched from it), with the same findings; a launch that cannot
# start is named with its reason and one step; a single path over the limit is named and not looped.
#
# Measured before the fix: Invoke-MarkdownLintAutoFix (extensions/specrew-speckit/scripts/shared-governance.ps1) put
# every changed Markdown file, as an absolute path, on ONE npx command line per pass; with enough files that line passed
# Windows' limit and the launch failed with an exception that escaped the gate raw.
#
# Round 3 finding-f2ddb1d3c354dc5f (Cases 5 to 7): the paths follow a '--', so a file named like an option is linted as
# a file; a check that exits nonzero and names no file and line leaves its batch unchecked, and the gate fails on it;
# the tool being unavailable stays a warning.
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

$work = Join-Path ([IO.Path]::GetTempPath()) ('f207-t010-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$project = Join-Path $work 'project'
[IO.Directory]::CreateDirectory($project) | Out-Null

# The recording stand-in. Mode: 'record' (the fix pass changes nothing; the check pass reports each file whose name
# contains "bad" and exits 1), 'throw' (the launch cannot start), 'option-error' (the check pass exits 1 with an
# option error and names no file and line), or 'unavailable' (npm reports ENOENT).
# In every mode it reads its arguments as markdownlint-cli 0.50.1 does (measured, round 3 finding-f2ddb1d3c354dc5f):
# before a '--', an argument that starts with '-' is an option, and an unknown one stops the run with
# "error: unknown option '<name>'", exit 1, before any file is checked.
# Round 4 finding-47ea153bdf4733aa (Cases 9 to 13): mode 'staged' runs the fix pass as 'record' does and gives each CHECK
# launch the behaviour at its index in $script:Stages (the last one repeats): 'record', 'throw', 'unavailable' (ENOENT,
# exit 1) or 'option-error'.
$script:Calls = [Collections.Generic.List[object]]::new()
$script:Mode = 'record'
$script:Stages = @('record')
$script:CheckCalls = 0
$script:FixText = ''; $script:FixExit = 0; $script:CheckText = ''; $script:CheckExit = 0
function npx {
    $argList = @($args | ForEach-Object { [string]$_ })
    $script:Calls.Add([pscustomobject]@{ Args = $argList; Location = (Get-Location).Path; Line = ('npx ' + (($argList | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }) -join ' ')) })
    if ($script:Mode -eq 'throw') { throw [System.ComponentModel.Win32Exception]::new(206, 'The filename or extension is too long.') }
    $global:LASTEXITCODE = 0
    if ($script:Mode -eq 'scripted') {
        # Round 5 finding-1131cf538678c533 (Cases 16 and 17): each pass prints the text set for it and exits with the code
        # set for it; '<md001>' prints markdownlint's own MD001 diagnostic for every file the launch was given, as
        # markdownlint-cli does for an unfixable heading jump in both passes.
        $isFix = $argList -contains '--fix'
        if (-not $isFix) { $script:CheckCalls++ }
        $text = if ($isFix) { $script:FixText } else { $script:CheckText }
        $global:LASTEXITCODE = if ($isFix) { $script:FixExit } else { $script:CheckExit }
        if ($text -eq '<md001>') {
            foreach ($p in @($argList | Where-Object { $_ -match '\.md$' })) { Write-Output ('{0}:3 error MD001/heading-increment Heading levels should only increment by one level at a time [Expected: h2; Actual: h3]' -f $p) }
            return
        }
        if (-not [string]::IsNullOrEmpty($text)) { return $text }
        return
    }
    if ($script:Mode -eq 'staged' -and $argList -notcontains '--fix') {
        $stage = $script:Stages[[Math]::Min($script:CheckCalls, $script:Stages.Count - 1)]
        $script:CheckCalls++
        if ($stage -eq 'throw') { throw [System.ComponentModel.Win32Exception]::new(2, 'The system cannot find the file specified.') }
        if ($stage -eq 'unavailable') { $global:LASTEXITCODE = 1; return 'npm ERR! code ENOENT' }
        if ($stage -eq 'option-error') { $global:LASTEXITCODE = 1; return "error: unknown option '--no-such-option'" }
    }
    if ($script:Mode -eq 'unavailable') { return 'npm ERR! code ENOENT' }
    if ($script:Mode -eq 'fixing' -and $argList -contains '--fix') {
        # Repairs "#Fixable" to "# Fixable" in every file it is given, from the launch folder, as the real --fix would.
        foreach ($rel in @($argList | Where-Object { $_ -match '\.md$' })) {
            $p = Join-Path (Get-Location).Path $rel
            if (Test-Path -LiteralPath $p -PathType Leaf) { $t = [IO.File]::ReadAllText($p); $f = $t -replace '(?m)^#(?=[A-Za-z])', '# '; if ($f -cne $t) { [IO.File]::WriteAllText($p, $f, [Text.UTF8Encoding]::new($false)) } }
        }
    }
    $endOfOptions = $false
    $paths = [Collections.Generic.List[string]]::new()
    foreach ($a in $argList) {
        if (-not $endOfOptions -and $a -eq '--') { $endOfOptions = $true; continue }
        if (-not $endOfOptions -and $a.StartsWith('-')) {
            if ($a -notin @('--yes', '--fix')) { $global:LASTEXITCODE = 1; return ("error: unknown option '{0}'" -f $a) }
            continue
        }
        if ($a -ne 'markdownlint-cli') { $paths.Add($a) }
    }
    if ($argList -notcontains '--fix') {
        if ($script:Mode -eq 'option-error') { $global:LASTEXITCODE = 1; return "error: unknown option '--no-such-option'" }
        $bad = @($paths | Where-Object { $_ -match 'bad' -and $_ -match '\.md$' })
        foreach ($b in $bad) { Write-Output ('{0}:3 error MD013/line-length Line length [Expected: 120; Actual: 200]' -f $b) }
        if ($bad.Count -gt 0) { $global:LASTEXITCODE = 1 }
    }
}

try {
    # 400 files whose relative paths are about 70 characters: as absolute paths on one line, far over 8,000.
    $files = [Collections.Generic.List[string]]::new()
    for ($i = 0; $i -lt 400; $i++) {
        $name = if ($i % 97 -eq 5) { 'bad' } else { 'ok' }
        $rel = 'specs/207-batching-fixture/iterations/001/notes/{0}-{1:D4}-lint-batching-file.md' -f $name, $i
        $abs = Join-Path $project $rel
        [IO.Directory]::CreateDirectory((Split-Path -Parent $abs)) | Out-Null
        [IO.File]::WriteAllText($abs, "# Note $i`n", [Text.UTF8Encoding]::new($false))
        $files.Add($abs)
    }
    $expectedBad = @($files | Where-Object { [IO.Path]::GetFileName($_) -match '^bad' }).Count

    Write-Host 'Case 1: many files are linted in batches under 8,000 characters, on relative paths, from the project root'
    $result = Invoke-MarkdownLintAutoFix -MarkdownFiles $files.ToArray() -ProjectRoot $project
    $fixCalls = @($script:Calls | Where-Object { $_.Args -contains '--fix' })
    $checkCalls = @($script:Calls | Where-Object { $_.Args -notcontains '--fix' })
    Assert-True ($fixCalls.Count -ge 2 -and $checkCalls.Count -ge 2) ("each pass runs in more than one batch (fix {0}, check {1})" -f $fixCalls.Count, $checkCalls.Count)
    $longest = (@($script:Calls | ForEach-Object { $_.Line.Length }) | Measure-Object -Maximum).Maximum
    Assert-True ($longest -le 8000) ("every launch's command line is within 8,000 characters (longest {0})" -f $longest)
    $paths = @($fixCalls | ForEach-Object { @($_.Args | Where-Object { $_ -match '\.md$' }) })
    Assert-True (@($paths | Where-Object { [IO.Path]::IsPathRooted($_) }).Count -eq 0) ("the paths are relative to the project root ({0} rooted)" -f @($paths | Where-Object { [IO.Path]::IsPathRooted($_) }).Count)
    Assert-True ($paths.Count -eq 400 -and @($paths | Sort-Object -Unique).Count -eq 400) ("every file is linted exactly once in the fix pass ({0} paths, {1} distinct)" -f $paths.Count, @($paths | Sort-Object -Unique).Count)
    Assert-True (@($script:Calls | Where-Object { [IO.Path]::GetFullPath($_.Location).TrimEnd('\', '/') -ne [IO.Path]::GetFullPath($project).TrimEnd('\', '/') }).Count -eq 0) 'every launch runs from the project root'
    Assert-True (@($result.UnfixableViolations).Count -eq $expectedBad) ("the same findings: every violation from every batch is reported ({0} of {1})" -f @($result.UnfixableViolations).Count, $expectedBad)
    Assert-True ([string](Get-Location).Path -ne $project) 'the caller''s location is given back'

    Write-Host 'Case 2: a launch that cannot start is named with its reason, and does not escape'
    $script:Calls.Clear(); $script:Mode = 'throw'
    $escaped = $null
    try { $failed = Invoke-MarkdownLintAutoFix -MarkdownFiles @($files[0], $files[1]) -ProjectRoot $project } catch { $escaped = $_.Exception.Message }
    Assert-True ($null -eq $escaped) ("the launch failure does not escape the lint step (escaped: {0})" -f $escaped)
    if ($null -eq $escaped) {
        Assert-True ($failed.PSObject.Properties['LaunchFailure'] -and [string]$failed.LaunchFailure -match 'too long') ("the result names the launch failure and its reason (got: {0})" -f $(if ($failed.PSObject.Properties['LaunchFailure']) { $failed.LaunchFailure } else { '(no LaunchFailure)' }))
    }

    Write-Host 'Case 3: the sync''s lint gate reports a launch failure with one step, not a raw error'
    $script:Calls.Clear(); $script:Mode = 'throw'
    function Get-ChangedMarkdownFiles { param([string]$ProjectRoot) return @($files[0], $files[1]) }
    $gateError = $null
    $gateOut = @(try { Invoke-PreBoundaryMarkdownLintGate -ProjectPath $project 3>&1 2>&1 | ForEach-Object { [string]$_ } } catch { $gateError = $_.Exception.Message })
    $gateText = (($gateOut -join "`n") + "`n" + [string]$gateError)
    Assert-True ($gateText -match '(?i)could not start' -and $gateText -match 'too long') ("the gate says the lint step could not start, and why (got: {0})" -f $gateText.Trim())
    Assert-True ($gateText -match '(?i)npx --yes markdownlint-cli --version') ("it gives the one step to check (got: {0})" -f $gateText.Trim())
    Assert-True ($gateText -notmatch 'Win32Exception|at line:|ScriptStackTrace') 'no raw error text reaches the person'

    Write-Host 'Case 4: a single path over the limit is named and not launched, and the rest still run'
    $script:Calls.Clear(); $script:Mode = 'record'
    $huge = Join-Path $project (('x' * 8100) + '.md')
    $mixed = Invoke-MarkdownLintAutoFix -MarkdownFiles @($files[0], $huge, $files[1]) -ProjectRoot $project
    Assert-True ($mixed.PSObject.Properties['OversizedPaths'] -and @($mixed.OversizedPaths).Count -eq 1) ("the result names the one path over the limit ({0})" -f $(if ($mixed.PSObject.Properties['OversizedPaths']) { @($mixed.OversizedPaths).Count } else { 'no OversizedPaths' }))
    Assert-True (@($script:Calls | Where-Object { ($_.Args -join ' ').Length -gt 8000 }).Count -eq 0) 'no launch carried it'
    Assert-True ($script:Calls.Count -le 4) ("it did not loop on it ({0} launches)" -f $script:Calls.Count)
    Assert-True (@($script:Calls | Where-Object { $_.Args -contains '--fix' } | ForEach-Object { @($_.Args | Where-Object { $_ -match '\.md$' }) }).Count -eq 2) 'the other two files were still linted'

    # Round 3 finding-f2ddb1d3c354dc5f (rework on T010). The relative paths went straight after markdownlint's options,
    # so a root file named '--draft.md' was read as an option: the tool stopped with "unknown option" before checking any
    # file of the batch, and the check pass, which only collected file:line diagnostics, read that exit as clean.
    Write-Host 'Case 5: a root file whose name starts with "--" is linted as a file, and so is the rest of its batch'
    $script:Calls.Clear(); $script:Mode = 'record'
    $dash = Join-Path $project '--draft.md'
    $badRoot = Join-Path $project 'bad-readme.md'
    foreach ($f in $dash, $badRoot) { [IO.File]::WriteAllText($f, "# Root`n", [Text.UTF8Encoding]::new($false)) }
    $dashResult = Invoke-MarkdownLintAutoFix -MarkdownFiles @($dash, $badRoot) -ProjectRoot $project
    $rejected = @($script:Calls | Where-Object { $_.Args -contains '--draft.md' -and ($_.Args.IndexOf('--') -lt 0 -or $_.Args.IndexOf('--') -gt $_.Args.IndexOf('--draft.md')) })
    Assert-True ($rejected.Count -eq 0) ("no launch passes '--draft.md' where the tool reads options ({0} of {1} launches do)" -f $rejected.Count, $script:Calls.Count)
    Assert-True (@($dashResult.UnfixableViolations | Where-Object { $_ -match '^bad-readme\.md:3: MD013' }).Count -eq 1) ("the batch is checked: the other file's violation is reported (got: '{0}')" -f (@($dashResult.UnfixableViolations) -join ' | '))
    function Get-ChangedMarkdownFiles { param([string]$ProjectRoot) return @($dash, $badRoot) }
    $dashError = $null
    try { Invoke-PreBoundaryMarkdownLintGate -ProjectPath $project 3>$null 2>$null | Out-Null } catch { $dashError = $_.Exception.Message }
    Assert-True ($null -ne $dashError -and $dashError -match 'bad-readme\.md:3') ("the sync's lint gate does not pass: it stops on the violation (got: {0})" -f $dashError)

    Write-Host 'Case 6: a check that exits nonzero and names no file and line leaves its batch unchecked, and the gate fails'
    $script:Calls.Clear(); $script:Mode = 'option-error'
    $okPair = @($files[0], $files[1])
    $unexplained = Invoke-MarkdownLintAutoFix -MarkdownFiles $okPair -ProjectRoot $project
    $unchecked = @(if ($unexplained.PSObject.Properties['UncheckedBatches']) { @($unexplained.UncheckedBatches) })
    Assert-True ($unchecked.Count -eq 1 -and [int]$unchecked[0].FileCount -eq 2 -and [string]$unchecked[0].Tail -match 'unknown option') ("the result names the unchecked batch, its file count and the tool's last lines (got: {0})" -f $(if ($unchecked.Count -gt 0) { "$($unchecked[0].FileCount) files: $($unchecked[0].Tail)" } else { 'no UncheckedBatches' }))
    function Get-ChangedMarkdownFiles { param([string]$ProjectRoot) return $okPair }
    $script:Calls.Clear()
    $uncheckedError = $null
    $uncheckedOut = @(try { Invoke-PreBoundaryMarkdownLintGate -ProjectPath $project 3>&1 2>&1 | ForEach-Object { [string]$_ } } catch { $uncheckedError = $_.Exception.Message })
    Assert-True ($null -ne $uncheckedError -and $uncheckedError -match '\b2 file' -and $uncheckedError -match 'unknown option') ("the gate fails, naming the batch's file count and the tool's last lines (got: {0})" -f $(if ($uncheckedError) { $uncheckedError } else { $uncheckedOut -join ' | ' }))
    Assert-True ($null -eq $uncheckedError -or $uncheckedError -notmatch '(?i)could not start|unavailable') 'it is not reported as the tool being unavailable'
    $script:Calls.Clear()
    $reportError = $null
    $reportOut = @(try { Invoke-PreBoundaryMarkdownLintGate -ProjectPath $project -ReportOnly 3>&1 2>&1 | ForEach-Object { [string]$_ } } catch { $reportError = $_.Exception.Message })
    Assert-True ($null -eq $reportError -and ($reportOut -join "`n") -match '(?i)not checked' -and ($reportOut -join "`n") -notmatch '(?i)reports nothing') ("the preflight-only mode warns that the files were not checked, and refuses nothing (got: {0})" -f $(if ($reportError) { $reportError } else { $reportOut -join ' | ' }))

    Write-Host 'Case 7: control - the tool unavailable stays a warning'
    $script:Calls.Clear(); $script:Mode = 'unavailable'
    $unavailError = $null
    $unavailOut = @(try { Invoke-PreBoundaryMarkdownLintGate -ProjectPath $project 3>&1 2>&1 | ForEach-Object { [string]$_ } } catch { $unavailError = $_.Exception.Message })
    Assert-True ($null -eq $unavailError -and ($unavailOut -join "`n") -match '(?i)unavailable') ("the gate warns and goes on (got: {0})" -f $(if ($unavailError) { $unavailError } else { $unavailOut -join ' | ' }))

    # CI red on d49caac0b (Specrew CI, pending-verdict-stop-artifact; rework on T010, which exposed it). The lint set
    # took Specrew's own untracked runtime file .specrew/runtime/pending-verdict-stop.md. Before T010 the tool ran from
    # the caller's folder and read that folder's config, which happened to switch MD041 off; launched from the project
    # root, the project's defaults apply, and the tasks sync halted on Specrew's own artifact. The lint step never lints
    # or repairs a machinery path (.specrew/, .specify/, .squad/ as the first path segment); a name that only starts
    # with one of them, such as docs/.specrew-notes.md, is still linted.
    Write-Host 'Case 8: machinery paths never reach the lint step, in the check or the fix pass; look-alike names still do'
    $git8 = Join-Path $work 'git8'
    [IO.Directory]::CreateDirectory($git8) | Out-Null
    foreach ($a in @(@('init', '--quiet', '-b', 'main'), @('config', 'user.email', 'test@example.com'), @('config', 'user.name', 'Test'), @('config', 'core.autocrlf', 'false'))) { $null = & git -C $git8 @a 2>&1 }
    [IO.File]::WriteAllText((Join-Path $git8 'README.md'), "# Readme`n", [Text.UTF8Encoding]::new($false))
    $null = & git -C $git8 add -A 2>&1; $null = & git -C $git8 commit --quiet -m fixture 2>&1
    $machinery = @('.specrew/runtime/pending-verdict-stop.md', '.specify/notes.md', '.squad/decisions.md')
    $product = @('docs/new.md', 'docs/.specrew-notes.md', '.specrewish.md')
    foreach ($rel in $machinery + $product) {
        $p = Join-Path $git8 $rel
        [IO.Directory]::CreateDirectory((Split-Path -Parent $p)) | Out-Null
        [IO.File]::WriteAllText($p, "#Fixable $rel`n", [Text.UTF8Encoding]::new($false))
    }
    $runtimeHashBefore = (Get-FileHash -LiteralPath (Join-Path $git8 $machinery[0]) -Algorithm SHA256).Hash
    # The real Get-ChangedMarkdownFiles, in a child scope: the cases above replaced it with stand-ins in this one.
    $listed = @(& {
            . (Join-Path $repoRoot 'scripts/internal/sync-boundary-state.ps1')
            @(Get-ChangedMarkdownFiles -ProjectRoot $git8) | ForEach-Object { [IO.Path]::GetRelativePath($git8, [string]$_).Replace('\', '/') }
        })
    Assert-True (@($listed | Where-Object { $_ -in $machinery }).Count -eq 0) ("the changed-Markdown set holds no machinery path (got: {0})" -f ($listed -join ', '))
    Assert-True (@($product | Where-Object { $_ -notin $listed }).Count -eq 0) ("it still holds the product files, look-alike names included (got: {0})" -f ($listed -join ', '))
    $script:Calls.Clear(); $script:Mode = 'fixing'
    $gate8 = [pscustomobject]@{ Error = $null }
    $null = & {
        . (Join-Path $repoRoot 'scripts/internal/sync-boundary-state.ps1')
        try { Invoke-PreBoundaryMarkdownLintGate -ProjectPath $git8 3>$null 2>$null | Out-Null } catch { $gate8.Error = $_.Exception.Message }
    }
    $gate8Error = $gate8.Error
    $launched = @($script:Calls | ForEach-Object { @($_.Args | Where-Object { $_ -match '\.md$' }) })
    Assert-True (@($launched | Where-Object { $_ -in $machinery }).Count -eq 0 -and @($product | Where-Object { $_ -notin $launched }).Count -eq 0) ("no launch, fix or check, receives a machinery path, and the product files are launched (launched: {0}; gate: {1})" -f ($launched -join ', '), $gate8Error)
    Assert-True ((Get-FileHash -LiteralPath (Join-Path $git8 $machinery[0]) -Algorithm SHA256).Hash -eq $runtimeHashBefore) 'the untracked runtime file is not rewritten by --fix'
    Assert-True ([IO.File]::ReadAllText((Join-Path $git8 'docs/new.md')) -match '^# Fixable') 'the stand-in did repair a product file (fixture sanity)'

    # Round 4 finding-47ea153bdf4733aa (rework on T010, which introduced the batches). The third finding of one shape in
    # this function: an early return dropped what earlier batches had already found (round 2: repairs; round 3:
    # unexplained exits; round 4: violations). A check launch that could not start after an earlier batch reported a
    # violation returned without the violations, and the gate returned on the launch failure with a warning before looking
    # at anything already established, so the sync went on past a known violation. Every return of the lint step now
    # carries every field gathered so far, and the gate refuses on established failures (violations, unchecked batches)
    # before any warning-only path (a launch that could not start, the tool unavailable), naming both.
    $badFirst = 'bad-0005-lint-batching-file\.md:3: MD013'
    function Get-ChangedMarkdownFiles { param([string]$ProjectRoot) return $files.ToArray() }
    function Invoke-StagedGate {
        param([string[]]$Stages, [switch]$ReportOnly)
        $script:Calls.Clear(); $script:Mode = 'staged'; $script:Stages = $Stages; $script:CheckCalls = 0
        $outcome = [pscustomobject]@{ Error = $null; Text = '' }
        $out = @(try { Invoke-PreBoundaryMarkdownLintGate -ProjectPath $project -ReportOnly:$ReportOnly 3>&1 2>&1 | ForEach-Object { [string]$_ } } catch { $outcome.Error = $_.Exception.Message })
        $outcome.Text = (($out -join "`n") + "`n" + [string]$outcome.Error)
        return $outcome
    }
    function Invoke-StagedStep {
        param([string[]]$Stages, [switch]$CheckOnly)
        $script:Calls.Clear(); $script:Mode = 'staged'; $script:Stages = $Stages; $script:CheckCalls = 0
        return Invoke-MarkdownLintAutoFix -MarkdownFiles $files.ToArray() -ProjectRoot $project -CheckOnly:$CheckOnly
    }

    Write-Host 'Case 9: check batch 1 reports a violation and batch 2 cannot start (the reviewer''s scenario)'
    $step9 = Invoke-StagedStep @('record', 'throw')
    $firstCheck = @($script:Calls | Where-Object { $_.Args -notcontains '--fix' } | Select-Object -First 1)
    Assert-True ($script:CheckCalls -eq 2 -and @($firstCheck[0].Args | Where-Object { $_ -match '^specs/.+/bad-0005-' }).Count -eq 1) ("fixture: two check launches, and the first carried bad-0005 ({0} check launches)" -f $script:CheckCalls)
    Assert-True (@($step9.UnfixableViolations | Where-Object { $_ -match $badFirst }).Count -eq 1) ("the lint step's result keeps batch 1's violation (got: '{0}')" -f (@($step9.UnfixableViolations) -join ' | '))
    Assert-True ([string]$step9.LaunchFailure -match 'cannot find the file') ("and names the later launch failure (got: {0})" -f $step9.LaunchFailure)
    $gate9 = Invoke-StagedGate @('record', 'throw')
    Assert-True ($null -ne $gate9.Error -and $gate9.Error -match $badFirst) ("the gate halts and names the violation (got: {0})" -f $gate9.Text.Trim())
    Assert-True ($null -ne $gate9.Error -and $gate9.Error -match '(?i)could not start' -and $gate9.Error -match '(?i)not checked') ("its message says a later batch could not start, so files were not checked (got: {0})" -f $gate9.Error)
    $report9 = Invoke-StagedGate @('record', 'throw') -ReportOnly
    Assert-True ($null -eq $report9.Error -and $report9.Text -match $badFirst -and $report9.Text -match '(?i)could not start') ("the preflight-only mode refuses nothing and warns of both, the violation and the launch failure (got: {0})" -f $report9.Text.Trim())

    Write-Host 'Case 10: check batch 1 reports a violation and batch 2 reports the tool unavailable (ENOENT)'
    $step10 = Invoke-StagedStep @('record', 'unavailable')
    Assert-True ($script:CheckCalls -ge 2) ("fixture: the second check launch reported ENOENT ({0} check launches)" -f $script:CheckCalls)
    Assert-True (@($step10.UnfixableViolations | Where-Object { $_ -match $badFirst }).Count -eq 1 -and [bool]$step10.MarkdownLintUnavailable) ("the lint step's result keeps batch 1's violation and says the tool became unavailable (violations: '{0}'; unavailable: {1})" -f (@($step10.UnfixableViolations) -join ' | '), $step10.MarkdownLintUnavailable)
    $gate10 = Invoke-StagedGate @('record', 'unavailable')
    Assert-True ($null -ne $gate10.Error -and $gate10.Error -match $badFirst -and $gate10.Error -match '(?i)unavailable' -and $gate10.Error -match '(?i)not checked') ("the gate halts, naming the violation and that later files were not checked (got: {0})" -f $gate10.Text.Trim())
    $report10 = Invoke-StagedGate @('record', 'unavailable') -ReportOnly
    Assert-True ($null -eq $report10.Error -and $report10.Text -match $badFirst -and $report10.Text -notmatch '(?i)nothing was checked') ("the preflight-only mode warns of the violation and does not say nothing was checked (got: {0})" -f $report10.Text.Trim())

    Write-Host 'Case 11: check batch 1 is unchecked (an unexplained exit) and later batches report violations'
    $step11 = Invoke-StagedStep @('option-error', 'record')
    Assert-True (@($step11.UncheckedBatches).Count -eq 1 -and @($step11.UnfixableViolations).Count -gt 0) ("fixture: one unchecked batch and later violations ({0} unchecked, {1} violations)" -f @($step11.UncheckedBatches).Count, @($step11.UnfixableViolations).Count)
    $gate11 = Invoke-StagedGate @('option-error', 'record')
    Assert-True ($null -ne $gate11.Error -and $gate11.Error -match 'MD013' -and $gate11.Error -match '(?i)not checked' -and $gate11.Error -match 'unknown option') ("the gate halts and names both, the violations and the unchecked batch (got: {0})" -f $gate11.Text.Trim())

    Write-Host 'Case 12: check batch 1 is unchecked and batch 2 cannot start'
    $step12 = Invoke-StagedStep @('option-error', 'throw')
    Assert-True (@($step12.UncheckedBatches).Count -eq 1 -and -not [string]::IsNullOrWhiteSpace([string]$step12.LaunchFailure)) ("fixture: one unchecked batch, then a launch failure ({0} unchecked; {1})" -f @($step12.UncheckedBatches).Count, $step12.LaunchFailure)
    $gate12 = Invoke-StagedGate @('option-error', 'throw')
    Assert-True ($null -ne $gate12.Error -and $gate12.Error -match 'unknown option' -and $gate12.Error -match '(?i)could not start') ("the gate halts on the unchecked batch and names the launch failure (got: {0})" -f $gate12.Text.Trim())
    $report12 = Invoke-StagedGate @('option-error', 'throw') -ReportOnly
    Assert-True ($null -eq $report12.Error -and $report12.Text -match '(?i)not checked' -and $report12.Text -match '(?i)could not start') ("the preflight-only mode refuses nothing and warns of both (got: {0})" -f $report12.Text.Trim())

    Write-Host 'Case 13: control - a check pass that finds the tool unavailable with nothing established stays a warning'
    $gate13 = Invoke-StagedGate @('unavailable')
    Assert-True ($script:CheckCalls -ge 1 -and @($script:Calls | Where-Object { $_.Args -contains '--fix' }).Count -ge 2) ("fixture: the fix pass ran and the first check launch reported ENOENT ({0} check launches)" -f $script:CheckCalls)
    Assert-True ($null -eq $gate13.Error -and $gate13.Text -match '(?i)unavailable') ("the gate warns and goes on (got: {0})" -f $gate13.Text.Trim())
    Assert-True ($script:CheckCalls -eq 1) ("the lint step stops at the unavailable launch ({0} check launches)" -f $script:CheckCalls)
    $report13 = Invoke-StagedGate @('unavailable') -ReportOnly
    Assert-True ($null -eq $report13.Error -and $report13.Text -match '(?i)unavailable') ("the preflight-only mode warns and goes on (got: {0})" -f $report13.Text.Trim())

    Write-Host 'Case 14: the last check batch cannot start after three batches reported violations'
    $step14 = Invoke-StagedStep @('record', 'record', 'record', 'throw')
    Assert-True ($script:CheckCalls -eq 4) ("fixture: four check launches, the fourth could not start ({0})" -f $script:CheckCalls)
    Assert-True (@($step14.UnfixableViolations).Count -ge 3 -and -not [string]::IsNullOrWhiteSpace([string]$step14.LaunchFailure)) ("the result keeps the three batches' violations and the launch failure ({0} violations; {1})" -f @($step14.UnfixableViolations).Count, $step14.LaunchFailure)
    $gate14 = Invoke-StagedGate @('record', 'record', 'record', 'throw')
    Assert-True ($null -ne $gate14.Error -and $gate14.Error -match 'MD013' -and $gate14.Error -match '(?i)could not start') ("the gate halts on their violations and names the launch failure (got: {0})" -f $gate14.Text.Trim())

    Write-Host 'Case 15: control - a check launch that cannot start with nothing established stays a warning'
    $gate15 = Invoke-StagedGate @('throw')
    Assert-True ($script:CheckCalls -eq 1) ("fixture: the first check launch could not start ({0})" -f $script:CheckCalls)
    Assert-True ($null -eq $gate15.Error -and $gate15.Text -match '(?i)could not start') ("the gate warns and goes on (got: {0})" -f $gate15.Text.Trim())

    # Round 5 finding-1131cf538678c533 (rework on T010). The fix pass read ENOENT, "command not found", "is not
    # recognized" or "cannot find" ANYWHERE in its output as the tool being unavailable, and returned before the check
    # pass; the check pass had its own, narrower rule. markdownlint --fix prints the diagnostics it could not repair, each
    # naming its file, so a changed docs/ENOENT.md with an unfixable MD001 made the step report the tool unavailable with
    # no violation, and the gate warned and let the sync through. One rule now decides "unavailable" for both passes:
    # npm's or the shell's own words only, never when the output names a Markdown file and line.
    $script:GateFiles = @()
    function Get-ChangedMarkdownFiles { param([string]$ProjectRoot) return $script:GateFiles }
    function Set-ScriptedLaunch {
        param([string]$FixText, [int]$FixExit, [string]$CheckText, [int]$CheckExit)
        $script:Calls.Clear(); $script:Mode = 'scripted'; $script:CheckCalls = 0
        $script:FixText = $FixText; $script:FixExit = $FixExit; $script:CheckText = $CheckText; $script:CheckExit = $CheckExit
    }
    function Invoke-ScriptedGate {
        param([string[]]$Files, [string]$FixText, [int]$FixExit, [string]$CheckText, [int]$CheckExit)
        Set-ScriptedLaunch -FixText $FixText -FixExit $FixExit -CheckText $CheckText -CheckExit $CheckExit
        $script:GateFiles = $Files
        $outcome = [pscustomobject]@{ Error = $null; Text = '' }
        $out = @(try { Invoke-PreBoundaryMarkdownLintGate -ProjectPath $project 3>&1 2>&1 | ForEach-Object { [string]$_ } } catch { $outcome.Error = $_.Exception.Message })
        $outcome.Text = (($out -join "`n") + "`n" + [string]$outcome.Error)
        return $outcome
    }
    $wordNames = @('ENOENT.md', 'command not found.md', 'is not recognized as.md', 'cannot find.md')
    foreach ($wordName in $wordNames) {
        $wordPath = Join-Path $project ('docs/' + $wordName)
        [IO.Directory]::CreateDirectory((Split-Path -Parent $wordPath)) | Out-Null
        [IO.File]::WriteAllText($wordPath, "# Title`n`n### Jumped a level`n", [Text.UTF8Encoding]::new($false))
    }

    Write-Host 'Case 16: the fix pass''s unfixable diagnostics name files whose names hold the "unavailable" words'
    foreach ($wordName in $wordNames) {
        $wordPath = Join-Path $project ('docs/' + $wordName)
        $wordFinding = '^' + [regex]::Escape('docs/' + $wordName) + ':3: MD001/heading-increment$'
        Set-ScriptedLaunch -FixText '<md001>' -FixExit 1 -CheckText '<md001>' -CheckExit 1
        $step16 = Invoke-MarkdownLintAutoFix -MarkdownFiles @($wordPath) -ProjectRoot $project
        Assert-True (-not [bool]$step16.MarkdownLintUnavailable -and $script:CheckCalls -eq 1) ("'{0}': the lint step does not read the diagnostic as the tool unavailable, and runs the check pass (unavailable: {1}; {2} check launches)" -f $wordName, $step16.MarkdownLintUnavailable, $script:CheckCalls)
        Assert-True (@($step16.UnfixableViolations | Where-Object { $_ -match $wordFinding }).Count -eq 1) ("'{0}': the MD001 comes back as an unfixable violation (got: '{1}')" -f $wordName, (@($step16.UnfixableViolations) -join ' | '))
        $gate16 = Invoke-ScriptedGate -Files @($wordPath) -FixText '<md001>' -FixExit 1 -CheckText '<md001>' -CheckExit 1
        Assert-True ($null -ne $gate16.Error -and $gate16.Error -match [regex]::Escape('docs/' + $wordName + ':3: MD001')) ("'{0}': the gate halts and names the violation (got: {1})" -f $wordName, $gate16.Text.Trim())
    }
    Set-ScriptedLaunch -FixText '<md001>' -FixExit 1 -CheckText '<md001>' -CheckExit 1
    $all16 = Invoke-MarkdownLintAutoFix -MarkdownFiles @($wordNames | ForEach-Object { Join-Path $project ('docs/' + $_) }) -ProjectRoot $project
    Assert-True (-not [bool]$all16.MarkdownLintUnavailable -and @($all16.UnfixableViolations).Count -eq 4) ("all four in one batch: four violations, not the tool unavailable ({0} violations; unavailable: {1})" -f @($all16.UnfixableViolations).Count, $all16.MarkdownLintUnavailable)

    Write-Host 'Case 16b: the tool''s own errors in the fix pass (a file it cannot open, a module it cannot find) are not the tool unavailable'
    $okOne = @($files[0])
    foreach ($toolError in @("Error: ENOENT: no such file or directory, open 'docs/gone.md'", "Error: Cannot find module 'markdownlint-rule-missing'")) {
        Set-ScriptedLaunch -FixText $toolError -FixExit 1 -CheckText $toolError -CheckExit 1
        $step16b = Invoke-MarkdownLintAutoFix -MarkdownFiles $okOne -ProjectRoot $project
        Assert-True (-not [bool]$step16b.MarkdownLintUnavailable -and $script:CheckCalls -eq 1 -and @($step16b.UncheckedBatches).Count -eq 1) ("'{0}': the check pass runs and the batch is unchecked, not the tool unavailable (unavailable: {1}; {2} check launches; {3} unchecked)" -f $toolError, $step16b.MarkdownLintUnavailable, $script:CheckCalls, @($step16b.UncheckedBatches).Count)
        $gate16b = Invoke-ScriptedGate -Files $okOne -FixText $toolError -FixExit 1 -CheckText $toolError -CheckExit 1
        Assert-True ($null -ne $gate16b.Error -and $gate16b.Error -match '(?i)not checked') ("'{0}': the gate halts on the unchecked batch (got: {1})" -f $toolError, $gate16b.Text.Trim())
    }

    Write-Host 'Case 17: control - npm''s and the shell''s own "unavailable" words are the tool unavailable, in both passes'
    foreach ($launchWords in @('npm ERR! code ENOENT', 'npm error code ENOENT', 'bash: npx: command not found', "'npx' is not recognized as an internal or external command,")) {
        Set-ScriptedLaunch -FixText $launchWords -FixExit 1 -CheckText '' -CheckExit 0
        $fix17 = Invoke-MarkdownLintAutoFix -MarkdownFiles $okOne -ProjectRoot $project
        Assert-True ([bool]$fix17.MarkdownLintUnavailable -and $script:CheckCalls -eq 0) ("fix pass, '{0}': the tool unavailable, and the step stops there (unavailable: {1}; {2} check launches)" -f $launchWords, $fix17.MarkdownLintUnavailable, $script:CheckCalls)
        Set-ScriptedLaunch -FixText '' -FixExit 0 -CheckText $launchWords -CheckExit 1
        $check17 = Invoke-MarkdownLintAutoFix -MarkdownFiles $okOne -ProjectRoot $project -CheckOnly
        Assert-True ([bool]$check17.MarkdownLintUnavailable -and @($check17.UncheckedBatches).Count -eq 0) ("check pass, '{0}': the tool unavailable, not an unchecked batch (unavailable: {1}; {2} unchecked)" -f $launchWords, $check17.MarkdownLintUnavailable, @($check17.UncheckedBatches).Count)
        $gate17 = Invoke-ScriptedGate -Files $okOne -FixText $launchWords -FixExit 1 -CheckText '' -CheckExit 0
        Assert-True ($null -eq $gate17.Error -and $gate17.Text -match '(?i)unavailable') ("gate, '{0}': it warns and goes on (got: {1})" -f $launchWords, $gate17.Text.Trim())
    }

    # Round 5 finding-45e3fe48fba68bc6 (rework on T010). Get-ChangedMarkdownFiles read `git diff --name-only` and
    # `git ls-files` as ordinary lines and trimmed them: with core.quotePath=true git C-quotes a name with non-ASCII bytes,
    # a tab or a double quote ("docs/na\303\257ve.md"), Test-Path missed that spelling, and the file was silently not
    # linted; the trim lost a name's leading space. Both reads now go through the shared NUL reader. This runs the REAL
    # collector (in a child scope, as Case 8 does), nothing stubbed, in scratch repositories with core.quotePath=true:
    # one with a base ref (the diff branch) and one without (the fallback branch). A tab or a double quote cannot be in a
    # Windows file name; those two names are made and checked where the platform allows them.
    function New-QuotePathRepo {
        param([string]$Name)
        $repo = Join-Path $work $Name
        [IO.Directory]::CreateDirectory($repo) | Out-Null
        foreach ($a in @(@('init', '--quiet', '-b', 'main'), @('config', 'user.email', 'test@example.com'), @('config', 'user.name', 'Test'), @('config', 'core.autocrlf', 'false'), @('config', 'core.quotePath', 'true'))) { $null = & git -C $repo @a 2>&1 }
        return $repo
    }
    function Write-FixtureFile {
        param([string]$Repo, [string]$Relative)
        $p = Join-Path $Repo $Relative
        [IO.Directory]::CreateDirectory((Split-Path -Parent $p)) | Out-Null
        [IO.File]::WriteAllText($p, "# Title`n`n### Jumped a level`n", [Text.UTF8Encoding]::new($false))
    }
    function Get-RealCollectorList {
        param([string]$Repo, [AllowEmptyString()][string]$BaseRef)
        $saved = @{ Scope = $env:SPECREW_SCOPE_BASE_REF; Github = $env:GITHUB_BASE_REF }
        try {
            $env:SPECREW_SCOPE_BASE_REF = $BaseRef; $env:GITHUB_BASE_REF = ''
            return @(& {
                    . (Join-Path $repoRoot 'scripts/internal/sync-boundary-state.ps1')
                    @(Get-ChangedMarkdownFiles -ProjectRoot $Repo) | ForEach-Object { [IO.Path]::GetRelativePath($Repo, [string]$_).Replace('\', '/') }
                })
        }
        finally { $env:SPECREW_SCOPE_BASE_REF = $saved.Scope; $env:GITHUB_BASE_REF = $saved.Github }
    }
    $unusual = @(('docs/na' + [char]0x00EF + 've.md'), ' leading space.md', 'docs/trailing space .md')
    if (-not $IsWindows) { $unusual += @("docs/tab`tname.md", 'docs/quote"name.md') }

    Write-Host 'Case 18: the diff branch lists every changed Markdown file under core.quotePath=true, a rename by its new name'
    $repo18 = New-QuotePathRepo 'git18'
    Write-FixtureFile $repo18 'README.md'; Write-FixtureFile $repo18 'docs/old-name.md'
    $null = & git -C $repo18 add -A 2>&1; $null = & git -C $repo18 commit --quiet -m base 2>&1
    $base18 = [string](& git -C $repo18 rev-parse HEAD)
    foreach ($rel in $unusual) { Write-FixtureFile $repo18 $rel }
    $renamed = 'docs/renamed-caf' + [char]0x00E9 + '.md'
    $null = & git -C $repo18 mv 'docs/old-name.md' $renamed 2>&1
    $null = & git -C $repo18 add -A 2>&1; $null = & git -C $repo18 commit --quiet -m change 2>&1
    $quoted18 = @(& git -C $repo18 diff --name-only "$base18...HEAD" -- '*.md' 2>$null)
    Assert-True (@($quoted18 | Where-Object { $_ -match '^"' }).Count -ge 1 -and @(& git -C $repo18 status --porcelain).Count -eq 0) ("fixture: git quotes at least one name in its line output, and the tree is committed (quoted: {0})" -f (@($quoted18 | Where-Object { $_ -match '^"' }) -join ', '))
    $listed18 = Get-RealCollectorList -Repo $repo18 -BaseRef $base18
    foreach ($rel in $unusual + @($renamed)) {
        Assert-True ($rel -in $listed18) ("diff branch: '{0}' is listed (got: {1})" -f ($rel -replace "`t", '<TAB>'), (($listed18 | ForEach-Object { $_ -replace "`t", '<TAB>' }) -join ' | '))
    }
    Assert-True ('docs/old-name.md' -notin $listed18 -and 'README.md' -notin $listed18) ("diff branch: the rename's old name and the unchanged file are not listed (got: {0})" -f ($listed18 -join ' | '))
    $script:Calls.Clear(); $script:Mode = 'record'
    $saved18 = $env:SPECREW_SCOPE_BASE_REF
    try {
        $env:SPECREW_SCOPE_BASE_REF = $base18
        $null = & {
            . (Join-Path $repoRoot 'scripts/internal/sync-boundary-state.ps1')
            try { Invoke-PreBoundaryMarkdownLintGate -ProjectPath $repo18 3>$null 2>$null | Out-Null } catch { }
        }
    }
    finally { $env:SPECREW_SCOPE_BASE_REF = $saved18 }
    $launched18 = @($script:Calls | Where-Object { $_.Args -notcontains '--fix' } | ForEach-Object { @($_.Args | Where-Object { $_ -match '\.md$' }) })
    Assert-True (@(($unusual + @($renamed)) | Where-Object { $_ -notin $launched18 }).Count -eq 0) ("the sync's lint gate launches the check on every one of them (launched: {0})" -f (($launched18 | ForEach-Object { $_ -replace "`t", '<TAB>' }) -join ' | '))

    Write-Host 'Case 19: the fallback branch (no base ref) lists untracked and modified Markdown files under core.quotePath=true'
    $repo19 = New-QuotePathRepo 'git19'
    $modified19 = 'docs/caf' + [char]0x00E9 + '.md'
    Write-FixtureFile $repo19 'README.md'; Write-FixtureFile $repo19 $modified19
    $null = & git -C $repo19 add -A 2>&1; $null = & git -C $repo19 commit --quiet -m base 2>&1
    foreach ($rel in $unusual) { Write-FixtureFile $repo19 $rel }
    [IO.File]::AppendAllText((Join-Path $repo19 $modified19), "`nMore.`n", [Text.UTF8Encoding]::new($false))
    $listed19 = Get-RealCollectorList -Repo $repo19 -BaseRef ''
    foreach ($rel in $unusual + @($modified19)) {
        Assert-True ($rel -in $listed19) ("fallback branch: '{0}' is listed (got: {1})" -f ($rel -replace "`t", '<TAB>'), (($listed19 | ForEach-Object { $_ -replace "`t", '<TAB>' }) -join ' | '))
    }
    Assert-True ('README.md' -notin $listed19) ("fallback branch: the unchanged file is not listed (got: {0})" -f ($listed19 -join ' | '))
    $script:Mode = 'record'
}
finally {
    Remove-Item Function:\npx -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($script:Failures.Count -gt 0) {
    Write-Host ("lint gate batching: {0} of {1} assertions failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
    exit 1
}
Write-Host ("lint gate batching: all {0} assertions pass" -f $script:AssertionCount) -ForegroundColor Green
exit 0
