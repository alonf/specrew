# Packs a commit the way the release does, up to its Publish-Module call, and publishes nothing. For the module that a release walk drives.
#   pwsh tests/support/pack-like-release.ps1 -Commit <commit> -ReleaseTag v0.40.0-beta45 -Out <new folder>
# The release job sets no line endings itself: they come from its git checkout on Windows, so this makes a real checkout with the same setting.
# -CompareWith <folder of a published module> compares the pack file by file. With a published tag, that proves the method.
param(
    [Parameter(Mandatory)][string]$Commit,
    [Parameter(Mandatory)][string]$ReleaseTag,
    [Parameter(Mandatory)][string]$Out,
    [string]$CompareWith
)
$ErrorActionPreference = 'Stop'
if ($env:SPECREW_BUILD_COMMIT -or $env:GITHUB_SHA) { throw 'SPECREW_BUILD_COMMIT or GITHUB_SHA is set. The build stamp would name that commit.' }
if (Test-Path -LiteralPath $Out) { throw "$Out exists. Name a new folder." }
$Out = (New-Item -ItemType Directory -Path $Out).FullName

function Invoke-Git {
    $said = & git @args
    if ($LASTEXITCODE) { throw "git $($args -join ' ') ended with $LASTEXITCODE" }
    $said
}
$repository = Invoke-Git -C $PSScriptRoot rev-parse --path-format=absolute --git-common-dir
$full = Invoke-Git -C $PSScriptRoot rev-parse --verify "$Commit^{commit}"
$checkout = Join-Path $Out 'checkout'
Invoke-Git clone --quiet --shared --no-checkout -c core.autocrlf=true -c core.longpaths=true $repository $checkout
Invoke-Git -C $checkout checkout --quiet --detach $full

# From here on: the steps of scripts/internal/invoke-module-release.ps1, with the functions of the packed commit.
. (Join-Path $checkout 'scripts/internal/module-packaging.ps1')
$version = Get-SpecrewVersionFromConfig -ConfigPath (Join-Path $checkout '.specrew/config.yml')
$release = Resolve-ReleaseStamp -ReleaseMode 'dry-run' -GitRefType 'tag' -GitRefName $ReleaseTag -ExpectedVersion $version
$staging = (New-Item -ItemType Directory -Path (Join-Path $Out 'staging')).FullName
$stage = New-ReleaseStageRoot -RepositoryRoot $checkout -ScratchRoot $staging -ManifestPath (Join-Path $checkout 'Specrew.psd1')
$null = Write-ReleaseBuildStamp -StageRoot $stage -Commit (Get-ReleaseBuildId -RepositoryRoot $checkout)
$manifest = Join-Path $stage 'Specrew.psd1'
Set-SpecrewManifestReleaseMetadata -ManifestPath $manifest -Version $version -Prerelease $release.ManifestPrerelease
$null = Test-ModuleManifest -Path $manifest

# The one step that is not the release's own: a published module has no .gitkeep files. They are lost at or after Publish-Module, which must not run here.
$module = Join-Path $Out "module/Specrew/$version"
foreach ($file in Get-ChildItem -LiteralPath $stage -Recurse -File -Force) {
    if ($file.Name -eq '.gitkeep') { continue }
    $target = Join-Path $module ([IO.Path]::GetRelativePath($stage, $file.FullName))
    $null = New-Item -ItemType Directory -Force -Path (Split-Path $target)
    Copy-Item -LiteralPath $file.FullName -Destination $target
}
"packed $($release.EffectiveVersion) from $full"
Get-Content -LiteralPath (Join-Path $module 'build-stamp.json') -Raw
"module folder: $module"

if ($CompareWith) {
    function Get-Content256([string]$Root) {
        $found = @{}
        foreach ($file in Get-ChildItem -LiteralPath $Root -Recurse -File -Force) {
            $found[[IO.Path]::GetRelativePath($Root, $file.FullName)] = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
        }
        $found
    }
    $mine, $published = (Get-Content256 $module), (Get-Content256 (Resolve-Path -LiteralPath $CompareWith).Path)
    $different = @(@($mine.Keys) + @($published.Keys) | Sort-Object -Unique | Where-Object { $mine[$_] -ne $published[$_] })
    "compared: $($published.Count) published files, $($mine.Count) packed, $($different.Count) different"
    $different
    if ($different) { exit 1 }
}
