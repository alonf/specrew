# specrew-test-home: not-a-writer - holds helpers and the path of specrew-start.ps1 for the two scripts that load it; runs no Specrew entry point itself
# Shared by tests/integration/validator-hardening-iteration2-approval-reuse.ps1 and -over-claim.ps1, which were one file
# until 16 Dec 2026 (the maintainer's "yes to all"): it reached its 1,800 s limit in dry run 49865979968. Dot-sourced,
# so $script: is the test that loads it. The helpers are the old file's, unchanged.

# Dry run 49865979968 stopped this file at its limit, and nothing in the output showed whether the case it was in was
# slow or stuck. Each PASS line now carries the time since the one before it and since the start, and each validator
# call says when it starts and ends.
$script:fileWatch = [Diagnostics.Stopwatch]::StartNew()
$script:lastPassSeconds = 0.0

function Write-Pass {
    param([string]$Message)
    $now = $script:fileWatch.Elapsed.TotalSeconds
    Write-Host ([string]::Format([cultureinfo]::InvariantCulture, 'PASS: {0} [{1:F1} s, at {2:F1} s]', $Message, ($now - $script:lastPassSeconds), $now)) -ForegroundColor Green
    $script:lastPassSeconds = $now
}

function Write-Step {
    param([string]$Message)
    Write-Host ([string]::Format([cultureinfo]::InvariantCulture, 'STEP: {0} [at {1:F1} s]', $Message, $script:fileWatch.Elapsed.TotalSeconds))
}

function Write-Fail {
    param([string]$Message)
    Write-Host "FAIL: $Message" -ForegroundColor Red
}

function Assert-True {
    param(
        [Parameter(Mandatory = $true)][bool]$Condition,
        [Parameter(Mandatory = $true)][string]$FailureMessage
    )

    if (-not $Condition) {
        Write-Fail $FailureMessage
        return $false
    }

    return $true
}

function Assert-Match {
    param(
        [Parameter(Mandatory = $true)][string]$Text,
        [Parameter(Mandatory = $true)][string]$Pattern,
        [Parameter(Mandatory = $true)][string]$FailureMessage
    )

    if ($Text -notmatch $Pattern) {
        Write-Fail ("{0}`nObserved output:`n{1}" -f $FailureMessage, $Text)
        return $false
    }

    return $true
}

function Assert-NotMatch {
    param(
        [Parameter(Mandatory = $true)][string]$Text,
        [Parameter(Mandatory = $true)][string]$Pattern,
        [Parameter(Mandatory = $true)][string]$FailureMessage
    )

    if ($Text -match $Pattern) {
        Write-Fail ("{0}`nObserved output:`n{1}" -f $FailureMessage, $Text)
        return $false
    }

    return $true
}

function Assert-Equal {
    param(
        [AllowNull()][Parameter(Mandatory = $true)]$Actual,
        [AllowNull()][Parameter(Mandatory = $true)]$Expected,
        [Parameter(Mandatory = $true)][string]$FailureMessage
    )

    if ($Actual -cne $Expected) {
        Write-Fail ("{0}`nExpected: {1}`nActual: {2}" -f $FailureMessage, $Expected, $Actual)
        return $false
    }

    return $true
}

function Set-ContentUtf8 {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Content
    )

    $parent = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $parent)) {
        $null = New-Item -ItemType Directory -Path $parent -Force
    }

    [System.IO.File]::WriteAllText($Path, $Content, [System.Text.UTF8Encoding]::new($false))
}

function Get-FixtureContent {
    param([Parameter(Mandatory = $true)][string]$RelativePath)

    return Get-Content -LiteralPath (Join-Path $fixtureRoot $RelativePath) -Raw -Encoding UTF8
}

function Replace-MarkdownSection {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Heading,
        [Parameter(Mandatory = $true)][string]$Body
    )

    $content = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    $pattern = '(?s)(##\s+' + [regex]::Escape($Heading) + '\s*\r?\n)(.*?)(?=\r?\n##\s+|\z)'
    $replacementBody = $Body.TrimEnd()
    if ($content -match $pattern) {
        $content = [regex]::Replace($content, $pattern, { param($match) $match.Groups[1].Value + $replacementBody + [Environment]::NewLine }, 1)
    }
    else {
        $content = $content.TrimEnd() + [Environment]::NewLine + [Environment]::NewLine + "## $Heading" + [Environment]::NewLine + $replacementBody + [Environment]::NewLine
    }

    Set-ContentUtf8 -Path $Path -Content $content
}

function New-Workspace {
    param([Parameter(Mandatory = $true)][string]$WorkspaceName)

    $workspaceRoot = Join-Path $scratchRoot $WorkspaceName
    if (Test-Path -LiteralPath $workspaceRoot) {
        Remove-Item -LiteralPath $workspaceRoot -Recurse -Force
    }

    $null = New-Item -ItemType Directory -Path $workspaceRoot -Force

    # Feature 206 T021 (bug list items 22 and 29): copy only the files git does not ignore, tracked or not, so the
    # fixture never carries this machine's session state or local review store, and reads the same in a working
    # checkout and in the review preflight's layout (where .specrew, .squad and .specify are restored untracked).
    foreach ($relative in @(& git -C $repoRoot -c core.quotepath=off ls-files --cached --others --exclude-standard -- '.specrew' '.squad' '.github')) {
        if ([string]::IsNullOrWhiteSpace($relative)) { continue }
        $source = Join-Path $repoRoot $relative
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { continue }
        $destination = Join-Path $workspaceRoot $relative
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force
        Copy-Item -LiteralPath $source -Destination $destination -Force
    }

    $featureDestination = Join-Path $workspaceRoot 'specs\013-validator-hardening'
    $featureParent = Split-Path -Parent $featureDestination
    if (-not (Test-Path -LiteralPath $featureParent)) {
        $null = New-Item -ItemType Directory -Path $featureParent -Force
    }
    Copy-Item -LiteralPath $featureSource -Destination $featureParent -Recurse -Force

    return $workspaceRoot
}

function Initialize-GitWorkspace {
    param([Parameter(Mandatory = $true)][string]$WorkspaceRoot)

    $null = & git -C $WorkspaceRoot init --quiet 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to initialize git repository at $WorkspaceRoot"
    }

    $null = & git -C $WorkspaceRoot config user.email 'test@specrew.local' 2>&1
    $null = & git -C $WorkspaceRoot config user.name 'Test User' 2>&1
}

function Commit-Workspace {
    param(
        [Parameter(Mandatory = $true)][string]$WorkspaceRoot,
        [Parameter(Mandatory = $true)][string]$Message
    )

    $null = & git -C $WorkspaceRoot add -A 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to stage workspace changes at $WorkspaceRoot"
    }

    $null = & git -C $WorkspaceRoot commit -m $Message --quiet 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to commit workspace changes at $WorkspaceRoot"
    }
}

function Invoke-Validator {
    param(
        [Parameter(Mandatory = $true)][string]$ProjectPath,
        [Parameter(Mandatory = $true)][string[]]$IterationPaths
    )

    $escapedValidatorScriptPath = $validatorScriptPath.Replace("'", "''")
    $escapedProjectPath = $ProjectPath.Replace("'", "''")
    $iterationArrayLiteral = ($IterationPaths | ForEach-Object { "'" + $_.Replace("'", "''") + "'" }) -join ', '
    $command = "& '$escapedValidatorScriptPath' -ProjectPath '$escapedProjectPath' -IterationPath @($iterationArrayLiteral) -IncludeClosed"
    $workspaceName = Split-Path -Leaf $ProjectPath
    Write-Step "validator starts on $workspaceName"
    $output = @(& pwsh -NoProfile -ExecutionPolicy Bypass -Command $command 2>&1)
    $validatorExitCode = $LASTEXITCODE
    Write-Step "validator ended on $workspaceName"

    return [pscustomobject]@{
        ExitCode = $validatorExitCode
        Text     = ($output -join "`n")
    }
}

function Invoke-Classifier {
    param(
        [Parameter(Mandatory = $true)][string]$BeforePath,
        [Parameter(Mandatory = $true)][string]$AfterPath
    )

    $json = @(
        & pwsh -NoProfile -ExecutionPolicy Bypass -File $classifierScriptPath -BeforePath $BeforePath -AfterPath $AfterPath -AsJson 2>&1
    ) -join "`n"

    if ($LASTEXITCODE -ne 0) {
        throw "Classifier helper failed: $json"
    }

    return $json | ConvertFrom-Json
}

function Assert-Classifier {
    param(
        [Parameter(Mandatory = $true)][string]$AfterFixture,
        [Parameter(Mandatory = $true)][string]$ExpectedClassification,
        [Parameter(Mandatory = $true)][bool]$ExpectedRestart
    )

    $result = Invoke-Classifier -BeforePath $classifierBeforePath -AfterPath (Join-Path $fixtureRoot "copilot-instructions\$AfterFixture")
    if (-not (Assert-Equal -Actual $result.Classification -Expected $ExpectedClassification -FailureMessage "$AfterFixture classification mismatch.")) {
        return $false
    }

    if (-not (Assert-Equal -Actual ([bool]$result.RequiresRestart) -Expected $ExpectedRestart -FailureMessage "$AfterFixture restart requirement mismatch.")) {
        return $false
    }

    return $true
}

$repoRoot = (Resolve-Path (Join-Path -Path $PSScriptRoot -ChildPath '..\..')).Path
$validatorScriptPath = Join-Path $repoRoot 'extensions\specrew-speckit\scripts\validate-governance.ps1'
$classifierScriptPath = Join-Path $repoRoot 'extensions\specrew-speckit\scripts\Test-CopilotInstructionsChangeType.ps1'
$startScriptPath = Join-Path $repoRoot 'scripts\specrew-start.ps1'
$featureSource = Join-Path $repoRoot 'specs\013-validator-hardening'
$fixtureRoot = Join-Path $repoRoot 'tests\integration\fixtures\013-validator-hardening'
# Feature 206 T021: the fixtures live in a temp folder this script creates, never inside the repository, and the
# folder is removed by its exact path on every exit.
$scratchRoot = Join-Path ([IO.Path]::GetTempPath()) ('validator-hardening-iteration2-' + [guid]::NewGuid().ToString('N').Substring(0, 10))

function Exit-ValidatorHardening {
    param([Parameter(Mandatory = $true)][int]$Code)
    if ((Split-Path -Leaf $scratchRoot) -like 'validator-hardening-iteration2-*' -and (Test-Path -LiteralPath $scratchRoot)) {
        Remove-Item -LiteralPath $scratchRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
    if (-not [string]::IsNullOrWhiteSpace($env:SPECREW_USER_PROFILE_PATH) -and (Split-Path -Leaf $env:SPECREW_USER_PROFILE_PATH) -like 'specrew-test-profile-*') {
        Remove-Item -LiteralPath $env:SPECREW_USER_PROFILE_PATH -Force -ErrorAction SilentlyContinue
    }
    exit $Code
}

$classifierBeforePath = Join-Path $fixtureRoot 'copilot-instructions\before.md'
