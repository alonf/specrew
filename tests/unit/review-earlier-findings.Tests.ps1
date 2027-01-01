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
        # A round whose reviewer brings back one finding, with $Value as its earlier_finding_id.
        function script:Invoke-StopNamingRound([pscustomobject]$Repo, [string]$RunId, $Value, [switch]$Without, [scriptblock]$Also) {
            $ports = script:New-StopPorts -Repo $Repo -Kind reworded
            $inner = $ports.harness.invoke; $leaveOut = [bool]$Without; $named = $Value; $more = $Also
            $ports.harness.invoke = {
                param($invocation, $environment)
                $outcome = & $inner $invocation $environment
                $payload = [IO.File]::ReadAllText([string]$invocation.candidate_result_path) | ConvertFrom-Json -Depth 20
                if (-not $leaveOut) { $payload.findings[0] | Add-Member -NotePropertyName earlier_finding_id -NotePropertyValue $named }
                if ($null -ne $more) { & $more $payload }
                [IO.File]::WriteAllText([string]$invocation.candidate_result_path, ($payload | ConvertTo-Json -Depth 20 -Compress), [Text.UTF8Encoding]::new($false))
                return $outcome
            }.GetNewClosure()
            return Invoke-ReviewCampaignCommand -RepoRoot $Repo.root -FeatureId '001-demo' -IterationNumber '007' -RunId $RunId -AuthorityConfigPath $Repo.config -Ports $ports
        }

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
