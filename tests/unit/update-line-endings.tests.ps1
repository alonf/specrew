# specrew-test-home: not-a-writer - builds its projects under the system temporary directory and reads the repository.
#
# Feature 207 E133: specrew update took a difference only in line endings for an edit. specrew init sets core.autocrlf in the project, so
# on Windows git writes the project's template files with CRLF while the module ships LF: an untouched file got conflict markers, and an
# untouched file of a retired template was kept. The functions are taken from the script; update itself is not run.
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
$parts = [Collections.Generic.List[string]]::new()
foreach ($file in @('scripts/specrew-update.ps1', 'extensions/specrew-speckit/scripts/shared-governance.ps1')) {
    $found = [Management.Automation.Language.Parser]::ParseFile((Join-Path $repoRoot $file), [ref]$null, [ref]$null).FindAll($isFunction, $true)
    if ($file -match 'shared-governance') { $found = $found | Where-Object { $_.Name -cin @('Write-Utf8FileAtomic', 'Resolve-ProjectPath') } }
    foreach ($f in $found) { $parts.Add($f.Extent.Text) }
}
. ([scriptblock]::Create($parts -join "`n"))
. (Join-Path $repoRoot 'scripts/init/template-deploy.ps1')
$base = Join-Path ([IO.Path]::GetTempPath()) ('e133-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
$script:made = 0
function Get-Endings([AllowNull()][string]$Text) {
    $crlf = [regex]::Matches($Text, "`r`n").Count
    return 'crlf={0} lf={1}' -f $crlf, ([regex]::Matches($Text, "`n").Count - $crlf)
}
function Invoke-Case([AllowNull()]$Old, [AllowNull()]$New, [AllowNull()]$Project, [switch]$ThroughGit) {
    # One template file in the older module, in the newer one ($null: retired) and in the project. -ThroughGit: the project's file is
    # committed and written again by git with core.autocrlf=true, as after a checkout or a branch switch on Windows.
    $script:made++; $root = Join-Path $base $script:made; $projectRoot = Join-Path $root 'project'
    $path = Join-Path $projectRoot '.squad/identity/now.md'
    foreach ($row in @(@('old/templates/squad/identity', $Old), @('new/templates/squad/identity', $New), @('project/.squad/identity', $Project))) {
        $folder = Join-Path $root $row[0]; [IO.Directory]::CreateDirectory($folder) | Out-Null
        if ($null -ne $row[1]) { [IO.File]::WriteAllText((Join-Path $folder 'now.md'), [string]$row[1], $utf8) }
    }
    $status = ''
    if ($ThroughGit) {
        & git -C $projectRoot init --quiet 2>$null
        foreach ($pair in @(@('core.autocrlf', 'true'), @('core.safecrlf', 'false'), @('user.name', 'Test'), @('user.email', 'test@example.com'))) { & git -C $projectRoot config $pair[0] $pair[1] }
        & git -C $projectRoot add -A; & git -C $projectRoot commit --quiet -m project
        Remove-Item -LiteralPath $path; & git -C $projectRoot checkout --quiet -- .squad
        $status = @(& git -C $projectRoot status --porcelain) -join ';'
    }
    $before = if (Test-Path -LiteralPath $path -PathType Leaf) { [IO.File]::ReadAllText($path) } else { $null }
    $actions = @(Invoke-TemplateRefresh -ProjectPath $projectRoot -CurrentRoot (Join-Path $root 'new') -PreviousRoot (Join-Path $root 'old') -CurrentVersion '2.0.0' -ProjectVersion '1.0.0' 3>$null)
    $review = Join-Path $projectRoot '.specrew/template-conflicts'
    $reviews = @(if (Test-Path -LiteralPath $review) { Get-ChildItem -LiteralPath $review -File })
    return [pscustomobject]@{
        Before = $before; Status = $status; Review = $reviews.Count
        ReviewText = $(if ($reviews.Count -gt 0) { [IO.File]::ReadAllText($reviews[0].FullName) } else { '' })
        Text = $(if (Test-Path -LiteralPath $path -PathType Leaf) { [IO.File]::ReadAllText($path) } else { $null })
        Action = [string](@($actions | ForEach-Object { $_.Action }) -join ',')
    }
}
$old = "# Now`n`none`ntwo`n"; $new = "# Now`n`none`nTHREE`nfour`n"; $mine = "# Now`n`none`nmine`n"
$crlf = { param($text) $text.Replace("`n", "`r`n") }
try {
    Write-Host '--- A project whose files git wrote with CRLF ---'
    $r = Invoke-Case $old $new $old -ThroughGit
    Check ($r.Before -ceq (& $crlf $old) -and $r.Status -eq '') "[setup] git wrote the file with CRLF and reports no change ($(Get-Endings $r.Before), status '$($r.Status)')"
    Check ($r.Action -ceq 'template-updated' -and $r.Review -eq 0) "[untouched, the template changed] it is updated, with no review file (got '$($r.Action)', $($r.Review))"
    Check ($r.Text -ceq (& $crlf $new)) "[untouched, the template changed] the new text is written with CRLF ($(Get-Endings $r.Text))"
    $r = Invoke-Case $old $old $old -ThroughGit
    Check ($r.Text -ceq (& $crlf $old) -and $r.Action -eq '' -and $r.Review -eq 0) "[untouched, the template unchanged] nothing happens (got '$($r.Action)')"
    $r = Invoke-Case $old $null $old -ThroughGit
    Check ($null -eq $r.Text -and $r.Action -ceq 'template-retired-removed' -and $r.Review -eq 0) "[untouched, the template retired] it is removed (got '$($r.Action)')"
    $r = Invoke-Case $null $new $new -ThroughGit
    Check ($r.Text -ceq (& $crlf $new) -and $r.Review -eq 0) "[a new template, the project has the same file] nothing is written into it (got '$($r.Action)')"
    $r = Invoke-Case $old $new $mine -ThroughGit
    Check ($r.Action -ceq 'template-conflict' -and $r.Text -match '(?s)^<<<<<<< user-version.*mine.*=======.*THREE.*>>>>>>> module-version') "[edited, the template changed] the block, as before (got '$($r.Action)')"
    Check ((Get-Endings $r.Text) -match '^crlf=[1-9]\d* lf=0$' -and $r.ReviewText -ceq $r.Text) "[edited, the template changed] all its lines end with CRLF, in the review file too ($(Get-Endings $r.Text))"
    $r = Invoke-Case $old $old $mine -ThroughGit
    Check ($r.Text -ceq (& $crlf $mine) -and $r.Review -eq 0) '[edited, the template unchanged] left alone'
    $r = Invoke-Case $old $null $mine -ThroughGit
    Check ($r.Text -ceq (& $crlf $mine) -and $r.Action -ceq 'template-retired-warning') "[edited, the template retired] kept, with the warning (got '$($r.Action)')"

    Write-Host '--- A project with LF ---'
    $r = Invoke-Case $old $new $old
    Check ($r.Text -ceq $new) "[untouched, the template changed] it is updated and stays LF ($(Get-Endings $r.Text))"
    $r = Invoke-Case $old $new $mine
    Check ((Get-Endings $r.Text) -match '^crlf=0 lf=[1-9]\d*$' -and $r.Review -eq 1) "[edited, the template changed] the block has LF only ($(Get-Endings $r.Text))"

    Write-Host '--- The module ships CRLF, the project has LF ---'
    $r = Invoke-Case (& $crlf $old) (& $crlf $new) $old
    Check ($r.Action -ceq 'template-updated' -and $r.Text -ceq $new) "[untouched, the template changed] it is updated and stays LF (got '$($r.Action)', $(Get-Endings $r.Text))"
    $r = Invoke-Case $old (& $crlf $old) $old
    Check ($r.Action -eq '' -and $r.Text -ceq $old) "[the template changed only its line endings] nothing is written (got '$($r.Action)')"
    $r = Invoke-Case $old (& $crlf $old) $null
    Check ($null -eq $r.Text -and $r.Action -ceq 'template-not-restored') "[the template changed only its line endings, someone removed the file] it does not come back (got '$($r.Action)')"

    Write-Host '--- A file with both kinds of line endings ---'
    $r = Invoke-Case $old $new "# Now`r`n`r`none`r`ntwo`n"
    Check ($r.Action -ceq 'template-updated' -and $r.Text -ceq (& $crlf $new)) "[most lines end with CRLF] it is written with CRLF (got '$($r.Action)', $(Get-Endings $r.Text))"
    $r = Invoke-Case $old $new "# Now`r`n`none`ntwo`n"
    Check ($r.Action -ceq 'template-updated' -and $r.Text -ceq $new) "[most lines end with LF] it is written with LF (got '$($r.Action)', $(Get-Endings $r.Text))"
    $r = Invoke-Case $old $new "# Now`r`n`r`none`ntwo`n"
    Check ($r.Action -ceq 'template-updated' -and $r.Text -ceq $new) "[as many of each] it is written with LF (got '$($r.Action)', $(Get-Endings $r.Text))"

    Write-Host '--- Everything else stays a difference ---'
    foreach ($row in @(@('a CR alone', "# Now`n`none`rtwo`n", "# Now`n`none`ntwo`n"), @('a space at the end of a line', $old, "# Now `n`none`ntwo`n"), @('the last line end is missing', $old, "# Now`n`none`ntwo"), @('letter case', $old, "# NOW`n`none`ntwo`n"))) {
        $r = Invoke-Case $row[1] $new $row[2]
        Check ($r.Action -ceq 'template-conflict') "[$($row[0])] it is an edit (got '$($r.Action)')"
        $r = Invoke-Case $row[1] $null $row[2]
        Check ($r.Action -ceq 'template-retired-warning' -and $r.Text -ceq $row[2]) "[$($row[0]), the template retired] it is an edit (got '$($r.Action)')"
    }
}
finally {
    if (Test-Path -LiteralPath $base) {
        Get-ChildItem -LiteralPath $base -Recurse -Force -File | Where-Object { $_.IsReadOnly } | ForEach-Object { $_.IsReadOnly = $false }
        Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
    }
}
Write-Host "$($script:checks) checks, $($script:failures) failed"
if ($script:failures -gt 0) { exit 1 }
exit 0
