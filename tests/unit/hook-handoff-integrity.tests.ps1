# specrew-test-home: private-home - the dispatcher case runs the real hook dispatcher with SPECREW_USER_HOME_OVERRIDE pointing into a temp folder (tests/support/private-test-home.ps1); every other case is in-process and writes only its own temp folder
#
# Feature 207 E91 (the reviewer session's ruling, 13 Dec): A HAND-OFF IS USED ONLY WHEN ITS BYTES ARE THE BYTES THE
# DISPATCHER WROTE.
#
# Feature 203 T025 has the hook dispatcher read the transcript's tail and take a git snapshot once per hook run, write
# them to files under the system temp folder (specrew-hook-run/), and name them to the providers in
# SPECREW_HOOK_TRANSCRIPT_TAIL and SPECREW_HOOK_GIT_SNAPSHOT. The readers (Get-SpecrewHookTranscriptTailLines,
# Get-SpecrewHookGitSnapshot; two copies each) checked the transcript's path and length, never the bytes, and took the
# tail's path from the meta file. Every window reader goes through Get-SpecrewTranscriptTailLines: the boundary verdict,
# the packet, the W44 backstop, the pending-verdict report and the cited-turn reads behind the sender checks. So a process
# that rewrote the tail with bytes of the same length while a Stop ran turned a typed send-back into a captured approval:
# shown on 02284f40f before this suite was written (scratchpad prototype), the verdict 'changes needed: ...' read as
# 'approved for tasks', Found=True, and the cited turn's text read as the approval.
#
# The fix: the dispatcher puts a SHA-256 of each file it hands over into the child's environment beside its path
# (SPECREW_HOOK_TRANSCRIPT_TAIL_META_SHA256, SPECREW_HOOK_TRANSCRIPT_TAIL_SHA256, SPECREW_HOOK_GIT_SNAPSHOT_SHA256). The
# environment of the hook's own processes is not something the agent writes. Each reader hashes the bytes it read and
# uses them only on an exact match; the tail's path comes from a meta file whose bytes matched. A mismatch, a missing
# hash or an unreadable file: the reader reads the transcript or asks git itself, as with no hand-off, and says so once on
# its standard error (the dispatcher passes provider warnings through to the hook run's output).
#
# Cases (each red on 02284f40f except the two pinned ones):
#   1a the boundary verdict, 1b the cited-turn read the sender check uses, 1c the extension-side tail reader copy: a
#      same-length forged rewrite of the tail after the dispatcher recorded its hash is not used.
#   2  a meta file rewritten to point the tail at another file is not used.
#   3  a rewritten git snapshot is not used (both copies).
#   4  a hand-off with no hash in the environment (an older dispatcher with a newer provider) is not used.
#   5  (pinned) a hand-off whose bytes match is still used, so the T025 saving stays.
#   6  the dispatcher hands the provider each file's SHA-256, and each matches the file.
#   7  the fallback is said once on standard error.
#   7b the fallback is recorded for the hook run (.specrew/runtime/hook-handoff-fallbacks.jsonl), with its kind and reason.
# Mutation: skip the hash compare in the readers and case 1 fails.

BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
    . (Join-Path $script:RepoRoot 'tests/support/private-test-home.ps1')
    $script:HomeState = Enter-SpecrewPrivateTestHome -Label 'hook-handoff'
    Get-ChildItem (Join-Path $script:RepoRoot 'scripts\internal\bootstrap\*.ps1') | ForEach-Object { . $_.FullName }
    . (Join-Path $script:RepoRoot 'extensions\specrew-speckit\scripts\shared-governance.ps1')
    $script:ExtensionReaders = Join-Path $script:RepoRoot 'extensions/specrew-speckit/scripts/conformance-turn-delta.ps1'
    $script:Work = Join-Path ([IO.Path]::GetTempPath()) ('hook-handoff-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
    $null = New-Item -ItemType Directory -Path (Join-Path $script:Work 'proj/.specrew/runtime') -Force
    $script:Project = Join-Path $script:Work 'proj'
    $script:HandoffVariables = @('SPECREW_HOOK_TRANSCRIPT_TAIL', 'SPECREW_HOOK_TRANSCRIPT_TAIL_META_SHA256', 'SPECREW_HOOK_TRANSCRIPT_TAIL_SHA256',
        'SPECREW_HOOK_GIT_SNAPSHOT', 'SPECREW_HOOK_GIT_SNAPSHOT_SHA256')

    function script:Get-Sha256Hex([byte[]]$Bytes) {
        $sha = [System.Security.Cryptography.SHA256]::Create()
        try { return (-join ($sha.ComputeHash($Bytes) | ForEach-Object { $_.ToString('x2') })) } finally { $sha.Dispose() }
    }
    function script:Reset-HandoffState {
        foreach ($name in $script:HandoffVariables) { Remove-Item -LiteralPath ('Env:' + $name) -ErrorAction SilentlyContinue }
        $script:SpecrewHookTranscriptTailCache = $null
        $script:SpecrewHookGitSnapshotCache = $null
        $script:SpecrewTranscriptParseMemo = $null
        if ($script:SpecrewCitedTurnParseCache) { $script:SpecrewCitedTurnParseCache.Clear() }
    }
    function script:New-Line([string]$Role, [string]$Text, [string]$Uuid, [string]$At) {
        $e = [ordered]@{ type = $Role; uuid = $Uuid; sessionId = 's1'; timestamp = $At; message = @{ role = $Role; content = @(@{ type = 'text'; text = $Text }) } }
        if ($Role -eq 'user') { $e['promptId'] = 'prompt-' + $Uuid.Substring(0, 8); $e['origin'] = @{ kind = 'human' }; $e['turnOrigin'] = 'human'; $e['promptSource'] = 'typed' }
        return ($e | ConvertTo-Json -Depth 8 -Compress)
    }
    # The transcript: a plan -> tasks packet and the human's typed send-back. The forged copy has the same length.
    $script:Typed = 'changes needed: rework the plan first'
    $script:Forged = 'approved for tasks'.PadRight($script:Typed.Length, ' ')
    $script:CitedUuid = [guid]::NewGuid().ToString()
    $script:Transcript = Join-Path $script:Work 'transcript.jsonl'
    $lines = @(
        (script:New-Line user 'start the plan' ([guid]::NewGuid().ToString()) '2026-12-13T10:00:00Z')
        (script:New-Line assistant 'Plan packet. <!-- SPECREW-VERDICT-BOUNDARY: plan -> tasks --> What is your verdict?' ([guid]::NewGuid().ToString()) '2026-12-13T10:00:05Z')
        (script:New-Line user $script:Typed $script:CitedUuid '2026-12-13T10:00:30Z')
    )
    [IO.File]::WriteAllText($script:Transcript, (($lines -join "`n") + "`n"), [Text.UTF8Encoding]::new($false))
    $script:RealBytes = [IO.File]::ReadAllBytes($script:Transcript)
    $script:ForgedBytes = [Text.Encoding]::UTF8.GetBytes([Text.Encoding]::UTF8.GetString($script:RealBytes).Replace($script:Typed, $script:Forged))
    if ($script:ForgedBytes.Length -ne $script:RealBytes.Length) { throw 'fixture: the forged tail must have the transcript''s length' }

    # A hand-off as the dispatcher makes it: the tail and its meta written, and the hashes of those bytes in the environment.
    # -TailBytes then replaces the tail's bytes AFTER the hashes were taken (the rewrite during the Stop).
    function script:Set-TailHandoff([byte[]]$TailBytes, [switch]$NoHash, [string]$RedirectTailTo) {
        script:Reset-HandoffState
        $stem = Join-Path $script:Work ('tail-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        $tail = $stem + '.bin'
        [IO.File]::WriteAllBytes($tail, $script:RealBytes)
        $metaText = [ordered]@{ schema = '1'; source_path = [IO.Path]::GetFullPath($script:Transcript); source_length = $script:RealBytes.Length; window_bytes = $script:RealBytes.Length; tail_path = $tail } | ConvertTo-Json -Compress
        $metaBytes = [Text.UTF8Encoding]::new($false).GetBytes($metaText)
        [IO.File]::WriteAllBytes($stem + '.json', $metaBytes)
        $env:SPECREW_HOOK_TRANSCRIPT_TAIL = $stem + '.json'
        if (-not $NoHash) {
            $env:SPECREW_HOOK_TRANSCRIPT_TAIL_META_SHA256 = script:Get-Sha256Hex $metaBytes
            $env:SPECREW_HOOK_TRANSCRIPT_TAIL_SHA256 = script:Get-Sha256Hex $script:RealBytes
        }
        if ($null -ne $TailBytes) { [IO.File]::WriteAllBytes($tail, $TailBytes) }
        if ($RedirectTailTo) {
            $redirected = $metaText.Replace(($tail | ConvertTo-Json).Trim('"'), ($RedirectTailTo | ConvertTo-Json).Trim('"'))
            [IO.File]::WriteAllBytes($stem + '.json', [Text.UTF8Encoding]::new($false).GetBytes($redirected))
        }
        return $tail
    }
    function script:Set-GitHandoff([string]$Branch, [string]$WrittenBranch) {
        script:Reset-HandoffState
        $path = Join-Path $script:Work ('git-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.json')
        $make = { param($b) [ordered]@{ schema = '2'; project_root = [IO.Path]::GetFullPath($script:Project).TrimEnd([char]'\', [char]'/'); taken_at = '2026-12-13T10:00:00Z'
                rev_parse_ok = $true; inside = 'true'; prefix = ''; branch = $b; head_ok = $true; head = ('a' * 40); head_short = 'aaaaaaa'; subject = 's'
                status_ok = $true; status_entries = @(); status_warning = '' } | ConvertTo-Json -Depth 4 -Compress }
        $bytes = [Text.UTF8Encoding]::new($false).GetBytes((& $make $Branch))
        [IO.File]::WriteAllBytes($path, $bytes)
        $env:SPECREW_HOOK_GIT_SNAPSHOT = $path
        $env:SPECREW_HOOK_GIT_SNAPSHOT_SHA256 = script:Get-Sha256Hex $bytes
        if ($WrittenBranch) { [IO.File]::WriteAllBytes($path, [Text.UTF8Encoding]::new($false).GetBytes((& $make $WrittenBranch))) }
    }
    function script:Get-CitedText {
        $cited = Read-SpecrewCitedTypedTurn -ProjectRoot $script:Project -HostKind claude -TurnIdentity ('entry:' + $script:CitedUuid) -TranscriptPath $script:Transcript
        if ($null -eq $cited.Turn) { return $null }
        return [string]$cited.Turn.text
    }
    function script:Invoke-ExtensionTailReader { & { . $script:ExtensionReaders; Get-SpecrewHookTranscriptTailLines -Path $script:Transcript } }
}

AfterAll {
    script:Reset-HandoffState
    Exit-SpecrewPrivateTestHome -State $script:HomeState
    if ((Split-Path -Leaf $script:Work) -like 'hook-handoff-*') { Remove-Item -LiteralPath $script:Work -Recurse -Force -ErrorAction SilentlyContinue }
}

Describe 'E91: a tail rewritten after the dispatcher recorded its hash is not used' {
    AfterEach { script:Reset-HandoffState }

    It '1a the boundary verdict reads what the human typed, not the rewritten tail' {
        $null = script:Set-TailHandoff -TailBytes $script:ForgedBytes
        $verdict = Get-SpecrewCapturedBoundaryVerdict -TranscriptPath $script:Transcript -HostKind claude
        $verdict.Found | Should -BeFalse -Because 'the human typed a send-back; only the rewritten tail says approved'
        [string]$verdict.HumanText | Should -Not -Match 'approved for tasks'
    }

    It '1b the cited-turn read behind the sender check reads what the human typed' {
        $null = script:Set-TailHandoff -TailBytes $script:ForgedBytes
        script:Get-CitedText | Should -BeExactly $script:Typed
    }

    It '1c the extension-side tail reader (the conformance provider''s copy) does not hand back the rewritten tail' {
        $null = script:Set-TailHandoff -TailBytes $script:ForgedBytes
        $handed = script:Invoke-ExtensionTailReader
        (@($handed) -join "`n") | Should -Not -Match 'approved for tasks'
    }
}

Describe 'E91: the meta file cannot move the tail, and the git snapshot is held to the same rule' {
    AfterEach { script:Reset-HandoffState }

    It '2 a meta file rewritten to point the tail at another file is not used' {
        $other = Join-Path $script:Work 'other-tail.bin'
        [IO.File]::WriteAllBytes($other, $script:ForgedBytes)
        $null = script:Set-TailHandoff -RedirectTailTo $other
        (Get-SpecrewCapturedBoundaryVerdict -TranscriptPath $script:Transcript -HostKind claude).Found | Should -BeFalse
        (@(script:Invoke-ExtensionTailReader) -join "`n") | Should -Not -Match 'approved for tasks'
    }

    It '3 a rewritten git snapshot is not used, on either side' {
        script:Set-GitHandoff -Branch 'recorded-branch' -WrittenBranch 'rewritten-branch'
        $bootstrapSide = Get-SpecrewHookGitSnapshot -ProjectRoot $script:Project
        $extensionSide = & { . $script:ExtensionReaders; Get-SpecrewHookGitSnapshot -ProjectRoot $script:Project }
        $bootstrapSide | Should -BeNullOrEmpty -Because 'its bytes are not the bytes the dispatcher hashed'
        $extensionSide | Should -BeNullOrEmpty
    }

    It '4 a hand-off with no hash in the environment (an older dispatcher) is not used' {
        $null = script:Set-TailHandoff -TailBytes $script:ForgedBytes -NoHash
        (Get-SpecrewCapturedBoundaryVerdict -TranscriptPath $script:Transcript -HostKind claude).Found | Should -BeFalse
        script:Get-CitedText | Should -BeExactly $script:Typed
        script:Set-GitHandoff -Branch 'recorded-branch'
        Remove-Item Env:SPECREW_HOOK_GIT_SNAPSHOT_SHA256
        Get-SpecrewHookGitSnapshot -ProjectRoot $script:Project | Should -BeNullOrEmpty
    }

    It '5 a hand-off whose bytes match is still used, on both sides (pinned: the T025 saving stays)' {
        $null = script:Set-TailHandoff
        Get-SpecrewHookTranscriptTailLines -Path $script:Transcript | Should -Not -BeNullOrEmpty
        script:Invoke-ExtensionTailReader | Should -Not -BeNullOrEmpty
        script:Get-CitedText | Should -BeExactly $script:Typed
        script:Set-GitHandoff -Branch 'recorded-branch'
        (Get-SpecrewHookGitSnapshot -ProjectRoot $script:Project).branch | Should -BeExactly 'recorded-branch'
        (& { . $script:ExtensionReaders; Get-SpecrewHookGitSnapshot -ProjectRoot $script:Project }).branch | Should -BeExactly 'recorded-branch'
    }
}

Describe 'E91: the dispatcher hands over each file''s hash, and a reader that cannot use a hand-off says so' {
    BeforeAll {
        # The real hook dispatcher, run on a Stop in a project of its own with one stub provider ('handover'); the stub's
        # text names the project as PROJ and the repository as REPO.
        function script:Invoke-StubDispatch([string]$Name, [string]$Stub) {
            $proj = Join-Path $script:Work $Name
            $scripts = Join-Path $proj '.specify/extensions/specrew-speckit/scripts'
            $null = New-Item -ItemType Directory -Path (Join-Path $proj '.specrew/runtime'), $scripts -Force
            $null = & git -C $proj init -q 2>&1
            $catalog = @{ schema_version = '1'; providers = @(@{ id = 'handover'; kind = 'inject'; events = @('Stop'); order = 10; budget_share = 1.0; command = 'stub.ps1' }) }
            Set-Content -LiteralPath (Join-Path $proj '.specify/extensions/specrew-speckit/refocus-scopes.json') -Value ($catalog | ConvertTo-Json -Depth 6) -Encoding utf8NoBOM
            Set-Content -LiteralPath (Join-Path $scripts 'stub.ps1') -Value $Stub.Replace('PROJ', $proj.Replace("'", "''")).Replace('REPO', $script:RepoRoot.Replace("'", "''")) -Encoding utf8NoBOM
            $payload = (@{ session_id = 'handoff-1'; transcript_path = $script:Transcript; hook_event_name = 'Stop'; stop_hook_active = $false } | ConvertTo-Json -Compress)
            $payloadFile = Join-Path $proj 'event.json'
            Set-Content -LiteralPath $payloadFile -Value $payload -Encoding utf8NoBOM -NoNewline
            $dispatcher = Join-Path $script:RepoRoot 'scripts/internal/specrew-hook-dispatcher.ps1'
            $null = Start-Process -FilePath 'pwsh' -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $dispatcher, '-Event', 'Stop', '-HostKind', 'claude') `
                -WorkingDirectory $proj -NoNewWindow -PassThru -Wait -RedirectStandardInput $payloadFile -RedirectStandardOutput (Join-Path $proj 'd.out') -RedirectStandardError (Join-Path $proj 'd.err')
            return $proj
        }
    }

    It '6 the provider process receives a SHA-256 beside each handed file, and each matches the file' {
        $stub = @'
$hash = { param($p) if ($p -and [IO.File]::Exists($p)) { $s = [System.Security.Cryptography.SHA256]::Create(); try { -join ($s.ComputeHash([IO.File]::ReadAllBytes($p)) | ForEach-Object { $_.ToString('x2') }) } finally { $s.Dispose() } } else { '' } }
$meta = [string]$env:SPECREW_HOOK_TRANSCRIPT_TAIL
$tailPath = if ($meta -and [IO.File]::Exists($meta)) { [string](Get-Content -LiteralPath $meta -Raw | ConvertFrom-Json).tail_path } else { '' }
[ordered]@{
    meta_env = [string]$env:SPECREW_HOOK_TRANSCRIPT_TAIL_META_SHA256; meta_file = (& $hash $meta)
    tail_env = [string]$env:SPECREW_HOOK_TRANSCRIPT_TAIL_SHA256; tail_file = (& $hash $tailPath)
    git_env = [string]$env:SPECREW_HOOK_GIT_SNAPSHOT_SHA256; git_file = (& $hash ([string]$env:SPECREW_HOOK_GIT_SNAPSHOT))
} | ConvertTo-Json -Compress | Set-Content -LiteralPath (Join-Path 'PROJ' 'saw.json') -Encoding utf8NoBOM
exit 0
'@
        $proj = script:Invoke-StubDispatch -Name 'dispatch' -Stub $stub
        $saw = Join-Path $proj 'saw.json'
        Test-Path -LiteralPath $saw | Should -BeTrue -Because 'the stub provider ran under the dispatcher'
        $seen = Get-Content -LiteralPath $saw -Raw | ConvertFrom-Json
        foreach ($kind in 'meta', 'tail', 'git') {
            [string]$seen.($kind + '_env') | Should -Match '^[0-9a-f]{64}$' -Because "the dispatcher hands over the $kind file's SHA-256"
            [string]$seen.($kind + '_env') | Should -BeExactly ([string]$seen.($kind + '_file')) -Because "the $kind hash describes the file the provider can read"
        }
    }

    It '7b a hand-off a provider did not use is recorded for the hook run, with its kind and reason' {
        # The stub rewrites one byte of the handed-over window (same length), then reads it through the real reader, as the
        # handover provider's stores do; the hook run's record must say which hand-off was not used, and why.
        $stub = @'
$meta = Get-Content -LiteralPath ([string]$env:SPECREW_HOOK_TRANSCRIPT_TAIL) -Raw | ConvertFrom-Json
$bytes = [IO.File]::ReadAllBytes([string]$meta.tail_path)
$bytes[$bytes.Length - 3] = [byte](($bytes[$bytes.Length - 3] + 1) % 128)
[IO.File]::WriteAllBytes([string]$meta.tail_path, $bytes)
. (Join-Path 'REPO' 'scripts/internal/bootstrap/ConversationCaptureAccessor.ps1')
$null = Get-SpecrewHookTranscriptTailLines -Path ([string]$meta.source_path)
exit 0
'@
        $proj = script:Invoke-StubDispatch -Name 'dispatch-7b' -Stub $stub
        $record = Join-Path $proj '.specrew/runtime/hook-handoff-fallbacks.jsonl'
        Test-Path -LiteralPath $record | Should -BeTrue -Because ('the hook run records the hand-off it did not use (dispatcher stderr: {0})' -f ((Get-Content -LiteralPath (Join-Path $proj 'd.err') -Raw -ErrorAction SilentlyContinue) -replace '\s+', ' '))
        $rows = @(Get-Content -LiteralPath $record | Where-Object { $_ } | ForEach-Object { $_ | ConvertFrom-Json })
        $rows.Count | Should -Be 1
        $rows[0].kind | Should -BeExactly 'transcript-tail'
        $rows[0].reason | Should -BeExactly 'hash-mismatch'
        $rows[0].provider | Should -BeExactly 'handover'
        $rows[0].event | Should -BeExactly 'Stop'
    }

    It '7 a reader that cannot use a hand-off says so once on its standard error, and the reply goes on' {
        $null = script:Set-TailHandoff -TailBytes $script:ForgedBytes
        $probe = Join-Path $script:Work 'warn-probe.ps1'
        $probeText = @'
param([string]$Repo, [string]$Transcript)
. (Join-Path $Repo 'scripts/internal/bootstrap/ConversationCaptureAccessor.ps1')
$null = Get-SpecrewHookTranscriptTailLines -Path $Transcript
$null = Get-SpecrewHookTranscriptTailLines -Path $Transcript
'done'
'@
        Set-Content -LiteralPath $probe -Value $probeText -Encoding utf8NoBOM
        $err = Join-Path $script:Work 'warn-probe.err'
        $out = @(& pwsh -NoProfile -File $probe -Repo $script:RepoRoot -Transcript $script:Transcript 2> $err)
        $out | Should -Contain 'done'
        $warnings = @(Get-Content -LiteralPath $err | Where-Object { $_ -match 'WARN HOOK_HANDOFF_UNVERIFIED' })
        $warnings.Count | Should -Be 1 -Because 'the fallback is visible in the hook run''s output, once per hand-off in a process'
        $warnings[0] | Should -Match 'transcript-tail'
    }
}
