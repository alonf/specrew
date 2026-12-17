# Moves the clock of this throw-away machine 3 s ahead and back, and reads the values around each step.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/native.ps1"
$sleeper = Start-Process sleep -ArgumentList 100 -PassThru
function Show([string]$When) {
    $b = Get-Boot; $fresh = & pwsh -NoProfile -Command "(Get-Process -Id $($sleeper.Id)).StartTime.ToUniversalTime().ToString('o')"
    "{0}: now {1:o}`n  boottime {2}`n  session {3}`n  start, this reader {4:o}; new reader {5}; kernel {6}" -f $When, [datetime]::UtcNow, $b.boottime, $b.session, (Get-ProductStart $sleeper.Id), $fresh, [MeasureMac]::KernelStart($sleeper.Id)
}
function Move-Clock([int]$Seconds) {
    $before = [datetime]::UtcNow; $w = [Diagnostics.Stopwatch]::StartNew()
    $null = & sudo -n date -u $before.AddSeconds($Seconds).ToString('MMddHHmmyyyy.ss'); $code = $LASTEXITCODE
    "asked for {0} s, exit {1}; the clock moved {2:N3} s" -f $Seconds, $code, (([datetime]::UtcNow - $before) - $w.Elapsed).TotalSeconds
}
try {
    Show 'before'; Show 'before, again'
    Move-Clock 3; try { Show 'after +3 s' } finally { Move-Clock -3 }
    Show 'after going back'
}
finally { Stop-Process -Id $sleeper.Id }
