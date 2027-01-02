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

Describe 'Feature 207 iteration 003 T012: the sign-off opens over recorded fixes when the iteration is not before a release (FR-083, FR-086, FR-087)' {
    # One round, then fixes, then the sign-off; the next review checks the fixes. Only when the plan says that no release
    # is cut from the iteration, and only when every blocking and major finding is fixed by a recorded commit, deferred or
    # dropped. Before a release nothing changes: a fix asks for a round.
    BeforeAll {
        . (Join-Path $script:RepoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')

        # One round over a plan that says $Before ('yes', 'no', or '' for a plan that does not say).
        function script:New-ForwardCase([string]$Name, [string]$Before = 'no', [string]$Kind = 'findings', [int]$Budget = 3, [string]$Severity = '', [string]$Place = '') {
            $repo = script:New-StopRepo -Root (Join-Path $TestDrive $Name)
            $line = if ($Before) { "**Before a Release**: $Before`n" } else { '' }
            [IO.File]::WriteAllText((Join-Path $repo.root 'specs/001-demo/iterations/007/plan.md'), "# Iteration Plan: 007`n`n**Status**: executing`n$line", $script:Utf8)
            script:Invoke-StopGit $repo.root @('add', '-A'); script:Invoke-StopGit $repo.root @('commit', '-qm', 'plan')
            script:Set-StopBudgetGrant -Repo $repo -Total $Budget
            if ($Kind -ceq 'two-blocking') {
                $round = script:Invoke-StopNamingRound -Repo $repo -RunId 'run-forward-1' -Without -Also {
                    param($p)
                    $p.findings[0].severity = 'blocking'
                    $second = $p.findings[0] | ConvertTo-Json -Depth 20 | ConvertFrom-Json -Depth 20
                    $second.local_id = 'local-2'; $second.title = 'Answer is wrong for a negative store'
                    $p.findings = @($p.findings[0], $second)
                }
            }
            elseif ($Severity -or $Place) {
                $severityNow = $Severity; $placeNow = $Place
                $round = script:Invoke-StopNamingRound -Repo $repo -RunId 'run-forward-1' -Without -Also { param($p) if ($severityNow) { $p.findings[0].severity = $severityNow }; if ($placeNow) { $p.findings[0].location = $placeNow } }.GetNewClosure()
            }
            else { $round = script:Invoke-StopRound -Repo $repo -RunId 'run-forward-1' -Kind $Kind }
            return [pscustomobject]@{ repo = $repo; round = $round; open = @(Get-ReviewCampaignOpenFindings -StoreRoot $repo.store -CampaignId $script:CampaignId) }
        }
        function script:Add-ForwardFix($Case, [int]$Index = 0) {
            $added = Add-ReviewCampaignFindingFix -RepoRoot $Case.repo.root -StoreRoot $Case.repo.store -CampaignId $script:CampaignId -FindingId ([string]$Case.open[$Index].finding_id) -Commit 'HEAD'
            $added.written | Should -BeTrue -Because $added.message
        }
        function script:Add-ForwardRecord($Case) {
            [IO.File]::WriteAllText((Join-Path $Case.repo.root 'specs/001-demo/iterations/007/review.md'), "# Review`n`nDone.`n", $script:Utf8)
            script:Invoke-StopGit $Case.repo.root @('add', '-A'); script:Invoke-StopGit $Case.repo.root @('commit', '-qm', 'review record')
        }
    }

    It 'opens after a recorded fix of a <Severity> finding, and after the review record is committed' -ForEach @(@{ Severity = 'major' }, @{ Severity = 'blocking' }) {
        $case = script:New-ForwardCase -Name "forward-$Severity" -Severity $Severity
        script:Add-StopFix -Repo $case.repo -Number 1
        script:Add-ForwardFix $case
        $packet = script:Get-StopSignoff -Repo $case.repo
        $packet.gate_allows | Should -BeTrue -Because ('{0}: {1}' -f $packet.reason, $packet.message)
        $packet.reason | Should -BeExactly 'fixed-after-the-round'
        $packet.message | Should -Match 'no review round has seen'
        script:Add-ForwardRecord $case
        (script:Get-StopSignoff -Repo $case.repo).reason | Should -BeExactly 'fixed-after-the-round'
    }

    It 'asks for a round when the plan <Case>, and names the fix (T015)' -ForEach @(@{ Case = 'says before a release'; Before = 'yes' }, @{ Case = 'does not say'; Before = '' }) {
        $fixture = script:New-ForwardCase -Name ('forward-before-' + $Before.Length) -Before $Before
        script:Add-StopFix -Repo $fixture.repo -Number 1
        script:Add-ForwardFix $fixture
        $packet = script:Get-StopSignoff -Repo $fixture.repo
        $packet.gate_allows | Should -BeFalse
        $packet.reason | Should -BeExactly 'fixes-not-reviewed'
        $packet.message | Should -Not -Match '--record-fix'
    }

    It 'a finding with no deferral, no drop and no recorded fix holds it, and the message says what is missing' {
        $case = script:New-ForwardCase -Name 'forward-unrecorded' -Kind 'two-findings'
        script:Add-StopFix -Repo $case.repo -Number 1
        script:Add-ForwardFix $case 0
        $packet = script:Get-StopSignoff -Repo $case.repo
        $packet.gate_allows | Should -BeFalse
        $packet.reason | Should -BeExactly 'latest-result-not-current'
        $packet.message | Should -Match ([regex]::Escape('specrew review --record-fix {0} --commit <commit>' -f [string]$case.open[1].finding_id))
        $packet.message | Should -Not -Match ([regex]::Escape('--record-fix ' + [string]$case.open[0].finding_id))
        script:Add-StopTypedDecision -Repo $case.repo -FindingId ([string]$case.open[1].finding_id) -Destination 'the next release'
        (script:Get-StopSignoff -Repo $case.repo).reason | Should -BeExactly 'fixed-after-the-round' -Because 'one is fixed and the human deferred the other'
    }

    It 'the crew''s claim alone, with no file changed since the round, does not open it' {
        $case = script:New-ForwardCase -Name 'forward-claim' -Place 'the lookup as a whole'
        script:Add-ForwardFix $case
        (script:Get-StopSignoff -Repo $case.repo).gate_allows | Should -BeFalse
    }

    It 'a last run that is <Kind> does not open it' -ForEach @(@{ Kind = 'partial' }, @{ Kind = 'violated' }) {
        $case = script:New-ForwardCase -Name "forward-$Kind" -Kind $Kind
        script:Add-StopFix -Repo $case.repo -Number 1
        for ($i = 0; $i -lt $case.open.Count; $i++) { script:Add-ForwardFix $case $i }
        (script:Get-StopSignoff -Repo $case.repo).gate_allows | Should -BeFalse
    }

    It 'a change after a round that left nothing open is covered the same way' {
        $case = script:New-ForwardCase -Name 'forward-clean' -Kind 'clean'
        script:Add-StopFix -Repo $case.repo -Number 1
        $packet = script:Get-StopSignoff -Repo $case.repo
        $packet.gate_allows | Should -BeTrue -Because ('{0}: {1}' -f $packet.reason, $packet.message)
        $packet.reason | Should -BeExactly 'fixed-after-the-round'
    }

    It 'the stop of a spent budget closes once every open finding has a recorded fix, and only when the iteration is not before a release' {
        foreach ($before in @('no', 'yes')) {
            $case = script:New-ForwardCase -Name "forward-stop-$before" -Before $before -Budget 2
            script:Add-StopFix -Repo $case.repo -Number 1
            $null = script:Invoke-StopRound -Repo $case.repo -RunId 'run-forward-2' -Kind still-open
            Get-ReviewCampaignOpenStop -StoreRoot $case.repo.store -CampaignId $script:CampaignId | Should -Not -BeNullOrEmpty
            script:Add-StopFix -Repo $case.repo -Number 2
            script:Add-ForwardFix $case
            $stop = Get-ReviewCampaignOpenStop -StoreRoot $case.repo.store -CampaignId $script:CampaignId
            if ($before -ceq 'no') { $stop | Should -BeNullOrEmpty } else { $stop | Should -Not -BeNullOrEmpty }
        }
    }

    It 'a process that loaded only the review engine, as the turn''s end does, reads the plan the same way' {
        foreach ($before in @('no', 'yes')) {
            $case = script:New-ForwardCase -Name "forward-engine-$before" -Before $before
            $engine = Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/_load.ps1'
            $said = & pwsh -NoProfile -NonInteractive -Command "& { . '$engine'; (Get-ReviewCampaignFixForward -RepoRoot '$($case.repo.root)' -StoreRoot '$($case.repo.store)' -CampaignId '$($script:CampaignId)').before_release }"
            [string](@($said)[-1]) | Should -BeExactly ([string]($before -ceq 'yes'))
        }
    }

    It 'the sign-off names a recorded fix when the review store is not in the project''s own place' {
        # The listing worked the project's folder out from the place of the store. In another place that is a folder without
        # the fix, which read as no fix, or no folder at all, which refused the sign-off (the Linux jobs on 47217458e).
        $case = script:New-ForwardCase -Name 'forward-store-apart'
        script:Add-StopFix -Repo $case.repo -Number 1
        script:Add-ForwardFix $case
        $apart = Join-Path $TestDrive 'store-apart'
        Copy-Item -LiteralPath $case.repo.store -Destination $apart -Recurse
        $packet = Get-ReviewCampaignVerdictPacketDecision -RepoRoot $case.repo.root -StoreRoot $apart -CampaignId $script:CampaignId -TargetLineage 'lin-001-demo' -FeatureId '001-demo' -IterationNumber '007'
        $packet.reason | Should -BeExactly 'fixed-after-the-round' -Because $packet.message
        $open = @($packet.finding_items | Where-Object { [string]$_.kind -ceq 'not-covered' })
        $open.Count | Should -Be 1
        [string](Get-ReviewAuthorityProperty -Object $open[0] -Name 'state') | Should -BeExactly 'fixed-not-reviewed'
    }

    It 'the project''s own store is known as such in every form of its path: <Form>' -ForEach @(
        @{ Id = 1; Form = 'as it is' }, @{ Id = 2; Form = 'relative to the project' }, @{ Id = 3; Form = 'with forward slashes' }
        @{ Id = 4; Form = 'with a slash at the end' }, @{ Id = 5; Form = 'in another letter case' }
    ) {
        $case = script:New-ForwardCase -Name "forward-form-$Id"
        script:Add-StopFix -Repo $case.repo -Number 1
        script:Add-ForwardFix $case
        $store = [string]$case.repo.store
        $written = switch ($Form) {
            'as it is' { $store }
            'relative to the project' { '.specrew/review/authority' }
            'with forward slashes' { $store.Replace([IO.Path]::DirectorySeparatorChar, [char]'/') }
            'with a slash at the end' { $store + [IO.Path]::DirectorySeparatorChar }
            'in another letter case' { $store.Substring(0, $store.Length - 24) + $store.Substring($store.Length - 24).ToUpperInvariant() }
        }
        if ($Form -ceq 'in another letter case' -and -not (Test-Path -LiteralPath $written)) { Set-ItResult -Skipped -Because 'this disk tells the two apart' ; return }
        $before = [Environment]::CurrentDirectory
        try {
            [Environment]::CurrentDirectory = $case.repo.root
            $items = @(Get-ReviewCampaignSignoffFindings -StoreRoot $written -CampaignId $script:CampaignId)
        }
        finally { [Environment]::CurrentDirectory = $before }
        [string](Get-ReviewAuthorityProperty -Object $items[0] -Name 'state') | Should -BeExactly 'fixed-not-reviewed'
    }

    It 'the stop of a spent budget stays open when the store tells nothing about the project' {
        $case = script:New-ForwardCase -Name 'forward-stop-apart' -Budget 2
        script:Add-StopFix -Repo $case.repo -Number 1
        $null = script:Invoke-StopRound -Repo $case.repo -RunId 'run-forward-2' -Kind still-open
        script:Add-StopFix -Repo $case.repo -Number 2
        script:Add-ForwardFix $case
        $apart = Join-Path $TestDrive 'store-stop-apart'
        Copy-Item -LiteralPath $case.repo.store -Destination $apart -Recurse
        Get-ReviewCampaignOpenStop -StoreRoot $case.repo.store -CampaignId $script:CampaignId | Should -BeNullOrEmpty
        Get-ReviewCampaignOpenStop -StoreRoot $apart -CampaignId $script:CampaignId | Should -Not -BeNullOrEmpty
    }

    It 'a store with no project around it is read, wherever it is on the disk' {
        # Nothing is written here: the store does not exist, and only its place matters.
        $top = Join-Path ([IO.Path]::GetPathRoot([IO.Path]::GetTempPath())) ('no-such-review-store-' + [guid]::NewGuid().ToString('N'))
        @(Get-ReviewCampaignOpenFindings -StoreRoot $top -CampaignId $script:CampaignId).Count | Should -Be 0
        @(Get-ReviewCampaignSignoffFindings -StoreRoot $top -CampaignId $script:CampaignId).Count | Should -Be 0
    }

    It 'a recorded fix that cannot be checked because <Case> is an error, and no recorded fix is none' -ForEach @(
        @{ Case = 'no project folder is known'; Folder = '' }, @{ Case = 'the folder holds no Git repository'; Folder = 'not-a-project' }
    ) {
        $fixture = script:New-ForwardCase -Name ('forward-no-project-' + $Folder.Length)
        $wrong = if ($Folder) { (New-Item -ItemType Directory -Force -Path (Join-Path $TestDrive $Folder)).FullName } else { '' }
        @(Get-ReviewCampaignFindingFixes -RepoRoot $wrong -StoreRoot $fixture.repo.store -CampaignId $script:CampaignId).Count | Should -Be 0
        script:Add-StopFix -Repo $fixture.repo -Number 1
        script:Add-ForwardFix $fixture
        { Get-ReviewCampaignFindingFixes -RepoRoot $wrong -StoreRoot $fixture.repo.store -CampaignId $script:CampaignId } | Should -Throw -ExpectedMessage 'finding-fix-project-unreadable:*'
    }

    It 'the crew is told after a round that it can go on with recorded fixes, only when that is so' {
        $case = script:New-ForwardCase -Name 'forward-told'
        $words = Get-ReviewCampaignFixForwardHint -RepoRoot $case.repo.root -StoreRoot $case.repo.store -CampaignId $script:CampaignId
        $words | Should -Match 'not before a release'
        $words | Should -Match ([regex]::Escape('--record-fix {0} --commit <commit>' -f [string]$case.open[0].finding_id))
        $release = script:New-ForwardCase -Name 'forward-not-told' -Before 'yes'
        Get-ReviewCampaignFixForwardHint -RepoRoot $release.repo.root -StoreRoot $release.repo.store -CampaignId $script:CampaignId | Should -BeExactly ''
        [IO.File]::ReadAllText((Join-Path $script:RepoRoot 'scripts/specrew-review.ps1')) | Should -Match 'Get-ReviewCampaignFixForwardHint -RepoRoot'
    }

    It 'the line that ends a review, refused over a blocking finding: <Case>' -ForEach @(
        @{ Id = 1; Case = 'its fix is recorded, and the refusal names the ordinary sign-off'; Before = 'no'; Fixes = 1; Kind = ''; Change = $true; Opens = $true }
        @{ Id = 2; Case = 'before a release the text stays as it was'; Before = 'yes'; Fixes = 1; Kind = ''; Change = $true; Opens = $false }
        @{ Id = 3; Case = 'without a recorded fix the text stays as it was'; Before = 'no'; Fixes = 0; Kind = ''; Change = $true; Opens = $false }
        @{ Id = 4; Case = 'a fix of one of two findings names the other and promises nothing'; Before = 'no'; Fixes = 1; Kind = 'two-blocking'; Change = $true; Opens = $false }
        @{ Id = 5; Case = 'a claim without a changed file, over which the sign-off does not open, promises nothing'; Before = 'no'; Fixes = 1; Kind = ''; Change = $false; Opens = $false }
    ) {
        # The refusal is the same in every case; only its text differs, and it says what the sign-off itself answers.
        $place = if ($Change) { '' } else { 'the lookup as a whole' }
        $fixture = if ($Kind) { script:New-ForwardCase -Name "line-$Id" -Before $Before -Kind $Kind } else { script:New-ForwardCase -Name "line-$Id" -Before $Before -Severity 'blocking' -Place $place }
        if ($Change) { script:Add-StopFix -Repo $fixture.repo -Number 1 }
        for ($i = 0; $i -lt $Fixes; $i++) { script:Add-ForwardFix $fixture $i }
        $never = { param($ctx) throw 'nothing may run after the refusal' }
        $landing = Invoke-ReviewCampaignStopHereLanding -ProjectRoot $fixture.repo.root -StoreRoot $fixture.repo.store -CampaignId $script:CampaignId -RunId 'run-forward-1' `
            -AuthorizedBy 'human' -AuthorizationRef 'fixture' -Rationale 'fixture' -VerifyPort $never -AcceptPort $never -GateSyncPort $never
        $landing.landed | Should -BeFalse
        [string]$landing.reason | Should -BeExactly ('stop-here-refused-blocking-findings:blocking={0}' -f $(if ($Kind) { 2 } else { 1 }))
        $signoff = script:Get-StopSignoff -Repo $fixture.repo
        $signoff.gate_allows | Should -Be $Opens -Because 'the case says what the sign-off answers'
        $text = [string]$landing.message
        if ($Opens) {
            $text | Should -Match 'the ordinary review sign-off opens over'
            $text | Should -Match 'not before a release'
            $text | Should -Not -Match 'run another round'
            $text | Should -Not -Match 'then choose "stop here" again'
        }
        else {
            $text | Should -Not -Match 'the ordinary review sign-off opens over'
            $text | Should -Match 'run another round'
            $text | Should -Match 'then choose "stop here" again'
        }
        if ($Id -eq 4) {
            $text | Should -Match ([regex]::Escape('--record-fix {0} --commit <commit>' -f [string]$fixture.open[1].finding_id))
            $text | Should -Not -Match ([regex]::Escape('--record-fix ' + [string]$fixture.open[0].finding_id))
        }
        else { $text | Should -Not -Match '--record-fix' }
    }
}

Describe 'Feature 207 iteration 003: the answer to a recorded fix says when the review record''s block is out of date (FR-084)' {
    # The derived block names a round only while that round covers the source as it is. A record written before the fix holds
    # the old block: the sign-off opens over the recorded fix, and the governance check refused the record afterwards.
    BeforeAll {
        . (Join-Path $script:RepoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
        # The governance check's own rule, from the shipped script.
        $tokens = $null; $problems = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:RepoRoot 'extensions/specrew-speckit/scripts/validate-governance.ps1'), [ref]$tokens, [ref]$problems)
        foreach ($name in @('Test-ReviewDerivedIndependenceBlock', 'Write-TrustHardeningWarning')) {
            $rule = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name }, $true) | Select-Object -First 1
            . ([scriptblock]::Create(($rule.Extent.Text -replace "^function $name", "function script:$name")))
        }
        function script:New-BlockCase([string]$Name) {
            $repo = script:New-StopRepo -Root (Join-Path $TestDrive $Name)
            [IO.File]::WriteAllText((Join-Path $repo.root 'specs/001-demo/iterations/007/plan.md'), "# Iteration Plan: 007`n`n**Before a Release**: no`n", $script:Utf8)
            script:Invoke-StopGit $repo.root @('add', '-A'); script:Invoke-StopGit $repo.root @('commit', '-qm', 'plan')
            script:Set-StopBudgetGrant -Repo $repo -Total 3
            $null = script:Invoke-StopRound -Repo $repo -RunId 'run-block-1'
            return [pscustomobject]@{ repo = $repo; record = (Join-Path $repo.root 'specs/001-demo/iterations/007/review.md'); id = [string]@(Get-ReviewCampaignOpenFindings -StoreRoot $repo.store -CampaignId $script:CampaignId)[0].finding_id }
        }
        function script:Write-BlockRecord($Case, [string]$Block) {
            [IO.File]::WriteAllText($Case.record, "# Review`n`n$Block`n`nDone.`n", $script:Utf8)
            script:Invoke-StopGit $Case.repo.root @('add', '-A'); script:Invoke-StopGit $Case.repo.root @('commit', '-qm', 'review record')
        }
        function script:Invoke-BlockRecordFix($Case, [string]$Commit) {
            $output = & pwsh -NoProfile -NonInteractive -File (Join-Path $script:RepoRoot 'scripts/specrew-review.ps1') --project-path $Case.repo.root --feature 001-demo --iteration 007 --record-fix $Case.id --commit $Commit 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0 -Because $output
            $output | Should -Match ('Recorded: finding {0} is fixed by commit' -f $Case.id)
            return $output
        }
        function script:Get-BlockErrors($Case) {
            $errors = [System.Collections.Generic.List[string]]::new()
            Test-ReviewDerivedIndependenceBlock -ReviewLines ([IO.File]::ReadAllLines($Case.record)) -ProjectRoot $Case.repo.root -IterationDirectory (Split-Path -Parent $Case.record) -Errors $errors
            return , $errors
        }
    }

    It 'round, record, fix, recorded fix, sign-off: the answer says so, the check refuses the old block and takes the new one' {
        $case = script:New-BlockCase -Name 'block-order'
        $old = Get-SpecrewDerivedIndependenceBlock -ProjectRoot $case.repo.root
        $old | Should -Match 'run-block-1'
        script:Write-BlockRecord $case $old
        (script:Get-BlockErrors $case).Count | Should -Be 0 -Because 'the record is right when it is written'
        script:Add-StopFix -Repo $case.repo -Number 1
        $before = [IO.File]::ReadAllText($case.record)
        $output = script:Invoke-BlockRecordFix $case 'HEAD'
        (script:Get-StopSignoff -Repo $case.repo).reason | Should -BeExactly 'fixed-after-the-round' -Because 'the ordinary sign-off opens here without another round'
        $refused = script:Get-BlockErrors $case
        $refused.Count | Should -Be 1
        $refused[0] | Should -Match 'does not match what this project''s review store derives'
        ($output -replace '\s+', ' ') | Should -Match 'written before this fix.*before you ask for the review sign-off.*validate-governance\.ps1 -ProjectPath \. -IterationPath specs/001-demo/iterations/007'
        [IO.File]::ReadAllText($case.record) | Should -BeExactly $before -Because 'Specrew does not write the record here'
        $printed = $refused[0].Substring($refused[0].IndexOf('Derived:') + 'Derived:'.Length).Trim()
        script:Write-BlockRecord $case $printed
        (script:Get-BlockErrors $case).Count | Should -Be 0 -Because 'the block the check printed is the one it takes'
    }

    It 'says nothing when <Case>' -ForEach @(
        @{ Id = 1; Case = 'there is no record yet' }, @{ Id = 2; Case = 'the record holds no block' }, @{ Id = 3; Case = 'the record was written after the fix and its block is right' }
    ) {
        $fixture = script:New-BlockCase -Name "block-quiet-$Id"
        if ($Id -eq 2) { script:Write-BlockRecord $fixture 'Reviewed by the crew.' }
        script:Add-StopFix -Repo $fixture.repo -Number 1
        $commit = (@(& git -C $fixture.repo.root rev-parse HEAD))[0]
        if ($Id -eq 3) { script:Write-BlockRecord $fixture (Get-SpecrewDerivedIndependenceBlock -ProjectRoot $fixture.repo.root) }
        (script:Invoke-BlockRecordFix $fixture $commit) | Should -Not -Match 'written before this fix|independent-review block'
    }
}

Describe 'Feature 207 iteration 003 T016: a review in the middle of an iteration answers the recorded fixes (FR-089, FR-085)' {
    BeforeAll {
        # A project in the middle of the implementation: the session names the feature and the iteration, and the last
        # authorized boundary is before-implement. The review command is given neither.
        function script:New-MiddleCase([string]$Name) {
            $repo = script:New-StopRepo -Root (Join-Path $TestDrive $Name)
            New-Item -ItemType Directory -Path (Join-Path $repo.root '.specrew') -Force | Out-Null
            [IO.File]::WriteAllText((Join-Path $repo.root '.specrew/start-context.json'), '{"session_state":{"feature_ref":"001-demo","iteration_number":"007","boundary_enforcement":{"last_authorized_boundary":"before-implement"}}}', $script:Utf8)
            script:Set-StopBudgetGrant -Repo $repo -Total 4
            return $repo
        }
        function script:Invoke-MiddleRound($Repo, [string]$RunId, [string]$Kind = 'findings') {
            return Invoke-ReviewCampaignCommand -RepoRoot $Repo.root -RunId $RunId -AuthorityConfigPath $Repo.config -Ports (script:New-StopPorts -Repo $Repo -Kind $Kind)
        }
    }

    It 'is a round of the iteration''s own review, and the next round is told which commit fixes the finding; <Answer> leaves it <State>' -ForEach @(
        @{ Answer = 'resolved'; State = 'closed'; Count = 0 }, @{ Answer = 'still-open'; State = 'open'; Count = 1 }) {
        $repo = script:New-MiddleCase -Name "middle-$Answer"
        $first = script:Invoke-MiddleRound -Repo $repo -RunId 'run-middle-1'
        $first.status | Should -BeExactly 'terminal'
        $first.campaign_id | Should -BeExactly $script:CampaignId
        $first.authority_mode | Should -BeExactly 'campaign'
        $id = [string]@(Get-ReviewCampaignOpenFindings -StoreRoot $repo.store -CampaignId $script:CampaignId)[0].finding_id
        script:Add-StopFix -Repo $repo -Number 1
        $added = Add-ReviewCampaignFindingFix -RepoRoot $repo.root -StoreRoot $repo.store -CampaignId $script:CampaignId -FindingId $id -Commit 'HEAD'
        $added.written | Should -BeTrue -Because $added.message
        $commit = ([string](& git -C $repo.root rev-parse HEAD)).Trim().Substring(0, 10)
        $script:StopScopes.Clear()
        $null = script:Invoke-MiddleRound -Repo $repo -RunId 'run-middle-2' -Kind $Answer
        @($script:StopScopes[0] -split '\r?\n' | Where-Object { $_.StartsWith("- $id ") }) | Should -Be @("- $id (major) Empty store 1 at src/app.ps1:1 - the crew says commit $commit fixes it; check the files as they are now")
        @(Get-ReviewCampaignOpenFindings -StoreRoot $repo.store -CampaignId $script:CampaignId).Count | Should -Be $Count
        @(Get-ReviewCampaignFindingFixes -RepoRoot $repo.root -StoreRoot $repo.store -CampaignId $script:CampaignId).Count | Should -Be 0 -Because 'the round answered the fix'
        $report = [IO.File]::ReadAllText((Get-ChildItem -LiteralPath $repo.store -Recurse -Filter '*.md' | Where-Object { $_.FullName -match 'run-middle-2' } | Select-Object -First 1).FullName)
        $report | Should -Match '## Fixes Recorded Before This Round'
        $report | Should -Match ([regex]::Escape(('| `{0}` | major | Empty store 1 | `{1}` | src/app.ps1 | {2} |' -f $id, $commit, $Answer)))
    }

    It 'a round that does not answer a recorded fix says so, and the finding stays open' {
        $repo = script:New-MiddleCase -Name 'middle-silent'
        $null = script:Invoke-MiddleRound -Repo $repo -RunId 'run-middle-1'
        $id = [string]@(Get-ReviewCampaignOpenFindings -StoreRoot $repo.store -CampaignId $script:CampaignId)[0].finding_id
        script:Add-StopFix -Repo $repo -Number 1
        $null = Add-ReviewCampaignFindingFix -RepoRoot $repo.root -StoreRoot $repo.store -CampaignId $script:CampaignId -FindingId $id -Commit 'HEAD'
        $null = script:Invoke-MiddleRound -Repo $repo -RunId 'run-middle-2' -Kind 'clean'
        $report = [IO.File]::ReadAllText((Get-ChildItem -LiteralPath $repo.store -Recurse -Filter '*.md' | Where-Object { $_.FullName -match 'run-middle-2' } | Select-Object -First 1).FullName)
        $report | Should -Match 'src/app\.ps1 \| not answered, so the finding stays open \|'
        @(Get-ReviewCampaignOpenFindings -StoreRoot $repo.store -CampaignId $script:CampaignId).Count | Should -Be 1
    }
}

Describe 'Feature 207 iteration 003 T015: a fix that no review round has seen holds two steps (FR-088)' {
    # The sign-off of an iteration before a release, by the ordinary line, and the feature closeout. The refusal names each
    # fix and the one way out, a review round, and the round does clear it.
    BeforeAll {
        . (Join-Path $script:RepoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
        function script:New-HeldCase([string]$Name, [string]$Before = 'yes') {
            $repo = script:New-StopRepo -Root (Join-Path $TestDrive $Name)
            [IO.File]::WriteAllText((Join-Path $repo.root 'specs/001-demo/iterations/007/plan.md'), "# Iteration Plan: 007`n`n**Before a Release**: $Before`n", $script:Utf8)
            script:Invoke-StopGit $repo.root @('add', '-A'); script:Invoke-StopGit $repo.root @('commit', '-qm', 'plan')
            script:Set-StopBudgetGrant -Repo $repo -Total 4
            $null = script:Invoke-StopRound -Repo $repo -RunId 'run-held-1'
            $id = [string]@(Get-ReviewCampaignOpenFindings -StoreRoot $repo.store -CampaignId $script:CampaignId)[0].finding_id
            script:Add-StopFix -Repo $repo -Number 1
            $added = Add-ReviewCampaignFindingFix -RepoRoot $repo.root -StoreRoot $repo.store -CampaignId $script:CampaignId -FindingId $id -Commit 'HEAD'
            $added.written | Should -BeTrue -Because $added.message
            return [pscustomobject]@{ repo = $repo; id = $id; commit = ([string](& git -C $repo.root rev-parse HEAD)).Trim().Substring(0, 10) }
        }
        function script:Get-CloseoutRefusal($Case) {
            try { Invoke-ReviewUnreviewedFixesCloseoutGate -ProjectRoot $Case.repo.root -FeatureRef '001-demo'; return '' } catch { return [string]$_.Exception.Message }
        }
    }

    It 'the sign-off before a release is refused, names the fix and the round, and the round opens it' {
        $case = script:New-HeldCase -Name 'held-release'
        $packet = script:Get-StopSignoff -Repo $case.repo
        $packet.gate_allows | Should -BeFalse
        $packet.reason | Should -BeExactly 'fixes-not-reviewed'
        $packet.message | Should -Match 'This iteration is before a release, and these fixes have not been reviewed:'
        $packet.message | Should -Match ([regex]::Escape(('{0} (major) Empty store 1 at src/app.ps1:1 - commit {1}' -f $case.id, $case.commit)))
        $packet.message | Should -Match ([regex]::Escape('Run a review round: specrew review --live'))
        $packet.message | Should -Not -Match 'partial'
        $null = script:Invoke-StopRound -Repo $case.repo -RunId 'run-held-2' -Kind 'resolved'
        $after = script:Get-StopSignoff -Repo $case.repo
        $after.gate_allows | Should -BeTrue -Because ('{0}: {1}' -f $after.reason, $after.message)
    }

    It 'the feature closeout is refused after a sign-off over the fix, and the round clears it' {
        $case = script:New-HeldCase -Name 'held-closeout' -Before 'no'
        (script:Get-StopSignoff -Repo $case.repo).gate_allows | Should -BeTrue
        $refusal = script:Get-CloseoutRefusal $case
        $refusal | Should -Match 'feature-closeout refused'
        $refusal | Should -Match ([regex]::Escape(('{0} (major) Empty store 1 at src/app.ps1:1 - commit {1}, iteration 007' -f $case.id, $case.commit)))
        $refusal | Should -Match ([regex]::Escape('specrew review --live --feature 001-demo --iteration 007'))
        $null = script:Invoke-StopRound -Repo $case.repo -RunId 'run-held-2' -Kind 'resolved'
        script:Get-CloseoutRefusal $case | Should -BeExactly ''
    }

    It 'a fix whose place was changed back later still holds the closeout: no review has seen it' {
        $case = script:New-HeldCase -Name 'held-back' -Before 'no'
        [IO.File]::WriteAllText((Join-Path $case.repo.root 'src/app.ps1'), "function Get-Answer { 42 }`n", $script:Utf8)
        script:Invoke-StopGit $case.repo.root @('add', '-A'); script:Invoke-StopGit $case.repo.root @('commit', '-qm', 'back')
        script:Get-CloseoutRefusal $case | Should -Match ([regex]::Escape($case.id))
    }

    It 'nothing is refused without a recorded fix, and a finding the human deferred after its fix holds nothing' {
        $repo = script:New-StopRepo -Root (Join-Path $TestDrive 'held-none')
        script:Get-CloseoutRefusal ([pscustomobject]@{ repo = $repo }) | Should -BeExactly ''
        $case = script:New-HeldCase -Name 'held-deferred'
        script:Add-StopTypedDecision -Repo $case.repo -FindingId $case.id -Destination 'the next release'
        script:Get-CloseoutRefusal $case | Should -BeExactly ''
        (script:Get-StopSignoff -Repo $case.repo).reason | Should -BeExactly 'latest-result-not-current'
    }
}
