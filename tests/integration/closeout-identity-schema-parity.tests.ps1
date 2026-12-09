# specrew-test-home: not-a-writer - runs specrew-start.ps1 only, which never deploys hooks (it refuses an uninitialized project) (census 2026-11-11, docs/beta5-findings.md B5F-039)
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Write-Pass { param([string]$Message) Write-Host "PASS: $Message" -ForegroundColor Green }
function Write-Fail { param([string]$Message) Write-Host "FAIL: $Message" -ForegroundColor Red }

function Invoke-TestScript {
    param(
        [Parameter(Mandatory = $true)][string]$ScriptPath,
        [Parameter(Mandatory = $true)][string[]]$ArgumentList
    )

    $output = @(& pwsh -NoProfile -ExecutionPolicy Bypass -File $ScriptPath @ArgumentList 2>&1)
    return @{
        Output   = @($output | ForEach-Object { [string]$_ })
        ExitCode = $LASTEXITCODE
    }
}

function New-MinimalProject {
    param([Parameter(Mandatory = $true)][string]$ProjectRoot)

    $null = New-Item -ItemType Directory -Path $ProjectRoot -Force
    $null = & git -C $ProjectRoot init --quiet 2>&1
    $null = & git -C $ProjectRoot config user.email 'test@specrew.local' 2>&1
    $null = & git -C $ProjectRoot config user.name 'Test User' 2>&1

    foreach ($relativeDirectory in @('.specrew', '.specify', '.squad', '.github\agents', 'specs\022-hotfix-schema-tests\iterations\001')) {
        $null = New-Item -ItemType Directory -Path (Join-Path $ProjectRoot $relativeDirectory) -Force
    }

    [System.IO.File]::WriteAllText((Join-Path $ProjectRoot '.specrew\config.yml'), "project_name: sample`nspecrew_version: `"0.0.0`"`nbootstrap_date: `"2026-01-01`"`n", [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllText((Join-Path $ProjectRoot '.specify\feature.json'), "{`n  `"feature_directory`": `"specs/022-hotfix-schema-tests`"`n}", [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllText((Join-Path $ProjectRoot '.squad\team.md'), "# Team`n", [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllText((Join-Path $ProjectRoot '.squad\config.json'), "{}`n", [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllText((Join-Path $ProjectRoot '.squad\decisions.md'), "# Decisions`n", [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllText((Join-Path $ProjectRoot '.github\agents\squad.agent.md'), "# Squad Agent`n", [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllText((Join-Path $ProjectRoot 'specs\022-hotfix-schema-tests\spec.md'), "# Spec`n", [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllText((Join-Path $ProjectRoot 'README.md'), "# Test Repo`n", [System.Text.UTF8Encoding]::new($false))

    $null = & git -C $ProjectRoot add -A 2>&1
    $null = & git -C $ProjectRoot commit -m 'Seed project' --quiet 2>&1
    $null = & git -C $ProjectRoot branch -M main 2>&1
    $null = & git -C $ProjectRoot checkout -b 022-hotfix-schema-tests 2>&1
}

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$closeoutScript = Join-Path $repoRoot 'extensions\specrew-speckit\scripts\scaffold-feature-closeout-dashboard.ps1'
$startScript = Join-Path $repoRoot 'scripts\specrew-start.ps1'

$scratchRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('closeout-identity-schema-parity-' + [guid]::NewGuid().ToString('N'))
try {

    $projectRoot = Join-Path $scratchRoot 'project'
    New-MinimalProject -ProjectRoot $projectRoot
    # A real project carries its own .markdownlint.json, written by scaffold-governance.ps1 (MD013 off among others). Under
    # the worktree's .scratch this suite inherited the repository's config from the parent folder; in its own temp folder
    # it writes the same content, read from the shipped scaffold step so the two cannot drift.
    $scaffoldGovernanceAst = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $repoRoot 'extensions\specrew-speckit\scripts\scaffold-governance.ps1'), [ref]$null, [ref]$null)
    $markdownlintAssignment = $scaffoldGovernanceAst.Find({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -eq '$markdownlintContent' }, $true)
    if ($null -eq $markdownlintAssignment) { Write-Fail 'scaffold-governance.ps1 no longer assigns $markdownlintContent; the project''s markdownlint config could not be written'; exit 1 }
    [System.IO.File]::WriteAllText((Join-Path $projectRoot '.markdownlint.json'), [string]$markdownlintAssignment.Right.Expression.Value, [System.Text.UTF8Encoding]::new($false))

    $closeoutResult = Invoke-TestScript -ScriptPath $closeoutScript -ArgumentList @('-ProjectPath', $projectRoot, '-FeatureId', '022-hotfix-schema-tests')
    if ($closeoutResult.ExitCode -ne 0) {
        Write-Fail ("Feature closeout scaffold failed:`n{0}" -f ($closeoutResult.Output -join [Environment]::NewLine))
        exit 1
    }

    $identityPath = Join-Path $projectRoot '.squad\identity\now.md'
    $promptPath = Join-Path $projectRoot '.specrew\last-start-prompt.md'
    if (-not (Test-Path -LiteralPath $identityPath -PathType Leaf)) {
        Write-Fail "Closeout identity file was not created: $identityPath"
        exit 1
    }
    if (-not (Test-Path -LiteralPath $promptPath -PathType Leaf)) {
        Write-Fail "Closeout prompt file was not created: $promptPath"
        exit 1
    }

    # 202 T032 (B4F-146's class): the closeout scaffold ASKS for the feature closeout, so both files still say the
    # feature is active, and the identity says the closeout is awaiting approval. "No active feature" is written when the
    # human's approval is recorded, below.
    $pendingIdentity = Get-Content -LiteralPath $identityPath -Raw -Encoding UTF8
    foreach ($pattern in @(
            'focus_area:\s*"Feature closeout awaiting approval"',
            'session_state_active:\s*true',
            'session_state_boundary:\s*feature-closeout',
            'Feature 022: its closeout is waiting for the human''s approval'
        )) {
        if ($pendingIdentity -notmatch $pattern) {
            Write-Fail "While the closeout is pending, the identity file is missing: $pattern"
            exit 1
        }
    }
    if ($pendingIdentity -match 'No active feature') {
        Write-Fail 'While the closeout is pending, the identity file already says "No active feature".'
        exit 1
    }
    if ((Get-Content -LiteralPath $promptPath -Raw -Encoding UTF8) -notmatch 'session_state_active:\s*true') {
        Write-Fail 'While the closeout is pending, the launch prompt already says the session is inactive.'
        exit 1
    }
    Write-Pass 'While the feature closeout is pending, the identity and the prompt say the feature is still active'

    . (Join-Path $repoRoot 'extensions\specrew-speckit\scripts\shared-governance.ps1')
    . (Join-Path $PSScriptRoot '..\support\cited-typed-turn.ps1')
    $oob = Get-SpecrewFixtureOutOfBandSplat -Reason 'fixture: the closeout scaffold runs with no boundary ledger, so no crossing is recorded for a capture to answer; this suite tests what the closeout approval writes to the identity and launch files'
    $verdict = Add-SpecrewBoundaryAuthorization -ProjectRoot $projectRoot -CurrentBoundary 'iteration-closeout' -AuthorizedBoundary 'feature-closeout' -AuthorizingHuman 'Test User' -VerdictText 'approved for feature-closeout' @oob
    if ($null -eq $verdict -or [string]$verdict.AuthorizedBoundary -ne 'feature-closeout') {
        Write-Fail 'The feature-closeout approval was not recorded.'
        exit 1
    }

    $identityContent = Get-Content -LiteralPath $identityPath -Raw -Encoding UTF8
    foreach ($pattern in @(
            'focus_area:\s*"No active feature"',
            'active_issues:\s*"\[\]"',
            'session_state_active:\s*false',
            'session_state_boundary:\s*feature-closeout',
            'session_state_feature:\s*022-hotfix-schema-tests',
            # Feature 206 T023 (bug list item 23): the tracked identity file records the feature path relative to the
            # project, so a clone or another machine never reads another checkout's absolute path.
            '(?m)session_state_feature_path:\s*specs/022-hotfix-schema-tests\s*$',
            'session_state_auth_commit:\s*[0-9a-f]{40}',
            '# What We''re Focused On',
            'No active feature\. Last completed: Feature 022'
        )) {
        if ($identityContent -notmatch $pattern) {
            Write-Fail "Closeout identity output is missing expected content: $pattern"
            exit 1
        }
    }

    Write-Pass 'Closeout identity file preserves both machine-readable and human-readable state'

    $promptContent = Get-Content -LiteralPath $promptPath -Raw -Encoding UTF8
    $closeoutHead = (@(& git -C $projectRoot rev-parse HEAD 2>&1))[0].ToString().Trim()
    foreach ($pattern in @(
            ("baseline_commit_hash:\s*{0}" -f [regex]::Escape($closeoutHead)),
            'session_state_active:\s*false',
            'session_state_boundary:\s*feature-closeout'
        )) {
        if ($promptContent -notmatch $pattern) {
            Write-Fail "Closeout prompt output is missing expected content: $pattern"
            exit 1
        }
    }

    Write-Pass 'Feature closeout prompt preserves inactive session state and refreshed baseline hash'

    # Post-F-029 corrigendum (2026-05-21): at feature-closeout, the prompt body
    # must reflect the inactive-session state ("No active feature" template from
    # Get-SpecrewPromptBody's active='false' branch). Before the fix, the body
    # retained "Mode: resume-feature" + Welcome Back Snapshot from earlier
    # boundaries, tricking the Crew into re-investigating the closed feature on
    # next specrew start.
    foreach ($pattern in @(
            '# Specrew Session State',
            'No active feature',
            ("Last feature:\s*{0}" -f [regex]::Escape('022-hotfix-schema-tests'))
        )) {
        if ($promptContent -notmatch $pattern) {
            Write-Fail "Closeout prompt body did not refresh to 'No active feature' template: missing $pattern"
            exit 1
        }
    }

    foreach ($antiPattern in @(
            'Mode:\s*resume-feature',
            '## Welcome Back Snapshot',
            'Active feature directory:\s*',
            '### Suggested Next Actions'
        )) {
        if ($promptContent -match $antiPattern) {
            Write-Fail "Closeout prompt body still contains stale resume-feature content: $antiPattern"
            exit 1
        }
    }

    Write-Pass 'Feature closeout prompt body refreshes to inactive-session template (post-F-029 corrigendum)'

    $startResult = Invoke-TestScript -ScriptPath $startScript -ArgumentList @('-ProjectPath', $projectRoot, '-NoLaunch')
    if ($startResult.ExitCode -ne 0) {
        Write-Fail ("specrew start should accept closeout identity state without a special parser path:`n{0}" -f ($startResult.Output -join [Environment]::NewLine))
        exit 1
    }

    $contextPath = Join-Path $projectRoot '.specrew\start-context.json'
    $context = Get-Content -LiteralPath $contextPath -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 12
    if (-not $context.session_state -or $context.session_state.boundary_type -ne 'feature-closeout' -or $context.session_state.feature_ref -ne '022-hotfix-schema-tests' -or $context.session_state.active) {
        Write-Fail 'specrew start did not preserve the closeout session-state contract through the shared parser path.'
        exit 1
    }

    Write-Pass 'specrew start reuses the shared parser for closeout identity state'
    exit 0
}
finally {
    # The root is removed only when it is this run's own temp folder: non-empty, under the temp folder (the platform's
    # comparison, undetermined read as distinct), and named <name>-<32 hex>. Anything else is left in place, with a warning.
    if (-not (Get-Command -Name 'Get-ContinuousCoReviewPathComparison' -ErrorAction SilentlyContinue)) { . (Join-Path $repoRoot 'scripts/internal/continuous-co-review/path-identity.ps1') }
    $scratchTempRoot = [System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath())
    $scratchRootFull = if ([string]::IsNullOrEmpty([string]$scratchRoot)) { '' } else { [System.IO.Path]::GetFullPath([string]$scratchRoot) }
    $scratchTempComparison = Get-ContinuousCoReviewPathComparison -Path $scratchTempRoot -WhenUndetermined 'distinct'
    if (-not [string]::IsNullOrEmpty($scratchRootFull) -and $scratchRootFull.StartsWith($scratchTempRoot, $scratchTempComparison) -and [System.IO.Path]::GetFileName($scratchRootFull) -cmatch '^closeout-identity-schema-parity-[0-9a-f]{32}$') {
        Remove-Item -LiteralPath $scratchRootFull -Recurse -Force -ErrorAction SilentlyContinue
    }
    else { Write-Warning ("the scratch root '{0}' is not this run's own temp folder; it was not removed" -f [string]$scratchRoot) }
}
