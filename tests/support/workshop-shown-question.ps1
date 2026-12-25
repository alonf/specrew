# Feature 207 E84b: the question a workshop answer belongs to, as the human saw it. A workshop answer is used only when the
# open question was shown, with its two lines, in the host's own transcript; a fixture that sends an answer shows it first.
# The record shapes are the ones each host writes (tests/fixtures/hook-payloads, scripts/internal/bootstrap/
# ConversationCaptureAccessor.ps1).
function Add-SpecrewTestShownQuestion {
    # Appends the project's open question to the transcript as an assistant message, and returns the transcript's path. An open
    # agenda question with no lens gets the one the product records, product-domain. With no open question it adds an
    # ordinary message.
    param([Parameter(Mandatory)][string]$ProjectRoot, [string]$TranscriptPath, [ValidateSet('claude', 'codex', 'copilot')][string]$HostKind = 'claude', [string]$Text = 'The question that is open now?')
    if ([string]::IsNullOrWhiteSpace($TranscriptPath)) { $TranscriptPath = Join-Path $ProjectRoot '.specrew/runtime/shown-question.jsonl' }
    $recordPath = Join-Path $ProjectRoot '.specrew/handover/workshop-question.json'
    if (Test-Path -LiteralPath $recordPath -PathType Leaf) {
        $question = $null
        try { $question = Get-Content -LiteralPath $recordPath -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 20 -ErrorAction Stop } catch { $question = $null }
        if ($null -ne $question -and $question.PSObject.Properties['lens']) {
            if ([string]::IsNullOrWhiteSpace([string]$question.lens)) {
                $question.lens = 'product-domain'
                [IO.File]::WriteAllText($recordPath, ($question | ConvertTo-Json -Depth 20), [Text.UTF8Encoding]::new($false))
            }
            $Text = "{0}`n`nWorkshop question: {1} / {2}`n<!-- SPECREW-WORKSHOP-QUESTION: {3} {1}/{2} -->" -f $Text, $question.phase, $question.lens, $question.feature_ref
        }
    }
    $entry = switch ($HostKind) {
        'codex' { [ordered]@{ timestamp = [DateTimeOffset]::UtcNow.ToString('o'); type = 'response_item'; payload = [ordered]@{ type = 'message'; role = 'assistant'; content = @([ordered]@{ type = 'output_text'; text = $Text }) } } }
        'copilot' { [ordered]@{ type = 'assistant.message'; id = [guid]::NewGuid().ToString(); data = [ordered]@{ messageId = [guid]::NewGuid().ToString(); content = $Text } } }
        default { [ordered]@{ type = 'assistant'; uuid = [guid]::NewGuid().ToString(); message = [ordered]@{ role = 'assistant'; content = @([ordered]@{ type = 'text'; text = $Text }) } } }
    }
    [IO.Directory]::CreateDirectory((Split-Path -Parent $TranscriptPath)) | Out-Null
    [IO.File]::AppendAllText($TranscriptPath, (($entry | ConvertTo-Json -Depth 8 -Compress) + "`n"), [Text.UTF8Encoding]::new($false))
    return $TranscriptPath
}
