# specrew-test-home: not-a-writer - reads workflow files as text and runs the issue script on files in a temp folder with a recorder in place of gh; runs no Specrew entry point
# The nightly census and its tracking issue (devops/ci-speed Plan A; the maintainer's "1. yes" of 17 Dec 2026).
#   - A failed night opens an issue and there is never a second open one; a green night closes it.
#   - A night without a verdict counts as a failed night.
#   - The release gate and the nightly run one definition of the census, and the gate cannot be skipped.
# No real gh call is made: every call goes to a recorder that keeps the open issues as GitHub would.
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$script:Failures = 0
function Assert-True {
    param([bool]$Condition, [string]$Message)
    if ($Condition) { Write-Host "PASS: $Message" -ForegroundColor Green; return }
    $script:Failures++
    Write-Host "FAIL: $Message" -ForegroundColor Red
}

$notifier = Join-Path $repoRoot '.github/scripts/nightly-census-issue.ps1'
$work = Join-Path ([IO.Path]::GetTempPath()) ('nightly-census-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
$utf8 = [Text.UTF8Encoding]::new($false)
$commit = '0123456789abcdef0123456789abcdef01234567'

# A night's artifacts as download-artifact leaves them. $Failed maps a shard to its failed files; $Missing names shards
# that never wrote their timing record.
function New-Night {
    param([hashtable]$Failed = @{}, [int[]]$Missing = @())
    $root = Join-Path $work ([guid]::NewGuid().ToString('N').Substring(0, 8))
    $null = New-Item -ItemType Directory -Path $root -Force
    foreach ($shard in 1..4) {
        if ($shard -notin $Missing) {
            $null = New-Item -ItemType Directory -Path (Join-Path $root "full-test-census-timings-shard-$shard")
            [IO.File]::WriteAllText((Join-Path $root "full-test-census-timings-shard-$shard/specrew-full-sweep-timings.json"), '{}', $utf8)
        }
        if ($Failed.ContainsKey($shard)) {
            $null = New-Item -ItemType Directory -Path (Join-Path $root "full-test-census-failures-shard-$shard")
            $entries = @(foreach ($file in @($Failed[$shard])) { [ordered]@{ path = $file[0]; status = $file[1]; exit_code = 1; output = 'C:\Users\someone\secret' } })
            [IO.File]::WriteAllText((Join-Path $root "full-test-census-failures-shard-$shard/specrew-full-sweep-failures.json"), (ConvertTo-Json -InputObject $entries -Depth 4), $utf8)
        }
    }
    return $root
}

function New-GitHub {
    $state = @{ Open = [Collections.Generic.List[object]]::new(); Writes = [Collections.Generic.List[object]]::new(); Next = 7 }
    $gh = {
        param([string[]]$GhArgs)
        $at = { param($Name) $i = [array]::IndexOf($GhArgs, $Name); if ($i -ge 0) { $GhArgs[$i + 1] } }
        if ($GhArgs[0] -eq 'issue' -and $GhArgs[1] -eq 'list') { return (ConvertTo-Json -InputObject @($state.Open) -Compress) }
        $state.Writes.Add([pscustomobject]@{ Verb = ($GhArgs[0..1] -join ' '); Body = [string](& $at '--body'); Comment = [string](& $at '--comment'); Label = [string](& $at '--label') })
        switch ($GhArgs[0..1] -join ' ') {
            'issue create' { $state.Open.Add([pscustomobject]@{ number = $state.Next; body = (& $at '--body') }); $state.Next++ }
            'issue edit' { ($state.Open | Where-Object { $_.number -eq [int]$GhArgs[2] }).body = (& $at '--body') }
            'issue close' { $null = $state.Open.RemoveAll({ param($x) $x.number -eq [int]$GhArgs[2] }) }
        }
        return ''
    }.GetNewClosure()
    return [pscustomobject]@{ State = $state; Gh = $gh }
}

function Invoke-Night {
    param($GitHub, [string]$Result, [string]$Root = '', [string]$Branch = 'main', [string]$Commit = $commit, [string]$RunId = '4242')
    $GitHub.State.Writes.Clear()
    return [string](& $notifier -CensusResult $Result -ArtifactRoot $Root -Branch $Branch -Commit $Commit -RunId $RunId -Gh $GitHub.Gh)
}

try {
    $null = New-Item -ItemType Directory -Path $work -Force
    $hasNotifier = Test-Path -LiteralPath $notifier -PathType Leaf
    Assert-True $hasNotifier 'the issue script exists'
    if ($hasNotifier) {
        $redNight = New-Night -Failed @{ 3 = , @('tests\unit\b.Tests.ps1', 'failed'); 2 = , @('tests/integration/a.ps1', 'timeout') }
        $github = New-GitHub
        $action = Invoke-Night $github 'failure' $redNight
        $created = @($github.State.Writes | Where-Object { $_.Verb -eq 'issue create' })
        Assert-True ($action -ceq 'opened' -and $created.Count -eq 1 -and $created[0].Label -ceq 'nightly-census' -and $github.State.Open.Count -eq 1) 'a failed night opens one issue with the nightly-census label'
        Assert-True ($created[0].Body -match '\| tests/unit/b\.Tests\.ps1 \| failed \|' -and $created[0].Body -match '\| tests/integration/a\.ps1 \| timeout \|' -and $created[0].Body -match '4242' -and $created[0].Body -match 'branch main, commit 0123456789ab\.') 'it names the failed files, the run, the branch and the commit'
        Assert-True ($created[0].Body -notmatch 'someone|secret|Users') 'it carries no output of a test'

        $action = Invoke-Night $github 'failure' $redNight -RunId '4243'
        Assert-True ($action -ceq 'none' -and $github.State.Writes.Count -eq 0) 'the next night with the same failures writes nothing'
        $action = Invoke-Night $github 'failure' (New-Night -Failed @{ 1 = , @('tests/unit/c.tests.ps1', 'failed') }) -RunId '4244'
        Assert-True ($action -ceq 'commented' -and $github.State.Open.Count -eq 1 -and @($github.State.Writes | Where-Object { $_.Verb -eq 'issue create' }).Count -eq 0 -and $github.State.Open[0].body -match 'c\.tests\.ps1' -and $github.State.Open[0].body -notmatch 'b\.Tests\.ps1') 'a night with other failures updates the open issue and opens no second one'
        $action = Invoke-Night $github 'failure' (New-Night -Failed @{ 1 = , @('tests/unit/c.tests.ps1', 'failed') }) -Branch '207-fixes'
        Assert-True ($action -ceq 'commented' -and $github.State.Open.Count -eq 1 -and $github.State.Open[0].body -match 'branch 207-fixes') 'the same failure on another branch updates it too'
        $action = Invoke-Night $github 'success' (New-Night) -RunId '4245'
        Assert-True ($action -ceq 'closed' -and $github.State.Open.Count -eq 0 -and $github.State.Writes[0].Comment -match '4245') 'a green night closes it and names the run'
        $action = Invoke-Night $github 'success' (New-Night)
        Assert-True ($action -ceq 'none' -and $github.State.Writes.Count -eq 0) 'a green night with no open issue writes nothing'

        # A night without a verdict.
        $github = New-GitHub
        $action = Invoke-Night $github 'failure' (New-Night -Missing 2, 4)
        Assert-True ($action -ceq 'opened' -and $github.State.Open[0].body -match '\| shard 2 of 4 \| did not finish \|' -and $github.State.Open[0].body -match '\| shard 4 of 4 \| did not finish \|' -and $github.State.Open[0].body -notmatch 'shard [13] of') 'a shard that did not finish is named'
        foreach ($result in 'cancelled', 'skipped', '') {
            $github = New-GitHub
            $action = Invoke-Night $github $result (Join-Path $work 'nothing-was-downloaded') -Branch '' -Commit ''
            Assert-True ($action -ceq 'opened' -and $github.State.Open[0].body -match 'shard 1 of 4 \| did not finish') ("a census that ended as '{0}' is a failed night, not a silent one" -f $result)
        }
        $github = New-GitHub
        $action = Invoke-Night $github 'failure' (New-Night)
        Assert-True ($action -ceq 'opened' -and $github.State.Open[0].body -match '\| the census \| failure, with no failed file recorded \|') 'a red census with no failed file still opens the issue and says so'
        $broken = New-Night
        $null = New-Item -ItemType Directory -Path (Join-Path $broken 'full-test-census-failures-shard-1')
        [IO.File]::WriteAllText((Join-Path $broken 'full-test-census-failures-shard-1/specrew-full-sweep-failures.json'), '[{"path": "tes', $utf8)
        $github = New-GitHub
        $action = Invoke-Night $github 'failure' $broken
        Assert-True ($action -ceq 'opened' -and $github.State.Open[0].body -match 'shard 1 of 4 \| its failures file cannot be read') 'a cut-off failures file still opens the issue'

        # The repository is public.
        $github = New-GitHub
        $leaky = New-Night -Failed @{ 1 = @(@('C:\Users\someone\repo\tests\unit\x.tests.ps1', 'failed'), @("tests/unit/x.ps1 |`n@someone", 'failed'), @('tests/unit/y.tests.ps1', 'FAILED on host-17')) }
        $null = Invoke-Night $github 'failure' $leaky -Branch 'x; @someone' -Commit 'HEAD' -RunId '42 host-17'
        Assert-True ($github.State.Open[0].body -notmatch 'someone|host-17|Users' -and $github.State.Open[0].body -match 'unrecognized') 'a path, branch, commit, run id or status of another form never reaches the issue'

        # gh failing is an error of the job, never a quiet night.
        $threw = $false
        try { $null = & $notifier -CensusResult 'failure' -ArtifactRoot $redNight -Branch main -Commit $commit -RunId 1 -Gh { throw 'gh failed' } } catch { $threw = $true }
        Assert-True $threw 'a failing gh call fails the step'
    }

    # THE WORKFLOWS.
    $workflows = Join-Path $repoRoot '.github/workflows'
    $read = { param($Name) $path = Join-Path $workflows $Name; if (Test-Path -LiteralPath $path) { ([IO.File]::ReadAllLines($path) | Where-Object { $_ -notmatch '^\s*#' }) -join "`n" } else { '' } }
    $census = & $read 'release-census.yml'; $publish = & $read 'publish-module.yml'; $nightly = & $read 'specrew-nightly-census.yml'
    $runners = @(Get-ChildItem -LiteralPath $workflows -File | Where-Object { (& $read $_.Name) -match 'full-powershell-test-sweep\.ps1' } | ForEach-Object { $_.Name })
    Assert-True (($runners -join ',') -ceq 'release-census.yml') ('one workflow file runs the census sweep (found: {0})' -f ($runners -join ','))
    Assert-True ($census -match '(?m)^  workflow_call:' -and $census -notmatch '(?m)^  (push|schedule|workflow_dispatch|pull_request):' -and $census -match "(?m)^permissions:\n  contents: read$" -and $census -match 'ref: \$\{\{ inputs\.commit \}\}') 'it is called by other workflows only, reads only, and checks out the commit it is given'
    $publishJob = [regex]::Match($publish, '(?ms)^  full-test-census:\n(.*?)(?=^  [a-z-]+:\n)').Groups[1].Value.Trim()
    Assert-True ($publishJob -ceq 'uses: ./.github/workflows/release-census.yml') 'the release gate calls it for the commit of its own run, with no condition and no input'
    Assert-True ($publish -match '(?m)^    needs: \[prepublish-validation, full-test-census\]$') 'publishing still needs every shard of it'
    Assert-True ($census -notmatch 'continue-on-error' -and $census -notmatch '(?m)^    if:' -and $census -match 'shard: \[1, 2, 3, 4\]') 'no shard can be skipped or waved through'
    Assert-True ($nightly -match "(?m)^    - cron: '" -and $nightly -match 'uses: \./\.github/workflows/release-census\.yml\n    with:\n      commit: \$\{\{ needs\.choose-commit\.outputs\.commit \}\}') 'the nightly runs the same census on the commit it chose'
    Assert-True ($nightly -match 'vars\.NIGHTLY_CENSUS_BRANCH \|\| github\.ref_name' -and $nightly -match '(?m)^    if: always\(\) && ' -and $nightly -match 'needs: \[choose-commit, full-test-census\]') 'it tests the named branch, or main, and writes the issue whatever the census did'
    Assert-True ([regex]::Matches($nightly, ': write').Count -eq 1 -and $nightly -match '(?s)tracking-issue:.*issues: write' -and $nightly -notmatch 'secrets\.|PSGALLERY|invoke-module-release|gh run rerun') 'only the issue job may write, only issues; the nightly cannot publish or rerun'
    Assert-True ((& { $whole = Join-Path $workflows 'specrew-nightly-census.yml'; if (Test-Path -LiteralPath $whole) { [IO.File]::ReadAllText($whole) } else { '' } }) -match '(?m)\A.{0,60}\n\n# THE SCHEDULE WORKS ONLY ONCE THIS FILE IS ON main') 'the file says first that its schedule works only on main'
}
finally {
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}
if ($script:Failures -gt 0) { Write-Host "FAIL: $($script:Failures) check(s) failed." -ForegroundColor Red; exit 1 }
Write-Host 'All nightly-census checks passed.' -ForegroundColor Green
exit 0
