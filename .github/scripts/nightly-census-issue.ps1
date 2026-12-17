# The Nightly Census's tracking issue (devops/ci-speed Plan A; the maintainer's "1. yes" of 17 Dec 2026). Run by
# specrew-nightly-census.yml after the census, whatever its result. One open issue, labelled nightly-census:
#
#   failed night, no open issue     -> open one, with the failed files and the shards that did not finish
#   failed night, same failures     -> nothing
#   failed night, other failures    -> comment with the new table; the new fingerprint goes into the body
#   green night, open issue         -> close it with a comment naming the run
#   green night, no open issue      -> nothing
#
# A NIGHT WITHOUT A VERDICT IS A FAILED NIGHT. A cancelled or skipped census, which is also what a job that ran out of
# time or a branch that does not exist gives, opens the issue too: a silent night would read as a green one.
#
# The repository is public. The issue carries test file paths, statuses, the branch, the commit and the run id only, and
# a value that does not have the expected form is written as "(unrecognized)". The reasons stay in the run's artifacts.
#
# -Gh is the gh command, injectable for tests: a scriptblock taking one string array of arguments and returning gh's
# standard output. Returns the action taken: opened | commented | closed | none.
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][AllowEmptyString()][string]$CensusResult,
    # The folder with the run's artifacts, one folder each: full-test-census-timings-shard-N and -failures-shard-N.
    [string]$ArtifactRoot = '',
    [ValidateRange(1, 64)][int]$ShardCount = 4,
    [string]$Branch = '',
    [string]$Commit = '',
    [string]$RunId = '',
    [scriptblock]$Gh
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$label = 'nightly-census'

if ($null -eq $Gh) {
    $Gh = {
        param([string[]]$GhArgs)
        $out = & gh @GhArgs
        if ($LASTEXITCODE -ne 0) { throw ('gh {0} {1} failed with exit code {2}' -f $GhArgs[0], $GhArgs[1], $LASTEXITCODE) }
        return (@($out) -join "`n")
    }
}

function ConvertTo-SafeText {
    param([AllowNull()][string]$Value, [Parameter(Mandatory)][string]$Pattern)
    if ($null -ne $Value -and $Value -cmatch $Pattern) { return $Value }
    return '(unrecognized)'
}

$safeBranch = ConvertTo-SafeText -Value $Branch -Pattern '\A[A-Za-z0-9][A-Za-z0-9._/-]{0,99}\z'
$safeCommit = ConvertTo-SafeText -Value $Commit -Pattern '\A[0-9a-f]{40}\z'
if ($safeCommit.Length -eq 40) { $safeCommit = $safeCommit.Substring(0, 12) }
$safeRun = ConvertTo-SafeText -Value $RunId -Pattern '\A[0-9]{1,20}\z'
$night = 'run [{0}](../actions/runs/{0}), branch {1}, commit {2}' -f $safeRun, $safeBranch, $safeCommit
if ($safeRun -ceq '(unrecognized)') { $night = 'run {0}, branch {1}, commit {2}' -f $safeRun, $safeBranch, $safeCommit }

# What failed: one row per file that did not pass, and one per shard without a timing record. The sweep writes that record
# whenever it reaches its end, so a shard without one broke before or during the run.
function Get-CensusRows {
    $rows = [Collections.Generic.List[string]]::new()
    for ($shard = 1; $shard -le $ShardCount; $shard++) {
        $timings = if ($ArtifactRoot) { Join-Path $ArtifactRoot "full-test-census-timings-shard-$shard/specrew-full-sweep-timings.json" } else { '' }
        if (-not $timings -or -not (Test-Path -LiteralPath $timings -PathType Leaf)) { $rows.Add("| shard $shard of $ShardCount | did not finish |") }
        $failures = if ($ArtifactRoot) { Join-Path $ArtifactRoot "full-test-census-failures-shard-$shard/specrew-full-sweep-failures.json" } else { '' }
        if (-not $failures -or -not (Test-Path -LiteralPath $failures -PathType Leaf)) { continue }
        $entries = try { @(Get-Content -LiteralPath $failures -Raw -Encoding UTF8 | ConvertFrom-Json) } catch { $null }
        if ($null -eq $entries) { $rows.Add("| shard $shard of $ShardCount | its failures file cannot be read |"); continue }
        foreach ($entry in $entries) {
            $path = if ($entry.PSObject.Properties['path']) { ([string]$entry.path) -replace '\\', '/' } else { '' }
            $status = if ($entry.PSObject.Properties['status']) { [string]$entry.status } else { '' }
            $rows.Add(('| {0} | {1} |' -f (ConvertTo-SafeText -Value $path -Pattern '\Atests/[A-Za-z0-9._/-]{1,200}\.ps1\z'), (ConvertTo-SafeText -Value $status -Pattern '\A(failed|timeout)\z')))
        }
    }
    if ($rows.Count -eq 0) { $rows.Add(('| the census | {0}, with no failed file recorded |' -f (ConvertTo-SafeText -Value $CensusResult -Pattern '\A(failure|cancelled|skipped)\z'))) }
    return [string[]]@($rows | Sort-Object -Unique -CaseSensitive)
}

$listJson = [string](& $Gh -GhArgs @('issue', 'list', '--label', $label, '--state', 'open', '--json', 'number,body', '--limit', '20'))
$open = @(if (-not [string]::IsNullOrWhiteSpace($listJson)) { @($listJson | ConvertFrom-Json) | Where-Object { $null -ne $_ } | Sort-Object { [int]$_.number } })

if ($CensusResult -ceq 'success') {
    if ($open.Count -eq 0) { return 'none' }
    foreach ($issue in $open) { $null = & $Gh -GhArgs @('issue', 'close', [string]$issue.number, '--comment', ('Green: {0}. Closing.' -f $night)) }
    return 'closed'
}

$rows = @(Get-CensusRows)
$table = (@('| What | Result |', '| --- | --- |') + $rows) -join "`n"
# The branch counts: the same file red on another branch is news.
$bytes = [Text.Encoding]::UTF8.GetBytes((@($safeBranch) + $rows) -join "`n")
$fingerprint = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)).ToLowerInvariant()
$body = @(
    "The nightly census failed: $night."
    ''
    $table
    ''
    'The reason for each file is in the run''s artifacts `full-test-census-failures-shard-N`. A shard that did not finish says why in its log.'
    'This issue is updated when the failures change, and the next green night closes it. Nothing is rerun by itself.'
    'This is extra evidence. A release still needs its own green census.'
    ''
    "<!-- nightly-census-fingerprint: $fingerprint -->"
) -join "`n"

if ($open.Count -eq 0) {
    $null = & $Gh -GhArgs @('label', 'create', $label, '--force', '--color', 'B60205', '--description', 'The nightly full test census failed')
    $null = & $Gh -GhArgs @('issue', 'create', '--title', 'The nightly census is red', '--label', $label, '--body', $body)
    return 'opened'
}
$issue = $open[0]
$stored = [regex]::Match([string]$issue.body, 'nightly-census-fingerprint: ([0-9a-f]{64})')
if ($stored.Success -and $stored.Groups[1].Value -ceq $fingerprint) { return 'none' }
$null = & $Gh -GhArgs @('issue', 'comment', [string]$issue.number, '--body', ("The failures changed: $night.`n`n$table"))
$null = & $Gh -GhArgs @('issue', 'edit', [string]$issue.number, '--body', $body)
return 'commented'
