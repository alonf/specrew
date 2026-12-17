# Feature 207 E127: the specify gate passes a workshop only on the receipts of the human's typed answers. A test that writes a
# workshop file by hand gives it those here, in the shapes the product writes them (confirm-workshop-agenda.ps1,
# workshop-authority-store.ps1), each naming a typed turn (cited-typed-turn.ps1).
. (Join-Path $PSScriptRoot 'cited-typed-turn.ps1')
function Add-SpecrewTestTypedAnswers {
    # Completes specs/<FeatureRef>/lens-applicability.json: the typed-answers contract, the agenda of its selected lenses with its
    # receipt, the product-domain receipt, and one for every lens that has a record. The confirmation is added to a record only when
    # the file does not say it is required, so a test can still leave it out; nothing else in a record changes.
    param([Parameter(Mandatory)][string]$ProjectRoot, [Parameter(Mandatory)][string]$FeatureRef)
    $source = Join-Path $PSScriptRoot '..\..\extensions\specrew-speckit\scripts'
    $scripts = Join-Path $ProjectRoot '.specify/extensions/specrew-speckit/scripts'
    [IO.Directory]::CreateDirectory($scripts) | Out-Null
    foreach ($file in @('workshop-authority-store.ps1', 'live-engine-resolution.ps1')) { Copy-Item -LiteralPath (Join-Path $source $file) -Destination (Join-Path $scripts $file) -Force }
    . (Join-Path $scripts 'workshop-authority-store.ps1')
    $utf8 = [Text.UTF8Encoding]::new($false)
    $path = Join-Path $ProjectRoot "specs/$FeatureRef/lens-applicability.json"
    $doc = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 20
    $agenda = [ordered]@{}
    foreach ($lens in @($doc['selected'])) { $agenda[[string]$lens] = [pscustomobject]@{ depth = 'light'; decision = "What to decide for $lens." } }
    $digest = Get-SpecrewWorkshopAgendaDigest -Binding (ConvertTo-SpecrewWorkshopAgendaBinding -Agenda $agenda -Skipped ([ordered]@{}))
    $receipts = Join-Path $ProjectRoot '.specrew/runtime/workshop-authority.jsonl'
    [IO.Directory]::CreateDirectory((Split-Path -Parent $receipts)) | Out-Null
    $add = {
        param([string]$Phase, [string]$Lens, [string]$Confirmation, [string]$Scope, [string]$Digest)
        $reply = "My answer for $Phase $Lens."
        $turn = New-SpecrewTypedTurnFixture -ProjectRoot $ProjectRoot -Text $reply
        $record = [ordered]@{ schema_version = '1'; receipt_id = ('receipt-' + [guid]::NewGuid().ToString('N').Substring(0, 12)); feature_ref = $FeatureRef; iteration_number = ''; phase = $Phase; lens = $Lens; question_hash = 'q'
            response_hash = (Get-SpecrewWorkshopAuthorityHash -Text $reply); confirmation = $Confirmation; confirmation_scope = $Scope; source_event = 'UserPromptSubmit'; host_kind = 'claude'; recorded_at = [DateTimeOffset]::UtcNow.ToString('o'); turn_identity = [string]$turn.TurnIdentity }
        if ($Digest) { $record['agenda_digest'] = $Digest }
        [IO.File]::AppendAllText($receipts, (($record | ConvertTo-Json -Depth 6 -Compress) + "`n"), $utf8)
        return [string]$record.receipt_id
    }
    $null = & $add 'product-domain' 'product-domain' 'human-confirmed' 'product-domain-question' ''
    $doc['human_turn_contract'] = 'typed-turns-v1'; $doc['agenda'] = $agenda; $doc['skipped'] = [ordered]@{}
    $doc['agenda_digest'] = $digest; $doc['agenda_turn_receipt'] = (& $add 'agenda' 'product-domain' 'human-confirmed' 'lens-selection' $digest)
    if ($doc.Contains('workshop') -and $null -ne $doc['workshop']) {
        foreach ($lens in @($doc['workshop'].Keys)) {
            $record = $doc['workshop'][$lens]
            $confirmation = if ($record.Contains('confirmation')) { [string]$record['confirmation'] } else { 'human-confirmed' }
            $scope = if ($record.Contains('confirmation_scope')) { [string]$record['confirmation_scope'] } else { 'lens-question' }
            if (-not [bool]$doc['confirmation_required']) { $record['confirmation'] = $confirmation; $record['confirmation_scope'] = $scope }
            $record['human_turn_receipt'] = (& $add 'lens' $lens $confirmation $scope '')
        }
    }
    [IO.File]::WriteAllText($path, ($doc | ConvertTo-Json -Depth 20), $utf8)
}
