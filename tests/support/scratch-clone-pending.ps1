# specrew-test-home: not-a-writer - runs git diff and git apply between two repositories the caller names; writes only the patch file and the clone's work tree
#
# Feature 207 round 2 (the reviewer session's ruling after the sweep). The real-dispatcher harnesses clone this
# repository at HEAD and carry the checkout's uncommitted changes over, so a suite judges the code as it stands. The
# patch is written by git itself: piped through PowerShell it had its line endings rewritten, and a change to a file
# with CRLF lines in the work tree then failed to apply. A patch that does not apply stops the suite with an error
# naming what git refused; the suite never goes on with the committed head in its place.

function Copy-SpecrewPendingChangesToClone {
    # Returns the patch's size in bytes (0 when the checkout has no uncommitted change to a tracked file).
    param(
        [Parameter(Mandatory)][string]$SourceRoot,
        [Parameter(Mandatory)][string]$CloneRoot,
        [Parameter(Mandatory)][string]$PatchPath
    )
    $diffOut = @(& git -C $SourceRoot diff HEAD --binary ('--output=' + $PatchPath) 2>&1 | ForEach-Object { [string]$_ })
    if ($LASTEXITCODE -ne 0) { throw ("The checkout's uncommitted changes could not be read (git diff exited {0}): {1}" -f $LASTEXITCODE, ($diffOut -join ' ')) }
    $size = (Get-Item -LiteralPath $PatchPath).Length
    if ($size -eq 0) { return 0 }
    $applyOut = @(& git -C $CloneRoot apply --whitespace=nowarn $PatchPath 2>&1 | ForEach-Object { [string]$_ })
    if ($LASTEXITCODE -ne 0) {
        throw ("The checkout's uncommitted changes could not be applied to the scratch clone, so the suite stops instead of running the committed head (git apply exited {0}): {1}" -f $LASTEXITCODE, ($applyOut -join ' '))
    }
    return $size
}
