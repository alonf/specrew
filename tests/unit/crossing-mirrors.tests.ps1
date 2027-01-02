# Iteration 002, T021 (FR-030, SC-016; DRIFT-199-I002-009): the crossing mirrors and the ledger's word.
#
# DRIFT-199-I001-152: no writer owned state.md's phase at a crossing, so every project's state.md was
# wrong at every crossing, in the file a human opens to learn where they are. FR-030 as corrected at
# the plan verdict (DRIFT-199-I002-007): the crossing writer writes every enumerated COPY of
# last_authorized_boundary - state.md Current Phase (the boundary name) and plan.md Status (the
# validator's own enum, mapped) - in each file's existing vocabulary; state.md Iteration Status is
# derived by its own writer and touched only at iteration-closeout; the sync re-mirrors forward; the
# truth gate compares every copy and refuses a copy AHEAD of the store; a copy may lead by exactly the
# pending crossing during the arrival-to-verdict window.
#
# Every case asserts OBSERVABLE FILE OR STORE STATE, never that a call exists. Mutations that turn this
# file red: remove the Sync-SpecrewCrossingMirrors call from Add-SpecrewBoundaryAuthorization (1, 2);
# remove the forward-only rank check (4 rewrites the ahead copy); remove the pending-lead allowance (5);
# revert Set-TaskStatus to write 'complete' (6).
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
. (Join-Path $repoRoot 'extensions\specrew-speckit\scripts\shared-governance.ps1')
. (Join-Path $PSScriptRoot '..\support\cited-typed-turn.ps1')
. (Join-Path $repoRoot 'scripts\internal\gate-preflight.ps1')
. (Join-Path $repoRoot 'scripts\internal\task-progress.ps1')
$script:failCount = 0
function Write-Pass { param([string]$Message) Write-Host "PASS: $Message" -ForegroundColor Green }
function Write-Fail { param([string]$Message) Write-Host "FAIL: $Message" -ForegroundColor Red; $script:failCount++ }
function Assert-True { param([bool]$Condition, [string]$Message) if ($Condition) { Write-Pass $Message } else { Write-Fail $Message } }

function New-MirrorFixture {
    param(
        [string]$LastAuthorized,
        [string]$WorkingBoundary,
        [string]$CurrentPhase,
        [string]$IterationStatus = 'executing',
        [string]$PlanStatus,
        [string[]]$Extra = @()
    )
    $root = Join-Path ([System.IO.Path]::GetTempPath()) ("mirrors-{0}" -f [guid]::NewGuid().ToString('N').Substring(0, 10))
    $feature = Join-Path $root 'specs/001-feat'
    $iter = Join-Path $feature 'iterations/001'
    New-Item -ItemType Directory -Force -Path (Join-Path $root '.specrew') | Out-Null
    New-Item -ItemType Directory -Force -Path (Join-Path $iter 'quality') | Out-Null
    Set-Content -LiteralPath (Join-Path $feature 'spec.md') -Value "# Feature Specification: Feat`n`nBody." -Encoding UTF8
    $plan = @(
        '# Iteration Plan: 001', '', '**Schema**: v1', '**Spec**: [../../spec.md](../../spec.md)',
        ('**Status**: {0}' -f $PlanStatus), '**Capacity**: 1/20 story_points', '**Started**: 2026-08-29', '**Completed**:', '',
        '## Tasks', '',
        '| Task | Title | Requirement | Story | Effort | Owner | Owner File Globs | Status | Agent | Actual | Verdict |',
        '| ---- | ----- | ----------- | ----- | ------ | ----- | ---------------- | ------ | ----- | ------ | ------- |',
        '| T001 | Fixture task | FR-001 | US1 | 1.0 | Implementer | src/** | planned | | | |', ''
    ) -join "`n"
    Set-Content -LiteralPath (Join-Path $iter 'plan.md') -Value $plan -Encoding UTF8
    $state = @(
        '# Iteration State: 001', '', '**Schema**: v1', ('**Current Phase**: {0}' -f $CurrentPhase), ('**Iteration Status**: {0}' -f $IterationStatus),
        '**Last Completed Task**: (none)', '**Tasks Remaining**: T001', '**In Progress**: (none)', '**Baseline Ref**: 0000000000000000000000000000000000000000',
        '**Updated**: 2026-08-29T00:00:00Z', '', '## Execution Summary', '', '- Execution is in progress.', ''
    ) -join "`n"
    Set-Content -LiteralPath (Join-Path $iter 'state.md') -Value $state -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $iter 'quality/hardening-gate.md') -Value "# Hardening Gate`n`n**Overall Verdict**: ready`n**Post-Implementation Verification**: recorded in review.md`n**Verified At**: 2026-11-15T10:00:00Z" -Encoding UTF8
    foreach ($rel in $Extra) { Set-Content -LiteralPath (Join-Path $iter $rel) -Value ("# {0}" -f $rel) -Encoding UTF8 }
    Set-Content -LiteralPath (Join-Path $root '.gitignore') -Value ".specrew/`n" -Encoding UTF8
    & git -C $root init -q -b main
    & git -C $root config user.email 't@t'
    & git -C $root config user.name 't'
    & git -C $root add -A
    & git -C $root commit -q -m fixture
    $head = ([string](& git -C $root rev-parse HEAD)).Trim()
    $context = [ordered]@{
        schema = 'v2'
        boundary_enforcement = [ordered]@{
            enabled = $true; last_authorized_boundary = $LastAuthorized; pending_next_boundary = $null
            policy_classes = [ordered]@{ specify = 'human-judgment-required'; clarify = 'human-judgment-required'; plan = 'human-judgment-required'; tasks = 'human-judgment-required'; 'before-implement' = 'human-judgment-required'; 'review-signoff' = 'human-judgment-required'; retro = 'human-judgment-required'; 'iteration-closeout' = 'human-judgment-required'; 'feature-closeout' = 'human-judgment-required' }
            verdict_history = @(); bypass_history = @()
        }
        generated_at_utc = '2026-08-29T00:00:00Z'
        session_state = [ordered]@{ active = $true; boundary_type = $WorkingBoundary; feature_ref = '001-feat'; feature_path = $feature; iteration_number = '001'; auth_commit_hash = $head; recorded_at = '2026-08-29T00:00:00Z' }
    }
    [System.IO.File]::WriteAllText((Join-Path $root '.specrew/start-context.json'), ($context | ConvertTo-Json -Depth 12), [System.Text.UTF8Encoding]::new($false))
    return [pscustomobject]@{ Root = $root; Feature = $feature; Iter = $iter; Head = $head; StatePath = (Join-Path $iter 'state.md'); PlanPath = (Join-Path $iter 'plan.md') }
}
function Read-Meta { param([string]$Path, [string]$Label) return (Get-SpecrewMirrorMetadataValue -Path $Path -Label $Label) }
function Read-Enforcement { param([string]$Root) return (Get-Content -LiteralPath (Join-Path $Root '.specrew/start-context.json') -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 12).boundary_enforcement }

# ---------------------------------------------------------------------------------------------------
Write-Host 'Case 1: DRIFT-199-I001-152 reproduced then green - authorizing review-signoff writes both copies'
$f1 = New-MirrorFixture -LastAuthorized 'before-implement' -WorkingBoundary 'review-signoff' -CurrentPhase 'before-implement' -PlanStatus 'executing' -Extra @('review.md')
$null = Set-SpecrewPendingBoundaryCrossingScope -ProjectRoot $f1.Root -WorkingBoundary 'review-signoff' -BoundaryCommitHash $f1.Head -RecordedAt '2026-08-29T00:00:01Z' 2>$null
Assert-True ((Read-Meta $f1.StatePath 'Current Phase') -eq 'before-implement') 'before the verdict, state.md still says before-implement (the arrival is not the crossing)'
$cite = New-SpecrewCitedVerdictTurn -Text 'approved for review-signoff'
$auth1 = Add-SpecrewBoundaryAuthorization -ProjectRoot $f1.Root -CurrentBoundary 'before-implement' -AuthorizedBoundary 'review-signoff' -AuthorizingHuman 'unattributed' -VerdictText 'approved for review-signoff' -EvidenceSource 'hook-captured-from-transcript' @cite 2>$null
Assert-True ((Read-Meta $f1.StatePath 'Current Phase') -eq 'review-signoff') 'state.md Current Phase is review-signoff the moment the crossing is recorded'
Assert-True ((Read-Meta $f1.PlanPath 'Status') -eq 'reviewing') "plan.md Status is 'reviewing' - the validator's own word, mapped from the boundary"
Assert-True ((Read-Meta $f1.StatePath 'Iteration Status') -eq 'executing') 'state.md Iteration Status is untouched (derived by its own writer, not a copy)'
Assert-True ($null -ne $auth1.Mirrors -and @($auth1.Mirrors.Wrote).Count -eq 2) 'the writer reports the two copies it wrote'

Write-Host 'Case 2: iteration-closeout authorized - Current Phase, plan Status and Iteration Status all read complete/closeout'
$f2 = New-MirrorFixture -LastAuthorized 'retro' -WorkingBoundary 'iteration-closeout' -CurrentPhase 'retro' -IterationStatus 'ready-for-review' -PlanStatus 'retro' -Extra @('review.md', 'retro.md')
$null = Set-SpecrewPendingBoundaryCrossingScope -ProjectRoot $f2.Root -WorkingBoundary 'iteration-closeout' -BoundaryCommitHash $f2.Head -RecordedAt '2026-08-29T00:00:01Z' 2>$null
$cite = New-SpecrewCitedVerdictTurn -Text 'approved for iteration-closeout'
$null = Add-SpecrewBoundaryAuthorization -ProjectRoot $f2.Root -CurrentBoundary 'retro' -AuthorizedBoundary 'iteration-closeout' -AuthorizingHuman 'unattributed' -VerdictText 'approved for iteration-closeout' -EvidenceSource 'hook-captured-from-transcript' @cite 2>$null
Assert-True ((Read-Meta $f2.StatePath 'Current Phase') -eq 'iteration-closeout') 'state.md Current Phase is iteration-closeout'
Assert-True ((Read-Meta $f2.StatePath 'Iteration Status') -eq 'complete') 'state.md Iteration Status is complete - the one boundary-driven value it has'
Assert-True ((Read-Meta $f2.PlanPath 'Status') -eq 'complete') 'plan.md Status is complete'

Write-Host 'Case 3: the sync re-mirror heals a copy that is BEHIND the store'
$f3 = New-MirrorFixture -LastAuthorized 'review-signoff' -WorkingBoundary 'review-signoff' -CurrentPhase 'before-implement' -PlanStatus 'executing' -Extra @('review.md')
$r3 = Sync-SpecrewCrossingMirrors -ProjectRoot $f3.Root -AuthorizedBoundary 'review-signoff' -FeatureRef '001-feat' -IterationNumber '001' -Reason 'sync:test'
Assert-True ((Read-Meta $f3.StatePath 'Current Phase') -eq 'review-signoff' -and (Read-Meta $f3.PlanPath 'Status') -eq 'reviewing') 'both copies are brought forward to the store'
Assert-True (@(Get-SpecrewCrossingMirrorIssues -ProjectRoot $f3.Root -FeatureRef '001-feat' -IterationNumber '001').Count -eq 0) 'the truth check is clean after the re-mirror'

Write-Host 'Case 4: a copy AHEAD of the store is refused by name and never rewritten'
$f4 = New-MirrorFixture -LastAuthorized 'before-implement' -WorkingBoundary 'before-implement' -CurrentPhase 'retro' -PlanStatus 'retro'
$r4 = Sync-SpecrewCrossingMirrors -ProjectRoot $f4.Root -AuthorizedBoundary 'before-implement' -FeatureRef '001-feat' -IterationNumber '001' -Reason 'sync:test'
Assert-True ((Read-Meta $f4.StatePath 'Current Phase') -eq 'retro' -and (Read-Meta $f4.PlanPath 'Status') -eq 'retro') 'the ahead copies are left exactly as found'
$i4 = @(Get-SpecrewCrossingMirrorIssues -ProjectRoot $f4.Root -FeatureRef '001-feat' -IterationNumber '001')
Assert-True ($i4.Count -eq 2) 'the truth check names both ahead copies'
Assert-True (($i4 -join ' ') -match "state.md for iteration 001 says Current Phase 'retro', but the last authorized boundary is 'before-implement'" -and ($i4 -join ' ') -match 'correct the line by hand and record why in the drift log') 'the message names the file, the value, the authority, and the one action'

Write-Host 'Case 4b (feature 207 iteration 003 T034, FR-115): a check capped at the step being synced still gives the record''s real last boundary'
$f4b = New-MirrorFixture -LastAuthorized 'iteration-closeout' -WorkingBoundary 'iteration-closeout' -CurrentPhase 'iteration-closeout' -IterationStatus 'complete' -PlanStatus 'complete'
$i4b = @(Get-SpecrewCrossingMirrorIssues -ProjectRoot $f4b.Root -FeatureRef '001-feat' -IterationNumber '001' -BoundaryCeiling 'plan')
Assert-True ($i4b.Count -eq 3) ('the three copies of a closed iteration are out of step with its plan step ({0})' -f $i4b.Count)
Assert-True (@($i4b | Where-Object { $_ -match "the last authorized boundary is 'iteration-closeout'" -and $_ -match "compared only up to 'plan', the step being synced" }).Count -eq 3) 'each line gives iteration-closeout as the last boundary and says that the copies were compared only up to plan'
Assert-True (($i4b -join ' ') -notmatch "the last authorized boundary is 'plan'") 'and none says that plan is the last boundary'
Assert-True (($i4b -join ' ') -notmatch 'complete only when its closeout is authorized') 'and the Iteration Status line does not ask for a closeout that is authorized'
$i4c = @(Get-SpecrewCrossingMirrorIssues -ProjectRoot $f4.Root -FeatureRef '001-feat' -IterationNumber '001' -BoundaryCeiling 'before-implement')
Assert-True ($i4c.Count -eq 2 -and ($i4c -join ' ') -notmatch 'compared only up to') 'a check that is not capped says nothing about a cap'

Write-Host 'Case 5: a copy may lead the store by exactly the pending crossing (the arrival-to-verdict window)'
$f5 = New-MirrorFixture -LastAuthorized 'review-signoff' -WorkingBoundary 'retro' -CurrentPhase 'retro' -PlanStatus 'retro' -Extra @('review.md', 'retro.md')
$null = Set-SpecrewPendingBoundaryCrossingScope -ProjectRoot $f5.Root -WorkingBoundary 'retro' -BoundaryCommitHash $f5.Head -RecordedAt '2026-08-29T00:00:01Z' 2>$null
$r5 = Sync-SpecrewCrossingMirrors -ProjectRoot $f5.Root -AuthorizedBoundary 'review-signoff' -FeatureRef '001-feat' -IterationNumber '001' -Reason 'sync:retro'
Assert-True ((Read-Meta $f5.StatePath 'Current Phase') -eq 'retro') 'the lead by one pending crossing is left alone by the re-mirror'
Assert-True (@(Get-SpecrewCrossingMirrorIssues -ProjectRoot $f5.Root -FeatureRef '001-feat' -IterationNumber '001').Count -eq 0) 'and the truth check accepts it'

Write-Host 'Case 6 (DRIFT-199-I002-009): a task completed through the ledger writer passes the boundary preflight task-state check'
$f6 = New-MirrorFixture -LastAuthorized 'before-implement' -WorkingBoundary 'before-implement' -CurrentPhase 'before-implement' -PlanStatus 'executing'
$null = Set-TaskComplete -ProjectRoot $f6.Root -FeatureRef '001-feat' -IterationNumber '001' -TaskId 'T001' 2>$null
$ledger6 = Get-Content -LiteralPath (Join-Path $f6.Iter 'tasks-progress.yml') -Raw -Encoding UTF8
Assert-True ($ledger6 -match '(?m)^\s*status:\s*"?done"?\s*$' -and $ledger6 -notmatch '(?m)^\s*status:\s*"?complete"?\s*$') "the ledger holds 'done', the word every consumer reads - never 'complete'"
$pf6 = Invoke-SpecrewGatePreflight -ProjectRoot $f6.Root -BoundaryType 'before-implement' -FeatureRef '001-feat' -IterationNumber '001'
$ts6 = @($pf6.checks | Where-Object { $_.name -eq 'task-state' })
Assert-True ($ts6.Count -eq 1 -and [string]$ts6[0].status -eq 'pass') 'the preflight task-state check passes on the writer''s own output'

Write-Host 'Case 7: CRLF records (the live tree writes state.md with CRLF) are read and written like LF ones'
$f7 = New-MirrorFixture -LastAuthorized 'review-signoff' -WorkingBoundary 'review-signoff' -CurrentPhase 'before-implement' -PlanStatus 'executing' -Extra @('review.md')
foreach ($pth in @($f7.StatePath, $f7.PlanPath)) {
    $txt = Get-Content -LiteralPath $pth -Raw -Encoding UTF8
    [System.IO.File]::WriteAllText($pth, ($txt -replace "`r?`n", "`r`n"), [System.Text.UTF8Encoding]::new($false))
}
Assert-True ((Read-Meta $f7.StatePath 'Current Phase') -eq 'before-implement') 'a CRLF Current Phase line is read'
$r7 = Sync-SpecrewCrossingMirrors -ProjectRoot $f7.Root -AuthorizedBoundary 'review-signoff' -FeatureRef '001-feat' -IterationNumber '001' -Reason 'sync:crlf'
Assert-True (@($r7.Wrote).Count -eq 2 -and (Read-Meta $f7.StatePath 'Current Phase') -eq 'review-signoff' -and (Read-Meta $f7.PlanPath 'Status') -eq 'reviewing') 'both CRLF copies are written forward'
Assert-True (((Get-Content -LiteralPath $f7.StatePath -Raw -Encoding UTF8) -split "`n" | Where-Object { $_ -match '^\*\*Current Phase\*\*' } | Select-Object -First 1) -match "`r$") 'the CRLF line ending is preserved by the rewrite'

Write-Host 'Case 8 (feature 207 iteration 002 T020, FR-071): the closeout guidance does not tell the agent to write what the closeout gate refuses'
# What the gate refuses: a state.md that says the iteration is complete while the last approval is the retro and no
# closeout is being asked for. That is where an agent stands that reads "Iteration Status: complete" in the closeout
# guidance and writes it before the closeout sync; reproduced on a walked project, where the sync then exits 1
# (207 iteration 002 drift log, T020's record). The gate is right and stays; the guidance must not lead into it.
$f8 = New-MirrorFixture -LastAuthorized 'retro' -WorkingBoundary 'retro' -CurrentPhase 'retro' -IterationStatus 'complete' -PlanStatus 'retro' -Extra @('review.md', 'retro.md')
$i8 = @(Get-SpecrewCrossingMirrorIssues -ProjectRoot $f8.Root -FeatureRef '001-feat' -IterationNumber '001' -BoundaryCeiling 'iteration-closeout')
Assert-True ($i8.Count -eq 1 -and $i8[0] -match "says Iteration Status 'complete', but the last authorized boundary is 'retro'" -and $i8[0] -match 'no closeout is pending') ("the gate of the closeout sync refuses a state file that says complete before the closeout is asked for ({0} issue(s))" -f $i8.Count)
$f8b = New-MirrorFixture -LastAuthorized 'retro' -WorkingBoundary 'retro' -CurrentPhase 'retro' -IterationStatus 'ready-for-review' -PlanStatus 'retro' -Extra @('review.md', 'retro.md')
Assert-True (@(Get-SpecrewCrossingMirrorIssues -ProjectRoot $f8b.Root -FeatureRef '001-feat' -IterationNumber '001' -BoundaryCeiling 'iteration-closeout').Count -eq 0) 'and accepts the line as the task writer leaves it when every task is done'
$null = Sync-SpecrewCrossingMirrors -ProjectRoot $f8b.Root -AuthorizedBoundary 'iteration-closeout' -FeatureRef '001-feat' -IterationNumber '001' -Reason 'test:closeout-approved'
Assert-True ((Read-Meta $f8b.StatePath 'Iteration Status') -eq 'complete') 'Specrew writes the line itself once the closeout is approved'
foreach ($copy in @('extensions/specrew-speckit/refocus/iteration-closeout.md', '.specify/extensions/specrew-speckit/refocus/iteration-closeout.md')) {
    $guidance = Get-Content -LiteralPath (Join-Path $repoRoot $copy) -Raw -Encoding UTF8
    $item1 = [regex]::Match($guidance, '(?m)^1\. .*$').Value
    $mentions = [regex]::Matches($item1, 'Iteration Status: complete').Count
    $saysWho = $item1 -match 'Specrew writes `Iteration Status: complete`' -and $item1 -match 'when the human approves the closeout'
    $saysNot = $item1 -match 'Do not write it yourself' -and $item1 -match 'the closeout sync refuses'
    Assert-True ($mentions -eq 1 -and $saysWho -and $saysNot) ("{0}: item 1 names the line once, as the line Specrew writes when the human approves the closeout, and tells the agent not to write it before (mentions: {1}; says who writes it: {2}; says not to: {3})" -f $copy, $mentions, $saysWho, $saysNot)
}

Write-Host ''
Write-Host 'Case 9 (feature 207 iteration 002, review round 2, finding-c29032ccadd66368): a line writer changes its line and nothing else, and reports the bytes it read and wrote'
# The two writers the mirror calls now read a file once, as bytes, and write it once, so that a refused sync can undo
# exactly their writes. What they leave on disk must be what they left before that change, byte for byte: a writer that
# normalised line ends on its way through would rewrite a whole state file at every crossing. Compared against the
# writers of the commit before on 29 inputs when this was written (207 iteration 002 drift log); pinned here.
$case9Root = Join-Path ([System.IO.Path]::GetTempPath()) ("mirror-writers-{0}" -f [guid]::NewGuid().ToString('N').Substring(0, 10))
New-Item -ItemType Directory -Force -Path $case9Root | Out-Null
$case9Utf8 = [Text.UTF8Encoding]::new($false)
function Invoke-Case9Writer {
    param([string]$Name, [byte[]]$Content, [scriptblock]$Write)
    $path = Join-Path $case9Root ($Name + '.md')
    [IO.File]::WriteAllBytes($path, $Content)
    $stamp = [datetime]::new(2020, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)
    [IO.File]::SetLastWriteTimeUtc($path, $stamp)
    $result = & $Write $path
    [pscustomobject]@{ Result = $result; After = [IO.File]::ReadAllBytes($path); Written = ([IO.File]::GetLastWriteTimeUtc($path) -ne $stamp) }
}
function Test-Case9Bytes { param([byte[]]$Left, [byte[]]$Right) ($null -ne $Left) -and ($null -ne $Right) -and [System.Linq.Enumerable]::SequenceEqual([byte[]]$Left, [byte[]]$Right) }
$setStatus = { param($p) Set-SpecrewMarkdownMetadataLine -Path $p -Label 'Status' -Value 'executing' }
$setDate = { param($p) Set-SpecrewPlanCompletedDate -Path $p -Date '2026-12-29' }

$mixedIn = $case9Utf8.GetBytes("# Plan`r`n`n**Status**: planning`r`n**Started**: 2026-01-01`n`r`ncaf$([char]0xE9) $([char]0x2014) mixed`n")
$mixedOut = $case9Utf8.GetBytes("# Plan`r`n`n**Status**: executing`r`n**Started**: 2026-01-01`n`r`ncaf$([char]0xE9) $([char]0x2014) mixed`n")
$mixed = Invoke-Case9Writer -Name 'mixed' -Content $mixedIn -Write $setStatus
Assert-True (Test-Case9Bytes $mixed.After $mixedOut) 'a file with mixed line ends keeps every line end as it was: only the value of the line changes'
Assert-True ([bool]$mixed.Result.Changed -and (Test-Case9Bytes $mixed.Result.BytesBefore $mixedIn) -and (Test-Case9Bytes $mixed.Result.BytesAfter $mixedOut)) 'the write reports the bytes it read and the bytes it wrote, and they are what was on disk before and after'

$noEol = Invoke-Case9Writer -Name 'no-final-eol' -Content ($case9Utf8.GetBytes("# Plan`r`n`r`n**Status**: planning")) -Write $setStatus
Assert-True (Test-Case9Bytes $noEol.After ($case9Utf8.GetBytes("# Plan`r`n`r`n**Status**: executing"))) 'a file with no line end after its last line gets none'

$sameIn = $case9Utf8.GetBytes("# Plan`r`n`n**Status**: executing`n")
$same = Invoke-Case9Writer -Name 'same-value' -Content $sameIn -Write $setStatus
Assert-True (-not $same.Written -and (Test-Case9Bytes $same.After $sameIn) -and -not [bool]$same.Result.Changed -and $null -eq $same.Result.PSObject.Properties['BytesAfter']) 'a line that already holds the value is not written at all, and no write is reported'

$lacksIn = $case9Utf8.GetBytes("# Plan`n`n**Started**: 2026-01-01`n")
$lacks = Invoke-Case9Writer -Name 'lacks' -Content $lacksIn -Write $setStatus
Assert-True (-not $lacks.Written -and (Test-Case9Bytes $lacks.After $lacksIn) -and -not [bool]$lacks.Result.Found) 'a file without the line is left alone and reported as without it'

$empty = Invoke-Case9Writer -Name 'empty' -Content ([byte[]]@()) -Write $setStatus
Assert-True (-not $empty.Written -and $empty.After.Length -eq 0 -and -not [bool]$empty.Result.Found -and -not [bool]$empty.Result.Changed) 'an empty file is left empty and reported as a file without the line (before review round 2 the writer failed on it; the mirror never reaches the writer with one, because its own read of the line fails first)'

$dateIn = $case9Utf8.GetBytes("# Plan`r`n**Status**: complete`nrest`r`n")
$dateOut = $case9Utf8.GetBytes("# Plan`r`n**Status**: complete`n**Completed**: 2026-12-29`nrest`r`n")
$date = Invoke-Case9Writer -Name 'date-mixed' -Content $dateIn -Write $setDate
Assert-True (Test-Case9Bytes $date.After $dateOut) 'the completed date is added after its anchor with the anchor''s own line end, and every other byte stays'
Assert-True ([bool]$date.Result.Changed -and (Test-Case9Bytes $date.Result.BytesBefore $dateIn) -and (Test-Case9Bytes $date.Result.BytesAfter $dateOut)) 'that write reports the bytes it read and the bytes it wrote too'
$recordedIn = $case9Utf8.GetBytes("**Status**: complete`n**Completed**: 2026-05-05`n")
$recorded = Invoke-Case9Writer -Name 'date-recorded' -Content $recordedIn -Write $setDate
Assert-True (-not $recorded.Written -and (Test-Case9Bytes $recorded.After $recordedIn) -and -not [bool]$recorded.Result.Changed -and $null -eq $recorded.Result.BytesAfter) 'a recorded date is kept, the file is not written, and no write is reported'

# What the mirror hands a caller that may have to undo it: one entry for each write, in order, each based on what the
# one before it wrote.
$f9 = New-MirrorFixture -LastAuthorized 'iteration-closeout' -WorkingBoundary 'iteration-closeout' -CurrentPhase 'retro' -IterationStatus 'ready-for-review' -PlanStatus 'retro' -Extra @('review.md', 'retro.md')
$stateBefore9 = [IO.File]::ReadAllBytes($f9.StatePath); $planBefore9 = [IO.File]::ReadAllBytes($f9.PlanPath)
$writes9 = [System.Collections.Generic.List[object]]::new()
$r9 = Sync-SpecrewCrossingMirrors -ProjectRoot $f9.Root -AuthorizedBoundary 'iteration-closeout' -FeatureRef '001-feat' -IterationNumber '001' -Reason 'test:writes-reported' -CopyWrites $writes9
$stateWrites9 = @($writes9 | Where-Object { [string]$_.Path -eq [string]$f9.StatePath }); $planWrites9 = @($writes9 | Where-Object { [string]$_.Path -eq [string]$f9.PlanPath })
Assert-True (@($r9).Count -eq 1 -and $stateWrites9.Count -eq 2 -and $planWrites9.Count -eq 2) ("the closeout's write forward returns its one result and reports two writes to state.md and two to plan.md (found {0} and {1})" -f $stateWrites9.Count, $planWrites9.Count)
$chained9 = $stateWrites9.Count -eq 2 -and $planWrites9.Count -eq 2 -and
    (Test-Case9Bytes $stateWrites9[0].Bytes $stateBefore9) -and (Test-Case9Bytes $stateWrites9[1].Bytes $stateWrites9[0].Written) -and (Test-Case9Bytes $stateWrites9[1].Written ([IO.File]::ReadAllBytes($f9.StatePath))) -and
    (Test-Case9Bytes $planWrites9[0].Bytes $planBefore9) -and (Test-Case9Bytes $planWrites9[1].Bytes $planWrites9[0].Written) -and (Test-Case9Bytes $planWrites9[1].Written ([IO.File]::ReadAllBytes($f9.PlanPath)))
Assert-True $chained9 'for each file the first write is based on what the file held, each later write on what the one before it wrote, and the last one is what the file holds'
$writes9b = [System.Collections.Generic.List[object]]::new()
$null = Sync-SpecrewCrossingMirrors -ProjectRoot $f9.Root -AuthorizedBoundary 'iteration-closeout' -FeatureRef '001-feat' -IterationNumber '001' -Reason 'test:nothing-to-write' -CopyWrites $writes9b
Assert-True ($writes9b.Count -eq 0) 'a write forward that has nothing to change reports no write'
try { Remove-Item -LiteralPath $case9Root -Recurse -Force -ErrorAction SilentlyContinue } catch { $null = $_ }
try { Remove-Item -LiteralPath $f9.Root -Recurse -Force -ErrorAction SilentlyContinue } catch { $null = $_ }

foreach ($f in @($f1, $f2, $f3, $f4, $f5, $f6, $f7, $f8, $f8b)) { try { Remove-Item -LiteralPath $f.Root -Recurse -Force -ErrorAction SilentlyContinue } catch { $null = $_ } }
if ($script:failCount -gt 0) { throw ("crossing-mirrors: {0} assertion(s) failed" -f $script:failCount) }
Write-Host 'crossing-mirrors: all assertions passed' -ForegroundColor Green
