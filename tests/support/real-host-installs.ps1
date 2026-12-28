# Prints the versions of Squad and Spec Kit, then one line per file of the real npm global folder and the real uv folders: size, time and path.
# An upgrade walk compares the lines before and after the update. Reads only, and starts no npm, uv, squad or specify.
param([string]$UserFolder = [Environment]::GetFolderPath('UserProfile'))
$ErrorActionPreference = 'Stop'
$npm, $uv = 'AppData/Roaming/npm', 'AppData/Roaming/uv'
$packages = Join-Path $UserFolder "$npm/node_modules"
if (Test-Path -LiteralPath $packages) {
    foreach ($file in Get-ChildItem -Path "$packages/*squad*/package.json", "$packages/@*/*squad*/package.json") {
        $package = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
        "version $($package.name) $($package.version)"
    }
}
$tools = Join-Path $UserFolder "$uv/tools"
if (Test-Path -LiteralPath $tools) {
    Get-ChildItem -LiteralPath $tools -Directory -Recurse -Filter 'specify_cli-*.dist-info' | ForEach-Object { "version $($_.Name -replace '\.dist-info$' -replace '-', ' ')" }
}
foreach ($name in $npm, $uv, 'AppData/Local/uv/tools', '.local/bin', '.local/share/uv') {
    $path = Join-Path $UserFolder $name
    if (-not (Test-Path -LiteralPath $path)) { "missing $name"; continue }
    Get-ChildItem -LiteralPath $path -Recurse -File -Force | Sort-Object FullName | ForEach-Object {
        'file {0} {1:o} {2}' -f $_.Length, $_.LastWriteTimeUtc, $_.FullName.Substring($UserFolder.Length)
    }
}
