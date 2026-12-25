#requires -Version 7.0
# specrew-test-home: not-a-writer - runs each lane command of the two verification-plan files with its suites replaced by a stand-in in a temp folder; runs no Specrew entry point
#
# Feature 207 T002 (E03, FR-027). A failed lane or plan command keeps the last lines of the failed suite's output in
# its result, and each plan command's label describes the suites it runs.
#
# Measured before the fix: eighteen lane commands ran each suite with its output sent to $null, so a red lane said
# only "FAILED: <suite>" and the reason had to be found by running the suite again; one command also ran a Pester
# suite with -Output None. Four labels described suites their commands do not run: three were copies of
# f203-i001-suites's label, and that label still described the suites moved out of it, among them
# self-repo-review-integrity, which no f203 lane runs.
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
$planFiles = @('.specrew/verification-plan.json', '.specrew/verification-plan.signoff-lanes.json')
$plans = foreach ($relative in $planFiles) {
    $path = Join-Path $repoRoot $relative
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "FAIL: $relative is missing" }
    [pscustomobject]@{ Name = $relative; Commands = @((Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json).commands) }
}

$work = Join-Path ([IO.Path]::GetTempPath()) ('plan-failure-text-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $work -Force
try {
    # A stand-in suite that fails after printing more lines than a lane keeps, its reason last; and a Pester stand-in.
    $marker = 'STAND-IN-REASON-' + [guid]::NewGuid().ToString('N').Substring(0, 12)
    $failing = Join-Path $work 'stand-in-failing.ps1'
    $body = @('1..40 | ForEach-Object { Write-Output ("stand-in progress line {0}" -f $_) }', "Write-Host '$marker'", 'exit 1')
    [IO.File]::WriteAllText($failing, ($body -join "`n"), [Text.UTF8Encoding]::new($false))
    $pesterMarker = 'STAND-IN-PESTER-' + [guid]::NewGuid().ToString('N').Substring(0, 12)
    $failingPester = Join-Path $work 'stand-in-failing.Tests.ps1'
    [IO.File]::WriteAllText($failingPester, "Describe 'stand-in' { It 'fails with its reason' { throw '$pesterMarker' } }", [Text.UTF8Encoding]::new($false))
    $failingLiteral = "@('" + $failing.Replace("'", "''") + "')"

    $checked = 0
    foreach ($plan in $plans) {
        foreach ($command in $plan.Commands) {
            $script = [string]@($command.arguments)[-1]
            $runsSuites = $script -match '-File \$(s|_)\b'
            $runsPester = $script -match 'Invoke-Pester -Path \S+'
            if (-not ($runsSuites -or $runsPester)) { continue }
            $checked++
            # Every suite list becomes the one failing stand-in; a Pester path becomes the failing Pester stand-in.
            $variant = [regex]::Replace($script, "@\('[^)]*\)", { param($m) $failingLiteral })
            $variant = [regex]::Replace($variant, 'Invoke-Pester -Path \S+', { param($m) "Invoke-Pester -Path '$($failingPester.Replace("'", "''"))'" })
            $psi = [Diagnostics.ProcessStartInfo]::new('pwsh')
            foreach ($a in @('-NoProfile', '-NonInteractive', '-Command', $variant)) { $psi.ArgumentList.Add($a) }
            $psi.WorkingDirectory = $repoRoot
            $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true; $psi.UseShellExecute = $false
            $p = [Diagnostics.Process]::Start($psi)
            $outTask = $p.StandardOutput.ReadToEndAsync(); $errTask = $p.StandardError.ReadToEndAsync()
            if (-not $p.WaitForExit(180000)) { try { $p.Kill($true) } catch { $null = $_ }; throw "FAIL: $($command.command_id) did not finish in 180 s" }
            $p.WaitForExit()
            $text = $outTask.Result + "`n" + $errTask.Result
            $id = "$($plan.Name) $($command.command_id)"
            Assert-True ($p.ExitCode -ne 0) "$id fails when its suite fails (exit $($p.ExitCode))"
            if ($runsSuites) {
                Assert-True ($text -match [regex]::Escape($marker)) "$id keeps the failed suite's last lines in its result (the stand-in's reason, its last line)"
                Assert-True ($text -notmatch 'stand-in progress line 5\b') "$id keeps only the last lines, not the whole output"
            }
            if ($runsPester) {
                Assert-True ($text -match [regex]::Escape($pesterMarker)) "$id keeps the failed Pester test's reason in its result"
            }
        }
    }
    Assert-True ($checked -ge 18) "the commands that run suites were found and run with a failing stand-in ($checked)"

    # Round 1's finding-22994225b0ccf301 (major, rework on T002 inside FR-027): a lane read only Pester's FailedCount,
    # so a failure Pester does not count as a failed test passed the lane. Each command that runs Pester is run with its
    # script suites PASSING and its Pester run failing three ways the count misses: a discovery (parse) error, which is
    # a failed container; an AfterAll failure, which is a failed block with every test passing; and an Invoke-Pester
    # that returns nothing (it threw, or was shadowed). The lane must exit non-zero, and name the reason it can name.
    $passing = Join-Path $work 'stand-in-passing.ps1'
    [IO.File]::WriteAllText($passing, "Write-Output 'stand-in passes'`nexit 0", [Text.UTF8Encoding]::new($false))
    $passingLiteral = "@('" + $passing.Replace("'", "''") + "')"
    $parseError = Join-Path $work 'stand-in-parse-error.Tests.ps1'
    [IO.File]::WriteAllText($parseError, "Describe 'stand-in parse' { It 'never discovered' { `$x = ( } }", [Text.UTF8Encoding]::new($false))
    $afterAllMarker = 'STAND-IN-AFTERALL-' + [guid]::NewGuid().ToString('N').Substring(0, 12)
    $afterAllFails = Join-Path $work 'stand-in-afterall.Tests.ps1'
    [IO.File]::WriteAllText($afterAllFails, "Describe 'stand-in afterall' { AfterAll { throw '$afterAllMarker' }; It 'passes' { 1 | Should -Be 1 } }", [Text.UTF8Encoding]::new($false))
    $pesterVariants = @(
        @{ Name = 'a discovery (parse) error'; Path = $parseError; Prefix = ''; Reason = 'stand-in-parse-error' }
        @{ Name = 'an AfterAll failure with every test passing'; Path = $afterAllFails; Prefix = ''; Reason = $afterAllMarker }
        @{ Name = 'an Invoke-Pester that returns nothing'; Path = $afterAllFails; Prefix = 'function Invoke-Pester { }; '; Reason = $null }
    )
    $mixedChecked = 0
    foreach ($plan in $plans) {
        foreach ($command in $plan.Commands) {
            $script = [string]@($command.arguments)[-1]
            if ($script -notmatch 'Invoke-Pester -Path \S+') { continue }
            $mixedChecked++
            foreach ($v in $pesterVariants) {
                # Each suite list keeps its number of entries, every one the passing stand-in: some lanes pin how many
                # suites report (f203-i001-carried 10, f199-class-guards-b 15), and one entry would fail them for that.
                $variant = [regex]::Replace($script, "@\('[^)]*\)", {
                        param($m)
                        $count = @([regex]::Matches($m.Value, "'[^']*'")).Count
                        '@(' + ((@(1..([Math]::Max(1, $count))) | ForEach-Object { "'" + $passing.Replace("'", "''") + "'" }) -join ',') + ')'
                    })
                $variant = $v.Prefix + [regex]::Replace($variant, 'Invoke-Pester -Path \S+', { param($m) "Invoke-Pester -Path '$($v.Path.Replace("'", "''"))'" })
                $psi = [Diagnostics.ProcessStartInfo]::new('pwsh')
                foreach ($a in @('-NoProfile', '-NonInteractive', '-Command', $variant)) { $psi.ArgumentList.Add($a) }
                $psi.WorkingDirectory = $repoRoot
                $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true; $psi.UseShellExecute = $false
                $p = [Diagnostics.Process]::Start($psi)
                $outTask = $p.StandardOutput.ReadToEndAsync(); $errTask = $p.StandardError.ReadToEndAsync()
                if (-not $p.WaitForExit(180000)) { try { $p.Kill($true) } catch { $null = $_ }; throw "FAIL: $($command.command_id) did not finish in 180 s" }
                $p.WaitForExit()
                $text = $outTask.Result + "`n" + $errTask.Result
                $id = "$($plan.Name) $($command.command_id)"
                Assert-True ($p.ExitCode -ne 0) "$id fails on $($v.Name) while its script suites pass (exit $($p.ExitCode))"
                if ($null -ne $v.Reason) {
                    Assert-True ($text -match [regex]::Escape($v.Reason)) "$id names the reason for $($v.Name)"
                }
                else {
                    Assert-True ($text -match '(?i)pester') "$id says the Pester run returned no result"
                }
            }
        }
    }
    Assert-True ($mixedChecked -ge 7) "the commands that run Pester were found and run with each failing Pester stand-in ($mixedChecked)"

    # Labels: a label copied from another lane describes that lane's suites, and a label that names a suite as part
    # of its lane must belong to a command that runs it.
    foreach ($plan in $plans) {
        foreach ($group in @($plan.Commands | Group-Object -Property label | Where-Object { $_.Count -gt 1 })) {
            Assert-True $false ("$($plan.Name): {0} carry the same label, so it cannot describe the suites each runs" -f (($group.Group | ForEach-Object { $_.command_id }) -join ', '))
        }
        Assert-True (@($plan.Commands | Group-Object -Property label | Where-Object { $_.Count -gt 1 }).Count -eq 0) "$($plan.Name): every command has its own label"
        foreach ($command in $plan.Commands) {
            $script = [string]@($command.arguments)[-1]
            if ([string]$command.label -match '(?<![\w-])self-repo-review-integrity(?![\w-])') {
                Assert-True ($script -match 'self-repo-review-integrity') "$($plan.Name) $($command.command_id): its label describes self-repo-review-integrity, so its command runs it"
            }
        }
    }
    $f203 = @($plans[0].Commands | Where-Object { $_.command_id -eq 'f203-i001-suites' })
    if ($f203.Count -eq 1) {
        foreach ($moved in @('pinned-review-launch', 'review-budget-loop', 'review-budget-snapshot', 'review-signoff-after-clean-round')) {
            Assert-True ([string]$f203[0].label -notmatch "(?<![\w-])$([regex]::Escape($moved))(?![\w-])") "f203-i001-suites's label does not describe $moved, which another lane runs"
        }
    }
}
finally {
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($script:Failures.Count -gt 0) {
    Write-Host ("verification-plan failure text: {0} of {1} assertions failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
    exit 1
}
Write-Host ("verification-plan failure text: all {0} assertions pass" -f $script:AssertionCount) -ForegroundColor Green
exit 0
