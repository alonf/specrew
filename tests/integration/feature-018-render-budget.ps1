[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Write-Pass {
    param([string]$Message)
    Write-Host "PASS: $Message" -ForegroundColor Green
}

function Write-Fail {
    param([string]$Message)
    Write-Host "FAIL: $Message" -ForegroundColor Red
}

function Assert-True {
    param(
        [Parameter(Mandatory = $true)][bool]$Condition,
        [Parameter(Mandatory = $true)][string]$Message
    )

    if (-not $Condition) {
        Write-Fail $Message
        exit 1
    }
}

$repoRoot = (Resolve-Path (Join-Path -Path $PSScriptRoot -ChildPath '..\..')).Path
$rendererPath = Join-Path $repoRoot 'scripts\internal\dashboard-renderer.ps1'
$fixtureRoot = Join-Path $repoRoot 'tests\integration\fixtures\feature-018-dashboard\performance-repository'

. $rendererPath

$richOverride = @{
    IsWindows               = $false
    OutputRedirected        = $false
    Term                    = 'xterm-256color'
    ConsoleEncodingName     = 'utf-8'
    Lang                    = 'en_US.UTF-8'
    SupportsVirtualTerminal = $true
}

$featureCount = @(Get-ChildItem -LiteralPath (Join-Path $fixtureRoot 'specs') -Directory).Count
Assert-True -Condition ($featureCount -eq 16) -Message 'The performance fixture should contain 16 feature directories.'

$null = Get-SpecrewDashboardSnapshot -ProjectRoot $fixtureRoot -CapabilityOverrides $richOverride
# 207 (E106): the budget is the renderer's cost, not the machine's load. One wall-clock run measured 838 ms alone and
# 2,357 ms in the four-way release census on the same code, so the census runs this file alone (its serial list), and
# the measure is the fastest of five runs, which drops a one-off stall. A real slowdown raises every run, the fastest
# included, so it still fails here.
$samples = @(1..5 | ForEach-Object {
        (Measure-Command {
            $snapshot = Get-SpecrewDashboardSnapshot -ProjectRoot $fixtureRoot -CapabilityOverrides $richOverride
            $null = ConvertTo-SpecrewDashboardLines -Snapshot $snapshot
        }).TotalMilliseconds
    })
$elapsed = ($samples | Measure-Object -Minimum).Minimum
$sampleText = ($samples | ForEach-Object { '{0:N0}' -f $_ }) -join ', '

Assert-True -Condition ($elapsed -le 1500) -Message ("Render-budget fixture exceeded the 1.5 second budget (fastest of five {0:N0} ms; runs {1} ms)." -f $elapsed, $sampleText)
Write-Pass ("Feature 018 render-budget fixture stayed within budget at {0:N0} ms (fastest of five; runs {1} ms)" -f $elapsed, $sampleText)
exit 0
