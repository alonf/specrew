# Feature 207 E79 part A6 (the reviewer session's ruling, 13:22 local, 12 Dec): THE APPROVAL FORM OF ONE TEXT IS READ ONCE.
# Resolve-SpecrewApprovalForm reads a typed text into the form the recognizers decide on (the authority line outside every
# paste, or a refusal reason: quoted menu, machinery envelope, qualified). On a long typed answer it costs about 0.3 s, and the
# sender check's resolver and the turn end read the same text again and again in one process. It is now remembered for the
# process, keyed by everything it reads: the host as it reads it (trimmed, lower case), the exact text, and which recognizer
# functions are loaded (it asks for each by name).
#
# For every form shape (one authority line, a quoted menu, a machinery envelope, a qualified approval, a partial sign-off with
# text after it, pastes on a host that marks them and on one that does not, an unclosed paste, an empty and a blank text, a
# long multi-line answer) on the hosts claude, codex, copilot, none and ' CLAUDE ':
#   - the form equals today's reader's (kept verbatim below), on the first reading and on every later one;
#   - changing a returned form does not change the next one (no caller can poison the memory);
#   - a recognizer removed between two readings is seen by the second;
#   - five readings of one text on a host that marks pastes do the reading once.
[CmdletBinding()]
param([string]$ModuleRoot = (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent))
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:failures = 0
function Check([bool]$Condition, [string]$Label) {
    if ($Condition) { Write-Host "PASS: $Label" }
    else { $script:failures++; Write-Host "FAIL: $Label" }
}
$bootstrap = Join-Path $ModuleRoot 'scripts/internal/bootstrap'
foreach ($f in 'HandoverStore', 'ClassificationEngine', 'ProjectMetadataAccessor', 'ConversationCaptureAccessor', 'HumanAuthorityStore') { . (Join-Path $bootstrap "$f.ps1") }
# The coverage-deferral recognizer lives in the governance library, loaded where a provider loads it.
. (Join-Path $ModuleRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ---- Today's reader, verbatim from d56cbe348 (HumanAuthorityStore.ps1), renamed: the reference. ----
function Resolve-SpecrewApprovalFormToday {
    # What the recognizers decide on. { Text; Reason; Options }: Reason 'quoted-menu' when the human's own text carries
    # more than one verdict option and one of them is a typed authority phrase (Text unchanged, so nothing mints); on a
    # host that marks pastes, Text is the one authority line outside every paste, or the text with its pastes removed.
    # Reason 'machinery-envelope' when the human's own text is wrapped in a host envelope, and 'qualified' when the typed
    # text beside the one authority line carries a condition or a reversal (Text is then left multi-line, so it refuses).
    # Anywhere else Text is the message unchanged, and the one-line rule decides.
    [OutputType([pscustomobject])]
    param([AllowNull()][AllowEmptyString()][string]$Text, [AllowNull()][string]$HostKind)
    $result = [pscustomobject]@{ Text = [string]$Text; Reason = ''; Options = @() }
    if ([string]::IsNullOrWhiteSpace($Text)) { return $result }
    $marks = Test-SpecrewHostMarksPastes -HostKind $HostKind
    $outside = if ($marks) { Remove-SpecrewPairedPastes -Text $Text } else { [string]$Text }
    # Co-review round 5 (iteration 002): text the host or the machinery wrapped in one of its envelopes is never reduced to
    # the authority line inside it. Every writer refuses an envelope at the start of the message; reduced, the envelope was
    # gone before any writer saw it, and '<hook_prompt>' around 'approved for review round' recorded a human approval.
    # Co-review round 6: looked for in the human's own text, outside every paste. A pasted log that quoted a
    # '<system-reminder>' line hid the approval typed below it, and no refusal said so.
    if ($outside -match $script:SpecrewMachineryEnvelopeLinePattern) { $result.Reason = 'machinery-envelope'; return $result }
    $lines = @([regex]::Split($outside, '\r\n|\n|\r') | ForEach-Object { (($_ -replace '\s+', ' ').Trim()) } | Where-Object { $_ })
    $shapeOf = { param([string]$Line) if (Get-Command Get-SpecrewTypedAuthorityShape -ErrorAction SilentlyContinue) { Get-SpecrewTypedAuthorityShape -Text $Line } else { $null } }
    # Co-review round 6: an option is an option whatever it is wrapped in. A menu copied with its bullets, quote marks,
    # numbers or inline code had one counted option, so it was not a quoted menu and its approval line was recorded.
    $options = @($lines | ForEach-Object { ConvertTo-SpecrewVerdictOptionText -Line $_ } | Where-Object { $_ -match $script:SpecrewVerdictOptionLinePattern } | Select-Object -Unique)
    $authorityLines = @($lines | Where-Object { $null -ne (& $shapeOf $_) })
    if ($options.Count -ge 2 -and $authorityLines.Count -ge 1) {
        $result.Reason = 'quoted-menu'; $result.Options = $options
        return $result
    }
    # Co-review round 6: THE OTHER TYPED LINES CAN QUALIFY THE APPROVAL. Reduced to its line, 'approved for review round'
    # above 'provided the security checks pass' reached the writer with nothing after it, so the condition every writer
    # refuses on the same line was never seen and the round was spendable at once. When the typed text beside the line
    # carries a condition or a reversal, the message is not reduced, and the one-line rule refuses it by name.
    # Co-review round 8: on every host. Looked for only where the host marks pastes, the condition reached the partial
    # sign-off writer unrefused on Codex and Copilot, and that writer reads every line after its dash as the reason.
    $others = @($lines | Where-Object { $null -eq (& $shapeOf $_) })
    $qualified = ($authorityLines.Count -eq 1 -and $others.Count -gt 0 -and (Test-SpecrewAuthorityContextQualifies -Text ($others -join ' ')))
    # Feature 203 T013 (maintainer ruling 2026-11-12; PRED-BETA4-022's class): a partial sign-off is the human's whole typed text,
    # on every host. Its reason is the phrase's own line, so any other typed line beside it - text typed on after it, or a
    # paste Copilot and Codex cannot mark - is never reduced away: the message is refused by name and the human retypes it.
    if (-not $qualified -and $authorityLines.Count -eq 1 -and $others.Count -gt 0) {
        $authorityShape = & $shapeOf ([string]$authorityLines[0])
        if ($null -ne $authorityShape -and [string]$authorityShape.Kind -ceq 'partial-review-signoff') { $qualified = $true }
    }
    if ($marks) {
        $typedSized = ($lines.Count -le $script:SpecrewTypedTextMaxLines -and $outside.Trim().Length -le $script:SpecrewTypedTextMaxChars)
        if ($typedSized -and $authorityLines.Count -eq 1 -and -not $qualified) { $result.Text = [string]$authorityLines[0] }
        elseif ($typedSized -and $qualified) { $result.Text = $outside.Trim(); $result.Reason = 'qualified' }
        elseif ($outside -cne [string]$Text) { $result.Text = $outside.Trim() }
    }
    elseif ($qualified) { $result.Reason = 'qualified' }
    return $result
}
# ---- End of today's reader. ----

# A reading is counted when the paste remover runs on behalf of the form reader (a host that marks pastes runs it once per
# reading); the remover's other callers are not counted.
$script:readings = 0
$script:pasteRemover = ${function:Remove-SpecrewPairedPastes}
function Remove-SpecrewPairedPastes {
    param([AllowNull()][AllowEmptyString()][string]$Text)
    $frames = @(Get-PSCallStack)
    if (@($frames | Select-Object -Skip 1 -First 3 | Where-Object { [string]$_.FunctionName -like 'Resolve-SpecrewApprovalForm*' }).Count -gt 0) { $script:readings++ }
    & $script:pasteRemover -Text $Text
}
function ConvertTo-Comparable($Form) { if ($null -eq $Form) { return 'null' }; return ($Form | ConvertTo-Json -Compress -Depth 6) }

$long = (1..40 | ForEach-Object { "Line $_ of the product-domain answer: solo developer, moved files break relative links, manual checks miss anchors." }) -join "`n"
$texts = [ordered]@{
    'one authority line'         = 'approved for plan'
    'line with instructions'     = 'approved for plan - keep the scope small'
    'quoted menu'                = "approved for plan`nchanges needed: <what>`ndiscuss prompt 1"
    'machinery envelope'         = "<hook_prompt>`napproved for review round`n</hook_prompt>"
    'qualified approval'         = "approved for review round`nprovided the security checks pass"
    'partial sign-off plus text' = "approved for partial review signoff - docs only`nand more after it"
    'paste then approval'        = "<pasted_content id=`"1`">a log that says approved for plan</pasted_content id=`"1`">`napproved for plan"
    'unclosed paste'             = "approved for plan`n<pasted_content id=`"2`">open to the end"
    'empty'                      = ''
    'blank'                      = "   `n  "
    'long answer'                = $long
    'coverage deferral'          = 'continue without coverage until the review phase'
}
$hosts = @('claude', 'codex', 'copilot', '', ' CLAUDE ')
$same = 0; $differs = [System.Collections.Generic.List[string]]::new(); $poisoned = [System.Collections.Generic.List[string]]::new()
foreach ($name in $texts.Keys) {
    foreach ($h in $hosts) {
        $today = ConvertTo-Comparable (Resolve-SpecrewApprovalFormToday -Text $texts[$name] -HostKind $h)
        $first = Resolve-SpecrewApprovalForm -Text $texts[$name] -HostKind $h
        $firstJson = ConvertTo-Comparable $first
        if ($null -ne $first) { $first.Text = 'poisoned'; $first.Reason = 'poisoned'; $first.Options = @('poisoned') }
        $second = ConvertTo-Comparable (Resolve-SpecrewApprovalForm -Text $texts[$name] -HostKind $h)
        if ($firstJson -ceq $today -and $second -ceq $today) { $same++ } else { $differs.Add("$name on '$h'") }
        if ($second -cne $firstJson) { $poisoned.Add("$name on '$h'") }
    }
}
$total = $texts.Count * $hosts.Count
Check ($differs.Count -eq 0) "every form shape on every host equals today's, first and later readings ($same of $total; differing: $($differs -join ', '))"
Check ($poisoned.Count -eq 0) "changing a returned form does not change the next reading (changed: $($poisoned -join ', '))"

# A recognizer removed between two readings of one text is seen by the second.
$deferral = ${function:Test-SpecrewCoverageDeferralPhrase}
$before = ConvertTo-Comparable (Resolve-SpecrewApprovalForm -Text "continue without coverage until the review phase`nprovided it is quick" -HostKind 'claude')
try {
    Remove-Item -LiteralPath function:Test-SpecrewCoverageDeferralPhrase -ErrorAction SilentlyContinue
    while (Get-Command Test-SpecrewCoverageDeferralPhrase -CommandType Function -ErrorAction SilentlyContinue) { Remove-Item -LiteralPath function:Test-SpecrewCoverageDeferralPhrase }
    $todayWithout = ConvertTo-Comparable (Resolve-SpecrewApprovalFormToday -Text "continue without coverage until the review phase`nprovided it is quick" -HostKind 'claude')
    $nowWithout = ConvertTo-Comparable (Resolve-SpecrewApprovalForm -Text "continue without coverage until the review phase`nprovided it is quick" -HostKind 'claude')
}
finally { Set-Item -Path function:script:Test-SpecrewCoverageDeferralPhrase -Value $deferral }
Check ($todayWithout -cne $before -and $nowWithout -ceq $todayWithout) "a recognizer removed between two readings is seen by the second (with: $before; without: $nowWithout; today without: $todayWithout)"

# Five readings of one long text on a host that marks pastes.
$script:readings = 0
foreach ($i in 1..5) { $null = Resolve-SpecrewApprovalForm -Text ($long + "`nonce more") -HostKind 'claude' }
Check ($script:readings -eq 1) "five readings of one text on a host that marks pastes read it once (measured $($script:readings))"

if ($script:failures) { throw "approval-form-memo: $script:failures failures" }
Write-Host 'approval-form-memo: all assertions passed'
