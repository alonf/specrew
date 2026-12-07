# specrew-test-home: not-a-writer - reads the released deployer and host manifests with git show and extracts functions from their text; never runs a deployer, and writes only the -OutJson file
# Feature 207 T007 (E01): the support script behind tests/fixtures/released-0.40.0-beta41/claude-settings.local.json and
# tests/integration/update-replaces-released-hooks.tests.ps1. It READS the released deployer and host manifests with git
# show and extracts the deployer's own functions; it never runs the released deployer and writes only -OutJson.
param([Parameter(Mandatory)][string]$RepoRoot, [string]$Tag = 'v0.40.0-beta41', [string]$OutJson)
# Read-only: rebuild the Claude hook commands the released deployer at $Tag generates, by extracting its functions from
# git show (never running the deployer), with that tag's host manifests in a temp folder. With -OutJson, write the
# released-form .claude/settings.local.json: one Specrew entry per registered event, plus one user hook on Stop.
$ErrorActionPreference = 'Stop'
$work = Join-Path ([IO.Path]::GetTempPath()) ('f207-released-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
try {
    $hostDirs = @(git -C $RepoRoot ls-tree --name-only "$($Tag):hosts" | Where-Object { $_ -notmatch '\.' })
    foreach ($h in $hostDirs) {
        $text = (@(git -C $RepoRoot show "$($Tag):hosts/$h/host.psd1" 2>$null) -join "`n")
        if ([string]::IsNullOrWhiteSpace($text)) { continue }
        $dir = Join-Path $work "hosts/$h"; [IO.Directory]::CreateDirectory($dir) | Out-Null
        [IO.File]::WriteAllText((Join-Path $dir 'host.psd1'), $text)
    }
    $src = (@(git -C $RepoRoot show "$($Tag):scripts/internal/deploy-refocus-hooks.ps1") -join "`n")
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
    $names = 'Test-ManifestKey', 'Get-ManifestValue', 'Get-ManifestKeys', 'ConvertTo-StablePayloadSignature', 'Get-ForeignPayloadSignatures', 'Get-HostRuntimeBindingEncoded', 'Get-SpecrewHookCommand'
    $defs = foreach ($n in $names) { $fn = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true); if ($null -eq $fn) { throw "missing $n" }; $fn.Extent.Text }
    . ([scriptblock]::Create($defs -join "`n`n"))
    $HostKind = 'claude'
    $hostManifestPath = Join-Path $work 'hosts/claude/host.psd1'
    $hostManifest = Import-PowerShellDataFile -LiteralPath $hostManifestPath
    $hookBindings = Get-ManifestValue -Map $hostManifest -Key 'RefocusHookBindings'
    $dispatcherRelPath = [string](Get-ManifestValue -Map $hookBindings -Key 'DispatcherPath')
    $hookCommandMode = [string](Get-ManifestValue -Map $hookBindings -Key 'CommandMode' -Default 'launcher-file')
    $hostRuntimeBinding = Get-HostRuntimeBindingEncoded -Bindings $hookBindings
    $launcherModulePath = $null; $launcherPath = ''
    $events = @(@(Get-ManifestValue -Map $hookBindings -Key 'Registrations') | ForEach-Object { [string]$_.Event })
    $cmds = [ordered]@{}
    foreach ($e in $events) {
        $cmd = Get-SpecrewHookCommand -EventName $e
        $measure = [Text.Encoding]::UTF8.GetByteCount($cmd) + ($cmd.Length - $cmd.Replace('"', '').Length) + ($cmd.Length - $cmd.Replace('\', '').Length)
        '{0}: mode {1}, {2} characters, measure {3}' -f $e, $hookCommandMode, $cmd.Length, $measure
        $cmds[$e] = $cmd
    }
    if ($OutJson) {
        $hooks = [ordered]@{}
        foreach ($e in $cmds.Keys) {
            $groups = @([ordered]@{ hooks = @([ordered]@{ type = 'command'; command = $cmds[$e] }) })
            if ($e -eq 'Stop') { $groups += [ordered]@{ hooks = @([ordered]@{ type = 'command'; command = 'echo f207-user-hook' }) } }
            $hooks[$e] = $groups
        }
        [IO.File]::WriteAllText($OutJson, (([ordered]@{ hooks = $hooks } | ConvertTo-Json -Depth 8) + "`n"), [Text.UTF8Encoding]::new($false))
        "written: $OutJson"
    }
}
finally { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
