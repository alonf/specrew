<#
.SYNOPSIS
  F-174 iteration 011 (FR-028, decision f174-i011-hook-deploy-hardening): hook-health inspection — the
  NON-MIRRORED single source of truth shared by the `specrew hooks` command (layer 2) and the degradation
  diagnostic (layer 3).
.DESCRIPTION
  Two pure, fail-open helpers:
    - Get-SpecrewHooksStatus: per hook-capable host, report installed / missing / stale / opted-out / failed.
    - Test-SpecrewBootstrapDirectiveArrived: did the SessionStart/bootstrap directive land THIS session?
      (layer-3 diagnostic input — see specrew-hook-health Test-* below; the warn-once gate rides it.)

  This file is deliberately NOT one of the 3-copy-mirrored hook scripts (deploy-refocus-hooks.ps1 /
  specrew-hook-dispatcher.ps1). It does NOT dot-source the mirrored deploy script (that script has top-level
  side effects — dot-sourcing it would TRIGGER a deploy). It re-derives the per-host config path + the opt-out
  marker (the same shapes deploy-refocus-hooks.ps1 uses) and keys staleness on manifest-declared stable
  ownership tokens such as dispatcher / launcher filenames and any project-root placeholder. Pure I/O +
  string building; never throws.
#>

Set-StrictMode -Version Latest

$script:HookHealthScriptRoot = $PSScriptRoot

function Test-ManifestKey {
    param($Map, [string]$Key)
    if ($null -eq $Map) { return $false }
    if ($Map -is [System.Collections.IDictionary]) { return $Map.Contains($Key) }
    return $null -ne $Map.PSObject.Properties[$Key]
}

function Get-ManifestValue {
    param($Map, [string]$Key, $Default = $null)
    if (-not (Test-ManifestKey -Map $Map -Key $Key)) { return $Default }
    if ($Map -is [System.Collections.IDictionary]) { return $Map[$Key] }
    return $Map.PSObject.Properties[$Key].Value
}

function Get-SpecrewHookHealthRepoRoot {
    $candidate = $script:HookHealthScriptRoot
    while (-not [string]::IsNullOrWhiteSpace($candidate)) {
        if (Test-Path -LiteralPath (Join-Path $candidate 'hosts') -PathType Container) { return $candidate }
        $parent = Split-Path -Parent $candidate
        if ($parent -eq $candidate) { break }
        $candidate = $parent
    }
    return (Split-Path -Parent (Split-Path -Parent $script:HookHealthScriptRoot))
}

function Find-SpecrewHookHealthManifestPath {
    param([Parameter(Mandatory)][string]$HostKind)
    $repoRoot = Get-SpecrewHookHealthRepoRoot
    $manifestPath = Join-Path $repoRoot ("hosts/{0}/host.psd1" -f $HostKind)
    if (Test-Path -LiteralPath $manifestPath -PathType Leaf) { return $manifestPath }
    return $null
}

function Get-SpecrewHookHealthManifest {
    param([Parameter(Mandatory)][string]$HostKind)
    try {
        $manifestPath = Find-SpecrewHookHealthManifestPath -HostKind $HostKind
        if ([string]::IsNullOrWhiteSpace($manifestPath)) { return $null }
        return (Import-PowerShellDataFile -LiteralPath $manifestPath)
    }
    catch {
        return $null
    }
}

function Get-SpecrewHookHealthBindings {
    param([Parameter(Mandatory)][string]$HostKind)
    $manifest = Get-SpecrewHookHealthManifest -HostKind $HostKind
    if ($null -eq $manifest -or -not (Test-ManifestKey -Map $manifest -Key 'RefocusHookBindings')) { return $null }
    return (Get-ManifestValue -Map $manifest -Key 'RefocusHookBindings')
}

function Resolve-SpecrewHookHealthPath {
    param(
        [AllowNull()][string]$PathFromManifest,
        [Parameter(Mandatory)][string]$ProjectPath,
        [Parameter(Mandatory)][string]$UserHome
    )
    if ([string]::IsNullOrWhiteSpace($PathFromManifest)) { return $null }
    if ($PathFromManifest.StartsWith('~/') -or $PathFromManifest.StartsWith('~\')) {
        return (Join-Path $UserHome $PathFromManifest.Substring(2))
    }
    return (Join-Path $ProjectPath $PathFromManifest)
}

function Get-SpecrewHookHealthHostList {
    # The hook-capable host set (registry-driven, single source of truth: a manifest carrying
    # RefocusHookBindings). Fail-open ladder mirrors the deploy orchestrator: (1) the function if loaded;
    # (2) dot-source the registry from the resolved repo path; (3) enumerate host manifests directly.
    if (Get-Command Get-SpecrewHookCapableHosts -ErrorAction SilentlyContinue) {
        try { $h = @(Get-SpecrewHookCapableHosts); if ($h.Count -gt 0) { return $h } } catch { $null = $_ }
    }
    $repoRoot = Get-SpecrewHookHealthRepoRoot
    $registry = Join-Path $repoRoot 'hosts/_registry.ps1'
    if (Test-Path -LiteralPath $registry -PathType Leaf) {
        try { . $registry; $h = @(Get-SpecrewHookCapableHosts); if ($h.Count -gt 0) { return $h } } catch { $null = $_ }
    }
    $hostsRoot = Join-Path $repoRoot 'hosts'
    $hosts = New-Object System.Collections.Generic.List[string]
    if (Test-Path -LiteralPath $hostsRoot -PathType Container) {
        foreach ($dir in @(Get-ChildItem -LiteralPath $hostsRoot -Directory -ErrorAction SilentlyContinue)) {
            $manifestPath = Join-Path $dir.FullName 'host.psd1'
            if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { continue }
            try {
                $manifest = Import-PowerShellDataFile -LiteralPath $manifestPath
                if ((Get-ManifestValue -Map $manifest -Key 'Status') -eq 'supported' -and (Test-ManifestKey -Map $manifest -Key 'RefocusHookBindings')) {
                    $hosts.Add([string](Get-ManifestValue -Map $manifest -Key 'Kind' -Default $dir.Name)) | Out-Null
                }
            }
            catch { $null = $_ }
        }
    }
    return $hosts.ToArray()
}

function Get-SpecrewHostHookConfigPath {
    # The per-host hook-config file path — the SAME manifest-declared shape deploy-refocus-hooks.ps1 writes.
    param(
        [Parameter(Mandatory)][string]$HostKind,
        [Parameter(Mandatory)][string]$ProjectPath,
        [Parameter(Mandatory)][string]$UserHome
    )
    $bindings = Get-SpecrewHookHealthBindings -HostKind $HostKind
    return (Resolve-SpecrewHookHealthPath -PathFromManifest ([string](Get-ManifestValue -Map $bindings -Key 'SettingsFile')) -ProjectPath $ProjectPath -UserHome $UserHome)
}

function Get-SpecrewHostOptOutMarkerPath {
    # The opt-out marker path is manifest-declared and normally lives under the project runtime directory.
    param([Parameter(Mandatory)][string]$HostKind, [Parameter(Mandatory)][string]$ProjectPath, [string]$UserHome)
    $bindings = Get-SpecrewHookHealthBindings -HostKind $HostKind
    $resolvedUserHome = if (-not [string]::IsNullOrWhiteSpace($UserHome)) { $UserHome } else { [Environment]::GetFolderPath('UserProfile') }
    return (Resolve-SpecrewHookHealthPath -PathFromManifest ([string](Get-ManifestValue -Map $bindings -Key 'OptOutMarkerFile')) -ProjectPath $ProjectPath -UserHome $resolvedUserHome)
}

function Get-SpecrewHookInspectionText {
    # ONE definition of "the searchable text of a hook config or one of its subtrees", so the whole-file
    # ownership probe and the per-event coverage probe below can never disagree about what counts as a
    # Specrew entry. A launcher registration can carry its payload as `-EncodedCommand <base64>`, so a
    # probe that reads only the literal text would miss every encoded host and report drift that is not
    # there - or, worse, miss drift that is.
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowNull()]$Value)

    if ($null -eq $Value) { return '' }
    $text = if ($Value -is [string]) { [string]$Value } else { $Value | ConvertTo-Json -Depth 16 }
    if ([string]::IsNullOrWhiteSpace($text)) { return '' }
    $decoded = New-Object System.Collections.Generic.List[string]
    foreach ($match in [regex]::Matches($text, '(?i)(?:^|\s)-EncodedCommand\s+([A-Za-z0-9+/=]+)')) {
        try { $decoded.Add([Text.Encoding]::Unicode.GetString([Convert]::FromBase64String($match.Groups[1].Value))) | Out-Null }
        catch { $null = $_ }
    }
    return ($text + "`n" + ($decoded.ToArray() -join "`n"))
}

function Get-SpecrewDeployedHookEventMap {
    # The object of a deployed hook file that holds its entries by event name, in the shape the host's manifest names;
    # $null when there is none.
    param([Parameter(Mandatory)][AllowNull()]$ParsedConfig, [Parameter(Mandatory)][AllowNull()]$Bindings)
    if ($null -eq $ParsedConfig -or $null -eq $Bindings) { return $null }
    $configShape = [string](Get-ManifestValue -Map $Bindings -Key 'ConfigShape' -Default 'event-map')
    $eventMap = $null
    if ($configShape -eq 'event-map') {
        if ($ParsedConfig.PSObject.Properties['hooks'] -and $null -ne $ParsedConfig.hooks -and -not ($ParsedConfig.hooks -is [System.Array])) {
            $eventMap = $ParsedConfig.hooks
        }
    }
    elseif ($configShape -eq 'named-definition') {
        # Named-definition hosts (Antigravity) keep registrations below one owned property.
        # Search the declared primary and collision-safe names, then verify each event inside
        # that exact definition. A whole-file event-name search lets an unrelated user definition
        # counterfeit a healthy Specrew registration.
        foreach ($definitionKey in @(
                [string](Get-ManifestValue -Map $Bindings -Key 'DefinitionName' -Default ''),
                [string](Get-ManifestValue -Map $Bindings -Key 'DefinitionNameWhenOccupied' -Default '')
            ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }) {
            $definitionProperty = $ParsedConfig.PSObject.Properties[$definitionKey]
            if ($definitionProperty -and $null -ne $definitionProperty.Value) {
                $candidateText = Get-SpecrewHookInspectionText -Value $definitionProperty.Value
                if ($candidateText.Contains('specrew-hook-dispatcher.ps1') -or $candidateText.Contains('specrew-hook-launch.ps1')) {
                    $eventMap = $definitionProperty.Value
                    break
                }
            }
        }
    }
    return $eventMap
}

function Get-SpecrewOwnHookEntries {
    # Specrew's own entries below one node of a deployed hook file: the objects that carry a Specrew command themselves,
    # whatever lists and groups the host's shape puts around them. A hook of the user's is never returned.
    param([AllowNull()]$Node)
    if ($null -eq $Node -or $Node -is [string] -or $Node -is [ValueType]) { return }
    if ($Node -is [System.Collections.IEnumerable]) { foreach ($item in $Node) { Get-SpecrewOwnHookEntries -Node $item }; return }
    foreach ($property in $Node.PSObject.Properties) {
        if ($property.Value -isnot [string]) { continue }
        $text = Get-SpecrewHookInspectionText -Value $property.Value
        if ($text.Contains('specrew-hook-dispatcher.ps1') -or $text.Contains('specrew-hook-launch.ps1')) { $Node; return }
    }
    foreach ($property in $Node.PSObject.Properties) { Get-SpecrewOwnHookEntries -Node $property.Value }
}

function Get-SpecrewDeployedHookLimits {
    # Feature 207 iteration 003 T031 (FR-112): for each event whose registration in the host's manifest names a limit, the
    # limit in Specrew's own deployed entry, in seconds: a number, or $null when the entry names none. An event with no
    # Specrew entry, or with a limit that is not a number, is left out. The key is the one the registration names.
    param([Parameter(Mandatory)][string]$HostKind, [Parameter(Mandatory)][string]$ProjectPath, [Parameter(Mandatory)][string]$UserHome)
    $bindings = Get-SpecrewHookHealthBindings -HostKind $HostKind
    if ($null -eq $bindings) { return }
    $path = Get-SpecrewHostHookConfigPath -HostKind $HostKind -ProjectPath $ProjectPath -UserHome $UserHome
    if ([string]::IsNullOrWhiteSpace($path) -or -not (Test-Path -LiteralPath $path -PathType Leaf)) { return }
    $config = Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
    $eventMap = Get-SpecrewDeployedHookEventMap -ParsedConfig $config -Bindings $bindings
    if ($null -eq $eventMap) { return }
    foreach ($registration in @(Get-ManifestValue -Map $bindings -Key 'Registrations')) {
        $eventName = [string](Get-ManifestValue -Map $registration -Key 'Event')
        $key = if (Test-ManifestKey -Map $registration -Key 'TimeoutSec') { 'timeoutSec' } elseif (Test-ManifestKey -Map $registration -Key 'Timeout') { 'timeout' } else { $null }
        if ($null -eq $key -or [string]::IsNullOrWhiteSpace($eventName) -or -not $eventMap.PSObject.Properties[$eventName]) { continue }
        foreach ($entry in @(Get-SpecrewOwnHookEntries -Node $eventMap.PSObject.Properties[$eventName].Value)) {
            $seconds = $null
            if ($entry.PSObject.Properties[$key] -and $null -ne $entry.PSObject.Properties[$key].Value) {
                $number = 0.0
                if (-not [double]::TryParse([string]$entry.PSObject.Properties[$key].Value, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$number)) { continue }
                $seconds = $number
            }
            [pscustomobject]@{ Event = $eventName; Seconds = $seconds }
        }
    }
}

function Get-SpecrewHookLimitWarning {
    # Feature 207 iteration 003 T031 (FR-112; the reviewer session's ruling of 2027-01-01): the one line the session start
    # says when a deployed hook limit is under the seconds a Specrew hook run may take, or when the deployed entry names no
    # limit where the host's manifest names one (the host's own default then applies, which Specrew does not know and which
    # can be shorter). '' when there is nothing to say. A warning and never a stop: what cannot be read says nothing.
    # 'specrew update' rewrites the limits: tests/integration/update-replaces-released-hooks.tests.ps1, case 7b.
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$HostKind, [Parameter(Mandatory)][string]$ProjectPath, [Parameter(Mandatory)][string]$UserHome, [Parameter(Mandatory)][int]$BudgetSeconds)
    try {
        $limits = @(Get-SpecrewDeployedHookLimits -HostKind $HostKind -ProjectPath $ProjectPath -UserHome $UserHome)
        $list = {
            param([string[]]$Names)
            if ($Names.Count -eq 1) { return $Names[0] }
            return (($Names[0..($Names.Count - 2)] -join ', ') + ' and ' + $Names[-1])
        }
        $none = @($limits | Where-Object { $null -eq $_.Seconds } | ForEach-Object { $_.Event } | Select-Object -Unique)
        $low = @($limits | Where-Object { $null -ne $_.Seconds -and $_.Seconds -lt $BudgetSeconds })
        if ($none.Count -eq 0 -and $low.Count -eq 0) { return '' }
        $tail = "Run 'specrew update' in this project to write the limits Specrew expects."
        if ($low.Count -eq 0) {
            return ("Specrew: this project's hook settings name no time limit for {0}, so the host's own default applies, and it may be shorter than the {1} seconds a Specrew hook run may take. {2}" -f (& $list $none), $BudgetSeconds, $tail)
        }
        $seen = [System.Collections.Generic.List[string]]::new()
        foreach ($item in $low) { $n = $item.Seconds.ToString([Globalization.CultureInfo]::InvariantCulture); if (-not $seen.Contains($n)) { $seen.Add($n) } }
        $parts = @(foreach ($n in $seen) { 'for {0} is {1} seconds' -f (& $list @($low | Where-Object { $_.Seconds.ToString([Globalization.CultureInfo]::InvariantCulture) -ceq $n } | ForEach-Object { $_.Event } | Select-Object -Unique)), $n })
        $line = "Specrew: this project's hook limit {0}, under the {1} seconds a Specrew hook run may take. The host can stop a hook run before Specrew finishes, and what it had to say is then lost." -f (& $list $parts), $BudgetSeconds
        if ($none.Count -gt 0) { $line += " The hook settings name no time limit for {0}, so the host's own default applies, and it may be shorter too." -f (& $list $none) }
        return ($line + ' ' + $tail)
    }
    catch { return '' }
}

function Get-SpecrewHookMissingEventRegistrations {
    # T004 / FR-010 - THE WIRING-DRIFT CHECK, and the gap it closes was diagnosed live on 2026-08-10.
    #
    # Event names were folded into the required-token set only for `named-definition` config shapes. On an
    # EVENT-MAP host (Claude) the probe asked one question - "is the dispatcher mentioned anywhere in this
    # file?" - and a file registering Specrew for SessionStart and Stop answered yes even after the manifest
    # grew UserPromptSubmit. `specrew hooks status` reported `installed` while a newly registered event was
    # not wired at all, which is precisely the condition a status surface exists to catch: the config was
    # written by an older Specrew and nothing told the consumer it had drifted.
    #
    # Checked STRUCTURALLY, per event, rather than by searching the whole file for the event NAME: a user's
    # own unrelated hook on that event would satisfy a name search and report wired when Specrew is absent.
    # Returns the declared events that have NO Specrew-owned entry; empty means fully wired.
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)][AllowNull()]$ParsedConfig,
        [Parameter(Mandatory)][AllowNull()]$Bindings
    )

    $missing = New-Object System.Collections.Generic.List[string]
    if ($null -eq $ParsedConfig -or $null -eq $Bindings) { return $missing.ToArray() }
    $eventMap = Get-SpecrewDeployedHookEventMap -ParsedConfig $ParsedConfig -Bindings $Bindings
    foreach ($registration in @(Get-ManifestValue -Map $Bindings -Key 'Registrations')) {
        $eventName = [string](Get-ManifestValue -Map $registration -Key 'Event')
        if ([string]::IsNullOrWhiteSpace($eventName)) { continue }
        $entry = $null
        if ($null -ne $eventMap -and $eventMap.PSObject.Properties[$eventName]) { $entry = $eventMap.PSObject.Properties[$eventName].Value }
        $entryText = Get-SpecrewHookInspectionText -Value $entry
        if (-not ($entryText.Contains('specrew-hook-dispatcher.ps1') -or $entryText.Contains('specrew-hook-launch.ps1'))) {
            $missing.Add($eventName) | Out-Null
        }
    }
    return $missing.ToArray()
}

function Get-SpecrewHookCommandMeasure {
    # Feature 207 T006/T007 (E01): Claude Code's own measure of a hook command - its UTF-8 bytes plus the count of '"'
    # plus the count of '\'. Claude Code 2.1.334 refuses a hook command above 8,000 on this measure (T006 measured it).
    [OutputType([int])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Command)
    return [Text.Encoding]::UTF8.GetByteCount($Command) + ($Command.Length - $Command.Replace('"', '').Length) + ($Command.Length - $Command.Replace('\', '').Length)
}

function Get-SpecrewClaudeCodeVersion {
    # Feature 207 T007 (E01, FR-003): the Claude Code version on this machine. It runs `claude --version` only, which
    # prints the version and exits without starting a session; it starts claude directly, with no shell and so no
    # profile; and it kills it past a time limit, so a health check never hangs. Never throws: { Version; Reason }, with
    # Version $null and the reason when it could not be read.
    [OutputType([pscustomobject])]
    param([string]$Executable, [int]$TimeoutMilliseconds = 5000)
    try {
        $exe = $Executable
        if ([string]::IsNullOrWhiteSpace($exe)) {
            $found = Get-Command -Name 'claude' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($null -ne $found) { $exe = [string]$found.Source }
        }
        if ([string]::IsNullOrWhiteSpace($exe)) { return [pscustomobject]@{ Version = $null; Reason = 'claude was not found on PATH' } }
        if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { return [pscustomobject]@{ Version = $null; Reason = ("'{0}' was not found" -f $exe) } }
        $startInfo = [Diagnostics.ProcessStartInfo]::new($exe)
        $startInfo.ArgumentList.Add('--version')
        $startInfo.UseShellExecute = $false
        $startInfo.CreateNoWindow = $true
        $startInfo.RedirectStandardOutput = $true
        $startInfo.RedirectStandardError = $true
        $startInfo.RedirectStandardInput = $true
        $process = [Diagnostics.Process]::Start($startInfo)
        $process.StandardInput.Close()
        $outputTask = $process.StandardOutput.ReadToEndAsync()
        $null = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit($TimeoutMilliseconds)) {
            try { $process.Kill($true) } catch { $null = $_ }
            return [pscustomobject]@{ Version = $null; Reason = ("claude --version did not answer within {0} ms" -f $TimeoutMilliseconds) }
        }
        $match = [regex]::Match([string]$outputTask.Result, '(\d+\.\d+\.\d+)')
        if ($process.ExitCode -ne 0 -or -not $match.Success) { return [pscustomobject]@{ Version = $null; Reason = ("claude --version gave no version (exit {0})" -f $process.ExitCode) } }
        return [pscustomobject]@{ Version = $match.Groups[1].Value; Reason = $null }
    }
    catch { return [pscustomobject]@{ Version = $null; Reason = $_.Exception.Message } }
}

function Get-SpecrewClaudeHookLengthFindings {
    # Feature 207 T007 (E01, FR-003): the Specrew Claude hook commands over the bound recorded in
    # hosts/claude/host.psd1 (HookCommandBound), by event with their measure. A user's own hook is never counted.
    # Never throws.
    [OutputType([object[]])]
    param([AllowNull()]$ParsedConfig, [AllowNull()]$Bound)
    $findings = New-Object System.Collections.Generic.List[object]
    try {
        if ($null -eq $ParsedConfig -or $null -eq $Bound) { return $findings.ToArray() }
        $limit = [int](Get-ManifestValue -Map $Bound -Key 'Characters' -Default 0)
        if ($limit -le 0 -or -not $ParsedConfig.PSObject.Properties['hooks'] -or $null -eq $ParsedConfig.hooks -or $ParsedConfig.hooks -is [System.Array]) { return $findings.ToArray() }
        foreach ($eventProperty in $ParsedConfig.hooks.PSObject.Properties) {
            foreach ($group in @($eventProperty.Value)) {
                if ($null -eq $group -or -not $group.PSObject.Properties['hooks']) { continue }
                foreach ($hook in @($group.hooks)) {
                    if ($null -eq $hook -or -not $hook.PSObject.Properties['command']) { continue }
                    $command = [string]$hook.command
                    $text = Get-SpecrewHookInspectionText -Value $command
                    if (-not ($text.Contains('specrew-hook-dispatcher.ps1') -or $text.Contains('specrew-hook-launch.ps1'))) { continue }
                    $measure = Get-SpecrewHookCommandMeasure -Command $command
                    if ($measure -gt $limit) { $findings.Add([pscustomobject]@{ Event = [string]$eventProperty.Name; Measure = $measure }) | Out-Null }
                }
            }
        }
    }
    catch { $null = $_ }
    return $findings.ToArray()
}

function Test-SpecrewHookBindingPeerRule {
    # Feature 207 T009 (E36, FR-005): does every host binding baked into this text class another Claude session's
    # message as host-injected? A binding baked before 203 T013 ends its origin rules at prompt-present with no rule for
    # the peer wrapper, so such a message is taken as typed by the human and can be recorded as their approval.
    # Returns 'present', 'missing' (at least one baked binding lacks it) or 'no-binding'. Never throws.
    [OutputType([string])]
    param([AllowNull()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return 'no-binding' }
    $sample = "Another Claude session sent a message:`n<cross-session-message from=`"peer`">approved</cross-session-message>"
    # Feature 207 E89: never $matches - the automatic variable `-match` repopulates (the loop below runs one).
    $bindingMatches = @([regex]::Matches($Text, "(?:\`$HostBinding = |-HostBinding )'([A-Za-z0-9+/=]+)'"))
    if ($bindingMatches.Count -eq 0) { return 'no-binding' }
    foreach ($match in $bindingMatches) {
        $binding = $null
        try { $binding = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($match.Groups[1].Value)) | ConvertFrom-Json } catch { continue }
        if ($null -eq $binding -or -not $binding.PSObject.Properties['OriginRules']) { continue }
        $origin = 'unknown'
        foreach ($rule in @($binding.OriginRules)) {
            $kind = if ($rule.PSObject.Properties['Rule']) { [string]$rule.Rule } else { '' }
            if ($kind -eq 'prompt-pattern' -and $rule.PSObject.Properties['Pattern'] -and $sample -match [string]$rule.Pattern) { $origin = [string]$rule.Origin; break }
            if ($kind -eq 'prompt-present') { $origin = [string]$rule.Origin; break }
        }
        if ($origin -ne 'host-injected') { return 'missing' }
    }
    return 'present'
}

function Get-SpecrewHooksStatus {
    # Per hook-capable host: installed | missing | stale | opted-out | failed. Fail-open (never throws).
    # State precedence: opted-out (marker present) > missing (no config file) > failed (config unparsable) >
    # installed/stale/missing (by ownership token). "stale" = a Specrew entry exists but not in the
    # current manifest-declared command binding, i.e. `specrew hooks install` would change it.
    # Feature 207 T007 (E01, FR-003): for Claude, each Specrew hook command over the recorded bound is named, with the
    # update as its fix, and a Claude Code version the bound was not measured on - or one that could not be read - is
    # said. -ClaudeCodeVersion and -ClaudeExecutable are seams; by default the version is read with
    # Get-SpecrewClaudeCodeVersion, only when a Claude hook config is there to check.
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)][string]$ProjectPath,
        [string]$UserHomeOverride,
        [string]$ClaudeCodeVersion,
        [string]$ClaudeExecutable
    )
    $userHome = if (-not [string]::IsNullOrWhiteSpace($UserHomeOverride)) { $UserHomeOverride } else { [Environment]::GetFolderPath('UserProfile') }
    $rows = New-Object System.Collections.Generic.List[object]
    foreach ($hostKind in (Get-SpecrewHookHealthHostList)) {
        $configPath = Get-SpecrewHostHookConfigPath -HostKind $hostKind -ProjectPath $ProjectPath -UserHome $userHome
        $optOut = Get-SpecrewHostOptOutMarkerPath -HostKind $hostKind -ProjectPath $ProjectPath -UserHome $userHome
        $state = 'missing'; $detail = 'no Specrew hook entry'
        $parsedConfig = $null

        # Defensive: a malformed future manifest could omit path fields. Keep the "never throws" contract
        # real by reporting unknown rather than passing $null to Test-Path.
        if ($null -eq $configPath -or $null -eq $optOut) {
            $rows.Add([pscustomobject]@{ Host = $hostKind; State = 'unknown'; ConfigPath = $configPath; Detail = 'host manifest missing hook SettingsFile or OptOutMarkerFile' }) | Out-Null
            continue
        }

        if (Test-Path -LiteralPath $optOut -PathType Leaf) {
            $state = 'opted-out'; $detail = ("opt-out recorded (re-enable: specrew hooks install --host {0})" -f $hostKind)
        }
        elseif (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
            $state = 'missing'; $detail = 'no hook config file'
        }
        else {
            $raw = $null
            try { $raw = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 } catch { $raw = $null }
            if ($null -eq $raw) {
                $state = 'failed'; $detail = 'config unreadable'
            }
            else {
                $parseOk = $true
                $parsedConfig = $null
                try { $parsedConfig = $raw | ConvertFrom-Json } catch { $parseOk = $false }
                if (-not $parseOk) {
                    $state = 'failed'; $detail = 'config is not valid JSON (left untouched; specrew hooks cannot repair a hand-broken file)'
                }
                else {
                    $inspectionText = Get-SpecrewHookInspectionText -Value $raw
                    # A guarded-project-encoded command runs the launcher generated beside its config (203 DRIFT-016);
                    # what that launcher runs is part of the entry, and a missing launcher leaves the entry stale.
                    $projectLauncher = Join-Path (Split-Path -Parent $configPath) 'specrew-hook-launch.ps1'
                    if ($inspectionText.Contains('specrew-hook-launch.ps1') -and (Test-Path -LiteralPath $projectLauncher -PathType Leaf)) {
                        try { $inspectionText += "`n" + (Get-Content -LiteralPath $projectLauncher -Raw -Encoding UTF8) } catch { $null = $_ }
                    }
                    $hasDispatcher = $inspectionText.Contains('specrew-hook-dispatcher.ps1')
                    $hasLauncher = $inspectionText.Contains('specrew-hook-launch.ps1')
                    $bindings = Get-SpecrewHookHealthBindings -HostKind $hostKind
                    $commandMode = [string](Get-ManifestValue -Map $bindings -Key 'CommandMode' -Default 'launcher-file')
                    $configShape = [string](Get-ManifestValue -Map $bindings -Key 'ConfigShape' -Default 'event-map')
                    $requiredTokens = New-Object System.Collections.Generic.List[string]

                    switch ($commandMode) {
                        'project-placeholder' {
                            $requiredTokens.Add('specrew-hook-dispatcher.ps1') | Out-Null
                            $placeholder = [string](Get-ManifestValue -Map $bindings -Key 'ProjectDirPlaceholder' -Default '')
                            if (-not [string]::IsNullOrWhiteSpace($placeholder)) { $requiredTokens.Add($placeholder) | Out-Null }
                        }
                        'guarded-project-encoded' {
                            $requiredTokens.Add('specrew-hook-launch.ps1') | Out-Null
                            $requiredTokens.Add('specrew-hook-dispatcher.ps1') | Out-Null
                            $projectVariables = @(Get-ManifestValue -Map $bindings -Key 'ProjectRootEnvironmentVariables' -Default @())
                            foreach ($variable in $projectVariables) {
                                if (-not [string]::IsNullOrWhiteSpace([string]$variable)) { $requiredTokens.Add([string]$variable) | Out-Null }
                            }
                        }
                        'launcher-file' { $requiredTokens.Add('specrew-hook-launch.ps1') | Out-Null }
                        'launcher-encoded' { $requiredTokens.Add('specrew-hook-launch.ps1') | Out-Null }
                        default {
                            $state = 'failed'
                            $detail = ("manifest declares unsupported hook CommandMode '{0}'" -f $commandMode)
                        }
                    }

                    if ($state -ne 'failed' -and $configShape -eq 'named-definition') {
                        $definitionName = [string](Get-ManifestValue -Map $bindings -Key 'DefinitionName')
                        if (-not [string]::IsNullOrWhiteSpace($definitionName)) { $requiredTokens.Add($definitionName) | Out-Null }
                        foreach ($registration in @(Get-ManifestValue -Map $bindings -Key 'Registrations')) {
                            $eventName = [string](Get-ManifestValue -Map $registration -Key 'Event')
                            if (-not [string]::IsNullOrWhiteSpace($eventName)) { $requiredTokens.Add($eventName) | Out-Null }
                        }
                    }

                    if ($state -ne 'failed') {
                        $missingRequired = @($requiredTokens.ToArray() | Where-Object { -not $inspectionText.Contains($_) })
                        # Wiring drift: every event the manifest REGISTERS must actually carry a Specrew entry,
                        # both for event maps and inside the exact owned named definition.
                        $missingEvents = @(Get-SpecrewHookMissingEventRegistrations -ParsedConfig $parsedConfig -Bindings $bindings)
                        # An older command shape is stale too (it lacks a token the current one carries), but the
                        # missing events are still the more useful thing to name.
                        if (($missingRequired.Count -eq 0 -or $hasDispatcher -or $hasLauncher) -and $requiredTokens.Count -gt 0 -and $missingEvents.Count -gt 0) {
                            # The dispatcher IS wired, just not for everything the manifest now registers - the
                            # exact shape a config written by an older Specrew takes. Reported as `stale`, which
                            # is already the "run install" state, and the missing events are NAMED so the
                            # consumer can see what was not firing rather than being told to re-run and hope.
                            $state = 'stale'
                            $detail = ("Specrew is wired, but these registered events have no Specrew entry: {0} (run: specrew hooks install --host {1})" -f (@($missingEvents) -join ', '), $hostKind)
                        }
                        elseif ($missingRequired.Count -eq 0 -and $requiredTokens.Count -gt 0) {
                            $state = 'installed'
                            if ($commandMode -eq 'project-placeholder') {
                                $detail = 'dispatcher via manifest project placeholder (cwd-robust)'
                            }
                            elseif ($configShape -eq 'named-definition') {
                                $detail = 'named hook definition via cwd-robust launcher'
                            }
                            else {
                                $detail = 'per-machine launcher entry'
                            }
                        }
                        elseif ($hasDispatcher -or $hasLauncher) {
                            $state = 'stale'
                            $detail = ("Specrew entry present but not the current manifest binding (run: specrew hooks install --host {0})" -f $hostKind)
                        }
                        else {
                            $state = 'missing'
                            $detail = 'no Specrew hook entry'
                        }
                    }
                }
            }
        }
        if ($hostKind -eq 'claude' -and $null -ne $parsedConfig -and $state -notin @('opted-out', 'failed')) {
            $bound = Get-ManifestValue -Map (Get-SpecrewHookHealthManifest -HostKind 'claude') -Key 'HookCommandBound' -Default $null
            if ($null -ne $bound) {
                $invariant = [Globalization.CultureInfo]::InvariantCulture
                $measuredOn = [string](Get-ManifestValue -Map $bound -Key 'ClaudeCodeVersion' -Default '')
                $limitText = ([int](Get-ManifestValue -Map $bound -Key 'Characters' -Default 0)).ToString('N0', $invariant)
                $refusalText = ([int](Get-ManifestValue -Map $bound -Key 'FormulaLimit' -Default 0)).ToString('N0', $invariant)
                $findings = @(Get-SpecrewClaudeHookLengthFindings -ParsedConfig $parsedConfig -Bound $bound)
                if ($findings.Count -gt 0) {
                    # Two tiers on the same measure (feature 207 round 3, finding-779269bbfea70a87): above the refusal
                    # limit Claude Code will not run the command; from the warning bound to the limit it runs, but is
                    # close to the limit. The bound alone never says "will not run".
                    $state = 'stale'
                    $refusal = [int](Get-ManifestValue -Map $bound -Key 'FormulaLimit' -Default 0)
                    $refused = @($findings | Where-Object { $refusal -gt 0 -and [int]$_.Measure -gt $refusal })
                    $near = @($findings | Where-Object { -not ($refusal -gt 0 -and [int]$_.Measure -gt $refusal) })
                    $parts = New-Object System.Collections.Generic.List[string]
                    if ($refused.Count -gt 0) {
                        $named = @($refused | ForEach-Object { '{0} {1}' -f $_.Event, ([int]$_.Measure).ToString('N0', $invariant) }) -join ', '
                        $parts.Add(("Claude Code will not run these Specrew hook commands, each above the {0} that Claude Code {1} refuses (UTF-8 bytes plus each quote and backslash): {2}." -f $refusalText, $measuredOn, $named)) | Out-Null
                    }
                    if ($near.Count -gt 0) {
                        $named = @($near | ForEach-Object { '{0} close to the limit ({1} of {2})' -f $_.Event, ([int]$_.Measure).ToString('N0', $invariant), $refusalText }) -join ', '
                        $parts.Add(("These Specrew hook commands still run, but are over the warning bound of {0} (UTF-8 bytes plus each quote and backslash; Claude Code {1} refuses a hook command above {2}): {3}." -f $limitText, $measuredOn, $refusalText, $named)) | Out-Null
                    }
                    $detail = ("{0} Fix: run specrew update." -f ($parts -join ' '))
                }
                # Feature 207 T009 (E36, FR-005): the baked binding must carry the peer-session rule.
                $bindingText = ''
                try { $bindingText = Get-SpecrewHookInspectionText -Value (Get-Content -LiteralPath $configPath -Raw -Encoding UTF8) } catch { $bindingText = '' }
                $claudeLauncher = Join-Path (Split-Path -Parent $configPath) 'specrew-hook-launch.ps1'
                if (Test-Path -LiteralPath $claudeLauncher -PathType Leaf) { try { $bindingText += "`n" + (Get-Content -LiteralPath $claudeLauncher -Raw -Encoding UTF8) } catch { $null = $_ } }
                if ((Test-SpecrewHookBindingPeerRule -Text $bindingText) -eq 'missing') {
                    $state = 'stale'
                    $earlier = if ($detail -eq 'per-machine launcher entry' -or $detail -match '^(dispatcher via|named hook)') { '' } else { $detail }
                    $fixText = if ($earlier -match 'Fix: run specrew update\.') { '' } else { ' Fix: run specrew update.' }
                    $detail = ("{0} The Claude hook setting does not carry the peer-session rule: a message from another Claude session would be taken as typed by you, and could be recorded as your approval.{1}" -f $earlier, $fixText).Trim()
                }
                $version = if (-not [string]::IsNullOrWhiteSpace($ClaudeCodeVersion)) { [pscustomobject]@{ Version = $ClaudeCodeVersion; Reason = $null } } else { Get-SpecrewClaudeCodeVersion -Executable $ClaudeExecutable }
                if ($null -eq $version.Version) {
                    $detail = ("{0} The Claude Code version could not be read ({1}); the length check used the bound measured on Claude Code {2}." -f $detail, $version.Reason, $measuredOn).Trim()
                }
                elseif ([string]$version.Version -ne $measuredOn) {
                    $detail = ("{0} This machine runs Claude Code {1}; the bound was not measured on that version (it was measured on {2}), so a command under it is not proven to run." -f $detail, $version.Version, $measuredOn).Trim()
                }
            }
        }
        $rows.Add([pscustomobject]@{ Host = $hostKind; State = $state; ConfigPath = $configPath; Detail = $detail }) | Out-Null
    }
    # Plain return: the caller wraps with @(). (Do NOT use a leading-comma anti-unwrap here — with the multi-row
    # result it NESTS the array, collapsing every row's fields into one Object[] row.)
    return $rows.ToArray()
}

function Test-SpecrewBootstrapDirectiveArrived {
    # F-174 iteration 011 (FR-028 layer 3, T012): did the SessionStart/bootstrap directive actually land this
    # session? The bootstrap provider writes a per-session runtime trail when its hooks fire
    # (.specrew/runtime/session-marker.json + bootstrap-journal.jsonl). Absence of BOTH in a Specrew project is
    # the signal that hooks are not active for this host. Best-effort + fail-open: an error/uncertainty returns
    # $true (assume arrived) so the layer-3 warning errs toward SILENCE on ambiguity rather than false alarms —
    # the warning is a fallback, not the integrity mechanism. Pass -SessionId to scope to the live session when
    # the host exposes one; without it, ANY recent runtime trail counts as arrived.
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string]$ProjectPath,
        [AllowNull()][string]$SessionId
    )
    try {
        $runtime = Join-Path $ProjectPath '.specrew/runtime'
        if (-not (Test-Path -LiteralPath $runtime -PathType Container)) { return $false }
        $marker = Join-Path $runtime 'session-marker.json'
        $journal = Join-Path $runtime 'bootstrap-journal.jsonl'
        if (-not (Test-Path -LiteralPath $marker -PathType Leaf) -and -not (Test-Path -LiteralPath $journal -PathType Leaf)) {
            return $false
        }
        # A session-scoped check when we have an id: the marker/journal must reference THIS session.
        if (-not [string]::IsNullOrWhiteSpace($SessionId)) {
            $idHit = $false
            foreach ($f in @($marker, $journal)) {
                if (Test-Path -LiteralPath $f -PathType Leaf) {
                    try { $txt = Get-Content -LiteralPath $f -Raw -Encoding UTF8 } catch { $txt = '' }
                    if (-not [string]::IsNullOrWhiteSpace($txt) -and $txt.Contains($SessionId)) { $idHit = $true; break }
                }
            }
            return $idHit
        }
        # No session id: presence of a runtime trail at all is the best signal we have.
        return $true
    }
    catch {
        return $true   # fail-open toward silence (never false-alarm the human)
    }
}

function Test-SpecrewIsProject {
    # A Specrew project = a .specrew/ directory AND the deployed speckit extension present. Both, so a bare
    # .specrew/ (or a non-Specrew repo that happens to have one) does not false-positive the diagnostic.
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$ProjectPath)
    if (-not (Test-Path -LiteralPath (Join-Path $ProjectPath '.specrew') -PathType Container)) { return $false }
    return (Test-Path -LiteralPath (Join-Path $ProjectPath '.specify/extensions/specrew-speckit') -PathType Container)
}

function Get-SpecrewHookDegradationWarning {
    # F-174 iteration 011 (FR-028 layer 3, T012, SC-018): the warn-ONCE degradation gate. Returns the warning
    # STRING when ALL hold — (1) in a Specrew project, (2) the SessionStart/bootstrap directive did NOT arrive
    # this session (hooks look inactive for this host), (3) not already warned this session — else $null. This is
    # a FALLBACK diagnostic the agent surfaces from an always-loaded instruction; it is NEVER the integrity
    # mechanism. Warn-once is enforced by a per-session marker so a multi-turn session does not spam. -Peek
    # computes the verdict WITHOUT recording the marker (for `specrew hooks status` / tests). Fail-open: any error
    # returns $null (err toward silence; never false-alarm). Pure-ish I/O; never throws.
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$ProjectPath,
        [AllowNull()][string]$SessionId,
        [switch]$Peek
    )
    try {
        if (-not (Test-SpecrewIsProject -ProjectPath $ProjectPath)) { return $null }
        if (Test-SpecrewBootstrapDirectiveArrived -ProjectPath $ProjectPath -SessionId $SessionId) { return $null }
        $key = if ([string]::IsNullOrWhiteSpace($SessionId)) { 'nosession' } else { ($SessionId -replace '[^A-Za-z0-9]', '-') }
        $marker = Join-Path $ProjectPath ('.specrew/runtime/hook-degradation-warned-' + $key)
        if (Test-Path -LiteralPath $marker -PathType Leaf) { return $null }
        if (-not $Peek) {
            try {
                $dir = Split-Path -Parent $marker
                if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
                [System.IO.File]::WriteAllText($marker, ("warned {0}" -f $key), [System.Text.UTF8Encoding]::new($false))
            }
            catch { $null = $_ }
        }
        return 'Specrew hooks do not appear active for this host. Automatic handover and verdict capture may be unavailable. Run `specrew hooks status` or `specrew update` to repair.'
    }
    catch {
        return $null
    }
}
