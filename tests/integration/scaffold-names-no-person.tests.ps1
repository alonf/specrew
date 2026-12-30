#requires -Version 7.0
# Feature 207 iteration 002 T024 (FR-075; iteration 002's DRIFT-038). The files Specrew scaffolds for an iteration MUST
# NOT name a person.
#
# Found on 2026-12-28: the drift log the iteration scaffold writes in every project told its reader to escalate a decision
# that needs a human to this module's author, by first name. In a project of someone else that is a person the reader does
# not know. The line now names the project's human owner by role.
#
# The suite runs the product's own scaffold on a temporary project, so what the scaffold writes is read, not described.
# The author's name is read from the module's manifest, so the suite holds no person's name itself.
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

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..')).Path
$utf8 = [Text.UTF8Encoding]::new($false)
$feature = '001-feat'
$work = Join-Path ([IO.Path]::GetTempPath()) ('f207-i002-t024-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
[IO.Directory]::CreateDirectory($work) | Out-Null

# The names a scaffolded file must not hold: each word of the module author's name, from the manifest.
$manifest = Import-PowerShellDataFile -LiteralPath (Join-Path $repoRoot 'Specrew.psd1')
$authorWords = @(([string]$manifest.Author) -split '\s+' | Where-Object { $_.Length -ge 3 })

function Invoke-Scaffold {
    # One copy of the product's iteration scaffold, in its own process, on a new temporary project.
    param([string]$Name, [string]$Scaffold)
    $root = Join-Path $work $Name
    $specDirectory = Join-Path $root "specs/$feature"
    [IO.Directory]::CreateDirectory($specDirectory) | Out-Null
    [IO.File]::WriteAllText((Join-Path $specDirectory 'spec.md'), "# Feature Specification: Feat`n`nBody.`n", $utf8)
    $null = & pwsh -NoProfile -NonInteractive -File $Scaffold -SpecDirectory $specDirectory -IterationNumber '001' 2>&1
    $files = @(Get-ChildItem -LiteralPath $root -Recurse -File -Force)
    return [pscustomobject]@{ Root = $root; ExitCode = $LASTEXITCODE; Files = $files; DriftLog = (Join-Path $specDirectory 'iterations/001/drift-log.md') }
}

try {
    Assert-True ($authorWords.Count -ge 1) ("the module's manifest names its author ({0} words to look for)" -f $authorWords.Count)

    foreach ($copy in @(
            @{ Name = 'product'; Path = 'extensions/specrew-speckit/scripts/scaffold-iteration-artifacts.ps1' },
            @{ Name = 'deployed'; Path = '.specify/extensions/specrew-speckit/scripts/scaffold-iteration-artifacts.ps1' })) {
        $run = Invoke-Scaffold -Name $copy.Name -Scaffold (Join-Path $repoRoot $copy.Path)
        $label = "the scaffold ($($copy.Name) copy)"
        Assert-True ($run.ExitCode -eq 0 -and (Test-Path -LiteralPath $run.DriftLog -PathType Leaf)) ("{0} writes the iteration's drift log (exit {1}, {2} files)" -f $label, $run.ExitCode, $run.Files.Count)
        $driftLog = if (Test-Path -LiteralPath $run.DriftLog -PathType Leaf) { [IO.File]::ReadAllText($run.DriftLog) } else { '' }
        $line = @($driftLog -split "`r?`n" | Where-Object { $_ -match '^\s*-\s+\*\*human-decision\*\*:' }) | Select-Object -First 1
        Assert-True ([string]$line -cmatch '^\s*-\s+\*\*human-decision\*\*: Escalate to the project''s human owner for resolution\s*$') ("{0}: the line about a decision for a human names the project's human owner by role (found: '{1}')" -f $label, [string]$line)
        $holding = [Collections.Generic.List[string]]::new()
        foreach ($file in $run.Files) {
            $text = [IO.File]::ReadAllText($file.FullName)
            foreach ($word in $authorWords) {
                if ($text -match ('(?i)\b' + [regex]::Escape($word) + '\b')) { $holding.Add([IO.Path]::GetRelativePath($run.Root, $file.FullName).Replace([string][char]92, '/')); break }
            }
        }
        Assert-True ($holding.Count -eq 0) ("{0}: no file it writes holds the module author's name ({1} of {2} files do{3})" -f $label, $holding.Count, $run.Files.Count, $(if ($holding.Count) { ': ' + ($holding -join ', ') } else { '' }))
    }
}
finally {
    try { if ([IO.Directory]::Exists($work)) { [IO.Directory]::Delete($work, $true) } }
    catch { Write-Warning ("temporary folder not removed: {0}: {1}" -f $work, $_.Exception.Message) }
}

Write-Host ''
if ($script:Failures.Count -gt 0) { Write-Host ("scaffold-names-no-person: {0} of {1} assertions failed" -f $script:Failures.Count, $script:AssertionCount); exit 1 }
Write-Host ("scaffold-names-no-person: all {0} assertions pass" -f $script:AssertionCount)
exit 0
