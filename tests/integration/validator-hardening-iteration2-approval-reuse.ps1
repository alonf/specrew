# specrew-test-home: not-a-writer - runs validate-governance.ps1 over fixtures it builds in a temp folder; runs no Specrew entry point
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$ProgressPreference = 'SilentlyContinue'

. (Join-Path $PSScriptRoot '..\support\validator-hardening-iteration2.ps1')

trap {
    Write-Fail ("Unexpected error: {0}" -f $_.Exception.Message)
    Exit-ValidatorHardening -Code 1
}

foreach ($requiredPath in @($validatorScriptPath, $classifierScriptPath, $startScriptPath, $featureSource, $fixtureRoot, $classifierBeforePath)) {
    if (-not (Test-Path -LiteralPath $requiredPath)) {
        Write-Fail "Missing validator-hardening iteration 002 dependency: $requiredPath"
        Exit-ValidatorHardening -Code 1
    }
}

if (Test-Path -LiteralPath $scratchRoot) {
    Remove-Item -LiteralPath $scratchRoot -Recurse -Force
}

$allChecksPassed = $true

# Approval-reuse duplicate detection
$approvalDuplicateRoot = New-Workspace -WorkspaceName 'approval-reuse-duplicate'
Replace-MarkdownSection -Path (Join-Path $approvalDuplicateRoot 'specs\013-validator-hardening\iterations\001\plan.md') -Heading 'Implementation Authorization' -Body (Get-FixtureContent 'approval-reuse\iter001-source.md')
Replace-MarkdownSection -Path (Join-Path $approvalDuplicateRoot 'specs\013-validator-hardening\iterations\002\plan.md') -Heading 'Implementation Authorization' -Body (Get-FixtureContent 'approval-reuse\iter002-duplicate.md')
Initialize-GitWorkspace -WorkspaceRoot $approvalDuplicateRoot
Commit-Workspace -WorkspaceRoot $approvalDuplicateRoot -Message 'Seed approval reuse duplicate fixture'
$approvalDuplicateResult = Invoke-Validator -ProjectPath $approvalDuplicateRoot -IterationPaths @(
    (Join-Path $approvalDuplicateRoot 'specs\013-validator-hardening\iterations\001'),
    (Join-Path $approvalDuplicateRoot 'specs\013-validator-hardening\iterations\002')
)
if (-not (Assert-True -Condition ($approvalDuplicateResult.ExitCode -ne 0) -FailureMessage 'Duplicate approval evidence should fail validate-governance.ps1.')) { $allChecksPassed = $false }
if (-not (Assert-Match -Text $approvalDuplicateResult.Text -Pattern 'category=approval-reuse' -FailureMessage 'Duplicate approval evidence should emit an approval-reuse failure.')) { $allChecksPassed = $false }
if (-not (Assert-Match -Text $approvalDuplicateResult.Text -Pattern 'iterations/001/plan\.md' -FailureMessage 'Approval-reuse failure should name the first artifact.')) { $allChecksPassed = $false }
if (-not (Assert-Match -Text $approvalDuplicateResult.Text -Pattern 'iterations/002/plan\.md' -FailureMessage 'Approval-reuse failure should name the second artifact.')) { $allChecksPassed = $false }
if (-not (Assert-Match -Text $approvalDuplicateResult.Text -Pattern 'bounded implementation slice' -FailureMessage 'Approval-reuse failure should include the normalized quote text.')) { $allChecksPassed = $false }
if (-not (Assert-NotMatch -Text $approvalDuplicateResult.Text -Pattern 'CategoryInfo:|FullyQualifiedErrorId|at .*validate-governance\.ps1' -FailureMessage 'Approval-reuse failure should not leak raw PowerShell exception formatting.')) { $allChecksPassed = $false }
Write-Pass 'Approval-reuse duplicate fixture fails with structured normalized-quote output.'

# Approval-reuse blanket exemption
$approvalBlanketRoot = New-Workspace -WorkspaceName 'approval-reuse-blanket'
Replace-MarkdownSection -Path (Join-Path $approvalBlanketRoot 'specs\013-validator-hardening\iterations\001\plan.md') -Heading 'Implementation Authorization' -Body (Get-FixtureContent 'approval-reuse\iter001-source.md')
Replace-MarkdownSection -Path (Join-Path $approvalBlanketRoot 'specs\013-validator-hardening\iterations\002\plan.md') -Heading 'Implementation Authorization' -Body (Get-FixtureContent 'approval-reuse\iter002-blanket.md')
Initialize-GitWorkspace -WorkspaceRoot $approvalBlanketRoot
Commit-Workspace -WorkspaceRoot $approvalBlanketRoot -Message 'Seed approval reuse blanket fixture'
$approvalBlanketResult = Invoke-Validator -ProjectPath $approvalBlanketRoot -IterationPaths @(
    (Join-Path $approvalBlanketRoot 'specs\013-validator-hardening\iterations\001'),
    (Join-Path $approvalBlanketRoot 'specs\013-validator-hardening\iterations\002')
)
if (-not (Assert-True -Condition ($approvalBlanketResult.ExitCode -eq 0) -FailureMessage 'Blanket multi-iteration authorization should pass approval reuse validation.')) { $allChecksPassed = $false }
if (-not (Assert-Match -Text $approvalBlanketResult.Text -Pattern 'PASS .*iterations\\002' -FailureMessage 'Blanket authorization fixture should emit PASS output.')) { $allChecksPassed = $false }
Write-Pass 'Approval-reuse blanket authorization fixture passes.'

# Approval-reuse distinct quote
$approvalDistinctRoot = New-Workspace -WorkspaceName 'approval-reuse-distinct'
Replace-MarkdownSection -Path (Join-Path $approvalDistinctRoot 'specs\013-validator-hardening\iterations\001\plan.md') -Heading 'Implementation Authorization' -Body (Get-FixtureContent 'approval-reuse\iter001-source.md')
Replace-MarkdownSection -Path (Join-Path $approvalDistinctRoot 'specs\013-validator-hardening\iterations\002\plan.md') -Heading 'Implementation Authorization' -Body (Get-FixtureContent 'approval-reuse\iter002-distinct.md')
Initialize-GitWorkspace -WorkspaceRoot $approvalDistinctRoot
Commit-Workspace -WorkspaceRoot $approvalDistinctRoot -Message 'Seed approval reuse distinct fixture'
$approvalDistinctResult = Invoke-Validator -ProjectPath $approvalDistinctRoot -IterationPaths @(
    (Join-Path $approvalDistinctRoot 'specs\013-validator-hardening\iterations\001'),
    (Join-Path $approvalDistinctRoot 'specs\013-validator-hardening\iterations\002')
)
if (-not (Assert-True -Condition ($approvalDistinctResult.ExitCode -eq 0) -FailureMessage 'Distinct approval evidence should pass validation.')) { $allChecksPassed = $false }
Write-Pass 'Approval-reuse distinct quote fixture passes.'

if (-not $allChecksPassed) {
    Exit-ValidatorHardening -Code 1
}

Write-Pass 'Validator hardening Iteration 002 fixtures exercise approval-reuse paths through validate-governance.ps1'
Exit-ValidatorHardening -Code 0
