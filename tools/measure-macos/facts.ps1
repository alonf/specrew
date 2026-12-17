$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/native.ps1"
$repo = (Resolve-Path "$PSScriptRoot/../..").Path
"system: $(& sw_vers -productVersion) $(& uname -m), cores $([Environment]::ProcessorCount), pwsh $($PSVersionTable.PSVersion), .NET $([Environment]::Version)"
"== boot values"; Get-Boot | Format-List | Out-String

"== start time of one process, read again and again"
$sleeper = Start-Process sleep -ArgumentList 600 -PassThru
try {
    $same = @(1..50 | ForEach-Object { Get-ProductStart $sleeper.Id; Start-Sleep -Milliseconds 20 })
    "one reader, 50 reads: spread {0} ms" -f (Get-Spread $same)
    $many = @(1..15 | ForEach-Object { [datetime]::Parse((& pwsh -NoProfile -Command "(Get-Process -Id $($sleeper.Id)).StartTime.ToUniversalTime().ToString('o')"), $null, 'RoundtripKind') })
    "15 readers, one read each: spread {0} ms; against the first reader {1} ms" -f (Get-Spread $many), (Get-Spread @($same[0]; $many))
    $kernel = [MeasureMac]::KernelStart($sleeper.Id)
    "kernel: $kernel; product: $($same[0].ToString('o')); ps: $((& ps -o lstart= -p $sleeper.Id) -join '')"
    if ($kernel) { "product minus kernel: {0:N3} ms" -f (($same[0] - [datetime]::UnixEpoch).TotalMilliseconds - 1000 * [decimal]$kernel) }
}
finally { Stop-Process -Id $sleeper.Id }

"== 60 processes started one after another: how far apart are their start times"
$ps = @(1..60 | ForEach-Object { Start-Process sleep -ArgumentList 60 -PassThru })
try {
    $t = @($ps | ForEach-Object { Get-ProductStart $_.Id } | Sort-Object)
    $gaps = @(1..($t.Count - 1) | ForEach-Object { ($t[$_] - $t[$_ - 1]).TotalMilliseconds } | Sort-Object)
    "distinct {0} of {1}; gaps ms: smallest {2:N3}, middle {3:N3}, largest {4:N3}; gaps under 50 ms: {5}" -f @($t | Select-Object -Unique).Count, $t.Count, $gaps[0], $gaps[[int]($gaps.Count / 2)], $gaps[-1], @($gaps | Where-Object { $_ -lt 50 }).Count
}
finally { $ps | Stop-Process }

"== the membership wait (the product's own host and question; its limit, 1,000 ms, is checked after each 'no')"
. "$repo/scripts/internal/continuous-co-review/_load.ps1"
. "$repo/scripts/internal/continuous-co-review/review-macos-runtime-port.ps1"
function Measure-Membership([int]$Times, [string]$Label) {
    $ms = [Collections.Generic.List[double]]::new(); $asked = [Collections.Generic.List[int]]::new(); $bad = 0; $refused = 0; $done = 0; $all = [Diagnostics.Stopwatch]::StartNew()
    foreach ($i in 1..$Times) {
        if ($all.Elapsed.TotalSeconds -gt 150) { break }; $done++
        $ready = Join-Path ([IO.Path]::GetTempPath()) ("measure-$([guid]::NewGuid().ToString('N')).json")
        $si = [Diagnostics.ProcessStartInfo]::new((Get-Process -Id $PID).Path)
        foreach ($a in '-NoProfile', '-File', "$repo/scripts/internal/continuous-co-review/review-posix-process-host.ps1", '-Mode', 'process-group', '-ReadyPath', $ready) { $si.ArgumentList.Add($a) }
        $si.UseShellExecute = $false; $si.RedirectStandardInput = $true; $si.RedirectStandardOutput = $true; $si.RedirectStandardError = $true
        $p = [Diagnostics.Process]::Start($si)
        try {
            $r = Wait-ReviewPosixReadyFile -Path $ready -ExpectedMode process-group -TimeoutMilliseconds 30000
            if ($null -eq $r) { $bad++; continue }
            $d = [pscustomobject]@{ pgid = $p.Id; mode = 'process-group' }; $w = [Diagnostics.Stopwatch]::StartNew(); $n = 0; $ok = $false; $late = $false
            while (-not $ok -and $w.ElapsedMilliseconds -lt 20000) { $n++; $ok = Test-ReviewMacProcessGroupLiveMembership -Descriptor $d -Ready $r -ProcessId $p.Id; if (-not $ok) { Start-Sleep -Milliseconds 25; if ($w.ElapsedMilliseconds -ge 1000) { $late = $true } } }; if ($late) { $refused++ }
            if ($ok) { $ms.Add($w.Elapsed.TotalMilliseconds); $asked.Add($n) } else { $bad++ }
        }
        finally { $p.StandardInput.Close(); if (-not $p.WaitForExit(5000)) { $p.Kill($true) }; $p.Dispose(); Remove-Item -LiteralPath $ready -ErrorAction SilentlyContinue }
    }
    $s = @($ms | Sort-Object)
    if ($s.Count) { "{0}: {1} runs, never seen {2}; ms: middle {3:N0}, 95% {4:N0}, largest {5:N0}; the product would have refused: {6}; most questions asked: {7}" -f $Label, $done, $bad, $s[[int]($s.Count / 2)], $s[[Math]::Min($s.Count - 1, [int]($s.Count * 0.95))], $s[-1], $refused, ($asked | Measure-Object -Maximum).Maximum }
    else { "${Label}: no run was measured, never seen $bad" }
}
Measure-Membership 30 'quiet machine'
$load = @(1..([Environment]::ProcessorCount * 2) | ForEach-Object { Start-Process yes -RedirectStandardOutput /dev/null -PassThru })
try { Measure-Membership 30 "busy machine ($($load.Count) spinning processes)" } finally { $load | Stop-Process }
