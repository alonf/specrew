# Feature 171 T010: merge-aware hook deployment tests (FR-014; SC-006, SC-009).
# Drives the REAL deploy script against scratch settings files: creation, user-entry
# preservation (incl. mixed groups), idempotence, removal, opt-out memory, and the
# dormant-PreToolUse invariant.
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:Failures = 0
function Write-Pass { param([string]$Message) Write-Host "PASS: $Message" -ForegroundColor Green }
function Write-Fail { param([string]$Message) Write-Host "FAIL: $Message" -ForegroundColor Red; $script:Failures++ }
function Assert-True { param([bool]$Condition, [string]$Message) if ($Condition) { Write-Pass $Message } else { Write-Fail $Message } }

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$deployScript = Join-Path $repoRoot 'scripts\internal\deploy-refocus-hooks.ps1'
$scratchRoot = Join-Path $repoRoot '.scratch\refocus-deploy'
$projectRoot = Join-Path $scratchRoot 'project'
$settingsPath = Join-Path $projectRoot '.claude\settings.local.json'
$projectLauncherPath = Join-Path $projectRoot '.claude\specrew-hook-launch.ps1'

function New-ScratchProject {
    if (Test-Path -LiteralPath $scratchRoot) { Remove-Item -LiteralPath $scratchRoot -Recurse -Force }
    New-Item -ItemType Directory -Path (Join-Path $projectRoot '.specrew') -Force | Out-Null
}

# Feature 207 E112: THIS SUITE RUNS THE REAL DEPLOYER, AND THE DEPLOYER WRITES UNDER THE HOME IT RESOLVES: -UserHomeOverride,
# else SPECREW_USER_HOME_OVERRIDE, else the real profile (GetFolderPath, which ignores USERPROFILE). The claude calls passed
# neither, so on a machine they resolved the real profile; today's claude manifest writes nothing there, but a manifest
# change would have. Every deployer call goes through this guard, which stops the suite before the deployer runs if the
# home it would resolve is the real profile. The real profile is read once, here, before anything can change it.
. (Join-Path $repoRoot 'scripts/internal/continuous-co-review/path-identity.ps1')
$script:RealProfile = [Environment]::GetFolderPath('UserProfile')
# ONE PRIVATE HOME FOR THE WHOLE SUITE, every deployer call and every hook it runs: the deployer's own seam
# (SPECREW_USER_HOME_OVERRIDE) and HOME/USERPROFILE for everything else. Restored, and the home removed, before the suite exits.
$script:PriorHomeEnv = @{ HOME = $env:HOME; USERPROFILE = $env:USERPROFILE; SPECREW_USER_HOME_OVERRIDE = $env:SPECREW_USER_HOME_OVERRIDE }
$script:PrivateHome = Join-Path ([IO.Path]::GetTempPath()) ('refocus-deploy-home-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
New-Item -ItemType Directory -Path $script:PrivateHome -Force | Out-Null
$env:SPECREW_USER_HOME_OVERRIDE = $script:PrivateHome; $env:HOME = $script:PrivateHome; $env:USERPROFILE = $script:PrivateHome
function Restore-SuiteHome {
    foreach ($name in @($script:PriorHomeEnv.Keys)) {
        $value = $script:PriorHomeEnv[$name]
        if ($null -eq $value) { Remove-Item -LiteralPath ('Env:\' + $name) -ErrorAction SilentlyContinue } else { Set-Item -LiteralPath ('Env:\' + $name) -Value $value }
    }
    if (Test-Path -LiteralPath $script:PrivateHome) { Remove-Item -LiteralPath $script:PrivateHome -Recurse -Force -ErrorAction SilentlyContinue }
}
function Assert-DeployHomeIsPrivate {
    param([string[]]$DeployArgs = @())
    $override = ''
    for ($i = 0; $i -lt $DeployArgs.Count - 1; $i++) { if ($DeployArgs[$i] -ceq '-UserHomeOverride') { $override = [string]$DeployArgs[$i + 1] } }
    if ([string]::IsNullOrWhiteSpace($override)) { $override = [string]$env:SPECREW_USER_HOME_OVERRIDE }
    $resolved = if ([string]::IsNullOrWhiteSpace($override)) { $script:RealProfile } else { $override }
    $comparison = Get-ContinuousCoReviewPathComparison -Path $script:RealProfile -WhenUndetermined 'same'
    $real = [IO.Path]::GetFullPath($script:RealProfile).TrimEnd('\', '/')
    $mine = [IO.Path]::GetFullPath($resolved).TrimEnd('\', '/')
    if ([string]::Equals($real, $mine, $comparison)) {
        Write-Fail ("hermetic home: the deployer would resolve the real user profile '{0}'; the suite stops before running it" -f $real)
        Write-Host "refocus-deploy tests: $script:Failures failure(s)" -ForegroundColor Red
        Restore-SuiteHome
        exit 1
    }
}

function Invoke-Deploy {
    param([string[]]$DeployArgs = @())
    Assert-DeployHomeIsPrivate -DeployArgs $DeployArgs
    return @(& pwsh -NoProfile -ExecutionPolicy Bypass -File $deployScript -ProjectPath $projectRoot @DeployArgs 2>&1 | ForEach-Object { [string]$_ })
}

function Decode-EncodedPwshCommand {
    param([string]$Command)
    $match = [regex]::Match($Command, '(?i)(?:^|\s)-EncodedCommand\s+([A-Za-z0-9+/=]+)')
    if (-not $match.Success) { return '' }
    $decoded = [Text.Encoding]::Unicode.GetString([Convert]::FromBase64String($match.Groups[1].Value))
    # Claude's command runs the launcher generated beside its settings (203 DRIFT-016); what it runs is part of it.
    if ($decoded.Contains('.claude/specrew-hook-launch.ps1') -and (Test-Path -LiteralPath $projectLauncherPath -PathType Leaf)) {
        $decoded += "`n" + (Get-Content -LiteralPath $projectLauncherPath -Raw)
    }
    return $decoded
}

function Test-CommandTargetsSpecrewDispatcher {
    param([AllowNull()][string]$Command)
    if ([string]::IsNullOrWhiteSpace($Command)) { return $false }
    if ($Command.Contains('specrew-hook-dispatcher.ps1')) { return $true }
    return (Decode-EncodedPwshCommand -Command $Command).Contains('specrew-hook-dispatcher.ps1')
}

# --- 1. Fresh project: settings created with our entries, PreToolUse absent -------
New-ScratchProject
$out = Invoke-Deploy
Assert-True (Test-Path -LiteralPath $settingsPath -PathType Leaf) 'settings.local.json created when absent'
$settings = Get-Content -LiteralPath $settingsPath -Raw | ConvertFrom-Json
Assert-True ($null -ne $settings.hooks.SessionStart) 'SessionStart registered'
Assert-True ($null -ne $settings.hooks.UserPromptSubmit) 'Claude UserPromptSubmit registered as the genuine per-turn baseline event'
$claudePromptCommand = [string]$settings.hooks.UserPromptSubmit[0].hooks[0].command
$claudePromptDecoded = Decode-EncodedPwshCommand -Command $claudePromptCommand
Assert-True ($claudePromptCommand.Contains('-EncodedCommand') -and $claudePromptDecoded.Contains("GetEnvironmentVariable('CLAUDE_PROJECT_DIR')") -and $claudePromptDecoded.Contains("-Event 'UserPromptSubmit'") -and $claudePromptDecoded.Contains('specrew-hook-dispatcher.ps1')) 'Claude UserPromptSubmit uses a guarded project-root dispatcher command'
Assert-True ($null -ne $settings.hooks.Stop) 'Stop registered (F-174 iter-4: rolling handover)'
$claudeStopDecoded = Decode-EncodedPwshCommand -Command ([string]$settings.hooks.Stop[0].hooks[0].command)
Assert-True ($claudeStopDecoded.Contains("-Event 'Stop'")) 'Stop command dispatches -Event Stop'
Assert-True (-not $settings.hooks.PSObject.Properties['SessionEnd']) 'SessionEnd NOT registered (iter-4 replaced it with the universal Stop)'
Assert-True ($null -ne $settings.hooks.PostToolUse) 'PostToolUse registered (F-174 iter-9.1: mid-workshop rolling-handover refresh)'
$claudePostToolDecoded = Decode-EncodedPwshCommand -Command ([string]$settings.hooks.PostToolUse[0].hooks[0].command)
Assert-True ($claudePostToolDecoded.Contains("-Event 'PostToolUse'")) 'PostToolUse command dispatches -Event PostToolUse'
Assert-True (-not $settings.hooks.PSObject.Properties['PreToolUse']) 'PreToolUse NOT registered (dormant F-165 seat)'
$claudeSessionDecoded = Decode-EncodedPwshCommand -Command ([string]$settings.hooks.SessionStart[0].hooks[0].command)
Assert-True ($claudeSessionDecoded.Contains('specrew-hook-dispatcher.ps1')) 'command points at the dispatcher'
Assert-True ((Test-Path -LiteralPath $projectLauncherPath -PathType Leaf) -and -not (Decode-EncodedPwshCommand -Command ([string]$settings.hooks.SessionStart[0].hooks[0].command)).Split("`n")[0].Contains('-HostBinding')) 'Claude: the launcher is generated beside the settings, and the binding is in it, not in the command (203 DRIFT-016)'

# A project can carry Claude's repo-local settings while the active host is Copilot. Copilot v1.0.79
# executes that repo hook too, but does not define CLAUDE_PROJECT_DIR. The old literal placeholder became
# `/.specify/...` and failed the whole prompt-submit hook set before the real Copilot verdict capture ran.
$savedClaudeProjectDir = $env:CLAUDE_PROJECT_DIR
try {
    Remove-Item Env:CLAUDE_PROJECT_DIR -ErrorAction SilentlyContinue
    $crossHostOutput = @(& pwsh -NoProfile -NonInteractive -Command $claudePromptCommand 2>&1)
    Assert-True ($LASTEXITCODE -eq 0 -and @($crossHostOutput | Where-Object { "$_" -match '\S' }).Count -eq 0) 'Claude project hook is a silent success on another host when CLAUDE_PROJECT_DIR is absent'

    $stubDispatcher = Join-Path $projectRoot '.specify\extensions\specrew-speckit\scripts\specrew-hook-dispatcher.ps1'
    New-Item -ItemType Directory -Path (Split-Path -Parent $stubDispatcher) -Force | Out-Null
    @'
param([string]$Event, [string]$HostKind, [string]$HostBinding)
"stub-dispatch event=$Event host=$HostKind"
'@ | Set-Content -LiteralPath $stubDispatcher -Encoding UTF8
    $env:CLAUDE_PROJECT_DIR = $projectRoot
    $claudeHostOutput = @(& pwsh -NoProfile -NonInteractive -Command $claudePromptCommand 2>&1)
    Assert-True ($LASTEXITCODE -eq 0 -and ($claudeHostOutput -join "`n") -match 'stub-dispatch event=UserPromptSubmit host=claude') 'Claude project hook still dispatches when Claude supplies its project root'
}
finally {
    if ($null -eq $savedClaudeProjectDir) { Remove-Item Env:CLAUDE_PROJECT_DIR -ErrorAction SilentlyContinue }
    else { $env:CLAUDE_PROJECT_DIR = $savedClaudeProjectDir }
}

# --- 2. Idempotence: re-deploy is byte-identical ------------------------------------
$launcherBefore = Get-Content -LiteralPath $projectLauncherPath -Raw
$before = Get-Content -LiteralPath $settingsPath -Raw
$null = Invoke-Deploy
$after = Get-Content -LiteralPath $settingsPath -Raw
Assert-True ($before -eq $after) 're-deploy is byte-idempotent'
Assert-True ((Get-Content -LiteralPath $projectLauncherPath -Raw) -eq $launcherBefore) 're-deploy leaves the generated Claude launcher byte-identical'

# --- 3. User entries preserved exactly (pure user group + mixed group) ---------------
New-ScratchProject
New-Item -ItemType Directory -Path (Split-Path -Parent $settingsPath) -Force | Out-Null
$userSettings = [pscustomobject]@{
    permissions = [pscustomobject]@{ allow = @('Bash(npm test:*)') }
    hooks       = [pscustomobject]@{
        SessionStart = @(
            [pscustomobject]@{ hooks = @([pscustomobject]@{ type = 'command'; command = 'echo user-session-hook' }) }
        )
        PostToolUse  = @(
            [pscustomobject]@{ hooks = @(
                    [pscustomobject]@{ type = 'command'; command = 'echo user-ptu-hook' },
                    [pscustomobject]@{ type = 'command'; command = 'pwsh -File old/specrew-hook-dispatcher.ps1 -Event PostToolUse' }
                )
            }
        )
    }
}
[System.IO.File]::WriteAllText($settingsPath, ($userSettings | ConvertTo-Json -Depth 16), [System.Text.UTF8Encoding]::new($false))
$null = Invoke-Deploy
$settings = Get-Content -LiteralPath $settingsPath -Raw | ConvertFrom-Json
Assert-True ([string]$settings.permissions.allow[0] -eq 'Bash(npm test:*)') 'non-hook user settings preserved'
$ssCommands = @($settings.hooks.SessionStart | ForEach-Object { @($_.hooks) } | ForEach-Object { [string]$_.command })
Assert-True ($ssCommands -contains 'echo user-session-hook') 'user SessionStart hook preserved'
Assert-True (@($ssCommands | Where-Object { Test-CommandTargetsSpecrewDispatcher -Command $_ }).Count -eq 1) 'our SessionStart entry added exactly once'
$ptuCommands = @($settings.hooks.PostToolUse | ForEach-Object { @($_.hooks) } | ForEach-Object { [string]$_.command })
Assert-True (($ptuCommands -contains 'echo user-ptu-hook') -and -not ($ptuCommands -like '*old/specrew-hook-dispatcher*') -and (@($ptuCommands | Where-Object { Test-CommandTargetsSpecrewDispatcher -Command $_ }).Count -eq 1)) 'mixed group: user hook kept, stale Specrew hook refreshed to exactly one current entry (PostToolUse now registered, F-174 iter-9.1)'

# --- 4. Stale-entry refresh: our old command replaced, not duplicated ----------------
$null = Invoke-Deploy
$settings = Get-Content -LiteralPath $settingsPath -Raw | ConvertFrom-Json
$ssCommands = @($settings.hooks.SessionStart | ForEach-Object { @($_.hooks) } | ForEach-Object { [string]$_.command })
Assert-True (@($ssCommands | Where-Object { Test-CommandTargetsSpecrewDispatcher -Command $_ }).Count -eq 1) 'repeat deploy never duplicates our entries'

# --- 5. Remove: only ours stripped; opt-out recorded ----------------------------------
$out = Invoke-Deploy -DeployArgs @('-Remove')
$settings = Get-Content -LiteralPath $settingsPath -Raw | ConvertFrom-Json
$ssCommands = @(if ($settings.hooks.PSObject.Properties['SessionStart']) { @($settings.hooks.SessionStart | ForEach-Object { @($_.hooks) } | ForEach-Object { [string]$_.command }) } else { @() })
Assert-True (($ssCommands -contains 'echo user-session-hook') -and -not ($ssCommands -like '*specrew-hook-dispatcher*')) '-Remove strips only Specrew entries'
$optOutMarker = Join-Path $projectRoot '.specrew\runtime\refocus-hooks-optout'
Assert-True (Test-Path -LiteralPath $optOutMarker -PathType Leaf) 'opt-out marker recorded'
Assert-True (-not (Test-Path -LiteralPath $projectLauncherPath)) '-Remove deletes the generated Claude launcher'

# --- 6. Opt-out respected; -Force re-enables explicitly --------------------------------
$out = Invoke-Deploy
Assert-True (($out -join ' ').Contains('skipped: opt-out recorded')) 'plain deploy respects the recorded opt-out (no silent re-enable)'
$settings = Get-Content -LiteralPath $settingsPath -Raw | ConvertFrom-Json
$ssCommands = @(if ($settings.hooks.PSObject.Properties['SessionStart']) { @($settings.hooks.SessionStart | ForEach-Object { @($_.hooks) } | ForEach-Object { [string]$_.command }) } else { @() })
Assert-True (-not ($ssCommands -like '*specrew-hook-dispatcher*')) 'opt-out: our entries stay absent'
$out = Invoke-Deploy -DeployArgs @('-Force')
$settings = Get-Content -LiteralPath $settingsPath -Raw | ConvertFrom-Json
$ssCommands = @($settings.hooks.SessionStart | ForEach-Object { @($_.hooks) } | ForEach-Object { [string]$_.command })
Assert-True (@($ssCommands | Where-Object { Test-CommandTargetsSpecrewDispatcher -Command $_ }).Count -eq 1) '-Force re-enables explicitly'
Assert-True (-not (Test-Path -LiteralPath $optOutMarker -PathType Leaf)) '-Force clears the opt-out marker'

# --- 7. Unparsable settings: refuse, never clobber --------------------------------------
New-ScratchProject
New-Item -ItemType Directory -Path (Split-Path -Parent $settingsPath) -Force | Out-Null
[System.IO.File]::WriteAllText($settingsPath, '{user content, not json', [System.Text.UTF8Encoding]::new($false))
$out = Invoke-Deploy
Assert-True ($LASTEXITCODE -ne 0) 'unparsable settings: deploy refuses'
Assert-True ((Get-Content -LiteralPath $settingsPath -Raw) -eq '{user content, not json') 'unparsable settings: file untouched'

# --- 8. T014: codex binding (~/.codex/hooks.json; top-level event keys; full triad) --------
New-ScratchProject
$fakeHome = Join-Path $scratchRoot 'home'
New-Item -ItemType Directory -Path (Join-Path $fakeHome '.codex') -Force | Out-Null
$codexPath = Join-Path $fakeHome '.codex\hooks.json'
$userCodex = '{"PreToolUse":[{"matcher":"^(Write)$","hooks":[{"type":"command","command":"python3 user_scanner.py"}]}]}'
[System.IO.File]::WriteAllText($codexPath, $userCodex, [System.Text.UTF8Encoding]::new($false))
$out = Invoke-Deploy -DeployArgs @('-HostKind', 'codex', '-UserHomeOverride', $fakeHome)
$codex = Get-Content -LiteralPath $codexPath -Raw | ConvertFrom-Json
Assert-True ($null -ne $codex.hooks.PSObject.Properties['SessionStart'] -and $null -ne $codex.hooks.PSObject.Properties['UserPromptSubmit']) 'codex: SessionStart + UserPromptSubmit registered (full triad; events nested under top-level hooks)'
Assert-True (([string]$codex.hooks.SessionStart[0].hooks[0].command).Contains('-HostKind codex')) 'codex: command carries -HostKind codex'
Assert-True (([string]$codex.PreToolUse[0].hooks[0].command) -eq 'python3 user_scanner.py') 'codex: user PreToolUse entry untouched'
$before = Get-Content -LiteralPath $codexPath -Raw
$null = Invoke-Deploy -DeployArgs @('-HostKind', 'codex', '-UserHomeOverride', $fakeHome)
Assert-True ((Get-Content -LiteralPath $codexPath -Raw) -eq $before) 'codex: re-deploy byte-idempotent'
$null = Invoke-Deploy -DeployArgs @('-HostKind', 'codex', '-UserHomeOverride', $fakeHome, '-Remove')
$codex = Get-Content -LiteralPath $codexPath -Raw | ConvertFrom-Json
Assert-True ((-not $codex.hooks.PSObject.Properties['SessionStart']) -and $null -ne $codex.PSObject.Properties['PreToolUse']) 'codex: -Remove strips only ours'
Assert-True (Test-Path -LiteralPath (Join-Path $projectRoot '.specrew\runtime\refocus-hooks-optout-codex')) 'codex: per-host opt-out recorded'

# --- 8b. F-174 iter-10: codex DUPLICATE-REGISTRATION self-heal (the double-hook-call root cause) ---
# The 2026-06-12 dogfood found ~/.codex/hooks.json in a corrupt shape that registered SessionStart TWICE:
# `hooks` written as a JSON ARRAY wrapping the event-map, PLUS a duplicate top-level event-map. Codex
# fired the dispatcher twice per SessionStart (double directive render + double marker write). A NON-
# idempotent older deploy produced it; the current deploy MUST collapse it back to exactly one
# registration. This locks that self-heal so the duplicate-registration regression cannot return.
New-ScratchProject
$dupHome = Join-Path $scratchRoot 'home-dup'
New-Item -ItemType Directory -Path (Join-Path $dupHome '.codex') -Force | Out-Null
$dupCodexPath = Join-Path $dupHome '.codex\hooks.json'
$dispCmd = 'pwsh -NoProfile -ExecutionPolicy Bypass -File ".specify/extensions/specrew-speckit/scripts/specrew-hook-dispatcher.ps1" -Event {0} -HostKind codex'
$grp = { param($evt) [pscustomobject]@{ hooks = @([pscustomobject]@{ type = 'command'; command = ($dispCmd -f $evt); timeout = 30 }) } }
# Exact corrupt.bak topology: hooks-as-array[ {event-map} ] + top-level duplicate SessionStart/UserPromptSubmit.
$corrupt = [pscustomobject]@{
    hooks            = @([pscustomobject]@{
            SessionStart     = @((& $grp 'SessionStart'))
            UserPromptSubmit = @((& $grp 'UserPromptSubmit'))
            Stop             = @((& $grp 'Stop'))
        })
    SessionStart     = @((& $grp 'SessionStart'))
    UserPromptSubmit = @((& $grp 'UserPromptSubmit'))
}
[System.IO.File]::WriteAllText($dupCodexPath, ($corrupt | ConvertTo-Json -Depth 16), [System.Text.UTF8Encoding]::new($false))
$dispRefsBefore = ([regex]::Matches((Get-Content -LiteralPath $dupCodexPath -Raw), 'specrew-hook-dispatcher')).Count
Assert-True ($dispRefsBefore -eq 5) 'precondition: seeded corrupt file has 5 dispatcher refs (array-nested triad + top-level duplicate pair)'
$null = Invoke-Deploy -DeployArgs @('-HostKind', 'codex', '-UserHomeOverride', $dupHome)
$healed = Get-Content -LiteralPath $dupCodexPath -Raw | ConvertFrom-Json
Assert-True (-not ($healed.hooks -is [System.Array])) 'self-heal: malformed array-shaped hooks collapsed back to a map'
Assert-True (@($healed.hooks.SessionStart).Count -eq 1) 'self-heal: exactly ONE SessionStart group survives (no duplicate registration)'
Assert-True (([string]$healed.hooks.SessionStart[0].hooks[0].command).Contains('-HostKind codex')) 'self-heal: surviving SessionStart entry is the current launcher command (codex now points at the per-machine launcher)'
Assert-True (-not $healed.PSObject.Properties['SessionStart']) 'self-heal: the stray TOP-LEVEL SessionStart duplicate is gone (codex reads only hooks.<Event>)'
# codex (USER-level) now points at the per-machine launcher (~/.specrew/specrew-hook-launch.ps1), not the
# dispatcher directly. The corrupt fixture's OLD entries named the dispatcher relatively; the widened ownership
# detector recognizes BOTH tokens, so it strips those stale entries and re-adds exactly one LAUNCHER entry per
# event. Count launcher refs to prove exactly-one-per-event (no duplicates) after the heal.
$dispRefsAfter = ([regex]::Matches((Get-Content -LiteralPath $dupCodexPath -Raw), 'specrew-hook-launch')).Count
Assert-True ($dispRefsAfter -eq 3) 'self-heal: exactly 3 launcher refs remain (one each: SessionStart + UserPromptSubmit + Stop)'
$healBefore = Get-Content -LiteralPath $dupCodexPath -Raw
$null = Invoke-Deploy -DeployArgs @('-HostKind', 'codex', '-UserHomeOverride', $dupHome)
Assert-True ((Get-Content -LiteralPath $dupCodexPath -Raw) -eq $healBefore) 'self-heal: re-deploy onto the healed file is byte-idempotent (stays one registration)'

# --- 9. T014/T070: copilot binding (hooks-dir model; wholly-owned file; per-prompt baseline) --
$out = Invoke-Deploy -DeployArgs @('-HostKind', 'copilot', '-UserHomeOverride', $fakeHome)
$copilotPath = Join-Path $fakeHome '.copilot\hooks\specrew-refocus.json'
Assert-True (Test-Path -LiteralPath $copilotPath -PathType Leaf) 'copilot: owned hooks-dir file created'
$copilot = Get-Content -LiteralPath $copilotPath -Raw | ConvertFrom-Json
Assert-True ([int]$copilot.version -eq 1) 'copilot: version 1 declared'
Assert-True ($null -ne $copilot.hooks.sessionStart -and $null -ne $copilot.hooks.userPromptSubmitted) 'copilot: sessionStart + documented userPromptSubmitted registered'
$entry = $copilot.hooks.sessionStart[0]
Assert-True (([string]$entry.bash).Contains('-HostKind copilot') -and ([string]$entry.powershell).Contains('-HostKind copilot')) 'copilot: bash + powershell pair both present'
$copilotPrompt = $copilot.hooks.userPromptSubmitted[0]
Assert-True (([string]$copilotPrompt.bash).Contains('-Event UserPromptSubmit') -and ([string]$copilotPrompt.powershell).Contains('-Event UserPromptSubmit')) 'copilot: native prompt event maps to host-neutral UserPromptSubmit through both real shell paths'
$null = Invoke-Deploy -DeployArgs @('-HostKind', 'copilot', '-UserHomeOverride', $fakeHome, '-Remove')
Assert-True (-not (Test-Path -LiteralPath $copilotPath)) 'copilot: -Remove deletes the owned file'

# --- 10. T014/T070: cursor binding (~/.cursor/hooks.json; bare per-prompt command) ------------
New-Item -ItemType Directory -Path (Join-Path $fakeHome '.cursor') -Force | Out-Null
$cursorPath = Join-Path $fakeHome '.cursor\hooks.json'
$userCursor = '{"version":1,"hooks":{"afterFileEdit":[{"command":"hooks/audit.sh"}]}}'
[System.IO.File]::WriteAllText($cursorPath, $userCursor, [System.Text.UTF8Encoding]::new($false))
$out = Invoke-Deploy -DeployArgs @('-HostKind', 'cursor', '-UserHomeOverride', $fakeHome)
$cursor = Get-Content -LiteralPath $cursorPath -Raw | ConvertFrom-Json
Assert-True ($null -ne $cursor.hooks.sessionStart -and (([string]$cursor.hooks.sessionStart[0].command).Contains('-HostKind cursor'))) 'cursor: sessionStart command entry registered'
Assert-True ($null -ne $cursor.hooks.beforeSubmitPrompt -and (([string]$cursor.hooks.beforeSubmitPrompt[0].command).Contains('-Event UserPromptSubmit'))) 'cursor: documented beforeSubmitPrompt maps to host-neutral UserPromptSubmit'
Assert-True (([string]$cursor.hooks.afterFileEdit[0].command) -eq 'hooks/audit.sh') 'cursor: user afterFileEdit entry untouched'
Assert-True (-not $cursor.hooks.PSObject.Properties['postToolUse']) 'cursor: no postToolUse (latency-rejected; B3 via channel 1)'
$before = Get-Content -LiteralPath $cursorPath -Raw
$null = Invoke-Deploy -DeployArgs @('-HostKind', 'cursor', '-UserHomeOverride', $fakeHome)
Assert-True ((Get-Content -LiteralPath $cursorPath -Raw) -eq $before) 'cursor: re-deploy byte-idempotent'

# --- 10b. F-183 T006: antigravity binding (project .agents/hooks.json; PreInvocation + Stop) ---
New-ScratchProject
$antiPath = Join-Path $projectRoot '.agents\hooks.json'
$antiHome = Join-Path $scratchRoot 'anti-home'
New-Item -ItemType Directory -Path (Split-Path -Parent $antiPath) -Force | Out-Null
$userAnti = [pscustomobject]@{
    'user-audit' = [pscustomobject]@{
        PreToolUse = @(
            [pscustomobject]@{
                matcher = 'run_command'
                hooks   = @([pscustomobject]@{ type = 'command'; command = 'echo user-antigravity-hook'; timeout = 7 })
            }
        )
    }
}
[System.IO.File]::WriteAllText($antiPath, ($userAnti | ConvertTo-Json -Depth 16), [System.Text.UTF8Encoding]::new($false))
$out = Invoke-Deploy -DeployArgs @('-HostKind', 'antigravity', '-UserHomeOverride', $antiHome)
$anti = Get-Content -LiteralPath $antiPath -Raw | ConvertFrom-Json
Assert-True ($null -ne $anti.PSObject.Properties['user-audit']) 'antigravity: existing user hook definition preserved'
Assert-True ([string]$anti.'user-audit'.PreToolUse[0].hooks[0].command -eq 'echo user-antigravity-hook') 'antigravity: user hook command preserved exactly'
Assert-True ($null -ne $anti.PSObject.Properties['specrew-refocus']) 'antigravity: Specrew named hook definition added'
Assert-True ($null -ne $anti.'specrew-refocus'.PreInvocation -and $null -ne $anti.'specrew-refocus'.Stop) 'antigravity: PreInvocation + Stop registered'
Assert-True (-not $anti.'specrew-refocus'.PSObject.Properties['PreToolUse']) 'antigravity: PreToolUse dormant (B3 rides PreInvocation)'
$antiManifest = Import-PowerShellDataFile -LiteralPath (Join-Path $repoRoot 'hosts\antigravity\host.psd1')
$antiTriggers = @($antiManifest.RefocusHookBindings.BoundTriggers)
Assert-True (($antiTriggers -contains 'b2') -and ($antiTriggers -contains 'b3') -and -not ($antiTriggers -contains 'b1')) 'antigravity: manifest declares B2+B3 without B1'
$antiPreCmd = [string]$anti.'specrew-refocus'.PreInvocation[0].command
$antiStopCmd = [string]$anti.'specrew-refocus'.Stop[0].command
$antiPreDecoded = Decode-EncodedPwshCommand -Command $antiPreCmd
$antiStopDecoded = Decode-EncodedPwshCommand -Command $antiStopCmd
Assert-True (@(Get-ChildItem -Path (Join-Path $antiHome '.specrew\hooks') -Recurse -Filter 'specrew-hook-launch.ps1' -ErrorAction SilentlyContinue).Count -eq 1 -and $antiPreDecoded -match '\.specrew/hooks/[0-9a-f]{32}/specrew-hook-launch\.ps1') 'antigravity: cwd-robust per-machine launcher generated in the content-addressed store, and the command names it'
Assert-True ($antiPreCmd.Contains('-EncodedCommand') -and $antiPreDecoded.Contains('specrew-hook-launch.ps1') -and $antiPreDecoded.Contains("-Event 'PreInvocation'") -and $antiPreDecoded.Contains('-HostKind antigravity') -and -not $antiPreDecoded.Contains('-HostBinding') -and $antiPreDecoded -match '-BindingId ([0-9a-f]{32})' -and (Test-Path -LiteralPath (Join-Path $antiHome ('.specrew\hooks\bindings\antigravity-{0}.binding' -f $Matches[1])) -PathType Leaf)) 'antigravity: PreInvocation command uses encoded cwd-robust launcher; the manifest runtime binding is in a file beside the launcher (203 DRIFT-016)'
Assert-True (-not $antiPreCmd.Contains('./.specify/extensions/specrew-speckit/scripts/specrew-hook-dispatcher.ps1')) 'antigravity: PreInvocation command does not depend on project-root cwd'
Assert-True ($antiStopCmd.Contains('-EncodedCommand') -and $antiStopDecoded.Contains('specrew-hook-launch.ps1') -and $antiStopDecoded.Contains("-Event 'Stop'") -and $antiStopDecoded.Contains('-HostKind antigravity') -and -not $antiStopDecoded.Contains('-HostBinding')) 'antigravity: Stop command dispatches through cwd-robust launcher; the binding is read from beside the launcher by its content id'
$before = Get-Content -LiteralPath $antiPath -Raw
$null = Invoke-Deploy -DeployArgs @('-HostKind', 'antigravity', '-UserHomeOverride', $antiHome)
Assert-True ((Get-Content -LiteralPath $antiPath -Raw) -eq $before) 'antigravity: re-deploy byte-idempotent'
$null = Invoke-Deploy -DeployArgs @('-HostKind', 'antigravity', '-UserHomeOverride', $antiHome, '-Remove')
$antiRemoved = Get-Content -LiteralPath $antiPath -Raw | ConvertFrom-Json
Assert-True ($null -ne $antiRemoved.PSObject.Properties['user-audit'] -and $null -eq $antiRemoved.PSObject.Properties['specrew-refocus']) 'antigravity: -Remove strips only Specrew-owned hook definition'
Assert-True (Test-Path -LiteralPath (Join-Path $projectRoot '.specrew\runtime\refocus-hooks-optout-antigravity')) 'antigravity: per-host opt-out recorded'
$out = Invoke-Deploy -DeployArgs @('-HostKind', 'antigravity', '-UserHomeOverride', $antiHome)
Assert-True (($out -join ' ').Contains('skipped: opt-out recorded')) 'antigravity: plain deploy respects recorded opt-out'
$null = Invoke-Deploy -DeployArgs @('-HostKind', 'antigravity', '-UserHomeOverride', $antiHome, '-Force')
$antiForced = Get-Content -LiteralPath $antiPath -Raw | ConvertFrom-Json
Assert-True ($null -ne $antiForced.PSObject.Properties['specrew-refocus']) 'antigravity: -Force re-enables explicitly'
Assert-True (-not (Test-Path -LiteralPath (Join-Path $projectRoot '.specrew\runtime\refocus-hooks-optout-antigravity'))) 'antigravity: -Force clears opt-out marker'

# --- 10c. F-184 T008: dev-tree module override survives host-spawned hook process --------
# Real Antigravity runs proved the hook child does not inherit the PowerShell session that imported the dev
# module. When init/update is executed from a development tree, the generated launcher command must carry that
# module path explicitly; otherwise providers fall through to stale installed modules.
$originalModuleOverride = $env:SPECREW_MODULE_PATH
try {
    New-ScratchProject
    $devModulePath = Join-Path $scratchRoot 'dev-module-override'
    New-Item -ItemType Directory -Path $devModulePath -Force | Out-Null
    $env:SPECREW_MODULE_PATH = $devModulePath
    $overrideHome = Join-Path $scratchRoot 'anti-home-module-override'
    $null = Invoke-Deploy -DeployArgs @('-HostKind', 'antigravity', '-UserHomeOverride', $overrideHome)
    $overrideAnti = Get-Content -LiteralPath (Join-Path $projectRoot '.agents\hooks.json') -Raw | ConvertFrom-Json
    $overrideDecoded = Decode-EncodedPwshCommand -Command ([string]$overrideAnti.'specrew-refocus'.PreInvocation[0].command)
    Assert-True ($overrideDecoded.Contains('-ModulePath') -and $overrideDecoded.Contains($devModulePath)) 'antigravity: encoded launcher command carries dev-tree SPECREW_MODULE_PATH for host-spawned hooks'
    $launcherText = Get-Content -LiteralPath @(Get-ChildItem -Path (Join-Path $overrideHome '.specrew\hooks') -Recurse -Filter 'specrew-hook-launch.ps1')[0].FullName -Raw
    Assert-True ($launcherText.Contains('[string]$ModulePath') -and $launcherText.Contains('$env:SPECREW_MODULE_PATH = $ModulePath')) 'launcher: accepts ModulePath and exports it before invoking the project dispatcher'
}
finally {
    if ($null -eq $originalModuleOverride) { Remove-Item Env:SPECREW_MODULE_PATH -ErrorAction SilentlyContinue }
    else { $env:SPECREW_MODULE_PATH = $originalModuleOverride }
}

# --- 11. T017: catalog managed-with-overlay merge (FR-014/FR-018) ----------------------------
. (Join-Path $repoRoot 'scripts\internal\refocus-deploy-integration.ps1')
$canonicalCatalog = Join-Path $repoRoot 'extensions\specrew-speckit\refocus-scopes.json'
$projectCatalogDir = Join-Path $projectRoot '.specify\extensions\specrew-speckit'
$projectCatalog = Join-Path $projectCatalogDir 'refocus-scopes.json'

New-ScratchProject
New-Item -ItemType Directory -Path $projectCatalogDir -Force | Out-Null
$userCatalog = Get-Content -LiteralPath $canonicalCatalog -Raw | ConvertFrom-Json
$userCatalog.triggers.b1.enabled = $false
$userCatalog.PSObject.Properties['providers'].Value = @($userCatalog.providers) + @([pscustomobject]@{ id = 'user-audit'; kind = 'inject'; events = @('SessionStart'); order = 20; budget_share = 0.2; command = 'user-audit.ps1' })
[System.IO.File]::WriteAllText($projectCatalog, ($userCatalog | ConvertTo-Json -Depth 16), [System.Text.UTF8Encoding]::new($false))

$overlay = Get-RefocusCatalogOverlay -ProjectPath $projectRoot
Assert-True ($overlay.Present -and -not $overlay.Aborted) 'overlay: captured from a parsable user catalog'
Assert-True ($overlay.TriggerEnabled['b1'] -eq $false -and $overlay.TriggerEnabled['b2'] -eq $true) 'overlay: per-trigger enabled flags captured'
Assert-True (@($overlay.UserProviders).Count -eq 1 -and [string]$overlay.UserProviders[0].id -eq 'user-audit') 'overlay: user provider row captured (canonical refocus row excluded)'

Copy-Item -LiteralPath $canonicalCatalog -Destination $projectCatalog -Force   # simulate the wholesale canonical refresh
$applied = Set-RefocusCatalogOverlay -ProjectPath $projectRoot -Overlay $overlay
Assert-True ($applied -eq $true) 'overlay: re-apply reports a change after canonical refresh'
$merged = Get-Content -LiteralPath $projectCatalog -Raw | ConvertFrom-Json
Assert-True ([bool]$merged.triggers.b1.enabled -eq $false) 'overlay: user b1 disable survives the update (never silently flips a disable)'
Assert-True ([bool]$merged.triggers.b2.enabled -eq $true -and [bool]$merged.triggers.b3.enabled -eq $true) 'overlay: untouched triggers stay canonical'
$mergedIds = @($merged.providers | ForEach-Object { [string]$_.id })
Assert-True (($mergedIds -contains 'refocus') -and ($mergedIds -contains 'user-audit')) 'overlay: canonical provider kept + user provider row restored'

# --- 11b. T017 (PR #2152): overlay does NOT duplicate a user provider that became canonical ----
# Simulate a freshly-deployed catalog that now ships a provider id which an older user catalog
# had added by hand. Re-applying the captured overlay must NOT append a second copy.
$dupCatalog = Get-Content -LiteralPath $canonicalCatalog -Raw | ConvertFrom-Json
$dupCatalog.PSObject.Properties['providers'].Value = @($dupCatalog.providers) + @([pscustomobject]@{ id = 'now-canonical'; kind = 'inject'; events = @('SessionStart'); order = 30; budget_share = 0.1; command = 'now-canonical.ps1' })
[System.IO.File]::WriteAllText($projectCatalog, ($dupCatalog | ConvertTo-Json -Depth 16), [System.Text.UTF8Encoding]::new($false))
$dupOverlay = [pscustomobject]@{ Present = $true; Aborted = $false; TriggerEnabled = @{}; UserProviders = @([pscustomobject]@{ id = 'now-canonical'; kind = 'inject'; events = @('SessionStart'); order = 30; budget_share = 0.1; command = 'now-canonical.ps1' }) }
$dupApplied = Set-RefocusCatalogOverlay -ProjectPath $projectRoot -Overlay $dupOverlay
$dupMerged = Get-Content -LiteralPath $projectCatalog -Raw | ConvertFrom-Json
$dupCount = @($dupMerged.providers | Where-Object { [string]$_.id -eq 'now-canonical' }).Count
Assert-True ($dupApplied -eq $false -and $dupCount -eq 1) 'overlay: a user provider whose id is now canonical is NOT duplicated (dup-ID guard)'

# --- 12. T017: pristine catalog -> overlay is a no-op (byte-untouched) ------------------------
Copy-Item -LiteralPath $canonicalCatalog -Destination $projectCatalog -Force
$pristineOverlay = Get-RefocusCatalogOverlay -ProjectPath $projectRoot
$bytesBefore = Get-Content -LiteralPath $projectCatalog -Raw
$applied = Set-RefocusCatalogOverlay -ProjectPath $projectRoot -Overlay $pristineOverlay
Assert-True ($applied -eq $false) 'overlay: pristine catalog -> no change reported'
Assert-True ((Get-Content -LiteralPath $projectCatalog -Raw) -eq $bytesBefore) 'overlay: pristine catalog left byte-untouched'

# --- 13. T017: unparsable catalog fails SAFE in both directions --------------------------------
[System.IO.File]::WriteAllText($projectCatalog, '{corrupt catalog, not json', [System.Text.UTF8Encoding]::new($false))
$corruptOverlay = Get-RefocusCatalogOverlay -ProjectPath $projectRoot
Assert-True ($corruptOverlay.Aborted -eq $true) 'overlay: unparsable catalog -> capture aborts'
Copy-Item -LiteralPath $canonicalCatalog -Destination $projectCatalog -Force
$bytesBefore = Get-Content -LiteralPath $projectCatalog -Raw
Assert-True ((Set-RefocusCatalogOverlay -ProjectPath $projectRoot -Overlay $corruptOverlay) -eq $false) 'overlay: aborted capture is never merged'
Assert-True ((Get-Content -LiteralPath $projectCatalog -Raw) -eq $bytesBefore) 'overlay: freshly-deployed canonical file untouched after aborted capture'
[System.IO.File]::WriteAllText($projectCatalog, '{corrupt catalog, not json', [System.Text.UTF8Encoding]::new($false))
Assert-True ((Set-RefocusCatalogOverlay -ProjectPath $projectRoot -Overlay $overlay) -eq $false) 'overlay: never merges INTO an unparsable target'
Assert-True ((Get-Content -LiteralPath $projectCatalog -Raw) -eq '{corrupt catalog, not json') 'overlay: unparsable target untouched'

# --- 14. T017: Invoke-RefocusHookDeployment wiring (host detection, fail-open) ------------------
New-ScratchProject
New-Item -ItemType Directory -Path (Join-Path $projectRoot '.claude') -Force | Out-Null
$stubDeploy = Join-Path $scratchRoot 'stub-deploy.ps1'
[System.IO.File]::WriteAllText($stubDeploy, "param([string]`$ProjectPath, [string]`$HostKind = 'claude')`n""stub-deploy `$HostKind""`n", [System.Text.UTF8Encoding]::new($false))
$hookActions = @(Invoke-RefocusHookDeployment -ProjectPath $projectRoot -DeployScriptPath $stubDeploy)
$claudeAction = @($hookActions | Where-Object { $_.HostKind -eq 'claude' })
Assert-True ($claudeAction.Count -eq 1 -and $claudeAction[0].Action -eq 'refocus-hooks' -and ([string]$claudeAction[0].Detail).Contains('stub-deploy claude')) 'hook deployment: .claude dir detected -> claude deploy invoked + action recorded'
Assert-True (@($hookActions | Where-Object { $_.Action -notin @('refocus-hooks', 'refocus-hooks-failed') }).Count -eq 0) 'hook deployment: every action carries a known action kind'

$throwingDeploy = Join-Path $scratchRoot 'stub-deploy-throws.ps1'
[System.IO.File]::WriteAllText($throwingDeploy, "param([string]`$ProjectPath, [string]`$HostKind = 'claude')`nthrow 'boom'`n", [System.Text.UTF8Encoding]::new($false))
$failActions = @(Invoke-RefocusHookDeployment -ProjectPath $projectRoot -DeployScriptPath $throwingDeploy)
$claudeFail = @($failActions | Where-Object { $_.HostKind -eq 'claude' })
Assert-True ($claudeFail.Count -eq 1 -and $claudeFail[0].Action -eq 'refocus-hooks-failed' -and ([string]$claudeFail[0].Detail).Contains('boom')) 'hook deployment: deploy failure recorded, never thrown (fail open)'
Assert-True (@(Invoke-RefocusHookDeployment -ProjectPath $projectRoot -DeployScriptPath (Join-Path $scratchRoot 'missing.ps1')).Count -eq 0) 'hook deployment: missing deploy script -> no actions, no error'

# --- 14b. T017 (PR #2152): -UserHomeOverride passthrough (hermetic-test seam) -------------------
$homeStub = Join-Path $scratchRoot 'stub-deploy-home.ps1'
[System.IO.File]::WriteAllText($homeStub, "param([string]`$ProjectPath, [string]`$HostKind = 'claude', [string]`$UserHomeOverride)`n""home=[`$UserHomeOverride]""`n", [System.Text.UTF8Encoding]::new($false))
$noOverride = @(Invoke-RefocusHookDeployment -ProjectPath $projectRoot -DeployScriptPath $homeStub)
$claudeNoOverride = @($noOverride | Where-Object { $_.HostKind -eq 'claude' })
Assert-True ($claudeNoOverride.Count -eq 1 -and ([string]$claudeNoOverride[0].Detail).Contains('home=[]')) 'hook deployment: no -UserHomeOverride -> deploy script gets none (production default)'
$withOverride = @(Invoke-RefocusHookDeployment -ProjectPath $projectRoot -DeployScriptPath $homeStub -UserHomeOverride 'C:\fake\home')
$claudeWithOverride = @($withOverride | Where-Object { $_.HostKind -eq 'claude' })
Assert-True ($claudeWithOverride.Count -eq 1 -and ([string]$claudeWithOverride[0].Detail).Contains('home=[C:\fake\home]')) 'hook deployment: -UserHomeOverride passed through to the deploy script (hermetic seam)'

# --- 15. T017: init/update wiring content + parse integrity --------------------------------------
$updateScript = Join-Path $repoRoot 'scripts\specrew-update.ps1'
$initScript = Join-Path $repoRoot 'scripts\specrew-init.ps1'
$updateRaw = Get-Content -LiteralPath $updateScript -Raw
$initRaw = Get-Content -LiteralPath $initScript -Raw
Assert-True ($updateRaw.Contains('refocus-deploy-integration.ps1') -and $updateRaw.Contains('Invoke-RefocusHookDeployment')) 'update: dot-sources the integration + deploys hooks'
$idxGet = $updateRaw.IndexOf('Get-RefocusCatalogOverlay')
$idxRefresh = $updateRaw.IndexOf('-RefreshExisting')
$idxSet = $updateRaw.IndexOf('Set-RefocusCatalogOverlay')
Assert-True ($idxGet -ge 0 -and $idxSet -ge 0 -and $idxGet -lt $idxRefresh -and $idxRefresh -lt $idxSet) 'update: overlay captured BEFORE the canonical refresh and re-applied AFTER'
Assert-True ($initRaw.Contains('refocus-deploy-integration.ps1') -and $initRaw.Contains('Invoke-RefocusHookDeployment')) 'init: dot-sources the integration + deploys hooks'
$idxSquadRuntime = $initRaw.IndexOf("Write-Step 'Deploying Squad runtime'")
$idxRefocusHooks = $initRaw.IndexOf("Write-Step 'Deploying refocus hooks'")
Assert-True ($idxSquadRuntime -ge 0 -and $idxRefocusHooks -gt $idxSquadRuntime) 'init: refocus hooks deploy AFTER the Squad-runtime/skill-surface step (greenfield .claude detection; review-caught anchor defect)'
# PR #2152: the SAME ordering fix in the update path — hook deploy must follow the squad-runtime
# refresh that provisions .claude (else a workspace gaining .claude this update skips Claude).
$idxUpdSquad = $updateRaw.IndexOf('& $deploySquadRuntimeScript')
$idxUpdHook = $updateRaw.IndexOf('Invoke-RefocusHookDeployment')
Assert-True ($idxUpdSquad -ge 0 -and $idxUpdHook -gt $idxUpdSquad) 'update: refocus hooks deploy AFTER the Squad-runtime refresh (.claude provisioned first; PR #2152 ordering fix)'
foreach ($wired in @($updateScript, $initScript, (Join-Path $repoRoot 'scripts\internal\refocus-deploy-integration.ps1'))) {
    $parseErrors = $null
    $null = [System.Management.Automation.Language.Parser]::ParseFile($wired, [ref]$null, [ref]$parseErrors)
    Assert-True (@($parseErrors).Count -eq 0) ("parses clean: {0}" -f (Split-Path -Leaf $wired))
}

# --- 16. T010 (FR-028 layer 1, SC-016): Get-SpecrewHookCapableHosts is the registry-driven host set --------
. (Join-Path $repoRoot 'hosts\_registry.ps1')
$hookCapable = @(Get-SpecrewHookCapableHosts)
Assert-True (($hookCapable -contains 'claude') -and ($hookCapable -contains 'codex') -and ($hookCapable -contains 'copilot') -and ($hookCapable -contains 'cursor') -and ($hookCapable -contains 'antigravity')) 'hook-capable: all 5 hook-capable hosts present (registry-driven, manifest carries RefocusHookBindings)'

# --- 17. T010 (SC-016): PROACTIVE provisioning — ALL hook-capable hosts provisioned regardless of PATH -------
# The orchestrator must write EVERY host's config even when NO host binary is on PATH (the silent-degradation
# hole: a user installs codex/copilot/cursor AFTER `specrew init`). Uses the REAL deploy with
# -UserHomeOverride so the user-level writes + the per-machine launcher land in a scratch home, never the real one.
New-ScratchProject
New-Item -ItemType Directory -Path (Join-Path $projectRoot '.claude') -Force | Out-Null
$proactiveHome = Join-Path $scratchRoot 'home-proactive'
New-Item -ItemType Directory -Path $proactiveHome -Force | Out-Null
$proActions = @(Invoke-RefocusHookDeployment -ProjectPath $projectRoot -DeployScriptPath $deployScript -UserHomeOverride $proactiveHome)
$proHosts = @($proActions | Where-Object { $_.Action -eq 'refocus-hooks' } | ForEach-Object { [string]$_.HostKind })
Assert-True (($proHosts -contains 'claude') -and ($proHosts -contains 'codex') -and ($proHosts -contains 'copilot') -and ($proHosts -contains 'cursor') -and ($proHosts -contains 'antigravity')) 'proactive: orchestrator deployed ALL 5 hook-capable hosts (no PATH gate)'
Assert-True (Test-Path -LiteralPath (Join-Path $projectRoot '.claude\settings.local.json')) 'proactive: claude PROJECT config written'
Assert-True (Test-Path -LiteralPath (Join-Path $proactiveHome '.codex\hooks.json')) 'proactive: codex USER-level config written (binary not on PATH)'
Assert-True (Test-Path -LiteralPath (Join-Path $proactiveHome '.copilot\hooks\specrew-refocus.json')) 'proactive: copilot USER-level config written'
Assert-True (Test-Path -LiteralPath (Join-Path $proactiveHome '.cursor\hooks.json')) 'proactive: cursor USER-level config written'
Assert-True (Test-Path -LiteralPath (Join-Path $projectRoot '.agents\hooks.json')) 'proactive: antigravity PROJECT config written'
Assert-True (@(Get-ChildItem -Path (Join-Path $proactiveHome '.specrew\hooks') -Recurse -Filter 'specrew-hook-launch.ps1' -ErrorAction SilentlyContinue).Count -ge 1) 'proactive: per-machine launcher provisioned even with NO host binary present'

# --- 17b. (review-signoff P6-001) DETERMINISTIC PATH-independence guard. Case 17 above provisions all 5 hosts,
# but on a PATH-COMPLETE machine (the common dev/CI case) the OLD PATH-gated code (Get-Command codex|copilot|
# cursor) would ALSO resolve all 5 — so case 17 alone has NO falsification power for the "regardless of PATH
# detection" property it advertises (it passes identically under the reverted feature). Pin it at the SOURCE,
# machine-independently: the orchestrator MUST enumerate hosts from the REGISTRY and MUST NOT gate host selection
# on a per-host-binary Get-Command. The only legitimate Get-Command in Invoke-RefocusHookDeployment is the
# presence check for the registry helper itself; ANY additional Get-Command is a reverted/added PATH gate, and a
# wholesale revert removes the registry call. Comment lines are stripped so the prose describing the OLD gate
# does not pollute the match.
$orchSrc = Get-Content -LiteralPath (Join-Path $repoRoot 'scripts\internal\refocus-deploy-integration.ps1') -Raw
$orchCode = (($orchSrc -split "`r?`n") | Where-Object { $_ -notmatch '^\s*#' }) -join "`n"
$orchGetCmd = @([regex]::Matches($orchCode, 'Get-Command\b'))
Assert-True ($orchCode -match 'Get-SpecrewHookCapableHosts') 'P6-001: host enumeration is REGISTRY-driven (Get-SpecrewHookCapableHosts), not PATH — a wholesale revert to PATH-gating removes this'
Assert-True ($orchGetCmd.Count -eq 1 -and ($orchCode -match 'Get-Command\s+Get-SpecrewHookCapableHosts')) 'P6-001: the ONLY Get-Command is the registry-fn presence check — no per-host-binary PATH gate (any added Get-Command fails this)'

# --- 18. T010 (SC-016): PROACTIVE provisioning RESPECTS a recorded opt-out (no silent re-enable) -------------
New-ScratchProject
New-Item -ItemType Directory -Path (Join-Path $projectRoot '.claude') -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $projectRoot '.specrew\runtime') -Force | Out-Null
[System.IO.File]::WriteAllText((Join-Path $projectRoot '.specrew\runtime\refocus-hooks-optout-codex'), 'opted out test', [System.Text.UTF8Encoding]::new($false))
$optHome = Join-Path $scratchRoot 'home-optout'
New-Item -ItemType Directory -Path $optHome -Force | Out-Null
$optActions = @(Invoke-RefocusHookDeployment -ProjectPath $projectRoot -DeployScriptPath $deployScript -UserHomeOverride $optHome)
$codexAction = @($optActions | Where-Object { $_.HostKind -eq 'codex' })
Assert-True ($codexAction.Count -eq 1 -and ([string]$codexAction[0].Detail).Contains('opt-out')) 'proactive: codex with a recorded opt-out is reported skipped (no silent re-enable)'
Assert-True (-not (Test-Path -LiteralPath (Join-Path $optHome '.codex\hooks.json'))) 'proactive: opted-out codex config NOT written'
Assert-True (Test-Path -LiteralPath (Join-Path $optHome '.cursor\hooks.json')) 'proactive: a non-opted-out host (cursor) still provisioned alongside the opt-out'

# --- summary ------------------------------------------------------------------------------
if (Test-Path -LiteralPath $scratchRoot) { Remove-Item -LiteralPath $scratchRoot -Recurse -Force }
Restore-SuiteHome
if ($script:Failures -gt 0) {
    Write-Host "refocus-deploy tests: $script:Failures failure(s)" -ForegroundColor Red
    exit 1
}
Write-Host 'refocus-deploy tests: all passed' -ForegroundColor Green
exit 0
