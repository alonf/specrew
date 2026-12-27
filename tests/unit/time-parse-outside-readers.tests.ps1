#requires -Version 7.0
# Feature 207 iteration 002 T019 (FR-070). On the path that decides whether a line the human typed counts, a stored time
# is read through a reading function, never by a parse that leaves the zone to the machine.
#
# The defect class, five times so far (E221 was the fifth): a time is stored as UTC text; it comes back from the JSON
# reader as a date, or as text with no zone; a plain parse or a cast then reads it as the machine's local time. At UTC
# nothing shows, so CI is green; east or west of UTC the time is hours off and a rule that compares it misfires.
#
# What this suite does. It reads the scripts of the authority and hook path as syntax trees and finds every place that
# turns something into a date:
#   - a call of Parse, TryParse, ParseExact or TryParseExact on [datetime] or [DateTimeOffset] that does not say
#     AssumeUniversal, which is the word that tells .NET what a text with no zone means;
#   - a cast to [datetime] or [DateTimeOffset], and "-as" one of them;
#   - Get-Date given a value.
# A place inside a reading function is the reader's own work. A cast of a variable that only ever holds what a reading
# function returned is not a parse. Every other place must be in the reviewed list below, with the number of places in
# that function and why they are safe. A new place makes the suite fail and says what to do.
#
# What it does not see, said plainly: a parameter declared with a date type (the caller's value is converted there), a
# time that reaches a comparison as text, and any script outside the files listed. The rest of the code is after this
# iteration (T018).
#
# This is a test, not a gate: it runs with the repository's suites and stops nothing a user does.
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:AssertionCount = 0
$script:Failures = [Collections.Generic.List[string]]::new()
function Assert-True {
    param([bool] $Condition, [string] $Message)
    $script:AssertionCount++
    if (-not $Condition) { $script:Failures.Add($Message); Write-Host "FAIL: $Message" -ForegroundColor Red; return }
    Write-Host "PASS: $Message" -ForegroundColor Green
}

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..')).Path

# The authority and hook path: the seven files of 002 T017, the accessor the handover store's times come from, and the
# deployed scripts' reader. The dispatcher exists twice; another suite holds the two copies equal.
$scope = @(
    'scripts/internal/bootstrap/HumanAuthorityStore.ps1',
    'scripts/internal/bootstrap/HandoverStore.ps1',
    'scripts/internal/bootstrap/ConversationCaptureAccessor.ps1',
    'scripts/internal/specrew-hook-dispatcher.ps1',
    'extensions/specrew-speckit/scripts/specrew-hook-dispatcher.ps1',
    'extensions/specrew-speckit/scripts/workshop-authority-store.ps1',
    'extensions/specrew-speckit/scripts/turn-end-store.ps1',
    'extensions/specrew-speckit/scripts/specrew-conformance-provider.ps1',
    'extensions/specrew-speckit/scripts/timestamp-read.ps1'
)

# The functions in those files whose work is to read a time. A stored time goes through one of them.
$readers = @(
    'ConvertTo-SpecrewAuthorityInstant',
    'ConvertTo-DispatcherInstant',
    'ConvertTo-DispatcherEpochMilliseconds',
    'ConvertTo-SpecrewWorkshopInstant',
    'ConvertTo-SpecrewProviderUtcTimestamp',
    'ConvertTo-SpecrewUtcTimestamp'
)

# The reviewed places: file name, function, how many places, and why they are safe as written. Each was read for 002
# T017 (the iteration's drift record, DRIFT-019, has them by class). Keep this list short: a place that can go through
# a reading function should, and then its line here is removed.
$reviewed = @(
    @{ File = 'HumanAuthorityStore.ps1'; Function = 'Read-SpecrewReviewSignoffOverrideRequest'; Count = 1; Why = 'a validity check; the value is not used' }
    @{ File = 'HumanAuthorityStore.ps1'; Function = 'Get-SpecrewReviewSignoffOverrideAuthorization'; Count = 1; Why = 'a validity check; the value is not used' }
    @{ File = 'HumanAuthorityStore.ps1'; Function = 'Invoke-SpecrewItemDeferralLanding'; Count = 1; Why = "the caller's own now, written by the caller from UTC in round-trip form" }
    @{ File = 'HumanAuthorityStore.ps1'; Function = 'Write-SpecrewDeferDecisionEntry'; Count = 1; Why = "the caller's own now, written by the caller from UTC in round-trip form" }
    @{ File = 'HandoverStore.ps1'; Function = 'Get-SpecrewRollingHandover'; Count = 2; Why = 'safe while the writer writes a zone designator, and it does; a freshness check' }
    @{ File = 'HandoverStore.ps1'; Function = 'Get-SpecrewHandoverAgeText'; Count = 2; Why = 'safe while the writer writes a zone designator, and it does; text for the human' }
    @{ File = 'HandoverStore.ps1'; Function = 'Get-SpecrewResumeFromDisk'; Count = 2; Why = 'safe while the writer writes a zone designator, and it does; notes against decisions' }
    @{ File = 'workshop-authority-store.ps1'; Function = 'Get-SpecrewReplyRecordingDegradedSince'; Count = 2; Why = 'safe while the dispatcher writes a zone designator, and it does' }
    @{ File = 'workshop-authority-store.ps1'; Function = 'Get-SpecrewReplyRecordingRecoveryRequest'; Count = 2; Why = 'safe while the writer writes a zone designator, and it does' }
    @{ File = 'workshop-authority-store.ps1'; Function = 'Get-SpecrewReplyRecordingRecoveryAsk'; Count = 3; Why = "the caller's own now, and a time this store wrote with a zone designator" }
    @{ File = 'workshop-authority-store.ps1'; Function = 'Invoke-SpecrewReplyRecordingRecoveryIfApproved'; Count = 1; Why = "the caller's own now, written by the caller from UTC in round-trip form" }
    @{ File = 'workshop-authority-store.ps1'; Function = 'Get-SpecrewWorkshopTurnReceiptOutcome'; Count = 1; Why = 'safe while the writer writes a zone designator, and it does' }
    @{ File = 'turn-end-store.ps1'; Function = 'Get-SpecrewTurnTokenSessionLabel'; Count = 1; Why = "a token's time, already an instant, for a label shown to the human" }
    @{ File = 'turn-end-store.ps1'; Function = 'Get-SpecrewPresentedCrossingDecision'; Count = 1; Why = "the caller's own now, passed as an instant" }
)

$typePattern = '^(System\.)?(DateTime|DateTimeOffset)$'

function Get-TimeParsePlace {
    # Every place in one script that turns something into a date, outside the reading functions, with its function.
    param([Parameter(Mandatory)][string]$Path, [string[]]$ReaderName = @())
    $tokens = $null; $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$tokens, [ref]$errors)
    if (@($errors).Count -gt 0) { throw "cannot parse $Path" }
    $nodes = $ast.FindAll({
            param($n)
            if ($n -is [System.Management.Automation.Language.InvokeMemberExpressionAst]) {
                if (-not ($n.Expression -is [System.Management.Automation.Language.TypeExpressionAst])) { return $false }
                if ($n.Expression.TypeName.FullName -notmatch $typePattern) { return $false }
                if (-not ($n.Member -is [System.Management.Automation.Language.StringConstantExpressionAst])) { return $false }
                if ($n.Member.Value -notmatch '^(Try)?Parse(Exact)?$') { return $false }
                $arguments = (@($n.Arguments | ForEach-Object { $_.Extent.Text }) -join ' ')
                return ($arguments -notmatch 'AssumeUniversal')
            }
            if ($n -is [System.Management.Automation.Language.ConvertExpressionAst]) {
                return ($n.Type.TypeName.FullName -match $typePattern)
            }
            if ($n -is [System.Management.Automation.Language.BinaryExpressionAst]) {
                return ($n.Operator -eq [System.Management.Automation.Language.TokenKind]::As) -and
                ($n.Right -is [System.Management.Automation.Language.TypeExpressionAst]) -and
                ($n.Right.TypeName.FullName -match $typePattern)
            }
            if ($n -is [System.Management.Automation.Language.CommandAst]) {
                if ($n.GetCommandName() -ne 'Get-Date') { return $false }
                $elements = @($n.CommandElements)
                for ($i = 1; $i -lt $elements.Count; $i++) {
                    $element = $elements[$i]
                    if ($element -is [System.Management.Automation.Language.CommandParameterAst]) {
                        if ($element.ParameterName -match '^(Date|d)') { return $true }
                        continue
                    }
                    # A value with no parameter name before it is the date.
                    if (-not ($elements[$i - 1] -is [System.Management.Automation.Language.CommandParameterAst])) { return $true }
                }
                return $false
            }
            return $false
        }, $true)

    $places = [Collections.Generic.List[object]]::new()
    foreach ($node in $nodes) {
        $function = $null
        $parent = $node.Parent
        while ($null -ne $parent) {
            if ($parent -is [System.Management.Automation.Language.FunctionDefinitionAst]) { $function = $parent; break }
            $parent = $parent.Parent
        }
        $functionName = if ($null -ne $function) { $function.Name } else { '(script)' }
        if ($ReaderName -contains $functionName) { continue }

        # A cast of a variable that only ever holds what a reading function returned (or nothing) is not a parse.
        if ($node -is [System.Management.Automation.Language.ConvertExpressionAst] -and
            $node.Child -is [System.Management.Automation.Language.VariableExpressionAst] -and $null -ne $function) {
            $name = $node.Child.VariablePath.UserPath
            $assignments = @($function.FindAll({
                        param($a)
                        ($a -is [System.Management.Automation.Language.AssignmentStatementAst]) -and
                        ($a.Left -is [System.Management.Automation.Language.VariableExpressionAst]) -and
                        ($a.Left.VariablePath.UserPath -ieq $name)
                    }, $true))
            $fromReader = 0; $other = 0
            foreach ($assignment in $assignments) {
                $calls = @($assignment.Right.FindAll({ param($c) $c -is [System.Management.Automation.Language.CommandAst] }, $true) |
                        Where-Object { $ReaderName -contains $_.GetCommandName() })
                if ($calls.Count -gt 0) { $fromReader++ }
                elseif ($assignment.Right.Extent.Text.Trim() -ne '$null') { $other++ }
            }
            if ($fromReader -gt 0 -and $other -eq 0) { continue }
        }

        $text = ($node.Extent.Text -replace '\s+', ' ')
        if ($text.Length -gt 90) { $text = $text.Substring(0, 90) + '...' }
        $places.Add([pscustomobject]@{ File = (Split-Path $Path -Leaf); Function = $functionName; Line = $node.Extent.StartLineNumber; Text = $text })
    }
    return $places.ToArray()
}

$advice = 'Read the stored time through one of the reading functions ({0}). If the place is safe as it is, add it to the reviewed list in tests/unit/time-parse-outside-readers.tests.ps1 with the reason.' -f ($readers -join ', ')

Write-Host '  --- 1. the authority and hook path: every parse of a time outside the reading functions is a reviewed place ---'
$seen = @{}
foreach ($relative in $scope) {
    $path = Join-Path $repoRoot $relative
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { Assert-True $false "$relative exists"; continue }
    $places = @(Get-TimeParsePlace -Path $path -ReaderName $readers)
    $problems = [Collections.Generic.List[string]]::new()
    foreach ($group in @($places | Group-Object Function)) {
        $leaf = Split-Path $relative -Leaf
        $entry = @($reviewed | Where-Object { $_.File -eq $leaf -and $_.Function -eq $group.Name })
        $seen["$leaf|$($group.Name)"] = $true
        $lines = (@($group.Group | ForEach-Object { 'line {0}: {1}' -f $_.Line, $_.Text }) -join '; ')
        if ($entry.Count -eq 0) { $problems.Add(('{0} is not a reviewed place ({1})' -f $group.Name, $lines)) }
        elseif ([int]$entry[0].Count -ne $group.Count) { $problems.Add(('{0} has {1} place(s) where {2} were reviewed ({3})' -f $group.Name, $group.Count, $entry[0].Count, $lines)) }
    }
    Assert-True ($problems.Count -eq 0) ('{0}: {1} place(s) outside the reading functions, each reviewed{2}' -f $relative, $places.Count, $(if ($problems.Count -gt 0) { '. NOT SO: ' + ($problems -join ' | ') + '. ' + $advice } else { '' }))
}

Write-Host '  --- 2. the reviewed list holds no place that is gone, and it stays short ---'
$gone = @($reviewed | Where-Object { -not $seen.ContainsKey("$($_.File)|$($_.Function)") } | ForEach-Object { "$($_.File) $($_.Function)" })
Assert-True ($gone.Count -eq 0) ('every reviewed place is still there (gone: {0}); take a line out of the list when its place goes through a reading function' -f ($gone -join ', '))
Assert-True (@($reviewed | Where-Object { [string]::IsNullOrWhiteSpace([string]$_.Why) }).Count -eq 0) 'every reviewed place says why it is safe'
Assert-True ($reviewed.Count -le 20) ('the reviewed list is short ({0} of at most 20 lines); a longer list is reported and decided, not written' -f $reviewed.Count)

Write-Host '  --- 3. the shapes: what counts as a place, on a script written for this case ---'
$work = Join-Path ([IO.Path]::GetTempPath()) ('f207-i002-t019-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
[IO.Directory]::CreateDirectory($work) | Out-Null
try {
    $sample = Join-Path $work 'sample.ps1'
    [IO.File]::WriteAllText($sample, (@(
                'function Read-Stamp { param($Value) [DateTimeOffset]::Parse([string]$Value, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AssumeUniversal) }'
                'function Test-PlainParse { param($Row) [DateTimeOffset]::Parse([string]$Row.recorded_at, [Globalization.CultureInfo]::InvariantCulture) }'
                'function Test-TryParse { param($Row) $out = [datetime]::MinValue; [datetime]::TryParse([string]$Row.recorded_at, [ref]$out) }'
                'function Test-CastOfField { param($Row) [datetime]$Row.recorded_at }'
                'function Test-AsOperator { param($Row) $Row.recorded_at -as [datetime] }'
                'function Test-GetDate { param($Row) Get-Date -Date $Row.recorded_at }'
                'function Test-GetDatePositional { param($Row) Get-Date $Row.recorded_at }'
                'function Test-Universal { param($Row) [DateTimeOffset]::Parse([string]$Row.recorded_at, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AssumeUniversal) }'
                'function Test-CastOfRead { param($Row) $at = $null; if ($Row) { $at = Read-Stamp -Value $Row.recorded_at }; ([DateTimeOffset]$at).UtcDateTime }'
                'function Test-CastOfMixed { param($Row) $at = Read-Stamp -Value $Row.recorded_at; $at = $Row.other; ([DateTimeOffset]$at).UtcDateTime }'
                'function Test-NowOnly { Get-Date -Format o; [DateTimeOffset]::UtcNow; Get-Date }'
            ) -join "`n"), [Text.UTF8Encoding]::new($false))
    $found = @(Get-TimeParsePlace -Path $sample -ReaderName @('Read-Stamp') | ForEach-Object { $_.Function } | Sort-Object -Unique)
    foreach ($expected in 'Test-PlainParse', 'Test-TryParse', 'Test-CastOfField', 'Test-AsOperator', 'Test-GetDate', 'Test-GetDatePositional', 'Test-CastOfMixed') {
        Assert-True ($found -contains $expected) "$expected is found: a new place of that shape makes this suite fail"
    }
    foreach ($expected in 'Read-Stamp', 'Test-Universal', 'Test-CastOfRead', 'Test-NowOnly') {
        Assert-True ($found -notcontains $expected) "$expected is not a place"
    }
}
finally {
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}

Write-Host '  --- 4. the failure itself: a text with no zone, parsed plainly, is read as local time ---'
$text = '2026-12-27T03:00:27'
$plain = [DateTimeOffset]::Parse($text, [Globalization.CultureInfo]::InvariantCulture)
$universal = [DateTimeOffset]::Parse($text, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AssumeUniversal)
$offset = [TimeZoneInfo]::Local.GetUtcOffset($plain.DateTime)
Write-Host ("zone of this run: {0}, {1} from UTC" -f [TimeZoneInfo]::Local.Id, $offset)
Assert-True (($universal.UtcDateTime - $plain.UtcDateTime) -eq $offset) ('the plain parse is off by the machine''s offset from UTC ({0}); at UTC that is nothing, which is why CI did not show it' -f $offset)

if ($script:Failures.Count -gt 0) {
    Write-Host ("time parse outside readers: {0} of {1} assertions failed" -f $script:Failures.Count, $script:AssertionCount) -ForegroundColor Red
    exit 1
}
Write-Host ("time parse outside readers: all {0} assertions pass" -f $script:AssertionCount) -ForegroundColor Green
exit 0
