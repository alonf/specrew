#requires -Version 7.0
# Feature 207 iteration 003 T006 to T009 (FR-091 to FR-094): the reviewer is told what the human already decided, a finding may
# name the earlier finding it reports again, a decision keeps while the place is unchanged, and a finding reported again is
# never shown as new. Every case enters at the command a consumer runs; the reviewer is a fixture, the target a real Git repo.

BeforeAll {
    . (Join-Path (Split-Path -Parent $PSScriptRoot) 'support/review-loop-project.ps1')
}

Describe 'Feature 207 iteration 003 T007: a finding may name the earlier finding it reports again (FR-092)' {
    # A reviewer that reports again what the human already decided had no way to say so: the candidate contract has no such
    # field, and one unknown field refuses the whole review. The field is earlier_finding_id. Its rule: an id that cannot
    # be matched exactly as written never closes, hides or changes a finding, and never costs the round.
    BeforeAll {
        function script:New-StopNamingRepo([string]$Name) {
            $repo = script:New-StopRepo -Root (Join-Path $TestDrive $Name)
            script:Set-StopBudgetGrant -Repo $repo -Total 3
            $null = script:Invoke-StopRound -Repo $repo -RunId 'run-name-1' -Kind findings
            $first = [string]@(Get-ReviewCampaignOpenFindings -StoreRoot $repo.store -CampaignId $script:CampaignId)[0].finding_id
            script:Add-StopFix -Repo $repo -Number 1
            return [pscustomobject]@{ repo = $repo; first = $first; report = (Join-Path $repo.store ('campaigns/{0}/runs/run-name-2/report.md' -f $script:CampaignId)) }
        }

        # The round counts, its finding is open as a new one beside the first, and nothing else moved.
        function script:Assert-StopRoundKept($Case, $Round, [string]$Because) {
            [string]$Round.result.validation | Should -BeExactly 'valid' -Because ($Because + ': ' + [string]$Round.result.failure_reason)
            [string]$Round.result.completion | Should -BeExactly 'complete' -Because $Because
            [bool]$Round.result.review_collected | Should -BeTrue -Because $Because
            @($Round.result.findings).Count | Should -Be 1 -Because $Because
            $open = @(Get-ReviewCampaignOpenFindings -StoreRoot $Case.repo.store -CampaignId $script:CampaignId | ForEach-Object { [string]$_.finding_id })
            $open.Count | Should -Be 2 -Because ('the finding is open beside the first one: ' + $Because)
            $open | Should -Contain $Case.first
            $open | Should -Contain ([string]$Round.result.findings[0].finding_id)
        }
    }

    It 'an id this review gave is kept with the stored finding' {
        $case = script:New-StopNamingRepo -Name 'name-known'
        $round = script:Invoke-StopNamingRound -Repo $case.repo -RunId 'run-name-2' -Value $case.first
        script:Assert-StopRoundKept $case $round 'naming an earlier finding is allowed'
        [string]$round.result.findings[0].earlier_finding_id | Should -BeExactly $case.first
        $stored = @(Get-ReviewAuthorityCampaignRunResults -StoreRoot $case.repo.store -CampaignId $script:CampaignId | Where-Object { [string]$_.run_id -ceq 'run-name-2' })[0]
        [string]$stored.findings[0].earlier_finding_id | Should -BeExactly $case.first -Because 'the stored result carries it'
        [IO.File]::ReadAllText($case.report) | Should -Match ([regex]::Escape(('| `{0}` | `{1}` | earlier finding of this review |' -f [string]$round.result.findings[0].finding_id, $case.first)))
    }

    It 'an id that cannot be matched is dropped, the finding opens as new, and the report names both: <name>' -ForEach @(
        @{ name = 'an unknown id'; kind = 'unknown' }, @{ name = 'the id of another review''s finding'; kind = 'other-campaign' }
        @{ name = 'the id in another case'; kind = 'case' }, @{ name = 'the id with a blank after it'; kind = 'blank-after' }
        @{ name = 'a number'; kind = 'number' }, @{ name = 'a list holding the id'; kind = 'list' }
        @{ name = 'an object'; kind = 'object' }, @{ name = 'a text longer than any id'; kind = 'long' }
    ) {
        $case = script:New-StopNamingRepo -Name ('name-' + $kind)
        $value = switch ($kind) {
            'unknown' { 'finding-0123456789abcdef' } 'case' { $case.first.ToUpperInvariant() } 'blank-after' { $case.first + ' ' }
            'number' { 42 } 'list' { , @($case.first) } 'object' { [pscustomobject]@{ id = $case.first } } 'long' { 'finding-' + ('a' * 300) }
            'other-campaign' {
                $other = Get-ReviewCampaignIdForIteration -FeatureId '001-demo' -IterationNumber '006'
                $source = @(Get-ReviewAuthorityCampaignRunResults -StoreRoot $case.repo.store -CampaignId $script:CampaignId)[0] | ConvertTo-Json -Depth 20 | ConvertFrom-Json -Depth 20
                $source.campaign_id = $other; $source.run_id = 'run-other-1'; $source.findings[0].finding_id = 'finding-00000000000000c6'
                $null = Publish-ReviewRunResultFact -StoreRoot $case.repo.store -CampaignId $other -RunId 'run-other-1' -Fact $source
                'finding-00000000000000c6'
            }
        }
        $round = script:Invoke-StopNamingRound -Repo $case.repo -RunId 'run-name-2' -Value $value
        script:Assert-StopRoundKept $case $round $name
        @($round.result.findings[0].PSObject.Properties.Name) | Should -Not -Contain 'earlier_finding_id' -Because 'what was not matched is not stored as a match'
        $shown = switch ($kind) { 'number' { '42' } 'list' { '["' + $case.first + '"]' } 'object' { '{"id":"' + $case.first + '"}' } 'long' { ('finding-' + ('a' * 56)) } default { [string]$value } }
        $row = [IO.File]::ReadAllLines($case.report) | Where-Object { $_.StartsWith(('| `{0}` | `' -f [string]$round.result.findings[0].finding_id)) }
        @($row).Count | Should -Be 1 -Because 'the report has one line for the finding and the id it gave'
        $row | Should -Match ([regex]::Escape($shown))
        $row | Should -Match 'unmatched'
    }

    It 'no id, an empty one or null is no id, and the report says nothing of it: <name>' -ForEach @(
        @{ name = 'no field'; kind = 'none' }, @{ name = 'empty'; kind = 'empty' }, @{ name = 'blanks'; kind = 'blanks' }, @{ name = 'null'; kind = 'null' }
    ) {
        $case = script:New-StopNamingRepo -Name ('name-' + $kind)
        $round = switch ($kind) {
            'none' { script:Invoke-StopNamingRound -Repo $case.repo -RunId 'run-name-2' -Without }
            'empty' { script:Invoke-StopNamingRound -Repo $case.repo -RunId 'run-name-2' -Value '' }
            'blanks' { script:Invoke-StopNamingRound -Repo $case.repo -RunId 'run-name-2' -Value '  ' }
            'null' { script:Invoke-StopNamingRound -Repo $case.repo -RunId 'run-name-2' -Value $null }
        }
        script:Assert-StopRoundKept $case $round $name
        @($round.result.findings[0].PSObject.Properties.Name) | Should -Not -Contain 'earlier_finding_id'
        [IO.File]::ReadAllText($case.report) | Should -Not -Match 'Earlier Findings Named'
    }

    It 'every other field stays strict: <name>' -ForEach @(
        @{ name = 'a number as the place'; edit = { param($p) $p.findings[0].location = 42 } }
        @{ name = 'a field nobody defined'; edit = { param($p) $p.findings[0] | Add-Member -NotePropertyName earlier_id -NotePropertyValue 'x' } }
        @{ name = 'the field beside the findings'; edit = { param($p) $p | Add-Member -NotePropertyName earlier_finding_id -NotePropertyValue 'x' } }
    ) {
        $case = script:New-StopNamingRepo -Name ('strict-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
        $round = script:Invoke-StopNamingRound -Repo $case.repo -RunId 'run-name-2' -Without -Also $edit
        [string]$round.result.validation | Should -BeExactly 'invalid'
        [bool]$round.result.review_collected | Should -BeFalse
    }

    It 'a stored finding whose earlier id is not an id is not readable as a result' {
        $case = script:New-StopNamingRepo -Name 'name-stored'
        $stored = @(Get-ReviewAuthorityCampaignRunResults -StoreRoot $case.repo.store -CampaignId $script:CampaignId)[0]
        $stored.findings[0] | Add-Member -NotePropertyName earlier_finding_id -NotePropertyValue $case.first
        (Test-ReviewAuthorityContractObject -ContractName ReviewResult -InputObject $stored).valid | Should -BeTrue
        foreach ($bad in @(42, 'not an id', '')) {
            $stored.findings[0].earlier_finding_id = $bad
            (Test-ReviewAuthorityContractObject -ContractName ReviewResult -InputObject $stored).valid | Should -BeFalse -Because "only the controller writes it ($bad)"
        }
    }
}

Describe 'Feature 207 iteration 003 T006: the reviewer is told what the human already decided (FR-091)' {
    # A finding the human deferred or dropped left the list the next reviewer is given, and nothing said it had been decided.
    # So the next round reported it again as new, and the human decided it again.
    BeforeAll {
        $script:DecidedHeading = 'Findings the human already decided.'
        $script:OpenHeading = 'Open findings from earlier rounds.'
    }
    BeforeEach { $script:StopScopes.Clear() }

    It 'one deferred and one dropped finding are given by id, title, place and decision, with the instruction' {
        $case = script:New-StopDecidedRepo -Name 'decided-both'
        $null = script:Invoke-StopRound -Repo $case.repo -RunId 'run-decided-2' -Kind clean
        $lines = @($script:StopScopes[-1] -split "\r?\n")
        $heading = @($lines | Where-Object { $_.StartsWith($script:DecidedHeading, [StringComparison]::Ordinal) })
        $heading.Count | Should -Be 1 -Because 'the decided findings stand under a heading of their own'
        $heading[0] | Should -BeExactly 'Findings the human already decided. Do not report any of these again unless the code at its place has changed and made it worse. If you report one again, give its id in earlier_finding_id.'
        $lines | Should -Contain ('- {0} (major) {1} at src/app.ps1:1: deferred to the next release' -f [string]$case.found[0].finding_id, [string]$case.found[0].title)
        $lines | Should -Contain ('- {0} (major) {1} at src/app.ps1:1: dropped by the human' -f [string]$case.found[1].finding_id, [string]$case.found[1].title)
        $script:StopScopes[-1] | Should -Not -Match ([regex]::Escape($script:OpenHeading)) -Because 'nothing is open'
    }

    It 'a finding still open stays in its own list, whose words and lines are as before' {
        $case = script:New-StopDecidedRepo -Name 'decided-one' -Decide @('drop')
        $null = script:Invoke-StopRound -Repo $case.repo -RunId 'run-decided-2' -Kind clean
        $scope = $script:StopScopes[-1]
        $open = @(Get-ReviewCampaignOpenFindings -StoreRoot $case.repo.store -CampaignId $script:CampaignId)
        $expected = Add-ReviewCampaignOpenFindingsToScope -ReviewScope 'X' -OpenFindings $open
        $scope.Contains($expected.Substring(1)) | Should -BeTrue -Because 'the open list is exactly what it was'
        $openPart = $scope.Substring($scope.IndexOf($script:OpenHeading), $scope.IndexOf($script:DecidedHeading) - $scope.IndexOf($script:OpenHeading))
        $openPart | Should -Match ([regex]::Escape([string]$case.found[1].finding_id))
        $openPart | Should -Not -Match ([regex]::Escape([string]$case.found[0].finding_id)) -Because 'a dropped finding is not asked about as an open one'
        $scope.Substring($scope.IndexOf($script:DecidedHeading)) | Should -Not -Match ([regex]::Escape([string]$case.found[1].finding_id))
    }

    It 'with nothing decided the scope says nothing of it, and a decision with no stored typed line is not one' {
        $case = script:New-StopDecidedRepo -Name 'decided-none' -Decide @()
        $null = Add-ReviewCampaignFindingDisposition -StoreRoot $case.repo.store -CampaignId $script:CampaignId -FindingKey ([string]$case.found[0].finding_id) -Answer drop `
            -AuthorizationRef 'typed-stop-answer:00000000000000000000000000000000' -ObservedAt ([DateTimeOffset]::UtcNow.ToString('o'))
        $null = script:Invoke-StopRound -Repo $case.repo -RunId 'run-decided-2' -Kind clean
        $script:StopScopes[-1] | Should -Not -Match ([regex]::Escape($script:DecidedHeading))
        foreach ($finding in $case.found) { $script:StopScopes[-1] | Should -Match ([regex]::Escape([string]$finding.finding_id)) -Because 'both are still open' }
    }

    It 'an answer on a finding the human already decided changes nothing, and the report says why' {
        $case = script:New-StopDecidedRepo -Name 'decided-answered'
        $round = script:Invoke-StopRound -Repo $case.repo -RunId 'run-decided-2' -Kind resolved
        [string]$round.result.validation | Should -BeExactly 'valid' -Because ([string]$round.result.failure_reason)
        @(Get-ReviewCampaignOpenFindings -StoreRoot $case.repo.store -CampaignId $script:CampaignId).Count | Should -Be 0
        $report = [IO.File]::ReadAllText((Join-Path $case.repo.store ('campaigns/{0}/runs/run-decided-2/report.md' -f $script:CampaignId)))
        foreach ($finding in $case.found) { $report | Should -Match ([regex]::Escape(('`{0}` | resolved | already decided by the human, so this answer changes nothing' -f [string]$finding.finding_id))) }
    }

    It 'the prompt every campaign reviewer is sent names the field and tells the two lists apart' {
        $prompt = [IO.File]::ReadAllText((Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/reviewer-candidate-prompt.md')) -replace '\s+', ' '
        $prompt | Should -Match 'and optional location and earlier_finding_id'
        $prompt | Should -Match 'earlier_finding_id = only when you report again a finding the review scope lists as already decided by the human: its id exactly as listed'
        $prompt | Should -Match 'are not open findings: do not answer them in finding_resolutions'
    }
}

Describe 'Feature 207 iteration 003 T008: a decision keeps while the place is unchanged (FR-093)' {
    # The human decided a finding; the next round reports it again and names it. It must not ask the human the same thing
    # twice while the code at its place is what it was, and must ask again as soon as it is not.
    BeforeAll {
        # Round 1 reports one finding at $Place (severity $Severity); the human answers it; $Change moves the files; round 2
        # reports one finding again. Returns what the campaign's ledger says then.
        function script:New-KeepCase([string]$Name, [string]$Decide = 'drop', [string]$Place = 'src/app.ps1:1', [string]$Severity = 'major', [scriptblock]$Change, [string]$AgainPlace = 'src/app.ps1:3', [string]$AgainSeverity = 'major', [switch]$Unnamed) {
            $repo = script:New-StopRepo -Root (Join-Path $TestDrive $Name)
            New-Item -ItemType Directory -Path (Join-Path $repo.root 'src/part') -Force | Out-Null
            foreach ($file in @('src/other.ps1', 'src/part/one.ps1')) { [IO.File]::WriteAllText((Join-Path $repo.root $file), "function Get-Part { 1 }`n", $script:Utf8) }
            script:Invoke-StopGit $repo.root @('add', '-A'); script:Invoke-StopGit $repo.root @('commit', '-qm', 'parts')
            script:Set-StopBudgetGrant -Repo $repo -Total 6
            $placeNow = $Place; $severityNow = $Severity
            $null = script:Invoke-StopNamingRound -Repo $repo -RunId 'run-keep-1' -Without -Also { param($p) $p.findings[0].location = $placeNow; $p.findings[0].severity = $severityNow }.GetNewClosure()
            $first = [string]@(Get-ReviewCampaignOpenFindings -StoreRoot $repo.store -CampaignId $script:CampaignId)[0].finding_id
            if ($Decide -ceq 'defer') { script:Add-StopTypedDecision -Repo $repo -FindingId $first -Destination 'the next release' }
            elseif ($Decide -ceq 'drop') { script:Add-StopTypedDecision -Repo $repo -FindingId $first }
            & $Change $repo.root
            script:Invoke-StopGit $repo.root @('add', '-A'); script:Invoke-StopGit $repo.root @('commit', '-qm', 'moved')
            return script:Add-KeepRound -Case ([pscustomobject]@{ repo = $repo; first = $first }) -RunId 'run-keep-2' -Names $(if ($Unnamed) { '' } else { $first }) -Place $AgainPlace -Severity $AgainSeverity
        }

        function script:Add-KeepRound($Case, [string]$RunId, [string]$Names, [string]$Place = 'src/app.ps1:3', [string]$Severity = 'major') {
            $placeNow = $Place; $severityNow = $Severity
            $round = script:Invoke-StopNamingRound -Repo $Case.repo -RunId $RunId -Value $Names -Also { param($p) $p.findings[0].location = $placeNow; $p.findings[0].severity = $severityNow }.GetNewClosure()
            [string]$round.result.completion | Should -BeExactly 'complete' -Because ([string]$round.result.failure_reason)
            return [pscustomobject]@{
                repo = $Case.repo; first = $Case.first; again = [string]$round.result.findings[0].finding_id
                open = @(Get-ReviewCampaignOpenFindings -StoreRoot $Case.repo.store -CampaignId $script:CampaignId)
                decided = @(Get-ReviewCampaignOpenFindings -StoreRoot $Case.repo.store -CampaignId $script:CampaignId -ClosedByTypedLine | ForEach-Object { [string]$_.finding_id })
            }
        }

        $script:ChangeElsewhere = { param($root) [IO.File]::WriteAllText((Join-Path $root 'src/new.ps1'), "function Get-New { 1 }`n", $script:Utf8) }
        $script:ChangeThere = { param($root) [IO.File]::WriteAllText((Join-Path $root 'src/app.ps1'), "function Get-Answer { 43 }`n", $script:Utf8) }
    }

    It 'a <_> finding reported again by its id, its place unchanged, does not open, and the sign-off opens' -ForEach @('drop', 'defer') {
        $case = script:New-KeepCase -Name ('keep-' + $_) -Decide $_ -Change $script:ChangeElsewhere
        $case.open.Count | Should -Be 0 -Because 'the human decided it and the code there is what it was'
        $case.decided | Should -Be @($case.first) -Because 'the decision is on the finding the human answered, and stands once'
        $signoff = script:Get-StopSignoff -Repo $case.repo
        [string]$signoff.reason | Should -BeExactly 'complete-current-follow-ups-only' -Because 'a round with nothing new to decide signs off'
        (Get-ReviewCampaignLoopState -StoreRoot $case.repo.store -CampaignId $script:CampaignId).ended_clean | Should -BeTrue
    }

    It 'it opens when the store tells nothing about the project: neither the typed line nor the place can be checked' {
        $case = script:New-KeepCase -Name 'keep-apart' -Change $script:ChangeElsewhere
        $case.open.Count | Should -Be 0
        $apart = Join-Path $TestDrive 'keep-store-apart'
        Copy-Item -LiteralPath $case.repo.store -Destination $apart -Recurse
        @(Get-ReviewCampaignOpenFindings -StoreRoot $apart -CampaignId $script:CampaignId | ForEach-Object { [string]$_.finding_id }) | Should -Contain $case.again
        Test-ReviewFindingPlaceUnchanged -ProjectRoot '' -Location 'src/app.ps1:1' -FromTree 'HEAD' -ToTree 'HEAD' | Should -BeFalse
    }

    It 'after a change at its place it opens, with the note that it was decided earlier' {
        $case = script:New-KeepCase -Name 'keep-changed' -Change $script:ChangeThere
        $case.open.Count | Should -Be 1
        [string]$case.open[0].finding_id | Should -BeExactly $case.again
        [string]$case.open[0].reported_again_note | Should -BeExactly ('reported again after a change; decided earlier as ' + $case.first)
        $case.decided | Should -Be @($case.first) -Because 'the earlier decision is not undone'
        [string](script:Get-StopSignoff -Repo $case.repo).reason | Should -Not -BeIn (@($script:Releasing) + 'complete-current-follow-ups-only')
    }

    It 'at a higher severity it opens on unchanged code, and the note names what was decided' {
        $case = script:New-KeepCase -Name 'keep-worse' -AgainSeverity blocking -Change $script:ChangeElsewhere
        $case.open.Count | Should -Be 1
        [string]$case.open[0].reported_again_note | Should -BeExactly ('reported again at a higher severity; decided earlier as ' + $case.first)
    }

    It 'it opens when <name>' -ForEach @(
        @{ name = 'it does not name the earlier finding'; with = @{ Unnamed = $true } }
        @{ name = 'its own place is a file the decided tree did not have'; with = @{ AgainPlace = 'src/new.ps1:1' } }
        @{ name = 'its own place is another file, which changed'; with = @{ AgainPlace = 'src/other.ps1:1' }; move = 'src/other.ps1' }
        @{ name = 'the earlier place named no tracked path'; with = @{ Place = 'the store reader' } }
        @{ name = 'one of two earlier places cannot be read'; with = @{ Place = 'src/app.ps1:1, src/gone.ps1:4' } }
        @{ name = 'the earlier place steps out of the project'; with = @{ Place = '../src/app.ps1:1' } }
        @{ name = 'the human never decided the earlier finding'; with = @{ Decide = 'none' }; also = 1 }
    ) {
        $arguments = @{} + $with; $moved = [string]$_['move']
        $change = if ($moved) { { param($root) [IO.File]::WriteAllText((Join-Path $root $moved), "function Get-Part { 2 }`n", [Text.UTF8Encoding]::new($false)) }.GetNewClosure() } else { $script:ChangeElsewhere }
        $case = script:New-KeepCase -Name ('opens-' + [guid]::NewGuid().ToString('N').Substring(0, 6)) -Change $change @arguments
        $case.open.Count | Should -Be (1 + [int]$_['also'])
        @($case.open | ForEach-Object { [string]$_.finding_id }) | Should -Contain $case.again
    }

    It 'the place is compared path by path: <name>' -ForEach @(
        @{ name = 'two files, the second changed'; place = 'src/app.ps1:1, src/other.ps1:1'; file = 'src/other.ps1'; opens = $true }
        @{ name = 'two files, a third changed'; place = 'src/app.ps1:1 and src/other.ps1:1-2'; file = 'src/third.ps1'; opens = $false }
        @{ name = 'a folder, a file inside it changed'; place = 'src/part'; file = 'src/part/one.ps1'; opens = $true }
        @{ name = 'a folder, a file beside it changed'; place = 'src/part/'; file = 'src/third.ps1'; opens = $false }
        @{ name = 'backslashes, a leading ./ and a line range'; place = '.\src\app.ps1:1-4'; file = 'src/third.ps1'; opens = $false }
    ) {
        $changed = $file
        $case = script:New-KeepCase -Name ('path-' + [guid]::NewGuid().ToString('N').Substring(0, 6)) -Place $place -Change { param($root) [IO.File]::WriteAllText((Join-Path $root $changed), "function Get-Part { 2 }`n", [Text.UTF8Encoding]::new($false)) }.GetNewClosure()
        $case.open.Count | Should -Be $(if ($opens) { 1 } else { 0 })
    }

    It 'blocking decided and reported again as blocking or major stays closed' {
        foreach ($again in @('blocking', 'major')) {
            (script:New-KeepCase -Name ('severity-' + $again) -Severity blocking -AgainSeverity $again -Change $script:ChangeElsewhere).open.Count | Should -Be 0
        }
    }

    It 'a report that names one kept closed is compared with the finding the human decided' {
        $case = script:New-KeepCase -Name 'keep-chain' -Change $script:ChangeElsewhere
        $second = $case.again
        [IO.File]::WriteAllText((Join-Path $case.repo.root 'src/more.ps1'), "function Get-More { 1 }`n", $script:Utf8)
        script:Invoke-StopGit $case.repo.root @('add', '-A'); script:Invoke-StopGit $case.repo.root @('commit', '-qm', 'more')
        $case = script:Add-KeepRound -Case $case -RunId 'run-keep-3' -Names $second
        $case.open.Count | Should -Be 0
        & $script:ChangeThere $case.repo.root
        script:Invoke-StopGit $case.repo.root @('add', '-A'); script:Invoke-StopGit $case.repo.root @('commit', '-qm', 'there')
        $case = script:Add-KeepRound -Case $case -RunId 'run-keep-4' -Names $second
        $case.open.Count | Should -Be 1
        [string]$case.open[0].reported_again_note | Should -Match ([regex]::Escape($case.first)) -Because 'the note names what the human decided'
    }

    It 'a tree that is no longer there keeps nothing closed' {
        $case = script:New-KeepCase -Name 'keep-no-tree' -Change $script:ChangeElsewhere
        $case.open.Count | Should -Be 0
        $digest = [string]@(Get-ReviewAuthorityCampaignRunResults -StoreRoot $case.repo.store -CampaignId $script:CampaignId | Where-Object { [string]$_.run_id -ceq 'run-keep-1' })[0].target_digest
        $object = Join-Path $case.repo.root ('.git/objects/{0}/{1}' -f $digest.Substring(0, 2), $digest.Substring(2))
        Test-Path -LiteralPath $object | Should -BeTrue
        [IO.File]::SetAttributes($object, [IO.FileAttributes]::Normal); [IO.File]::Delete($object)
        $seen = & pwsh -NoProfile -NonInteractive -Command ". '$($script:RepoRoot)/scripts/internal/continuous-co-review/_load.ps1'; @(Get-ReviewCampaignOpenFindings -StoreRoot '$($case.repo.store)' -CampaignId '$($script:CampaignId)').Count"
        [int]$seen | Should -Be 1
    }

    It 'an answer on a decided finding does not take it out of what the human decided' {
        $case = script:New-StopDecidedRepo -Name 'keep-answered'
        $null = script:Invoke-StopRound -Repo $case.repo -RunId 'run-decided-2' -Kind resolved
        @(Get-ReviewCampaignOpenFindings -StoreRoot $case.repo.store -CampaignId $script:CampaignId -ClosedByTypedLine).Count | Should -Be 2
    }
}

Describe 'Feature 207 iteration 003 T009: a finding reported again is never shown as new (FR-094)' {
    # A re-report kept closed is not silent: its line names the decided finding and, where they differ, the place and the
    # severity it was decided with. One that opened says what it was. Neither reads like a new finding.
    BeforeAll {
        # Round 1: one finding at $Place, decided. Round 2 reports it again at src/app.ps1:3 as major.
        function script:New-AgainCase([string]$Name, [string]$Destination = '', [string]$Severity = 'major', [switch]$ChangeThere, [int]$Budget = 4) {
            $repo = script:New-StopRepo -Root (Join-Path $TestDrive $Name)
            script:Set-StopBudgetGrant -Repo $repo -Total $Budget
            $severityNow = $Severity
            $null = script:Invoke-StopNamingRound -Repo $repo -RunId 'run-again-1' -Without -Also { param($p) $p.findings[0].location = 'src/app.ps1:1'; $p.findings[0].severity = $severityNow }.GetNewClosure()
            $first = [string]@(Get-ReviewCampaignOpenFindings -StoreRoot $repo.store -CampaignId $script:CampaignId)[0].finding_id
            script:Add-StopTypedDecision -Repo $repo -FindingId $first -Destination $Destination
            if ($ChangeThere) { script:Add-StopFix -Repo $repo -Number 7 }
            else {
                [IO.File]::WriteAllText((Join-Path $repo.root 'src/new.ps1'), "function Get-New { 1 }`n", $script:Utf8)
                script:Invoke-StopGit $repo.root @('add', '-A'); script:Invoke-StopGit $repo.root @('commit', '-qm', 'elsewhere')
            }
            $round = script:Invoke-StopNamingRound -Repo $repo -RunId 'run-again-2' -Value $first
            return [pscustomobject]@{
                repo = $repo; first = $first; round = $round; again = [string]$round.result.findings[0].finding_id
                report = [IO.File]::ReadAllText((Join-Path $repo.store ('campaigns/{0}/runs/run-again-2/report.md' -f $script:CampaignId)))
            }
        }
    }

    It 'the round report says a kept one was decided earlier, with what differs, and counts it' {
        $case = script:New-AgainCase -Name 'again-report' -Destination 'the next release' -Severity blocking
        $row = @($case.report -split "`n" | Where-Object { $_.StartsWith(('| `{0}` | major |' -f $case.again)) })
        $row.Count | Should -Be 1
        $words = 'reported again; decided earlier as {0} (deferred to the next release), then blocking at src/app.ps1:1' -f $case.first
        $row[0] | Should -Match ([regex]::Escape('| ' + $words + '. Store lookup throws when empty: ')) -Because 'its own row does not read like a new finding'
        $case.report | Should -Match ([regex]::Escape('Reported again: 1 kept closed, 0 reopened.'))
    }

    It 'the round report says a reopened one was decided earlier, and counts it' {
        $case = script:New-AgainCase -Name 'again-reopened' -ChangeThere
        $case.report | Should -Match ([regex]::Escape(('| reported again after a change; decided earlier as {0}. Store lookup throws when empty: ' -f $case.first)))
        $case.report | Should -Match ([regex]::Escape('Reported again: 0 kept closed, 1 reopened.'))
    }

    It 'a report with no re-report counts none' {
        $repo = script:New-StopRepo -Root (Join-Path $TestDrive 'again-none')
        script:Set-StopBudgetGrant -Repo $repo -Total 3
        $null = script:Invoke-StopRound -Repo $repo -RunId 'run-again-1' -Kind findings
        [IO.File]::ReadAllText((Join-Path $repo.store ('campaigns/{0}/runs/run-again-1/report.md' -f $script:CampaignId))) | Should -Not -Match '(?i)reported again'
    }

    It 'the lines the review command prints for a round say it too' {
        $case = script:New-AgainCase -Name 'again-printed'
        $again = Get-ReviewCampaignReportedAgain -StoreRoot $case.repo.store -CampaignId $script:CampaignId -RunId 'run-again-2'
        $line = Format-ReviewCampaignRoundFindingLine -Finding $case.round.result.findings[0] -ReportedAgain $again
        $line | Should -Match ([regex]::Escape(('reported again; decided earlier as {0} (dropped)' -f $case.first)))
        [IO.File]::ReadAllText((Join-Path $script:RepoRoot 'scripts/specrew-review.ps1')) | Should -Match 'Format-ReviewCampaignRoundFindingLine -Finding'
    }

    It 'the sign-off packet and its listing name a kept one apart from what is open or a follow-up' {
        $case = script:New-AgainCase -Name 'again-signoff'
        $packet = script:Get-StopSignoff -Repo $case.repo
        $line = 'Kept closed: {0} (major) Store lookup throws when empty at src/app.ps1:3 - reported again; decided earlier as {1} (dropped), then at src/app.ps1:1' -f $case.again, $case.first
        @([string]$packet.message -split "\r?\n") | Should -Contain $line
        @($packet.finding_items | ForEach-Object { [string]$_.finding_id }) | Should -Not -Contain $case.again -Because 'the kinds an older retro scaffold knows do not fit it'
        Write-ReviewCampaignSignoffListing -ProjectRoot $case.repo.root -Decision $packet
        $listing = Get-Content -LiteralPath (Join-Path $case.repo.root 'specs/001-demo/iterations/007/review-signoff-listing.json') -Raw | ConvertFrom-Json
        $entry = @($listing.decided | Where-Object { [string]$_.finding_id -ceq $case.again })
        $entry.Count | Should -Be 1
        [string]$entry[0].state | Should -BeExactly 'reported-again'
        [string]$entry[0].decided_finding_id | Should -BeExactly $case.first
    }

    It 'the sign-off refusal and its listing say that an open one was decided earlier' {
        $case = script:New-AgainCase -Name 'again-open' -ChangeThere
        $packet = script:Get-StopSignoff -Repo $case.repo
        $packet.message | Should -Match ([regex]::Escape(('Not covered (still open): {0} (major) Store lookup throws when empty at src/app.ps1:3 - reported again after a change; decided earlier as {1}' -f $case.again, $case.first)))
    }

    It 'a review stop says both' {
        $case = script:New-AgainCase -Name 'again-stop' -ChangeThere -Budget 2
        (@($case.round.pause.surface) -join "`n") | Should -Match ([regex]::Escape(('  - {0} (major) Store lookup throws when empty at src/app.ps1:3 - reported again after a change; decided earlier as {1}' -f $case.again, $case.first)))
        $kept = script:New-AgainCase -Name 'again-stop-kept' -Budget 4
        $stop = Add-ReviewCampaignCrewStop -StoreRoot $kept.repo.store -CampaignId $script:CampaignId -Kind ask -Text 'Is this enough?' -ObservedAt ([DateTimeOffset]::UtcNow.ToString('o'))
        $text = @($stop.surface) -join "`n"
        $text | Should -Match 'Reported again and kept closed, as you decided: 1\.'
        $text | Should -Match ([regex]::Escape(('  - {0} (major) Store lookup throws when empty at src/app.ps1:3 - reported again; decided earlier as {1} (dropped)' -f $kept.again, $kept.first)))
    }

    It 'no caller in the product leaves the kept ones out of a stop' {
        $calls = @(foreach ($file in @(Get-ChildItem -LiteralPath (Join-Path $script:RepoRoot 'scripts') -Recurse -File -Filter '*.ps1')) {
                $ast = [Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
                $ast.FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] -and $n.GetCommandName() -ceq 'Format-ReviewCampaignStopSurface' }, $true)
            })
        $calls.Count | Should -BeGreaterOrEqual 4
        @($calls | Where-Object { $_.Extent.Text -cnotmatch ' -KeptClosedFindings ' }).Count | Should -Be 0
    }
}
