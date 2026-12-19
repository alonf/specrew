# specrew-test-home: not-a-writer - builds its projects under the system temporary directory and reads the repository.
#
# Feature 207 E124a: the module shipped five agents that only Specrew's own team has, and the development history of all twelve.
# An agent's history in a project is the project's: update and init never write, delete or mark one that is there. The functions are
# taken from the scripts; update and init themselves are not run.
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:failures = 0; $script:checks = 0
function Check([bool]$Condition, [string]$Label) {
    $script:checks++
    if ($Condition) { Write-Host "PASS: $Label" } else { $script:failures++; Write-Host "FAIL: $Label" -ForegroundColor Red }
}
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$utf8 = [Text.UTF8Encoding]::new($false)
$agents = [ordered]@{ 'implementer' = 'Implementer'; 'planner' = 'Planner'; 'ralph' = 'Ralph'; 'retro-facilitator' = 'Retro Facilitator'; 'reviewer' = 'Reviewer'; 'scribe' = 'Scribe'; 'spec-steward' = 'Spec Steward' }
$retired = @('data', 'laforge', 'picard', 'troi', 'worf')
function Get-Stub([string]$Name) {
    return "# $Name History`n`nProject-specific learnings and patterns discovered during work.`n`n## Patterns`n`n<!-- Append entries below. Format: **Pattern:** description. **Context:** when it applies. -->`n`n## Learnings`n"
}
function Read-Text([string]$Path) { if (Test-Path -LiteralPath $Path -PathType Leaf) { return [IO.File]::ReadAllText($Path).Replace("`r`n", "`n") } else { return 'absent' } }
function Get-Hash([string]$Path) { if (Test-Path -LiteralPath $Path -PathType Leaf) { return (Get-FileHash -LiteralPath $Path).Hash } else { return 'absent' } }
function Write-File([string]$Path, [string]$Text) { [IO.Directory]::CreateDirectory((Split-Path -Parent $Path)) | Out-Null; [IO.File]::WriteAllText($Path, $Text, $utf8) }
function Copy-Templates([string]$Root) {
    foreach ($file in @(Get-ChildItem -LiteralPath (Join-Path $repoRoot 'templates') -File -Recurse)) {
        $target = Join-Path $Root ([IO.Path]::GetRelativePath($repoRoot, $file.FullName)); [IO.Directory]::CreateDirectory((Split-Path -Parent $target)) | Out-Null
        [IO.File]::Copy($file.FullName, $target)
    }
}

. (Join-Path $repoRoot 'scripts/init/_utilities.ps1')
. (Join-Path $repoRoot 'scripts/init/template-deploy.ps1')
. (Join-Path $repoRoot 'scripts/init/squad-deploy.ps1')
$updatePath = Join-Path $repoRoot 'scripts/specrew-update.ps1'
$updateAst = [Management.Automation.Language.Parser]::ParseFile($updatePath, [ref]$null, [ref]$null)
$sharedAst = [Management.Automation.Language.Parser]::ParseFile((Join-Path $repoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1'), [ref]$null, [ref]$null)
$wanted = @('Get-TemplateRefreshMappings', 'Get-TemplateInventory', 'Get-NullableFileContent', 'Get-FileSha256', 'Test-SameTemplateText', 'ConvertTo-ProjectLineEndings', 'Get-TemplateArtifactBaseName', 'Ensure-ParentDirectory', 'Format-ConflictArtifactContent', 'Format-DeletionArtifactContent', 'Get-TemplateChangeClassification', 'Get-MissingTemplateDecision', 'Invoke-TemplateRefresh')
$isFunction = { param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst] }
$code = @($updateAst.FindAll($isFunction, $true) | Where-Object { $_.Name -in $wanted } | ForEach-Object { $_.Extent.Text }) + @($sharedAst.FindAll($isFunction, $true) | Where-Object { $_.Name -cin @('Write-Utf8FileAtomic', 'Resolve-ProjectPath') } | ForEach-Object { $_.Extent.Text })
. ([scriptblock]::Create($code -join "`n"))

$base = Join-Path ([IO.Path]::GetTempPath()) ('e124a-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
$script:made = 0
function New-Case([hashtable]$OldTemplates = @{}, [hashtable]$ProjectFiles = @{}, [hashtable]$NewTemplates = @{}) {
    # An older module with its own histories and the five agents, the module of this repository, and a project of the older version.
    $script:made++; $root = Join-Path $base $script:made; $old = Join-Path $root 'old'; $new = Join-Path $root 'new'; $project = Join-Path $root 'project'
    Copy-Templates $old; Copy-Templates $new
    foreach ($agent in @($agents.Keys) + $retired) { Write-File (Join-Path $old "templates/squad/agents/$agent/history.md") "# Project Context`n`nWhat the older version shipped for $agent.`n" }
    foreach ($agent in $retired) { Write-File (Join-Path $old "templates/squad/agents/$agent/charter.md") "# $agent`n`nThe charter the older version shipped.`n" }
    foreach ($k in $OldTemplates.Keys) { Write-File (Join-Path $old "templates/squad/$k") $OldTemplates[$k] }
    foreach ($k in $NewTemplates.Keys) { Write-File (Join-Path $new "templates/squad/$k") $NewTemplates[$k] }
    [IO.Directory]::CreateDirectory((Join-Path $project '.squad')) | Out-Null
    foreach ($k in $ProjectFiles.Keys) { $text = $ProjectFiles[$k]; if ([string]$text -ceq 'AS SHIPPED') { $text = [IO.File]::ReadAllText((Join-Path $old "templates/squad/$k")) }; Write-File (Join-Path $project ".squad/$k") $text }
    return [pscustomobject]@{ Old = $old; New = $new; Project = $project; Squad = (Join-Path $project '.squad'); Artifacts = (Join-Path $project '.specrew/template-conflicts') }
}
$script:refreshError = ''
function Invoke-Refresh($Case) {
    # A refresh that stops is reported by the check that follows it, not by ending the suite.
    $script:refreshError = ''
    try { return @(Invoke-TemplateRefresh -ProjectPath $Case.Project -CurrentRoot $Case.New -PreviousRoot $Case.Old -CurrentVersion '2.0.0' -ProjectVersion '1.0.0' 3>$null) }
    catch { $script:refreshError = [string]$_.Exception.Message; return @() }
}
function Get-Artifacts($Case, [string]$Agent) { return @(if (Test-Path -LiteralPath $Case.Artifacts) { Get-ChildItem -LiteralPath $Case.Artifacts -File | Where-Object { $_.Name -match "__${Agent}__" } }) }
function Invoke-InitCopy($Project, [bool]$Force, [bool]$HadSquad) {
    $null = Invoke-BundledTemplateDeployment -ExecutionLayout ([pscustomobject]@{ Mode = 'test'; TemplateRoot = (Join-Path $repoRoot 'templates') }) -ProjectPath $Project -ForceRefresh $Force -SpecKitReady $false -SquadReady $true `
        -HadSpecify $false -HadSquad $HadSquad -HadGitHub $false -SpecKitExtensionOnly $false -Actions ([Collections.ArrayList]::new()) -PreviewOnly:$false
}

try {
    Write-Host '--- specrew update and a history the project has ---'
    $edited = "# Planner History`n`n## Learnings`n`n- Our release needs the billing team's word.`n"
    $summary = "# Reviewer History`n`n## Core Context`n`nA summary the project's own agent wrote.`n"
    $case = New-Case -ProjectFiles @{ 'agents/implementer/history.md' = 'AS SHIPPED'; 'agents/planner/history.md' = $edited; 'agents/reviewer/history.md' = $summary; 'agents/scribe/history.md' = ''; 'agents/ralph/charter.md' = 'AS SHIPPED' }
    $before = @{}; foreach ($agent in @('implementer', 'planner', 'reviewer', 'scribe')) { $before[$agent] = Get-Hash (Join-Path $case.Squad "agents/$agent/history.md") }
    $null = Invoke-Refresh $case
    Check ($script:refreshError -eq '') "[update] it ran to its end $($script:refreshError)"
    foreach ($row in @(@('implementer', 'as it was shipped'), @('planner', 'edited'), @('reviewer', 'summarized'), @('scribe', 'empty'))) {
        Check ((Get-Hash (Join-Path $case.Squad "agents/$($row[0])/history.md")) -ceq $before[$row[0]]) "[update, a history $($row[1])] it is byte for byte as it was"
        Check ((Get-Artifacts $case $row[0] | Where-Object { $_.Name -match 'history' } | Measure-Object).Count -eq 0) "[update, a history $($row[1])] no review file is written for it"
    }
    Check ((Read-Text (Join-Path $case.Squad 'agents/ralph/history.md')) -ceq (Get-Stub 'Ralph')) '[update, a history that is missing] the neutral one is written'

    Write-Host '--- specrew update and the five agents that are no longer shipped ---'
    $note = 'agents/picard/alignment-review-validator-fix.md'
    $case = New-Case -OldTemplates @{ $note = "A note.`n" } -ProjectFiles @{ 'agents/data/history.md' = 'AS SHIPPED'; 'agents/data/charter.md' = 'AS SHIPPED'; 'agents/worf/history.md' = "Ours now.`n"; 'agents/worf/charter.md' = "Our own reviewer.`n"; $note = 'AS SHIPPED' }
    $names = @('agents/data/history.md', 'agents/data/charter.md', 'agents/worf/history.md', 'agents/worf/charter.md', $note)
    $before = @{}; foreach ($n in $names) { $before[$n] = Get-Hash (Join-Path $case.Squad $n) }
    $actions = Invoke-Refresh $case
    Check ($script:refreshError -eq '') "[update, the five agents] it ran to its end $($script:refreshError)"
    foreach ($n in $names) { Check ($before[$n] -cne 'absent' -and (Get-Hash (Join-Path $case.Squad $n)) -ceq $before[$n]) "[update, $n] it is left as it was" }
    Check (@(foreach ($a in $retired) { Get-Artifacts $case $a }).Count -eq 0 -and @($actions | Where-Object { [string]$_.Template -match 'agents[\\/](data|laforge|picard|troi|worf)[\\/]' }).Count -eq 0) '[update, the five agents] no review file and no report line'
    $case = New-Case
    $null = Invoke-Refresh $case
    Check (@($retired | Where-Object { Test-Path -LiteralPath (Join-Path $case.Squad "agents/$_") }).Count -eq 0) '[update, a project without the five agents] it gets none of them'

    Write-Host '--- specrew update and the other files, as before ---'
    $nowNew = "---`n---`n`n# What the newer version ships`n"
    $case = New-Case -NewTemplates @{ 'identity/now.md' = $nowNew; 'identity/wisdom.md' = "# Wisdom, newer`n"; 'agents/planner/charter.md' = "# Planner, newer`n" } -ProjectFiles @{ 'identity/now.md' = "Our focus.`n"; 'identity/wisdom.md' = 'AS SHIPPED'; 'agents/planner/charter.md' = 'AS SHIPPED' }
    $null = Invoke-Refresh $case
    Check ((Read-Text (Join-Path $case.Squad 'identity/now.md')) -match '^<<<<<<< user-version' -and @(Get-ChildItem -LiteralPath $case.Artifacts -Filter '*now.md.conflict' -ErrorAction SilentlyContinue).Count -eq 1) '[update, now.md edited] it still gets the conflict block and the review file'
    Check ((Read-Text (Join-Path $case.Squad 'identity/wisdom.md')) -ceq "# Wisdom, newer`n" -and (Read-Text (Join-Path $case.Squad 'agents/planner/charter.md')) -ceq "# Planner, newer`n") '[update, unedited files] they are still updated'
    $case = New-Case -OldTemplates @{ 'identity/old.md' = "Old.`n" } -ProjectFiles @{ 'identity/old.md' = 'AS SHIPPED' }
    $null = Invoke-Refresh $case
    Check (-not (Test-Path -LiteralPath (Join-Path $case.Squad 'identity/old.md'))) '[update, another file no longer shipped] it is still removed when unedited'

    Write-Host '--- specrew init ---'
    $project = Join-Path $base 'init-force'
    Write-File (Join-Path $project '.squad/agents/planner/history.md') $edited
    Write-File (Join-Path $project '.squad/agents/planner/charter.md') "Our own planner.`n"
    Invoke-InitCopy $project $true $true
    Check ([IO.File]::ReadAllText((Join-Path $project '.squad/agents/planner/history.md')) -ceq $edited) '[init -Force, a history edited] it is byte for byte as it was'
    Check ((Get-Hash (Join-Path $project '.squad/agents/planner/charter.md')) -ceq (Get-Hash (Join-Path $repoRoot 'templates/squad/agents/planner/charter.md'))) '[init -Force, a charter edited] it is still overwritten (E126, documented)'
    foreach ($way in @('the templates alone', 'after the fallback scaffold')) {
        $project = Join-Path $base ('init-new-' + $way.Length); [IO.Directory]::CreateDirectory($project) | Out-Null
        if ($way -match 'fallback') { Initialize-SquadFallbackScaffold -ProjectPath $project -PreviewOnly:$false }
        Invoke-InitCopy $project $false $false
        $found = @(Get-ChildItem -LiteralPath (Join-Path $project '.squad/agents') -Directory | ForEach-Object { $_.Name } | Sort-Object)
        Check (($found -join '|') -ceq ((@($agents.Keys) | Sort-Object) -join '|')) "[a new project, $way] it has the seven agents and no other ($($found -join ', '))"
        $wrong = @($agents.Keys | Where-Object { (Read-Text (Join-Path $project ".squad/agents/$_/history.md")) -cne (Get-Stub $agents[$_]) })
        Check ($wrong.Count -eq 0) "[a new project, $way] every history is the neutral one ($($wrong -join ', '))"
    }
    $runtime = Read-Text (Join-Path $repoRoot 'extensions/specrew-speckit/scripts/deploy-squad-runtime.ps1')
    $written = if ($runtime -match '(?s)\$historyContent = @"\n(.*?)\n"@') { $Matches[1].Replace('$($baselineRole.Name)', 'Planner') } else { '' }
    Check ($written.TrimEnd() -ceq (Get-Stub 'Planner').TrimEnd()) 'the runtime deployment writes the same neutral text'

    Write-Host '--- What the module ships ---'
    $shippedRoot = Join-Path $repoRoot 'templates/squad/agents'
    Check (((Get-ChildItem -LiteralPath $shippedRoot -Directory | ForEach-Object { $_.Name } | Sort-Object) -join '|') -ceq ((@($agents.Keys) | Sort-Object) -join '|')) 'the agent templates are the seven, and no other'
    foreach ($agent in $agents.Keys) {
        $path = Join-Path $shippedRoot "$agent/history.md"
        Check ((Read-Text $path) -ceq (Get-Stub $agents[$agent])) "the shipped history of $agent is the neutral text, nothing added"
        Check (@(Get-ChildItem -LiteralPath (Join-Path $shippedRoot $agent) -File | ForEach-Object { $_.Name } | Where-Object { $_ -cnotin @('charter.md', 'history.md') }).Count -eq 0) "$agent ships a charter and a history only"
    }
    $list = @((Import-PowerShellDataFile -LiteralPath (Join-Path $repoRoot 'Specrew.psd1')).FileList | ForEach-Object { ([string]$_).Replace('\', '/') })
    $listed = @($list | Where-Object { $_ -match '^templates/squad/agents/' } | Sort-Object)
    $expected = @(foreach ($agent in $agents.Keys) { "templates/squad/agents/$agent/charter.md"; "templates/squad/agents/$agent/history.md" }) | Sort-Object
    Check (($listed -join '|') -ceq ($expected -join '|')) 'the package list names those fourteen agent files and no other'

    # A real profile folder, on Windows, under WSL, on Linux and on macOS. The names below are placeholders and stay allowed; a new
    # one has to be added here by name, so a real one is seen.
    $placeholders = @('First', 'user', 'you', 'name.DOMAIN', 'NAME~1.DOM')
    $pattern = [regex]'(?:\b[A-Za-z]:|/mnt/[a-z])[\\/]+Users[\\/]+(?<n>[^\\/\s"''`<>|):;,]+)|(?<![\w.~$}-])/(?:home|Users)/(?<n>[^\\/\s"''`<>|):;,]+)'
    function Find-ProfilePaths([string]$Text) { return @($pattern.Matches($Text) | ForEach-Object { $_.Groups['n'].Value } | Where-Object { $_ -cnotin $placeholders -and $_ -notmatch '^[$%{*]' }) }
    foreach ($made in @('C:\Users\jdoe42\x', 'c:/Users/jdoe42/x', 'C:\\Users\\jdoe42\\x', '/mnt/c/Users/jdoe42/x', '/home/jdoe42/x', '/Users/jdoe42/x', 'file:///C:/Users/jdoe42/x')) { Check ((Find-ProfilePaths "see $made here") -contains 'jdoe42') "a made-up profile path is found: $made" }
    Check (@(Find-ProfilePaths 'C:\Users\First Last\x and /home/user/foo and $HOME/x').Count -eq 0) 'the placeholders are not reported'
    $leaks = @(foreach ($f in $list) { $p = Join-Path $repoRoot $f; if (Test-Path -LiteralPath $p -PathType Leaf) { $n = @(Find-ProfilePaths ([IO.File]::ReadAllText($p))).Count; if ($n) { "$f ($n)" } } })
    Check ($list.Count -gt 300 -and $leaks.Count -eq 0) "no shipped file holds a real profile path (of $($list.Count)) $($leaks -join ', ')"
}
finally { if (Test-Path -LiteralPath $base) { Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue } }
Write-Host "$($script:checks) checks, $($script:failures) failed"
if ($script:failures -gt 0) { exit 1 }
exit 0
