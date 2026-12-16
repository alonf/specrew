[CmdletBinding()]
param()

# B5F-039 / B5F-042 follow-up (maintainer ruling 2026-11-11): a private home for this run, so no hook file is written
# into the real home and no other suite's review preflight sees a change (tests/support/private-test-home.ps1).
. (Join-Path $PSScriptRoot '../support/private-test-home.ps1')
$privateTestHome = Enter-SpecrewPrivateTestHome -Label 'start-command'
try {


Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Dry run 49910714192 stopped this file at its limit, and nothing in the output showed whether the case it was in was slow
# or stuck. Each PASS line now carries the time since the one before it and since the start.
$script:fileWatch = [Diagnostics.Stopwatch]::StartNew()
$script:lastPassSeconds = 0.0

function Write-Pass {
    param([string]$Message)
    $now = $script:fileWatch.Elapsed.TotalSeconds
    Write-Host ([string]::Format([cultureinfo]::InvariantCulture, 'PASS: {0} [{1:F1} s, at {2:F1} s]', $Message, ($now - $script:lastPassSeconds), $now)) -ForegroundColor Green
    $script:lastPassSeconds = $now
}

function Write-Fail {
    param([string]$Message)
    Write-Host "FAIL: $Message" -ForegroundColor Red
}

function Write-Skip {
    param([string]$Message)
    Write-Host "SKIP: $Message" -ForegroundColor Yellow
}

function Invoke-TestScript {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ScriptPath,
        [Parameter(Mandatory = $true)]
        [string[]]$ArgumentList
    )

    $output = @(& pwsh -NoProfile -ExecutionPolicy Bypass -File $ScriptPath @ArgumentList 2>&1)
    return @{
        Output = @($output | ForEach-Object { [string]$_ })
        ExitCode = $LASTEXITCODE
    }
}

function Invoke-TestCommand {
    param([string]$Command)

    $output = @(& pwsh -NoProfile -ExecutionPolicy Bypass -Command $Command 2>&1)
    return @{
        Output = @($output | ForEach-Object { [string]$_ })
        ExitCode = $LASTEXITCODE
    }
}

function Assert-Contains {
    param(
        [string]$Content,
        [string]$Pattern,
        [string]$FailureMessage
    )

    if ($Content -notmatch $Pattern) {
        Write-Fail $FailureMessage
        return $false
    }

    return $true
}

function Get-FunctionDefinitionsText {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,
        [Parameter(Mandatory = $true)]
        [string[]]$FunctionNames
    )

    $tokens = $null
    $parseErrors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$tokens, [ref]$parseErrors)
    if ($parseErrors.Count -gt 0) {
        throw ("Failed to parse function definitions from {0}: {1}" -f $Path, ($parseErrors | ForEach-Object { $_.Message } | Select-Object -First 1))
    }

    foreach ($functionName in $FunctionNames) {
        $functionAst = $ast.Find(
            {
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                $node.Name -eq $functionName
            },
            $true
        )

        if ($null -eq $functionAst) {
            throw ("Failed to locate function '{0}' in {1}" -f $functionName, $Path)
        }

        $functionAst.Extent.Text
    }
}

$repoRoot = (Resolve-Path (Join-Path -Path $PSScriptRoot -ChildPath '..\..')).Path
$entryScript = Join-Path -Path $repoRoot -ChildPath 'scripts\specrew.ps1'
$startScript = Join-Path -Path $repoRoot -ChildPath 'scripts\specrew-start.ps1'
$initScript = Join-Path -Path $repoRoot -ChildPath 'scripts\specrew-init.ps1'
. (Join-Path -Path $repoRoot -ChildPath 'tests/support/reviewer-stub.ps1')

foreach ($requiredScript in @($entryScript, $startScript, $initScript)) {
    if (-not (Test-Path -LiteralPath $requiredScript -PathType Leaf)) {
        Write-Fail "Missing required script: $requiredScript"
        exit 1
    }
}

$missingTools = @()
if (-not (Get-Command -Name 'specify' -ErrorAction SilentlyContinue)) {
    $missingTools += 'specify'
}
if (-not (Get-Command -Name 'squad' -ErrorAction SilentlyContinue)) {
    $missingTools += 'squad'
}

if ($missingTools.Count -gt 0) {
    Write-Skip ("Start command tests require tools not available in this environment: {0}" -f ($missingTools -join ', '))
    exit 0
}

# B4F-120: a per-run folder under the system temp folder, never inside this repository. Two suites run this script
# (it and start-command-non-interactive-first-run); sharing one folder let one delete the other's .git mid-init, and the
# greenfield bootstrap then committed the enclosing repository.
$scratchRoot = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath ('specrew-start-command-' + [guid]::NewGuid().ToString('N').Substring(0, 12))
$projectRoot = Join-Path -Path $scratchRoot -ChildPath 'project'

if (Test-Path -Path $scratchRoot) {
    Remove-Item -Path $scratchRoot -Recurse -Force
}

$null = New-Item -Path $projectRoot -ItemType Directory -Force

$gitInitOutput = @(& git -C $projectRoot init --quiet 2>&1)
if ($LASTEXITCODE -ne 0) {
    foreach ($line in $gitInitOutput) {
        Write-Host $line
    }
    Write-Fail "Failed to initialize git repository in scratch project: $projectRoot"
    exit 1
}

Write-Host "Initializing Specrew project..."
$initResult = Invoke-TestScript -ScriptPath $initScript -ArgumentList @('-ProjectPath', $projectRoot, '-Force', '-NoAgents')
if ($initResult.ExitCode -ne 0) {
    Write-Host "Bootstrap output:"
    foreach ($line in $initResult.Output) {
        Write-Host $line
    }
    Write-Fail "Bootstrap failed"
    exit 1
}

Write-Pass "Bootstrap completed successfully"

Write-Host "`nTest 1: start command help advertises the new flow"
$helpResult = Invoke-TestScript -ScriptPath $entryScript -ArgumentList @('start', '--help')
if ($helpResult.ExitCode -ne 0) {
    Write-Fail "specrew start --help failed"
    exit 1
}

$helpOutput = $helpResult.Output -join "`n"
if (-not (Assert-Contains -Content $helpOutput -Pattern 'specrew start' -FailureMessage 'Help output does not describe the start command.')) {
    exit 1
}
if (-not (Assert-Contains -Content $helpOutput -Pattern 'prompt-approvals' -FailureMessage 'Help output does not describe the prompt-approvals option.')) {
    exit 1
}
if (-not (Assert-Contains -Content $helpOutput -Pattern 'new-window' -FailureMessage 'Help output does not describe the new-window option.')) {
    exit 1
}
if (-not (Assert-Contains -Content $helpOutput -Pattern 'same-window' -FailureMessage 'Help output does not describe the same-window option.')) {
    exit 1
}
Write-Pass "Help output includes specrew start"

Write-Host "`nTest 1aa: display-path helpers trim both path separators"
Invoke-Expression ((Get-FunctionDefinitionsText -Path $startScript -FunctionNames @('Get-DisplayRelativePath', 'Get-DisplayPathFromProjectRoot')) -join "`n`n")
$projectRelativeDisplayPath = '.specrew{0}last-start-prompt.md' -f [System.IO.Path]::DirectorySeparatorChar
$windowsDisplayPath = Get-DisplayPathFromProjectRoot -ResolvedProjectPath $projectRoot -Path (Join-Path -Path $projectRoot -ChildPath '.specrew\last-start-prompt.md')
if ($windowsDisplayPath -ne $projectRelativeDisplayPath) {
    Write-Fail ("Get-DisplayPathFromProjectRoot returned the wrong project-relative path: {0}" -f $windowsDisplayPath)
    exit 1
}
$linuxDisplayPath = Get-DisplayRelativePath -ProjectRoot '/repo/project/' -ResolvedPath '/repo/project/.specrew/last-start-prompt.md'
if ($linuxDisplayPath -ne '.specrew/last-start-prompt.md') {
    Write-Fail ("Get-DisplayRelativePath returned the wrong Linux-style relative path: {0}" -f $linuxDisplayPath)
    exit 1
}
if ($linuxDisplayPath -match '^/\.specrew/') {
    Write-Fail ("Linux-style display path still looks absolute: {0}" -f $linuxDisplayPath)
    exit 1
}
Write-Pass "Display-path helpers trim both slash styles"

Write-Host "`nTest 1b: entry wrapper preserves the same terminal for start"
$entryScriptContent = Get-Content -LiteralPath $entryScript -Raw -Encoding UTF8
$nestedStartDispatchPattern = [regex]::Escape('& pwsh -NoProfile -ExecutionPolicy Bypass -File $startScript')
if ($entryScriptContent -match $nestedStartDispatchPattern) {
    Write-Fail "specrew.ps1 still shells out to a nested pwsh process for start, which breaks interactive Copilot attachment."
    exit 1
}
Write-Pass "Entry wrapper dispatches start in-process"

Write-Host "`nTest 1bb: start command avoids inline native host invocation on Windows + applies --allow-all via the per-host flag-translation layer (F-040)"
$startScriptContent = Get-Content -LiteralPath $startScript -Raw -Encoding UTF8

# Pattern 1: Same-window launch still wraps in pwsh process (unchanged by F-040)
$sameWindowProcessLaunchPattern = 'if \(\$SameWindow\)\s*\{\s*\$process = Start-Process -FilePath ''pwsh''.*-NoNewWindow -PassThru -Wait'
if ($startScriptContent -notmatch $sameWindowProcessLaunchPattern) {
    Write-Fail "specrew-start.ps1 does not use a separate pwsh process for same-window host launch on Windows."
    exit 1
}

# Pattern 2 (Phase B/C refactor 2026-05-24 update): --allow-all is now applied via the per-host
# package layer. The legacy switch arm moved from scripts/internal/host-flag-translation.ps1 to
# hosts/copilot/handlers.ps1 ConvertTo-CopilotFlag. Verify the Copilot --allow-all → --allow-all
# mapping exists there. The shim file scripts/internal/host-flag-translation.ps1 now delegates
# to Invoke-HostHandler — its job is dispatch, not the mapping table.
$repoRoot = Resolve-Path (Join-Path (Split-Path $startScript -Parent) '..')
$copilotHandlersPath = Join-Path $repoRoot 'hosts\copilot\handlers.ps1'
if (-not (Test-Path -LiteralPath $copilotHandlersPath -PathType Leaf)) {
    Write-Fail "Per-host package missing: $copilotHandlersPath. Phase B handler extraction not in place."
    exit 1
}
$copilotHandlersContent = Get-Content -LiteralPath $copilotHandlersPath -Raw -Encoding UTF8
$copilotAllowAllMapping = "(?ms)'--allow-all'\s*\{\s*return\s+\[pscustomobject\]@\{\s*Args\s*=\s*@\('--allow-all'\)"
if ($copilotHandlersContent -notmatch $copilotAllowAllMapping) {
    Write-Fail "hosts/copilot/handlers.ps1 ConvertTo-CopilotFlag no longer maps --allow-all → --allow-all (per-host package broken)."
    exit 1
}

# Pattern 3 (F-040 update): the Windows embedded launchScript template now uses a $launchArgs
# array passed to the resolved host binary, not an inline $allowAllSnippet. Verify the new shape.
$windowsLaunchArgsPattern = "(?ms)\`$launchArgsLiteral\s*=.*?\`$launchArgs\s*=\s*@\(\{1\}\).*?&\s*'\{2\}'\s*@launchArgs"
if ($startScriptContent -notmatch $windowsLaunchArgsPattern) {
    Write-Fail "specrew-start.ps1 Windows launchScript template no longer embeds the host launch args array (regression of F-040 per-host dispatch)."
    exit 1
}

# Pattern 4 (F-040 new): Get-SpecrewHostLaunchInvocation is the canonical builder
if ($startScriptContent -notmatch 'function Get-SpecrewHostLaunchInvocation') {
    Write-Fail "specrew-start.ps1 missing Get-SpecrewHostLaunchInvocation (F-040 per-host dispatcher)."
    exit 1
}

Write-Pass "Start command uses a separate pwsh process for same-window launch on Windows + per-host flag-translation layer applies --allow-all for Copilot"

Write-Host "`nTest 1c: entry wrapper defaults start project-path to the caller location"
$defaultPathProjectRoot = Join-Path -Path $scratchRoot -ChildPath 'default-project'
$null = New-Item -Path $defaultPathProjectRoot -ItemType Directory -Force
$defaultGitInitOutput = @(& git -C $defaultPathProjectRoot init --quiet 2>&1)
if ($LASTEXITCODE -ne 0) {
    foreach ($line in $defaultGitInitOutput) {
        Write-Host $line
    }
    Write-Fail "Failed to initialize git repository in default-path scratch project: $defaultPathProjectRoot"
    exit 1
}

$defaultInitResult = Invoke-TestScript -ScriptPath $initScript -ArgumentList @('-ProjectPath', $defaultPathProjectRoot, '-Force', '-NoAgents')
if ($defaultInitResult.ExitCode -ne 0) {
    Write-Host "Bootstrap output:"
    foreach ($line in $defaultInitResult.Output) {
        Write-Host $line
    }
    Write-Fail "Bootstrap failed for the default project-path wrapper test"
    exit 1
}

$quotedDefaultPathProjectRoot = $defaultPathProjectRoot.Replace("'", "''")
$quotedEntryScript = $entryScript.Replace("'", "''")
$defaultPathResult = Invoke-TestCommand -Command "Push-Location -LiteralPath '$quotedDefaultPathProjectRoot'; try { & '$quotedEntryScript' start --no-launch } finally { Pop-Location }"
if ($defaultPathResult.ExitCode -ne 0) {
    Write-Fail "specrew start should succeed without an explicit --project-path when run from the project root"
    foreach ($line in $defaultPathResult.Output) {
        Write-Host $line
    }
    exit 1
}

$defaultSpecrewRoot = Join-Path -Path $defaultPathProjectRoot -ChildPath '.specrew'
$defaultPromptPath = Join-Path -Path $defaultSpecrewRoot -ChildPath 'last-start-prompt.md'
$defaultContextPath = Join-Path -Path $defaultSpecrewRoot -ChildPath 'start-context.json'
if (-not (Test-Path -LiteralPath $defaultPromptPath -PathType Leaf)) {
    Write-Fail "Wrapper default project-path flow did not create the prompt artifact in the caller project"
    exit 1
}
if (-not (Test-Path -LiteralPath $defaultContextPath -PathType Leaf)) {
    Write-Fail "Wrapper default project-path flow did not create the context artifact in the caller project"
    exit 1
}

$defaultContext = Get-Content -LiteralPath $defaultContextPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($defaultContext.prompt_path -ne $defaultPromptPath) {
    Write-Fail "Wrapper default project-path flow recorded the wrong prompt path in start-context.json"
    exit 1
}
if ($defaultContext.team_roster.team_path -ne (Join-Path -Path (Join-Path -Path $defaultPathProjectRoot -ChildPath '.squad') -ChildPath 'team.md')) {
    Write-Fail "Wrapper default project-path flow recorded the wrong team roster path in start-context.json"
    exit 1
}

$defaultPathOutput = $defaultPathResult.Output -join "`n"
if (-not (Assert-Contains -Content $defaultPathOutput -Pattern ([regex]::Escape($projectRelativeDisplayPath)) -FailureMessage 'Wrapper default project-path flow reported the wrong prompt artifact path.')) {
    exit 1
}
Write-Pass "Entry wrapper defaults project-path to the caller project root"

Write-Host "`nTest 2: start command enters intake-or-resume mode on a fresh repo"
$freshStartResult = Invoke-TestScript -ScriptPath $entryScript -ArgumentList @(
    'start',
    '--project-path', $projectRoot,
    '--no-launch'
)

if ($freshStartResult.ExitCode -ne 0) {
    Write-Fail "specrew start should succeed on a fresh repo without a feature request"
    foreach ($line in $freshStartResult.Output) {
        Write-Host $line
    }
    exit 1
}

$freshPromptPath = Join-Path -Path $projectRoot -ChildPath '.specrew\last-start-prompt.md'
$freshContextPath = Join-Path -Path $projectRoot -ChildPath '.specrew\start-context.json'
$freshSummaryPath = Join-Path -Path $projectRoot -ChildPath '.specrew\start-summary.md'
if (-not (Test-Path -LiteralPath $freshPromptPath -PathType Leaf)) {
    Write-Fail "Fresh repo start did not create a prompt artifact"
    exit 1
}
if (-not (Test-Path -LiteralPath $freshContextPath -PathType Leaf)) {
    Write-Fail "Fresh repo start did not create a context artifact"
    exit 1
}
if (-not (Test-Path -LiteralPath $freshSummaryPath -PathType Leaf)) {
    Write-Fail "Fresh repo start did not create a human-readable summary artifact"
    exit 1
}

$freshPromptContent = Get-Content -LiteralPath $freshPromptPath -Raw -Encoding UTF8
$freshContext = Get-Content -LiteralPath $freshContextPath -Raw -Encoding UTF8 | ConvertFrom-Json
$freshOutput = $freshStartResult.Output -join "`n"
$freshStartChecks = @(
    @{ Pattern = 'Mode: intake-or-resume'; Failure = 'Fresh repo prompt did not enter intake-or-resume mode.' },
    @{ Pattern = 'Preserve the roster snapshot first'; Failure = 'Fresh repo prompt did not tell Squad to preserve the roster before intake.' },
    @{ Pattern = 'Classify the repository using the project-state snapshot above'; Failure = 'Fresh repo prompt did not tell Squad to classify the repository before asking for spec details.' },
    @{ Pattern = 'What do you want to build\?'; Failure = 'Fresh repo prompt did not require an explicit greenfield intake question.' },
    @{ Pattern = 'wait for the human developer''s answer before invoking any .* lifecycle agent or command'; Failure = 'Fresh repo prompt did not require human intake before lifecycle execution.' },
    @{ Pattern = 'continue with one targeted follow-up question at a time'; Failure = 'Fresh repo prompt did not require iterative greenfield intake.' },
    @{ Pattern = 'defer specialist additions until the spec and clarify outcome are grounded'; Failure = 'Fresh repo prompt did not defer specialist team additions until after spec clarity.' },
    @{ Pattern = 'only propose Junior/Senior same-specialty pairs when the clarified work can be partitioned safely enough for meaningful parallel execution'; Failure = 'Fresh repo prompt did not constrain Junior/Senior same-specialty expansion.' },
    @{ Pattern = 'run speckit\.clarify for every newly generated spec before speckit\.plan'; Failure = 'Fresh repo prompt did not require clarify for newly generated specs.' },
    @{ Pattern = 'Do not invoke speckit\.implement until the human approves'; Failure = 'Fresh repo prompt did not require explicit implementation approval.' },
    @{ Pattern = 'no-gap policy'; Failure = 'Fresh repo prompt did not require the no-gap policy.' },
    @{ Pattern = 'implemented, enforced, observable, and documented'; Failure = 'Fresh repo prompt did not require critical review dimensions.' }
)

foreach ($check in $freshStartChecks) {
    if (-not (Assert-Contains -Content $freshPromptContent -Pattern $check.Pattern -FailureMessage $check.Failure)) {
        exit 1
    }
}
if ($freshContext.approval_mode -ne 'allow-all') {
    Write-Fail ("Fresh repo start recorded the wrong approval mode: {0}" -f $freshContext.approval_mode)
    exit 1
}
if ($freshContext.copilot_autopilot) {
    Write-Fail "Fresh repo start should keep Copilot out of autopilot while intake is unresolved."
    exit 1
}
if ($freshContext.launch_mode -ne 'none') {
    Write-Fail "Fresh repo no-launch flow did not record the expected launch mode."
    exit 1
}
if ($null -eq $freshContext.delivery_guidance -or @($freshContext.delivery_guidance.quality_attributes).Count -eq 0) {
    Write-Fail 'Fresh repo start did not serialize delivery guidance with quality attributes.'
    exit 1
}
if (@($freshContext.delivery_guidance.same_specialty_pair_hints).Count -ne 0) {
    Write-Fail 'Fresh repo start should not infer Junior/Senior same-specialty pairs before a grounded feature request exists.'
    exit 1
}
if ($freshContext.project_state.state -ne 'greenfield-new') {
    Write-Fail "Fresh repo start did not classify the project as greenfield-new."
    exit 1
}
if (-not (Assert-Contains -Content $freshOutput -Pattern 'Manual launch command' -FailureMessage 'Fresh repo no-launch flow did not print an exact manual launch command.')) {
    exit 1
}
if (-not (Assert-Contains -Content $freshOutput -Pattern "copilot --agent 'Squad'" -FailureMessage 'Fresh repo no-launch flow did not show the Copilot + Squad handoff command.')) {
    exit 1
}
if ($freshOutput -match '--autopilot') {
    Write-Fail 'Fresh repo no-launch flow should not use autopilot before intake is grounded.'
    exit 1
}
$freshManualLaunchLine = @($freshStartResult.Output | Where-Object { $_ -match 'Manual launch command' } | Select-Object -Last 1)
if ($freshManualLaunchLine.Count -eq 0) {
    Write-Fail 'Fresh repo no-launch flow did not emit the manual launch line.'
    exit 1
}
if (-not (Assert-Contains -Content $freshManualLaunchLine[0] -Pattern '--allow-all' -FailureMessage 'Fresh repo no-launch flow did not preserve allow-all in the manual handoff command.')) {
    exit 1
}
if (-not (Assert-Contains -Content $freshManualLaunchLine[0] -Pattern '(^| )-i( |$)' -FailureMessage 'Fresh repo no-launch flow should auto-load the bootstrap with -i.')) {
    exit 1
}
if ($freshManualLaunchLine[0] -match '--mode interactive') {
    Write-Fail 'Fresh repo no-launch flow should not pass --mode interactive; -i auto-loading is sufficient.'
    exit 1
}
if (-not (Assert-Contains -Content $freshOutput -Pattern 'last-start-prompt\.md' -FailureMessage 'Fresh repo no-launch flow did not bootstrap from the saved prompt file.')) {
    exit 1
}
if (-not (Assert-Contains -Content $freshOutput -Pattern 'start-context\.json' -FailureMessage 'Fresh repo no-launch flow did not bootstrap from the saved context file.')) {
    exit 1
}
if (-not (Assert-Contains -Content $freshOutput -Pattern 'start-summary\.md' -FailureMessage 'Fresh repo no-launch flow did not print the summary artifact path.')) {
    exit 1
}
if ($freshOutput -match '/\.specrew/') {
    Write-Fail 'Fresh repo no-launch flow emitted an absolute-looking bootstrap path.'
    exit 1
}
Write-Pass "Fresh repo start enters intake-or-resume mode"

Write-Host "`nTest 2a: generated orientation matches selected host and runtime status"
$hostOrientationCases = @(
    @{
        Host = 'codex'
        ExpectedHostText = 'OpenAI Codex CLI'
        ExpectedRuntime = 'bootstrap_only'
        ExpectedRuntimeClass = 'non-Squad'
        RequiredPatterns = @()
        RequiredInteractionPattern = 'request_user_input'
        ForbiddenPatterns = @('Claude Code', 'GitHub Copilot', 'Squad runtime', 'plays each role', 'I run all of them inside this session', 'Squad handles the rest')
    },
    @{
        Host = 'claude'
        ExpectedHostText = 'Claude Code CLI'
        ExpectedRuntime = 'bootstrap_only'
        ExpectedRuntimeClass = 'non-Squad'
        RequiredPatterns = @()
        RequiredInteractionPattern = 'AskUserQuestion'
        ForbiddenPatterns = @('GitHub Copilot', 'Squad runtime', 'plays each role', 'I run all of them inside this session', 'Squad handles the rest')
    },
    @{
        Host = 'copilot'
        ExpectedHostText = 'GitHub Copilot CLI'
        ExpectedRuntime = 'squad-runtime'
        ExpectedRuntimeClass = 'Squad'
        RequiredPatterns = @('Squad runtime coordinates')
        RequiredInteractionPattern = 'No structured question/menu primitive is declared'
        ForbiddenPatterns = @('Claude Code', 'plays each role', 'I run all of them inside this session')
    }
)

foreach ($case in $hostOrientationCases) {
    $hostStartResult = Invoke-TestScript -ScriptPath $entryScript -ArgumentList @(
        'start',
        '--project-path', $projectRoot,
        '--host', $case.Host,
        '--no-launch',
        ('Orientation replay for {0}' -f $case.Host)
    )
    if ($hostStartResult.ExitCode -ne 0) {
        Write-Fail ("specrew start --host {0} --no-launch should succeed for orientation validation." -f $case.Host)
        foreach ($line in $hostStartResult.Output) {
            Write-Host $line
        }
        exit 1
    }

    $hostPromptContent = Get-Content -LiteralPath $freshPromptPath -Raw -Encoding UTF8
    $hostContext = Get-Content -LiteralPath $freshContextPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $orientationMatch = [regex]::Match($hostPromptContent, '(?s)Welcome .+?and drafting the spec">\.')
    if (-not $orientationMatch.Success) {
        Write-Fail ("Prompt orientation block was not found for host {0}." -f $case.Host)
        exit 1
    }
    $orientationBlock = $orientationMatch.Value

    if ($hostContext.selected_host -ne $case.Host) {
        Write-Fail ("start-context selected_host={0}; expected {1}" -f $hostContext.selected_host, $case.Host)
        exit 1
    }
    if ($hostContext.crew_runtime_status -ne $case.ExpectedRuntime) {
        Write-Fail ("start-context crew_runtime_status={0}; expected {1} for host {2}" -f $hostContext.crew_runtime_status, $case.ExpectedRuntime, $case.Host)
        exit 1
    }
    if ($hostContext.runtime_class -ne $case.ExpectedRuntimeClass) {
        Write-Fail ("start-context runtime_class={0}; expected {1} for host {2}" -f $hostContext.runtime_class, $case.ExpectedRuntimeClass, $case.Host)
        exit 1
    }
    if ([string]::IsNullOrWhiteSpace([string]$hostContext.specrew_version) -or [string]$hostContext.specrew_version -notmatch '^\d+\.\d+\.\d+(?:-[A-Za-z0-9]+)?$') {
        Write-Fail ("start-context specrew_version is missing or malformed for host {0}: {1}" -f $case.Host, $hostContext.specrew_version)
        exit 1
    }
    if ($orientationBlock -notmatch [regex]::Escape(('Specrew: {0}' -f $hostContext.specrew_version))) {
        Write-Fail ("Prompt orientation for {0} did not include the runtime Specrew version '{1}'." -f $case.Host, $hostContext.specrew_version)
        exit 1
    }
    if ($orientationBlock -notmatch [regex]::Escape(('runtime: {0}' -f $case.ExpectedRuntimeClass))) {
        Write-Fail ("Prompt orientation for {0} did not include runtime class '{1}'." -f $case.Host, $case.ExpectedRuntimeClass)
        exit 1
    }
    if ($orientationBlock -notmatch [regex]::Escape($case.ExpectedHostText)) {
        Write-Fail ("Prompt orientation for {0} did not name expected host text '{1}'." -f $case.Host, $case.ExpectedHostText)
        exit 1
    }
    foreach ($requiredPattern in @($case.RequiredPatterns)) {
        if (-not [string]::IsNullOrWhiteSpace($requiredPattern) -and $orientationBlock -notmatch [regex]::Escape($requiredPattern)) {
            Write-Fail ("Prompt orientation for {0} missed required runtime text '{1}'." -f $case.Host, $requiredPattern)
            exit 1
        }
    }
    foreach ($forbiddenPattern in @($case.ForbiddenPatterns)) {
        if ($orientationBlock -match [regex]::Escape($forbiddenPattern)) {
            Write-Fail ("Prompt orientation for {0} contains false host/runtime claim '{1}'." -f $case.Host, $forbiddenPattern)
            exit 1
        }
    }
    if ($hostPromptContent -match [regex]::Escape('<<SPECREW_HOST_ORIENTATION_BLOCK>>')) {
        Write-Fail ("Prompt orientation marker was not replaced for host {0}." -f $case.Host)
        exit 1
    }
    if ($hostPromptContent -match [regex]::Escape('<<SPECREW_HOST_INTERACTION_GUIDANCE_BLOCK>>')) {
        Write-Fail ("Prompt interaction guidance marker was not replaced for host {0}." -f $case.Host)
        exit 1
    }
    if ($hostPromptContent -notmatch [regex]::Escape($case.RequiredInteractionPattern)) {
        Write-Fail ("Prompt interaction guidance for {0} missed expected host-rendered text '{1}'." -f $case.Host, $case.RequiredInteractionPattern)
        exit 1
    }
    if ($hostPromptContent -match 'On Copilot CLI / Codex CLI / Antigravity|Squad handles the rest of the lifecycle automatically') {
        Write-Fail ("Prompt for {0} still contains shared host/runtime-specific Rule 53 wording." -f $case.Host)
        exit 1
    }
}
Write-Pass 'Generated prompt orientation and interaction guidance agree with start-context host/version/runtime truth for Codex, Claude, and Copilot/Squad'

Write-Host "`nTest 2a1: runtime version resolver prefers the running module manifest over same-base installed prereleases"
$resolverProbeRoot = Join-Path -Path $scratchRoot -ChildPath 'runtime-version-probe'
$resolverProbeScripts = Join-Path -Path $resolverProbeRoot -ChildPath 'scripts'
New-Item -ItemType Directory -Path $resolverProbeScripts -Force | Out-Null
$resolverManifest = @'
@{
    RootModule = 'Specrew.psm1'
    ModuleVersion = '0.30.0'
    PrivateData = @{
        PSData = @{
            Prerelease = 'beta5'
        }
    }
}
'@
[System.IO.File]::WriteAllText((Join-Path $resolverProbeRoot 'Specrew.psd1'), $resolverManifest, [System.Text.UTF8Encoding]::new($false))
$resolverFunctions = (Get-FunctionDefinitionsText -Path $startScript -FunctionNames @(
    'Get-ManifestSpecrewVersionText',
    'Get-InstalledSpecrewRuntimeVersion'
)) -join [Environment]::NewLine
$resolverProbeScript = @"
Set-StrictMode -Version Latest
`$ErrorActionPreference = 'Stop'
function Get-Module {
    [CmdletBinding()]
    param(
        [string]`$Name,
        [switch]`$ListAvailable
    )

    [pscustomobject]@{
        Version = [version]'0.30.0'
        PrivateData = @{
            PSData = @{
                Prerelease = 'beta4'
            }
        }
    }
}
$resolverFunctions
`$resolved = Get-InstalledSpecrewRuntimeVersion -ProjectRoot '$resolverProbeRoot'
if (`$resolved -ne '0.30.0-beta5') {
    throw "Expected running manifest version 0.30.0-beta5, got '`$resolved'."
}
"@
$resolverProbePath = Join-Path $resolverProbeScripts 'resolver-probe.ps1'
[System.IO.File]::WriteAllText($resolverProbePath, $resolverProbeScript, [System.Text.UTF8Encoding]::new($false))
$resolverProbeResult = Invoke-TestCommand -Command ("& '{0}'" -f $resolverProbePath)
if ($resolverProbeResult.ExitCode -ne 0) {
    Write-Fail 'Runtime version resolver did not prefer the running module manifest over an installed same-base prerelease.'
    foreach ($line in $resolverProbeResult.Output) {
        Write-Host $line
    }
    exit 1
}
Write-Pass 'Runtime version resolver reports the running module prerelease instead of a stale same-base installed prerelease'

Write-Host "`nTest 2aa: boundary enforcement bypass requires an explicit reason"
$missingReasonResult = Invoke-TestScript -ScriptPath $entryScript -ArgumentList @(
    'start',
    '--project-path', $projectRoot,
    '--bypass-boundary-enforcement',
    '--no-launch'
)
if ($missingReasonResult.ExitCode -eq 0) {
    Write-Fail 'Boundary enforcement bypass should fail when --reason is omitted.'
    exit 1
}
if (-not (Assert-Contains -Content ($missingReasonResult.Output -join "`n") -Pattern '--reason "<text>"' -FailureMessage 'Missing-reason bypass flow did not explain the required --reason syntax.')) {
    exit 1
}
Write-Pass 'Boundary enforcement bypass rejects missing reasons'

Write-Host "`nTest 2ab: boundary enforcement bypass with a reason records activation evidence"
$bypassResult = Invoke-TestScript -ScriptPath $entryScript -ArgumentList @(
    'start',
    '--project-path', $projectRoot,
    '--bypass-boundary-enforcement',
    '--reason', 'schema migration replay',
    '--no-launch'
)
if ($bypassResult.ExitCode -ne 0) {
    Write-Fail 'Boundary enforcement bypass with --reason should succeed.'
    foreach ($line in $bypassResult.Output) {
        Write-Host $line
    }
    exit 1
}
$bypassContext = Get-Content -LiteralPath $freshContextPath -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 12
if ($bypassContext.schema -ne 'v2' -or $null -eq $bypassContext.boundary_enforcement) {
    Write-Fail 'Bypass start flow did not upgrade start-context.json to schema v2 with boundary_enforcement.'
    exit 1
}
if (@($bypassContext.boundary_enforcement.bypass_history).Count -lt 1) {
    Write-Fail 'Bypass start flow did not append a bypass activation row.'
    exit 1
}
$latestBypass = @($bypassContext.boundary_enforcement.bypass_history)[-1]
if ($latestBypass.reason -ne 'schema migration replay') {
    Write-Fail 'Bypass activation row recorded the wrong reason.'
    exit 1
}
if (-not (Assert-Contains -Content ($bypassResult.Output -join "`n") -Pattern '\[BYPASS ACTIVE\]' -FailureMessage 'Bypass start flow did not surface the active bypass marker.')) {
    exit 1
}
Write-Pass 'Boundary enforcement bypass with a reason is recorded and surfaced'

Write-Host "`nTest 2b: default launch reuses the current terminal and passes the bootstrap handoff"
$fakeBinRoot = Join-Path -Path $scratchRoot -ChildPath 'fake-bin'
$fakeCopilotLog = Join-Path -Path $scratchRoot -ChildPath 'fake-copilot.log'
# Feature 207 E87 (the reviewer session's ruling, 13 Dec): this launch starts a host session, so the host is pinned
# (--host copilot) and the child gets a PATH on which only the stub can be found, proven with the runtime's resolver before
# it runs. Before, the stub went first on the full PATH and the host came from host history, so a different history order
# could have started a real interactive claude or codex session.
$null = New-SpecrewTestReviewerStub -Directory $fakeBinRoot -Marker (Join-Path -Path $scratchRoot -ChildPath 'fake-host-started.txt') -CommandName @('copilot')
# The stub records the arguments it was given, one per line, and waits two seconds, so a launch that detaches returns early.
if ($IsWindows) {
    [System.IO.File]::WriteAllText((Join-Path -Path $fakeBinRoot -ChildPath 'copilot.ps1'),
        ("Add-Content -LiteralPath '{0}' -Value (`$args -join [Environment]::NewLine)`nStart-Sleep -Seconds 2`nexit 0`n" -f ($fakeCopilotLog -replace "'", "''")),
        [System.Text.UTF8Encoding]::new($false))
}
else {
    [System.IO.File]::WriteAllText((Join-Path -Path $fakeBinRoot -ChildPath 'copilot'),
        ("#!/usr/bin/env bash`nprintf '%s\n' `"`$@`" >> '{0}'`nsleep 2`nexit 0`n" -f ($fakeCopilotLog -replace "'", "'\''")),
        [System.Text.UTF8Encoding]::new($false))
    & chmod +x (Join-Path -Path $fakeBinRoot -ChildPath 'copilot')
}
$hostSafePath = Get-SpecrewTestReviewerSafePath -StubDirectory $fakeBinRoot
Assert-SpecrewTestReviewerStubResolves -StubDirectory $fakeBinRoot -Path $hostSafePath -CommandName @('copilot') -RepoRoot $repoRoot

$launchCommand = @'
$sw = [System.Diagnostics.Stopwatch]::StartNew()
& "{0}" start "Launch a tiny clipboard utility" --project-path "{1}" --host copilot
$sw.Stop()
Write-Output ("__ELAPSED__=" + [math]::Round($sw.Elapsed.TotalSeconds, 2))
'@ -f $entryScript, $projectRoot
$hostPathBefore = $env:PATH
try {
    $env:PATH = $hostSafePath
    $liveLaunchResult = Invoke-TestCommand -Command $launchCommand
}
finally { $env:PATH = $hostPathBefore }
if ($liveLaunchResult.ExitCode -ne 0) {
    Write-Fail 'specrew start failed while testing same-window launch behavior'
    foreach ($line in $liveLaunchResult.Output) {
        Write-Host $line
    }
    exit 1
}

$elapsedLine = @($liveLaunchResult.Output | Where-Object { $_ -like '__ELAPSED__=*' } | Select-Object -Last 1)
if ($elapsedLine.Count -eq 0) {
    Write-Fail 'Same-window launch test did not emit elapsed-time telemetry.'
    exit 1
}
$elapsedSeconds = [double]($elapsedLine[0] -replace '^__ELAPSED__=', '')
if ($elapsedSeconds -lt 1.5) {
    Write-Fail 'Default launch returned too quickly; Copilot was likely detached into a new window instead of reusing the current terminal.'
    exit 1
}
if (-not (Test-Path -LiteralPath $fakeCopilotLog -PathType Leaf)) {
    Write-Fail 'Fake Copilot did not record any launch arguments.'
    exit 1
}
$fakeCopilotArgs = Get-Content -LiteralPath $fakeCopilotLog -Raw -Encoding UTF8
$fakeCopilotArgLines = @(
    $fakeCopilotArgs -split "\r?\n" |
    ForEach-Object { $_.Trim().Trim('"').Trim("'") } |
    Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
)
if ($IsWindows -and ($fakeCopilotArgs -notmatch 'last-start-prompt\.md' -or $fakeCopilotArgs -notmatch 'start-context\.json')) {
    Write-Fail 'Live launch did not pass the bootstrap handoff file references to Copilot.'
    exit 1
}
$hasInputFlag = ($fakeCopilotArgLines -contains '-i') -or ($fakeCopilotArgs -match '(^|[ \t])-i([ \t]|$)')
if (-not $hasInputFlag) {
    Write-Fail 'Live launch should auto-load the bootstrap prompt with -i.'
    exit 1
}
if ($fakeCopilotArgs -notmatch '--allow-all') {
    Write-Fail 'Live launch should preserve --allow-all on every platform.'
    exit 1
}
if ($fakeCopilotArgs -match '--autopilot') {
    Write-Fail 'Live launch should default to gate-respecting mode (no --autopilot) unless --autonomous is passed.'
    exit 1
}
if ($fakeCopilotArgs -match '--mode interactive') {
    Write-Fail 'Live launch should not pass --mode interactive in gate-respecting default mode.'
    exit 1
}
if ($fakeCopilotArgs -match 'You are Squad running inside a Specrew-bootstrapped repository') {
    Write-Fail 'Live launch still injected the full Squad handoff prompt into Copilot input.'
    exit 1
}
Write-Pass "Default launch reuses the current terminal"

Write-Host "`nTest 3: start command writes prompt artifacts for a new feature"
$request = 'Build a sample reporting dashboard with export support'
$startResult = Invoke-TestScript -ScriptPath $entryScript -ArgumentList @(
    'start',
    $request,
    '--project-path', $projectRoot,
    '--no-launch'
)

if ($startResult.ExitCode -ne 0) {
    Write-Fail "specrew start failed for new feature request"
    foreach ($line in $startResult.Output) {
        Write-Host $line
    }
    exit 1
}

$promptPath = Join-Path -Path $projectRoot -ChildPath '.specrew\last-start-prompt.md'
$contextPath = Join-Path -Path $projectRoot -ChildPath '.specrew\start-context.json'
$summaryPath = Join-Path -Path $projectRoot -ChildPath '.specrew\start-summary.md'
foreach ($artifactPath in @($promptPath, $contextPath, $summaryPath)) {
    if (-not (Test-Path -LiteralPath $artifactPath -PathType Leaf)) {
        Write-Fail "Start command did not create expected artifact: $artifactPath"
        exit 1
    }
}

$promptContent = Get-Content -LiteralPath $promptPath -Raw -Encoding UTF8
$startContext = Get-Content -LiteralPath $contextPath -Raw -Encoding UTF8 | ConvertFrom-Json
$summaryContent = Get-Content -LiteralPath $summaryPath -Raw -Encoding UTF8
$promptChecks = @(
    @{ Pattern = 'speckit\.specify'; Failure = 'Prompt is missing specify lifecycle step.' },
    @{ Pattern = 'speckit\.clarify'; Failure = 'Prompt is missing clarify lifecycle step.' },
    @{ Pattern = 'speckit\.plan'; Failure = 'Prompt is missing plan lifecycle step.' },
    @{ Pattern = 'speckit\.tasks'; Failure = 'Prompt is missing tasks lifecycle step.' },
    @{ Pattern = 'speckit\.implement'; Failure = 'Prompt is missing implement lifecycle step.' },
    @{ Pattern = 'speckit\.specrew-speckit\.before-plan'; Failure = 'Prompt is missing the before-plan lifecycle gate.' },
    @{ Pattern = 'speckit\.specrew-speckit\.after-tasks'; Failure = 'Prompt is missing the after-tasks lifecycle gate.' },
    @{ Pattern = 'speckit\.specrew-speckit\.before-implement'; Failure = 'Prompt is missing the before-implement lifecycle gate.' },
    @{ Pattern = 'dedicated Speckit agents or commands \(not generic skills\)'; Failure = 'Prompt does not describe how Speckit lifecycle invocations should be executed.' },
    @{ Pattern = 'run speckit\.clarify for every newly generated spec before speckit\.plan'; Failure = 'Prompt does not require clarify for newly generated specs.' },
    @{ Pattern = 'record a concrete dated skip rationale in \.squad\\decisions\.md before speckit\.plan'; Failure = 'Prompt does not require a recorded skip rationale when clarify is skipped.' },
    @{ Pattern = 'ground any missing intake first, and only then invoke'; Failure = 'Prompt does not stop specify from running before intake is grounded.' },
    @{ Pattern = 'present the resulting team composition clearly before implementation'; Failure = 'Prompt does not require post-spec team presentation before implementation.' },
    @{ Pattern = 'route bounded, lower-risk, well-scoped work to the Junior role'; Failure = 'Prompt does not describe Junior/Senior routing behavior.' },
    @{ Pattern = 'careful, responsible, knowledgeable, and review-ready'; Failure = 'Prompt does not set the higher Junior quality bar.' },
    @{ Pattern = 'deep technical judgment across architecture, systems thinking, computer science depth, tradeoff analysis, and long-range software engineering consequences'; Failure = 'Prompt does not set the deeper Senior technical bar.' },
    @{ Pattern = 'Derive the quality bar from the current feature and project context'; Failure = 'Prompt does not require requirement-driven quality governance.' },
    @{ Pattern = 'If any lifecycle agent reports a file-write or tool-contract failure'; Failure = 'Prompt does not fail fast on artifact-generation errors.' },
    @{ Pattern = 'Planning/problem-solving work should prefer Planner or Spec Steward delegated routing'; Failure = 'Prompt does not require delegated routing for problem-solving-heavy work.' },
    @{ Pattern = 'concrete model ID'; Failure = 'Prompt does not require visible delegated runtime evidence.' },
    @{ Pattern = 'Do not invoke speckit\.implement until the human approves'; Failure = 'Prompt does not require explicit approval before implementation.' },
    @{ Pattern = 'include the hardening-gate verdict and any human-approved deferral status in that readiness summary'; Failure = 'Prompt does not require the hardening-gate verdict in the implementation-readiness summary.' },
    # B4F-081: these two pinned the pre-2026-08-23 rule 28 ("treat before-implement as the next automatic lifecycle
    # step"), which 847bb1fb replaced on purpose - no product source until the typed before-implement verdict is on
    # the ledger; preparation proceeds, source changes wait. The contract lane never ran on beta4 (B4F-079), so the
    # stale pins were first seen on its first run. Pinned to the current contract.
    @{ Pattern = 'Until the boundary ledger holds the human''s typed `approved for before-implement`, no product source file is created or modified'; Failure = 'Prompt does not state that no product source is written until the typed before-implement approval is on the ledger.' },
    @{ Pattern = 'proceed without stopping to before-implement PREPARATION'; Failure = 'Prompt does not carry before-implement preparation forward after after-tasks (preparation needs no approval; source changes do).' },
    @{ Pattern = 'Do not stall at after-tasks asking the human to manually trigger hardening review'; Failure = 'Prompt still allows the coordinator to stall at after-tasks for a manual hardening-review request.' },
    @{ Pattern = 'If speckit\.specrew-speckit\.before-implement blocks, explain the concrete blocking artifact or verdict, why it blocks implementation, and the next valid human action'; Failure = 'Prompt does not require proactive blocker explanation before stopping.' },
    @{ Pattern = '`--allow-all` controls tool-call approval only and does not bypass lifecycle boundary approval'; Failure = 'Prompt does not carve --allow-all away from lifecycle boundary approval.' },
    @{ Pattern = 'developer-facing implementation briefing'; Failure = 'Prompt does not require the end-of-feature implementation briefing.' },
    @{ Pattern = 'implemented, enforced, observable, and documented'; Failure = 'Prompt does not require critical evidence-driven review dimensions.' },
    @{ Pattern = 'If review finds an ambiguity, contradiction, or missing decision in the governing spec'; Failure = 'Prompt does not require spec clarification when review finds unknowns.' },
    @{ Pattern = [regex]::Escape($request); Failure = 'Prompt is missing the requested feature text.' }
)

foreach ($check in $promptChecks) {
    if (-not (Assert-Contains -Content $promptContent -Pattern $check.Pattern -FailureMessage $check.Failure)) {
        exit 1
    }
}

$windowsShellPromptChecks = @(
    @{ Pattern = 'Windows shell rule'; Failure = 'Prompt is missing the Windows shell meta-rule on Windows.' },
    @{ Pattern = 'PowerShell-native commands with quoted `-LiteralPath` values'; Failure = 'Prompt does not require PowerShell-native file operations on Windows.' }
)
if ($IsWindows) {
    foreach ($check in $windowsShellPromptChecks) {
        if (-not (Assert-Contains -Content $promptContent -Pattern $check.Pattern -FailureMessage $check.Failure)) {
            exit 1
        }
    }
}
else {
    foreach ($check in $windowsShellPromptChecks) {
        if ($promptContent -match $check.Pattern) {
            Write-Fail 'Prompt includes Windows-only shell guidance on a non-Windows host.'
            exit 1
        }
    }
}
if ($startContext.approval_mode -ne 'allow-all') {
    Write-Fail ("New feature flow recorded the wrong approval mode: {0}" -f $startContext.approval_mode)
    exit 1
}
if ($startContext.copilot_autopilot) {
    Write-Fail "New feature flow should default to gate-respecting mode (copilot_autopilot=false) so Squad stops at every lifecycle approval boundary unless --autonomous is passed."
    exit 1
}
if ($null -eq $startContext.delivery_guidance -or @($startContext.delivery_guidance.quality_attributes).Count -eq 0) {
    Write-Fail 'New feature flow did not serialize delivery guidance.'
    exit 1
}
$pairHints = @($startContext.delivery_guidance.same_specialty_pair_hints)
if ($pairHints.Count -eq 0) {
    Write-Fail 'New feature flow did not infer any Junior/Senior same-specialty pair hints for a multi-slice feature request.'
    exit 1
}
$pairRoles = @($pairHints | ForEach-Object { $_.junior_role })
if ($pairRoles -notcontains 'Junior Frontend Developer') {
    Write-Fail 'New feature flow did not infer the expected Junior Frontend Developer pair hint.'
    exit 1
}
if (@($startContext.delivery_guidance.routing_guardrails).Count -eq 0) {
    Write-Fail 'New feature flow did not serialize Junior/Senior routing guardrails.'
    exit 1
}
if ($summaryContent -notmatch 'Review/closure use a no-gap policy' -or
    $summaryContent -notmatch 'Delegated Routing' -or
    $summaryContent -notmatch 'gate-respecting mode') {
    Write-Fail 'Start summary is missing the expected launch/no-gap/delegated-routing guidance.'
    exit 1
}
Write-Pass "Start command wrote prompt artifacts for new feature flow"

Write-Host "`nTest 3b: start command suppresses same-specialty pairs for conflict-heavy requests"
$conflictRequest = 'Build a reporting dashboard with export workflows, global state migration, and a shared-state rewrite'
$conflictResult = Invoke-TestScript -ScriptPath $entryScript -ArgumentList @(
    'start',
    $conflictRequest,
    '--project-path', $projectRoot,
    '--no-launch'
)

if ($conflictResult.ExitCode -ne 0) {
    Write-Fail "specrew start failed for conflict-heavy feature request"
    foreach ($line in $conflictResult.Output) {
        Write-Host $line
    }
    exit 1
}

$conflictContext = Get-Content -LiteralPath $contextPath -Raw -Encoding UTF8 | ConvertFrom-Json
if (@($conflictContext.delivery_guidance.same_specialty_pair_hints).Count -ne 0) {
    Write-Fail 'Conflict-heavy feature flow should suppress Junior/Senior same-specialty pair hints.'
    exit 1
}
Write-Pass "Conflict-heavy requests suppress same-specialty pair hints"

Write-Host "`nTest 3c: --autonomous flag opts into Copilot autopilot mode (overnight unattended runs)"
$autonomousRequest = 'Build a sample reporting dashboard with export support'
$autonomousResult = Invoke-TestScript -ScriptPath $entryScript -ArgumentList @(
    'start',
    $autonomousRequest,
    '--project-path', $projectRoot,
    '--autonomous',
    '--no-launch'
)

if ($autonomousResult.ExitCode -ne 0) {
    Write-Fail "specrew start failed for --autonomous opt-in flow"
    foreach ($line in $autonomousResult.Output) {
        Write-Host $line
    }
    exit 1
}

$autonomousContext = Get-Content -LiteralPath $contextPath -Raw -Encoding UTF8 | ConvertFrom-Json
if (-not $autonomousContext.copilot_autopilot) {
    Write-Fail "--autonomous flag should set copilot_autopilot=true so Squad advances through lifecycle gates without explicit approval."
    exit 1
}
if ($autonomousContext.approval_mode -ne 'allow-all') {
    Write-Fail "--autonomous flow should keep --allow-all as the default tool-approval mode."
    exit 1
}
$autonomousOutput = $autonomousResult.Output -join "`n"
if (-not (Assert-Contains -Content $autonomousOutput -Pattern '--autopilot' -FailureMessage '--autonomous should propagate to the Copilot CLI --autopilot launch flag.')) {
    exit 1
}
Write-Pass "--autonomous flag opts into Copilot autopilot mode"

Write-Host "`nTest 4: prompt-approvals mode is preserved in start context"
$promptApprovalResult = Invoke-TestScript -ScriptPath $entryScript -ArgumentList @(
    'start',
    '--project-path', $projectRoot,
    '--prompt-approvals',
    '--no-launch'
)

if ($promptApprovalResult.ExitCode -ne 0) {
    Write-Fail "specrew start failed for prompt-approvals mode"
    foreach ($line in $promptApprovalResult.Output) {
        Write-Host $line
    }
    exit 1
}

$promptApprovalContext = Get-Content -LiteralPath $contextPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($promptApprovalContext.approval_mode -ne 'prompt-approvals') {
    Write-Fail "Prompt approval mode was not recorded correctly."
    exit 1
}
if ($promptApprovalContext.copilot_autopilot) {
    Write-Fail "Prompt-approvals intake flow should keep autopilot off until the request is grounded."
    exit 1
}
$promptApprovalOutput = $promptApprovalResult.Output -join "`n"
if (-not (Assert-Contains -Content $promptApprovalOutput -Pattern 'Manual launch command' -FailureMessage 'Prompt-approvals flow did not print an exact manual launch command.')) {
    exit 1
}
if (-not (Assert-Contains -Content $promptApprovalOutput -Pattern '(^| )-i( |$)' -FailureMessage 'Prompt-approvals flow should auto-load the bootstrap with -i.')) {
    exit 1
}
if ($promptApprovalOutput -match '--mode interactive') {
    Write-Fail 'Prompt-approvals flow should not pass --mode interactive; -i auto-loading is sufficient.'
    exit 1
}
if ($promptApprovalOutput -match '--allow-all') {
    Write-Fail "Prompt-approvals flow should not include --allow-all in the manual launch command."
    exit 1
}
Write-Pass "Prompt approvals mode is preserved"

Write-Host "`nTest 5: resume mode reuses active feature context"
$featureDirectory = Join-Path -Path $projectRoot -ChildPath 'specs\001-existing-feature'
$null = New-Item -Path $featureDirectory -ItemType Directory -Force
$featureJsonPath = Join-Path -Path $projectRoot -ChildPath '.specify\feature.json'
[System.IO.File]::WriteAllText(
    $featureJsonPath,
    "{`n  `"feature_directory`": `"specs/001-existing-feature`"`n}",
    [System.Text.UTF8Encoding]::new($false)
)

$resumeResult = Invoke-TestScript -ScriptPath $entryScript -ArgumentList @(
    'start',
    '--resume-feature', 'auto',
    '--project-path', $projectRoot,
    '--no-launch'
)

if ($resumeResult.ExitCode -ne 0) {
    Write-Fail "specrew start failed for resume flow"
    foreach ($line in $resumeResult.Output) {
        Write-Host $line
    }
    exit 1
}

$resumePromptContent = Get-Content -LiteralPath $promptPath -Raw -Encoding UTF8
if ((Get-Content -LiteralPath $contextPath -Raw -Encoding UTF8 | ConvertFrom-Json).project_state.state -ne 'existing-continue') {
    Write-Fail 'Resume flow did not classify the project as existing-continue.'
    exit 1
}
if (-not (Assert-Contains -Content $resumePromptContent -Pattern ([regex]::Escape($featureDirectory)) -FailureMessage 'Resume prompt did not include the resolved active feature directory.')) {
    exit 1
}
Write-Pass "Resume flow reuses the active feature directory"

Write-Host "`nTest 5b: brownfield project is classified before spec intake"
$brownfieldRoot = Join-Path -Path $projectRoot -ChildPath 'src'
$null = New-Item -Path $brownfieldRoot -ItemType Directory -Force
[System.IO.File]::WriteAllText((Join-Path -Path $brownfieldRoot -ChildPath 'app.txt'), 'existing app content', [System.Text.UTF8Encoding]::new($false))
[System.IO.File]::WriteAllText((Join-Path -Path $projectRoot -ChildPath 'README.md'), "# Clipboard Sync`n`nA React dashboard for clipboard sync, analytics, and export workflows.", [System.Text.UTF8Encoding]::new($false))
[System.IO.File]::WriteAllText((Join-Path -Path $projectRoot -ChildPath 'package.json'), "{`n  `"name`": `"clipboard-sync`",`n  `"dependencies`": {`n    `"react`": `"^18.2.0`",`n    `"typescript`": `"^5.5.0`",`n    `"express`": `"^4.19.0`",`n    `"pg`": `"^8.11.0`"`n  }`n}", [System.Text.UTF8Encoding]::new($false))
[System.IO.File]::WriteAllText((Join-Path -Path $brownfieldRoot -ChildPath 'app.tsx'), 'export const App = () => null;', [System.Text.UTF8Encoding]::new($false))
if (Test-Path -LiteralPath $featureJsonPath -PathType Leaf) {
    Remove-Item -LiteralPath $featureJsonPath -Force
}

$gitAddOutput = @(& git -C $projectRoot add README.md package.json src 2>&1)
if ($LASTEXITCODE -ne 0) {
    foreach ($line in $gitAddOutput) {
        Write-Host $line
    }
    Write-Fail 'Failed to stage brownfield fixture files for git-history testing.'
    exit 1
}

$gitCommitOutput = @(& git -C $projectRoot -c user.name='Specrew Test' -c user.email='specrew-test@example.com' commit -m 'Add clipboard analytics dashboard baseline' --quiet 2>&1)
if ($LASTEXITCODE -ne 0) {
    foreach ($line in $gitCommitOutput) {
        Write-Host $line
    }
    Write-Fail 'Failed to create a git commit for brownfield-history testing.'
    exit 1
}

$brownfieldResult = Invoke-TestScript -ScriptPath $entryScript -ArgumentList @(
    'start',
    '--project-path', $projectRoot,
    '--no-launch'
)

if ($brownfieldResult.ExitCode -ne 0) {
    Write-Fail "specrew start failed for brownfield classification flow"
    foreach ($line in $brownfieldResult.Output) {
        Write-Host $line
    }
    exit 1
}

$brownfieldContext = Get-Content -LiteralPath $contextPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($brownfieldContext.project_state.state -ne 'brownfield-new') {
    Write-Fail 'Brownfield project was not classified as brownfield-new.'
    exit 1
}
if ($brownfieldContext.copilot_autopilot) {
    Write-Fail 'Brownfield intake should keep Copilot out of autopilot until the requested change is grounded.'
    exit 1
}
$brownfieldPromptContent = Get-Content -LiteralPath $promptPath -Raw -Encoding UTF8
if (-not (Assert-Contains -Content $brownfieldPromptContent -Pattern 'perform brownfield discovery before asking the human broad intake questions' -FailureMessage 'Brownfield prompt did not instruct Squad to perform brownfield discovery first.')) {
    exit 1
}
if (-not (Assert-Contains -Content $brownfieldPromptContent -Pattern 'Continue negotiating brownfield scope until the requested change is concrete enough for speckit\.specify' -FailureMessage 'Brownfield prompt did not require targeted follow-up intake after discovery.')) {
    exit 1
}
if (-not (Assert-Contains -Content $brownfieldPromptContent -Pattern 'Brownfield discovery snapshot:' -FailureMessage 'Brownfield prompt did not include the serialized discovery snapshot.')) {
    exit 1
}
if ($null -eq $brownfieldContext.brownfield_discovery) {
    Write-Fail 'Brownfield start did not serialize a discovery snapshot into start-context.json.'
    exit 1
}
$brownfieldTechnologies = @($brownfieldContext.brownfield_discovery.technologies | ForEach-Object { $_.name })
if ($brownfieldTechnologies -notcontains 'React' -or $brownfieldTechnologies -notcontains 'Express') {
    Write-Fail 'Brownfield discovery did not capture the expected technology signals.'
    exit 1
}
$brownfieldDomainSignals = @($brownfieldContext.brownfield_discovery.domain_signals)
if ($brownfieldDomainSignals -notcontains 'Analytics & Reporting' -or $brownfieldDomainSignals -notcontains 'Sync & Data Transfer') {
    Write-Fail 'Brownfield discovery did not infer expected domain signals from docs/history.'
    exit 1
}
$suggestedRoles = @($brownfieldContext.brownfield_discovery.suggested_specialists | ForEach-Object { $_.role })
if ($suggestedRoles.Count -eq 0 -or $suggestedRoles -notcontains 'React Frontend Specialist') {
    Write-Fail 'Brownfield discovery did not suggest stack-aware specialist team members.'
    exit 1
}
if (@($brownfieldContext.brownfield_discovery.recent_commits).Count -eq 0) {
    Write-Fail 'Brownfield discovery did not capture recent git history.'
    exit 1
}
if ($null -eq $brownfieldContext.delivery_guidance) {
    Write-Fail 'Brownfield start did not serialize delivery guidance into start-context.json.'
    exit 1
}
if (@($brownfieldContext.delivery_guidance.same_specialty_pair_hints).Count -ne 0) {
    Write-Fail 'Brownfield discovery alone should not infer Junior/Senior same-specialty pairs before a grounded feature request exists.'
    exit 1
}
$brownfieldQualityAttributes = @($brownfieldContext.delivery_guidance.quality_attributes | ForEach-Object { $_.name })
if ($brownfieldQualityAttributes -notcontains 'Reliability & Idempotency' -or $brownfieldQualityAttributes -notcontains 'Brownfield Compatibility') {
    Write-Fail 'Brownfield delivery guidance did not capture the expected quality priorities.'
    exit 1
}
$brownfieldWatchouts = @($brownfieldContext.delivery_guidance.semantics_watchouts)
if ($brownfieldWatchouts.Count -eq 0) {
    Write-Fail 'Brownfield delivery guidance did not capture any semantic watchouts.'
    exit 1
}
Write-Pass "Brownfield project classification is captured before spec intake"

Write-Host "`nTest 5c: brownfield frontend-only repos do not force backend specialists"
$frontendOnlyPackageJson = @'
{
  "name": "clipboard-dashboard",
  "dependencies": {
    "react": "^18.2.0",
    "typescript": "^5.5.0",
    "vite": "^5.4.0"
  }
}
'@
[System.IO.File]::WriteAllText((Join-Path -Path $projectRoot -ChildPath 'package.json'), $frontendOnlyPackageJson, [System.Text.UTF8Encoding]::new($false))
[System.IO.File]::WriteAllText((Join-Path -Path $projectRoot -ChildPath 'README.md'), "# Clipboard Dashboard`n`nA React dashboard for clipboard analytics and export workflows.", [System.Text.UTF8Encoding]::new($false))

$frontendOnlyResult = Invoke-TestScript -ScriptPath $entryScript -ArgumentList @(
    'start',
    '--project-path', $projectRoot,
    '--no-launch'
)

if ($frontendOnlyResult.ExitCode -ne 0) {
    Write-Fail "specrew start failed for frontend-only brownfield flow"
    foreach ($line in $frontendOnlyResult.Output) {
        Write-Host $line
    }
    exit 1
}

$frontendOnlyContext = Get-Content -LiteralPath $contextPath -Raw -Encoding UTF8 | ConvertFrom-Json
$frontendOnlyRoles = @($frontendOnlyContext.delivery_guidance.specialist_hints | ForEach-Object { $_.role })
if ($frontendOnlyRoles -contains 'Backend API Specialist') {
    Write-Fail 'Frontend-only brownfield flow should not force a Backend API Specialist recommendation.'
    exit 1
}
if ($frontendOnlyRoles -notcontains 'Frontend Experience Specialist') {
    Write-Fail 'Frontend-only brownfield flow did not retain a frontend-oriented specialist recommendation.'
    exit 1
}
Write-Pass "Brownfield frontend-only repos avoid forced backend specialists"

Write-Host "`nTest 6: start command preserves the existing Specrew roster and serializes delegated routing"
$quotedProjectRoot = $projectRoot.Replace("'", "''")
$quotedEntryScriptForTeam = $entryScript.Replace("'", "''")
$teamAddResult = Invoke-TestCommand -Command @"
Push-Location -LiteralPath '$quotedProjectRoot'
try {
    & '$quotedEntryScriptForTeam' team add react-expert --role 'Frontend React Expert' --charter 'Decide and implement React-related frontend work.'
}
finally {
    Pop-Location
}
"@

if ($teamAddResult.ExitCode -ne 0) {
    Write-Fail "Failed to add a supplemental team member for roster-preservation testing"
    foreach ($line in $teamAddResult.Output) {
        Write-Host $line
    }
    exit 1
}

$roleAssignmentsPath = Join-Path -Path $projectRoot -ChildPath '.specrew\role-assignments.yml'
$roleAssignmentsContent = @'
# Role Assignments
# Schema: v1

roles:
  - name: "Spec Steward"
    type: "baseline"
    assigned_to: "unassigned"
    preferred_agent: "codex"
    responsibilities: "Spec integrity"

  - name: "Planner"
    type: "baseline"
    assigned_to: "unassigned"
    preferred_agent: "copilot"
    responsibilities: "Planning"

  - name: "Implementer"
    type: "baseline"
    assigned_to: "unassigned"
    preferred_agent: "copilot"
    responsibilities: "Implementation"

  - name: "Reviewer"
    type: "baseline"
    assigned_to: "unassigned"
    preferred_agent: "claude"
    responsibilities: "Review"

  - name: "Retro Facilitator"
    type: "baseline"
    assigned_to: "unassigned"
    preferred_agent: "copilot"
    responsibilities: "Retrospective"
'@
[System.IO.File]::WriteAllText($roleAssignmentsPath, $roleAssignmentsContent, [System.Text.UTF8Encoding]::new($false))

$iterationConfigPath = Join-Path -Path $projectRoot -ChildPath '.specrew\iteration-config.yml'
$iterationConfigWithDelegation = @'
# Iteration Configuration
# Schema: v1
effort_unit: "story_points"
capacity_per_iteration: 20
iteration_bounding: "scope"
time_limit_hours: null
overcommit_threshold: 1.0
calibration_enabled: true
defer_strategy: "manual"

# >>> specrew-managed agents >>>
# Specrew-managed delegated-agent opt-in and detection state (FR-022).
agents:
  copilot:
    enabled: true
    access_path: copilot_default
    availability: available
  claude:
    enabled: true
    access_path: copilot_agent_hq
    availability: available
  codex:
    enabled: true
    access_path: copilot_agent_hq
    availability: available
# <<< specrew-managed agents <<<
'@
[System.IO.File]::WriteAllText($iterationConfigPath, $iterationConfigWithDelegation, [System.Text.UTF8Encoding]::new($false))

$delegatedStartResult = Invoke-TestScript -ScriptPath $entryScript -ArgumentList @(
    'start',
    'Add a clipboard sync feature',
    '--project-path', $projectRoot,
    '--no-launch'
)

if ($delegatedStartResult.ExitCode -ne 0) {
    Write-Fail "specrew start failed while testing roster preservation and delegated routing"
    foreach ($line in $delegatedStartResult.Output) {
        Write-Host $line
    }
    exit 1
}

$delegatedPromptContent = Get-Content -LiteralPath $promptPath -Raw -Encoding UTF8
$delegatedContext = Get-Content -LiteralPath $contextPath -Raw -Encoding UTF8 | ConvertFrom-Json
$squadConfigPath = Join-Path -Path $projectRoot -ChildPath '.squad\config.json'
$decisionsPath = Join-Path -Path $projectRoot -ChildPath '.squad\decisions.md'
$squadConfig = Get-Content -LiteralPath $squadConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json

if (-not (Assert-Contains -Content $delegatedPromptContent -Pattern 'Do NOT enter generic Squad team-setup mode or recast the roster' -FailureMessage 'Prompt did not explicitly preserve the existing Specrew-managed roster.')) {
    exit 1
}

if ($delegatedContext.team_roster.mode -ne 'specrew-managed') {
    Write-Fail 'Start context did not classify the current roster as Specrew-managed.'
    exit 1
}

$supplementalRoles = @($delegatedContext.team_roster.supplemental_members | ForEach-Object { $_.role })
if ($supplementalRoles -notcontains 'Frontend React Expert') {
    Write-Fail 'Start context did not preserve the supplemental roster member.'
    exit 1
}

if ($delegatedContext.delegated_routing.roles.Reviewer.effective_agent -ne 'claude') {
    Write-Fail 'Reviewer did not route to Claude when Claude was enabled and preferred.'
    exit 1
}

if ($delegatedContext.delegated_routing.roles.'Spec Steward'.effective_agent -ne 'codex') {
    Write-Fail 'Spec Steward did not route to Codex when Codex was enabled and preferred.'
    exit 1
}

if ($delegatedContext.squad_model_overrides.Reviewer -ne 'claude-sonnet-4.5') {
    Write-Fail 'Start context did not expose the Reviewer model override.'
    exit 1
}

if ($delegatedContext.squad_model_overrides.'Spec Steward' -ne 'gpt-5.2-codex') {
    Write-Fail 'Start context did not expose the Spec Steward model override.'
    exit 1
}

if ($null -eq $delegatedContext.delegated_routing_evidence -or
    $delegatedContext.delegated_routing_evidence.ledger_path -ne '.squad\decisions.md' -or
    @($delegatedContext.delegated_routing_evidence.required_fields) -notcontains 'model_id') {
    Write-Fail 'Start context did not expose the delegated runtime evidence contract.'
    exit 1
}

if ($squadConfig.agentModelOverrides.Reviewer -ne 'claude-sonnet-4.5' -or $squadConfig.agentModelOverrides.'Spec Steward' -ne 'gpt-5.2-codex') {
    Write-Fail 'specrew start did not persist delegated model overrides into .squad\config.json.'
    exit 1
}

if ($null -eq $squadConfig.specrewManagedModelRouting) {
    Write-Fail 'specrew start did not persist Specrew-managed model-routing metadata into .squad\config.json.'
    exit 1
}

if ($squadConfig.specrewManagedModelRouting.baselineAgentModelOverrides.Reviewer -ne 'claude-sonnet-4.5' -or
    $squadConfig.specrewManagedModelRouting.roleAgentFamilies.Reviewer -ne 'claude' -or
    $squadConfig.specrewManagedModelRouting.roleAgentFamilies.Planner -ne 'copilot') {
    Write-Fail 'specrew start did not persist the baseline override map and role agent families needed for live escalation.'
    exit 1
}

if (-not (Test-Path -LiteralPath $decisionsPath -PathType Leaf)) {
    Write-Fail 'specrew start did not create delegated routing evidence in .squad\decisions.md.'
    exit 1
}

$delegatedDecisions = Get-Content -LiteralPath $decisionsPath -Raw -Encoding UTF8
foreach ($pattern in @(
        'Delegated routing plan',
        'Reviewer \| requested=claude \| actual=claude \| model=claude-sonnet-4\.5 \| status=honored',
        'Spec Steward \| requested=codex \| actual=codex \| model=gpt-5\.2-codex \| status=honored'
    )) {
    if ($delegatedDecisions -notmatch $pattern) {
        Write-Fail "Delegated routing ledger is missing expected content matching: $pattern"
        exit 1
    }
}

Write-Pass "Start command preserves the Specrew roster and serializes delegated routing"

Write-Host "`nTest 7: start command records fallback reasons when a delegated agent is unavailable"
$iterationConfigWithFallback = @'
# Iteration Configuration
# Schema: v1
effort_unit: "story_points"
capacity_per_iteration: 20
iteration_bounding: "scope"
time_limit_hours: null
overcommit_threshold: 1.0
calibration_enabled: true
defer_strategy: "manual"

# >>> specrew-managed agents >>>
# Specrew-managed delegated-agent opt-in and detection state (FR-022).
agents:
  copilot:
    enabled: true
    access_path: copilot_default
    availability: available
  claude:
    enabled: true
    access_path: copilot_agent_hq
    availability: available
  codex:
    enabled: false
    access_path: copilot_agent_hq
    availability: available
# <<< specrew-managed agents <<<
'@
[System.IO.File]::WriteAllText($iterationConfigPath, $iterationConfigWithFallback, [System.Text.UTF8Encoding]::new($false))

$fallbackStartResult = Invoke-TestScript -ScriptPath $entryScript -ArgumentList @(
    'start',
    'Harden delegated review routing',
    '--project-path', $projectRoot,
    '--no-launch'
)

if ($fallbackStartResult.ExitCode -ne 0) {
    Write-Fail "specrew start failed while testing delegated fallback logging"
    foreach ($line in $fallbackStartResult.Output) {
        Write-Host $line
    }
    exit 1
}

$fallbackContext = Get-Content -LiteralPath $contextPath -Raw -Encoding UTF8 | ConvertFrom-Json
$specStewardPlan = $fallbackContext.delegated_routing.roles.'Spec Steward'
if ($specStewardPlan.effective_agent -ne 'claude') {
    Write-Fail 'Spec Steward did not fall back to Claude when Codex was disabled.'
    exit 1
}

$fallbackEvents = @($fallbackContext.delegated_routing.fallback_events)
$specStewardFallback = @($fallbackEvents | Where-Object { $_.role -eq 'Spec Steward' })
if ($specStewardFallback.Count -eq 0 -or $specStewardFallback[0].reason -notmatch "preferred agent 'codex' is not enabled") {
    Write-Fail 'Delegated routing fallback reason was not recorded for Spec Steward.'
    exit 1
}

$fallbackDecisions = Get-Content -LiteralPath $decisionsPath -Raw -Encoding UTF8
if ($fallbackDecisions -notmatch "Spec Steward \| requested=codex \| actual=claude \| model=claude-sonnet-4\.5 \| status=fell-back \| fallback=preferred agent 'codex' is not enabled") {
    Write-Fail 'Delegated routing fallback was not written to the decisions ledger.'
    exit 1
}

Write-Pass "Start command records delegated routing fallback reasons"

Write-Host "`nAll tests passed!"

Write-Host "Cleaning up test artifacts..."
if (Test-Path -Path $scratchRoot) {
    Remove-Item -Path $scratchRoot -Recurse -Force
}

exit 0
}
finally { Exit-SpecrewPrivateTestHome -State $privateTestHome }
