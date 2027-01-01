# Specrew ROLLING-handover provider (Feature 174). Thin TRIGGER ADAPTER (iter-9.1): it resolves the project
# root, host, and trigger source, then funnels into the ONE core save path `Update-SpecrewRollingHandover`
# (HandoverStore). It re-implements no save logic. Registered for the per-host END-OF-TURN events (Claude
# `Stop`, Codex `Stop`, Copilot `agentStop`, Cursor `stop`, Antigravity `Stop`), `UserPromptSubmit` for immediate
# human-verdict capture, AND `PostToolUse` (so the handover refreshes mid-turn during picker-driven phases like the
# workshop, where no end-of-turn Stop fires). It is ALSO
# invoked directly by the design-workshop skill with `--source workshop`. Portable across hosts + crash-safe
# (the core's material-change gate keeps the per-tool-call PostToolUse cost cheap; the atomic writer keeps
# the file safe). Fail-open: any error -> exit 0.
#
#   --event-json <json>     the host event payload (Stop/agentStop/PostToolUse); source derived from it
#   --host-kind <kind>      the authoritative resolved host (claude|codex|copilot|cursor|antigravity)
#   --source <label>        explicit trigger label (used by the workshop skill: `--source workshop`)
#   --project-root <path>   optional override (testability); else resolve up to .specrew

$ErrorActionPreference = 'Stop'

# SPECREW-UTF8-OUTPUT (F-174 iter-10, Prop-145 P3): declare UTF-8 stdout/stderr so non-ASCII output (e.g. a
# transcript/path WARN under a non-Latin home) is not mangled to '?' by the child pwsh's default OEM console
# codepage when the dispatcher captures it. The dispatcher reads UTF-8 (ProcessStartInfo.StandardOutputEncoding);
# this is the child half of that contract. Fail-open.
try { [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false) } catch { $null = $_ }  # best-effort: a host that rejects UTF-8 console encoding must still run (fail-open)

function Get-HandoverProjectRoot {
    $c = (Get-Location).Path
    while (-not [string]::IsNullOrWhiteSpace($c)) {
        if (Test-Path -LiteralPath (Join-Path $c '.specrew') -PathType Container) { return $c }
        $p = Split-Path -Parent $c
        if ($p -eq $c) { break }
        $c = $p
    }
    return (Get-Location).Path
}

function Get-HandoverProp {
    param([AllowNull()]$Object, [string]$Name)
    if ($null -eq $Object) { return $null }
    $p = $Object.PSObject.Properties[$Name]
    if ($p) { return $p.Value }
    return $null
}

try {
    $eventJson = ''
    $rootOverride = $null
    $hostKindArg = $null
    $sourceArg = $null
    $sourceEventArg = $null
    $transcriptPathArg = $null
    $lastAssistantArg = $null
    $lastUserArg = $null
    $turnOriginArg = $null
    $sessionIdArg = $null
    $messageIdArg = $null
    $messageIdentityArg = $null
    $humanLineArg = $null
    for ($i = 0; $i -lt $args.Count; $i++) {
        if ($args[$i] -eq '--event-json' -and ($i + 1) -lt $args.Count) { $eventJson = [string]$args[$i + 1] }
        elseif ($args[$i] -eq '--project-root' -and ($i + 1) -lt $args.Count) { $rootOverride = [string]$args[$i + 1] }
        elseif ($args[$i] -eq '--host-kind' -and ($i + 1) -lt $args.Count) { $hostKindArg = [string]$args[$i + 1] }
        elseif ($args[$i] -eq '--source' -and ($i + 1) -lt $args.Count) { $sourceArg = [string]$args[$i + 1] }
        elseif ($args[$i] -eq '--source-event' -and ($i + 1) -lt $args.Count) { $sourceEventArg = [string]$args[$i + 1] }
        elseif ($args[$i] -eq '--transcript-path' -and ($i + 1) -lt $args.Count) { $transcriptPathArg = [string]$args[$i + 1] }
        elseif ($args[$i] -eq '--last-assistant-message' -and ($i + 1) -lt $args.Count) { $lastAssistantArg = [string]$args[$i + 1] }
        elseif ($args[$i] -eq '--last-user-message' -and ($i + 1) -lt $args.Count) { $lastUserArg = [string]$args[$i + 1] }
        # Feature 202 (FR-006): the dispatcher's origin from the host's declared rules. Only a typed-user prompt can
        # produce a workshop receipt or approve a recovery; absent (a direct caller), the text checks alone apply.
        elseif ($args[$i] -eq '--turn-origin' -and ($i + 1) -lt $args.Count) { $turnOriginArg = [string]$args[$i + 1] }
        # Co-review round 2: the host session, so the reply-recording recovery question is answered only by the
        # session it was asked in.
        elseif ($args[$i] -eq '--session-id' -and ($i + 1) -lt $args.Count) { $sessionIdArg = [string]$args[$i + 1] }
        # Feature 202 iteration 002, T017 (FR-027): the host's ID for the prompt's message, and whether the host
        # binding declares one ('declared' or 'none'), so both recording paths key one message the same way.
        elseif ($args[$i] -eq '--message-id' -and ($i + 1) -lt $args.Count) { $messageIdArg = [string]$args[$i + 1] }
        elseif ($args[$i] -eq '--message-identity' -and ($i + 1) -lt $args.Count) { $messageIdentityArg = [string]$args[$i + 1] }
        # Feature 207 iteration 003 T023 (FR-102): whether the host shows Specrew's lines to the human ('shown') or not
        # ('carried'), from the host's binding, which only the dispatcher holds. The prompt step's sentence follows it.
        elseif ($args[$i] -eq '--human-line' -and ($i + 1) -lt $args.Count) { $humanLineArg = [string]$args[$i + 1] }
    }

    $root = if ($rootOverride) { [System.IO.Path]::GetFullPath($rootOverride) } else { Get-HandoverProjectRoot }

    # Component resolution (same as the bootstrap provider, D-001): beside the provider in the source tree;
    # when the self-host dogfood runs the deployed .specify mirror, prefer this project source tree before
    # ambient SPECREW_MODULE_PATH or installed-module fallbacks. Downstream projects normally lack
    # scripts/internal, so they still resolve through the dev-tree override or installed module.
    # Feature 203 T002 (DA-8): a configured live-engine pin decides where engine code loads from. No pin record ->
    # today's resolution below, unchanged. A valid pin -> the pin only. A configured but unusable pin -> load nothing,
    # record nothing, and say so in plain words (never a silent fall back to the project tree or a module).
    $liveEngine = $null
    # Beside the deployed copy; the scripts/internal twin finds it in the source tree.
    $liveEnginePath = @((Join-Path $PSScriptRoot 'live-engine-resolution.ps1'), (Join-Path $PSScriptRoot '../../extensions/specrew-speckit/scripts/live-engine-resolution.ps1')) |
        Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
    if (-not [string]::IsNullOrWhiteSpace([string]$liveEnginePath)) {
        . $liveEnginePath
        $liveEngine = Resolve-SpecrewLiveEngineInternalRoot -ProjectRoot $root
        if ([bool]$liveEngine.Refused) {
            [Console]::Error.WriteLine(("[specrew-handover] WARN LIVE_ENGINE_REFUSED {0} {1}" -f [string]$liveEngine.Pin.Reason, [string]$liveEngine.Pin.Detail))
            Write-Output (Get-SpecrewLiveEngineRefusalMessage -Pin $liveEngine.Pin)
            exit 0
        }
    }
    elseif (-not [string]::IsNullOrWhiteSpace($root) -and (Test-Path -LiteralPath (Join-Path $root '.specrew/runtime/live-engine.json') -PathType Leaf)) {
        # A pin record with the helper missing is a configured pin this provider cannot resolve, not "no pin": the
        # fallback below would load the project's unreviewed authority stores (T002 round 5, finding 3).
        [Console]::Error.WriteLine('[specrew-handover] WARN LIVE_ENGINE_REFUSED helper-unavailable')
        Write-Output 'Specrew could not load its reviewed engine for this project, so it recorded nothing from this turn. The engine that ran is missing its pin helper (live-engine-resolution.ps1), so it cannot find the pinned copy. Your earlier approvals and answers are unchanged. To fix it, the crew can re-create the pinned copy with scripts/internal/live-engine-pin.ps1. Should it do that?'
        exit 0
    }
    $bdir = Join-Path $PSScriptRoot 'bootstrap'
    if ($null -ne $liveEngine -and [bool]$liveEngine.Pin.Configured) {
        $bdir = Join-Path ([string]$liveEngine.Root) 'bootstrap'
    }
    elseif (-not (Test-Path -LiteralPath $bdir)) {
        $selfHostBdir = Join-Path $root 'scripts/internal/bootstrap'
        $devBdir = if ($env:SPECREW_MODULE_PATH) { Join-Path $env:SPECREW_MODULE_PATH 'scripts/internal/bootstrap' } else { $null }
        if (Test-Path -LiteralPath $selfHostBdir) { $bdir = $selfHostBdir }
        elseif ($devBdir -and (Test-Path -LiteralPath $devBdir)) { $bdir = $devBdir }
        else {
            # F-174 iter-11 (P1): pick the newest installed module that ACTUALLY CONTAINS scripts/internal/bootstrap,
            # not blindly the newest - not every version ships the bootstrap components (0.34.0 did; 0.35.0/0.36.0
            # did not), so "newest" can resolve to a bootstrap-LESS path and the handover then silently writes
            # NOTHING (dot-source throws -> top-level try swallows -> exit 0). Same fail-open; a bootstrap-bearing
            # older module is just no longer skipped. (Mirror of the bootstrap provider's P1 guard.)
            $mod = Get-Module -ListAvailable Specrew | Sort-Object Version -Descending |
                Where-Object { Test-Path -LiteralPath (Join-Path $_.ModuleBase 'scripts/internal/bootstrap') } |
                Select-Object -First 1
            if ($mod) { $bdir = Join-Path $mod.ModuleBase 'scripts/internal/bootstrap' }
        }
    }
    foreach ($f in 'HandoverStore', 'ClassificationEngine', 'ProjectMetadataAccessor', 'ConversationCaptureAccessor', 'HumanAuthorityStore') { . (Join-Path $bdir "$f.ps1") }
    # A valid pin also supplies the deployed extension scripts this provider loads as code.
    $engineBase = if ($null -ne $liveEngine -and [bool]$liveEngine.Pin.Configured) { [string]$liveEngine.Pin.Root } else { $root }
    $workshopAuthorityPath = Join-Path $engineBase '.specify/extensions/specrew-speckit/scripts/workshop-authority-store.ps1'
    if (Test-Path -LiteralPath $workshopAuthorityPath -PathType Leaf) { . $workshopAuthorityPath }
    # F-174 iteration 011 (T004): load shared-governance so the Stop-hook Update-SpecrewRollingHandover can record
    # the captured human verdict (Add-SpecrewBoundaryAuthorization / Get-SpecrewBoundaryOrder). Same 3-tier
    # resolution the bootstrap provider uses ($bdir -> scripts/internal -> module root -> extensions/.../scripts).
    # FAIL-OPEN: if it cannot be resolved the handover still writes; the verdict-capture step self-guards on
    # Get-Command and simply skips the authorization (the resume then surfaces the boundary as awaiting-verdict).
    try {
        $sgModuleRoot = Split-Path (Split-Path (Split-Path $bdir -Parent))
        $sgPath = Join-Path (Join-Path $sgModuleRoot 'extensions/specrew-speckit/scripts') 'shared-governance.ps1'
        if (Test-Path -LiteralPath $sgPath -PathType Leaf) { . $sgPath }
        # Feature 203 T005 (FR-019): the session's record that a packet was shown, read at prompt time. Beside
        # shared-governance, so a pin loads its own. If it cannot be loaded, the capture finds no such record and refuses.
        $turnEndStorePath = Join-Path (Join-Path $sgModuleRoot 'extensions/specrew-speckit/scripts') 'turn-end-store.ps1'
        if (Test-Path -LiteralPath $turnEndStorePath -PathType Leaf) { . $turnEndStorePath }
    }
    catch { $null = $_ }

    # Resolve the trigger source, in precedence order: an explicit --source (the workshop skill passes
    # `workshop`); else --source-event (the dispatcher passes the neutral event name as a CLEAN arg, since
    # the --event-json payload gets mangled through Start-Process -ArgumentList); else parse the event name
    # from --event-json (direct invocations); else 'stop'. Host-agnostic - no per-host adapter.
    $source = if (-not [string]::IsNullOrWhiteSpace($sourceArg)) { $sourceArg }
    elseif (-not [string]::IsNullOrWhiteSpace($sourceEventArg)) { $sourceEventArg }
    else { 'stop' }
    if ([string]::IsNullOrWhiteSpace($sourceArg) -and [string]::IsNullOrWhiteSpace($sourceEventArg) -and -not [string]::IsNullOrWhiteSpace($eventJson)) {
        $payload = $null
        try { $payload = $eventJson | ConvertFrom-Json } catch { $payload = $null }
        if ($null -ne $payload) {
            $s = Get-HandoverProp $payload 'hook_event_name'
            if ([string]::IsNullOrWhiteSpace($s)) { $s = Get-HandoverProp $payload 'source' }
            if (-not [string]::IsNullOrWhiteSpace($s)) { $source = [string]$s }
        }
    }

    # F-174 iter-10 (T002): resolve the conversation transcript handle for capture. Robustness ladder:
    #   1. the CLEAN --transcript-path arg the dispatcher extracts from the INTACT stdin event (the
    #      --event-json arg gets mangled through Start-Process -ArgumentList, so it is not trusted for paths);
    #   2. else parse transcript_path / transcriptPath (+ last_assistant_message) from --event-json itself
    #      (direct/test invocations, where the JSON is intact);
    #   3. else the Cursor CURSOR_TRANSCRIPT_PATH env var (inherited through the process tree).
    $transcriptPath = $transcriptPathArg
    $lastAssistant = $lastAssistantArg
    $lastUser = $lastUserArg
    if (([string]::IsNullOrWhiteSpace($transcriptPath) -or [string]::IsNullOrWhiteSpace($lastAssistant)) -and -not [string]::IsNullOrWhiteSpace($eventJson)) {
        $tp = $null
        try { $tp = $eventJson | ConvertFrom-Json } catch { $tp = $null }
        if ($null -ne $tp) {
            if ([string]::IsNullOrWhiteSpace($transcriptPath)) {
                $t = Get-HandoverProp $tp 'transcript_path'
                if ([string]::IsNullOrWhiteSpace($t)) { $t = Get-HandoverProp $tp 'transcriptPath' }
                if (-not [string]::IsNullOrWhiteSpace($t)) { $transcriptPath = [string]$t }
            }
            if ([string]::IsNullOrWhiteSpace($lastAssistant)) {
                $la = Get-HandoverProp $tp 'last_assistant_message'
                if (-not [string]::IsNullOrWhiteSpace($la)) { $lastAssistant = [string]$la }
            }
            if ([string]::IsNullOrWhiteSpace($lastUser)) {
                foreach ($k in @('prompt', 'user_prompt', 'userPrompt', 'message', 'text', 'content')) {
                    $up = Get-HandoverProp $tp $k
                    if ($up -is [string] -and -not [string]::IsNullOrWhiteSpace($up)) { $lastUser = [string]$up; break }
                }
            }
        }
    }
    if ([string]::IsNullOrWhiteSpace($transcriptPath) -and -not [string]::IsNullOrWhiteSpace($env:CURSOR_TRANSCRIPT_PATH)) {
        $transcriptPath = [string]$env:CURSOR_TRANSCRIPT_PATH
    }

    # SINGLE save path (F-174 iter-9.1): every trigger - this Stop/PostToolUse hook AND the workshop skill -
    # funnels through the one core orchestrator. Its material-change gate makes the PostToolUse (every
    # tool call) path cheap, and the hollow-journal lives there too.
    # Co-review round 8 (T004): A PROMPT EVENT NAMES ITSELF. Claude stores this hook's output under the message's own
    # transcript record, so an id printed here and kept on the message's reservation lets the turn end find which message
    # that reservation is, even when two messages share the prompt id and the text. Only on Claude, the host measured to
    # keep that record (this project's transcript, Claude Code 2.1.31x).
    $promptEvent = ''
    if ($source -in @('UserPromptSubmit', 'userPromptSubmit', 'user-prompt-submit') -and ([string]$hostKindArg).Trim().ToLowerInvariant() -eq 'claude' -and
        -not [string]::IsNullOrWhiteSpace($messageIdArg)) {
        $promptEvent = [guid]::NewGuid().ToString('N')
        # Feature 207 iteration 003 T030 (FR-111): THE MARKER FIRST. It was this provider's last line, printed after the
        # long work below, so a provider the dispatcher stopped at the budget never delivered it; the turn's end then found
        # the message with no hook record under it and read the whole conversation file for it, at every later step.
        # Printed here, it is on the pipe before the long work starts, and the dispatcher passes it on from a provider it
        # stops. A marker whose id no ledger row has binds nothing: the look-up is by the id itself.
        Write-Output ('<!-- specrew-prompt-event: {0} -->' -f $promptEvent)
    }
    $handoverResult = Update-SpecrewRollingHandover -ProjectRoot $root -HostKind $hostKindArg -Source $source `
        -TranscriptPath $transcriptPath -LastAssistantMessage $lastAssistant -LastUserMessage $lastUser -TurnOrigin $turnOriginArg -SessionId $sessionIdArg `
        -MessageId $messageIdArg -MessageIdentity $messageIdentityArg -PromptEvent $promptEvent -HumanLine $humanLineArg
    # FR-010 (T024): this provider is registered as an INJECT provider, so its stdout reaches the turn.
    # The one thing it has to say is when a verdict-shaped reply was NOT captured - said at prompt entry,
    # in the same turn the human typed it, instead of in a recap after two retries.
    # Feature 203 T006 (FR-027, DA-4): each line the human must read is marked; the dispatcher shows it where the host shows a
    # hook's line to the human (Claude: systemMessage) and keeps it, unmarked, in what the model gets.
    $marker = '<<<SPECREW-VISIBLE-LINE>>>'
    $visibleLines = @()
    if ($null -ne $handoverResult -and ($handoverResult.PSObject.Properties.Name -contains 'visible') -and -not [string]::IsNullOrWhiteSpace([string]$handoverResult.visible)) {
        $visibleLines = @(([string]$handoverResult.visible) -split '\r?\n' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    }
    # Feature 207 iteration 003 T023 (FR-102): a line that reports something WRITTEN (the human's typed line is recorded) is
    # marked as a note. The dispatcher shows it like any other line where the host has a visible field; where it has none, a
    # note never stops the turn's end and is carried to the next message's context instead.
    $noteMarker = '<<<SPECREW-VISIBLE-NOTE>>>'
    $notedLines = @()
    if ($null -ne $handoverResult -and ($handoverResult.PSObject.Properties.Name -contains 'noted') -and -not [string]::IsNullOrWhiteSpace([string]$handoverResult.noted)) {
        $notedLines = @(([string]$handoverResult.noted) -split '\r?\n' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    }
    $disclosureLines = @()
    if ($null -ne $handoverResult -and ($handoverResult.PSObject.Properties.Name -contains 'disclosure') -and
        -not [string]::IsNullOrWhiteSpace([string]$handoverResult.disclosure)) {
        $disclosureLines = @(([string]$handoverResult.disclosure) -split '\r?\n')
        Write-Output ((@($disclosureLines | ForEach-Object { if ($visibleLines -ccontains $_.Trim()) { $(if ($notedLines -ccontains $_.Trim()) { $noteMarker } else { $marker }) + $_.Trim() } else { $_ } })) -join "`n")
    }
    $unsaid = @($visibleLines | Where-Object { @($disclosureLines | ForEach-Object { $_.Trim() }) -cnotcontains $_ })
    if ($unsaid.Count -gt 0) { Write-Output ((@($unsaid | ForEach-Object { $(if ($notedLines -ccontains $_) { $noteMarker } else { $marker }) + $_ })) -join "`n") }
    exit 0
}
catch {
    [Console]::Error.WriteLine("[specrew-handover] WARN PROVIDER_FAILED $($_.Exception.Message)")
    exit 0
}
# specrew-self-provenance-ok: F-174; implementation history is recorded for maintainers and is never emitted as consumer instruction
