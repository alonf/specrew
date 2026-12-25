# specrew-test-home: not-a-writer - builds its projects under the system temporary directory and reads the repository.
#
# Feature 207 E131: specrew update stopped part of the way when a project did not have a template file that the new version changed, or
# had it empty. The functions are taken from the script; update itself is not run.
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
$isFunction = { param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst] }
$wanted = @('Get-TemplateRefreshMappings', 'Get-TemplateInventory', 'Get-NullableFileContent', 'Get-FileSha256', 'Test-SameTemplateText', 'ConvertTo-ProjectLineEndings', 'Get-TemplateArtifactBaseName', 'Ensure-ParentDirectory', 'Format-ConflictArtifactContent', 'Format-DeletionArtifactContent', 'Get-TemplateChangeClassification', 'Get-MissingTemplateDecision', 'Invoke-TemplateRefresh', 'Write-Utf8FileAtomic', 'Resolve-ProjectPath')
$code = foreach ($file in @('scripts/specrew-update.ps1', 'extensions/specrew-speckit/scripts/shared-governance.ps1')) {
    [Management.Automation.Language.Parser]::ParseFile((Join-Path $repoRoot $file), [ref]$null, [ref]$null).FindAll($isFunction, $true) | Where-Object { $_.Name -cin $wanted } | ForEach-Object { $_.Extent.Text }
}
. ([scriptblock]::Create($code -join "`n"))
. (Join-Path $repoRoot 'scripts/init/template-deploy.ps1')
$base = Join-Path ([IO.Path]::GetTempPath()) ('e131-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
$script:made = 0
function Invoke-Files([hashtable]$Old, [hashtable]$New, [hashtable]$Has) {
    # The same with named files: what the older module shipped, what the newer one ships, what the project has.
    $script:made++; $root = Join-Path $base $script:made
    foreach ($side in @(@('old/templates', $Old), @('new/templates', $New), @('project', $Has))) {
        [IO.Directory]::CreateDirectory((Join-Path $root $side[0])) | Out-Null
        foreach ($k in $side[1].Keys) { $path = Join-Path $root "$($side[0])/$k"; [IO.Directory]::CreateDirectory((Split-Path -Parent $path)) | Out-Null; [IO.File]::WriteAllText($path, $side[1][$k], $utf8) }
    }
    $project = Join-Path $root 'project'; $before = @(Get-ChildItem -LiteralPath $project -File -Recurse -Force | ForEach-Object { $_.FullName })
    $stopped = ''; $actions = @()
    try { $actions = @(Invoke-TemplateRefresh -ProjectPath $project -CurrentRoot (Join-Path $root 'new') -PreviousRoot (Join-Path $root 'old') -CurrentVersion '2.0.0' -ProjectVersion '1.0.0' 3>$null) } catch { $stopped = [string]$_.Exception.Message }
    $added = @(Get-ChildItem -LiteralPath $project -File -Recurse -Force | Where-Object { $_.FullName -notin $before } | ForEach-Object { [IO.Path]::GetRelativePath($project, $_.FullName).Replace('\', '/') } | Sort-Object)
    return [pscustomobject]@{ Stopped = $stopped; Added = ($added -join ','); Lines = @($actions | Where-Object { $_.Action -ceq 'template-not-restored' } | ForEach-Object { [string]$_.Detail }) }
}
function Invoke-Case([AllowNull()]$Old, [AllowNull()]$New, [AllowNull()]$Project, [string]$ProjectVersion = '1.0.0') {
    # One template file in the older module, in the newer one and in the project; $null means it is not there. A second file that sorts
    # after it shows whether the update went on.
    $script:made++; $root = Join-Path $base $script:made
    $write = { param($path, $text) if ($null -ne $text) { [IO.Directory]::CreateDirectory((Split-Path -Parent $path)) | Out-Null; [IO.File]::WriteAllText($path, [string]$text, $utf8) } }
    foreach ($row in @(@('old/templates/squad', $Old, "one`n"), @('new/templates/squad', $New, "two`n"), @('project/.squad', $Project, "one`n"))) {
        & $write (Join-Path $root "$($row[0])/identity/now.md") $row[1]; & $write (Join-Path $root "$($row[0])/identity/wisdom.md") $row[2]
    }
    $stopped = ''; $actions = @()
    try { $actions = @(Invoke-TemplateRefresh -ProjectPath (Join-Path $root 'project') -CurrentRoot (Join-Path $root 'new') -PreviousRoot (Join-Path $root 'old') -CurrentVersion '2.0.0' -ProjectVersion $ProjectVersion 3>$null) } catch { $stopped = [string]$_.Exception.Message }
    $path = Join-Path $root 'project/.squad/identity/now.md'
    $review = Join-Path $root 'project/.specrew/template-conflicts'
    return [pscustomobject]@{
        Stopped = $stopped; WentOn = ([IO.File]::ReadAllText((Join-Path $root 'project/.squad/identity/wisdom.md')) -ceq "two`n")
        Text = $(if (Test-Path -LiteralPath $path -PathType Leaf) { [IO.File]::ReadAllText($path) } else { $null })
        Action = [string](@($actions | Where-Object { [string]$_.Template -match 'now\.md$' } | ForEach-Object { $_.Action }) -join ',')
        Review = @(if (Test-Path -LiteralPath $review) { Get-ChildItem -LiteralPath $review -File }).Count
    }
}
try {
    $r = Invoke-Case "old`n" "new`n" $null
    Check ($r.Stopped -eq '' -and $r.WentOn) "[missing, the template changed] the update goes on $($r.Stopped)"
    Check ($r.Text -ceq "new`n" -and $r.Review -eq 0) '[missing, the template changed] the file is written, with no review file'
    $r = Invoke-Case "old`n" "new`n" ''
    Check ($r.Stopped -eq '' -and $r.WentOn) "[empty, the template changed] the update goes on $($r.Stopped)"
    Check ([string]$r.Text -match '(?s)^<<<<<<< user-version.*=======\r?\nnew\n>>>>>>> module-version' -and $r.Review -eq 1) '[empty, the template changed] it is handled as a file the user edited: the block and the review file'
    $r = Invoke-Case "old`n" "old`n" $null
    Check ($r.Stopped -eq '' -and $r.WentOn -and $null -eq $r.Text) '[missing, the template unchanged] a file someone removed does not come back'
    Check ($r.Action -ceq 'template-not-restored') "[missing, the template unchanged] the summary has one line for it (got '$($r.Action)')"
    $r = Invoke-Case "old`n" "old`n" ''
    Check ($r.Stopped -eq '' -and $r.Text -ceq '' -and $r.Review -eq 0) '[empty, the template unchanged] it stays empty'
    $r = Invoke-Case $null "new`n" $null
    Check ($r.Stopped -eq '' -and $r.Text -ceq "new`n" -and $r.Action -ceq 'template-added') "[a new template] it is written and reported as added (got $($r.Action))"
    $r = Invoke-Case $null "new`n" "new`n"
    Check ($r.Text -ceq "new`n" -and $r.Review -eq 0) '[a new template, the project has the same file] nothing is written into it'
    $r = Invoke-Case $null "new`n" "mine`n"
    Check ([string]$r.Text -match '^<<<<<<< user-version' -and $r.Review -eq 1) '[a new template, the project has its own file] the block and the review file, as before'
    $r = Invoke-Case "old`n" "new`n" "old`n"
    Check ($r.Text -ceq "new`n" -and $r.Action -ceq 'template-updated') '[unedited, the template changed] it is updated, as before'
    $r = Invoke-Case "old`n" "new`n" "mine`n"
    Check ([string]$r.Text -match '(?s)^<<<<<<< user-version.*mine.*=======' -and $r.Review -eq 1) '[edited, the template changed] the block and the review file, as before'
    $r = Invoke-Case "old`n" "old`n" "mine`n"
    Check ($r.Text -ceq "mine`n" -and $r.Review -eq 0) '[edited, the template unchanged] left alone, as before'

    Write-Host '--- Only the letter case, or a character that does not show, differs ---'
    foreach ($row in @(@('letter case', "Keep this`n", "KEEP this`n"), @('a character that does not show', "Keep this`n", "Keep$([char]0x200b) this`n"))) {
        $what, $plain, $other = $row
        $r = Invoke-Case $plain "new`n" $other
        Check ($r.Text -cne "new`n" -and $r.Text.Contains($other.Trim(), [StringComparison]::Ordinal) -and $r.Review -eq 1) "[$what, the user's edit] it is an edit: the block and the review file (got '$($r.Action)')"
        $r = Invoke-Case $plain $other $plain
        Check ([string]::Equals($r.Text, $other, [StringComparison]::Ordinal) -and $r.Review -eq 0) "[$what, the template's change] it is delivered (got '$($r.Action)')"
        $r = Invoke-Case $plain $other $null
        Check ([string]::Equals($r.Text, $other, [StringComparison]::Ordinal)) "[$what, the template's change, the file missing] it is written (got '$($r.Action)')"
        $r = Invoke-Case $null $plain $other
        Check ($null -ne $r.Text -and $r.Review -eq 1) "[$what, a new template, the project has its own file] the block and the review file (got '$($r.Action)')"
    }
    Write-Host '--- An agent the project removed ---'
    $old = @{ 'squad/agents/ralph/charter.md' = "charter`n"; 'squad/agents/ralph/history.md' = "old`n" }
    $new = @{ 'squad/agents/ralph/charter.md' = "charter`n"; 'squad/agents/ralph/history.md' = "new`n" }
    $r = Invoke-Files $old $new @{ '.squad/team.md' = "# Team`n" }
    Check ($r.Stopped -eq '' -and $r.Added -eq '') "[the whole folder is missing] none of its files is written, also not the changed one (added: $($r.Added)) $($r.Stopped)"
    Check ($r.Lines.Count -eq 2 -and @($r.Lines | Where-Object { $_ -match 'ralph\\(charter|history)\.md is missing in this project and was not restored' }).Count -eq 2) '[the whole folder is missing] the summary has one line for each'
    $r = Invoke-Files $old $new @{ '.squad/agents/ralph/charter.md' = "charter`n" }
    Check ($r.Stopped -eq '' -and $r.Added -ceq '.squad/agents/ralph/history.md') "[the folder is there, one file is missing] the changed file is written (added: $($r.Added)) $($r.Stopped)"
    $r = Invoke-Files @{} $new @{ '.squad/team.md' = "# Team`n" }
    Check ($r.Added -ceq '.squad/agents/ralph/charter.md,.squad/agents/ralph/history.md') '[an agent that is new in this version] its files are written'

    Write-Host '--- What the project does not have on purpose ---'
    $old = @{ 'squad/identity/now.md' = "old`n"; 'specify/templates/plan-template.md' = "old`n" }; $new = @{ 'squad/identity/now.md' = "new`n"; 'squad/identity/more.md' = "new`n"; 'specify/templates/plan-template.md' = "new`n" }
    $r = Invoke-Files $old $new @{ '.specify/memory/constitution.md' = "x`n" }
    Check ($r.Stopped -eq '' -and $r.Added -ceq '.specify/templates/plan-template.md') "[no .squad folder] it is not created (added: $($r.Added)) $($r.Stopped)"
    $old = @{ 'github/workflows/a.yml' = "old`n" }; $new = @{ 'github/workflows/a.yml' = "new`n"; 'github/workflows/b.yml' = "new`n" }
    $r = Invoke-Files $old $new @{ '.specrew/repository-governance.yml' = "provider: azure-devops`n"; '.github/skills/x/SKILL.md' = "x`n" }
    Check ($r.Stopped -eq '' -and $r.Added -eq '' -and $r.Lines.Count -eq 0) "[a project on another forge] it gets no GitHub workflow, as from init (added: $($r.Added)) $($r.Stopped)"
    $r = Invoke-Files $old $new @{ '.specrew/repository-governance.yml' = "provider: github`n" }
    Check ($r.Added -ceq '.github/workflows/a.yml,.github/workflows/b.yml') "[a project on GitHub] it gets them (added: $($r.Added)) $($r.Stopped)"
    Check ([IO.File]::ReadAllText((Join-Path $repoRoot 'scripts/specrew-update.ps1')) -match "(?m)^\. \`$templateDeployHelperPath") 'update loads the provider check it uses'
}
finally { if (Test-Path -LiteralPath $base) { Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue } }
Write-Host "$($script:checks) checks, $($script:failures) failed"
if ($script:failures -gt 0) { exit 1 }
exit 0
