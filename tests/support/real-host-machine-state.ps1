# Prints one line per watched item outside the private home: Specrew's hook files in the real home, local accounts, and
# the firewall rules of the Codex sandbox. The driver compares the lines before and after a run. Reads only.
$ErrorActionPreference = 'Stop'
# The profile folder Windows reports, never the environment variable: a private home may be set in this process.
$real = [Environment]::GetFolderPath('UserProfile')
$watched = '.specrew/hooks', '.specrew/hook-bindings', '.specrew/specrew-hook-launch.ps1', '.cursor/hooks.json', '.codex/hooks.json', '.copilot/hooks'
foreach ($name in $watched) {
    $path = Join-Path $real $name
    if (-not (Test-Path -LiteralPath $path)) { "home missing $name"; continue }
    Get-ChildItem -LiteralPath $path -Recurse -File -Force | Sort-Object FullName | ForEach-Object {
        'home {0} {1:o} {2}' -f (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash, $_.LastWriteTimeUtc, $_.FullName.Substring($real.Length)
    }
}
Get-LocalUser | Sort-Object Name | ForEach-Object { 'account {0} enabled={1} password-set={2:o}' -f $_.Name, $_.Enabled, $_.PasswordLastSet }
Get-NetFirewallRule | Where-Object { "$($_.Name) $($_.DisplayName)" -match 'codex' } | Sort-Object DisplayName, Name | ForEach-Object {
    'firewall {0} {1} enabled={2} action={3} direction={4}' -f $_.DisplayName, $_.Name, $_.Enabled, $_.Action, $_.Direction
}
