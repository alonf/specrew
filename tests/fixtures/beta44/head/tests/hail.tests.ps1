$script = Join-Path $PSScriptRoot '../hail.ps1'
$failed = 0

$out = @(pwsh -NoProfile -File $script -Name 'Ada')
if ($LASTEXITCODE -eq 0 -and $out.Count -eq 1 -and $out[0] -ceq 'Hello, Ada!') { 'PASS: prints one hail line' } else { 'FAIL: prints one hail line'; $failed++ }

$none = @(pwsh -NoProfile -File $script -Name '  ' 2>$null)
if ($LASTEXITCODE -eq 1 -and $none.Count -eq 0) { 'PASS: exits 1 for a name of spaces' } else { 'FAIL: exits 1 for a name of spaces'; $failed++ }

exit $failed
