# specrew-test-home: not-a-writer - runs one shell script with fake commands in a temp folder it makes and removes; runs no Specrew entry point, no apt and no docker
# The workflows' downloads are tried at most three times, always with a visible warning, and nothing else is ever repeated
# (devops/ci-speed Plan C, the maintainer's "1. yes" of 17 Dec 2026). .github/scripts/retry-download.sh runs one command
# and repeats it only when the end of its output names a download failure. The failure texts below are from real runs.
#
# WHAT THE WORKFLOW CHECK DOES NOT COVER: it sees `apt` and `docker` fetches written on one line. Fetches by curl, npm, uv
# and the PowerShell Gallery are outside Plan C: they are not retried, and nothing here says that they are.
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$script:Failures = 0
function Assert-True {
    param([bool]$Condition, [string]$Message)
    if ($Condition) { Write-Host "PASS: $Message" -ForegroundColor Green; return }
    $script:Failures++
    Write-Host "FAIL: $Message" -ForegroundColor Red
}

# On Windows the shell is the one that comes with git, never System32\bash.exe, which starts WSL.
$shell = 'sh'
if ($IsWindows) {
    $folder = [string](& git --exec-path)
    while ($folder -and -not (Test-Path -LiteralPath (Join-Path $folder 'bin/sh.exe') -PathType Leaf)) { $folder = Split-Path -Parent $folder }
    if (-not $folder) { Write-Host 'FAIL: no sh.exe was found beside git.'; exit 1 }
    $shell = Join-Path $folder 'bin/sh.exe'
}

$retry = Join-Path $repoRoot '.github/scripts/retry-download.sh'
$work = Join-Path ([IO.Path]::GetTempPath()) ('retry-download-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
$utf8 = [Text.UTF8Encoding]::new($false)

# Runs the script over a fake command. $Tries holds one (exit code, output) pair per try; a try past the last one repeats
# it. `sleep` is a fake too, so the waits are recorded and not waited for.
function Invoke-Retry {
    param([Parameter(Mandatory)][object[]]$Tries, [string]$What = 'the ubuntu image')
    $case = Join-Path $work ([guid]::NewGuid().ToString('N').Substring(0, 8))
    $null = New-Item -ItemType Directory -Path (Join-Path $case 'bin') -Force
    for ($i = 0; $i -lt $Tries.Count; $i++) {
        [IO.File]::WriteAllText((Join-Path $case "out$($i + 1)"), ([string]$Tries[$i].Text + "`n"), $utf8)
        [IO.File]::WriteAllText((Join-Path $case "code$($i + 1)"), [string]$Tries[$i].Code, $utf8)
    }
    [IO.File]::WriteAllText((Join-Path $case 'fake.sh'), (@(
                'n=$(($(cat tries 2>/dev/null || echo 0) + 1)); echo "$n" > tries'
                'printf "%s|" "$@" > args'
                "[ `"`$n`" -le $($Tries.Count) ] || n=$($Tries.Count)"
                'cat "out$n" >&2; exit "$(cat "code$n")"') -join "`n") + "`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $case 'bin/sleep'), "#!/bin/sh`necho `"`$1`" >> waits`n", $utf8)
    [IO.File]::Copy($retry, (Join-Path $case 'retry.sh'))
    Push-Location -LiteralPath $case
    try {
        $output = @(& $shell -c 'chmod +x bin/sleep; PATH="$PWD/bin:$PATH"; export PATH; exec sh ./retry.sh "$0" sh ./fake.sh "a b" c' $What 2>&1 | ForEach-Object { [string]$_ })
        $code = $LASTEXITCODE
        $read = { param($Name) if (Test-Path -LiteralPath (Join-Path $case $Name)) { [IO.File]::ReadAllText((Join-Path $case $Name)).Trim() } else { '' } }
        [pscustomobject]@{
            Code = $code; Text = $output -join "`n"; Tries = [int]('0' + (& $read 'tries')); Waits = ((& $read 'waits') -split '\s+') -join ','; Args = & $read 'args'
            Warnings = @($output | Where-Object { $_ -match '^::warning ' }); Errors = @($output | Where-Object { $_ -match '^::error ' })
        }
    }
    finally { Pop-Location }
}

try {
    $null = New-Item -ItemType Directory -Path $work -Force
    $hasScript = Test-Path -LiteralPath $retry -PathType Leaf
    Assert-True $hasScript 'the retry script exists'
    if ($hasScript) {
        $good = @{ Code = 0; Text = 'all fetched' }
        $run = Invoke-Retry -Tries @($good)
        Assert-True ($run.Code -eq 0 -and $run.Tries -eq 1 -and $run.Text -match 'all fetched' -and -not $run.Waits -and $run.Text -notmatch '::(warning|error)') 'a download that works runs once, keeps its output and warns of nothing'
        Assert-True ($run.Args -ceq 'a b|c|') 'the command gets its arguments as they were written'

        # The four failures of 16 December that met a download of our own, each with the line the warning has to quote.
        $outages = [ordered]@{
            'an Ubuntu server out of step (49858906750, attempt 2)' = @(100, "Err:16 http://archive.ubuntu.com/ubuntu noble-updates/main amd64 Packages`n  File has unexpected size (1915025 != 1915045). Mirror sync in progress? [IP: 91.189.91.81 80]`nE: Failed to fetch http://archive.ubuntu.com/ubuntu/dists/noble-updates/main/binary-amd64/Packages.gz  File has unexpected size (1915025 != 1915045). Mirror sync in progress? [IP: 91.189.91.81 80]`n   Hashes of expected file:`n    - Filesize:1915045 [weak]`nE: Some index files failed to download. They have been ignored, or old ones used instead.", 'Failed to fetch http://archive.ubuntu.com/ubuntu/dists/noble-updates')
            'an image build that met such a server (49865979968)'  = @(1, "#7 70.18 E: Failed to fetch http://archive.ubuntu.com/ubuntu/dists/jammy-updates/main/binary-amd64/Packages.gz  File has unexpected size (4975521 != 4975542). Mirror sync in progress? [IP: 91.189.91.81 80]`nERROR: failed to build: failed to solve: process `"/bin/sh -c apt-get update`" did not complete successfully: exit code: 100", 'Failed to fetch http://archive.ubuntu.com/ubuntu/dists/jammy-updates')
            'Docker Hub answering 429 (49897601385)'               = @(125, 'docker: Error response from daemon: error from registry: failed to resolve reference "docker.io/library/ubuntu:24.04": failed to authorize: failed to fetch oauth token: unexpected status from POST request to https://auth.docker.io/token: 429 Too Many Requests', '429 Too Many Requests')
            'Docker Hub refusing a sign-in nobody sent (49903001712)' = @(125, 'docker: Error response from daemon: authentication required - incorrect username or password', 'authentication required')
            'a package that the index lists and the server lacks'  = @(100, "E: Failed to fetch http://security.ubuntu.com/ubuntu/pool/main/p/python3.12/python3.12_3.12.3-1ubuntu0.19_amd64.deb  404  Not Found [IP: 91.189.91.83 80]`nE: Unable to fetch some archives, maybe run apt-get update or try with --fix-missing?", '404  Not Found')
        }
        foreach ($name in $outages.Keys) {
            $code, $text, $quote = $outages[$name]
            $run = Invoke-Retry -Tries @(@{ Code = $code; Text = $text }, $good)
            Assert-True ($run.Code -eq 0 -and $run.Tries -eq 2 -and $run.Waits -ceq '60') ('{0}: tried again after 60 s, and green' -f $name)
            Assert-True ($run.Warnings.Count -eq 1 -and $run.Errors.Count -eq 0 -and $run.Warnings[0].Contains($quote) -and $run.Warnings[0] -match 'the ubuntu image' -and $run.Text.Contains(($text -split "`n")[0])) ('{0}: one warning names what was fetched and quotes the reason' -f $name)
        }

        foreach ($answer in '500 Internal Server Error', '502 Bad Gateway', '503 Service Unavailable', '504 Gateway Timeout') {
            $run = Invoke-Retry -Tries @(@{ Code = 1; Text = "error from registry: unexpected status from GET request: $answer" }, $good)
            Assert-True ($run.Code -eq 0 -and $run.Tries -eq 2 -and $run.Warnings.Count -eq 1) ('a server answering "{0}": tried again' -f $answer)
        }

        $down = @{ Code = 100; Text = $outages['an Ubuntu server out of step (49858906750, attempt 2)'][1] }
        $run = Invoke-Retry -Tries @($down)
        Assert-True ($run.Tries -eq 3 -and $run.Code -eq 100 -and $run.Waits -ceq '60,120') 'a download that stays down is tried three times, 60 and 120 s apart, and ends red with its own exit code'
        Assert-True ($run.Warnings.Count -eq 2 -and $run.Errors.Count -eq 1 -and $run.Errors[0] -match '3 times') 'it warns at each retry and says at the end that three tries failed'

        # What is not a download is never repeated.
        $real = [ordered]@{
            'a failed check'                 = @(1, 'FAIL: wrapper exec bit not restored after PSGallery-strip simulation')
            'a package that does not exist'  = @(100, 'E: Unable to locate package no-such-package')
            'a count that looks like a server error' = @(1, "ran 500 Tests in 502 Suites`none of them is red")
            'a command that is not there'    = @(127, 'sh: 1: dockerr: not found')
            'an image tag that is not there' = @(1, 'ERROR: failed to build: failed to solve: ubuntu:99.04: failed to resolve source metadata for docker.io/library/ubuntu:99.04: docker.io/library/ubuntu:99.04: not found')
            'a step that fails long after a download warning' = @(1, ("W: Failed to fetch http://archive.ubuntu.com/ubuntu/x`n" + ((1..80 | ForEach-Object { "line $_" }) -join "`n") + "`nthe baseline does not load"))
        }
        foreach ($name in $real.Keys) {
            $code, $text = $real[$name]
            $run = Invoke-Retry -Tries @(@{ Code = $code; Text = $text }, $good)
            Assert-True ($run.Code -eq $code -and $run.Tries -eq 1 -and -not $run.Waits -and $run.Warnings.Count -eq 0) ('{0}: red at once with exit code {1}, not repeated' -f $name, $code)
        }
        $run = Invoke-Retry -Tries @(@{ Code = 100; Text = 'E: Failed to fetch http://x.test/a%2bb_1.deb  404  Not Found' }, $good)
        Assert-True ($run.Warnings.Count -eq 1 -and $run.Warnings[0].Contains('a%252bb_1.deb')) 'a percent sign in the quoted line is escaped, so GitHub shows the line as it was'
    }

    # THE WORKFLOWS: every Ubuntu package and Docker image they fetch goes through the script, and nothing else does.
    $calls = [Collections.Generic.List[string]]::new()
    $bare = [Collections.Generic.List[string]]::new()
    foreach ($file in @(Get-ChildItem -LiteralPath (Join-Path $repoRoot '.github/workflows') -File | Where-Object { $_.Extension -in '.yml', '.yaml' })) {
        $number = 0
        foreach ($line in [IO.File]::ReadAllLines($file.FullName)) {
            $number++
            if ($line -match '^\s*#') { continue }
            if ($line -match 'retry-download\.sh\s') { $calls.Add(('{0}:{1}: {2}' -f $file.Name, $number, $line.Trim())); continue }
            if ($line -cmatch '\bapt(-get)?\s+(-\S+\s+)*(update|install)\b|\bdocker\s+(pull|build)\b') { $bare.Add(('{0}:{1}' -f $file.Name, $number)) }
        }
    }
    Assert-True ($bare.Count -eq 0) ('every apt and docker fetch in a workflow goes through the retry script (not: {0})' -f ($bare -join ', '))
    $notDownloads = @($calls | Where-Object { $_ -match 'docker run|install\.sh\b|tests/(unit|integration)|Pester|\bpwsh\b|\bspecrew (start|init|update|version|where)\b' -and $_ -notmatch 'shellcheck install\.sh' })
    Assert-True ($calls.Count -ge 5 -and $notDownloads.Count -eq 0) ('the script runs downloads only, never a test or the installer ({0} calls; wrong: {1})' -f $calls.Count, ($notDownloads -join ' ; '))
    $installer = [IO.File]::ReadAllText((Join-Path $repoRoot '.github/workflows/cross-platform-validation.yml'))
    $pull = $installer.IndexOf('docker pull ubuntu:24.04')
    Assert-True ($pull -ge 0 -and $installer.IndexOf('docker run --rm -v "$PWD:/src:ro" ubuntu:24.04') -gt $pull) 'the installer proof fetches its image in a step before it and then runs once'
    $publish = [IO.File]::ReadAllText((Join-Path $repoRoot '.github/workflows/publish-module.yml'))
    Assert-True ([regex]::Matches($publish, 'docker run --rm specrew-publish-test').Count -eq 1) 'the publish harness itself runs once'
}
finally {
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}
if ($script:Failures -gt 0) { Write-Host "FAIL: $($script:Failures) check(s) failed." -ForegroundColor Red; exit 1 }
Write-Host 'All retry-download checks passed.' -ForegroundColor Green
exit 0
