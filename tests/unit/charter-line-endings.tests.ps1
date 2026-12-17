# specrew-test-home: not-a-writer - builds its projects and a home of its own under the system temporary directory.
#
# Feature 207 E133: the marker beside a crew charter holds a hash of the file's bytes. When git wrote an untouched charter again with
# CRLF, the hash did not fit any more: specrew start called it "edited since Specrew wrote it" and stopped updating it. The hash is taken
# over the text with LF now, by one function for both writers and the check. The functions, the Copilot host and the runtime deployment
# are the real ones.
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
. (Join-Path $repoRoot 'hosts/_registry.ps1')
$deploy = Join-Path $repoRoot 'extensions/specrew-speckit/scripts/deploy-squad-runtime.ps1'
$utf8 = [Text.UTF8Encoding]::new($false)
$base = Join-Path ([IO.Path]::GetTempPath()) ('e133h-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
$saved = @{}; foreach ($name in @('SPECREW_USER_HOME_OVERRIDE', 'HOME', 'USERPROFILE')) { $saved[$name] = [Environment]::GetEnvironmentVariable($name) }
function Get-TextHash([string]$Text) { return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($utf8.GetBytes($Text))).ToLowerInvariant() }
function ConvertTo-Form([string]$Text, [string]$Form) {
    # The same text with LF, with CRLF, or with CRLF in its first two lines and LF after them, as init writes it on Windows.
    $lf = $Text.Replace("`r`n", "`n")
    if ($Form -ceq 'LF') { return $lf }
    if ($Form -ceq 'CRLF') { return $lf.Replace("`n", "`r`n") }
    return ([regex]"`n").Replace($lf, "`r`n", 2)
}
function Get-SidecarHash([string]$Path) { return [regex]::Match([IO.File]::ReadAllText("$Path.specrew-managed"), '(?m)^sha256: ([0-9a-f]{64})').Groups[1].Value }
function Write-Text([string]$Path, [string]$Text) { [IO.Directory]::CreateDirectory((Split-Path -Parent $Path)) | Out-Null; [IO.File]::WriteAllText($Path, $Text, $utf8) }
$charter = "# Planner`n`nPlan first.`n`nThen work.`n"
try {
    [IO.Directory]::CreateDirectory((Join-Path $base 'home')) | Out-Null
    foreach ($name in @($saved.Keys)) { [Environment]::SetEnvironmentVariable($name, (Join-Path $base 'home')) }

    Write-Host '--- The check: which files count as untouched ---'
    $file = Join-Path $base 'check/planner/charter.md'
    foreach ($written in @('LF', 'CRLF', 'mixed')) {
        foreach ($now in @('LF', 'CRLF', 'mixed')) {
            Write-Text $file (ConvertTo-Form $charter $written); Write-SpecrewManagedSidecar -Path $file
            [IO.File]::WriteAllText($file, (ConvertTo-Form $charter $now), $utf8)
            Check (Test-SpecrewManagedFile -Path $file) "[new marker, written with $written, now $now] untouched"
            foreach ($edit in @(@('a word', 'Plan first.', 'Plan later.'), @('the letter case', 'Plan first.', 'PLAN first.'), @('a CR alone', 'first.', "fir`rst."), @('a space at the end of a line', 'work.', 'work. '))) {
                [IO.File]::WriteAllText($file, (ConvertTo-Form $charter $now).Replace($edit[1], $edit[2]), $utf8)
                Check (-not (Test-SpecrewManagedFile -Path $file)) "[new marker, written with $written, now $now, edited: $($edit[0])] an edit"
            }
            # The marker an earlier Specrew wrote: the hash of the bytes.
            $old = ConvertTo-Form $charter $written
            [IO.File]::WriteAllText("$file.specrew-managed", "Specrew wrote it.`nsha256: $(Get-TextHash $old)`n", $utf8)
            [IO.File]::WriteAllText($file, (ConvertTo-Form $charter $now), $utf8)
            $expected = $written -ceq 'LF' -or $written -ceq $now
            Check ((Test-SpecrewManagedFile -Path $file) -eq $expected) "[old marker, written with $written, now $now] $(if ($expected) { 'untouched' } else { 'cannot be told, so it stays as it is' })"
            [IO.File]::WriteAllText($file, (ConvertTo-Form $charter $now).Replace('Plan first.', 'Plan later.'), $utf8)
            Check (-not (Test-SpecrewManagedFile -Path $file)) "[old marker, written with $written, now $now, edited] an edit"
        }
    }
    Write-Text $file $charter; Write-SpecrewManagedSidecar -Path $file; [IO.File]::WriteAllText($file, $charter.TrimEnd() + "`r", $utf8)
    Check (-not (Test-SpecrewManagedFile -Path $file)) '[a CR in place of a line end] an edit'
    [IO.File]::WriteAllText("$file.specrew-managed", "Specrew wrote it.`n", $utf8)
    Check (Test-SpecrewManagedFile -Path $file) '[a marker without a hash] Specrew''s, as before'

    Write-Host '--- The Copilot host at specrew start ---'
    $project = Join-Path $base 'start'; $canonical = Join-Path $project '.specrew/team/agents/planner.md'; $planner = Join-Path $project '.squad/agents/planner/charter.md'
    Write-Text $canonical $charter; Write-Text (Join-Path $project '.specrew/team/agents/reviewer.md') "# Reviewer`n"
    $planned = { param($run) [string](@($run.Actions | Where-Object { $_.Role -ceq 'planner' } | ForEach-Object { $_.Action }) -join ',') }
    $null = Install-CopilotCrewRuntime -ProjectPath $project
    Check ((Get-SidecarHash $planner) -ceq (Get-TextHash $charter)) 'the marker holds the hash of the text with LF'
    $crlf = ConvertTo-Form $charter 'CRLF'; [IO.File]::WriteAllText($planner, $crlf, $utf8)
    $r = Install-CopilotCrewRuntime -ProjectPath $project
    Check (@($r.Notices).Count -eq 0 -and (& $planned $r) -ceq 'preserved-managed') "[git wrote it with CRLF] no notice ($(& $planned $r))"
    Check ([IO.File]::ReadAllText($planner) -ceq $crlf) '[git wrote it with CRLF] it is not rewritten because of its line endings'
    $changed = $charter + "`nA new rule.`n"; [IO.File]::WriteAllText($canonical, $changed, $utf8)
    $r = Install-CopilotCrewRuntime -ProjectPath $project
    Check ((& $planned $r) -ceq 'updated' -and [IO.File]::ReadAllText($planner) -match 'A new rule') "[git wrote it with CRLF, then the canonical charter changed] it is updated ($(& $planned $r))"
    $mine = (ConvertTo-Form $changed 'CRLF').Replace('Then work.', 'Then rest.'); [IO.File]::WriteAllText($planner, $mine, $utf8); [IO.File]::WriteAllText($canonical, $charter, $utf8)
    $r = Install-CopilotCrewRuntime -ProjectPath $project
    Check (@($r.Notices).Count -eq 1 -and [string]$r.Notices[0] -match 'edited since Specrew wrote it' -and [IO.File]::ReadAllText($planner) -ceq $mine) '[git wrote it with CRLF, then someone edited it] the notice, and the edit stays'

    Write-Host '--- The runtime deployment, as at init and update ---'
    $project = Join-Path $base 'update'; $planner = Join-Path $project '.squad/agents/planner/charter.md'; $reviewer = Join-Path $project '.squad/agents/reviewer/charter.md'; $steward = Join-Path $project '.squad/agents/spec-steward/charter.md'
    [IO.Directory]::CreateDirectory((Join-Path $project '.squad/agents')) | Out-Null
    $run = { $o = & pwsh -NoProfile -NonInteractive -File $deploy -ProjectPath $project 2>&1; if ($LASTEXITCODE -ne 0) { throw "deploy-squad-runtime: exit $LASTEXITCODE $($o | Select-Object -Last 3)" } }
    & $run
    $first = [IO.File]::ReadAllText($planner)
    Check ((Get-SidecarHash $planner) -ceq (Get-TextHash $first.Replace("`r`n", "`n"))) 'its marker holds the hash of the text with LF'
    Check ((Get-SpecrewManagedSidecarContent -Path $planner) -ceq [IO.File]::ReadAllText("$planner.specrew-managed")) 'both writers write the same marker'
    foreach ($path in @($planner, $reviewer, $steward)) { [IO.File]::WriteAllText($path, (ConvertTo-Form ([IO.File]::ReadAllText($path)) 'CRLF'), $utf8) }
    $crlf = [IO.File]::ReadAllText($planner)
    Check (Test-SpecrewManagedFile -Path $planner) '[git wrote it with CRLF] untouched'
    [IO.File]::AppendAllText($reviewer, "My rule.`r`n", $utf8); $mark = Get-SidecarHash $reviewer
    # An untouched charter with an older block, and the marker for that text: what an update to a newer Specrew meets.
    $older = [IO.File]::ReadAllText($steward).Replace('<!-- <<< specrew-managed directives', "An older line.`r`n<!-- <<< specrew-managed directives"); [IO.File]::WriteAllText($steward, $older, $utf8)
    [IO.File]::WriteAllText("$steward.specrew-managed", "Specrew wrote it.`nsha256: $(Get-TextHash $older.Replace("`r`n", "`n"))`n", $utf8)
    & $run
    Check ([IO.File]::ReadAllText($planner) -ceq $crlf) '[untouched, CRLF] the second run does not rewrite it because of its line endings'
    Check (Test-SpecrewManagedFile -Path $planner) '[untouched, CRLF] it is still Specrew''s'
    Check ((Get-SidecarHash $reviewer) -ceq $mark -and -not (Test-SpecrewManagedFile -Path $reviewer) -and [IO.File]::ReadAllText($reviewer) -match 'My rule') '[edited, CRLF] the edit stays, and the marker is not renewed'
    Check ([IO.File]::ReadAllText($steward) -notmatch 'An older line' -and (Test-SpecrewManagedFile -Path $steward)) '[untouched, CRLF, the block changed] the new block is written and the marker is renewed'

    Write-Host '--- One function ---'
    foreach ($script in @('hosts/_team-canonical.ps1', 'extensions/specrew-speckit/scripts/deploy-squad-runtime.ps1')) {
        $ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $repoRoot $script), [ref]$null, [ref]$null)
        $calls = @($ast.FindAll({ param($node) $node -is [Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() })
        Check (@($calls | Where-Object { $_ -ceq 'Get-FileHash' }).Count -eq 0 -and @($calls | Where-Object { $_ -cin @('Get-SpecrewManagedFileHash', 'Test-SpecrewManagedFileUnchanged') }).Count -ge 2) "$script has no hash of its own for a charter"
    }
}
finally {
    foreach ($name in @($saved.Keys)) { [Environment]::SetEnvironmentVariable($name, $saved[$name]) }
    if (Test-Path -LiteralPath $base) { Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue }
}
Write-Host "$($script:checks) checks, $($script:failures) failed"
if ($script:failures -gt 0) { exit 1 }
exit 0
