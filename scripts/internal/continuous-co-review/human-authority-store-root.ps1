# Feature 207 E86: WHERE THE REVIEW ENGINE LOADS THE HUMAN AUTHORITY STORE FROM.
#
# The engine reads the human authority store (bootstrap/HumanAuthorityStore.ps1 and ConversationCaptureAccessor.ps1) to
# check who typed an approval, to land typed stop lines and to read a typed human turn. It used to load them from beside its
# own folder. On a project running the deployed engine (<project>/scripts/internal/continuous-co-review) that folder is never
# deployed, so every such read failed, and a folder the agent creates there would have been loaded as the store.
#
# So the entry points name the store: the review command, the boundary sync and the hook-side navigator provider each set
# the store root before the engine reads it, from candidates outside the project (Select-ContinuousCoReviewHumanAuthorityStoreRoot).
# The engine loads only from the root it was given. With none set, it loads from beside its own folder only when that folder
# lies outside the project the call acts on (the installed module, or a pin checkout elsewhere); an engine inside the project
# refuses as authority-store-unavailable. Inside or outside is decided by final path: links, junctions, 8.3 short names and
# subst drives resolved, so no spelling of the project makes its tree look like somewhere else. A side that cannot be resolved
# counts as inside. Nothing here reads a marker the project tree could hold.

# The comparison is the path-identity primitive's, loaded into this file's own scope (never a substitute rule).
if (-not (Get-Command -Name 'Get-ContinuousCoReviewPathCaseSensitive' -ErrorAction SilentlyContinue)) { . (Join-Path $PSScriptRoot 'path-identity.ps1') }

function Set-ContinuousCoReviewHumanAuthorityStoreRoot {
    # The bootstrap folder the engine loads the store from for the rest of this process. An entry point calls it once it has
    # chosen a root outside the project (Select-ContinuousCoReviewHumanAuthorityStoreRoot); every read checks it again.
    param([Parameter(Mandatory)][AllowEmptyString()][string]$BootstrapDirectory)
    if ([string]::IsNullOrWhiteSpace($BootstrapDirectory)) {
        Remove-Variable -Name 'SpecrewHumanAuthorityStoreRoot' -Scope Global -ErrorAction SilentlyContinue
        return
    }
    Set-Variable -Name 'SpecrewHumanAuthorityStoreRoot' -Scope Global -Value ([IO.Path]::GetFullPath($BootstrapDirectory))
}

function Get-ContinuousCoReviewHumanAuthorityStoreRoot {
    return [string](Get-Variable -Name 'SpecrewHumanAuthorityStoreRoot' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
}

function Initialize-ContinuousCoReviewFinalPathType {
    if ('SpecrewFinalPathNative' -as [type]) { return }
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
using Microsoft.Win32.SafeHandles;
public static class SpecrewFinalPathNative {
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern SafeFileHandle CreateFileW(string name, uint access, uint share, IntPtr security, uint disposition, uint flags, IntPtr template);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern uint GetFinalPathNameByHandleW(SafeFileHandle handle, StringBuilder buffer, uint size, uint flags);
    // The path the handle really names: links, junctions, short names and subst drives resolved. Null when it cannot be opened.
    public static string Get(string path) {
        // No access rights, share read/write/delete, open existing, FILE_FLAG_BACKUP_SEMANTICS (needed to open a directory).
        using (SafeFileHandle handle = CreateFileW(path, 0, 7, IntPtr.Zero, 3, 0x02000000, IntPtr.Zero)) {
            if (handle.IsInvalid) { return null; }
            StringBuilder buffer = new StringBuilder(1024);
            uint length = GetFinalPathNameByHandleW(handle, buffer, (uint)buffer.Capacity, 0);
            if (length == 0) { return null; }
            if (length >= buffer.Capacity) {
                buffer = new StringBuilder((int)length + 1);
                length = GetFinalPathNameByHandleW(handle, buffer, (uint)buffer.Capacity, 0);
                if (length == 0 || length >= buffer.Capacity) { return null; }
            }
            return buffer.ToString();
        }
    }
}
'@
}

function Resolve-ContinuousCoReviewFinalPath {
    # The final path of an existing folder or file, or $null when it cannot be resolved (missing, unopenable, a link loop).
    # Windows: GetFinalPathNameByHandle. Elsewhere: each component's link target followed in turn, the realpath rule.
    param([AllowNull()][AllowEmptyString()][string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $null }
    $full = $null
    try { $full = [IO.Path]::GetFullPath($Path) } catch { return $null }
    if (-not ([IO.Directory]::Exists($full) -or [IO.File]::Exists($full))) { return $null }
    if ($IsWindows) {
        $final = $null
        try { Initialize-ContinuousCoReviewFinalPathType; $final = [SpecrewFinalPathNative]::Get($full) } catch { return $null }
        if ([string]::IsNullOrWhiteSpace($final)) { return $null }
        if ($final.StartsWith('\\?\UNC\', [StringComparison]::Ordinal)) { $final = '\\' + $final.Substring(8) }
        elseif ($final.StartsWith('\\?\', [StringComparison]::Ordinal)) { $final = $final.Substring(4) }
        return $final.TrimEnd('\')
    }
    $pending = [Collections.Generic.List[string]]::new()
    foreach ($segment in $full.Split('/')) { if ($segment.Length -gt 0) { $pending.Add($segment) } }
    $current = '/'
    $hops = 0
    while ($pending.Count -gt 0) {
        $segment = $pending[0]
        $pending.RemoveAt(0)
        if ($segment -eq '.') { continue }
        if ($segment -eq '..') { $parent = [IO.Path]::GetDirectoryName($current); $current = if ([string]::IsNullOrEmpty($parent)) { '/' } else { $parent }; continue }
        $next = [IO.Path]::Combine($current, $segment)
        $target = $null
        try { $target = [IO.FileInfo]::new($next).LinkTarget } catch { return $null }
        if ([string]::IsNullOrEmpty($target)) {
            if (-not ([IO.Directory]::Exists($next) -or [IO.File]::Exists($next))) { return $null }
            $current = $next
            continue
        }
        $hops++
        if ($hops -gt 40) { return $null }
        $resolvedTarget = if ([IO.Path]::IsPathRooted($target)) { $target } else { [IO.Path]::Combine($current, $target) }
        $replacement = [Collections.Generic.List[string]]::new()
        foreach ($part in $resolvedTarget.Split('/')) { if ($part.Length -gt 0) { $replacement.Add($part) } }
        $replacement.AddRange($pending)
        $pending = $replacement
        $current = '/'
    }
    return $current
}

function Test-ContinuousCoReviewPathInsideProject {
    # True when -Path is the project root or lies under it, by final path; also true when either side cannot be resolved
    # (the fail-closed answer: inside is the answer that refuses). The case rule is the volume's (the path-identity
    # primitive), and where it cannot be determined, 'same': a false match only refuses.
    param([AllowNull()][AllowEmptyString()][string]$Path, [AllowNull()][AllowEmptyString()][string]$ProjectRoot)
    $finalPath = Resolve-ContinuousCoReviewFinalPath -Path $Path
    $finalProject = Resolve-ContinuousCoReviewFinalPath -Path $ProjectRoot
    if ($null -eq $finalPath -or $null -eq $finalProject) { return $true }
    $comparison = Get-ContinuousCoReviewPathComparison -Path $finalProject -WhenUndetermined 'same'
    $separators = [char[]]@([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
    $projectText = $finalProject.TrimEnd($separators)
    $pathText = $finalPath.TrimEnd($separators)
    if ($projectText.Length -eq 0) { return $true }
    if ([string]::Equals($pathText, $projectText, $comparison)) { return $true }
    return $pathText.StartsWith($projectText + [IO.Path]::DirectorySeparatorChar, $comparison)
}

function Select-ContinuousCoReviewHumanAuthorityStoreRoot {
    # The first candidate bootstrap folder that holds the store and lies outside the project, by final path; $null when none
    # does. Every entry point that sets the store root chooses it through this, so a candidate the project tree satisfies -
    # a planted copy that looks like the source repository, a pin record pointing into the project - is passed over.
    param([AllowEmptyCollection()][AllowNull()][string[]]$Candidates, [AllowNull()][AllowEmptyString()][string]$ProjectRoot)
    foreach ($candidate in @($Candidates)) {
        if ([string]::IsNullOrWhiteSpace($candidate)) { continue }
        if (-not (Test-Path -LiteralPath (Join-Path $candidate 'HumanAuthorityStore.ps1') -PathType Leaf)) { continue }
        if (Test-ContinuousCoReviewPathInsideProject -Path $candidate -ProjectRoot $ProjectRoot) { continue }
        return [IO.Path]::GetFullPath($candidate)
    }
    return $null
}

function Get-ContinuousCoReviewInstalledStoreRootCandidates {
    # The installed Specrew module's bootstrap folders, the last-resort candidates: the imported module first, then the
    # installed versions, highest first.
    $out = [Collections.Generic.List[string]]::new()
    try {
        foreach ($module in @(Get-Module -Name Specrew) + @(Get-Module -ListAvailable -Name Specrew | Sort-Object Version -Descending)) {
            if ($null -ne $module) { $out.Add((Join-Path $module.ModuleBase 'scripts/internal/bootstrap')) }
        }
    }
    catch { $null = $_ }
    return @($out)
}

function Resolve-ContinuousCoReviewHumanAuthorityStoreDirectory {
    # The bootstrap folder to load the store from for a call acting on -ProjectRoot, or a throw that starts
    # 'authority-store-unavailable:' and says why. The root an entry point set is used when it is outside the project; with
    # none set, the folder beside this engine is used only when the engine itself is outside the project.
    param([AllowNull()][AllowEmptyString()][string]$ProjectRoot, [string]$EngineDirectory = $PSScriptRoot)
    $root = Get-ContinuousCoReviewHumanAuthorityStoreRoot
    if (-not [string]::IsNullOrWhiteSpace($root)) {
        if (Test-ContinuousCoReviewPathInsideProject -Path $root -ProjectRoot $ProjectRoot) {
            throw ("authority-store-unavailable: the store root '{0}' lies inside the project '{1}' (or could not be resolved), so it is not loaded" -f $root, $ProjectRoot)
        }
        return $root
    }
    if (Test-ContinuousCoReviewPathInsideProject -Path $EngineDirectory -ProjectRoot $ProjectRoot) {
        throw ("authority-store-unavailable: no store root was set, and the review engine at '{0}' runs from inside the project '{1}' (or its location could not be resolved), so the store is not loaded from the project tree" -f $EngineDirectory, $ProjectRoot)
    }
    return (Join-Path (Split-Path -Parent $EngineDirectory) 'bootstrap')
}
