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

    # ---------------------------------------------------------------------------------------------------------------
    # Feature 207 iteration 003 T032 (FR-113; that iteration's drift log, DRIFT-026): a finished workshop's answers are
    # not verified again by the candidate look-up once the work is in an iteration. Counted here: how often the product's
    # own receipt check is called, through a wrapper with its full signature.
    Write-Host '  --- 003 T032: a finished workshop in an iteration'
    . (Join-Path $repoRoot 'tests/support/typed-workshop.ps1')
    . (Join-Path $repoRoot 'extensions/specrew-speckit/scripts/workshop-authority-store.ps1')
    . (Join-Path $repoRoot 'scripts/internal/design-analysis-gate.ps1')
    Set-StrictMode -Off
    $cannotText = & $functionText 'Test-SpecrewWorkshopCannotBeActive'
    if ($null -ne $cannotText) { . ([scriptblock]::Create($cannotText)) }
    $script:Verified = 0
    $script:RealReceiptCheck = ${function:Test-SpecrewWorkshopAuthorityReceipt}
    $finishedRef = '103-finished-feature'
    $lenses = @('architecture-core', 'data-storage', 'ui-ux')
    # A project whose workshop has three typed answers and a typed agenda. -Change edits the controller afterwards.
    $newFinished = {
        param([string]$Name, [scriptblock]$Change = $null)
        $root = Join-Path $scratch ('t032-' + $Name)
        & $write $root "specs/$finishedRef/spec.md" (& $authoredSpec $finishedRef)
        & $write $root '.specify/feature.json' (& $record "specs/$finishedRef" $finishedRef)
        & $write $root '.specify/extensions/specrew-speckit/knowledge/design-lenses/index.yml' ((@('lenses:') + @($lenses | ForEach-Object { "  - id: $_" })) -join "`n")
        $map = [ordered]@{}
        foreach ($lens in $lenses) {
            $map[$lens] = [ordered]@{ agenda = @('q1'); decision = 'decided'; depth = 'light'; moved_on = $true; confirmation = 'human-confirmed'; confirmation_scope = 'lens-question' }
            & $write $root "specs/$finishedRef/workshop/$lens.md" "# $lens`n`nDecided.`n"
        }
        $file = "specs/$finishedRef/lens-applicability.json"
        & $write $root $file (([ordered]@{ schema_version = '1.1'; workshop_intake = $true; confirmation_required = $true; agenda_contract = 'complete-coverage-v1'; agenda_status = 'confirmed'
                    selected = $lenses; agenda_confirmation = 'human-confirmed'; agenda_confirmation_scope = 'lens-selection'; workshop = $map }) | ConvertTo-Json -Depth 12)
        Add-SpecrewTestTypedAnswers -ProjectRoot $root -FeatureRef $finishedRef
        if ($null -ne $Change) {
            $doc = Get-Content -LiteralPath (Join-Path $root $file) -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable -Depth 20
            $text = & $Change $doc
            & $write $root $file $(if ($text -is [string]) { $text } else { $doc | ConvertTo-Json -Depth 20 })
        }
        return $root
    }
    $unproven = { param($d) $d['workshop']['ui-ux']['human_turn_receipt'] = 'receipt-nobody-typed' }
    $open = { param($d) $d['workshop']['ui-ux']['moved_on'] = $false }
    $state = { param([string]$Root) Get-SpecrewWorkshopLifecycleState -ProjectRoot $Root -FeatureRef $finishedRef }
    # One resolve, as the turn end makes it, and how many answers it verified.
    $look = {
        param([string]$Root, [string]$Feature = $finishedRef, [string]$Iteration = '001', [bool]$Boundary = $true, [string]$Context = 'readable')
        $script:Verified = 0
        $answer = Resolve-SpecrewWorkshopQuestionPause -ProjectRoot $Root -BootstrapDir $bootstrapDir -ActiveFeatureRef $Feature -ActiveIterationNumber $Iteration `
            -HasActiveLifecycleBoundary $Boundary -StartContextState $Context -LastAssistantText 'Shall I go on?' -HasPendingVerdict $false -WorkshopFeatureCandidates (Get-Offered -ProjectRoot $Root)
        return [pscustomobject]@{ Verified = $script:Verified; Valid = [bool]$answer.valid; Reason = [string]$answer.reason; Via = [string]$answer.resolved_via; Lens = [string]$answer.lens }
    }

    $finished = & $newFinished 'finished'
    $forged = & $newFinished 'forged' $unproven
    $opened = & $newFinished 'open' $open
    $plain = @($finished, $forged, $opened | ForEach-Object { $s = & $state $_; "$($s.status) $($s.reason)" }) -join '; '
    function Test-SpecrewWorkshopAuthorityReceipt {
        [CmdletBinding()]
        param([Parameter(Mandatory)][string] $ProjectRoot, [Parameter(Mandatory)][string] $FeatureRef, [Parameter(Mandatory)][string] $Phase, [AllowNull()][string] $Lens,
            [Parameter(Mandatory)][string] $ReceiptId, [Parameter(Mandatory)][string] $Confirmation, [Parameter(Mandatory)][string] $ConfirmationScope, [AllowNull()][string] $AgendaDigest)
        $script:Verified++
        return (& $script:RealReceiptCheck @PSBoundParameters)
    }
    $wrapped = @($finished, $forged, $opened | ForEach-Object { $s = & $state $_; "$($s.status) $($s.reason)" }) -join '; '
    Assert-True ($plain -ceq 'complete workshop-complete; invalid workshop-completed-human-turn-receipt-invalid; active workshop-active' -and $wrapped -ceq $plain -and $script:Verified -gt 0) (
        "the three files are finished, finished with an answer nobody typed, and open, and the counter changes no answer ($plain | $wrapped; counted: $($script:Verified))")

    $r = & $look $finished
    Assert-True ($r.Verified -eq 0) "in an iteration, a finished workshop's answers are not verified again (verified: $($r.Verified))"
    Assert-True (-not $r.Valid -and $r.Reason -ceq 'workshop-applicability-absent' -and $r.Via -ceq 'start-context') "and the answer is the one of the iteration's own workshop, as before (valid: $($r.Valid); reason: '$($r.Reason)'; via: '$($r.Via)')"
    $r = & $look $forged
    Assert-True ($r.Verified -eq 0 -and $r.Reason -ceq 'workshop-applicability-absent') "the same with one answer nobody typed: in an iteration nothing is verified and nothing is said (verified: $($r.Verified); reason: '$($r.Reason)')"

    Write-Host '  --- 003 T032: before the first boundary nothing changes'
    $r = & $look $forged -Iteration '' -Boundary $false
    Assert-True ($r.Verified -gt 0 -and -not $r.Valid -and $r.Reason -ceq 'workshop-completed-human-turn-receipt-invalid') "a workshop that claims to be complete with an answer nobody typed is still found out (verified: $($r.Verified); reason: '$($r.Reason)')"
    $r = & $look $finished -Iteration '' -Boundary $false
    Assert-True ($r.Verified -gt 0 -and $r.Reason -ceq 'workshop-complete') "and a finished one is still checked (verified: $($r.Verified); reason: '$($r.Reason)')"

    Write-Host '  --- 003 T032: an open workshop is verified and stays the active one'
    foreach ($place in @(@{ Name = 'in an iteration'; Iteration = '001'; Boundary = $true }, @{ Name = 'before the first boundary'; Iteration = ''; Boundary = $false })) {
        $r = & $look $opened -Iteration $place.Iteration -Boundary $place.Boundary
        Assert-True ($r.Verified -gt 0 -and $r.Valid -and $r.Lens -ceq 'ui-ux') "$($place.Name): the open lens is the one asked about (verified: $($r.Verified); valid: $($r.Valid); lens: '$($r.Lens)')"
    }

    Write-Host '  --- 003 T032: a position that is not proven gets the full check'
    foreach ($place in @(
            @{ Name = 'no start context'; With = @{ Context = 'absent' } },
            @{ Name = 'no iteration number'; With = @{ Iteration = '' } },
            @{ Name = 'no boundary recorded'; With = @{ Boundary = $false } },
            @{ Name = 'another feature in the start context'; With = @{ Feature = $closedRef } },
            @{ Name = 'no feature in the start context'; With = @{ Feature = '' } })) {
        $with = $place.With
        $r = & $look $finished @with
        Assert-True ($r.Verified -gt 0) "$($place.Name): the answers are verified as before (verified: $($r.Verified); reason: '$($r.Reason)')"
    }
    $r = & $look $finished -Context 'unreadable'
    Assert-True (-not $r.Valid -and $r.Reason -ceq 'workshop-start-context-unreadable') "a start context that cannot be read is answered as before (reason: '$($r.Reason)')"

    Write-Host '  --- 003 T032: where the file says that a workshop cannot be active, the strict reader never says that it is'
    $variants = [ordered]@{
        'finished' = $null; 'an answer nobody typed' = $unproven; 'an open last lens' = $open
        'an open first lens' = { param($d) $d['workshop']['architecture-core']['moved_on'] = $false }
        'moved on as text' = { param($d) $d['workshop']['ui-ux']['moved_on'] = 'true' }
        'moved on as a number' = { param($d) $d['workshop']['ui-ux']['moved_on'] = 1 }
        'moved on as null' = { param($d) $d['workshop']['ui-ux']['moved_on'] = $null }
        'no moved-on mark' = { param($d) $d['workshop']['ui-ux'].Remove('moved_on') }
        'a lens with no record' = { param($d) $d['workshop'].Remove('ui-ux') }
        'a lens record of null' = { param($d) $d['workshop']['ui-ux'] = $null }
        'a lens record that is a list' = { param($d) $d['workshop']['ui-ux'] = @(@{ moved_on = $true }) }
        'a lens record that is text' = { param($d) $d['workshop']['ui-ux'] = 'moved_on' }
        'an empty selection' = { param($d) $d['selected'] = @() }
        'no selection' = { param($d) $d.Remove('selected') }
        'a selection that is text' = { param($d) $d['selected'] = 'ui-ux' }
        'a selection with null' = { param($d) $d['selected'] = @('architecture-core', $null) }
        'a lens selected twice' = { param($d) $d['selected'] = @('ui-ux', 'ui-ux') }
        'an agenda not confirmed yet' = { param($d) $d['agenda_status'] = 'pending-confirmation' }
        'a newly opened workshop' = { param($d) $openController }
        'no agenda status' = { param($d) $d.Remove('agenda_status') }
        'an agenda status in other letters' = { param($d) $d['agenda_status'] = 'Confirmed' }
        'no workshop map' = { param($d) $d.Remove('workshop') }
        'a workshop map that is a list' = { param($d) $d['workshop'] = @() }
        'a file that is not JSON' = { param($d) '{ not json' }
        'an empty file' = { param($d) '' }
        'a file that is a list' = { param($d) '[]' }
        'a file over the size limit' = { param($d) $d['filler'] = ('x' * 262144) }
    }
    $said = 0; $active = 0; $wrong = @(); $n = 0
    foreach ($name in $variants.Keys) {
        $root = & $newFinished ('v' + (++$n)) $variants[$name]
        $cannot = if ($null -ne $cannotText) { [bool](Test-SpecrewWorkshopCannotBeActive -ProjectRoot $root -FeatureRef $finishedRef) } else { $false }
        $strict = [string](& $state $root).status
        if ($cannot) { $said++ }
        if ($strict -eq 'active') { $active++ }
        if ($cannot -and $strict -eq 'active') { $wrong += $name }
        if ($name -in @('finished', 'an answer nobody typed')) { Assert-True $cannot "${name}: the file alone says that it cannot be active" }
        elseif ($name -notin @('a lens selected twice')) { Assert-True (-not $cannot) "${name}: the file alone does not say so, and the full check runs" }
    }
    Assert-True ($wrong.Count -eq 0 -and $active -ge 4) "over $($variants.Count) files the two never disagree (said 'cannot be active': $said; active by the strict reader: $active; wrong: $($wrong -join ', '))"
    $cannot = if ($null -ne $cannotText) { [bool](Test-SpecrewWorkshopCannotBeActive -ProjectRoot $finished -FeatureRef '199-no-such-feature') } else { $null }
    Assert-True ($cannot -eq $false -and $null -ne $cannot) 'no workshop file: the file does not say so'

    Write-Host '  --- 003 T032: the specify gate still refuses an answer nobody typed in a file that claims to be complete'
    $gate = { param([string]$Root) @(Test-SpecrewLensWorkshopRecords -ArtifactPath (Join-Path $Root "specs/$finishedRef/lens-applicability.json") -RequireTypedAnswers) }
    $refused = & $gate $forged
    Assert-True (@($refused | Where-Object { $_ -match 'ui-ux' }).Count -gt 0) "it names the lens (said: $(@($refused) -join ' | '))"
    $passed = & $gate $finished
    Assert-True (@($passed).Count -eq 0) "and passes the finished one (said: $(@($passed) -join ' | '))"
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
