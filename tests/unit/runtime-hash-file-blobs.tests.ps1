# specrew-test-home: not-a-writer - reads the repository's deployed extension files and its git index; writes only a temp copy of the hash file
#
# Feature 207 E92 (the reviewer session's ruling, 13 Dec): EVERY ENTRY OF THE DEPLOYED EXTENSION'S RUNTIME HASH FILE IS
# THE SHA-256 OF THE FILE AS COMMITTED.
#
# .specify/extensions/specrew-speckit/.specrew-extension-runtime.json lists every file of the deployed extension with
# its SHA-256. The validator's deployed-machinery check (Get-SpecrewDeployedExtensionManifest in shared-governance.ps1)
# hashes each text file with CRLF folded to LF, so the recorded value must be the hash of the LF bytes git keeps. On
# 13 Dec E91's fix (5af6b5bd0) recorded two entries from the Windows working copies, which are CRLF. Every structural
# suite in CI passed. A project built from the repository then read both scripts as locally modified, and only the
# f207-i001-suites lane's self-repo-review-integrity caught it (89870071b fixed the entries).
#
# This suite needs no git when there is none (a sweep's tar copy): the LF bytes are then the working file's bytes with
# CRLF folded, the validator's own rule. With git, each file's folded bytes are first proved to be its committed blob
# (the blob id git lists), so the check is against what was committed, not against what happens to be on disk.
#
# Mutation: an entry recorded from the CRLF bytes of its file fails (case 3).

BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
    $script:ExtensionRel = '.specify/extensions/specrew-speckit'
    $script:ExtensionRoot = Join-Path $script:RepoRoot $script:ExtensionRel
    $script:HashFile = Join-Path $script:ExtensionRoot '.specrew-extension-runtime.json'
    $script:Work = Join-Path ([IO.Path]::GetTempPath()) ('runtime-hash-blobs-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
    $null = New-Item -ItemType Directory -Path $script:Work -Force

    function script:Get-Sha256Hex([byte[]]$Bytes) { return ([Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData($Bytes))).ToLowerInvariant() }
    # The validator's rule: text (no NUL byte) has CRLF folded to LF; a binary file is hashed whole.
    function script:Get-FoldedBytes([byte[]]$Bytes) {
        if ([Array]::IndexOf($Bytes, [byte]0) -ge 0) { return , $Bytes }
        return , [Text.Encoding]::UTF8.GetBytes([Text.Encoding]::UTF8.GetString($Bytes).Replace("`r`n", "`n"))
    }
    # Git's blob id of these bytes: SHA-1 of "blob <length>\0" + bytes.
    function script:Get-GitBlobId([byte[]]$Bytes) {
        $header = [Text.Encoding]::ASCII.GetBytes(('blob {0}' -f $Bytes.Length) + [char]0)
        return ([Convert]::ToHexString([System.Security.Cryptography.SHA1]::HashData([byte[]]($header + $Bytes)))).ToLowerInvariant()
    }

    # The committed blob id of every tracked file under the extension, when this copy has git.
    $script:BlobIds = @{}
    $script:HasGit = Test-Path -LiteralPath (Join-Path $script:RepoRoot '.git')
    if ($script:HasGit) {
        foreach ($line in @(& git -C $script:RepoRoot ls-files -s -- $script:ExtensionRel)) {
            if ($line -cmatch '^\d{6} (?<id>[0-9a-f]{40}) \d\t(?<path>.+)$') { $script:BlobIds[$Matches['path'].Substring($script:ExtensionRel.Length + 1)] = $Matches['id'] }
        }
    }

    # Each entry whose recorded value is not the SHA-256 of its file's committed bytes, with why.
    function script:Get-RuntimeHashMismatch([object[]]$Entries) {
        $found = [System.Collections.Generic.List[string]]::new()
        foreach ($entry in $Entries) {
            $rel = [string]$entry.path
            $full = Join-Path $script:ExtensionRoot $rel
            if (-not [IO.File]::Exists($full)) { $found.Add("$rel (no such file)"); continue }
            $committed = script:Get-FoldedBytes ([IO.File]::ReadAllBytes($full))
            if ($script:HasGit) {
                $id = [string]$script:BlobIds[$rel]
                if ([string]::IsNullOrEmpty($id)) { $found.Add("$rel (not tracked)"); continue }
                if ((script:Get-GitBlobId $committed) -cne $id) {
                    # A file changed since its commit: read the committed blob itself.
                    $tmp = Join-Path $script:Work ('blob-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
                    $psi = [Diagnostics.ProcessStartInfo]::new('git')
                    foreach ($a in @('-C', $script:RepoRoot, 'cat-file', 'blob', $id)) { $psi.ArgumentList.Add($a) }
                    $psi.RedirectStandardOutput = $true; $psi.UseShellExecute = $false
                    $p = [Diagnostics.Process]::Start($psi)
                    $fs = [IO.File]::Create($tmp); try { $p.StandardOutput.BaseStream.CopyTo($fs) } finally { $fs.Dispose() }
                    $p.WaitForExit()
                    $committed = [IO.File]::ReadAllBytes($tmp)
                }
            }
            $want = script:Get-Sha256Hex $committed
            if ([string]$entry.sha256 -cne $want) { $found.Add(('{0} (recorded {1}, committed bytes {2})' -f $rel, ([string]$entry.sha256).Substring(0, [Math]::Min(12, ([string]$entry.sha256).Length)), $want.Substring(0, 12))) }
        }
        return $found.ToArray()
    }

    $script:Manifest = Get-Content -LiteralPath $script:HashFile -Raw | ConvertFrom-Json
}

AfterAll {
    if ((Split-Path -Leaf $script:Work) -like 'runtime-hash-blobs-*') { Remove-Item -LiteralPath $script:Work -Recurse -Force -ErrorAction SilentlyContinue }
}

Describe 'E92: the deployed extension''s runtime hash file records the committed bytes' {
    It '1 every managed entry is the SHA-256 of its file as committed (LF)' {
        $mismatch = @(script:Get-RuntimeHashMismatch -Entries @($script:Manifest.managed_files))
        @($script:Manifest.managed_files).Count | Should -BeGreaterThan 100
        $mismatch | Should -BeNullOrEmpty -Because ('each entry must equal the SHA-256 of the committed LF bytes; refresh it from the committed blob, never from a CRLF working copy (mismatches: {0})' -f ($mismatch -join ' | '))
    }

    It '2 the entries name exactly the extension''s files, as the validator''s own manifest lists them, with the same hashes' {
        . (Join-Path $script:RepoRoot 'extensions/specrew-speckit/scripts/shared-governance.ps1')
        $live = @(Get-SpecrewDeployedExtensionManifest -ExtensionRoot $script:ExtensionRoot)
        $recorded = @{}; foreach ($e in @($script:Manifest.managed_files)) { $recorded[[string]$e.path] = [string]$e.sha256 }
        $differ = @(foreach ($e in $live) { if (-not $recorded.ContainsKey([string]$e.path)) { "$($e.path) (not recorded)" } elseif ($recorded[[string]$e.path] -cne [string]$e.sha256) { "$($e.path) (recorded differs from the validator's hash)" } })
        $extra = @($recorded.Keys | Where-Object { @($live.path) -cnotcontains $_ } | ForEach-Object { "$_ (recorded, no such file)" })
        @($differ + $extra) | Should -BeNullOrEmpty -Because ('the validator reads any difference as a locally modified deployment ({0})' -f (@($differ + $extra) -join ' | '))
    }

    It '3 (mutation) an entry recorded from the CRLF bytes of its file is caught' {
        # Measured against the tree's own result, so a tree with other mismatches (case 1) still proves the checker.
        $baseline = @(script:Get-RuntimeHashMismatch -Entries @($script:Manifest.managed_files))
        $flagged = @($baseline | ForEach-Object { ([string]$_ -split ' ', 2)[0] })
        $target = @(foreach ($candidate in @($script:Manifest.managed_files)) { if ([string]$candidate.path -like 'scripts/*.ps1' -and $flagged -cnotcontains [string]$candidate.path) { $candidate } })[0]
        $lf = script:Get-FoldedBytes ([IO.File]::ReadAllBytes((Join-Path $script:ExtensionRoot ([string]$target.path))))
        $crlf = [Text.Encoding]::UTF8.GetBytes([Text.Encoding]::UTF8.GetString($lf).Replace("`n", "`r`n"))
        $mutated = @($script:Manifest.managed_files | ForEach-Object {
                if ([string]$_.path -ceq [string]$target.path) { [pscustomobject]@{ path = $_.path; sha256 = (script:Get-Sha256Hex $crlf) } } else { $_ }
            })
        $added = @(script:Get-RuntimeHashMismatch -Entries $mutated | Where-Object { $baseline -cnotcontains $_ })
        @($added).Count | Should -Be 1 -Because 'the checker names the CRLF-hashed entry, and only it, beyond what the tree already shows'
        $added[0] | Should -BeLike ('{0} (recorded *' -f $target.path)
    }
}
