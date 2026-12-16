# specrew-test-home: not-a-writer - runs tests/f198-regression-suite.ps1 with -ListDispatchOrder only, which prints the dispatch order and exits before running any suite; runs no Specrew entry point
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# LONGEST-FIRST DISPATCH CHANGES ONLY THE ORDER (devops/ci-speed). The F-198 registry starts its parallel suites
# longest first, priced by tests/support/f198-registry-durations.json. The registry is the honesty bar, so the order
# change must not drop a suite, run one twice, or move a serial-tagged suite into the pool. Checked here: the
# dispatched set equals the registry, each once; the serial-tagged suites are dispatched serially, in registry
# order; the pool is in descending measured seconds; the order is stable for the same input; -Serial dispatches the
# whole registry serially in registry order; and the durations file names only green runs.

$script:Failures = [Collections.Generic.List[string]]::new()
function Assert-True {
    param([bool] $Condition, [string] $Message)
    if (-not $Condition) {
        $script:Failures.Add($Message)
        Write-Host "FAIL: $Message" -ForegroundColor Red
        return
    }
    Write-Host "PASS: $Message" -ForegroundColor Green
}

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$runner = Join-Path $repoRoot 'tests/f198-regression-suite.ps1'

function Get-DispatchListing {
    param([string[]] $Arguments = @())
    $output = @(& pwsh -NoProfile -NonInteractive -File $runner -ListDispatchOrder @Arguments 2>&1 | ForEach-Object { [string]$_ })
    [pscustomobject]@{
        Exit = $LASTEXITCODE
        Registry = @($output | Where-Object { $_ -match '^REGISTRY (\S.*)$' } | ForEach-Object { $Matches[1] })
        Parallel = @($output | Where-Object { $_ -match '^DISPATCH parallel (\S.*)$' } | ForEach-Object { $Matches[1] })
        Serial = @($output | Where-Object { $_ -match '^DISPATCH serial (\S.*)$' } | ForEach-Object { $Matches[1] })
    }
}

# The serial-tagged suites, read from the registry rows themselves.
$serialTagged = @(Get-Content -LiteralPath $runner | Where-Object { $_ -match "path\s*=\s*'([^']+)'" -and $_ -match 'serial\s*=\s*\$true' } |
        ForEach-Object { [regex]::Match($_, "path\s*=\s*'([^']+)'").Groups[1].Value })

$listing = Get-DispatchListing
$dispatched = @($listing.Parallel) + @($listing.Serial)
$doubled = @($dispatched | Group-Object | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name })
$missing = @($listing.Registry | Where-Object { $dispatched -notcontains $_ })
$extra = @($dispatched | Where-Object { $listing.Registry -notcontains $_ })
Assert-True ($listing.Exit -eq 0 -and $listing.Registry.Count -ge 100) ("the runner lists its registry and dispatch order without running a suite (exit {0}, {1} suites)" -f $listing.Exit, $listing.Registry.Count)
Assert-True ($listing.Registry.Count -gt 0 -and $missing.Count -eq 0 -and $extra.Count -eq 0 -and $doubled.Count -eq 0 -and $dispatched.Count -eq $listing.Registry.Count) ("the dispatched set is the registry, each suite once (registry {0}, dispatched {1}; missing: {2}; extra: {3}; doubled: {4})" -f
    $listing.Registry.Count, $dispatched.Count, ($missing -join ', '), ($extra -join ', '), ($doubled -join ', '))
$expectedSerial = @($listing.Registry | Where-Object { $serialTagged -contains $_ })
Assert-True ($serialTagged.Count -gt 0 -and $listing.Serial.Count -eq $serialTagged.Count -and (($listing.Serial -join "`n") -ceq ($expectedSerial -join "`n"))) ("the {0} serial-tagged suites are dispatched serially, alone after the pool, in registry order (got {1})" -f $serialTagged.Count, $listing.Serial.Count)
Assert-True ($listing.Parallel.Count -gt 0 -and @($listing.Parallel | Where-Object { $serialTagged -contains $_ }).Count -eq 0) 'no serial-tagged suite is in the parallel pool'

# The pool is in descending measured seconds, ties in registry order; an unmeasured suite at the runner's default.
$durationsPath = Join-Path $repoRoot 'tests/support/f198-registry-durations.json'
$durations = if (Test-Path -LiteralPath $durationsPath -PathType Leaf) { Get-Content -LiteralPath $durationsPath -Raw | ConvertFrom-Json } else { $null }
$measured = @{}
foreach ($property in @(if ($null -ne $durations) { $durations.suites.PSObject.Properties })) { $measured[$property.Name] = [double]$property.Value }
$defaultMatch = [regex]::Match((Get-Content -LiteralPath $runner -Raw), '\$registryDefaultSeconds\s*=\s*(\d+)')
$defaultSeconds = if ($defaultMatch.Success) { [double]$defaultMatch.Groups[1].Value } else { 0.0 }
$price = { param($p) if ($measured.ContainsKey($p)) { $measured[$p] } else { $defaultSeconds } }
$outOfOrder = @()
for ($i = 1; $i -lt $listing.Parallel.Count; $i++) {
    $before = & $price $listing.Parallel[$i - 1]; $after = & $price $listing.Parallel[$i]
    $tieOk = ($before -ne $after) -or ([array]::IndexOf($listing.Registry, $listing.Parallel[$i - 1]) -lt [array]::IndexOf($listing.Registry, $listing.Parallel[$i]))
    if ($before -lt $after -or -not $tieOk) { $outOfOrder += $listing.Parallel[$i] }
}
Assert-True ($defaultSeconds -gt 0 -and $listing.Parallel.Count -gt 0 -and $outOfOrder.Count -eq 0) ("the pool starts longest first by measured seconds, ties in registry order (default {0} s; out of order: {1})" -f $defaultSeconds, $(if ($outOfOrder.Count) { $outOfOrder -join ', ' } else { 'none' }))

$again = Get-DispatchListing
Assert-True ($dispatched.Count -gt 0 -and (($again.Parallel + $again.Serial) -join "`n") -ceq ($dispatched -join "`n")) 'the dispatch order is the same when listed again'

$serialMode = Get-DispatchListing -Arguments @('-Serial')
Assert-True ($serialMode.Serial.Count -gt 0 -and $serialMode.Parallel.Count -eq 0 -and (($serialMode.Serial -join "`n") -ceq ($listing.Registry -join "`n"))) ("-Serial dispatches the whole registry serially in registry order ({0} serial, {1} parallel)" -f $serialMode.Serial.Count, $serialMode.Parallel.Count)

$runs = @(if ($null -ne $durations) { $durations.built_from })
$badRuns = @($runs | Where-Object { [string]::IsNullOrWhiteSpace([string]$_.commit) -or ($_.source -ceq 'ci' -and $_.conclusion -cne 'success') -or $_.source -notin @('ci', 'local') })
$negative = @($measured.Values | Where-Object { $_ -lt 0 })
Assert-True ($runs.Count -gt 0 -and $badRuns.Count -eq 0 -and $negative.Count -eq 0) ("f198-registry-durations.json names the green runs it was built from and gives no negative duration ({0} run(s); {1} suites)" -f $runs.Count, $measured.Count)

if ($script:Failures.Count -gt 0) {
    Write-Host ("f198-registry-dispatch-order: {0} check(s) failed." -f $script:Failures.Count) -ForegroundColor Red
    exit 1
}
Write-Host 'f198-registry-dispatch-order: all checks passed.' -ForegroundColor Green
exit 0
