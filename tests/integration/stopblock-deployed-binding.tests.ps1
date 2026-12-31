$ErrorActionPreference = 'Stop'

# Feature 185 FR-004 (145 F1/TI-1/F3 regression guard): the DEPLOYED path. The deployed hook bakes a -HostBinding
# (Get-HostRuntimeBindingEncoded) which the dispatcher decodes BEFORE the manifest fallback. If the encoder omits
# StopBlockShape, every deployed project resolves it to 'none' and the entire stop-block delivery is INERT in the
# field while the manifest-path tests (dispatcher-stop-block.tests.ps1) stay green. This test drives the REAL
# deployer, extracts the baked -HostBinding from the generated config, and asserts (a) the decoded binding carries
# StopBlockShape, and (b) feeding that exact baked binding to the REAL dispatcher STILL fires the block envelope.

function Assert-True { param([bool]$Condition, [string]$Message) if (-not $Condition) { throw "FAIL: $Message" } ; Write-Host "PASS: $Message" -ForegroundColor Green }
# Feature 207 iteration 003 T023: the cases below count their failures and let the rest of the suite run; the suite
# fails at its end when any of them failed.
$script:CaseFailures = 0
function Assert-Case {
    param([bool]$Condition, [string]$Message)
    if ($Condition) { Write-Host "PASS: $Message" -ForegroundColor Green } else { $script:CaseFailures++; Write-Host "FAIL: $Message" -ForegroundColor Red }
}
function Expand-HookCommandText {
    param([Parameter(Mandatory)][string]$Command)
    $encoded = [regex]::Match($Command, '-EncodedCommand\s+(\S+)')
    if (-not $encoded.Success) { return $Command }
    $decoded = [System.Text.Encoding]::Unicode.GetString([Convert]::FromBase64String($encoded.Groups[1].Value.Trim('"', "'")))
    # Claude's command runs the launcher generated beside its settings, which carries the binding (203 DRIFT-016).
    $projectLauncher = Join-Path $proj '.claude/specrew-hook-launch.ps1'
    if ($decoded.Contains('.claude/specrew-hook-launch.ps1') -and (Test-Path -LiteralPath $projectLauncher -PathType Leaf)) {
        $decoded += "`n" + (Get-Content -LiteralPath $projectLauncher -Raw)
    }
    return $decoded
}

$repoRoot = (Resolve-Path "$PSScriptRoot/../..").Path
$deployer = Join-Path $repoRoot 'scripts/internal/deploy-refocus-hooks.ps1'
$dispatcher = Join-Path $repoRoot 'scripts/internal/specrew-hook-dispatcher.ps1'

$proj = Join-Path ([System.IO.Path]::GetTempPath()) ('sbdep-' + [guid]::NewGuid().ToString('N'))
$home2 = Join-Path ([System.IO.Path]::GetTempPath()) ('sbhome-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path (Join-Path $proj '.specrew/runtime') -Force | Out-Null
New-Item -ItemType Directory -Path $home2 -Force | Out-Null
try {
    # Run the REAL deployer for claude (project-placeholder mode bakes -HostBinding into .claude/settings.local.json).
    & pwsh -NoProfile -ExecutionPolicy Bypass -File $deployer -ProjectPath $proj -HostKind claude -UserHomeOverride $home2 *> (Join-Path $proj 'deploy.log')
    Assert-True ($LASTEXITCODE -eq 0) 'the real deployer runs clean for claude'

    $cfgPath = Join-Path $proj '.claude/settings.local.json'
    Assert-True (Test-Path -LiteralPath $cfgPath) 'deployer produced .claude/settings.local.json'
    $cfg = Get-Content -LiteralPath $cfgPath -Raw | ConvertFrom-Json
    $stopCmd = [string]$cfg.hooks.Stop[0].hooks[0].command

    # Extract the baked -HostBinding base64 the deployed hook actually passes the dispatcher.
    # The generated Claude launcher assigns it ($HostBinding = '...'); a command string passes it as -HostBinding.
    $m = [regex]::Match((Expand-HookCommandText -Command $stopCmd), '\$HostBinding = ''([^'']+)''|-HostBinding\s+([A-Za-z0-9+/=]+)')
    Assert-True ($m.Success) 'the deployed Stop command bakes a -HostBinding'
    $encoded = @(@($m.Groups[1].Value, $m.Groups[2].Value) | Where-Object { $_ })[0].Trim('"', "'")

    # (a) DECODE the baked binding and assert StopBlockShape is present + correct (the direct F1 catch).
    $decoded = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($encoded)) | ConvertFrom-Json
    Assert-True ($null -ne $decoded.PSObject.Properties['StopBlockShape']) 'the baked -HostBinding CARRIES StopBlockShape (145 F1: the encoder must not omit it)'
    Assert-True ([string]$decoded.StopBlockShape -eq 'decision-block') "the baked claude StopBlockShape is 'decision-block' (got '$($decoded.StopBlockShape)')"

    # (b) END-TO-END: feed the REAL baked binding to the REAL dispatcher with a stub provider that emits the
    # sentinel, and assert the host envelope STILL fires (the deployed path, not the manifest-fallback path).
    $scriptsDir = Join-Path $proj '.specify/extensions/specrew-speckit/scripts'
    New-Item -ItemType Directory -Path $scriptsDir -Force | Out-Null
    $catalog = @{ schema_version = '1'; providers = @(@{ id = 'stub-block'; kind = 'inject'; events = @('Stop'); order = 40; budget_share = 1.0; command = 'stub-block.ps1' }) } | ConvertTo-Json -Depth 6
    Set-Content -LiteralPath (Join-Path $proj '.specify/extensions/specrew-speckit/refocus-scopes.json') -Value $catalog -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $scriptsDir 'stub-block.ps1') -Value "Write-Output `"<<<SPECREW-STOP-BLOCK>>>`nRENDER THE PACKET NOW`"; exit 0" -Encoding UTF8
    $eventFile = Join-Path $proj 'event.json'
    Set-Content -LiteralPath $eventFile -Value (@{ session_id = 'sbd'; source = 'Stop' } | ConvertTo-Json -Compress) -Encoding UTF8 -NoNewline
    $outFile = Join-Path $proj 'd.out'
    $p = Start-Process -FilePath 'pwsh' `
        -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $dispatcher, '-Event', 'Stop', '-HostKind', 'claude', '-HostBinding', $encoded) `
        -WorkingDirectory $proj -NoNewWindow -PassThru -Wait `
        -RedirectStandardInput $eventFile -RedirectStandardOutput $outFile -RedirectStandardError (Join-Path $proj 'd.err')
    Assert-True ($p.ExitCode -eq 0) 'dispatcher exits 0 on the deployed-binding path'
    $out = (Get-Content -LiteralPath $outFile -Raw -ErrorAction SilentlyContinue) -replace '\s', ''
    Assert-True ($out -match '"decision":"block"') 'the DEPLOYED baked binding STILL fires the decision:block envelope (145 F1/TI-1 regression guard) - not inert'

    # Feature 207 iteration 003 T023 (FR-102): THE FIELD A HOST SHOWS TO THE HUMAN RIDES THE DEPLOYED COMMAND TOO. The
    # dispatcher takes its settings from the baked binding when the command carries one and never reads the host's
    # description then, so a setting the deployer leaves out does not exist in a deployed project. VisibleLineField was
    # left out: on Claude every line for the human (a typed deferral that was recorded, a typed line that was not)
    # became a block at the turn's end telling the agent to repeat it, while the tests that start the dispatcher
    # without a baked binding stayed green.
    Assert-Case ($null -ne $decoded.PSObject.Properties['VisibleLineField'] -and [string]$decoded.VisibleLineField -ceq 'systemMessage') "the baked claude binding carries VisibleLineField 'systemMessage'"

    # THE UPDATE PATH, which every existing project takes: a project whose hooks were deployed before this field was
    # packed gets it when its hooks are deployed again, and nothing else in what was deployed changes.
    $launcherFile = Join-Path $proj '.claude/specrew-hook-launch.ps1'
    $deployedFiles = @($cfgPath, $launcherFile | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf })
    $freshText = @{}
    foreach ($file in $deployedFiles) { $freshText[$file] = [IO.File]::ReadAllText($file) }
    $bindingJson = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($encoded))
    $olderJson = $bindingJson.Replace(',"VisibleLineField":"systemMessage"', '')
    $olderEncoded = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($olderJson))
    $holders = 0
    foreach ($file in $deployedFiles) {
        if ($freshText[$file].Contains($encoded)) { $holders++; [IO.File]::WriteAllText($file, $freshText[$file].Replace($encoded, $olderEncoded)) }
    }
    Assert-Case ($holders -ge 1 -and -not $olderJson.Contains('VisibleLineField')) 'the project is put back to hooks deployed without the field'
    & pwsh -NoProfile -ExecutionPolicy Bypass -File $deployer -ProjectPath $proj -HostKind claude -UserHomeOverride $home2 *> (Join-Path $proj 'deploy-again.log')
    Assert-Case ($LASTEXITCODE -eq 0) 'the hooks deploy again over the older form'
    $againText = (@($deployedFiles | ForEach-Object { [IO.File]::ReadAllText($_) }) -join "`n")
    $againMatch = [regex]::Match($againText, '\$HostBinding = ''([^'']+)''|-HostBinding\s+([A-Za-z0-9+/=]+)')
    $againDecoded = $null
    if ($againMatch.Success) {
        $againEncoded = [string](@(@($againMatch.Groups[1].Value, $againMatch.Groups[2].Value) | Where-Object { $_ })[0]).Trim('"', "'")
        try { $againDecoded = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($againEncoded)) | ConvertFrom-Json -ErrorAction Stop } catch { $againDecoded = $null }
    }
    Assert-Case ($null -ne $againDecoded -and $null -ne $againDecoded.PSObject.Properties['VisibleLineField'] -and [string]$againDecoded.VisibleLineField -ceq 'systemMessage') 'hooks deployed again over the older form carry the field'
    $changedElsewhere = @($deployedFiles | Where-Object { [IO.File]::ReadAllText($_) -cne $freshText[$_] } | ForEach-Object { Split-Path -Leaf $_ })
    Assert-Case ($changedElsewhere.Count -eq 0) ("after deploying again, what is deployed is what a fresh deployment writes, byte for byte (differs: {0})" -f ($changedElsewhere -join ', '))

    $visibleLine = "Specrew: your 'defer task T001 to the next release' is recorded: task T001 is deferred to the next release."
    $runVisible = {
        param([string]$Body, [string]$Label)
        Set-Content -LiteralPath (Join-Path $scriptsDir 'stub-block.ps1') -Value $Body -Encoding UTF8
        $visibleOut = Join-Path $proj ("visible-{0}.out" -f $Label)
        $pv = Start-Process -FilePath 'pwsh' `
            -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $dispatcher, '-Event', 'Stop', '-HostKind', 'claude', '-HostBinding', $encoded) `
            -WorkingDirectory $proj -NoNewWindow -PassThru -Wait `
            -RedirectStandardInput $eventFile -RedirectStandardOutput $visibleOut -RedirectStandardError (Join-Path $proj ("visible-{0}.err" -f $Label))
        $raw = [string](Get-Content -LiteralPath $visibleOut -Raw -ErrorAction SilentlyContinue)
        $json = $null
        if (-not [string]::IsNullOrWhiteSpace($raw)) { try { $json = $raw | ConvertFrom-Json -ErrorAction Stop } catch { $json = $null } }
        return [pscustomobject]@{ Exit = $pv.ExitCode; Raw = $raw; Json = $json }
    }
    $has = { param($o, $n) ($null -ne $o -and $null -ne $o.PSObject.Properties[$n]) }

    # A line that reports something WRITTEN, and nothing that stops the turn: the human sees it, and the turn ends.
    $shown = & $runVisible ("Write-Output '<<<SPECREW-VISIBLE-NOTE>>>{0}'; exit 0" -f $visibleLine.Replace("'", "''")) 'line'
    Assert-Case ($shown.Exit -eq 0) 'a turn end with a line for the human exits 0 on the deployed-binding path'
    Assert-Case ((& $has $shown.Json 'systemMessage') -and [string]$shown.Json.systemMessage -ceq $visibleLine) 'the deployed Claude command shows a line that was written in the field the human sees, word for word'
    Assert-Case (-not (& $has $shown.Json 'decision')) 'a line that was written raises no block at the turn end on the deployed Claude command'
    Assert-Case (-not $shown.Raw.Contains('cannot show it to them directly')) 'the agent is not told to repeat the line on a host that shows it'

    # A line that reports something NOT written and FIRST ARISES AT THE TURN'S END (a landing that was refused, an approval the
    # turn end found unrecorded): the human is shown it, and the turn's end is stopped once so that the agent learns it too.
    # A turn end's hook output reaches the model only as a block, so without the stop the human alone would know, and the
    # agent would go on as if the typed line counted (the reviewer session's ruling of 31 Dec).
    $unwrittenLine = "Specrew: your 'defer task T001 to the next release' was not recorded - task T001 is done, so there is nothing to defer."
    $unwritten = & $runVisible ("Write-Output '<<<SPECREW-VISIBLE-LINE>>>{0}'; exit 0" -f $unwrittenLine.Replace("'", "''")) 'unwritten'
    $unwrittenReason = if (& $has $unwritten.Json 'reason') { [string]$unwritten.Json.reason } else { '' }
    Assert-Case ($unwritten.Exit -eq 0 -and (& $has $unwritten.Json 'decision') -and [string]$unwritten.Json.decision -ceq 'block') "a line that was not written, arising at the turn's end, stops it on the deployed Claude command (got '$($unwritten.Raw)')"
    Assert-Case ($unwrittenReason.Contains($unwrittenLine) -and $unwrittenReason.Contains('this host has shown it to them') -and $unwrittenReason.Contains('It recorded nothing')) "the stop gives the agent the line and says that it recorded nothing (reason: '$unwrittenReason')"
    Assert-Case (-not $unwrittenReason.Contains('cannot show it to them directly') -and -not $unwrittenReason.Contains('word for word')) 'and it says nothing about the host that is not so: the human has the line already, the agent is not asked to repeat it'
    Assert-Case ((& $has $unwritten.Json 'systemMessage') -and [string]$unwritten.Json.systemMessage -ceq $unwrittenLine) 'the same output shows the human the line in the field, word for word'
    $unwrittenAfter = & $runVisible 'exit 0' 'unwritten-after'
    Assert-Case ($unwrittenAfter.Exit -eq 0 -and -not (& $has $unwrittenAfter.Json 'decision') -and -not "$($unwrittenAfter.Raw)".Contains('was not recorded')) "and it stops once: the next turn end is not stopped for it (got '$($unwrittenAfter.Raw)')"

    # A refusal keeps its block, and the line is shown beside it. One provider asks for the stop and another marks the
    # line, as in a real run: one provider's output is either a stop or text, never both.
    $catalogPath = Join-Path $proj '.specify/extensions/specrew-speckit/refocus-scopes.json'
    $twoProviders = @{ schema_version = '1'; providers = @(
            @{ id = 'stub-block'; kind = 'inject'; events = @('Stop'); order = 40; budget_share = 0.5; command = 'stub-block.ps1' },
            @{ id = 'stub-line'; kind = 'inject'; events = @('Stop'); order = 50; budget_share = 0.5; command = 'stub-line.ps1' }) } | ConvertTo-Json -Depth 6
    Set-Content -LiteralPath $catalogPath -Value $twoProviders -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $scriptsDir 'stub-line.ps1') -Value ("Write-Output '<<<SPECREW-VISIBLE-NOTE>>>{0}'; exit 0" -f $visibleLine.Replace("'", "''")) -Encoding UTF8
    $refused = & $runVisible "Write-Output `"<<<SPECREW-STOP-BLOCK>>>`nSTOP HERE`"; exit 0" 'block'
    Set-Content -LiteralPath $catalogPath -Value $catalog -Encoding UTF8
    Assert-Case ((& $has $refused.Json 'decision') -and [string]$refused.Json.decision -ceq 'block') 'a stop that a provider asks for still blocks beside a line for the human'
    Assert-Case ((& $has $refused.Json 'systemMessage') -and [string]$refused.Json.systemMessage -ceq $visibleLine) 'the line for the human is shown beside the block'
    Assert-Case ((& $has $refused.Json 'reason') -and [string]$refused.Json.reason -notmatch 'It recorded nothing|is recorded') "and a line that was written adds nothing to that block's words (reason: '$([string]$refused.Json.reason)')"
    Set-Content -LiteralPath (Join-Path $scriptsDir 'stub-block.ps1') -Value "Write-Output `"<<<SPECREW-STOP-BLOCK>>>`nRENDER THE PACKET NOW`"; exit 0" -Encoding UTF8

    # A LINE REFUSED AT A MESSAGE IS IN BOTH PLACES IN ONE OUTPUT (the reviewer session's ruling of 31 Dec rests on this):
    # through the deployed command, the line that tells the human their typed line recorded nothing is in the field the
    # human sees and, word for word, in the context the model gets. Both then have it, so that turn's end is not stopped
    # for it again. tests/unit/not-recorded-report.Tests.ps1 case 8 holds the same for a dispatcher started without the
    # packed settings; the deployed command is the one a project runs.
    $refusedLine = "Specrew: your 'approved for plan' was typed while NO crossing is pending, so it approved nothing. Nothing you wrote is lost."
    $promptCatalog = @{ schema_version = '1'; providers = @(
            @{ id = 'stub-line'; kind = 'inject'; events = @('UserPromptSubmit'); order = 40; budget_share = 0.5; command = 'stub-line.ps1' },
            @{ id = 'stub-quiet'; kind = 'inject'; events = @('Stop'); order = 40; budget_share = 0.5; command = 'stub-quiet.ps1' }) } | ConvertTo-Json -Depth 6
    Set-Content -LiteralPath $catalogPath -Value $promptCatalog -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $scriptsDir 'stub-line.ps1') -Value ("Write-Output '<<<SPECREW-VISIBLE-LINE>>>{0}'; Write-Output 'context for the model'; exit 0" -f $refusedLine.Replace("'", "''")) -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $scriptsDir 'stub-quiet.ps1') -Value 'exit 0' -Encoding UTF8
    $runEvent = {
        param([string]$EventName, [string]$Payload, [string]$Label)
        $inFile = Join-Path $proj ("event-{0}.json" -f $Label)
        Set-Content -LiteralPath $inFile -Value $Payload -Encoding UTF8 -NoNewline
        $outPath = Join-Path $proj ("event-{0}.out" -f $Label)
        $pe = Start-Process -FilePath 'pwsh' `
            -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $dispatcher, '-Event', $EventName, '-HostKind', 'claude', '-HostBinding', $encoded) `
            -WorkingDirectory $proj -NoNewWindow -PassThru -Wait `
            -RedirectStandardInput $inFile -RedirectStandardOutput $outPath -RedirectStandardError (Join-Path $proj ("event-{0}.err" -f $Label))
        # An output file with nothing in it reads as no value at all, so it is made the empty text here.
        $raw = "$(Get-Content -LiteralPath $outPath -Raw -ErrorAction SilentlyContinue)"
        $json = $null
        if (-not [string]::IsNullOrWhiteSpace($raw)) { try { $json = $raw | ConvertFrom-Json -ErrorAction Stop } catch { $json = $null } }
        return [pscustomobject]@{ Exit = $pe.ExitCode; Raw = $raw; Json = $json }
    }
    $atMessage = & $runEvent 'UserPromptSubmit' '{"session_id":"sbd-p","prompt":"approved for plan","prompt_id":"sbd-p1","hook_event_name":"UserPromptSubmit"}' 'prompt'
    $messageContext = if (& $has $atMessage.Json 'hookSpecificOutput') { [string]$atMessage.Json.hookSpecificOutput.additionalContext } else { '' }
    Assert-Case ($atMessage.Exit -eq 0 -and (& $has $atMessage.Json 'systemMessage') -and [string]$atMessage.Json.systemMessage -ceq $refusedLine) "at a message, the deployed Claude command shows a refused line in the field the human sees, word for word (got '$($atMessage.Raw)')"
    Assert-Case ($messageContext.Contains($refusedLine) -and $messageContext.Contains('context for the model') -and -not $messageContext.Contains('<<<SPECREW-VISIBLE-LINE>>>')) "and the same output gives the model that line word for word, without the marker (got '$messageContext')"
    Assert-Case (-not (& $has $atMessage.Json 'decision')) 'and the message is not refused for it'
    $atItsEnd = & $runEvent 'Stop' '{"session_id":"sbd-p","hook_event_name":"Stop","stop_hook_active":false}' 'prompt-end'
    Assert-Case ($atItsEnd.Exit -eq 0 -and -not (& $has $atItsEnd.Json 'decision') -and -not $atItsEnd.Raw.Contains('NO crossing is pending')) "and that turn's end is not stopped for a line both already have, nor shown it a second time (got '$($atItsEnd.Raw)')"
    Set-Content -LiteralPath $catalogPath -Value $catalog -Encoding UTF8

    # THE CENSUS: every setting the dispatcher reads is one the deployer packs, or is named here with the reason it
    # stays out. A setting added to the reader and not to the packer fails here, not in a deployed project.
    $staysOut = @{}
    $parseFile = { param([string]$Path) $tokens = $null; $errors = $null; [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$tokens, [ref]$errors) }
    $functionOf = { param($Ast, [string]$Name) $Ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $Name }.GetNewClosure(), $true) }
    $dispatcherText = Get-Content -LiteralPath $dispatcher -Raw
    $reader = & $functionOf (& $parseFile $dispatcher) 'ConvertFrom-DispatcherRuntimeBinding'
    $readKeys = @(if ($null -ne $reader) { [regex]::Matches($reader.Extent.Text, "-Key\s+'([A-Za-z0-9]+)'") | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique })
    $packer = & $functionOf (& $parseFile $deployer) 'Get-HostRuntimeBindingEncoded'
    $packedKeys = [System.Collections.Generic.List[string]]::new()
    if ($null -ne $packer) {
        foreach ($assign in $packer.FindAll({ param($x) $x -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true)) {
            $left = $assign.Left
            if ($left -is [System.Management.Automation.Language.VariableExpressionAst] -and $left.VariablePath.UserPath -ceq 'stableRuntime') {
                $table = $assign.Right.Find({ param($x) $x -is [System.Management.Automation.Language.HashtableAst] }, $true)
                if ($null -ne $table) { foreach ($pair in $table.KeyValuePairs) { $packedKeys.Add($pair.Item1.Extent.Text.Trim("'", '"')) } }
            }
            elseif ($left -is [System.Management.Automation.Language.IndexExpressionAst] -and $left.Target.Extent.Text -ceq '$stableRuntime') {
                $packedKeys.Add($left.Index.Extent.Text.Trim("'", '"'))
            }
        }
    }
    Assert-Case ($readKeys.Count -ge 14 -and $packedKeys.Count -ge 13) ("the census finds the reader's settings and the packer's ({0} read, {1} packed)" -f $readKeys.Count, $packedKeys.Count)
    $unpacked = @($readKeys | Where-Object { $_ -cnotin $packedKeys -and -not $staysOut.ContainsKey($_) })
    Assert-Case ($unpacked.Count -eq 0) ("every setting the dispatcher reads is packed into the deployed command or named as staying out (missing: {0})" -f ($unpacked -join ', '))
    $askedElsewhere = @([regex]::Matches($dispatcherText, "-Map\s+\$[A-Za-z]*[Bb]inding\s+-Key\s+'([A-Za-z0-9]+)'") | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
    $unread = @($askedElsewhere | Where-Object { $_ -cnotin $readKeys })
    Assert-Case ($askedElsewhere.Count -ge 5 -and $unread.Count -eq 0) ("every setting the dispatcher asks its binding for is one its reader provides (missing: {0})" -f ($unread -join ', '))
    $declaredUnpacked = [System.Collections.Generic.List[string]]::new()
    foreach ($hostDir in @(Get-ChildItem -LiteralPath (Join-Path $repoRoot 'hosts') -Directory)) {
        $manifestPath = Join-Path $hostDir.FullName 'host.psd1'
        if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { continue }
        $manifest = Import-PowerShellDataFile -LiteralPath $manifestPath
        if (-not $manifest.ContainsKey('RefocusHookBindings') -or -not $manifest.RefocusHookBindings.ContainsKey('DispatcherRuntime')) { continue }
        foreach ($key in @($manifest.RefocusHookBindings.DispatcherRuntime.Keys)) {
            if ([string]$key -cnotin $packedKeys -and -not $staysOut.ContainsKey([string]$key)) { $declaredUnpacked.Add(('{0}: {1}' -f $hostDir.Name, $key)) }
        }
    }
    Assert-Case ($declaredUnpacked.Count -eq 0) ("every setting a host's description declares for the dispatcher is packed (missing: {0})" -f ($declaredUnpacked -join '; '))

    # Codex regression: the deployed -HostBinding must also carry Stop as a decision-only event. Otherwise an
    # ordinary non-blocking Stop nudge is shaped as hookSpecificOutput.additionalContext and Codex rejects it as
    # invalid Stop-hook JSON.
    & pwsh -NoProfile -ExecutionPolicy Bypass -File $deployer -ProjectPath $proj -HostKind codex -UserHomeOverride $home2 *> (Join-Path $proj 'deploy-codex.log')
    Assert-True ($LASTEXITCODE -eq 0) 'the real deployer runs clean for codex'
    $codexCfgPath = Join-Path $home2 '.codex/hooks.json'
    Assert-True (Test-Path -LiteralPath $codexCfgPath) 'deployer produced codex hooks.json'
    $codexCfg = Get-Content -LiteralPath $codexCfgPath -Raw | ConvertFrom-Json
    $codexStopCmd = [string]$codexCfg.hooks.Stop[0].hooks[0].command
    $codexMatch = [regex]::Match($codexStopCmd, '-HostBinding\s+(\S+)')
    Assert-True ($codexMatch.Success) 'the deployed codex Stop command bakes a -HostBinding'
    $codexEncoded = $codexMatch.Groups[1].Value.Trim('"', "'")
    $codexDecoded = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($codexEncoded)) | ConvertFrom-Json
    Assert-True (@($codexDecoded.DecisionOnlyEvents) -contains 'Stop') 'the baked codex -HostBinding marks Stop as decision-only'
    # T023: a host that declares no such field gets no such key, so its deployed command stays as it was.
    Assert-Case ($null -eq $codexDecoded.PSObject.Properties['VisibleLineField']) 'the baked codex binding carries no VisibleLineField: a host that declares none is packed as before'

    Set-Content -LiteralPath (Join-Path $scriptsDir 'stub-block.ps1') -Value "Write-Output `"RAW SPEC KIT invocation detected`"; exit 0" -Encoding UTF8
    $pCodex = Start-Process -FilePath 'pwsh' `
        -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $dispatcher, '-Event', 'Stop', '-HostKind', 'codex', '-HostBinding', $codexEncoded) `
        -WorkingDirectory $proj -NoNewWindow -PassThru -Wait `
        -RedirectStandardInput $eventFile -RedirectStandardOutput $outFile -RedirectStandardError (Join-Path $proj 'd-codex.err')
    Assert-True ($pCodex.ExitCode -eq 0) 'codex dispatcher exits 0 on the deployed-binding nudge path'
    $codexOut = Get-Content -LiteralPath $outFile -Raw -ErrorAction SilentlyContinue
    $codexOutJson = $codexOut | ConvertFrom-Json -ErrorAction Stop
    Assert-True (-not ($codexOutJson.PSObject.Properties.Name -contains 'decision')) 'the deployed codex nudge path emits valid no-op JSON, not invalid decision:allow'
    Assert-True (-not ($codexOut -match 'hookSpecificOutput|RAW SPEC KIT')) 'the deployed codex nudge path suppresses injection text on Stop'

    # Dispatcher fail-open parse path: malformed host JSON must still be valid Stop JSON for decision-only hosts.
    $badEventFile = Join-Path $proj 'bad-event.json'
    Set-Content -LiteralPath $badEventFile -Value '{bad event json' -Encoding UTF8 -NoNewline
    $badOut = Join-Path $proj 'bad-event.out'
    $pBad = Start-Process -FilePath 'pwsh' `
        -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $dispatcher, '-Event', 'Stop', '-HostKind', 'codex', '-HostBinding', $codexEncoded) `
        -WorkingDirectory $proj -NoNewWindow -PassThru -Wait `
        -RedirectStandardInput $badEventFile -RedirectStandardOutput $badOut -RedirectStandardError (Join-Path $proj 'bad-event.err')
    Assert-True ($pBad.ExitCode -eq 0) 'codex dispatcher exits 0 on malformed Stop event JSON'
    $badJson = (Get-Content -LiteralPath $badOut -Raw -ErrorAction SilentlyContinue) | ConvertFrom-Json -ErrorAction Stop
    Assert-True (-not ($badJson.PSObject.Properties.Name -contains 'decision')) 'codex dispatcher malformed-event fail-open emits valid no-op JSON'

    # Dispatcher kill switch: the escape hatch must not turn Codex Stop into invalid stdout.
    $killOut = Join-Path $proj 'dispatcher-kill.out'
    $oldDisable = $env:SPECREW_REFOCUS_DISABLE
    $env:SPECREW_REFOCUS_DISABLE = '1'
    try {
        $pKill = Start-Process -FilePath 'pwsh' `
            -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $dispatcher, '-Event', 'Stop', '-HostKind', 'codex', '-HostBinding', $codexEncoded) `
            -WorkingDirectory $proj -NoNewWindow -PassThru -Wait `
            -RedirectStandardInput $eventFile -RedirectStandardOutput $killOut -RedirectStandardError (Join-Path $proj 'dispatcher-kill.err')
    }
    finally {
        if ($null -eq $oldDisable) { Remove-Item Env:\SPECREW_REFOCUS_DISABLE -ErrorAction SilentlyContinue }
        else { $env:SPECREW_REFOCUS_DISABLE = $oldDisable }
    }
    Assert-True ($pKill.ExitCode -eq 0) 'codex dispatcher kill-switch exits 0'
    $killJson = (Get-Content -LiteralPath $killOut -Raw -ErrorAction SilentlyContinue) | ConvertFrom-Json -ErrorAction Stop
    Assert-True (-not ($killJson.PSObject.Properties.Name -contains 'decision')) 'codex dispatcher kill-switch emits valid no-op JSON'

    # Codex production path uses the generated per-machine launcher, not the dispatcher directly. Cover that
    # wrapper too: an allowed Stop must still be valid Codex Stop JSON after all providers run.
    Copy-Item -LiteralPath $dispatcher -Destination (Join-Path $scriptsDir 'specrew-hook-dispatcher.ps1') -Force
    $launcherPath = [string](@(Get-ChildItem -Path (Join-Path $home2 '.specrew/hooks') -Recurse -Filter 'specrew-hook-launch.ps1' -ErrorAction SilentlyContinue | ForEach-Object FullName) + '')[0]
    Assert-True (Test-Path -LiteralPath $launcherPath -PathType Leaf) 'codex deployer produced the per-machine hook launcher'
    $launcherOut = Join-Path $proj 'launcher-codex.out'
    $launcherErr = Join-Path $proj 'launcher-codex.err'
    $pCodexLauncher = Start-Process -FilePath 'pwsh' `
        -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $launcherPath, '-Event', 'Stop', '-HostKind', 'codex', '-ModulePath', $repoRoot, '-HostBinding', $codexEncoded) `
        -WorkingDirectory $proj -NoNewWindow -PassThru -Wait `
        -RedirectStandardInput $eventFile -RedirectStandardOutput $launcherOut -RedirectStandardError $launcherErr
    Assert-True ($pCodexLauncher.ExitCode -eq 0) 'codex launcher exits 0 on the deployed-binding nudge path'
    $codexLauncherOut = Get-Content -LiteralPath $launcherOut -Raw -ErrorAction SilentlyContinue
    $codexLauncherJson = $codexLauncherOut | ConvertFrom-Json -ErrorAction Stop
    Assert-True (-not ($codexLauncherJson.PSObject.Properties.Name -contains 'decision')) 'the deployed codex launcher path emits valid no-op JSON'
    Assert-True (-not ($codexLauncherOut -match 'hookSpecificOutput|RAW SPEC KIT')) 'the deployed codex launcher path suppresses non-JSON Stop nudges'

    # Launcher kill switch: user-level Codex Stop still needs explicit no-op JSON when disabled.
    $launcherKillOut = Join-Path $proj 'launcher-kill.out'
    $oldDisable = $env:SPECREW_REFOCUS_DISABLE
    $env:SPECREW_REFOCUS_DISABLE = '1'
    try {
        $pLauncherKill = Start-Process -FilePath 'pwsh' `
            -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $launcherPath, '-Event', 'Stop', '-HostKind', 'codex', '-HostBinding', $codexEncoded) `
            -WorkingDirectory $proj -NoNewWindow -PassThru -Wait `
            -RedirectStandardInput $eventFile -RedirectStandardOutput $launcherKillOut -RedirectStandardError (Join-Path $proj 'launcher-kill.err')
    }
    finally {
        if ($null -eq $oldDisable) { Remove-Item Env:\SPECREW_REFOCUS_DISABLE -ErrorAction SilentlyContinue }
        else { $env:SPECREW_REFOCUS_DISABLE = $oldDisable }
    }
    Assert-True ($pLauncherKill.ExitCode -eq 0) 'codex launcher kill-switch exits 0'
    $launcherKillJson = (Get-Content -LiteralPath $launcherKillOut -Raw -ErrorAction SilentlyContinue) | ConvertFrom-Json -ErrorAction Stop
    Assert-True (-not ($launcherKillJson.PSObject.Properties.Name -contains 'decision')) 'codex launcher kill-switch emits valid no-op JSON'

    # User-level hooks can fire when no Specrew project is resolvable. Codex Stop is still decision-only there:
    # fail-open must be explicit no-op JSON.
    $outside = Join-Path $home2 'outside'
    New-Item -ItemType Directory -Path $outside -Force | Out-Null
    $outsideEvent = Join-Path $proj 'outside-event.json'
    Set-Content -LiteralPath $outsideEvent -Value (@{ cwd = $outside; workspace_roots = @($outside); session_id = 'outside' } | ConvertTo-Json -Compress) -Encoding UTF8 -NoNewline
    $outsideOut = Join-Path $proj 'launcher-outside.out'
    $outsideErr = Join-Path $proj 'launcher-outside.err'
    $oldClaudeProjectDir = $env:CLAUDE_PROJECT_DIR
    $oldCursorProjectDir = $env:CURSOR_PROJECT_DIR
    Remove-Item Env:\CLAUDE_PROJECT_DIR -ErrorAction SilentlyContinue
    Remove-Item Env:\CURSOR_PROJECT_DIR -ErrorAction SilentlyContinue
    try {
        $pOutside = Start-Process -FilePath 'pwsh' `
            -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $launcherPath, '-Event', 'Stop', '-HostKind', 'codex', '-HostBinding', $codexEncoded) `
            -WorkingDirectory $outside -NoNewWindow -PassThru -Wait `
            -RedirectStandardInput $outsideEvent -RedirectStandardOutput $outsideOut -RedirectStandardError $outsideErr
    }
    finally {
        if ($null -ne $oldClaudeProjectDir) { $env:CLAUDE_PROJECT_DIR = $oldClaudeProjectDir }
        if ($null -ne $oldCursorProjectDir) { $env:CURSOR_PROJECT_DIR = $oldCursorProjectDir }
    }
    Assert-True ($pOutside.ExitCode -eq 0) 'codex launcher exits 0 when no Specrew project is resolvable'
    $outsideJson = (Get-Content -LiteralPath $outsideOut -Raw -ErrorAction SilentlyContinue) | ConvertFrom-Json -ErrorAction Stop
    Assert-True (-not ($outsideJson.PSObject.Properties.Name -contains 'decision')) 'codex launcher no-project fail-open emits valid no-op JSON'

    if ($script:CaseFailures -gt 0) { throw ("FAIL: {0} case(s) of the visible-line and census part failed" -f $script:CaseFailures) }
    Write-Host "`n=== stopblock-deployed-binding.tests.ps1: all assertions passed ===" -ForegroundColor Green
}
finally {
    Remove-Item -LiteralPath $proj -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $home2 -Recurse -Force -ErrorAction SilentlyContinue
}
