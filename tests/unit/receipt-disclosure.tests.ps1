# Feature 202 T004 (FR-007, FR-009, FR-010; B4F-108 defect 3): a reply that is not recorded is SAID, in the same
# turn, with its actual cause and whether it was used - and never attributed to a channel the human did not use.
#
# Through the REAL handover provider at UserPromptSubmit, with the deployed-store layout it loads from (the same
# harness as workshop-confirm-not-bound). The provider's inject stdout is what the agent receives that turn.
#
# RED before T004: every refusal below returned $null in silence (case 1 is the product-records refusal the
# acceptance names); the conformance repair message asserted a picker or dismissed question UI for any
# unreceipted product record; no health line; no recovery question.
#
# Mutations that turn this file red: restore any bare `return $null` in Write-SpecrewWorkshopAuthorityReceipt;
# drop the outcome disclosure from the prompt-entry branch; reintroduce the selection-channel sentence; let the
# recovery "yes" also mint a workshop receipt; delete instead of setting the stuck record aside.
$ErrorActionPreference = 'Stop'
$script:Failures = 0
function Assert-True { param([bool]$Condition, [string]$Message) if ($Condition) { Write-Host ('  PASS: ' + $Message) } else { Write-Host ('  FAIL: ' + $Message); $script:Failures++ } }

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$provider = Join-Path $repoRoot 'scripts/internal/specrew-handover-provider.ps1'
$storeSource = Join-Path $repoRoot 'extensions/specrew-speckit/scripts/workshop-authority-store.ps1'
. $storeSource
. (Join-Path $repoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
. (Join-Path $repoRoot 'scripts/internal/specrew-consumer-language.ps1')
. (Join-Path $repoRoot 'tests/support/workshop-shown-question.ps1')

function New-WorkshopFixture {
    param([ValidateSet('product-domain', 'agenda')][string]$Phase = 'product-domain', [switch]$ProductRecorded)
    $root = Join-Path ([IO.Path]::GetTempPath()) ('rdis-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $feature = '001-mail-summary'
    foreach ($d in @('.specrew/handover', '.specrew/runtime', '.specify/extensions/specrew-speckit/scripts', "specs/$feature/workshop")) {
        New-Item -ItemType Directory -Path (Join-Path $root $d) -Force | Out-Null
    }
    Copy-Item -LiteralPath $storeSource -Destination (Join-Path $root '.specify/extensions/specrew-speckit/scripts/workshop-authority-store.ps1') -Force
    Set-Content -LiteralPath (Join-Path $root '.specrew/config.yml') -Value 'version: 1' -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $root "specs/$feature/spec.md") -Value '# Mail Summary' -Encoding UTF8
    if ($ProductRecorded) {
        Set-Content -LiteralPath (Join-Path $root "specs/$feature/workshop/product-domain.md") -Value "# Product`n`ndone" -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root "specs/$feature/workshop/product-domain.yml") -Value "schema: v1`n" -Encoding UTF8
    }
    $controller = [ordered]@{ human_turn_contract = 'typed-turns-v1'; agenda_contract = 'complete-coverage-v1'; agenda_status = 'pending-confirmation'; selected = @('architecture-core'); workshop = @{} }
    [IO.File]::WriteAllText((Join-Path $root "specs/$feature/lens-applicability.json"), ($controller | ConvertTo-Json -Depth 8), [Text.UTF8Encoding]::new($false))
    $question = [ordered]@{ schema = 'v3'; status = 'workshop-active'; scope = 'feature'; feature_ref = $feature; iteration_number = ''; lens = ''
        phase = $Phase; agenda_status = 'pending-confirmation'; question = 'Who is this for?'; message_hash = ('a' * 64); artifact_path = '' }
    [IO.File]::WriteAllText((Join-Path $root '.specrew/handover/workshop-question.json'), ($question | ConvertTo-Json -Depth 8), [Text.UTF8Encoding]::new($false))
    $ctx = [ordered]@{ schema = 'v2'; session_state = [ordered]@{ active = $true; feature_ref = $feature; boundary_type = 'specify'; host = 'claude' } }
    [IO.File]::WriteAllText((Join-Path $root '.specrew/start-context.json'), ($ctx | ConvertTo-Json -Depth 8), [Text.UTF8Encoding]::new($false))
    return $root
}
function Invoke-Provider { param([string]$Root, [string]$Reply, [string]$Origin, [string]$Session) $extra = @(if ($Origin) { "--turn-origin", $Origin }) + @(if ($Session) { "--session-id", $Session }); $shown = Add-SpecrewTestShownQuestion -ProjectRoot $Root; return ((& pwsh -NoProfile -File $provider --project-root $Root --host-kind claude --source-event UserPromptSubmit --last-user-message $Reply --transcript-path $shown @extra 2>&1 | ForEach-Object { [string]$_ }) -join "`n") }
# T022 (FR-033): the latest outcome, from the session's own record (a session-less call keeps one at the runtime root).
function Get-OutcomePath { param([string]$Root, [string]$Session) return (Get-SpecrewWorkshopReceiptOutcomePath -ProjectRoot $Root -HostKind 'claude' -SessionId $Session) }
function Read-Outcomes { param([string]$Root, [string]$Session) $p = Get-OutcomePath $Root $Session; if (-not (Test-Path -LiteralPath $p)) { return @() }; return @((Get-Content -LiteralPath $p -Raw -Encoding UTF8 | ConvertFrom-Json).last) }
function Test-Receipt { param([string]$Root) return (Test-Path -LiteralPath (Join-Path $Root '.specrew/runtime/workshop-authority.jsonl')) }
function Get-ReceiptCount { param([string]$Root) $p = Join-Path $Root '.specrew/runtime/workshop-authority.jsonl'; if (-not (Test-Path -LiteralPath $p)) { return 0 }; return @(Get-Content -LiteralPath $p | Where-Object { $_.Trim() }).Count }
function Get-HashOf { param([string]$Text) return ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($Text.Trim())))).ToLowerInvariant() }
function Test-NoBannedNoun { param([string]$Text, [string]$Label) $found = @(Get-SpecrewBannedConsumerNoun -Text $Text); Assert-True ($found.Count -eq 0) ("{0}: no internal noun reaches the human ({1})" -f $Label, ($found -join ',')) }

Write-Host 'receipt-disclosure'
$roots = New-Object System.Collections.Generic.List[string]
try {
    Write-Host '  --- case 1: the product-records refusal is said with its cause (was silent) ---'
    $r1 = New-WorkshopFixture -Phase 'product-domain' -ProductRecorded; $roots.Add($r1)
    $reply = 'It is for support staff who read the shared inbox.'
    $out = Invoke-Provider -Root $r1 -Reply $reply
    Assert-True ($out -match 'your last reply was not used as your workshop answer, because the product-domain answers for this feature are already recorded') 'case 1: the turn says the reply was not used, and why'
    Assert-True ($out -match 'The question is still open, and your earlier answers are unchanged\.') 'case 1: it says the question is still open and nothing earlier changed'
    $rows = @(Read-Outcomes $r1)
    Assert-True ($rows.Count -eq 1 -and $rows[0].reason -eq 'product-answers-already-recorded' -and -not [bool]$rows[0].consumed) 'case 1: the outcome is recorded: refused, not consumed'
    Assert-True ($rows.Count -eq 1 -and $rows[0].response_hash -eq (Get-HashOf $reply) -and -not ((Get-Content (Get-OutcomePath $r1 '') -Raw).Contains('support staff'))) 'case 1: the record holds the reply hash, never the reply text'
    Assert-True (-not (Test-Receipt $r1)) 'case 1: no receipt'
    Test-NoBannedNoun -Text $out -Label 'case 1'

    Write-Host '  --- case 2: a reply that repeats recorded hook output names that cause, never a channel ---'
    $r2 = New-WorkshopFixture -Phase 'product-domain'; $roots.Add($r2)
    $replayed = 'Specrew asks: who is this for, and what is their pain?'
    $line = ([ordered]@{ schema_version = '1.0'; output_hash = (Get-HashOf $replayed); event = 'Stop'; host = 'claude'; output_kind = 'payload'; observed_at = '2026-10-13T00:00:00Z' } | ConvertTo-Json -Compress) + "`n"
    [IO.File]::WriteAllText((Join-Path $r2 '.specrew/runtime/hook-output-authority.jsonl'), $line, [Text.UTF8Encoding]::new($false))
    $out = Invoke-Provider -Root $r2 -Reply $replayed
    Assert-True ($out -match 'because it repeats text Specrew itself showed') 'case 2: the actual cause is named'
    Assert-True ($out -notmatch '(?i)picker|selection channel|question UI') 'case 2: no channel is attributed'
    Assert-True (-not (Test-Receipt $r2)) 'case 2: no receipt'

    Write-Host '  --- case 3: records that cannot be read this turn: degraded, said, nothing implied lost ---'
    $r3 = New-WorkshopFixture -Phase 'product-domain'; $roots.Add($r3)
    [IO.File]::WriteAllText((Join-Path $r3 '.specrew/runtime/hook-output-authority.jsonl'), '', [Text.UTF8Encoding]::new($false))
    $holder = [IO.File]::Open((Join-Path $r3 '.specrew/runtime/hook-output-authority.jsonl'), 'Open', 'ReadWrite', 'None')
    try { $out = Invoke-Provider -Root $r3 -Reply 'It is for support staff.' } finally { $holder.Dispose() }
    Assert-True ($out -match 'because Specrew could not read its own records to check the reply this turn') 'case 3: the cause is named'
    Assert-True ($out -match 'Nothing is deleted; they can send the same answer again next turn\.') 'case 3: the remedy, with no implied loss'
    $rows = @(Read-Outcomes $r3)
    Assert-True ($rows.Count -eq 1 -and $rows[0].status -eq 'degraded' -and $rows[0].reason -eq 'record-check-unavailable') 'case 3: journaled as degraded, not as a replay'

    Write-Host '  --- case 4: ordinary conversation (no open workshop question) stays silent ---'
    $r4 = New-WorkshopFixture -Phase 'product-domain'; $roots.Add($r4)
    Remove-Item -LiteralPath (Join-Path $r4 '.specrew/handover/workshop-question.json') -Force
    $out = Invoke-Provider -Root $r4 -Reply 'What does the next stage do?'
    Assert-True ($out -notmatch 'was not used as your workshop answer') 'case 4: no disclosure'
    Assert-True (@(Read-Outcomes $r4).Count -eq 0) 'case 4: nothing journaled'

    Write-Host '  --- case 5: the conformance repair message names the real cause, never a selection channel ---'
    $conformance = [IO.File]::ReadAllText((Join-Path $repoRoot 'extensions/specrew-speckit/scripts/specrew-conformance-provider.ps1'))
    Assert-True ($conformance -notmatch '(?i)selection channel') 'case 5: the provider no longer carries the selection-channel sentence'
    Assert-True ($conformance -match 'Get-SpecrewWorkshopLatestRefusal' -and $conformance -match 'Get-SpecrewWorkshopRefusalCauseText') 'case 5: the repair message reads the journaled cause'
    $latest = Get-SpecrewWorkshopLatestRefusal -ProjectRoot $r1 -FeatureRef '001-mail-summary' -Phase 'product-domain'
    Assert-True ($null -ne $latest -and (Get-SpecrewWorkshopRefusalCauseText -Reason $latest.reason) -eq 'the product-domain answers for this feature are already recorded') 'case 5: the cause the repair message would show is the real one'

    Write-Host '  --- case 6: every disclosure sentence passes the banned-noun check ---'
    foreach ($reason in 'matches-hook-output', 'not-typed-by-human', 'record-check-unavailable', 'product-answers-already-recorded', 'product-answers-missing', 'agenda-not-shown', 'agenda-changed', 'agenda-already-confirmed', 'lens-not-on-agenda', 'lens-already-closed', 'question-record-invalid', 'question-record-unreadable', 'workshop-records-missing', 'workshop-records-incompatible', 'reply-write-failed', 'unknown-reason') {
        $text = Get-SpecrewWorkshopReceiptOutcomeDisclosure -Outcome ([pscustomobject]@{ status = 'refused'; reason = $reason })
        Assert-True ($text -match 'was not used as your workshop answer' -and $text -notmatch '(?i)lost|selection channel') ("case 6 [{0}]: says not used, implies no loss" -f $reason)
        Test-NoBannedNoun -Text $text -Label ("case 6 [{0}]" -f $reason)
    }

    Write-Host '  --- case 7: the health line shows only while degraded ---'
    $r7 = New-WorkshopFixture; $roots.Add($r7)
    Assert-True ($null -eq (Get-SpecrewReplyRecordingHealthLine -ProjectRoot $r7)) 'case 7: healthy -> no line'
    New-Item -ItemType Directory -Force -Path (Join-Path $r7 '.specrew/runtime/hook-output-buffer') | Out-Null
    [IO.File]::WriteAllText((Join-Path $r7 '.specrew/runtime/hook-output-buffer/123-abc.jsonl'), '{"schema_version":"1.0","output_hash":"00"}' + "`n")
    $health = Get-SpecrewReplyRecordingHealthLine -ProjectRoot $r7
    Assert-True ($health -match '^Reply recording: degraded since' -and $health -match 'nothing is lost') 'case 7: a pending buffer -> the degraded line'
    Test-NoBannedNoun -Text $health -Label 'case 7'
    $where = Get-Content (Join-Path $repoRoot 'scripts/specrew-where.ps1') -Raw
    Assert-True ($where -match 'Get-SpecrewReplyRecordingHealthLine') 'case 7: where (and status, its alias) shows the line'
    $boot = Get-Content (Join-Path $repoRoot 'scripts/internal/specrew-bootstrap-provider.ps1') -Raw
    Assert-True ($boot -match 'Get-SpecrewReplyRecordingHealthLine' -and $boot -match 'ReplyHealthLine') 'case 7: the session orientation carries the line'

    Write-Host '  --- case 8: self-recovery failed -> ONE question in the reference wording; a typed yes sets the record aside ---'
    $r8 = New-WorkshopFixture -Phase 'product-domain'; $roots.Add($r8)
    $journal8 = Join-Path $r8 '.specrew/runtime/hook-output-authority.jsonl'
    [IO.File]::WriteAllText($journal8, (([ordered]@{ schema_version = '1.0'; output_hash = (Get-HashOf 'an old hook output'); event = 'Stop'; host = 'claude'; output_kind = 'payload'; observed_at = '2026-10-13T00:00:00Z' } | ConvertTo-Json -Compress) + "`n"))
    $firstSeen = [DateTimeOffset]::UtcNow.AddMinutes(-20).ToString('o')
    [IO.File]::WriteAllText((Join-Path $r8 '.specrew/runtime/hook-output-health.jsonl'), (([ordered]@{ schema_version = '1.0'; state = 'degraded'; class = 'journal-append-failed'; error = 'in use'; first_seen = $firstSeen; count = 1 } | ConvertTo-Json -Compress) + "`n"))
    $out = Invoke-Provider -Root $r8 -Reply 'What is the status?'
    $question = "Specrew couldn't record your reply safely. May I clear the stuck error so it can record again? Nothing is deleted."
    Assert-True ($out.Contains($question)) 'case 8: the recovery question, in the reference wording verbatim'
    Assert-True (Test-Path -LiteralPath (Join-Path $r8 '.specrew/runtime/reply-recording-recovery-request.json')) 'case 8: the open question is recorded'
    $again = Invoke-Provider -Root $r8 -Reply 'Hmm, let me think.'
    Assert-True (-not $again.Contains($question)) 'case 8: asked once, not every turn'
    $receiptsBefore = Get-ReceiptCount $r8
    $yes = Invoke-Provider -Root $r8 -Reply 'yes'
    Assert-True ($yes -match 'set aside, not deleted') 'case 8: the typed yes is acted on and said'
    Assert-True (-not (Test-Path -LiteralPath $journal8) -and @(Get-ChildItem (Join-Path $r8 '.specrew/runtime') -Filter 'hook-output-authority.set-aside-*.jsonl').Count -eq 1) 'case 8: the stuck record was moved aside, not deleted'
    $recovery = @(Get-Content (Join-Path $r8 '.specrew/runtime/reply-recording-recovery.jsonl') | ForEach-Object { $_ | ConvertFrom-Json })
    Assert-True ($recovery.Count -eq 2 -and $recovery[0].response_hash -eq (Get-HashOf 'yes') -and $recovery[0].result -eq 'approved' -and $recovery[1].action -eq 'set-aside-stuck-record' -and $recovery[1].result -eq 'recovered') 'case 8: the approving reply is recorded first, then the action taken'
    Assert-True ((Get-ReceiptCount $r8) -eq $receiptsBefore) 'case 8: the recovery yes was not also taken as a workshop answer (no receipt added)'
    Assert-True (Test-SpecrewWorkshopResponseIsHookOutput -ProjectRoot $r8 -Response 'an old hook output') 'case 8: output recorded in the set-aside file is still refused as a reply'
    Test-NoBannedNoun -Text ($out + "`n" + $yes) -Label 'case 8'

    # --- Co-review round 1 (202) findings, each pinned through the real provider where it has a turn ---
    Write-Host '  --- case 9: only a typed-user prompt produces a receipt (FR-006, enforced, not only passed along) ---'
    $r9 = New-WorkshopFixture -Phase 'product-domain'; $roots.Add($r9)
    $out = Invoke-Provider -Root $r9 -Reply 'User skipped question' -Origin 'host-injected'
    Assert-True (-not (Test-Receipt $r9)) 'case 9: a host-injected prompt produces no receipt, whatever its text'
    $rows = @(Read-Outcomes $r9)
    Assert-True ($rows.Count -eq 1 -and $rows[0].reason -eq 'not-typed-by-human' -and -not [bool]$rows[0].consumed) 'case 9: refused as not typed by the human, not consumed'
    Assert-True ($out -match 'because it was added by the assistant''s host, not typed by you') 'case 9: the turn says so, with that cause'
    Assert-True ($out -notmatch '(?i)picker|selection channel|question UI') 'case 9: no channel is attributed'
    $null = Invoke-Provider -Root $r9 -Reply 'It is for support staff who read the shared inbox.' -Origin 'unknown'
    Assert-True (-not (Test-Receipt $r9)) 'case 9: an unknown-origin prompt produces no receipt either'
    $null = Invoke-Provider -Root $r9 -Reply 'It is for support staff who read the shared inbox.' -Origin 'typed-user'
    Assert-True ((Get-ReceiptCount $r9) -eq 1) 'case 9: the same text typed by the human is recorded'
    Test-NoBannedNoun -Text $out -Label 'case 9'

    Write-Host '  --- case 10: a malformed record line never silences the turn or refuses every later reply ---'
    $r10 = New-WorkshopFixture -Phase 'product-domain'; $roots.Add($r10)
    $journal10 = Join-Path $r10 '.specrew/runtime/hook-output-authority.jsonl'
    [IO.File]::WriteAllText($journal10, ('{"schema_version":"1.0","output_hash":"' + (Get-HashOf 'shown by the hook') + '"}' + "`n" + '{"schema_versi' + "`n" + '{"schema_version":"9"}' + "`n"))
    $threw = $false
    try { $isHook = Test-SpecrewWorkshopResponseIsHookOutput -ProjectRoot $r10 -Response 'shown by the hook' } catch { $threw = $true }
    Assert-True (-not $threw -and $isHook) 'case 10: the check does not throw, and a readable record still matches'
    $out = Invoke-Provider -Root $r10 -Reply 'It is for support staff who read the shared inbox.' -Origin 'typed-user'
    Assert-True ((Get-ReceiptCount $r10) -eq 1) 'case 10: a typed reply is recorded despite the malformed lines (no permanent refusal)'
    Assert-True ($out -notmatch 'PROVIDER_FAILED') 'case 10: the provider does not fail'
    # Co-review round 3 (202): a line that IS valid JSON but not a record - {} or a record missing output_hash, an
    # array, a bare value - threw under StrictMode on the missing property, which the parse guard above never saw.
    $r10b = New-WorkshopFixture -Phase 'product-domain'; $roots.Add($r10b)
    $journal10b = Join-Path $r10b '.specrew/runtime/hook-output-authority.jsonl'
    [IO.File]::WriteAllText($journal10b, ('{}' + "`n" + '{"schema_version":"1.0"}' + "`n" + '[]' + "`n" + '"text"' + "`n" + '5' + "`n" + 'null' + "`n" + '{"schema_version":"1.0","output_hash":"' + (Get-HashOf 'shown by the hook') + '"}' + "`n"))
    $threw = $false; $isHook = $false
    try { $isHook = Test-SpecrewWorkshopResponseIsHookOutput -ProjectRoot $r10b -Response 'shown by the hook' } catch { $threw = $true }
    Assert-True (-not $threw -and $isHook) 'case 10b: valid-JSON non-records do not throw, and the readable record after them still matches'
    Assert-True ($script:SpecrewWorkshopLastHookOutputSkipped -eq 6) ("case 10b: each non-record line is skipped and counted ({0} of 6)" -f $script:SpecrewWorkshopLastHookOutputSkipped)
    $out = Invoke-Provider -Root $r10b -Reply 'It is for support staff who read the shared inbox.' -Origin 'typed-user'
    Assert-True ((Get-ReceiptCount $r10b) -eq 1) 'case 10b: a typed reply is recorded despite them (no permanent refusal)'
    Assert-True ($out -notmatch 'PROVIDER_FAILED') 'case 10b: the provider does not fail'
    foreach ($torn in '{}', '[]', '{"schema_version":"1.0","refusals":{"001-mail-summary|product-domain":5}}', '{"schema_versi') {
        [IO.File]::WriteAllText((Get-OutcomePath $r10b ''), $torn)
        $threw = $false
        try { $null = Get-SpecrewWorkshopLatestRefusal -ProjectRoot $r10b -FeatureRef '001-mail-summary' -Phase 'product-domain' } catch { $threw = $true }
        Assert-True (-not $threw) ("case 10b: the refusal reader skips a record that is not one ({0})" -f $torn)
    }

    Write-Host '  --- case 11: a reply that declines is never read as recovery approval ---'
    foreach ($decline in 'okay, do not clear it.', 'yes, but leave the error alone.', "ok don't", 'yes, wait', 'no', 'sure, later', 'yes?') {
        Assert-True (-not (Test-SpecrewReplyRecordingRecoveryApproval -Response $decline)) ("case 11: '{0}' is not approval" -f $decline)
    }
    foreach ($approve in 'yes', 'Yes, go ahead.', 'ok', 'approved', 'please do') {
        Assert-True (Test-SpecrewReplyRecordingRecoveryApproval -Response $approve) ("case 11: '{0}' approves" -f $approve)
    }
    $r11 = New-WorkshopFixture -Phase 'product-domain'; $roots.Add($r11)
    $journal11 = Join-Path $r11 '.specrew/runtime/hook-output-authority.jsonl'
    [IO.File]::WriteAllText($journal11, '{"schema_version":"1.0","output_hash":"00"}' + "`n")
    [IO.File]::WriteAllText((Join-Path $r11 '.specrew/runtime/hook-output-health.jsonl'), (([ordered]@{ schema_version = '1.0'; state = 'degraded'; class = 'journal-append-failed'; first_seen = [DateTimeOffset]::UtcNow.AddMinutes(-20).ToString('o'); count = 1 } | ConvertTo-Json -Compress) + "`n"))
    $null = Invoke-Provider -Root $r11 -Reply 'What is the status?'
    $no = Invoke-Provider -Root $r11 -Reply 'okay, do not clear it.'
    Assert-True ((Test-Path -LiteralPath $journal11) -and $no -notmatch 'set aside') 'case 11: through the provider, a declining reply moves nothing'

    Write-Host '  --- case 12: after automatic recovery, a later "yes" is not taken as recovery approval ---'
    $r12 = New-WorkshopFixture -Phase 'product-domain'; $roots.Add($r12)
    $journal12 = Join-Path $r12 '.specrew/runtime/hook-output-authority.jsonl'
    [IO.File]::WriteAllText($journal12, '{"schema_version":"1.0","output_hash":"00"}' + "`n")
    $health12 = Join-Path $r12 '.specrew/runtime/hook-output-health.jsonl'
    $first12 = [DateTimeOffset]::UtcNow.AddMinutes(-20).ToString('o')
    [IO.File]::WriteAllText($health12, (([ordered]@{ schema_version = '1.0'; state = 'degraded'; class = 'journal-append-failed'; first_seen = $first12; count = 1 } | ConvertTo-Json -Compress) + "`n"))
    $null = Invoke-Provider -Root $r12 -Reply 'What is the status?'
    Assert-True (Test-Path -LiteralPath (Join-Path $r12 '.specrew/runtime/reply-recording-recovery-request.json')) 'case 12: the question was asked'
    [IO.File]::AppendAllText($health12, (([ordered]@{ schema_version = '1.0'; state = 'recovered'; class = 'journal-append-failed'; first_seen = $first12; recovered_at = [DateTimeOffset]::UtcNow.ToString('o'); count = 1 } | ConvertTo-Json -Compress) + "`n"))
    $receipts12 = Get-ReceiptCount $r12
    $yes12 = Invoke-Provider -Root $r12 -Reply 'yes' -Origin 'typed-user'
    Assert-True ((Test-Path -LiteralPath $journal12) -and $yes12 -notmatch 'set aside') 'case 12: nothing is moved once recording recovered on its own'
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $r12 '.specrew/runtime/reply-recording-recovery-request.json'))) 'case 12: the stale question is closed'
    Assert-True ((Get-ReceiptCount $r12) -eq ($receipts12 + 1)) 'case 12: the "yes" went to the open workshop question instead'

    Write-Host '  --- case 13: no action without the approval''s receipt (FR-009) ---'
    $r13 = New-WorkshopFixture -Phase 'product-domain'; $roots.Add($r13)
    $journal13 = Join-Path $r13 '.specrew/runtime/hook-output-authority.jsonl'
    [IO.File]::WriteAllText($journal13, '{"schema_version":"1.0","output_hash":"00"}' + "`n")
    [IO.File]::WriteAllText((Join-Path $r13 '.specrew/runtime/hook-output-health.jsonl'), (([ordered]@{ schema_version = '1.0'; state = 'degraded'; class = 'journal-append-failed'; first_seen = [DateTimeOffset]::UtcNow.AddMinutes(-20).ToString('o'); count = 1 } | ConvertTo-Json -Compress) + "`n"))
    $null = Invoke-Provider -Root $r13 -Reply 'What is the status?'
    New-Item -ItemType Directory -Force -Path (Join-Path $r13 '.specrew/runtime/reply-recording-recovery.jsonl') | Out-Null  # the receipt cannot be written
    $yes13 = Invoke-Provider -Root $r13 -Reply 'yes'
    Assert-True (Test-Path -LiteralPath $journal13 -PathType Leaf) 'case 13: the record was not moved'
    Assert-True ($yes13 -match 'could not be recorded this turn, so nothing was changed' -and $yes13 -notmatch 'your approval was recorded') 'case 13: the turn says the approval was not recorded and nothing changed'
    Assert-True (Test-Path -LiteralPath (Join-Path $r13 '.specrew/runtime/reply-recording-recovery-request.json')) 'case 13: the question stays open'
    Test-NoBannedNoun -Text $yes13 -Label 'case 13'

    Write-Host '  --- case 14: while degraded, the affected turn says so and whether the reply was used (FR-007) ---'
    $r14 = New-WorkshopFixture -Phase 'product-domain'; $roots.Add($r14)
    [IO.File]::WriteAllText((Join-Path $r14 '.specrew/runtime/hook-output-health.jsonl'), (([ordered]@{ schema_version = '1.0'; state = 'degraded'; class = 'journal-append-failed'; first_seen = [DateTimeOffset]::UtcNow.AddMinutes(-2).ToString('o'); count = 1 } | ConvertTo-Json -Compress) + "`n"))
    $out14 = Invoke-Provider -Root $r14 -Reply 'It is for support staff who read the shared inbox.' -Origin 'typed-user'
    Assert-True ((Get-ReceiptCount $r14) -eq 1 -and $out14 -match 'your reply was used as your workshop answer, and nothing is lost') 'case 14: degraded and used: said in the same turn'
    $r14b = New-WorkshopFixture -Phase 'product-domain' -ProductRecorded; $roots.Add($r14b)
    [IO.File]::WriteAllText((Join-Path $r14b '.specrew/runtime/hook-output-health.jsonl'), (([ordered]@{ schema_version = '1.0'; state = 'degraded'; class = 'journal-append-failed'; first_seen = [DateTimeOffset]::UtcNow.AddMinutes(-2).ToString('o'); count = 1 } | ConvertTo-Json -Compress) + "`n"))
    $out14b = Invoke-Provider -Root $r14b -Reply 'It is for support staff who read the shared inbox.' -Origin 'typed-user'
    Assert-True ($out14b -match 'your reply was not used as your workshop answer, and nothing is lost') 'case 14: degraded and not used: said in the same turn'
    $r14c = New-WorkshopFixture -Phase 'product-domain'; $roots.Add($r14c)
    $out14c = Invoke-Provider -Root $r14c -Reply 'It is for support staff who read the shared inbox.' -Origin 'typed-user'
    Assert-True ($out14c -notmatch 'fallback record') 'case 14: healthy recording says nothing'
    Test-NoBannedNoun -Text ($out14 + "`n" + $out14b) -Label 'case 14'

    # --- Co-review round 2 (202) findings ---
    Write-Host '  --- case 15: an unknown origin is an unreadable record check, not a host-added reply (FR-010) ---'
    # The dispatcher gives a typed prompt origin 'unknown' when it cannot read the hook-output records. The old guard
    # told the human their typed reply "was added by the assistant's host".
    $r15 = New-WorkshopFixture -Phase 'product-domain'; $roots.Add($r15)
    $out15 = Invoke-Provider -Root $r15 -Reply 'It is for support staff who read the shared inbox.' -Origin 'unknown'
    $rows15 = @(Read-Outcomes $r15)
    Assert-True (-not (Test-Receipt $r15)) 'case 15: still no receipt this turn'
    Assert-True ($rows15.Count -eq 1 -and $rows15[0].reason -eq 'record-check-unavailable' -and $rows15[0].status -eq 'degraded') 'case 15: recorded as the record check being unavailable (degraded), not as host-added'
    Assert-True ($out15 -match 'could not read its own records' -and $out15 -notmatch 'added by the assistant''s host') 'case 15: the turn names the actual cause'
    Test-NoBannedNoun -Text $out15 -Label 'case 15'

    Write-Host '  --- case 16: only the session that was asked can approve the recovery ---'
    $r16 = New-WorkshopFixture -Phase 'product-domain'; $roots.Add($r16)
    $journal16 = Join-Path $r16 '.specrew/runtime/hook-output-authority.jsonl'
    [IO.File]::WriteAllText($journal16, (([ordered]@{ schema_version = '1.0'; output_hash = (Get-HashOf 'an old hook output'); event = 'Stop'; host = 'claude'; output_kind = 'payload'; observed_at = '2026-10-13T00:00:00Z' } | ConvertTo-Json -Compress) + "`n"))
    [IO.File]::WriteAllText((Join-Path $r16 '.specrew/runtime/hook-output-health.jsonl'), (([ordered]@{ schema_version = '1.0'; state = 'degraded'; class = 'journal-append-failed'; error = 'in use'; first_seen = [DateTimeOffset]::UtcNow.AddMinutes(-20).ToString('o'); count = 1 } | ConvertTo-Json -Compress) + "`n"))
    $asked16 = Invoke-Provider -Root $r16 -Reply 'What is the status?' -Origin 'typed-user' -Session 'session-a'
    Assert-True ($asked16.Contains($question)) 'case 16: session A is asked the recovery question'
    $other16 = Invoke-Provider -Root $r16 -Reply 'yes' -Origin 'typed-user' -Session 'session-b'
    Assert-True ((Test-Path -LiteralPath $journal16) -and $other16 -notmatch 'set aside') 'case 16: a yes typed in session B, which was never asked, changes nothing'
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $r16 '.specrew/runtime/reply-recording-recovery.jsonl'))) 'case 16: and is not recorded as an approval'
    $own16 = Invoke-Provider -Root $r16 -Reply 'yes' -Origin 'typed-user' -Session 'session-a'
    Assert-True ($own16 -match 'set aside, not deleted' -and -not (Test-Path -LiteralPath $journal16)) 'case 16: the yes typed in session A, which was asked, is acted on'

    # Co-review round 4 (202, FR-009): a question asked in a session that then ended was unreachable - only that session
    # could answer it, and its open request kept every other session from being asked. Once it has stood unanswered for
    # the recovery threshold, the next session is asked it again, and the question then belongs to that session.
    Write-Host '  --- case 17: a question left open by an ended session is asked again in the next session ---'
    $r17 = New-WorkshopFixture -Phase 'product-domain'; $roots.Add($r17)
    $journal17 = Join-Path $r17 '.specrew/runtime/hook-output-authority.jsonl'
    [IO.File]::WriteAllText($journal17, (([ordered]@{ schema_version = '1.0'; output_hash = (Get-HashOf 'an old hook output'); event = 'Stop'; host = 'claude'; output_kind = 'payload'; observed_at = '2026-10-13T00:00:00Z' } | ConvertTo-Json -Compress) + "`n"))
    [IO.File]::WriteAllText((Join-Path $r17 '.specrew/runtime/hook-output-health.jsonl'), (([ordered]@{ schema_version = '1.0'; state = 'degraded'; class = 'journal-append-failed'; error = 'in use'; first_seen = [DateTimeOffset]::UtcNow.AddMinutes(-40).ToString('o'); count = 3; recovered_at = $null; host = 'claude'; observed_at = [DateTimeOffset]::UtcNow.ToString('o') } | ConvertTo-Json -Compress) + "`n"))
    $askedA17 = Invoke-Provider -Root $r17 -Reply 'What is the status?' -Origin 'typed-user' -Session 'session-a'
    Assert-True ($askedA17.Contains($question)) 'case 17: session A is asked the recovery question'
    $request17 = Join-Path $r17 '.specrew/runtime/reply-recording-recovery-request.json'
    $notYet17 = Invoke-Provider -Root $r17 -Reply 'Where are we?' -Origin 'typed-user' -Session 'session-b'
    Assert-True (-not $notYet17.Contains($question)) 'case 17: while A''s question is fresh, session B is not asked too (no back and forth)'
    # Session A ends without answering, and the question stands unanswered past the threshold.
    $req17 = Get-Content -LiteralPath $request17 -Raw | ConvertFrom-Json
    $req17.asked_at = [DateTimeOffset]::UtcNow.AddMinutes(-15).ToString('o')
    [IO.File]::WriteAllText($request17, ($req17 | ConvertTo-Json -Compress))
    $askedB17 = Invoke-Provider -Root $r17 -Reply 'Where are we now?' -Origin 'typed-user' -Session 'session-b'
    Assert-True ($askedB17.Contains($question)) 'case 17: the next session, B, is asked the question again'
    Assert-True ([string]((Get-Content -LiteralPath $request17 -Raw | ConvertFrom-Json).asked_session) -eq 'session-b') 'case 17: the open question now belongs to session B'
    $lateA17 = Invoke-Provider -Root $r17 -Reply 'yes' -Origin 'typed-user' -Session 'session-a'
    Assert-True ((Test-Path -LiteralPath $journal17) -and $lateA17 -notmatch 'set aside') 'case 17: a late yes from session A no longer answers it'
    $yesB17 = Invoke-Provider -Root $r17 -Reply 'yes' -Origin 'typed-user' -Session 'session-b'
    Assert-True ($yesB17 -match 'set aside, not deleted' -and -not (Test-Path -LiteralPath $journal17)) 'case 17: session B''s yes is acted on'

    # Co-review round 5 (202, FR-009): a yes with a condition is not yet a yes. "after I finish the other session" and
    # "if the next append fails" approved at once, and the record was set aside before the condition held.
    Write-Host '  --- case 18: a conditional yes is not recovery approval ---'
    foreach ($conditional in 'yes, after I finish the other session', 'yes, if the next append fails', 'yes once the other session closes', 'ok, unless it deletes something', 'yes when I say so', 'sure, provided nothing is lost', 'yes, tomorrow') {
        Assert-True (-not (Test-SpecrewReplyRecordingRecoveryApproval -Response $conditional)) ("case 18: '{0}' is not approval" -f $conditional)
    }
    $r18 = New-WorkshopFixture -Phase 'product-domain'; $roots.Add($r18)
    $journal18 = Join-Path $r18 '.specrew/runtime/hook-output-authority.jsonl'
    [IO.File]::WriteAllText($journal18, '{"schema_version":"1.0","output_hash":"00"}' + "`n")
    [IO.File]::WriteAllText((Join-Path $r18 '.specrew/runtime/hook-output-health.jsonl'), (([ordered]@{ schema_version = '1.0'; state = 'degraded'; class = 'journal-append-failed'; first_seen = [DateTimeOffset]::UtcNow.AddMinutes(-20).ToString('o'); count = 1 } | ConvertTo-Json -Compress) + "`n"))
    $null = Invoke-Provider -Root $r18 -Reply 'What is the status?' -Origin 'typed-user' -Session 'session-a'
    $cond18 = Invoke-Provider -Root $r18 -Reply 'yes, after I finish the other session' -Origin 'typed-user' -Session 'session-a'
    Assert-True ((Test-Path -LiteralPath $journal18) -and $cond18 -notmatch 'set aside') 'case 18: through the provider, a conditional yes moves nothing'
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $r18 '.specrew/runtime/reply-recording-recovery.jsonl'))) 'case 18: and no approval is recorded'
    Assert-True (Test-Path -LiteralPath (Join-Path $r18 '.specrew/runtime/reply-recording-recovery-request.json')) 'case 18: the question stays open for a plain answer'

    # Co-review round 5 (202, FR-009): a typed "no" left the question armed, so a later unrelated "yes" in the same
    # session - to some other question - approved the recovery, and the "no" itself was taken as a workshop answer.
    Write-Host '  --- case 19: a declined recovery question is closed, and a later yes does not reopen it ---'
    $r19 = New-WorkshopFixture -Phase 'product-domain'; $roots.Add($r19)
    $journal19 = Join-Path $r19 '.specrew/runtime/hook-output-authority.jsonl'
    [IO.File]::WriteAllText($journal19, '{"schema_version":"1.0","output_hash":"00"}' + "`n")
    [IO.File]::WriteAllText((Join-Path $r19 '.specrew/runtime/hook-output-health.jsonl'), (([ordered]@{ schema_version = '1.0'; state = 'degraded'; class = 'journal-append-failed'; first_seen = [DateTimeOffset]::UtcNow.AddMinutes(-20).ToString('o'); count = 1 } | ConvertTo-Json -Compress) + "`n"))
    $asked19 = Invoke-Provider -Root $r19 -Reply 'What is the status?' -Origin 'typed-user' -Session 'session-a'
    Assert-True ($asked19.Contains($question)) 'case 19: session A is asked the recovery question'
    $receipts19 = Get-ReceiptCount $r19
    $no19 = Invoke-Provider -Root $r19 -Reply 'no, do not clear it' -Origin 'typed-user' -Session 'session-a'
    Assert-True ($no19 -match 'left as it is' -and (Test-Path -LiteralPath $journal19)) 'case 19: the decline is acknowledged in the turn, and nothing is moved'
    Assert-True ((Get-ReceiptCount $r19) -eq $receipts19) 'case 19: the decline is not also taken as a workshop answer'
    $rec19 = @(Get-Content -LiteralPath (Join-Path $r19 '.specrew/runtime/reply-recording-recovery.jsonl') -Encoding UTF8 | Where-Object { $_.Trim() } | ForEach-Object { $_ | ConvertFrom-Json })
    Assert-True ($rec19.Count -eq 1 -and $rec19[0].result -eq 'declined') 'case 19: the decline is recorded as the recovery decision'
    $again19 = Invoke-Provider -Root $r19 -Reply 'Where are we?' -Origin 'typed-user' -Session 'session-a'
    Assert-True (-not $again19.Contains($question)) 'case 19: the declined question is not asked again in this episode'
    $yes19 = Invoke-Provider -Root $r19 -Reply 'yes' -Origin 'typed-user' -Session 'session-a'
    Assert-True ((Test-Path -LiteralPath $journal19) -and $yes19 -notmatch 'set aside') 'case 19: a later unrelated yes does not approve the declined recovery'
    $req19 = Join-Path $r19 '.specrew/runtime/reply-recording-recovery-request.json'
    Assert-True ((Get-Content -LiteralPath $req19 -Raw | ConvertFrom-Json).PSObject.Properties['declined_at'] -ne $null) 'case 19: the request carries the decline'
    $otherAt = Get-Content -LiteralPath $req19 -Raw | ConvertFrom-Json
    $otherAt.asked_at = [DateTimeOffset]::UtcNow.AddMinutes(-15).ToString('o')
    [IO.File]::WriteAllText($req19, ($otherAt | ConvertTo-Json -Compress))
    $b19 = Invoke-Provider -Root $r19 -Reply 'Where are we now?' -Origin 'typed-user' -Session 'session-b'
    Assert-True (-not $b19.Contains($question)) 'case 19: another session is not asked a question the human already declined'
    Test-NoBannedNoun -Text $no19 -Label 'case 19'

    # Feature 202 T022 (FR-033, DA-5; R5-5): two sessions in one project. A refusal in one used to be read from the shared
    # journal by the other: its Stop named a cause for a reply that human never sent. Each session now has its own record.
    Write-Host '  --- case 20: a refusal in one session never shows in another (R5-5) ---'
    $r20 = New-WorkshopFixture -Phase 'product-domain' -ProductRecorded; $roots.Add($r20)
    $outA20 = Invoke-Provider -Root $r20 -Reply 'It is for support staff who read the shared inbox.' -Origin 'typed-user' -Session 'session-a'
    Assert-True ($outA20 -match 'was not used as your workshop answer') 'case 20: session A is told its reply was not used'
    $refusalA20 = Get-SpecrewWorkshopLatestRefusal -ProjectRoot $r20 -FeatureRef '001-mail-summary' -Phase 'product-domain' -HostKind 'claude' -SessionId 'session-a'
    Assert-True ($null -ne $refusalA20 -and [string]$refusalA20.reason -eq 'product-answers-already-recorded') 'case 20: session A''s Stop check finds its own refusal'
    $refusalB20 = Get-SpecrewWorkshopLatestRefusal -ProjectRoot $r20 -FeatureRef '001-mail-summary' -Phase 'product-domain' -HostKind 'claude' -SessionId 'session-b'
    Assert-True ($null -eq $refusalB20) 'case 20: session B''s Stop check finds nothing - the refusal was not in its session'
    $sinceB20 = [DateTimeOffset]::UtcNow.AddMinutes(-5)
    Assert-True ($null -eq (Get-SpecrewWorkshopTurnReceiptOutcome -ProjectRoot $r20 -Since $sinceB20 -Response 'It is for support staff who read the shared inbox.' -SessionId 'session-b' -HostKind 'claude')) 'case 20: session B''s same-turn disclosure finds no outcome for the same text typed in session A'
    Assert-True ($null -ne (Get-SpecrewWorkshopTurnReceiptOutcome -ProjectRoot $r20 -Since $sinceB20 -Response 'It is for support staff who read the shared inbox.' -SessionId 'session-a' -HostKind 'claude')) 'case 20: session A''s same-turn disclosure finds its own'
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $r20 '.specrew/runtime/workshop-receipt-outcomes.jsonl'))) 'case 20: the shared journal is not written'
    $conformance20 = [IO.File]::ReadAllText((Join-Path $repoRoot 'extensions/specrew-speckit/scripts/specrew-conformance-provider.ps1'))
    Assert-True ($conformance20 -match 'Get-SpecrewWorkshopLatestRefusal [^\r\n]*-HostKind \$hostKindArg -SessionId \$sessionIdArg') 'case 20: the Stop check asks for its own session''s refusal'
}
finally {
    foreach ($d in $roots) { if (Test-Path -LiteralPath $d) { Remove-Item -LiteralPath $d -Recurse -Force -ErrorAction SilentlyContinue } }
}

if ($script:Failures -gt 0) { Write-Host ("receipt-disclosure: {0} FAILED" -f $script:Failures); exit 1 }
Write-Host 'receipt-disclosure: all cases passed'
exit 0
