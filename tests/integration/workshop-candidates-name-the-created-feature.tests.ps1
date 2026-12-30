#requires -Version 7.0
# Feature 207 iteration 002 T023 (FR-074; that iteration's drift log, DRIFT-036): the features a workshop question
# may belong to include the one the project's feature record names, written spec or not.
#
# The defect, as the walk on a stored older project met it. On a project's second feature the start context still
# names the first, closed feature until the first boundary sync. The only other source of a feature for a workshop
# question was a spec that is still the not-yet-authored stub. So when the second feature's spec was written before
# its workshop was settled, no feature was offered, the turn-end hook removed the open question, and the one line the
# specify refusal offers ("skip the design workshop") was typed to no question: the sync refused again, for ever.
#
# What is driven here is the product's own code, taken from the provider by its syntax tree (the provider has a
# top-level argument parser and would run if it were dot-sourced): Get-SpecrewWorkshopFeatureCandidates, which builds
# the list, and Resolve-SpecrewWorkshopQuestionPause, which validates it. No workshop-question file is written by
# hand. The whole path, with the real hooks and a workshop that was skipped rather than completed, is walked by
# tests/integration/lifecycle-walk-older-beta.tests.ps1.
#
# Before the fix the function that builds the list does not exist: the cases that need it fail, and the ones that
# only say "nothing wrong is offered" pass.
$ErrorActionPreference = 'Stop'
$script:Failures = 0
$script:Count = 0

function Assert-True {
    param([bool]$Condition, [string]$Message)
    $script:Count++
    if ($Condition) { Write-Host ("  PASS: {0}" -f $Message) }
    else { Write-Host ("  FAIL: {0}" -f $Message); $script:Failures++ }
}

$repoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$providerPath = Join-Path $repoRoot 'extensions/specrew-speckit/scripts/specrew-conformance-provider.ps1'
$accessorPath = Join-Path $repoRoot 'scripts/internal/bootstrap/ProjectMetadataAccessor.ps1'
$bootstrapDir = Join-Path $repoRoot 'scripts/internal/bootstrap'

Write-Host 'workshop-candidates-name-the-created-feature'
$tokens = $null; $errors = $null
$providerAst = [System.Management.Automation.Language.Parser]::ParseFile($providerPath, [ref]$tokens, [ref]$errors)
$providerText = [IO.File]::ReadAllText($providerPath)
$functionText = {
    param([string]$Name)
    $found = $providerAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $Name }, $true) | Select-Object -First 1
    if ($null -eq $found) { return $null }
    return $found.Extent.Text
}
$resolveText = & $functionText 'Resolve-SpecrewWorkshopQuestionPause'
$candidatesText = & $functionText 'Get-SpecrewWorkshopFeatureCandidates'
if ($errors.Count -gt 0 -or $null -eq $resolveText) { Write-Host 'INCONCLUSIVE: the provider does not parse, or the resolve is not in it'; exit 1 }
. $accessorPath
. ([scriptblock]::Create($resolveText))
if ($null -ne $candidatesText) { . ([scriptblock]::Create($candidatesText)) }

Write-Host '  --- the list is built by a function, and the provider uses it'
Assert-True ($null -ne $candidatesText) 'Get-SpecrewWorkshopFeatureCandidates is defined in the provider'
Assert-True ($providerText -match '\$workshopIntakeCandidates = @\(Get-SpecrewWorkshopFeatureCandidates -ProjectRoot \$projectRoot -SpecPaths \$specs\)' -and $providerText -notmatch '\$workshopIntakeCandidates \+=') (
    'the provider takes the list from that function and builds none of its own')
Assert-True (@([regex]::Matches($providerText, '-WorkshopFeatureCandidates \$workshopIntakeCandidates')).Count -ge 3) 'and passes it to the resolve at each of its calls'

# The list, or $null when the function does not exist (before the fix).
function Get-Offered {
    param([string]$ProjectRoot)
    if (-not (Get-Command Get-SpecrewWorkshopFeatureCandidates -ErrorAction SilentlyContinue)) { return $null }
    $specPaths = @(Get-ChildItem -LiteralPath (Join-Path $ProjectRoot 'specs') -Directory | ForEach-Object { Join-Path $_.FullName 'spec.md' } | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf })
    return , @(Get-SpecrewWorkshopFeatureCandidates -ProjectRoot $ProjectRoot -SpecPaths $specPaths)
}
function Resolve-With {
    param([string]$ProjectRoot, [AllowNull()][string[]]$Offered, [string]$StartContextFeature, [string]$StartContextIteration = '001')
    return (Resolve-SpecrewWorkshopQuestionPause -ProjectRoot $ProjectRoot -BootstrapDir $bootstrapDir -ActiveFeatureRef $StartContextFeature -ActiveIterationNumber $StartContextIteration `
            -HasActiveLifecycleBoundary $true -StartContextState 'readable' -LastAssistantText 'Do you want the design workshop for this feature?' -HasPendingVerdict $false -WorkshopFeatureCandidates $Offered)
}

$closedRef = '100-closed-feature'
$secondRef = '101-second-feature'
$thirdRef = '102-third-feature'
$utf8 = [Text.UTF8Encoding]::new($false)
$write = {
    param([string]$Root, [string]$Relative, [string]$Text)
    $path = Join-Path $Root $Relative
    [IO.Directory]::CreateDirectory((Split-Path -Parent $path)) | Out-Null
    [IO.File]::WriteAllText($path, $Text, $utf8)
}
$authoredSpec = { param([string]$Ref) "# Feature Specification: $Ref`n`nAuthored. The spec is written.`n" }
$stubSpec = { param([string]$Ref) "<!-- specrew:spec-not-yet-authored -->`n# Feature Specification: $Ref`n`n**Status**: not yet authored`n" }
# A workshop that is complete: a confirmed agenda and its one lens recorded.
$completeController = ([ordered]@{
        schema_version = '1.1'; workshop_intake = $true; confirmation_required = $true; agenda_contract = 'complete-coverage-v1'; human_turn_contract = 'typed-turns-v1'
        agenda_status = 'confirmed'; selected = @('architecture-core'); agenda = @{ 'architecture-core' = @{ depth = 'light' } }; skipped = @{}
        agenda_confirmation = 'human-confirmed'; agenda_confirmation_scope = 'lens-selection'; agenda_turn_receipt = 'receipt-done'
        workshop = [ordered]@{ 'architecture-core' = [ordered]@{ agenda = @('q1'); decision = 'decided'; depth = 'light'; moved_on = $true; confirmation = 'human-confirmed'; confirmation_scope = 'lens-question'; human_turn_receipt = 'receipt-done' } }
    } | ConvertTo-Json -Depth 12)
# A workshop that is open, as the feature scaffold leaves it.
$openController = ([ordered]@{
        schema_version = '1.1'; workshop_intake = $true; confirmation_required = $true; agenda_contract = 'complete-coverage-v1'; human_turn_contract = 'typed-turns-v1'
        agenda_status = 'pending-confirmation'; selected = @(); agenda = @{}; skipped = @{}
        agenda_confirmation = 'pending'; agenda_confirmation_scope = 'lens-selection'; agenda_turn_receipt = 'pending'; workshop = @{}
    } | ConvertTo-Json -Depth 12)
$record = { param([string]$Directory, [string]$Branch) (([ordered]@{ feature_directory = $Directory; branch = $Branch; schema = 'v1' }) | ConvertTo-Json) }

$scratch = Join-Path ([IO.Path]::GetTempPath()) ('specrew-t023-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
try {
    # ---------------------------------------------------------------------------------------------------------------
    Write-Host '  --- the defect: a second feature whose spec is written before its workshop is settled'
    $project = Join-Path $scratch 'second-feature'
    & $write $project "specs/$closedRef/spec.md" (& $authoredSpec $closedRef)
    & $write $project "specs/$closedRef/lens-applicability.json" $completeController
    & $write $project "specs/$secondRef/spec.md" (& $authoredSpec $secondRef)
    & $write $project "specs/$secondRef/lens-applicability.json" $openController
    & $write $project '.specify/feature.json' (& $record "specs/$secondRef" $secondRef)
    $offered = Get-Offered -ProjectRoot $project
    Assert-True ($null -ne $offered -and @($offered) -contains $secondRef) "the feature the feature record names is offered although its spec is written (offered: $(@($offered) -join ', '))"
    Assert-True ($null -ne $offered -and @($offered) -notcontains $closedRef) 'the closed feature, which the record does not name and whose spec is written, is not offered'
    $resolved = Resolve-With -ProjectRoot $project -Offered $offered -StartContextFeature $closedRef
    Assert-True ([bool]$resolved.valid -and [string]$resolved.feature_ref -eq $secondRef -and [string]$resolved.resolved_via -eq 'candidate') (
        "with the start context still naming the closed feature, the open question belongs to the second feature (valid: $($resolved.valid); feature: '$($resolved.feature_ref)'; via: '$($resolved.resolved_via)'; reason: '$($resolved.reason)')")
    Assert-True ([string]$resolved.scope -eq 'feature') "and at the feature's scope, not the closed feature's iteration (scope: '$($resolved.scope)')"
    Assert-True ([string]$resolved.reason -ne 'workshop-resolve-ambiguous') "a closed earlier feature whose workshop is complete does not make the resolve ambiguous (reason: '$($resolved.reason)')"

    # ---------------------------------------------------------------------------------------------------------------
    Write-Host '  --- the record names the closed feature and nothing is open'
    $project = Join-Path $scratch 'only-closed'
    & $write $project "specs/$closedRef/spec.md" (& $authoredSpec $closedRef)
    & $write $project "specs/$closedRef/lens-applicability.json" $completeController
    & $write $project '.specify/feature.json' (& $record "specs/$closedRef" $closedRef)
    $offered = Get-Offered -ProjectRoot $project
    $resolved = Resolve-With -ProjectRoot $project -Offered $offered -StartContextFeature $closedRef
    Assert-True (-not [bool]$resolved.valid -and [string]$resolved.reason -ne 'workshop-resolve-ambiguous') (
        "a feature whose workshop is complete is not made active by being named, and is not ambiguous with itself (valid: $($resolved.valid); reason: '$($resolved.reason)')")

    # ---------------------------------------------------------------------------------------------------------------
    Write-Host '  --- the same feature from both sources counts once'
    $project = Join-Path $scratch 'stub-and-record'
    & $write $project "specs/$closedRef/spec.md" (& $authoredSpec $closedRef)
    & $write $project "specs/$closedRef/lens-applicability.json" $completeController
    & $write $project "specs/$secondRef/spec.md" (& $stubSpec $secondRef)
    & $write $project "specs/$secondRef/lens-applicability.json" $openController
    & $write $project '.specify/feature.json' (& $record "specs/$secondRef" $secondRef)
    $offered = Get-Offered -ProjectRoot $project
    Assert-True ($null -ne $offered -and @($offered).Count -eq 1 -and @($offered)[0] -eq $secondRef) "a feature that is at intake and is also named by the record is offered once (offered: $(@($offered) -join ', '))"
    $resolved = Resolve-With -ProjectRoot $project -Offered $offered -StartContextFeature $closedRef
    Assert-True ([bool]$resolved.valid -and [string]$resolved.feature_ref -eq $secondRef) "and resolves to it (valid: $($resolved.valid); reason: '$($resolved.reason)')"

    # ---------------------------------------------------------------------------------------------------------------
    Write-Host '  --- a feature at intake is offered as before, whatever the record says'
    foreach ($case in @(
            @{ Name = 'no feature record'; Record = $null },
            @{ Name = 'a record that is not JSON'; Record = '{ this is not json' },
            @{ Name = 'a record with an empty feature directory, as a closeout leaves it'; Record = (& $record '' $closedRef) },
            @{ Name = 'a record that names the closed feature'; Record = (& $record "specs/$closedRef" $closedRef) },
            @{ Name = 'a record that names a folder with no workshop controller'; Record = (& $record 'specs/999-no-such-feature' '999-no-such-feature') })) {
        $project = Join-Path $scratch ('intake-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
        & $write $project "specs/$closedRef/spec.md" (& $authoredSpec $closedRef)
        & $write $project "specs/$closedRef/lens-applicability.json" $completeController
        & $write $project "specs/$secondRef/spec.md" (& $stubSpec $secondRef)
        & $write $project "specs/$secondRef/lens-applicability.json" $openController
        if ($null -ne $case.Record) { & $write $project '.specify/feature.json' $case.Record }
        $threw = $false
        try { $offered = Get-Offered -ProjectRoot $project } catch { $threw = $true; $offered = $null }
        Assert-True (-not $threw -and $null -ne $offered -and @($offered) -contains $secondRef -and @($offered) -notcontains '999-no-such-feature') "$($case.Name): the feature at intake is offered and nothing throws (offered: $(@($offered) -join ', '))"
    }

    # ---------------------------------------------------------------------------------------------------------------
    Write-Host '  --- how the record spells the folder'
    foreach ($spelling in @("specs/$secondRef/", ('specs' + [char]92 + $secondRef), (Join-Path (Join-Path $scratch 'spelling') "specs/$secondRef"))) {
        $project = Join-Path $scratch 'spelling'
        & $write $project "specs/$secondRef/spec.md" (& $authoredSpec $secondRef)
        & $write $project "specs/$secondRef/lens-applicability.json" $openController
        & $write $project '.specify/feature.json' (& $record $spelling $secondRef)
        $offered = Get-Offered -ProjectRoot $project
        Assert-True ($null -ne $offered -and @($offered).Count -eq 1 -and @($offered)[0] -eq $secondRef) "the record's folder '$($spelling.Replace($scratch, '<temp>'))' names the feature $secondRef (offered: $(@($offered) -join ', '))"
    }

    # ---------------------------------------------------------------------------------------------------------------
    Write-Host '  --- two open workshops are still refused, not collapsed'
    $project = Join-Path $scratch 'two-open'
    & $write $project "specs/$secondRef/spec.md" (& $authoredSpec $secondRef)
    & $write $project "specs/$secondRef/lens-applicability.json" $openController
    & $write $project "specs/$thirdRef/spec.md" (& $stubSpec $thirdRef)
    & $write $project "specs/$thirdRef/lens-applicability.json" $openController
    & $write $project '.specify/feature.json' (& $record "specs/$secondRef" $secondRef)
    $offered = Get-Offered -ProjectRoot $project
    Assert-True ($null -ne $offered -and @($offered).Count -eq 2 -and @($offered) -contains $secondRef -and @($offered) -contains $thirdRef) "a feature at intake and a different feature the record names are both offered (offered: $(@($offered) -join ', '))"
    $resolved = Resolve-With -ProjectRoot $project -Offered $offered -StartContextFeature $closedRef
    Assert-True (-not [bool]$resolved.valid -and [string]$resolved.reason -eq 'workshop-resolve-ambiguous') "and the resolve refuses to pick between them (valid: $($resolved.valid); reason: '$($resolved.reason)')"
}
finally {
    if ([IO.Directory]::Exists($scratch)) { [IO.Directory]::Delete($scratch, $true) }
}

if ($script:Failures -gt 0) {
    Write-Host ("workshop-candidates-name-the-created-feature: {0} of {1} assertions failed" -f $script:Failures, $script:Count)
    exit 1
}
Write-Host ("workshop-candidates-name-the-created-feature: all {0} assertions pass" -f $script:Count)
exit 0
