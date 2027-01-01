# The project the review loop suites run on: a real Git repository with one iteration, a fixture reviewer, and the round,
# typed-line and sign-off helpers. Dot-sourced inside a suite's BeforeAll by review-loop-stops, review-earlier-findings,
# review-recorded-fixes and review-next-iteration. It was review-loop-stops' own BeforeAll until feature 207 iteration 003.

$script:RepoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
. (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/_load.ps1')
. (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/continuous-co-review-navigator.ps1')
. (Join-Path $script:RepoRoot 'scripts/internal/continuous-co-review/signoff-gate-wiring.ps1')
# Round A finding 1: a grant is spent only when its cited verdict was typed; the fixture records that verdict.
foreach ($dependency in @('ConversationCaptureAccessor', 'HumanAuthorityStore')) { . (Join-Path $script:RepoRoot ('scripts/internal/bootstrap/' + $dependency + '.ps1')) }
. (Join-Path $script:RepoRoot 'tests/support/cited-typed-turn.ps1')
$script:CampaignId = Get-ReviewCampaignIdForIteration -FeatureId '001-demo' -IterationNumber '007'
$script:Utf8 = [Text.UTF8Encoding]::new($false)
$script:Releasing = @('boundary-clean', 'review-current', 'boundary-finalized', 'boundary-human-disposition')

function script:Invoke-StopGit([string]$Root, [string[]]$Arguments) {
    $null = & git -C $Root -c user.name=t -c user.email=t@example.invalid @Arguments 2>&1
    if ($LASTEXITCODE -ne 0) { throw ('fixture-git-failed:' + ($Arguments -join ' ')) }
}

function script:New-StopRepo([string]$Root) {
    New-Item -ItemType Directory -Path (Join-Path $Root 'specs/001-demo/iterations/007') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $Root 'src') -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $Root 'src/app.ps1'), "function Get-Answer { 42 }`n", $script:Utf8)
    [IO.File]::WriteAllText((Join-Path $Root 'specs/001-demo/spec.md'), '# Demo design context', $script:Utf8)
    [IO.File]::WriteAllText((Join-Path $Root '.gitignore'), ".specrew/review/`n", $script:Utf8)
    script:Invoke-StopGit $Root @('init', '-q')
    script:Invoke-StopGit $Root @('branch', '-m', 'main')
    script:Invoke-StopGit $Root @('add', '-A')
    script:Invoke-StopGit $Root @('commit', '-qm', 'initial')
    $config = Join-Path $Root 'authority.json'
    [IO.File]::WriteAllText($config, '{"schema_version":"1.0","mode":"campaign"}', $script:Utf8)
    return [pscustomobject]@{ root = $Root; config = $config; store = (Join-Path $Root '.specrew/review/authority'); external = ($Root + '-ext') }
}

# The crew's fix between rounds: the tree moves.
function script:Add-StopFix([pscustomobject]$Repo, [int]$Number) {
    [IO.File]::WriteAllText((Join-Path $Repo.root 'src/app.ps1'), "function Get-Answer { 42 + $Number - $Number }`n", $script:Utf8)
    script:Invoke-StopGit $Repo.root @('add', '-A')
    script:Invoke-StopGit $Repo.root @('commit', '-qm', "fix $Number")
}

function script:Set-StopBudgetGrant([pscustomobject]$Repo, [int]$Total, [string[]]$HostOrder = @()) {
    $resolution = [pscustomobject]@{
        budget_total = $Total; host_order = @($HostOrder); host_order_stated = (@($HostOrder).Count -gt 0); infra_failure_cap = 2
        budget_source = 'plan'; ceiling = 10; plan_path = 'specs/001-demo/plan.md'; plan_hash = ('a' * 64)
    }
    $fact = New-ReviewBudgetGrantFact -CampaignId $script:CampaignId -Resolution $resolution -VerdictEntry 'auth-stop-verdict' -ObservedAt '2026-11-08T08:00:00.0000000+00:00'
    $null = Add-ReviewCampaignBudgetGrantFact -StoreRoot $Repo.store -Fact $fact
    $null = Add-SpecrewTestLedgerVerdict -ProjectRoot $Repo.root -AuthorizationId 'auth-stop-verdict'
}

# Three reviewers set up and authorized; the code's writer is claude, so the engine's own pick is codex, then copilot.
function script:Set-StopReviewers([pscustomobject]$Repo) {
    $rows = foreach ($h in @(@{ host = 'codex'; rank = 90 }, @{ host = 'claude'; rank = 85 }, @{ host = 'copilot'; rank = 80 })) {
        [ordered]@{ host = $h.host; model = 'fixture'; adapter_id = ('reviewer-host-adapter-' + $h.host); allowed = $true; installed = $true
            review_class_rank = $h.rank; model_source = 'fixture'; cost_class = 'non-default'; authorization_ref = ('fixture-authorized-' + $h.host)
            fallback_allowed = $false; timeout_seconds = 0 }
    }
    New-Item -ItemType Directory -Path (Join-Path $Repo.root '.specrew') -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $Repo.root '.specrew/reviewer-hosts.json'), (([ordered]@{ schema_version = '1.0'; hosts = @($rows) }) | ConvertTo-Json -Depth 8), $script:Utf8)
}

# What the reviewer brings back. Kind: 'findings' (a complete review with one major finding), 'clean' (a complete review
# with none, answering no open finding), 'resolved' / 'still-open' (a clean complete review that answers every open
# finding it was given with that status), 'reworded' (a complete review reporting the same defect reworded, on a
# shifted line, answering nothing), 'partial' (a timed-out run with half a review and one finding), 'mismatch' (a
# complete review answering another run: an identity mismatch), 'violated' (a complete clean review from a reviewer
# that changed the frozen copy). Every invocation's review scope is kept in $script:StopScopes.
$script:StopScopes = [System.Collections.Generic.List[string]]::new()
function script:New-StopPorts([pscustomobject]$Repo, [string]$Kind, [string]$HostName = '') {
    # Feature 207 E214: 'two-findings' (a complete review with two majors) and 'round11' (round 11's shape: a complete
    # review with no new findings, verdict "findings", answering the first open finding resolved and the rest still-open).
    # Feature 207 E214 (reopened after round 12's unstored lead): 'conflict-resolved-first' and 'conflict-still-open-first'
    # answer every open finding twice, resolved and still-open, in that order or the other; 'duplicate-resolved' answers
    # every open finding resolved twice.
    # Feature 207 round 13 (finding-3ea8cce38126191d): 'case-resolved-first' and 'case-still-open-first' answer every open
    # finding still-open by its exact id and resolved by the same id in upper case, in either order; 'case-only-resolved'
    # answers each only resolved, in upper case; 'unknown-resolved' answers each still-open and also answers resolved an id
    # no finding has (finding-0123456789abcdef).
    $findingCount = if ($Kind -cin @('clean', 'violated', 'resolved', 'still-open', 'docs-only', 'round11', 'conflict-resolved-first', 'conflict-still-open-first', 'duplicate-resolved', 'case-resolved-first', 'case-still-open-first', 'case-only-resolved', 'unknown-resolved')) { 0 } elseif ($Kind -ceq 'two-findings') { 2 } else { 1 }
    # 'docs-only': a complete clean review that declares it examined only README.md (round B finding 2).
    $examined = if ($Kind -ceq 'docs-only') { @('README.md') } else { @('src/app.ps1') }
    $title = if ($Kind -ceq 'reworded') { 'Store lookup throws when empty' } else { 'Empty store {0}' }
    $line = if ($Kind -ceq 'reworded') { 'src/app.ps1:3' } else { 'src/app.ps1:1' }
    $findings = @(for ($i = 1; $i -le $findingCount; $i++) {
            [pscustomobject][ordered]@{ local_id = "local-$i"; severity = 'major'; title = ($title -f $i); description = "Get-Answer reads the store. Failure scenario: when the store is empty, step $i throws instead of returning null."; location = $line }
        })
    if ($Kind -cin @('mixed', 'mixed-violated', 'mixed-partial')) {
        # Feature 207 E118: beside the major, a blocking finding with no failure scenario (the ingestor marks it down), a minor and a note.
        $findings += @(
            [pscustomobject][ordered]@{ local_id = 'local-down'; severity = 'blocking'; title = 'Lock is never released'; description = 'The lock stays held after an error.'; location = 'src/app.ps1:7' }
            [pscustomobject][ordered]@{ local_id = 'local-minor'; severity = 'minor'; title = 'Wording of the help text'; description = 'The help text repeats a word.'; location = 'src/app.ps1:8' }
            [pscustomobject][ordered]@{ local_id = 'local-note'; severity = 'note'; title = 'A longer name would help'; description = 'The name is short.'; location = 'src/app.ps1:9' }
        )
    }
    $answer = if ($Kind -cin @('resolved', 'still-open', 'round11', 'conflict-resolved-first', 'conflict-still-open-first', 'duplicate-resolved', 'case-resolved-first', 'case-still-open-first', 'case-only-resolved', 'unknown-resolved')) { $Kind } else { '' }
    $scopes = $script:StopScopes
    $completion = if ($Kind -cin @('partial', 'mixed-partial')) { 'partial' } else { 'complete' }
    $verdict = if ($Kind -cin @('partial', 'mixed-partial')) { 'incomplete' } elseif ($findingCount -gt 0 -or $Kind -cin @('round11', 'conflict-resolved-first', 'conflict-still-open-first', 'case-resolved-first', 'case-still-open-first', 'unknown-resolved')) { 'findings' } else { 'pass' }
    $candidate = [pscustomobject][ordered]@{ schema_version = '1.0'; run_id = 'x'; target_digest = 'x'; completion = $completion; verdict = $verdict; summary = 'stop fixture'; findings = $findings; examined_paths = @($examined) }
    $mismatch = ($Kind -ceq 'mismatch')
    $prompt = Join-Path $Repo.root 'prompt.txt'
    if (-not (Test-Path -LiteralPath $prompt)) { [IO.File]::WriteAllText($prompt, 'review the target', $script:Utf8) }
    $harness = [pscustomobject]@{
        id = $(if ($HostName) { 'fixture-' + $HostName } else { 'fixture-stop' })
        preflight = { param($invocation) [pscustomobject]@{ ok = $true; reason = 'fixture-ready' } }
        invoke = {
            param($invocation, $environment)
            $payload = $candidate | Select-Object *
            $payload.target_digest = [string]$invocation.target_digest
            $payload.run_id = $(if ($mismatch) { 'run-someone-else' } else { [string]$invocation.run_id })
            $scopes.Add([string]$invocation.review_scope) | Out-Null
            if ($answer) {
                $given = @([regex]::Matches([string]$invocation.review_scope, 'finding-[0-9a-f]{16}') | ForEach-Object { $_.Value } | Select-Object -Unique)
                $answers = for ($g = 0; $g -lt $given.Count; $g++) {
                    $upper = $given[$g].ToUpperInvariant()
                    if ($answer -ceq 'case-resolved-first') { [pscustomobject][ordered]@{ finding_id = $upper; status = 'resolved' }; [pscustomobject][ordered]@{ finding_id = $given[$g]; status = 'still-open' }; continue }
                    if ($answer -ceq 'case-still-open-first') { [pscustomobject][ordered]@{ finding_id = $given[$g]; status = 'still-open' }; [pscustomobject][ordered]@{ finding_id = $upper; status = 'resolved' }; continue }
                    if ($answer -ceq 'case-only-resolved') { [pscustomobject][ordered]@{ finding_id = $upper; status = 'resolved' }; continue }
                    if ($answer -ceq 'unknown-resolved') { [pscustomobject][ordered]@{ finding_id = $given[$g]; status = 'still-open' }; if ($g -eq 0) { [pscustomobject][ordered]@{ finding_id = 'finding-0123456789abcdef'; status = 'resolved' } }; continue }
                    $statuses = switch -CaseSensitive ($answer) {
                        'round11' { , @($(if ($g -eq 0) { 'resolved' } else { 'still-open' })) }
                        'conflict-resolved-first' { , @('resolved', 'still-open') }
                        'conflict-still-open-first' { , @('still-open', 'resolved') }
                        'duplicate-resolved' { , @('resolved', 'resolved') }
                        default { , @($answer) }
                    }
                    foreach ($status in @($statuses)) { [pscustomobject][ordered]@{ finding_id = $given[$g]; status = $status } }
                }
                $payload | Add-Member -NotePropertyName finding_resolutions -NotePropertyValue @($answers)
            }
            [IO.File]::WriteAllText([string]$invocation.candidate_result_path, ($payload | ConvertTo-Json -Depth 20 -Compress), [Text.UTF8Encoding]::new($false))
            [pscustomobject]@{ exit_code = 0; output_activity = $true }
        }.GetNewClosure()
    }
    if ($HostName) { $harness | Add-Member -NotePropertyName host -NotePropertyValue $HostName -Force }
    $runtime = switch ($Kind) {
        'partial' { New-ReviewFixtureRuntimePort -Outcome timed-out }
        'mixed-partial' { New-ReviewFixtureRuntimePort -Outcome timed-out }
        'violated' { New-ReviewFixtureRuntimePort -Outcome completed -Containment violated }
        'mixed-violated' { New-ReviewFixtureRuntimePort -Outcome completed -Containment violated }
        default { New-ReviewFixtureRuntimePort -Outcome completed }
    }
    return [pscustomobject]@{
        target = New-GitReviewTargetPort -OriginRepo $Repo.root -ExternalRoot $Repo.external
        harness = $harness; runtime = $runtime; verification = New-ReviewFixtureVerificationPort
        clock = New-ReviewSystemClockPort; prompt_path = $prompt
    }
}

function script:Invoke-StopRound([pscustomobject]$Repo, [string]$RunId, [string]$Kind = 'findings') {
    return Invoke-ReviewCampaignCommand -RepoRoot $Repo.root -FeatureId '001-demo' -IterationNumber '007' -RunId $RunId `
        -AuthorityConfigPath $Repo.config -Ports (script:New-StopPorts -Repo $Repo -Kind $Kind)
}

# Ports for whichever reviewer the engine chose; $Behaviour maps a reviewer to the kind it brings back.
function script:New-StopPortsFactory([pscustomobject]$Repo, [hashtable]$Behaviour, [System.Collections.Generic.List[string]]$Invoked) {
    $repoForPorts = $Repo
    $makePorts = ${function:script:New-StopPorts}
    return {
        param([string]$HostName)
        $Invoked.Add($HostName) | Out-Null
        $kind = if ($Behaviour.ContainsKey($HostName)) { [string]$Behaviour[$HostName] } else { 'findings' }
        return (& $makePorts -Repo $repoForPorts -Kind $kind -HostName $HostName)
    }.GetNewClosure()
}

function script:Invoke-StopHostRound([pscustomobject]$Repo, [string]$RunId, [scriptblock]$Factory) {
    return Invoke-ReviewCampaignCommand -RepoRoot $Repo.root -FeatureId '001-demo' -IterationNumber '007' -RunId $RunId `
        -AuthorityConfigPath $Repo.config -CodeWriterHost 'claude' -PortsFactory $Factory
}

function script:Get-StopCounter([pscustomobject]$Repo) {
    return Get-ReviewCampaignRoundBudgetState -StoreRoot $Repo.store -CampaignId $script:CampaignId -RepoRoot $Repo.root
}

function script:Get-StopPauseFacts([pscustomobject]$Repo) {
    return @(Get-ReviewCampaignPauseRecords -StoreRoot $Repo.store -CampaignId $script:CampaignId | ForEach-Object { $_.pause })
}

function script:Get-StopReservationCount([pscustomobject]$Repo) {
    return @(Get-ReviewAuthorityCampaignFacts -StoreRoot $Repo.store -CampaignId $script:CampaignId -Kind reservations).Count
}

function script:Get-StopSignoff([pscustomobject]$Repo) {
    return Get-ReviewCampaignVerdictPacketDecision -RepoRoot $Repo.root -FeatureId '001-demo' -IterationNumber '007'
}

# A round whose reviewer brings back one finding, with $Value as its earlier_finding_id.
function script:Invoke-StopNamingRound([pscustomobject]$Repo, [string]$RunId, $Value, [switch]$Without, [scriptblock]$Also, [string]$Iteration = '007') {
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
    return Invoke-ReviewCampaignCommand -RepoRoot $Repo.root -FeatureId '001-demo' -IterationNumber $Iteration -RunId $RunId -AuthorityConfigPath $Repo.config -Ports $ports
}

# What a typed `defer finding <id> to <destination>` or `drop finding <id>` leaves: the stored, applied line and the
# finding's disposition naming it.
function script:Add-StopTypedDecision([pscustomobject]$Repo, [string]$FindingId, [string]$Destination = '') {
    $answer = if ($Destination) { 'defer' } else { 'drop' }
    $text = if ($Destination) { "defer finding $FindingId to $Destination" } else { "drop finding $FindingId" }
    $hash = ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text)))).ToLowerInvariant()
    $reference = 'typed-stop-answer:' + $hash.Substring(0, 32); $turn = 'turn-' + $answer + '-' + $hash.Substring(0, 6); $now = [DateTimeOffset]::UtcNow.ToString('o')
    $line = [pscustomobject][ordered]@{
        schema_version = '1.0'; fact_type = 'review-stop-answer'; authority_kind = 'human'; authorized_by = 'unattributed-human'
        answer = $answer; finding = $FindingId; argument = $Destination; verdict_text = $text; response_hash = $hash
        evidence_source = 'hook-captured-user-prompt'; source_event = 'UserPromptSubmit'; host_kind = 'claude'; turn_identity = $turn
        campaign_id = $script:CampaignId; run_id = 'run-stop-1'; stop_kind = 'b-dispute-or-defer'; observed_at = $now; spent_at = $now; authorization_ref = $reference
    }
    $folder = Join-Path $Repo.root '.specrew/review/stop-answer/run-stop-1'
    New-Item -ItemType Directory -Path $folder -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $folder ('{0}-{1}-{2}.json' -f $answer, $hash.Substring(0, 16), $turn)), ($line | ConvertTo-Json -Depth 4), $script:Utf8)
    $null = Add-ReviewCampaignFindingDisposition -StoreRoot $Repo.store -CampaignId $script:CampaignId -FindingKey $FindingId -Answer $answer -Argument $Destination `
        -AuthorizationRef $reference -ObservedAt $now -TurnIdentity $turn
}

function script:New-StopDecidedRepo([string]$Name, [string[]]$Decide = @('defer', 'drop'), [string]$Kind = 'two-findings') {
    $repo = script:New-StopRepo -Root (Join-Path $TestDrive $Name)
    script:Set-StopBudgetGrant -Repo $repo -Total 4
    $null = script:Invoke-StopRound -Repo $repo -RunId 'run-decided-1' -Kind $Kind
    $found = @(Get-ReviewCampaignOpenFindings -StoreRoot $repo.store -CampaignId $script:CampaignId)
    for ($i = 0; $i -lt $Decide.Count; $i++) {
        if ($Decide[$i] -ceq 'defer') { script:Add-StopTypedDecision -Repo $repo -FindingId ([string]$found[$i].finding_id) -Destination 'the next release' }
        elseif ($Decide[$i] -ceq 'drop') { script:Add-StopTypedDecision -Repo $repo -FindingId ([string]$found[$i].finding_id) }
    }
    script:Add-StopFix -Repo $repo -Number 1
    return [pscustomobject]@{ repo = $repo; found = $found }
}
