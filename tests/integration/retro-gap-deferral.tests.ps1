# Feature 207 iteration 002 T029 (FR-079) and T030 (FR-080): A GAP THE REVIEW FOUND IN A FINISHED REQUIREMENT CAN BE DEFERRED.
#
# What a human met on beta44, at the retro: the review record's Gap Ledger held a line that named a requirement and the
# finding that found the gap, deferred to a later release. Every task of the requirement was done; the gap was what the
# review found. The governance check asked for `defer requirement <id> to <destination>`. The human typed it, and the
# capture answered that every task tracing the requirement was done, so there was nothing to defer. The check asked for
# a line that the capture refused: no way through.
#
# Two rules are loosened and none is added:
#   - T029: a Gap Ledger line that names a requirement and a finding accepts the human's typed deferral of either. The
#     finding's deferral counts only when its entry names that finding; a line that names one of the two keeps its rule
#     and its message.
#   - T030: the typed requirement deferral is accepted when every task that traces the requirement is done. Its decision
#     entry says that the tasks were done and that a gap is deferred. When the tasks are only in an earlier iteration and
#     all done there, the entry is for the active iteration, whose review found the gap.
#
# Each line is taken from where the product writes it: the human's line goes through the prompt hook's capture and the
# turn end's landing in a child process, with the host's record of the typed message; the check is the no-gap closure
# rule of validate-governance.ps1, in a child process. The runners and the fixture are this file's own copies of the ones
# in tests/unit/review-stop-answers.Tests.ps1, whose lane has no room for more cases.

$ErrorActionPreference = 'Stop'
$script:Failures = 0
$script:Checks = 0
function Assert-True {
    param([bool]$Condition, [string]$Message)
    $script:Checks++
    if ($Condition) { Write-Host ('  PASS: ' + $Message) } else { Write-Host ('  FAIL: ' + $Message); $script:Failures++ }
}

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$utf8 = [Text.UTF8Encoding]::new($false)

. (Join-Path $repoRoot 'tests/support/private-test-home.ps1')
$homeState = Enter-SpecrewPrivateTestHome -Label 'retro-gap-deferral'
$Work = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('specrew-retro-gap-' + [guid]::NewGuid().ToString('N').Substring(0, 10))))
$envBefore = @{}
foreach ($name in @('USERPROFILE', 'HOME', 'TEMP', 'TMP', 'TMPDIR')) { $envBefore[$name] = [Environment]::GetEnvironmentVariable($name) }

Write-Host 'retro-gap-deferral'
try {
    $privateHome = Join-Path $Work 'home'; $privateTemp = Join-Path $Work 'tmp'
    New-Item -ItemType Directory -Path $privateHome, $privateTemp -Force | Out-Null
    $env:USERPROFILE = $privateHome; $env:HOME = $privateHome; $env:TEMP = $privateTemp; $env:TMP = $privateTemp; $env:TMPDIR = $privateTemp

    foreach ($dependency in @('HumanAuthorityStore', 'ConversationCaptureAccessor', 'ClassificationEngine', 'ProjectMetadataAccessor', 'HandoverStore')) {
        . (Join-Path $repoRoot ('scripts/internal/bootstrap/' + $dependency + '.ps1'))
    }
    . (Join-Path $repoRoot 'tests/support/cited-typed-turn.ps1')
    $ErrorActionPreference = 'Stop'

    # The human's line as the prompt hook captures it, and the turn end that writes its decision entry.
    $typedRunner = Join-Path $Work 'typed-runner.ps1'
    [IO.File]::WriteAllText($typedRunner, @'
param([string]$RepoRoot, [string]$Root, [string]$Text, [string]$MessageId, [string]$TranscriptPath)
$ErrorActionPreference = 'Stop'
foreach ($dependency in @('HumanAuthorityStore', 'ConversationCaptureAccessor', 'ClassificationEngine', 'ProjectMetadataAccessor', 'HandoverStore')) {
    . (Join-Path $RepoRoot ('scripts/internal/bootstrap/' + $dependency + '.ps1'))
}
. (Join-Path $RepoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
Invoke-SpecrewTypedAuthorityCapture -ProjectRoot $Root -Response $Text -HostKind 'claude' -SourceEvent 'UserPromptSubmit' `
    -MessageId $MessageId -SessionId 's1' -TurnOrigin 'typed-user' -TranscriptPath $TranscriptPath | Out-Null
Invoke-SpecrewItemDeferralLanding -ProjectRoot $Root | Out-Null
'@, $utf8)

    # The no-gap closure rule on a review record, as the governance check runs it at the retro.
    $gapRunner = Join-Path $Work 'gap-runner.ps1'
    [IO.File]::WriteAllText($gapRunner, @'
param([string]$RepoRoot, [string]$Root, [string]$ReviewPath, [string]$Iteration)
$ErrorActionPreference = 'Stop'
. (Join-Path $RepoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
$tokens = $null; $parseErrors = $null
$ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $RepoRoot 'extensions/specrew-speckit/scripts/validate-governance.ps1'), [ref]$tokens, [ref]$parseErrors)
foreach ($name in 'Get-ActiveGapLedgerLines', 'Test-NoGapClosurePolicy') {
    $fn = $ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name }, $true)
    . ([scriptblock]::Create($fn.Extent.Text))
}
$errors = [Collections.Generic.List[string]]::new()
Test-NoGapClosurePolicy -ReviewLines @([IO.File]::ReadAllLines($ReviewPath)) -ProjectRoot $Root -IterationDirectory (Join-Path $Root ('specs/001-fixture/iterations/' + $Iteration)) `
    -OverallVerdict 'accepted' -IterationStatus 'retro' -Errors $errors
ConvertTo-Json -InputObject @($errors) -Compress
'@, $utf8)

    # A project with feature 001-fixture. Each iteration is given as its plan's task rows; the last one is the active one.
    function New-RetroProject {
        param([string]$Name, [System.Collections.Specialized.OrderedDictionary]$Iterations, [string]$Ledger = "# Decisions Ledger`n")
        $root = Join-Path $Work $Name
        $featureRoot = Join-Path $root 'specs/001-fixture'
        New-Item -ItemType Directory -Path (Join-Path $root '.specrew'), (Join-Path $root '.squad') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $root '.specrew/config.yml') -Value "specrew_version: `"0.40.0`"`nbootstrap_mode: `"fixture`"" -Encoding UTF8
        [IO.File]::WriteAllText((Join-Path $root '.squad/decisions.md'), $Ledger, $utf8)
        $names = @($Iterations.Keys)
        foreach ($iterationName in $names) {
            $directory = Join-Path $featureRoot ('iterations/' + $iterationName)
            New-Item -ItemType Directory -Path $directory -Force | Out-Null
            $lines = @('# Plan', '', '## Tasks', '', '| Task | Title | Requirement | Status |', '| ---- | ----- | ----------- | ------ |') + @($Iterations[$iterationName])
            [IO.File]::WriteAllText((Join-Path $directory 'plan.md'), (($lines -join "`n") + "`n"), $utf8)
            $status = if ($iterationName -ceq $names[-1]) { 'retro' } else { 'complete' }
            [IO.File]::WriteAllText((Join-Path $directory 'state.md'), ("# State`n`n**Iteration Status**: {0}`n" -f $status), $utf8)
        }
        [IO.File]::WriteAllText((Join-Path $featureRoot 'spec.md'), "# Spec`n`n- **FR-001**: one`n- **FR-002**: two`n- **FR-003**: three`n", $utf8)
        $null = & git init -q -b 001-fixture $root 2>&1
        $null = & git -C $root -c user.name=fixture -c user.email=fixture@example.invalid commit -q --allow-empty -m init 2>&1
        return $root
    }

    function Send-RetroTypedLine {
        param([string]$Root, [string]$Text)
        $record = Add-SpecrewTestTypedTranscriptRecord -Text $Text -MessageId ('msg-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        $null = & pwsh -NoProfile -NonInteractive -File $typedRunner -RepoRoot $repoRoot -Root $Root -Text $Text -MessageId $record.MessageId -TranscriptPath $record.TranscriptPath 2>&1
    }

    # The ledger's entries, each a map of its `- **Field**: value` lines.
    function Get-RetroEntries {
        param([string]$Root)
        $text = [IO.File]::ReadAllText((Join-Path $Root '.squad/decisions.md')) -replace "`r`n", "`n"
        $entries = foreach ($block in @([regex]::Split($text, '(?m)^## ') | Select-Object -Skip 1)) {
            $map = @{}
            foreach ($match in [regex]::Matches($block, '(?m)^- \*\*(?<k>[^*]+)\*\*:[ ]?(?<v>.*)$')) { $map[$match.Groups['k'].Value] = $match.Groups['v'].Value.Trim() }
            $map
        }
        return @($entries)
    }

    function Get-RetroSaid {
        param([string]$Root)
        return [string](Get-SpecrewAuthorityNotRecordedDisclosure -ProjectRoot $Root -HostKind 'claude' -SessionId 's1')
    }

    # What the governance check refuses for a review record whose Gap Ledger holds these lines.
    function Get-RetroGapRefusals {
        param([string]$Root, [string]$Iteration, [string[]]$GapLines)
        $review = Join-Path $Root ('specs/001-fixture/iterations/{0}/review.md' -f $Iteration)
        [IO.File]::WriteAllText($review, ((@('# Review', '', '## Gap Ledger', '') + $GapLines + @('', '## Notes', '', 'Deferrals: .squad\decisions.md', '')) -join "`n"), $utf8)
        $json = & pwsh -NoProfile -NonInteractive -File $gapRunner -RepoRoot $repoRoot -Root $Root -ReviewPath $review -Iteration $Iteration
        return @((($json -join "`n") | ConvertFrom-Json) | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
    }

    # One defer entry of iteration 001, as the guarded writer writes its fields.
    function New-RetroLedger {
        param([string]$Affected, [string]$DeferredItem)
        $lines = @('# Decisions Ledger', '', ('## 2026-12-28T15:00:00Z {0} Deferred' -f [char]0x2014), '', '- **Decision ID**: defer-fixture', '- **Type**: defer',
            ('- **Affected Requirement**: {0}' -f $Affected), '- **Affected Iteration**: specs\001-fixture\iterations\001', '- **Approving Human**: the human, by typed line')
        if (-not [string]::IsNullOrWhiteSpace($DeferredItem)) { $lines += ('- **Deferred Item**: {0}' -f $DeferredItem) }
        return ((@($lines) + @('')) -join "`n")
    }

    $doneRows = @('| T001 | First | FR-001 | done |', '| T002 | Second | FR-001 | done |', '| T003 | Third | FR-002 | pending |')
    $oneIteration = [ordered]@{ '001' = $doneRows }
    $findingId = 'finding-00000000000000e1'
    $bothLine = ('- FR-001, the export does not retry (`{0}`): deferred to beta45.' -f $findingId)

    # ---- T029 (FR-079): a line that names a requirement and a finding accepts the deferral of either ---------------------
    Write-Host ''
    Write-Host '-- T029: the Gap Ledger line names a requirement and a finding'

    $project = New-RetroProject -Name 'gap-finding' -Iterations $oneIteration -Ledger (New-RetroLedger -Affected '(none)' -DeferredItem ('finding ' + $findingId))
    $refusals = @(Get-RetroGapRefusals -Root $project -Iteration '001' -GapLines @($bothLine))
    Assert-True ($refusals.Count -eq 0) ("the human's deferral of the finding, typed at the review stop, answers for the line ({0} refused: {1})" -f $refusals.Count, ($refusals -join ' | '))

    $project = New-RetroProject -Name 'gap-requirement' -Iterations $oneIteration -Ledger (New-RetroLedger -Affected 'FR-001' -DeferredItem 'requirement FR-001')
    $refusals = @(Get-RetroGapRefusals -Root $project -Iteration '001' -GapLines @($bothLine))
    Assert-True ($refusals.Count -eq 0) ("the human's deferral of the requirement answers for the line, as before ({0} refused)" -f $refusals.Count)

    # Neither is deferred: an entry for another requirement is in the ledger. A second line names a requirement alone.
    $project = New-RetroProject -Name 'gap-neither' -Iterations $oneIteration -Ledger (New-RetroLedger -Affected 'FR-002' -DeferredItem 'requirement FR-002')
    $refusals = @(Get-RetroGapRefusals -Root $project -Iteration '001' -GapLines @($bothLine, '- FR-003 gap: deferred to beta45.'))
    $forBoth = @($refusals | Where-Object { $_ -match 'Deferred gap for FR-001 ' })
    $forOne = @($refusals | Where-Object { $_ -match 'Deferred gap for FR-003 ' })
    Assert-True ($refusals.Count -eq 2 -and $forBoth.Count -eq 1 -and $forOne.Count -eq 1) ("with neither deferred the line is refused once ({0} refusals: {1})" -f $refusals.Count, ($refusals -join ' | '))
    Assert-True ($forBoth.Count -eq 1 -and $forBoth[0] -match [regex]::Escape('defer requirement <id> to <destination>') -and $forBoth[0] -match [regex]::Escape($findingId) -and
        $forBoth[0] -match 'at the review stop') ("the refusal names the requirement line and says that the deferral of the finding, typed at the review stop, also answers ({0})" -f ($forBoth -join ' | '))
    Assert-True ($forOne.Count -eq 1 -and $forOne[0] -match [regex]::Escape('(the human types: defer requirement <id> to <destination>)') -and $forOne[0] -notmatch 'finding') (
        "a line that names a requirement alone keeps its message ({0})" -f ($forOne -join ' | '))

    # The limit of the loosening: the entry must name this finding. Another finding's deferral, or an entry from before
    # entries named their item (which answers for a line that names a finding alone), does not answer for this line.
    $project = New-RetroProject -Name 'gap-other-finding' -Iterations $oneIteration -Ledger (New-RetroLedger -Affected '(none)' -DeferredItem 'finding finding-00000000000000e2')
    $refusals = @(Get-RetroGapRefusals -Root $project -Iteration '001' -GapLines @($bothLine))
    Assert-True ($refusals.Count -eq 1) ("the deferral of another finding does not answer for the line ({0} refused)" -f $refusals.Count)
    $project = New-RetroProject -Name 'gap-unnamed-entry' -Iterations $oneIteration -Ledger (New-RetroLedger -Affected 'FR-002' -DeferredItem '')
    $refusals = @(Get-RetroGapRefusals -Root $project -Iteration '001' -GapLines @($bothLine))
    Assert-True ($refusals.Count -eq 1) ("an entry that names no item and another requirement does not answer for the line ({0} refused)" -f $refusals.Count)

    # ---- T030 (FR-080): the requirement deferral is accepted when every tracing task is done ----------------------------
    Write-Host ''
    Write-Host '-- T030: the human defers a requirement whose tasks are all done'

    $project = New-RetroProject -Name 'requirement-done' -Iterations $oneIteration
    Send-RetroTypedLine -Root $project -Text 'defer requirement FR-001 to beta45'
    $entries = @(Get-RetroEntries -Root $project)
    $said = Get-RetroSaid -Root $project
    Assert-True ($entries.Count -eq 1 -and [string]$entries[0]['Deferred Item'] -ceq 'requirement FR-001' -and [string]$entries[0]['Affected Requirement'] -ceq 'FR-001' -and
        [string]$entries[0]['Affected Iteration'] -ceq 'specs\001-fixture\iterations\001') ("the line is recorded as one decision for requirement FR-001 of the iteration ({0} entries; said: {1})" -f $entries.Count, $said)
    Assert-True ($said -notmatch 'nothing to defer' -and $said -notmatch 'was not recorded') ("the human is not told that there is nothing to defer (said: {0})" -f $said)
    $rationale = if ($entries.Count -eq 1) { [string]$entries[0]['Rationale'] } else { '' }
    Assert-True ($rationale -match 'every task that traces FR-001 was done' -and $rationale -match 'a gap') ("the decision says that the tasks were done and that a gap is deferred (Rationale: {0})" -f $rationale)
    $refusals = @(Get-RetroGapRefusals -Root $project -Iteration '001' -GapLines @('- FR-001 gap: deferred to beta45.'))
    Assert-True ($refusals.Count -eq 0) ("the governance check at the retro then passes the line that names the requirement ({0} refused: {1})" -f $refusals.Count, ($refusals -join ' | '))

    # The tasks are only in an earlier iteration, all done there; the active iteration's review found the gap.
    $project = New-RetroProject -Name 'requirement-done-earlier' -Iterations ([ordered]@{ '001' = @('| T001 | First | FR-001 | done |'); '002' = @('| T005 | Fifth | FR-002 | pending |') })
    Send-RetroTypedLine -Root $project -Text 'defer requirement FR-001 to beta45'
    $entries = @(Get-RetroEntries -Root $project)
    Assert-True ($entries.Count -eq 1 -and [string]$entries[0]['Affected Iteration'] -ceq 'specs\001-fixture\iterations\002') (
        "with the tasks done in an earlier iteration, the decision is for the active iteration, whose review found the gap ({0} entries; iteration: {1}; said: {2})" -f $entries.Count, $(if ($entries.Count -ge 1) { [string]$entries[0]['Affected Iteration'] } else { '' }), (Get-RetroSaid -Root $project))
    $refusals = @(Get-RetroGapRefusals -Root $project -Iteration '002' -GapLines @('- FR-001 gap: deferred to beta45.'))
    Assert-True ($refusals.Count -eq 0) ("and the active iteration's governance check passes the line ({0} refused: {1})" -f $refusals.Count, ($refusals -join ' | '))

    # Pinned, unchanged: open work in an earlier iteration is deferred there; a requirement with open tasks reads as before;
    # a task that is done is still refused.
    $project = New-RetroProject -Name 'requirement-open-earlier' -Iterations ([ordered]@{ '001' = @('| T001 | First | FR-001 | pending |'); '002' = @('| T005 | Fifth | FR-002 | pending |') })
    Send-RetroTypedLine -Root $project -Text 'defer requirement FR-001 to beta45'
    $entries = @(Get-RetroEntries -Root $project)
    Assert-True ($entries.Count -eq 1 -and [string]$entries[0]['Affected Iteration'] -ceq 'specs\001-fixture\iterations\001' -and [string]$entries[0]['Rationale'] -notmatch 'was done') (
        "a requirement with open tasks in an earlier iteration is deferred there, and its decision does not say the tasks were done ({0} entries)" -f $entries.Count)
    $project = New-RetroProject -Name 'task-done' -Iterations $oneIteration
    Send-RetroTypedLine -Root $project -Text 'defer task T001 to beta45'
    Assert-True (@(Get-RetroEntries -Root $project).Count -eq 0 -and (Get-RetroSaid -Root $project) -match 'already done') 'a task that is done is still refused: there is nothing to defer'
}
finally {
    Exit-SpecrewPrivateTestHome -State $homeState
    foreach ($name in $envBefore.Keys) { [Environment]::SetEnvironmentVariable($name, $envBefore[$name]) }
    try { if ([IO.Directory]::Exists($Work)) { Get-ChildItem -LiteralPath $Work -Recurse -Force -File | ForEach-Object { $_.Attributes = 'Normal' }; [IO.Directory]::Delete($Work, $true) } }
    catch { Write-Warning ("temporary folder not removed: {0}: {1}" -f $Work, $_.Exception.Message) }
}

Write-Host ''
if ($script:Failures -gt 0) { Write-Host ("retro-gap-deferral: {0} of {1} assertions FAILED" -f $script:Failures, $script:Checks); exit 1 }
Write-Host ("retro-gap-deferral: all {0} assertions pass" -f $script:Checks)
exit 0
