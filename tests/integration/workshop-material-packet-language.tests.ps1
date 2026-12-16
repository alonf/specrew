[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Assert-True {
    param([bool] $Condition, [string] $Message)
    if (-not $Condition) { throw "FAIL: $Message" }
    Write-Host "PASS: $Message" -ForegroundColor Green
}

# Beta3 Copilot walk regression (2026-08-17, W18): a retro-calculator workshop was interrupted by the
# generic material-work packet demand. The enforcement was correct - the agent had edited the feature
# spec.md during the product-domain turn, which costs the turn its workshop-record-only exemption - but
# the correction said only "render a packet", named nothing the human could act on, and did not require
# the pending workshop question to survive. The human got an engineering interrupt mid-conversation and
# lost their place. Enforcement is unchanged here; the surface is what these assertions pin.

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$provider = Join-Path $repoRoot 'extensions\specrew-speckit\scripts\specrew-conformance-provider.ps1'
$providerMirror = Join-Path $repoRoot '.specify\extensions\specrew-speckit\scripts\specrew-conformance-provider.ps1'
$initializer = Join-Path $repoRoot 'extensions\specrew-speckit\scripts\initialize-workshop-controller-state.ps1'
$authoritySource = Join-Path $repoRoot 'extensions\specrew-speckit\scripts\workshop-authority-store.ps1'
$accessorSource = Join-Path $repoRoot 'scripts\internal\bootstrap\ProjectMetadataAccessor.ps1'
$captureSource = Join-Path $repoRoot 'scripts\internal\bootstrap\ConversationCaptureAccessor.ps1'
$catalogSource = Join-Path $repoRoot 'extensions\specrew-speckit\knowledge\design-lenses\index.yml'
$yamlReaderSource = Join-Path $repoRoot 'extensions\specrew-speckit\scripts\intake\helpers\Read-IntakeYaml.ps1'

Assert-True (Test-Path -LiteralPath $provider -PathType Leaf) 'conformance provider source exists'
if (Test-Path -LiteralPath $providerMirror -PathType Leaf) {
    Assert-True ((Get-Content -LiteralPath $provider -Raw -Encoding UTF8) -eq (Get-Content -LiteralPath $providerMirror -Raw -Encoding UTF8)) 'conformance provider source and deployed mirror are byte-identical'
}
else {
    # W52 aftermath: the deployed .specify mirror is machinery the review digest strips - absent by design in a frozen review tree; mirror integrity there is the W43 marker check's jurisdiction.
    Write-Host 'SKIP: deployed mirror absent (frozen review tree); mirror integrity is the W43 marker check' -ForegroundColor Yellow
}

$scratch = Join-Path ([IO.Path]::GetTempPath()) ('specrew-workshop-material-' + [guid]::NewGuid().ToString('N'))
$feature = '001-retro-calculator'
try {
    New-Item -ItemType Directory -Path $scratch -Force | Out-Null
    foreach ($dir in @(
            '.specrew\handover', '.specrew\runtime',
            '.specify\extensions\specrew-speckit\scripts\intake\helpers',
            '.specify\extensions\specrew-speckit\knowledge\design-lenses',
            '.specify\templates',
            'scripts\internal\bootstrap',
            "specs\$feature\workshop")) {
        New-Item -ItemType Directory -Path (Join-Path $scratch $dir) -Force | Out-Null
    }
    Set-Content -LiteralPath (Join-Path $scratch '.specrew\config.yml') -Value 'version: 1' -Encoding UTF8
    Copy-Item -LiteralPath $authoritySource -Destination (Join-Path $scratch '.specify\extensions\specrew-speckit\scripts\workshop-authority-store.ps1') -Force
    # Iteration review round C, finding 1: the store loads its sender check through the pin-aware loader beside it, which a
    # deployment always ships (live-engine-resolution.ps1); without it the store refuses rather than guess an engine.
    Copy-Item -LiteralPath (Join-Path (Split-Path -Parent $authoritySource) 'live-engine-resolution.ps1') -Destination (Join-Path $scratch '.specify\extensions\specrew-speckit\scripts\live-engine-resolution.ps1') -Force
    Copy-Item -LiteralPath $yamlReaderSource -Destination (Join-Path $scratch '.specify\extensions\specrew-speckit\scripts\intake\helpers\Read-IntakeYaml.ps1') -Force
    Copy-Item -LiteralPath $catalogSource -Destination (Join-Path $scratch '.specify\extensions\specrew-speckit\knowledge\design-lenses\index.yml') -Force
    Copy-Item -LiteralPath $accessorSource -Destination (Join-Path $scratch 'scripts\internal\bootstrap\ProjectMetadataAccessor.ps1') -Force
    Copy-Item -LiteralPath $captureSource -Destination (Join-Path $scratch 'scripts\internal\bootstrap\ConversationCaptureAccessor.ps1') -Force
    Set-Content -LiteralPath (Join-Path $scratch '.specify\templates\spec-template.md') -Value '# Feature Specification (template)' -Encoding UTF8

    # The walk shape exactly: the workshop notes are recorded AND the feature spec.md carries agent-authored
    # content, so it is no longer the untouched scaffold the pre-agenda exemption covers.
    Set-Content -LiteralPath (Join-Path $scratch "specs\$feature\spec.md") -Value "# Retro Calculator`n`nAgent-authored product framing written during the workshop." -Encoding UTF8
    & $initializer -ProjectRoot $scratch -FeatureRef $feature | Out-Null

    # A confirmed agenda opens the first technical topic, which is where the walk was interrupted. The
    # controller is built by the production writers off genuine typed-turn receipts: a hand-written
    # receipt id is refused by the controller reader, which is the W2 guard behaving correctly.
    . (Join-Path $scratch '.specify\extensions\specrew-speckit\scripts\workshop-authority-store.ps1')
    . (Join-Path $repoRoot 'tests\support\workshop-shown-question.ps1')
    . (Join-Path $repoRoot 'scripts\internal\bootstrap\ConversationCaptureAccessor.ps1')
    $controllerPath = Join-Path $scratch "specs\$feature\lens-applicability.json"
    $questionPath = Join-Path $scratch '.specrew\handover\workshop-question.json'
    # Feature 203 T013 (B5F-066): a receipt is used only when the human typed its reply - the receipt names the typed turn,
    # whose transcript record (the shape Claude writes for a typed message) the turn's ledger row points at. The fixture is
    # built in its own module scope, so the check it loads does not reach the agenda writer this test runs in this process:
    # the writer has to load the check itself, as it does when it runs on its own.
    $typedTurnModule = New-Module -Name 'WorkshopPacketTypedTurnFixture' -ArgumentList (Join-Path $repoRoot 'tests\support\cited-typed-turn.ps1') -ScriptBlock {
        param($HelperPath)
        . $HelperPath
        Export-ModuleMember -Function New-SpecrewTypedTurnFixture
    }

    function Add-TypedReply {
        param(
            [Parameter(Mandatory)][ValidateSet('product-domain', 'agenda')][string]$Phase,
            [Parameter(Mandatory)][string]$Reply,
            [AllowNull()]$AgendaDigest,
            [AllowNull()]$AgendaBinding
        )
        $question = [ordered]@{
            schema = 'v3'; status = 'workshop-active'; scope = 'feature'; feature_ref = $feature
            iteration_number = ''; lens = 'product-domain'; phase = $Phase
            agenda_status = 'pending-confirmation'; question = 'Fixture question?'
            message_hash = (Get-SpecrewWorkshopAuthorityHash -Text ($Phase + '|' + $Reply))
            artifact_path = $controllerPath
        }
        if ($Phase -eq 'agenda') {
            $question['agenda_digest'] = [string]$AgendaDigest
            $question['agenda_binding'] = $AgendaBinding
        }
        [IO.File]::WriteAllText($questionPath, ($question | ConvertTo-Json -Depth 12), [Text.UTF8Encoding]::new($false))
        $shown = Add-SpecrewTestShownQuestion -ProjectRoot $scratch -TranscriptPath (Join-Path $scratch ('shown-' + [guid]::NewGuid().ToString('N') + '.jsonl'))
        $turn = New-SpecrewTypedTurnFixture -ProjectRoot $scratch -Text $Reply -TranscriptPath $shown
        return Write-SpecrewWorkshopAuthorityReceipt -ProjectRoot $scratch -Response $Reply -HostKind 'claude' -SourceEvent 'UserPromptSubmit' -MessageId $turn.MessageId -TurnIdentity ([string]$turn.TurnIdentity) -TranscriptPath $shown
    }

    # Receipt first, records second: the store refuses a product-domain receipt once both records
    # already exist, because the typed answer has to precede what it authorizes.
    Assert-True ($null -ne (Add-TypedReply -Phase 'product-domain' -Reply 'A retro calculator demo for my kids.')) 'fixture mints a genuine product-domain receipt'
    Set-Content -LiteralPath (Join-Path $scratch "specs\$feature\workshop\product-domain.md") -Value '# Product domain' -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $scratch "specs\$feature\workshop\product-domain.yml") -Value 'depth: light' -Encoding UTF8

    $agendaJson = [ordered]@{
        selected = @([ordered]@{ lens = 'architecture-core'; depth = 'medium'; decision = 'Choose the shape.' })
        skipped  = @(
            [ordered]@{ lens = 'data-storage'; reason = 'No durable data.' }
            [ordered]@{ lens = 'ui-ux'; reason = 'Terminal only.' }
            [ordered]@{ lens = 'security-compliance'; reason = 'No secrets.' }
            [ordered]@{ lens = 'integration-api'; reason = 'No services.' }
            [ordered]@{ lens = 'devops-operations'; reason = 'No pipeline.' }
            [ordered]@{ lens = 'observability-resilience'; reason = 'No runtime targets.' }
            [ordered]@{ lens = 'component-design'; reason = 'Pipeline supplies it.' }
            [ordered]@{ lens = 'requirements-nfr'; reason = 'Demo only.' }
            [ordered]@{ lens = 'code-implementation'; reason = 'Conventions inherited.' }
        )
    } | ConvertTo-Json -Depth 6 -Compress

    $agendaWriter = Join-Path $repoRoot 'extensions\specrew-speckit\scripts\confirm-workshop-agenda.ps1'
    & $agendaWriter -ProjectRoot $scratch -FeatureRef $feature -AgendaJson $agendaJson -RenderOnly | Out-Null
    $proposal = Get-Content -LiteralPath (Join-Path $scratch '.specrew\handover\workshop-agenda-proposal.json') -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 12
    Assert-True ($null -ne (Add-TypedReply -Phase 'agenda' -Reply 'I approve the whole agenda.' -AgendaDigest $proposal.agenda_digest -AgendaBinding $proposal.agenda_binding)) 'fixture mints a genuine agenda receipt bound to the rendered agenda'
    & $agendaWriter -ProjectRoot $scratch -FeatureRef $feature -AgendaJson $agendaJson | Out-Null

    . (Join-Path $scratch 'scripts\internal\bootstrap\ProjectMetadataAccessor.ps1')
    $lifecycle = Get-SpecrewWorkshopLifecycleState -ProjectRoot $scratch -FeatureRef $feature
    Assert-True ([string]$lifecycle.status -eq 'active' -and [string]$lifecycle.current_lens -eq 'architecture-core') 'fixture puts the workshop on its first technical topic'

    # Material work needs live Git state: a real repo whose changed set is the untracked feature files.
    Push-Location $scratch
    try {
        & git init --quiet 2>&1 | Out-Null
        & git -c user.email='t@t' -c user.name='t' commit --allow-empty -m 'scaffold' --quiet 2>&1 | Out-Null
    }
    finally { Pop-Location }

    function Invoke-ProviderStop {
        param([Parameter(Mandatory)][string]$AssistantText)
        $transcriptPath = Join-Path $scratch ('.specrew\runtime\t-' + [guid]::NewGuid().ToString('N') + '.jsonl')
        $line = [pscustomobject]@{
            type = 'assistant'
            message = [pscustomobject]@{ content = @([pscustomobject]@{ type = 'text'; text = $AssistantText }) }
        } | ConvertTo-Json -Depth 8 -Compress
        [IO.File]::WriteAllText($transcriptPath, $line + [Environment]::NewLine, [Text.UTF8Encoding]::new($false))
        $priorModulePath = $env:SPECREW_MODULE_PATH
        $env:SPECREW_MODULE_PATH = $repoRoot
        try {
            Push-Location $scratch
            try { $out = @(& pwsh -NoProfile -ExecutionPolicy Bypass -File $provider --host-kind claude --source-event Stop --transcript-path $transcriptPath 2>&1) }
            finally { Pop-Location }
        }
        finally { $env:SPECREW_MODULE_PATH = $priorModulePath }
        return ($out -join "`n")
    }

    $lensQuestion = @'
Now we are on topic 1 of 1: architecture-core.

This topic decides the structural baseline for the retro calculator demo.

For pacing, choose one: 1) all at once, or 2) one by one. Which do you prefer?
'@
    # Commit the fixture's own setup files first, so the ONLY outside-workshop path in this turn is the
    # one under test. Without this the fixture's uncommitted bootstrap accessors are themselves outside work
    # and the case proves nothing about the specification.
    Push-Location $scratch
    try { & git add -A 2>&1 | Out-Null; & git -c user.email='t@t' -c user.name='t' commit -m spec-only-baseline --quiet 2>&1 | Out-Null }
    finally { Pop-Location }
    Set-Content -LiteralPath (Join-Path $scratch "specs\$feature\spec.md") -Value '# Feature Specification: retro calculator' -Encoding UTF8

    $blocked = Invoke-ProviderStop -AssistantText $lensQuestion

    # W73, DIRECTION ONE: A WORKSHOP TURN TOUCHING ONLY THE SCAFFOLDED SPEC SAYS NOTHING AT ALL.
    #
    # spec.md is no longer a candidate for outside-work detection while a workshop is open. Not
    # content-hashed, not windowed, not gated on a predicate. The three attempts to be clever about it each
    # produced a measured harm and never prevented anything, and Specrew's own wrapper writes that stub -
    # flagging it is the system failing to recognise its own output. The fact is still told to the human
    # ONCE, at session start, by the orientation.
    Assert-True ($blocked -notmatch '(?i)design workshop is still open') 'a workshop turn touching only the scaffolded spec produces NO note'
    Assert-True ($blocked -notmatch '## What I Just Did') 'and certainly no five-part packet'
    Assert-True ($blocked -notmatch [regex]::Escape("specs/$feature/spec.md")) 'the spec is not named, because it is not watched'
    Assert-True ($blocked -notmatch 'SPECREW-VERDICT-BOUNDARY: ') 'and no boundary verdict marker is emitted'

    # W26: a README the human asked for during the workshop is not a surprise, so it does not owe a
    # re-entry packet. The exemption's own rationale is "it cannot surprise the human who co-authored
    # it"; the rule proxied that as "path is a workshop record", which this corrects.
    #
    # Commit the fixture baseline first so the ONLY outside-workshop path in the turn is the one under
    # test - otherwise the still-uncommitted spec.md blocks and the case proves nothing.
    Push-Location $scratch
    try { & git add -A 2>&1 | Out-Null; & git -c user.email='t@t' -c user.name='t' commit -m baseline --quiet 2>&1 | Out-Null }
    finally { Pop-Location }

    Set-Content -LiteralPath (Join-Path $scratch 'README.md') -Value "# Retro Calculator`n`nBuilt on the Microsoft Agent Framework." -Encoding UTF8
    $readmeTurn = Invoke-ProviderStop -AssistantText $lensQuestion
    Assert-True ($readmeTurn -notmatch '(?i)design workshop is still open') 'project documentation asked for during the workshop does not trigger a re-entry packet'
    Assert-True ($readmeTurn -notmatch 'SPECREW-STOP-BLOCK') 'the README turn is not blocked at all'

    # The guard the exemption exists for is untouched: source code mid-workshop is still premature.
    New-Item -ItemType Directory -Path (Join-Path $scratch 'src') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $scratch 'src\engine.js') -Value 'export const add = (a, b) => a + b;' -Encoding UTF8
    $codeTurn = Invoke-ProviderStop -AssistantText $lensQuestion
    # W73, DIRECTION TWO: REAL PRODUCT SOURCE IS STILL REPORTED. Removing the spec from the watch set must
    # not remove anything else from it.
    Assert-True ($codeTurn -match '(?i)design workshop is still open') 'source code written during the workshop is still reported'
    Assert-True ($codeTurn -match [regex]::Escape('src/engine.js')) 'the report still names the code that triggered it'
    Assert-True ($codeTurn -notmatch '## What I Just Did') 'source code mid-workshop takes the light form too, not a packet'

    # W73, THE REPETITION: the light form renders no packet, so it can never satisfy the packet-present
    # test that used to advance the turn baseline. The obligation was therefore never discharged and the
    # SAME note recurred on every following turn for the life of the workshop. Emitting the report is now
    # itself the discharge, so an unchanged next turn must be SILENT.
    $codeTurnAgain = Invoke-ProviderStop -AssistantText $lensQuestion
    Assert-True ($codeTurnAgain -notmatch [regex]::Escape('src/engine.js')) 'THE REPETITION: with nothing further changed, the next turn does NOT repeat the report'
    Assert-True ($codeTurnAgain -notmatch '(?i)design workshop is still open') 'the workshop note does not recur once it has been made'
    Remove-Item -LiteralPath (Join-Path $scratch 'src') -Recurse -Force
    Remove-Item -LiteralPath (Join-Path $scratch 'README.md') -Force
    # The generic material directive must survive untouched where no workshop is open: this change is a
    # surface for the workshop case only, never a softening of ordinary material-work enforcement.
    Remove-Item -LiteralPath (Join-Path $scratch "specs\$feature") -Recurse -Force
    New-Item -ItemType Directory -Path (Join-Path $scratch 'src') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $scratch 'src\calculator.js') -Value 'export const add = (a, b) => a + b;' -Encoding UTF8
    $noWorkshop = Invoke-ProviderStop -AssistantText 'I refactored the calculation engine and tidied the display formatter.'
    # W72, DIRECTION TWO: WORKSHOP CLOSED. Losing this would be far worse than the interruption removed
    # above, so it is asserted positively rather than left to the absence of a failure.
    Assert-True ($noWorkshop -match 'SPECREW-STOP-BLOCK') 'ordinary material work still blocks with no workshop open'
    # Fix 2 reworded the ordinary material directive: it reports observed changes and names the script
    # rather than asserting "this Stop followed material work". The subject of this assertion is that the
    # ORDINARY directive - not the workshop one - is what fires with no workshop open.
    Assert-True ($noWorkshop -match '(?i)changes were observed in the worktree since this turn began and no turn-end declaration was recorded') 'the ordinary material directive is unchanged when no workshop is open'
    # The directive no longer dictates the headings - the SCRIPT renders them (fix 2). What the no-workshop
    # case must still demand is the declaration itself, by command, which is the full form; the light form
    # is the workshop-scoped "do not render a packet" below, and it must not appear here.
    Assert-True ($noWorkshop -match 'declare-turn-end\.ps1 -Kind <boundary\|in-flight\|conversational>') 'the FULL declaration is still demanded when no workshop is open - the light form is scoped to the workshop case only'
    Assert-True ($noWorkshop -notmatch '(?i)Do NOT render a context packet') 'the light-form instruction never leaks into the no-workshop case'
    Assert-True ($noWorkshop -notmatch '(?i)design workshop is still open') 'the workshop-aware wording never fires without an active workshop'
}
finally {
    Remove-Item -LiteralPath $scratch -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host 'workshop material packet language: all assertions pass' -ForegroundColor Green
