#requires -Version 7.0
# Feature 207 iteration 003 T012, T013, T015 and T016 (FR-083 to FR-089): the crew records which commit fixed a finding, the
# sign-off opens over recorded fixes when the iteration is not before a release, and a fix no review round has seen holds the
# steps it must hold. Every case enters at the command a consumer runs; the reviewer is a fixture, the target a real Git repo.

BeforeAll {
    . (Join-Path (Split-Path -Parent $PSScriptRoot) 'support/review-loop-project.ps1')
}

Describe 'Feature 207 iteration 003 T013: the crew records which commit fixed a finding (FR-084)' {
    # A crew fact, one for each finding, through the review command. Specrew takes it only when the commit is in the
    # history of the files as they are, and changed something at the finding's place since the last round.
    BeforeAll {
        function script:New-FixCase([string]$Name, [string]$Place = 'src/app.ps1:1', [string]$Kind = 'findings') {
            $repo = script:New-StopRepo -Root (Join-Path $TestDrive $Name)
            script:Set-StopBudgetGrant -Repo $repo -Total 3
            $placeNow = $Place
            $null = script:Invoke-StopNamingRound -Repo $repo -RunId 'run-fix-1' -Without -Also { param($p) $p.findings[0].location = $placeNow }.GetNewClosure()
            return [pscustomobject]@{ repo = $repo; finding = [string]@(Get-ReviewCampaignOpenFindings -StoreRoot $repo.store -CampaignId $script:CampaignId)[0].finding_id }
        }
        function script:Get-FixHead($Case) { return (@(& git -C $Case.repo.root rev-parse HEAD))[0] }
        function script:Add-Fix($Case, [string]$Commit, [string]$Finding = '') {
            return Add-ReviewCampaignFindingFix -RepoRoot $Case.repo.root -StoreRoot $Case.repo.store -CampaignId $script:CampaignId -FindingId $(if ($Finding) { $Finding } else { $Case.finding }) -Commit $Commit
        }
        function script:Get-Fixes($Case) { return @(Get-ReviewCampaignFindingFixes -RepoRoot $Case.repo.root -StoreRoot $Case.repo.store -CampaignId $script:CampaignId) }
        function script:Get-FixFiles($Case) {
            $folder = Join-Path $Case.repo.store ('campaigns/{0}/finding-fixes' -f $script:CampaignId)
            return @(if (Test-Path -LiteralPath $folder) { Get-ChildItem -LiteralPath $folder -File })
        }
        function script:Add-Elsewhere($Case) {
            [IO.File]::WriteAllText((Join-Path $Case.repo.root 'src/other.ps1'), "function Get-Other { 1 }`n", $script:Utf8)
            script:Invoke-StopGit $Case.repo.root @('add', '-A'); script:Invoke-StopGit $Case.repo.root @('commit', '-qm', 'elsewhere')
        }
    }

    It 'takes a commit that changed the finding''s place, once, and leaves the finding open' {
        $case = script:New-FixCase -Name 'fix-taken'
        script:Add-StopFix -Repo $case.repo -Number 1
        $head = script:Get-FixHead $case
        $added = script:Add-Fix $case $head.Substring(0, 10)
        $added.written | Should -BeTrue -Because $added.message
        $again = script:Add-Fix $case $head
        $again.written | Should -BeTrue -Because $again.message
        @(script:Get-FixFiles $case).Count | Should -Be 1 -Because 'the same fix recorded twice is one fact'
        $fixes = script:Get-Fixes $case
        $fixes.Count | Should -Be 1
        [string]$fixes[0].finding_id | Should -BeExactly $case.finding
        [string]$fixes[0].commit_id | Should -BeExactly $head
        $fixes[0].place_checkable | Should -BeTrue
        @(Get-ReviewCampaignOpenFindings -StoreRoot $case.repo.store -CampaignId $script:CampaignId).Count | Should -Be 1 -Because 'only a round or the human closes a finding'
    }

    It 'does not take a commit that changed nothing at the place, and says so' {
        $case = script:New-FixCase -Name 'fix-elsewhere'
        script:Add-Elsewhere $case
        $added = script:Add-Fix $case (script:Get-FixHead $case)
        $added.written | Should -BeFalse
        $added.reason | Should -BeExactly 'place-unchanged'
        $added.message | Should -Match 'src/app\.ps1'
        $added.message | Should -Match 'Nothing was recorded\.'
        @(script:Get-FixFiles $case).Count | Should -Be 0
    }

    It 'does not take <Case>' -ForEach @(
        @{ Case = 'a commit that is not in the history of the files'; Reason = 'commit-not-in-history' }
        @{ Case = 'a commit that does not exist'; Reason = 'commit-unknown' }
        @{ Case = 'a name that is an option to git'; Reason = 'commit-unknown' }
        @{ Case = 'a finding no round reported'; Reason = 'finding-unknown' }
        @{ Case = 'a finding the human deferred'; Reason = 'finding-not-open' }
    ) {
        $fixture = script:New-FixCase -Name ('fix-not-' + ($Reason + $Case.Length))
        script:Add-StopFix -Repo $fixture.repo -Number 1
        $commit = script:Get-FixHead $fixture; $finding = $fixture.finding
        switch ($Case) {
            'a commit that is not in the history of the files' { script:Invoke-StopGit $fixture.repo.root @('reset', '-q', '--hard', 'HEAD~1') }
            'a commit that does not exist' { $commit = 'f' * 40 }
            'a name that is an option to git' { $commit = '--all' }
            'a finding no round reported' { $finding = 'finding-ffffffffffffffff' }
            'a finding the human deferred' { script:Add-StopTypedDecision -Repo $fixture.repo -FindingId $finding -Destination 'the next release' }
        }
        $added = script:Add-Fix $fixture $commit $finding
        $added.written | Should -BeFalse
        $added.reason | Should -BeExactly $Reason
        @(script:Get-FixFiles $fixture).Count | Should -Be 0
    }

    It 'a place that names no tracked path is the crew''s claim, and says so' {
        $case = script:New-FixCase -Name 'fix-claimed' -Place 'the store lookup as a whole'
        script:Add-Elsewhere $case
        $added = script:Add-Fix $case (script:Get-FixHead $case)
        $added.written | Should -BeTrue -Because $added.message
        $added.message | Should -Match 'claimed by the crew, place not checkable'
        (script:Get-Fixes $case)[0].place_checkable | Should -BeFalse
    }

    It 'a fix that was undone later does not count' {
        $case = script:New-FixCase -Name 'fix-undone'
        $before = [IO.File]::ReadAllText((Join-Path $case.repo.root 'src/app.ps1'))
        script:Add-StopFix -Repo $case.repo -Number 1
        $null = script:Add-Fix $case (script:Get-FixHead $case)
        [IO.File]::WriteAllText((Join-Path $case.repo.root 'src/app.ps1'), $before, $script:Utf8)
        script:Invoke-StopGit $case.repo.root @('commit', '-qam', 'undo')
        @(script:Get-Fixes $case).Count | Should -Be 0
    }

    It 'a round that says still open after the fix ends the record' {
        $case = script:New-FixCase -Name 'fix-still-open'
        script:Add-StopFix -Repo $case.repo -Number 1
        $null = script:Add-Fix $case (script:Get-FixHead $case)
        $null = script:Invoke-StopRound -Repo $case.repo -RunId 'run-fix-2' -Kind still-open
        @(Get-ReviewCampaignOpenFindings -StoreRoot $case.repo.store -CampaignId $script:CampaignId).Count | Should -Be 1
        @(script:Get-Fixes $case).Count | Should -Be 0 -Because 'the round looked at the fix and did not accept it'
        $same = script:Add-Fix $case (script:Get-FixHead $case)
        $same.reason | Should -BeExactly 'place-unchanged' -Because 'nothing changed there since that round'
    }

    It 'the review command records it, and prints each finding''s id from the first round on' {
        $case = script:New-FixCase -Name 'fix-command'
        $finding = @(Get-ReviewCampaignOpenFindings -StoreRoot $case.repo.store -CampaignId $script:CampaignId)[0]
        Format-ReviewCampaignRoundFindingLine -Finding ([pscustomobject]@{ finding_id = $case.finding; severity = 'major'; title = $finding.title; description = 'It throws.' }) |
            Should -BeExactly ('  [major] {0} {1}: It throws.' -f $case.finding, $finding.title)
        script:Add-StopFix -Repo $case.repo -Number 1
        $output = & pwsh -NoProfile -NonInteractive -File (Join-Path $script:RepoRoot 'scripts/specrew-review.ps1') --project-path $case.repo.root --feature 001-demo --iteration 007 --record-fix $case.finding --commit HEAD 2>&1 | Out-String
        $LASTEXITCODE | Should -Be 0 -Because $output
        $output | Should -Match ('Recorded: finding {0} is fixed by commit {1}' -f $case.finding, (script:Get-FixHead $case).Substring(0, 10))
        @(script:Get-Fixes $case).Count | Should -Be 1
        $refused = & pwsh -NoProfile -NonInteractive -File (Join-Path $script:RepoRoot 'scripts/specrew-review.ps1') --project-path $case.repo.root --feature 001-demo --iteration 007 --record-fix $case.finding 2>&1 | Out-String
        $LASTEXITCODE | Should -Be 1 -Because $refused
        $refused | Should -Match '--record-fix <finding-id> --commit <commit>'
    }
}
