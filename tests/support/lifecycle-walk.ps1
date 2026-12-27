# Feature 207 iteration 002 T012 (FR-048): the walk's first layer. A driver that plays the HOST and the AGENT around the
# product's own programs, in a temporary project with a private home, and reads only stored records.
#
# How the project is made, with the product's own steps and no network:
#   - the deployed scripts are this repository's extensions/ folder, copied where init deploys them, with Spec Kit's
#     scripts and templates from this repository's .specify folder;
#   - the verification plan and the ignore patterns for one session's files are written by the functions init calls;
#   - `specrew start` with its no-launch switch writes the session record, the launch contract and the host's files;
#   - the product's hook deployer writes the host's hook commands (Claude Code: the project's settings file; Codex: the
#     hooks file of the private home).
#
# The host's part, in the hosts' real order for one turn:
#   1. the human's line reaches the prompt hook (UserPromptSubmit) BEFORE the host writes it into its conversation file;
#   2. the host writes the user record, in its own shape (Claude Code: a `user` record with promptId; Codex: a turn_context
#      line with turn_id, then a response_item);
#   3. the agent works: it runs the product's scripts in the project (the boundary sync, the scaffolds, the turn-end
#      declaration) and writes files;
#   4. the host writes the assistant's reply;
#   5. the turn-end hook (Stop) runs.
# Each hook is run as the host runs it: the command the deployer wrote, with the host's own payload on standard input.
# The payloads are the recorded ones under tests/fixtures/hook-payloads, with the session, the paths, the message id and
# the text replaced.
#
# What the driver never does: it writes no record of Specrew's (no session record, no crossing, no approval). An approval
# exists only because the human's line went through the prompt hook. Whether an approval was OPENED is read from the
# pending-verdict artifact and the stored crossing, never from a sync's "success" field; a preflight-only success is never
# read as proof that the sync passes.
#
# The lint step of the boundary sync runs as the product runs it (npx markdownlint-cli on the files changed since the last
# commit). The walk commits before every sync, as the agent guidance says, so the step has nothing to repair.
#
# No real host or reviewer program can start. New-SpecrewWalk writes a stand-in for `claude` and for `codex`
# (tests/support/reviewer-stub.ps1), gives the walk a PATH with no other reviewer on it, and proves with the review
# runtime's own resolver that both names resolve to the stand-in, before anything runs. Started as a reviewer, the
# stand-in answers as a reviewer that found nothing: it writes the candidate result where the prompt says. Asked for its
# version, it prints one. Every start is written to a file the suite can read.
#
# The home: New-SpecrewWalk enters a private home (tests/support/private-test-home.ps1) and points USERPROFILE, HOME, the
# hosts' own home variables, the user profile file and the temp folder into the walk's own folder. Close-SpecrewWalk puts
# every value back and removes the folders; call it from a finally block.
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'private-test-home.ps1')
. (Join-Path $PSScriptRoot 'reviewer-stub.ps1')

function Get-SpecrewWalkEncoding { return [Text.UTF8Encoding]::new($false) }   # UTF-8 without a byte order mark

function New-SpecrewWalk {
    param(
        [Parameter(Mandatory)][string]$RepoRoot,
        [Parameter(Mandatory)][ValidateSet('claude', 'codex')][string]$HostKind,
        [string]$Label = 'walk'
    )
    $work = Join-Path ([IO.Path]::GetTempPath()) ('specrew-walk-' + ($Label -replace '[^A-Za-z0-9-]', '-') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    [IO.Directory]::CreateDirectory($work) | Out-Null
    $work = (Resolve-Path -LiteralPath $work).Path
    $saved = @{}
    $names = @('PATH', 'USERPROFILE', 'HOME', 'TEMP', 'TMP', 'TMPDIR', 'SPECREW_MODULE_PATH', 'CLAUDE_CONFIG_DIR', 'CODEX_HOME', 'CLAUDE_PROJECT_DIR', 'SPECREW_USER_PROFILE_PATH', 'SPECREW_SKIP_UPDATE_CHECK')
    foreach ($name in $names) { $saved[$name] = [Environment]::GetEnvironmentVariable($name) }
    $privateHome = Enter-SpecrewPrivateTestHome -Label ('walk-' + $Label)
    $walk = [pscustomobject]@{
        RepoRoot     = $RepoRoot
        Work         = $work
        Root         = (Join-Path $work 'project')
        HostKind     = $HostKind
        Transcript   = (Join-Path $work "conversation-$HostKind.jsonl")
        Session      = [guid]::NewGuid().ToString()
        Scripts      = '.specify/extensions/specrew-speckit/scripts'
        FeatureRef   = ''
        Token        = ''
        TurnId       = ''
        Reviewer     = (Join-Path $work 'reviewer')
        ReviewerLog  = (Join-Path $work 'reviewer-started.txt')
        HookCommands = @{}
        HookTimes    = [Collections.Generic.List[object]]::new()
        Steps        = [Collections.Generic.List[object]]::new()
        PrivateHome  = $privateHome
        SavedEnv     = $saved
        Clock        = [DateTimeOffset]::UtcNow
    }
    $built = $false
    try {
        Install-SpecrewWalkReviewerStandIn -Walk $walk
        $env:PATH = Get-SpecrewTestReviewerSafePath -StubDirectory $walk.Reviewer
        Assert-SpecrewTestReviewerStubResolves -StubDirectory $walk.Reviewer -Path $env:PATH -CommandName @('claude', 'codex') -RepoRoot $RepoRoot
        $env:USERPROFILE = $privateHome.Path; $env:HOME = $privateHome.Path
        $env:CLAUDE_CONFIG_DIR = Join-Path $privateHome.Path '.claude'; $env:CODEX_HOME = Join-Path $privateHome.Path '.codex'
        $privateTemp = Join-Path $work 'tmp'; [IO.Directory]::CreateDirectory($privateTemp) | Out-Null
        $env:TEMP = $privateTemp; $env:TMP = $privateTemp; $env:TMPDIR = $privateTemp
        $env:SPECREW_MODULE_PATH = $RepoRoot
        $env:SPECREW_USER_PROFILE_PATH = Join-Path $work 'user-profile.yml'
        $env:SPECREW_SKIP_UPDATE_CHECK = '1'

        $root = $walk.Root
        $env:CLAUDE_PROJECT_DIR = $root
        foreach ($directory in '.specrew', '.squad', '.github/agents', '.specify/extensions') { [IO.Directory]::CreateDirectory((Join-Path $root $directory)) | Out-Null }
        Copy-Item -LiteralPath (Join-Path $RepoRoot 'extensions/specrew-speckit') -Destination (Join-Path $root '.specify/extensions/specrew-speckit') -Recurse
        foreach ($folder in 'scripts', 'templates') { Copy-Item -LiteralPath (Join-Path $RepoRoot ".specify/$folder") -Destination (Join-Path $root ".specify/$folder") -Recurse }
        $version = [string](Import-PowerShellDataFile -LiteralPath (Join-Path $RepoRoot 'Specrew.psd1')).ModuleVersion
        $files = [ordered]@{
            '.specrew/config.yml'           = "project_name: walk`nspecrew_version: `"$version`"`nbootstrap_date: `"2026-01-01`"`n"
            '.squad/team.md'                = "# Team`n"
            '.squad/config.json'            = "{}`n"
            '.squad/decisions.md'           = "# Decisions`n"
            '.github/agents/squad.agent.md' = "# Squad Agent`n"
            'README.md'                     = "# Walk`n"
        }
        foreach ($entry in $files.GetEnumerator()) { [IO.File]::WriteAllText((Join-Path $root $entry.Key), $entry.Value, (Get-SpecrewWalkEncoding)) }
        # Two steps of init, by the functions init calls for them: the project's verification plan, and the ignore
        # patterns for the files of one session.
        $initSteps = ". '$(Join-Path $RepoRoot 'scripts/internal/continuous-co-review/verification-plan-materializer.ps1')'; " +
        "`$result = Invoke-ContinuousCoReviewVerificationPlanMaterialization -RepoRoot '$root'; Write-Host ('verification plan: {0}, {1}' -f `$result.state, `$result.action); " +
        ". '$(Join-Path $RepoRoot 'scripts/internal/file-classification.ps1')'; `$added = @(Update-GitignoreForSession -ProjectRoot '$root'); Write-Host ('ignore patterns added: {0}' -f `$added.Count)"
        $prepared = Invoke-SpecrewWalkStep -Walk $walk -Name 'init-steps' -Executable 'pwsh' -Arguments @('-NoProfile', '-NonInteractive', '-Command', $initSteps)
        if ($prepared.ExitCode -ne 0 -or -not (Test-Path -LiteralPath (Join-Path $root '.specrew/verification-plan.json')) -or -not (Test-Path -LiteralPath (Join-Path $root '.gitignore'))) {
            throw "the walk project got no verification plan or no ignore file:`n$($prepared.Text)"
        }
        $null = & git init -q -b main $root 2>&1
        foreach ($setting in @(@('core.autocrlf', 'false'), @('user.email', 'walk@example.invalid'), @('user.name', 'walk'))) { $null = & git -C $root config $setting[0] $setting[1] 2>&1 }
        $null = & git -C $root add -A 2>&1
        $null = & git -C $root commit -q -m 'chore: a new project' 2>&1
        if ($LASTEXITCODE -ne 0) { throw "the walk project's first commit failed in $root" }
        [IO.File]::WriteAllText($walk.Transcript, '', (Get-SpecrewWalkEncoding))

        $start = Invoke-SpecrewWalkStep -Walk $walk -Name 'start' -Executable 'pwsh' -Arguments @('-NoProfile', '-NonInteractive', '-File', (Join-Path $RepoRoot 'scripts/specrew-start.ps1'),
            '-ProjectPath', $root, '-NoLaunch', '-HostKind', $HostKind, '-SkipUpdateCheck')
        if ($start.ExitCode -ne 0) { throw "specrew start (no launch) ended with $($start.ExitCode) in the walk project:`n$($start.Text)" }
        $deploy = Invoke-SpecrewWalkStep -Walk $walk -Name 'deploy-hooks' -Executable 'pwsh' -Arguments @('-NoProfile', '-NonInteractive', '-File', (Join-Path $RepoRoot 'scripts/internal/deploy-refocus-hooks.ps1'),
            '-ProjectPath', $root, '-HostKind', $HostKind, '-UserHomeOverride', $privateHome.Path)
        if ($deploy.ExitCode -ne 0) { throw "the hook deployer ended with $($deploy.ExitCode) in the walk project:`n$($deploy.Text)" }
        $hookFile = if ($HostKind -eq 'claude') { Join-Path $root '.claude/settings.local.json' } else { Join-Path $privateHome.Path '.codex/hooks.json' }
        $hooks = (Get-Content -LiteralPath $hookFile -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 30).hooks
        foreach ($eventName in 'SessionStart', 'UserPromptSubmit', 'Stop') {
            $commands = @(@($hooks.$eventName) | ForEach-Object { @($_.hooks) | ForEach-Object { [string]$_.command } } | Where-Object { $_ })
            if ($commands.Count -ne 1) { throw "the deployer wrote $($commands.Count) commands for $eventName in $hookFile; the walk expects one" }
            $walk.HookCommands[$eventName] = $commands[0]
        }
        $commit = Invoke-SpecrewWalkCommit -Walk $walk -Message 'chore: specrew start'
        if ($commit.ExitCode -ne 0) { throw "the commit after specrew start failed:`n$($commit.Text)" }
        $null = Invoke-SpecrewWalkHook -Walk $walk -HookEvent SessionStart
        $built = $true
        return $walk
    }
    finally {
        # A walk that could not be built leaves nothing behind. A built walk is closed by its caller, in a finally block.
        if (-not $built) { Exit-SpecrewPrivateTestHome $privateHome; $walk.PrivateHome = $null; Close-SpecrewWalk $walk }
    }
}

function Install-SpecrewWalkReviewerStandIn {
    # Writes the stand-in for `claude` and `codex` into the walk's own folder. The body runs under Windows PowerShell on
    # Windows (the one shim shape the review runtime starts) and under pwsh elsewhere.
    param($Walk)
    $names = @('claude', 'codex')
    $null = New-SpecrewTestReviewerStub -Directory $Walk.Reviewer -Marker $Walk.ReviewerLog -CommandName $names -ExitCode 0
    $body = @'
$ErrorActionPreference = 'Stop'
$name = '{name}'
$shown = @($args | ForEach-Object { $text = [string]$_; if ($text.Length -gt 40) { $text.Substring(0, 40) + '...' } else { $text } }) -join ' '
Add-Content -LiteralPath '{log}' -Value ($name + ' ' + $shown)
if ($args -contains '--version') { Write-Output '0.0.0 (lifecycle walk stand-in)'; exit 0 }
$prompt = ''
if ($name -eq 'claude' -and $args -contains '-p') { $prompt = [Console]::In.ReadToEnd() }
elseif ($name -eq 'codex' -and $args.Count -gt 1 -and [string]$args[0] -eq 'exec') { $prompt = [string]$args[-1] }
if ([string]::IsNullOrWhiteSpace($prompt)) { exit 0 }
$path = [regex]::Match($prompt, '(?ms)Write the candidate directly to this exact path:\s*\r?\n(?<v>[^\r\n]+)').Groups['v'].Value.Trim()
$run = [regex]::Match($prompt, '(?m)^run_id\s*=\s*"(?<v>[^"]+)"\s*$').Groups['v'].Value
$digest = [regex]::Match($prompt, '(?m)^target_digest\s*=\s*"(?<v>[^"]+)"\s*$').Groups['v'].Value
if (-not $path -or -not $run -or -not $digest) { Add-Content -LiteralPath '{log}' -Value ($name + ' could not read the prompt'); exit 42 }
$json = '{"schema_version":"1.0","run_id":"' + $run + '","target_digest":"' + $digest + '","completion":"complete","verdict":"pass","summary":"No findings.","findings":[],"examined_paths":["greet.ps1"]}'
[IO.File]::WriteAllText($path, $json, (New-Object Text.UTF8Encoding($false)))
Add-Content -LiteralPath '{log}' -Value ($name + ' wrote a candidate result for ' + $run)
exit 0
'@
    foreach ($name in $names) {
        $script = Join-Path $Walk.Reviewer "$name.ps1"
        [IO.File]::WriteAllText($script, $body.Replace('{name}', $name).Replace('{log}', $Walk.ReviewerLog.Replace("'", "''")), (Get-SpecrewWalkEncoding))
        if (-not $IsWindows) {
            $launcher = Join-Path $Walk.Reviewer $name
            [IO.File]::WriteAllText($launcher, ("#!/bin/sh`nexec pwsh -NoProfile -NonInteractive -File '{0}' `"`$@`"`n" -f $script), (Get-SpecrewWalkEncoding))
            $null = & chmod +x $launcher
        }
    }
}

function Close-SpecrewWalk {
    param($Walk)
    if ($null -eq $Walk) { return }
    if ($null -ne $Walk.PrivateHome) { Exit-SpecrewPrivateTestHome $Walk.PrivateHome; $Walk.PrivateHome = $null }
    foreach ($name in $Walk.SavedEnv.Keys) {
        if ($null -eq $Walk.SavedEnv[$name]) { Remove-Item "Env:$name" -ErrorAction SilentlyContinue } else { [Environment]::SetEnvironmentVariable($name, [string]$Walk.SavedEnv[$name]) }
    }
    if (Test-Path -LiteralPath $Walk.Work) { Remove-Item -LiteralPath $Walk.Work -Recurse -Force -ErrorAction SilentlyContinue }
}

function Add-SpecrewWalkHostRecord {
    # What the HOST writes into its conversation file. Each record's time is later than the one before it.
    param($Walk, [string]$MessageId, [Parameter(Mandatory)][ValidateSet('user', 'assistant')][string]$Role, [Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    $now = [DateTimeOffset]::UtcNow
    if ($now -le $Walk.Clock) { $now = $Walk.Clock.AddMilliseconds(5) }
    $Walk.Clock = $now
    $stamp = $now.ToString('yyyy-MM-ddTHH:mm:ss.fffZ')
    $records = switch ($Walk.HostKind) {
        'codex' {
            if ($Role -eq 'user') { [ordered]@{ timestamp = $stamp; type = 'turn_context'; payload = [ordered]@{ turn_id = $MessageId } } }
            [ordered]@{ timestamp = $stamp; type = 'response_item'; payload = [ordered]@{ type = 'message'; role = $Role
                    content = @([ordered]@{ type = $(if ($Role -eq 'user') { 'input_text' } else { 'output_text' }); text = $Text })
                }
            }
        }
        'claude' {
            if ($Role -eq 'user') {
                [ordered]@{ type = 'user'; uuid = [guid]::NewGuid().ToString(); promptId = $MessageId; sessionId = $Walk.Session; timestamp = $stamp
                    origin = [ordered]@{ kind = 'human' }; turnOrigin = 'human'; promptSource = 'typed'; message = [ordered]@{ role = 'user'; content = $Text }
                }
            }
            else {
                [ordered]@{ type = 'assistant'; uuid = [guid]::NewGuid().ToString(); sessionId = $Walk.Session; timestamp = $stamp
                    message = [ordered]@{ role = 'assistant'; content = @([ordered]@{ type = 'text'; text = $Text }) }
                }
            }
        }
    }
    foreach ($record in @($records)) { [IO.File]::AppendAllText($Walk.Transcript, (($record | ConvertTo-Json -Compress -Depth 10) + "`n"), (Get-SpecrewWalkEncoding)) }
}

function Invoke-SpecrewWalkHook {
    # One hook, as the host runs it: the command the deployer wrote, with the host's recorded payload on standard input.
    # Returns its exit state and what it wrote, and records its time.
    param($Walk, [Parameter(Mandatory)][ValidateSet('SessionStart', 'UserPromptSubmit', 'Stop')][string]$HookEvent, [string]$TurnId = '', [string]$Text = '', [switch]$StopHookActive)
    $fixture = @{ SessionStart = 'tui-sessionstart-startup.json'; UserPromptSubmit = 'tui-userpromptsubmit-typed.json'; Stop = 'tui-stop.json' }[$HookEvent]
    $payload = Get-Content -LiteralPath (Join-Path $Walk.RepoRoot "tests/fixtures/hook-payloads/$($Walk.HostKind)/$fixture") -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 30
    $payload.session_id = $Walk.Session
    $payload.transcript_path = $Walk.Transcript
    $payload.cwd = $Walk.Root
    if ($payload.PSObject.Properties['scratchpad_dir']) { $payload.scratchpad_dir = Join-Path $Walk.Work 'tmp' }
    $idName = if ($Walk.HostKind -eq 'claude') { 'prompt_id' } else { 'turn_id' }
    if ($payload.PSObject.Properties[$idName]) { $payload.$idName = $TurnId }
    if ($HookEvent -eq 'UserPromptSubmit') { $payload.prompt = $Text }
    if ($HookEvent -eq 'Stop' -and $payload.PSObject.Properties['last_assistant_message']) { $payload.last_assistant_message = $Text }
    if ($HookEvent -eq 'Stop' -and $payload.PSObject.Properties['stop_hook_active']) { $payload.stop_hook_active = [bool]$StopHookActive }
    $bytes = (Get-SpecrewWalkEncoding).GetBytes(($payload | ConvertTo-Json -Compress -Depth 30))

    $tokens = [Collections.Generic.List[string]]::new()
    foreach ($match in [regex]::Matches([string]$Walk.HookCommands[$HookEvent], '"((?:[^"\\]|\\.)*)"|(\S+)')) {
        if ($match.Groups[1].Success) { $tokens.Add($match.Groups[1].Value.Replace('\"', '"')) } else { $tokens.Add($match.Groups[2].Value) }
    }
    $info = [Diagnostics.ProcessStartInfo]::new()
    $info.FileName = $tokens[0]
    foreach ($argument in $tokens[1..($tokens.Count - 1)]) { $info.ArgumentList.Add($argument) }
    $info.WorkingDirectory = $Walk.Root
    $info.UseShellExecute = $false; $info.CreateNoWindow = $true
    $info.RedirectStandardInput = $true; $info.RedirectStandardOutput = $true; $info.RedirectStandardError = $true
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $process = [Diagnostics.Process]::Start($info)
    $outTask = $process.StandardOutput.ReadToEndAsync(); $errTask = $process.StandardError.ReadToEndAsync()
    $process.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length); $process.StandardInput.Close()
    if (-not $process.WaitForExit(300000)) { $process.Kill($true); throw "the $HookEvent hook did not end within 300 seconds" }
    $out = ($outTask.Result -replace '\x1b\[[0-9;]*m', ''); $err = ($errTask.Result -replace '\x1b\[[0-9;]*m', '')
    $Walk.HookTimes.Add([pscustomobject]@{ Event = $HookEvent; Milliseconds = [int]$watch.Elapsed.TotalMilliseconds; ExitCode = $process.ExitCode })
    return [pscustomobject]@{ ExitCode = $process.ExitCode; Text = $out; Error = $err; Lines = @(($out + "`n" + $err) -split "`r?`n") }
}

function Invoke-SpecrewWalkStep {
    # One step of the agent: a product script or a git command, run in the project as the agent's shell runs it.
    param($Walk, [Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][string]$Executable, [string[]]$Arguments = @())
    Push-Location -LiteralPath $Walk.Root
    try {
        $out = @(& $Executable @Arguments 2>&1 | ForEach-Object { ([string]$_) -replace '\x1b\[[0-9;]*m', '' })
        $code = $LASTEXITCODE
    }
    finally { Pop-Location }
    $step = [pscustomobject]@{ Name = $Name; ExitCode = $code; Lines = $out; Text = ($out -join "`n") }
    $Walk.Steps.Add($step)
    return $step
}

function Invoke-SpecrewWalkScript {
    # A deployed script of the project, by its file name without the extension.
    param($Walk, [Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][string]$Script, [string[]]$Arguments = @())
    return (Invoke-SpecrewWalkStep -Walk $Walk -Name $Name -Executable 'pwsh' -Arguments (@('-NoProfile', '-NonInteractive', '-File', "$($Walk.Scripts)/$Script.ps1") + $Arguments))
}

function Invoke-SpecrewWalkSync {
    # The boundary sync, as the agent runs it. Its exit state is returned; what it OPENED is read by Get-SpecrewWalkRecords.
    param($Walk, [Parameter(Mandatory)][string]$Boundary, [string]$IterationNumber = '', [switch]$PreflightOnly)
    $arguments = @('-ProjectPath', '.', '-BoundaryType', $Boundary, '-FeatureRef', $Walk.FeatureRef)
    if ($IterationNumber) { $arguments += @('-IterationNumber', $IterationNumber) }
    if ($PreflightOnly) { $arguments += '-PreflightOnly' }
    return (Invoke-SpecrewWalkScript -Walk $Walk -Name "sync-$Boundary" -Script 'sync-boundary-state' -Arguments $arguments)
}

function Write-SpecrewWalkFile {
    param($Walk, [Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    $full = Join-Path $Walk.Root $Path
    [IO.Directory]::CreateDirectory((Split-Path -Parent $full)) | Out-Null
    [IO.File]::WriteAllText($full, ($Text -replace "`r`n", "`n"), (Get-SpecrewWalkEncoding))
}

function Read-SpecrewWalkFile {
    param($Walk, [Parameter(Mandatory)][string]$Path)
    return ([IO.File]::ReadAllText((Join-Path $Walk.Root $Path)) -replace "`r`n", "`n")
}

function Invoke-SpecrewWalkCommit {
    param($Walk, [Parameter(Mandatory)][string]$Message)
    $null = Invoke-SpecrewWalkStep -Walk $Walk -Name 'git-add' -Executable 'git' -Arguments @('add', '-A')
    return (Invoke-SpecrewWalkStep -Walk $Walk -Name 'commit' -Executable 'git' -Arguments @('commit', '-q', '-m', $Message))
}

function Get-SpecrewWalkRecords {
    # The stored records an expectation may read. Nothing here comes from a program's printed words.
    param($Walk)
    $contextPath = Join-Path $Walk.Root '.specrew/start-context.json'
    $enforcement = $null
    if (Test-Path -LiteralPath $contextPath) {
        $context = Get-Content -LiteralPath $contextPath -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 30
        if ($context.PSObject.Properties['boundary_enforcement']) { $enforcement = $context.boundary_enforcement }
    }
    $get = { param($Object, [string]$Name) if ($null -ne $Object -and $Object.PSObject.Properties[$Name]) { $Object.$Name } else { $null } }
    $history = @(if ($null -ne $enforcement) { @(& $get $enforcement 'verdict_history') | Where-Object { $null -ne $_ } })
    $crossing = & $get $enforcement 'pending_crossing'
    $stopPath = Join-Path $Walk.Root '.specrew/runtime/pending-verdict-stop.md'
    $marker = ''
    if (Test-Path -LiteralPath $stopPath) {
        $marker = [regex]::Match([IO.File]::ReadAllText($stopPath), '<!--\s*SPECREW-VERDICT-BOUNDARY:[^\r\n]*-->').Value
    }
    return [pscustomobject]@{
        HasContext      = ($null -ne $enforcement)
        LastAuthorized  = [string](& $get $enforcement 'last_authorized_boundary')
        PendingBoundary = [string](& $get $enforcement 'pending_next_boundary')
        PendingCrossing = $crossing
        PendingTo       = [string](& $get $crossing 'to_boundary')
        History         = @($history | ForEach-Object { [string]$_.to_boundary })
        Newest          = $(if ($history.Count -gt 0) { $history[-1] } else { $null })
        StopArtifact    = (Test-Path -LiteralPath $stopPath)
        Marker          = $marker
    }
}

function Start-SpecrewWalkTurn {
    # Steps 1 and 2 of a turn: the human's line reaches the prompt hook, then the host writes it.
    param($Walk, [Parameter(Mandatory)][string]$Line)
    $Walk.TurnId = [guid]::NewGuid().ToString()
    $prompt = Invoke-SpecrewWalkHook -Walk $Walk -HookEvent UserPromptSubmit -TurnId $Walk.TurnId -Text $Line
    Add-SpecrewWalkHostRecord -Walk $Walk -MessageId $Walk.TurnId -Role user -Text $Line
    $token = [regex]::Match($prompt.Text, '\[specrew-turn\][^\r\n]*?-Token\s+([0-9a-f]{16,})')
    $Walk.Token = if ($token.Success) { $token.Groups[1].Value } else { '' }
    return [pscustomobject]@{ TurnId = $Walk.TurnId; Prompt = $prompt; Line = $Line }
}

function Complete-SpecrewWalkTurn {
    # Steps 4 and 5: the agent declares the turn's end, the host writes the reply, the turn-end hook runs. In the reply,
    # {declared} is replaced with what the turn-end script returned (the response lines and the marker of a boundary stop).
    param($Walk, [Parameter(Mandatory)][ValidateSet('boundary', 'in-flight', 'conversational')][string]$Kind, [Parameter(Mandatory)][string]$Reply, [string]$Summary = 'the walk', [string]$Pending = '')
    $arguments = @('-Kind', $Kind, '-Summary', $Summary)
    if ($Pending) { $arguments += @('-Pending', $Pending) }
    if ($Walk.Token) { $arguments += @('-Token', $Walk.Token) }
    $declared = Invoke-SpecrewWalkScript -Walk $Walk -Name 'turn-end' -Script 'declare-turn-end' -Arguments $arguments
    $text = $Reply.Replace('{declared}', $declared.Text)
    Add-SpecrewWalkHostRecord -Walk $Walk -MessageId '' -Role assistant -Text $text
    $stop = Invoke-SpecrewWalkHook -Walk $Walk -HookEvent Stop -TurnId $Walk.TurnId -Text $text
    # A blocked turn end, as the host and the agent handle it: the host gives the agent the hook's reason, the agent
    # replies again, and the turn-end hook runs again. Where the reason gives words to say to the human and nothing else,
    # the agent says exactly those words. Any other reason is left for the suite to read.
    $blocks = [Collections.Generic.List[string]]::new()
    while ($blocks.Count -lt 2) {
        $reason = Get-SpecrewWalkBlockReason -Text $stop.Text
        if (-not $reason) { break }
        $blocks.Add($reason)
        $words = [regex]::Match($reason, '(?s)add nothing else to it:\s*\n\s*\n(?<words>.+)$')
        if (-not $words.Success) { break }
        $again = $words.Groups['words'].Value.Trim()
        Add-SpecrewWalkHostRecord -Walk $Walk -MessageId '' -Role assistant -Text $again
        $stop = Invoke-SpecrewWalkHook -Walk $Walk -HookEvent Stop -TurnId $Walk.TurnId -Text $again -StopHookActive
    }
    return [pscustomobject]@{ Declared = $declared; Reply = $text; Stop = $stop; Blocks = @($blocks) }
}

function Get-SpecrewWalkBlockReason {
    # The reason of a turn-end hook's block, or nothing when the hook let the turn end.
    param([AllowEmptyString()][string]$Text)
    foreach ($line in @($Text -split "`r?`n")) {
        if (-not $line.TrimStart().StartsWith('{')) { continue }
        try { $answer = $line | ConvertFrom-Json -Depth 20 } catch { continue }
        if ($answer.PSObject.Properties['decision'] -and [string]$answer.decision -eq 'block' -and $answer.PSObject.Properties['reason']) { return [string]$answer.reason }
    }
    return ''
}
