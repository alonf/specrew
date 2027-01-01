#requires -Version 7.0
# Feature 207 iteration 003 T017 (FR-090, FR-091): the next iteration's review is given what the last one left. Every case
# enters at the command a consumer runs; the reviewer is a fixture, the target a real Git repo.

BeforeAll {
    . (Join-Path (Split-Path -Parent $PSScriptRoot) 'support/review-loop-project.ps1')
}

Describe 'Feature 207 iteration 003 T017: the next iteration''s review is given what the last one left (FR-090, FR-091)' {
    BeforeAll {
        . (Join-Path $script:RepoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
        $script:NextCampaign = Get-ReviewCampaignIdForIteration -FeatureId '001-demo' -IterationNumber '008'
        # Iteration 007 reported its findings; iteration 008 follows, with a review of its own.
        function script:New-NextCase([string]$Name, [string]$Before = 'no', [string]$Kind = 'findings') {
            $repo = script:New-StopRepo -Root (Join-Path $TestDrive $Name)
            New-Item -ItemType Directory -Path (Join-Path $repo.root 'specs/001-demo/iterations/008') -Force | Out-Null
            foreach ($number in @('007', '008')) { [IO.File]::WriteAllText((Join-Path $repo.root "specs/001-demo/iterations/$number/plan.md"), "# Iteration Plan: $number`n`n**Before a Release**: $(if ($number -eq '008') { $Before } else { 'no' })`n", $script:Utf8) }
            script:Invoke-StopGit $repo.root @('add', '-A'); script:Invoke-StopGit $repo.root @('commit', '-qm', 'plans')
            script:Set-StopBudgetGrant -Repo $repo -Total 4
            $own = $script:CampaignId
            try { $script:CampaignId = $script:NextCampaign; script:Set-StopBudgetGrant -Repo $repo -Total 4 } finally { $script:CampaignId = $own }
            $null = script:Invoke-StopRound -Repo $repo -RunId 'run-last-1' -Kind $Kind
            $ids = [string[]]@(Get-ReviewCampaignOpenFindings -StoreRoot $repo.store -CampaignId $script:CampaignId | ForEach-Object { [string]$_.finding_id })
            $script:StopScopes.Clear()
            return [pscustomobject]@{ repo = $repo; id = $ids[0]; ids = $ids; commit = '' }
        }
        function script:Add-NextFix($Case) {
            script:Add-StopFix -Repo $Case.repo -Number 1
            $added = Add-ReviewCampaignFindingFix -RepoRoot $Case.repo.root -StoreRoot $Case.repo.store -CampaignId $script:CampaignId -FindingId $Case.id -Commit 'HEAD'
            $added.written | Should -BeTrue -Because $added.message
            $Case.commit = ([string](& git -C $Case.repo.root rev-parse HEAD)).Trim().Substring(0, 10)
        }
        function script:Invoke-NextRound($Case, [string]$RunId, [string]$Kind) {
            return Invoke-ReviewCampaignCommand -RepoRoot $Case.repo.root -FeatureId '001-demo' -IterationNumber '008' -RunId $RunId `
                -AuthorityConfigPath $Case.repo.config -Ports (script:New-StopPorts -Repo $Case.repo -Kind $Kind)
        }
        function script:Get-NextOpen($Case) { return @(Get-ReviewCampaignOpenFindings -StoreRoot $Case.repo.store -CampaignId $script:NextCampaign) }
        function script:Get-NextLines($Case, [int]$Scope, [string]$Id) { return @($script:StopScopes[$Scope] -split '\r?\n' | Where-Object { $_.StartsWith("- $Id ") }) }
        function script:Get-NextCloseout($Case) {
            try { Invoke-ReviewUnreviewedFixesCloseoutGate -ProjectRoot $Case.repo.root -FeatureRef '001-demo'; return '' } catch { return [string]$_.Exception.Message }
        }
    }

    It 'the next review is asked about a carried fix by the same id, with its commit and files, and <Answer> leaves it <State>' -ForEach @(
        @{ Answer = 'resolved'; State = 'closed'; Count = 0 }, @{ Answer = 'still-open'; State = 'an open finding there'; Count = 1 }) {
        $case = script:New-NextCase -Name "next-$Answer"
        script:Add-NextFix $case
        $run = script:Invoke-NextRound $case 'run-next-1' $Answer
        $run.status | Should -BeExactly 'terminal' -Because ([string]$run.reason)
        script:Get-NextLines $case 0 $case.id | Should -Be @("- $($case.id) (major) Empty store 1 at src/app.ps1:1 - the crew says commit $($case.commit) fixes it, after the last review of iteration 007; files: src/app.ps1; check the files as they are now")
        $open = @(script:Get-NextOpen $case)
        $open.Count | Should -Be $Count
        script:Get-NextCloseout $case | Should -BeExactly '' -Because 'a round has answered the fix'
        $report = [IO.File]::ReadAllText((Get-ChildItem -LiteralPath $case.repo.store -Recurse -Filter '*.md' | Where-Object { $_.FullName -match 'run-next-1' } | Select-Object -First 1).FullName)
        $report | Should -Match ([regex]::Escape(('| `{0}` | major | Empty store 1 | `{1}` | src/app.ps1 | {2} |' -f $case.id, $case.commit, $Answer)))
        if ($Count -eq 1) { [string]$open[0].finding_id | Should -BeExactly $case.id }
    }

    It 'a carried fix found wrong is fixed, recorded and answered in the new review like any open finding there' {
        $case = script:New-NextCase -Name 'next-wrong'
        script:Add-NextFix $case
        $null = script:Invoke-NextRound $case 'run-next-1' 'still-open'
        script:Add-StopFix -Repo $case.repo -Number 2
        $added = Add-ReviewCampaignFindingFix -RepoRoot $case.repo.root -StoreRoot $case.repo.store -CampaignId $script:NextCampaign -FindingId $case.id -Commit 'HEAD'
        $added.written | Should -BeTrue -Because $added.message
        $null = script:Invoke-NextRound $case 'run-next-2' 'resolved'
        @(script:Get-NextOpen $case).Count | Should -Be 0
        @(Get-ChildItem -LiteralPath (Join-Path $case.repo.store "campaigns/$($script:NextCampaign)/carried-findings") -Filter '*.json').Count | Should -Be 1 -Because 'it is carried once'
    }

    It 'a finding the human deferred is carried as decided: told to the reviewer, and never open' {
        $case = script:New-NextCase -Name 'next-deferred' -Kind 'two-findings'
        script:Add-StopTypedDecision -Repo $case.repo -FindingId $case.ids[1] -Destination 'the next release'
        script:Add-NextFix $case
        # The fix touched the deferred finding's file too, so the comparison starts at the files it was reported on.
        $null = script:Invoke-NextRound $case 'run-next-1' 'resolved'
        script:Get-NextLines $case 0 $case.ids[1] | Should -Be @("- $($case.ids[1]) (major) Empty store 2 at src/app.ps1:1: deferred to the next release")
        $script:StopScopes[0].IndexOf($case.ids[0]) | Should -BeLessThan $script:StopScopes[0].IndexOf($case.ids[1]) -Because 'the fixes come first'
        @(script:Get-NextOpen $case).Count | Should -Be 0
        @(Get-ReviewCampaignOpenFindings -StoreRoot $case.repo.store -CampaignId $script:NextCampaign -ClosedByTypedLine | ForEach-Object { [string]$_.finding_id }) | Should -Be @($case.ids[1])
        @(Get-ReviewCampaignKnownFindingIds -StoreRoot $case.repo.store -CampaignId $script:NextCampaign) | Should -Contain $case.ids[1]
        Get-ReviewCampaignTypedClosureLine -StoreRoot $case.repo.store -CampaignId $script:NextCampaign | Should -BeExactly '' -Because 'the line was typed in the review of iteration 007, whose sign-off named it'
        @(Get-ReviewCampaignSignoffDecidedFindings -StoreRoot $case.repo.store -CampaignId $script:NextCampaign).Count | Should -Be 0
    }

    It 'a re-report that names a finding the human <Words> in the last iteration stays closed while its place is unchanged, and opens after a change' -ForEach @(
        @{ Words = 'deferred to the next release'; To = 'the next release' }, @{ Words = 'dropped'; To = '' }) {
        $case = script:New-NextCase -Name ('next-again-' + $Words.Substring(0, 4))
        script:Add-StopTypedDecision -Repo $case.repo -FindingId $case.id -Destination $To
        $run = script:Invoke-StopNamingRound -Repo $case.repo -RunId 'run-next-1' -Value $case.id -Iteration '008'
        $run.status | Should -BeExactly 'terminal' -Because ([string]$run.reason)
        @(script:Get-NextOpen $case).Count | Should -Be 0
        script:Get-NextLines $case 0 $case.id | Should -Be @("- $($case.id) (major) Empty store 1 at src/app.ps1:1: $(if ($To) { $Words } else { 'dropped by the human' })")
        $kept = @(Get-ReviewCampaignOpenFindings -StoreRoot $case.repo.store -CampaignId $script:NextCampaign -KeptClosed)
        $kept.Count | Should -Be 1
        Format-ReviewCampaignReportedAgainText -Finding $kept[0] | Should -Match ([regex]::Escape("decided earlier as $($case.id) ($Words)"))
        script:Add-StopFix -Repo $case.repo -Number 1
        $null = script:Invoke-StopNamingRound -Repo $case.repo -RunId 'run-next-2' -Value $case.id -Iteration '008'
        $open = @(script:Get-NextOpen $case)
        $open.Count | Should -Be 1
        [string]$open[0].reported_again_note | Should -BeExactly "reported again after a change; decided earlier as $($case.id)"
    }

    It 'a long list of decided findings is shortened in the open, never cut in silence, and stays within the brief''s limit' {
        $many = @(1..300 | ForEach-Object { [pscustomobject]@{ finding_id = ('finding-{0:x16}' -f $_); severity = 'major'; title = 'A finding with a title of a usual length for a review'; location = 'src/app.ps1:1'; decision = 'drop'; decided_to = '' } })
        $scope = Add-ReviewCampaignDecidedFindingsToScope -ReviewScope 'Review.' -DecidedFindings $many -WarningVariable said -WarningAction SilentlyContinue
        $scope.Length | Should -BeLessThan 13500
        $scope | Should -Match '(?m)^- finding-0000000000000001 \(major\) A finding'
        $named = [regex]::Matches($scope, '(?m)^- finding-[0-9a-f]{16}: dropped by the human').Count
        $full = [regex]::Matches($scope, '(?m)^- finding-[0-9a-f]{16} \(major\)').Count
        $scope | Should -Match ([regex]::Escape("$named named by id only, $(300 - $named - $full) not listed."))
        "$said" | Should -Match 'near its size limit'
    }

    It 'when no round is left for a carried fix, the launch says what the human can type' {
        $case = script:New-NextCase -Name 'next-spent' -Before 'yes'
        script:Add-StopFix -Repo $case.repo -Number 1
        foreach ($number in 1..4) { $null = script:Invoke-NextRound $case "run-next-$number" 'clean'; script:Add-StopFix -Repo $case.repo -Number ($number + 1) }
        $added = Add-ReviewCampaignFindingFix -RepoRoot $case.repo.root -StoreRoot $case.repo.store -CampaignId $script:CampaignId -FindingId $case.id -Commit 'HEAD'
        $added.written | Should -BeTrue -Because $added.message
        $run = script:Invoke-NextRound $case 'run-next-5' 'resolved'
        $run.reason | Should -BeExactly 'review-round-budget-exhausted'
        $run.reason_detail | Should -Match 'The human can type approved for allowance reset'
    }

    It 'a carried decision counts only while the human''s typed line stands in the review it came from' {
        $case = script:New-NextCase -Name 'next-untyped'
        script:Add-StopTypedDecision -Repo $case.repo -FindingId $case.id -Destination 'the next release'
        script:Add-StopFix -Repo $case.repo -Number 1
        $null = script:Invoke-NextRound $case 'run-next-1' 'clean'
        @(Get-ReviewCampaignOpenFindings -StoreRoot $case.repo.store -CampaignId $script:NextCampaign -ClosedByTypedLine).Count | Should -Be 1
        # This case's own typed line, in this case's own folder.
        foreach ($file in Get-ChildItem -LiteralPath (Join-Path $case.repo.root '.specrew/review/stop-answer/run-stop-1') -Filter '*.json') { [IO.File]::Delete($file.FullName) }
        @(Get-ReviewCampaignOpenFindings -StoreRoot $case.repo.store -CampaignId $script:NextCampaign -ClosedByTypedLine).Count | Should -Be 0
        @(script:Get-NextOpen $case).Count | Should -Be 1
    }

    It 'before a release, a fix recorded late for the last iteration holds the sign-off, and the round it names runs on the same files' {
        $case = script:New-NextCase -Name 'next-late' -Before 'yes'
        script:Add-StopFix -Repo $case.repo -Number 1
        $null = script:Invoke-NextRound $case 'run-next-1' 'clean'
        $signoff = { Get-ReviewCampaignVerdictPacketDecision -RepoRoot $case.repo.root -FeatureId '001-demo' -IterationNumber '008' }
        (& $signoff).gate_allows | Should -BeTrue
        $added = Add-ReviewCampaignFindingFix -RepoRoot $case.repo.root -StoreRoot $case.repo.store -CampaignId $script:CampaignId -FindingId $case.id -Commit 'HEAD'
        $added.written | Should -BeTrue -Because $added.message
        $held = & $signoff
        $held.reason | Should -BeExactly 'fixes-not-reviewed'
        $held.message | Should -Match ([regex]::Escape($case.id))
        $run = script:Invoke-NextRound $case 'run-next-2' 'resolved'
        $run.status | Should -BeExactly 'terminal' -Because ([string]$run.reason)
        (& $signoff).gate_allows | Should -BeTrue
        script:Get-NextCloseout $case | Should -BeExactly ''
    }
}
