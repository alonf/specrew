# Feature 207 E79 part A2 (the reviewer session's ruling, 10:45 local, 12 Dec): ONE PARSE SERVES BOTH WINDOWS.
# The sender check reads a transcript in up to two windows: the 2 MiB tail, then the whole file when the cited turn is not
# proven inside the tail. After part A each window was parsed once per process, but the whole-file window still parsed
# again every record the tail had just parsed (on a 2.5 MB transcript, 2 MiB twice: about 3 s of a Stop's budget).
# A record is the parse of its line's text, so a line already parsed in this process is not parsed again.
#
# For each transcript below, with the real 2 MiB window:
#   - the records of each window are exactly the records today's reader gives (Get-SpecrewTranscriptTailLines, parsed
#     line by line, blank lines and assistant records skipped), in order, compared as JSON;
#   - the whole-file window read after the tail parses only the lines the tail did not hold.
# The transcripts: one just under 2 MiB (the window is the whole file), one just over (its first line straddles the
# window start and is dropped from the tail), one whose window starts inside a multi-byte character of a line, one whose
# window starts exactly at a line start (that line is dropped too, as today's reader drops the window's first part),
# and one of 2.5 MB.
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
. (Join-Path $bootstrap 'ConversationCaptureAccessor.ps1')
. (Join-Path $bootstrap 'HumanAuthorityStore.ps1')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Every record parse the reader makes is counted: this function stands in front of the cmdlet of the same name.
$script:parses = 0
function ConvertFrom-Json {
    [CmdletBinding()]
    param([Parameter(ValueFromPipeline = $true)][AllowEmptyString()][string]$InputObject, [int]$Depth = 1024, [switch]$AsHashtable, [switch]$NoEnumerate)
    process {
        $script:parses++
        $InputObject | Microsoft.PowerShell.Utility\ConvertFrom-Json -Depth $Depth -ErrorAction Stop
    }
}
function Get-TodayRecords([string]$Path, [int]$Window) {
    # Today's reader, unchanged: the tail lines, blank lines and assistant records skipped, each parsed on its own.
    $out = [System.Collections.Generic.List[string]]::new()
    foreach ($line in @(Get-SpecrewTranscriptTailLines -Path $Path -MaxLines 100000000 -MaxBytes $Window)) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        if ($line.Contains('"type":"assistant","uuid":"')) { continue }
        $o = $null
        try { $o = $line | Microsoft.PowerShell.Utility\ConvertFrom-Json -Depth 40 -ErrorAction Stop } catch { continue }
        if ($null -eq $o) { continue }
        $out.Add(($o | ConvertTo-Json -Compress -Depth 40))
    }
    return , $out.ToArray()
}
function Get-ReaderRecords([string]$Path, [int]$Window) {
    $before = $script:parses
    $records = @(Get-SpecrewCitedTurnParsedRecords -TranscriptPath $Path -MaxLines 100000000 -MaxBytes $Window)
    $json = @($records | ForEach-Object { $_ | ConvertTo-Json -Compress -Depth 40 })
    return [pscustomobject]@{ Json = [string[]]$json; Parses = ($script:parses - $before) }
}
function Get-CandidateLines([string]$Path, [int]$Window) {
    return , [string[]]@(Get-SpecrewTranscriptTailLines -Path $Path -MaxLines 100000000 -MaxBytes $Window |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) -and -not $_.Contains('"type":"assistant","uuid":"') })
}

$utf8 = [Text.UTF8Encoding]::new($false)
$window = 2097152
$tempRoot = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('cited-window-' + [guid]::NewGuid().ToString('N'))))
[IO.Directory]::CreateDirectory($tempRoot) | Out-Null

function New-TranscriptLines([string]$Tag, [int]$Count, [string]$Filler = 'x') {
    # Typed human records, tool results and assistant records in turn, about 1.8 KB each, every line naming its tag.
    $lines = [System.Collections.Generic.List[string]]::new()
    for ($i = 0; $i -lt $Count; $i++) {
        $pad = ($Filler * (1700 + ($i % 37)))
        switch ($i % 3) {
            0 { $lines.Add(([ordered]@{ type = 'user'; uuid = "$Tag-u$i"; promptId = "prompt-$Tag-$i"; origin = @{ kind = 'human' }; turnOrigin = 'human'; promptSource = 'typed'; message = @{ role = 'user'; content = @(@{ type = 'text'; text = "typed $Tag $i $pad" }) } } | ConvertTo-Json -Compress -Depth 8)) }
            1 { $lines.Add(([ordered]@{ type = 'user'; uuid = "$Tag-t$i"; promptId = "prompt-$Tag-$($i - 1)"; message = @{ role = 'user'; content = @(@{ type = 'tool_result'; tool_use_id = "toolu_$Tag$i"; content = "result $Tag $i $pad" }) } } | ConvertTo-Json -Compress -Depth 8)) }
            2 { $lines.Add(([ordered]@{ type = 'assistant'; uuid = "$Tag-a$i"; message = @{ role = 'assistant'; content = @(@{ type = 'text'; text = "note $Tag $i $pad" }) } } | ConvertTo-Json -Compress -Depth 8)) }
        }
    }
    return , $lines
}
function Write-Transcript([string]$Path, [System.Collections.Generic.List[string]]$Lines) {
    [IO.File]::WriteAllText($Path, (($Lines -join "`n") + "`n"), $utf8)
    return [IO.FileInfo]::new($Path).Length
}
# Pads a record's text with $Count more ASCII characters after its tag (its JSON stays valid), moving every later byte.
function Add-Padding([System.Collections.Generic.List[string]]$Lines, [string]$Tag, [int]$Index, [int]$Count) {
    if ($Count -le 0) { return }
    $Lines[$Index] = [regex]::new([regex]::Escape(" $Tag ")).Replace($Lines[$Index], (" $Tag " + ('p' * $Count)), 1)
}

try {
    $cases = [System.Collections.Generic.List[object]]::new()
    # 1. Just under 2 MiB: the window holds the whole file, so nothing is dropped.
    $p1 = Join-Path $tempRoot 'under.jsonl'; $l1 = New-TranscriptLines 'under' 1000
    $len = Write-Transcript $p1 $l1
    Add-Padding $l1 'under' 0 ([int]($window - 200 - $len)); $len = Write-Transcript $p1 $l1
    $cases.Add([pscustomobject]@{ Name = 'just under 2 MiB'; Path = $p1; Length = $len; Expect = 'whole' })
    # 2. Just over 2 MiB: the window starts 200 bytes in, inside the first line, which the tail drops.
    $p2 = Join-Path $tempRoot 'over.jsonl'; $l2 = New-TranscriptLines 'over' 1000
    $len = Write-Transcript $p2 $l2
    Add-Padding $l2 'over' 0 ([int]($window + 200 - $len)); $len = Write-Transcript $p2 $l2
    $cases.Add([pscustomobject]@{ Name = 'just over 2 MiB'; Path = $p2; Length = $len; Expect = 'drop-first' })
    # 3. The window starts inside a multi-byte character of a straddling line.
    $p3 = Join-Path $tempRoot 'multibyte.jsonl'; $l3 = New-TranscriptLines 'multi' 700 ([string][char]0x05E9)
    $len = Write-Transcript $p3 $l3
    $bytes = [IO.File]::ReadAllBytes($p3); $start = $len - $window
    $p = $start; while ($p -lt $bytes.Length -and (($bytes[$p] -band 0xC0) -ne 0x80)) { $p++ }
    Add-Padding $l3 'multi' ($l3.Count - 1) ([int]($p - $start)); $len = Write-Transcript $p3 $l3
    $bytes = [IO.File]::ReadAllBytes($p3)
    $cases.Add([pscustomobject]@{ Name = 'window starting inside a multi-byte character'; Path = $p3; Length = $len; Expect = 'mid-character'; StartByte = $bytes[$len - $window] })
    # 4. The window starts exactly at a line start: today's reader drops that whole line as the window's first part.
    $p4 = Join-Path $tempRoot 'exact.jsonl'; $l4 = New-TranscriptLines 'exact' 1300
    $len = Write-Transcript $p4 $l4
    $bytes = [IO.File]::ReadAllBytes($p4); $start = $len - $window
    $next = [Array]::IndexOf($bytes, [byte]10, [int]($start - 1)) + 1
    Add-Padding $l4 'exact' ($l4.Count - 1) ([int]($next - $start)); $len = Write-Transcript $p4 $l4
    $bytes = [IO.File]::ReadAllBytes($p4)
    $cases.Add([pscustomobject]@{ Name = 'window starting exactly at a line start'; Path = $p4; Length = $len; Expect = 'line-start'; BeforeByte = $bytes[$len - $window - 1] })
    # 5. 2.5 MB, the size measured on the downstream transcripts.
    $p5 = Join-Path $tempRoot 'large.jsonl'; $l5 = New-TranscriptLines 'large' 1300
    $len = Write-Transcript $p5 $l5
    $cases.Add([pscustomobject]@{ Name = '2.5 MB'; Path = $p5; Length = $len; Expect = 'drop-first' })

    foreach ($case in $cases) {
        $name = $case.Name
        if ($case.Expect -eq 'whole') { Check ($case.Length -lt $window) "${name}: the file is under the window ($($case.Length) bytes)" }
        else { Check ($case.Length -gt $window) "${name}: the file is over the window ($($case.Length) bytes)" }
        if ($case.Expect -eq 'mid-character') { Check (($case.StartByte -band 0xC0) -eq 0x80) "${name}: the window's first byte is a continuation byte (0x$('{0:X2}' -f $case.StartByte))" }
        if ($case.Expect -eq 'line-start') { Check ($case.BeforeByte -eq 10) "${name}: the byte before the window is a line feed" }
        $whole = [int]$case.Length
        $todayTail = Get-TodayRecords $case.Path $window
        $todayWhole = Get-TodayRecords $case.Path $whole
        if ($case.Expect -ne 'whole') { Check ($todayTail.Count -lt $todayWhole.Count) "${name}: today's tail holds fewer records than the whole file ($($todayTail.Count) of $($todayWhole.Count))" }
        $tailLines = Get-CandidateLines $case.Path $window
        $wholeLines = Get-CandidateLines $case.Path $whole
        $tailSet = [System.Collections.Generic.HashSet[string]]::new([string[]]$tailLines, [StringComparer]::Ordinal)
        $notInTail = @($wholeLines | Where-Object { -not $tailSet.Contains($_) }).Count

        $tail = Get-ReaderRecords $case.Path $window
        Check ($tail.Json.Count -eq $todayTail.Count -and [Linq.Enumerable]::SequenceEqual([string[]]$tail.Json, [string[]]$todayTail)) "${name}: the tail window's records are today's, in order ($($tail.Json.Count) of $($todayTail.Count))"
        $wholeRead = Get-ReaderRecords $case.Path $whole
        Check ($wholeRead.Json.Count -eq $todayWhole.Count -and [Linq.Enumerable]::SequenceEqual([string[]]$wholeRead.Json, [string[]]$todayWhole)) "${name}: the whole-file window's records are today's, in order ($($wholeRead.Json.Count) of $($todayWhole.Count))"
        Check ($wholeRead.Parses -eq $notInTail) "${name}: the whole-file window after the tail parses only the lines the tail did not hold (expected $notInTail, measured $($wholeRead.Parses))"
    }
}
finally {
    $tempPrefix = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
    if (-not $tempRoot.StartsWith($tempPrefix, [StringComparison]::Ordinal)) { throw 'Fixture cleanup escaped the temporary directory.' }
    Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
}
if ($script:failures) { throw "cited-turn-window-parse: $script:failures failures" }
Write-Host 'cited-turn-window-parse: all assertions passed'
