# The hash beside a file that Specrew wrote and keeps in sync (`<file>.specrew-managed`), and the check of that file against it.
#
# One place for both writers of the marker and for the check: hosts/_team-canonical.ps1 (specrew start, specrew team) and
# deploy-squad-runtime.ps1 (specrew init, specrew update). Git may write the project's files with CRLF, so a difference only between
# CRLF and LF is not an edit (feature 207 E133). Every other byte counts.

Set-StrictMode -Version Latest

function Get-SpecrewManagedFileHash {
    # The SHA-256 of the file with LF for CRLF, lower-case hex; nothing when the file is not there. Latin-1 keeps each byte as one
    # character, so for a file without CRLF this is the hash of its bytes.
    param([Parameter(Mandatory = $true)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return '' }
    $latin1 = [System.Text.Encoding]::Latin1
    $bytes = $latin1.GetBytes($latin1.GetString([System.IO.File]::ReadAllBytes($Path)).Replace("`r`n", "`n"))
    return [System.Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData($bytes)).ToLowerInvariant()
}

function Test-SpecrewManagedFileUnchanged {
    # Whether the file is as Specrew wrote it. A marker from before feature 207 holds the hash of the bytes: it fits while the file is
    # as it was written, and after git wrote an all-LF file with CRLF. It cannot fit a file that had both kinds of line endings once git
    # wrote it again.
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [AllowEmptyString()][string]$RecordedHash
    )

    if ([string]::IsNullOrWhiteSpace($RecordedHash) -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $false }
    if ($RecordedHash -ceq (Get-SpecrewManagedFileHash -Path $Path)) { return $true }
    return ($RecordedHash -ceq [System.Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData([System.IO.File]::ReadAllBytes($Path))).ToLowerInvariant())
}
