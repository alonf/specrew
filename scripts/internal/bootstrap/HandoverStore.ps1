<#
.SYNOPSIS
  Read/write the Proposal 130 session handover (schema:v1) and its index.
.DESCRIPTION
  Resource accessor (IDesign). COMPOSES Proposal 130's already-specified handover schema - it does
  NOT re-author it. F-174 is Proposal 130's first implementation; the authoritative spec is
  proposals/130-specrew-switch-to-host-handover.md (Pillar 2 body + Pillar 4a SessionEnd path).
  Do not diverge from 130:
    - frontmatter `schema: v1` + source / from_host / recorded_at / from_commit / active_feature /
      active_boundary
    - the six Pillar-2 body sections (order fixed by Get-SpecrewHandoverSectionOrder)
  The LIVE write/read path is the Stop-event ROLLING handover (`.specrew/handover/session-handover.md`,
  one always-latest file overwritten in place; see below). The timestamped SessionEnd write/read path
  (`<timestamp>-session-end-...` + an index.yml) is SUPERSEDED and removed (F-174 T041). This accessor
  only does the I/O; reads fail open. Feature 174 (FR-009, FR-010, FR-021).
#>

function Get-SpecrewHandoverSectionOrder {
    # The Proposal 130 Pillar-2 handover body, in order (verbatim section titles). F-174 iter-10 (T002,
    # FR-022) appends a 7th HOOK-OWNED section, 'Recent conversation ...', extending 130's fixed-6 with the
    # best-effort transcript tail (recorded as drift D-017 - a 174-authorized additive extension; 174 already
    # evolved this schema in iter-9 with the mechanical/interpretive ownership split). Mechanical by default
    # (it is not in the agent-owned set), so the complement logic includes it automatically.
    return @(
        'What I just did (last 3-5 turns or last boundary work)',
        "Why I'm stopping (the switch trigger)",
        'Open questions / pending clarifications',
        "Agent's working hypothesis / mental model",
        'Recommended next-immediate-step',
        "Context the receiving host needs that artifacts don't carry",
        'Recent conversation (last few exchanges, hook-captured)',
        # F-174 iter-11 (T002, DF-3): the VERBATIM rendered boundary VERDICT packet, captured from the transcript
        # by the Stop hook so a resume inherits the AUTHORED packet (not placeholders). A THIRD ownership category
        # (Get-SpecrewHandoverCapturedSections) - written when the hook captures a marker-bearing packet, PRESERVED
        # otherwise (the clobber guard, T003). It is NEITHER mechanical (it must not be refreshed/placeholdered
        # every stop) NOR agent-owned (the hook writes it, so the "non-placeholder == agent-authored" provenance
        # invariant must NOT include it).
        'Authored boundary packet (captured at stop)'
    )
}

function Get-SpecrewHandoverAgentOwnedSections {
    # F-174 iter-9: the INTERPRETIVE sections only the agent can author (via Write-SpecrewHandoverContext);
    # the hook never writes interpretive content, so a non-placeholder interpretive section IS the agent
    # provenance (no schema field needed). The hook PRESERVES these across stops within a boundary.
    return @(
        'Open questions / pending clarifications',
        "Agent's working hypothesis / mental model"
    )
}

function Get-SpecrewHandoverCapturedSections {
    # F-174 iter-11 (T002, DF-3): the THIRD ownership category - sections the HOOK populates by CAPTURING the
    # agent's actually-rendered boundary packet verbatim from the transcript (not synthesizing it, not the agent
    # calling a function). Excluded from BOTH the agent-owned set (so the "non-placeholder == agent-authored"
    # provenance invariant stays true) AND the mechanical complement (so a generic Stop with no new packet does
    # NOT refresh/placeholder it - the clobber guard preserves the last captured packet within its boundary).
    # NOTE: this returns a single-element list; PowerShell unwraps it to a bare string on return, so EVERY caller
    # must re-wrap with @(...) (or iterate with foreach, which treats a scalar as one item) before indexing [0] or
    # using -contains. All in-tree callers do; do NOT add a leading-comma "fix" - it nests the array and breaks
    # -contains (the element becomes Object[], not the title string).
    return @('Authored boundary packet (captured at stop)')
}

function Get-SpecrewHandoverMechanicalSections {
    # F-174 iter-9: the HOOK-owned sections - refreshed every material stop from the git/fs session delta
    # (they describe "now"). Derived as the complement of the agent-owned set AND the captured set (iter-11 T002)
    # within the fixed order, so a title rename in Get-SpecrewHandoverSectionOrder cannot silently desync the
    # lists, and the captured-packet section can never fall back into the refreshed-every-stop mechanical bucket.
    $reserved = @(Get-SpecrewHandoverAgentOwnedSections) + @(Get-SpecrewHandoverCapturedSections)
    return @(Get-SpecrewHandoverSectionOrder | Where-Object { $reserved -notcontains $_ })
}

function Get-SpecrewHandoverTimeScopedSections {
    # F-174 iter-10: the HOOK-owned sections that are TIME-scoped, not BOUNDARY-scoped - i.e. "recent
    # exchanges", which should carry across a boundary change (cross-session continuity is the whole point of
    # capturing them), unlike the era-scoped narrative mechanicals ("What I just did" / "Context ...") which a
    # boundary change resets. Used by the agent body-author preserve to boundary-gate the narrative mechanicals
    # while keeping the conversation tail. Currently just the conversation section (the only hook-ONLY section
    # the agent never authors). Matched against the canonical title in Get-SpecrewHandoverSectionOrder.
    return @(Get-SpecrewHandoverSectionOrder | Where-Object { $_ -like 'Recent conversation*' })
}

function Get-SpecrewHandoverPlaceholderMarker {
    # The body-section placeholder the HOOK writes when the agent has not authored a section for the
    # current boundary. Starts with "(placeholder" so the structural detector recognizes it without an
    # exact-string dependency (F-174 iter-5, failure-mode B).
    [OutputType([string])]
    param([Parameter()][AllowNull()][string] $Boundary)
    $b = if ([string]::IsNullOrWhiteSpace($Boundary)) { 'this boundary' } else { $Boundary }
    return ("(placeholder - the agent has not authored this section for {0} yet; the next session falls back to the artifact-derived orientation)" -f $b)
}

function Test-SpecrewHandoverSectionAuthored {
    # PURE: is a body section rich AGENT content vs a hook placeholder? Structural (no exact-marker
    # dependency): empty/whitespace, the iter-5 "(placeholder ..." marker, and the legacy
    # "(no relevant content)" all count as NOT authored. F-174 iter-5.
    [OutputType([bool])]
    param([Parameter()][AllowNull()][string] $Content)
    if ([string]::IsNullOrWhiteSpace($Content)) { return $false }
    $t = $Content.Trim()
    if ($t -like '(placeholder*') { return $false }
    if ($t -ieq '(no relevant content)') { return $false }
    return $true
}

function ConvertFrom-SpecrewHandoverFile {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][string] $Path)
    try { $lines = @(Get-Content -LiteralPath $Path -ErrorAction Stop) } catch { return $null }
    $fm = @{}
    $bodyStart = 0
    if ($lines.Count -gt 0 -and $lines[0].Trim() -eq '---') {
        for ($i = 1; $i -lt $lines.Count; $i++) {
            if ($lines[$i].Trim() -eq '---') { $bodyStart = $i + 1; break }
            $kv = $lines[$i] -split ':\s*', 2
            if ($kv.Count -eq 2) { $fm[$kv[0].Trim()] = $kv[1].Trim() }
        }
    }
    # Parse the Pillar-2 body sections (## <title> ... until the next ## or EOF). F-174 iter-5: the body
    # is read back so consumers surface the rich agent-authored content + the detector can flag a
    # placeholder. The H1 (# Session Handover ...) is skipped (single #; the regex requires exactly ##).
    # F-174 iter-11 (T002, DF-3): the captured-packet section (Get-SpecrewHandoverCapturedSections) embeds the
    # agent's VERBATIM boundary packet, which is itself six '## ' headers (## What I Just Did, ...). A flat '^##'
    # split would shred it on read-back - every inner '## ' starting a bogus section, so the captured section keeps
    # only the (near-empty) text before its first inner header -> Test-SpecrewHandoverSectionAuthored returns false
    # -> placeholder -> the clobber guard AND the resume both break. So once INSIDE a captured section, a '## ' line
    # closes it ONLY when it EXACTLY matches another KNOWN canonical handover title (the packet's own headers like
    # '## What I Just Did' do NOT match the canonical '## What I just did (last 3-5 turns ...)'); otherwise the line
    # is captured-body content. Non-captured sections parse EXACTLY as before (no behavior change off this path).
    $knownTitles = @(Get-SpecrewHandoverSectionOrder)
    $capturedTitles = @(Get-SpecrewHandoverCapturedSections)
    $sections = [ordered]@{}
    $curTitle = $null
    $inCaptured = $false
    $capturedIdx = -1
    $curLines = New-Object System.Collections.Generic.List[string]
    for ($i = $bodyStart; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        if ($line -match '^##\s+(.*\S)\s*$') {
            $candidate = $Matches[1].Trim()
            # F-174 iter-11 (review-signoff P2-1) TERMINAL-AWARE captured-section close. Once INSIDE the captured
            # (verbatim boundary packet) section, a '## ' line closes it ONLY if it is a canonical title that sorts
            # AFTER the captured section in Get-SpecrewHandoverSectionOrder. The captured section is the LAST entry,
            # so nothing sorts after it -> the packet's OWN '## ' headers are all swallowed as captured body, even
            # ones that EXACTLY match a canonical handover title (e.g. '## What I just did (last 3-5 turns ...)').
            # The old `-notcontains` guard closed the section on ANY canonical-title collision, shredding the packet
            # to its bare marker (the resume then inherited a useless stub - the exact SC-012/SC-015 failure). This
            # self-corrects if the order ever grows a real section after the captured one.
            if ($inCaptured) {
                $candIdx = [Array]::IndexOf($knownTitles, $candidate)
                if ($candIdx -lt 0 -or $candIdx -le $capturedIdx) { $curLines.Add($line) | Out-Null; continue }
            }
            if ($null -ne $curTitle) { $sections[$curTitle] = (($curLines -join "`n").Trim()) }
            $curTitle = $candidate
            $inCaptured = ($capturedTitles -contains $candidate)
            $capturedIdx = if ($inCaptured) { [Array]::IndexOf($knownTitles, $candidate) } else { -1 }
            $curLines = New-Object System.Collections.Generic.List[string]
        }
        elseif ($null -ne $curTitle) { $curLines.Add($line) | Out-Null }
    }
    if ($null -ne $curTitle) { $sections[$curTitle] = (($curLines -join "`n").Trim()) }

    [pscustomobject]@{
        schema          = $fm['schema']; source = $fm['source']; from_host = $fm['from_host']
        recorded_at     = $fm['recorded_at']; from_commit = $fm['from_commit']
        active_feature  = $fm['active_feature']
        active_boundary = $fm['active_boundary']
        # F-174 iter-10 (T003): the AUTHORIZED-gate + workshop-phase frontmatter (distinct from active_boundary,
        # which is the WORKING position). Present only when applicable; $null otherwise.
        last_authorized_boundary = $fm['last_authorized_boundary']
        last_verdict    = $fm['last_verdict']
        workshop_done   = $fm['workshop_done']
        workshop_remaining = $fm['workshop_remaining']
        sections        = $sections
    }
}

# --- F-174 iteration 4: Stop-event ROLLING handover (supersedes the timestamped SessionEnd model) ---

function Get-SpecrewRollingHandoverPath {
    [OutputType([string])]
    param([Parameter(Mandatory)][string] $HandoverDir)
    return (Join-Path $HandoverDir 'session-handover.md')
}

function Write-SpecrewRollingHandoverContent {
    # Shared writer (F-174 iter-5 floor/body split): frontmatter FLOOR + the 6 Pillar-2 body sections
    # from $Sections (a missing/blank section -> the placeholder marker). Used by BOTH the hook
    # floor-writer (Write-SpecrewRollingHandover) and the agent body-author (Write-SpecrewHandoverContext).
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string] $Path,
        [Parameter(Mandatory)][string] $Source,
        [Parameter(Mandatory)][string] $FromHost,
        [Parameter(Mandatory)][string] $RecordedAt,
        [Parameter()][string] $FromCommit,
        [Parameter()][string] $ActiveFeature,
        [Parameter()][string] $ActiveBoundary,
        # F-174 iter-10 (T003): the AUTHORIZED-gate + workshop-phase frontmatter. HOOK-computed (the hook passes
        # them explicitly, even empty = clear); the agent body-author does NOT pass them -> they are PRESERVED
        # from the existing file (so authoring the body never strips this hook-derived state). The
        # $PSBoundParameters check distinguishes "preserve" (unbound) from "clear" (bound-but-empty).
        [Parameter()][AllowNull()][string] $LastAuthorizedBoundary,
        [Parameter()][AllowNull()][string] $LastVerdict,
        [Parameter()][AllowNull()][string] $WorkshopDone,
        [Parameter()][AllowNull()][string] $WorkshopRemaining,
        [Parameter()][System.Collections.IDictionary] $Sections = @{}
    )
    # T003 preserve: a caller that did not supply a gate/workshop field inherits the existing file's value.
    $prevFm = $null
    if (Test-Path -LiteralPath $Path) {
        $prevFm = ConvertFrom-SpecrewHandoverFile -Path $Path
        if ($null -ne $prevFm) {
            if (-not $PSBoundParameters.ContainsKey('LastAuthorizedBoundary')) { $LastAuthorizedBoundary = [string]$prevFm.last_authorized_boundary }
            if (-not $PSBoundParameters.ContainsKey('LastVerdict')) { $LastVerdict = [string]$prevFm.last_verdict }
            if (-not $PSBoundParameters.ContainsKey('WorkshopDone')) { $WorkshopDone = [string]$prevFm.workshop_done }
            if (-not $PSBoundParameters.ContainsKey('WorkshopRemaining')) { $WorkshopRemaining = [string]$prevFm.workshop_remaining }
        }
    }
    # F-174 iter-11 (T003, SC-015) CLOBBER GUARD, CENTRALIZED so BOTH callers (the hook floor-writer AND the agent
    # body-author Write-SpecrewHandoverContext) honor it. The captured-packet section (the THIRD ownership category)
    # is HOOK-captured verbatim; neither caller's own per-writer preserve touches it (it is excluded from both the
    # mechanical and agent-owned sets). So if THIS write does not supply a fresh captured packet, carry the existing
    # one forward UNCHANGED - but ONLY while it is authored AND still belongs to the CURRENT active_boundary. A
    # forward boundary change leaves it absent -> it falls to the placeholder (the prior boundary's packet is stale);
    # a later generic Stop / a placeholder refresh / the agent authoring its own sections all PRESERVE it. Mutates a
    # LOCAL copy, never the caller's dict.
    $writeSections = @{}
    foreach ($k in $Sections.Keys) { $writeSections[$k] = $Sections[$k] }
    if ($null -ne $prevFm -and $prevFm.sections -and $prevFm.sections.Count -gt 0 -and
        (([string]$prevFm.active_boundary) -eq ([string]$ActiveBoundary))) {
        foreach ($ct in (Get-SpecrewHandoverCapturedSections)) {
            $freshSupplied = $writeSections.Contains($ct) -and -not [string]::IsNullOrWhiteSpace([string]$writeSections[$ct])
            if ($freshSupplied) { continue }
            if ($prevFm.sections.Contains($ct) -and (Test-SpecrewHandoverSectionAuthored -Content ([string]$prevFm.sections[$ct]))) {
                $writeSections[$ct] = [string]$prevFm.sections[$ct]
            }
        }
    }
    # Frontmatter values are single-line key: value; collapse any newline so a value never breaks the block.
    $clean = { param($v) if ([string]::IsNullOrWhiteSpace([string]$v)) { '' } else { (([string]$v) -replace '\s+', ' ').Trim() } }
    $marker = Get-SpecrewHandoverPlaceholderMarker -Boundary $ActiveBoundary
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($l in @(
            '---', 'schema: v1', "source: $Source", "from_host: $FromHost", "recorded_at: $RecordedAt",
            "from_commit: $FromCommit", "active_feature: $ActiveFeature", "active_boundary: $ActiveBoundary")) { $out.Add($l) | Out-Null }
    # T003: emit the gate + workshop lines ONLY when present, so the frontmatter stays quiet outside the
    # intake window / on legacy contexts. active_boundary above is the WORKING position; these are distinct.
    if (-not [string]::IsNullOrWhiteSpace($LastAuthorizedBoundary)) { $out.Add("last_authorized_boundary: $(& $clean $LastAuthorizedBoundary)") | Out-Null }
    if (-not [string]::IsNullOrWhiteSpace($LastVerdict)) { $out.Add("last_verdict: $(& $clean $LastVerdict)") | Out-Null }
    if (-not [string]::IsNullOrWhiteSpace($WorkshopDone)) { $out.Add("workshop_done: $(& $clean $WorkshopDone)") | Out-Null }
    if (-not [string]::IsNullOrWhiteSpace($WorkshopRemaining)) { $out.Add("workshop_remaining: $(& $clean $WorkshopRemaining)") | Out-Null }
    foreach ($l in @('---', '', '# Session Handover (rolling)', '')) { $out.Add($l) | Out-Null }
    foreach ($title in (Get-SpecrewHandoverSectionOrder)) {
        $content = if ($writeSections.Contains($title) -and -not [string]::IsNullOrWhiteSpace([string]$writeSections[$title])) {
            [string]$writeSections[$title]
        }
        else { $marker }
        $out.Add("## $title") | Out-Null; $out.Add('') | Out-Null
        $out.Add($content) | Out-Null; $out.Add('') | Out-Null
    }
    # Crash-safe replace (F-174 T050, maintainer finding): a kill landing mid-write (or between an agent's
    # delete+recreate) must never lose the handover. Write the full content to a sidecar, then promote it
    # ATOMICALLY, keeping the previous version as session-handover.md.old ([IO.File]::Replace = Win32
    # ReplaceFile - swap + backup in one atomic call). A crash mid-write leaves the intact current file; a
    # crash between write and promote leaves current + a complete .new; after promote, .old is the backup the
    # reader falls back to. Fallback to plain Set-Content only if the atomic path fails (exotic FS).
    # M3 (iter-10): per-PROCESS sidecar so two hooks firing at once (e.g. PostToolUse + Stop) don't race on a
    # shared "$Path.new". The .old backup name stays fixed (best-effort backup).
    $newPath = "$Path.$PID.new"
    try {
        Set-Content -LiteralPath $newPath -Value ($out -join "`n") -Encoding UTF8
        if (Test-Path -LiteralPath $Path) {
            [System.IO.File]::Replace($newPath, $Path, "$Path.old")
        }
        else {
            Move-Item -LiteralPath $newPath -Destination $Path -Force
        }
    }
    catch {
        $primaryErr = $_
        try {
            # Exotic-FS fallback: plain in-place write (loses the .old backup but keeps the handover current).
            Set-Content -LiteralPath $Path -Value ($out -join "`n") -Encoding UTF8
            Remove-Item -LiteralPath $newPath -Force -ErrorAction SilentlyContinue
        }
        catch {
            # M3: a TOTAL write failure (atomic Replace AND the in-place fallback both failed - read-only /
            # locked / AV'd / network-locked file) must NOT be swallowed: the handover silently stops updating
            # and the next session inherits stale content with NO signal. Surface to stderr + the
            # handover-journal (best-effort), mirroring the hollow path, so a frozen handover is diagnosable.
            [Console]::Error.WriteLine(("[specrew-handover] WARN HANDOVER_WRITE_FAILED path='{0}' primary='{1}' fallback='{2}' - the handover did NOT update this stop." -f $Path, $primaryErr.Exception.Message, $_.Exception.Message))
            try {
                $jpath = Join-Path (Split-Path -Parent (Split-Path -Parent $Path)) 'runtime/handover-journal.jsonl'
                $jdir = Split-Path -Parent $jpath
                if ($jdir -and -not (Test-Path -LiteralPath $jdir)) { New-Item -ItemType Directory -Path $jdir -Force | Out-Null }
                $rec = [pscustomobject]@{ event = 'handover-write-failed'; recorded_at = $RecordedAt; path = $Path; primary_error = $primaryErr.Exception.Message; fallback_error = $_.Exception.Message }
                ($rec | ConvertTo-Json -Compress) | Add-Content -LiteralPath $jpath -Encoding UTF8
            }
            catch { $null = $_ }
            Remove-Item -LiteralPath $newPath -Force -ErrorAction SilentlyContinue
        }
    }
    return $Path
}

function Write-SpecrewRollingHandover {
    # The HOOK floor-writer (F-174 iter-5). Refreshes the frontmatter FLOOR on each material Stop and
    # PRESERVES the agent-authored body WHEN it exists FOR THE CURRENT boundary; otherwise writes the
    # placeholder body (so a boundary-cross without authoring yields a DETECTABLE hollow body, not stale
    # content). The agent authors the rich body via Write-SpecrewHandoverContext. ONE local, gitignored,
    # always-latest file, overwritten in place. Returns the path. (supersedes the iter-4 direct-write)
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string] $HandoverDir,
        [Parameter(Mandatory)][string] $Source,          # the host stop event: stop | agentStop | Stop
        [Parameter(Mandatory)][string] $FromHost,
        [Parameter(Mandatory)][string] $RecordedAt,       # ISO-8601 (caller-supplied; deterministic)
        [Parameter()][string] $FromCommit,
        [Parameter()][string] $ActiveFeature,
        [Parameter()][string] $ActiveBoundary,
        # F-174 iter-9 (hook-primary): the hook passes the freshly-computed MECHANICAL section content (the
        # git/fs session delta) here as title -> content. Mechanical sections are HOOK-OWNED and written
        # fresh every material stop; a missing/blank mechanical title falls to the placeholder marker (the
        # truly-empty / git-unavailable case). Interpretive sections stay AGENT-owned (preserved below).
        [Parameter()][System.Collections.IDictionary] $MechanicalSections = @{},
        # F-174 iter-10 (T003): the HOOK-computed gate + workshop frontmatter, passed through (bound, even
        # empty = authoritative clear) to the shared writer. The agent body-author does not set these.
        [Parameter()][AllowNull()][string] $LastAuthorizedBoundary,
        [Parameter()][AllowNull()][string] $LastVerdict,
        [Parameter()][AllowNull()][string] $WorkshopDone,
        [Parameter()][AllowNull()][string] $WorkshopRemaining,
        # F-174 iter-11 (T002, DF-3): the VERBATIM boundary packet the hook captured from the transcript this stop.
        # Passed ONLY when the caller (Update-SpecrewRollingHandover) judged it a FRESH, CURRENT packet (its marker
        # range brackets the active boundary). When supplied it OVERWRITES the captured section; when absent the
        # shared writer's centralized clobber guard PRESERVES the existing one (within its boundary). Blank = no
        # fresh packet this stop (the common case), not an authoritative clear.
        [Parameter()][AllowNull()][string] $CapturedPacket
    )
    if (-not (Test-Path -LiteralPath $HandoverDir)) { New-Item -ItemType Directory -Path $HandoverDir -Force | Out-Null }
    $path = Get-SpecrewRollingHandoverPath -HandoverDir $HandoverDir

    # F-174 iter-9 SECTION OWNERSHIP (supersedes the iter-5 all-or-nothing preserve). Merge the body by
    # ownership so it is NEVER hollow as long as the hook captured a delta, while an agent overlay survives:
    #   - MECHANICAL (What I just did / Why I'm stopping / Recommended next / Context): written FRESH from
    #     $MechanicalSections every stop - they describe "now", so the hook owns them.
    #   - INTERPRETIVE (Open questions / Working hypothesis): AGENT-owned - preserve the EXISTING content iff
    #     it is authored (non-placeholder) AND for the CURRENT boundary; else leave it to the placeholder
    #     marker. The hook never writes interpretive content, so non-placeholder == the agent authored it
    #     (the placeholder state IS the provenance; no schema field needed). A boundary change resets them.
    $bodySections = @{}
    foreach ($mt in (Get-SpecrewHandoverMechanicalSections)) {
        if ($MechanicalSections.Contains($mt) -and -not [string]::IsNullOrWhiteSpace([string]$MechanicalSections[$mt])) {
            $bodySections[$mt] = [string]$MechanicalSections[$mt]
        }
    }
    if ((Test-Path -LiteralPath $path) -or (Test-Path -LiteralPath "$path.old")) {
        # Same .old crash-fallback as the reader: keep an agent overlay even if the live file was lost mid-write.
        $existing = if (Test-Path -LiteralPath $path) { ConvertFrom-SpecrewHandoverFile -Path $path } else { $null }
        if ($null -eq $existing) { $existing = ConvertFrom-SpecrewHandoverFile -Path "$path.old" }
        if ($null -ne $existing -and $existing.sections -and $existing.sections.Count -gt 0 -and
            (([string]$existing.active_boundary) -eq ([string]$ActiveBoundary))) {
            foreach ($it in (Get-SpecrewHandoverAgentOwnedSections)) {
                if ($existing.sections.Contains($it) -and (Test-SpecrewHandoverSectionAuthored -Content ([string]$existing.sections[$it]))) {
                    $bodySections[$it] = [string]$existing.sections[$it]
                }
            }
        }
    }
    # F-174 iter-11 (T002): inject a FRESH captured packet (the caller already judged it current). It is the third
    # ownership category, so it goes STRAIGHT into the body (not via the mechanical/agent-owned merges above);
    # when absent, the shared writer PRESERVES the existing captured section (the centralized clobber guard).
    if (-not [string]::IsNullOrWhiteSpace($CapturedPacket)) {
        foreach ($ct in (Get-SpecrewHandoverCapturedSections)) { $bodySections[$ct] = [string]$CapturedPacket }
    }

    return (Write-SpecrewRollingHandoverContent -Path $path -Source $Source -FromHost $FromHost -RecordedAt $RecordedAt `
            -FromCommit $FromCommit -ActiveFeature $ActiveFeature -ActiveBoundary $ActiveBoundary -Sections $bodySections `
            -LastAuthorizedBoundary $LastAuthorizedBoundary -LastVerdict $LastVerdict `
            -WorkshopDone $WorkshopDone -WorkshopRemaining $WorkshopRemaining)
}

function Write-SpecrewHandoverContext {
    # The AGENT body-author (F-174 iter-5, failure-mode B). The agent persists its rich re-entry/boundary
    # packet AS the handover body, then renders the packet FROM the file - so what the human sees at the
    # boundary == what the next session inherits (the render==persist integrity property). Writes the
    # floor + the agent's rich sections via the shared writer. Returns the path.
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string] $HandoverDir,
        [Parameter(Mandatory)][string] $FromHost,
        [Parameter(Mandatory)][string] $RecordedAt,       # ISO-8601 (caller-supplied; deterministic)
        [Parameter()][string] $Source = 'agent',
        [Parameter()][string] $FromCommit,
        [Parameter()][string] $ActiveFeature,
        [Parameter()][string] $ActiveBoundary,
        [Parameter(Mandatory)][System.Collections.IDictionary] $Sections   # the agent's rich 6-section content
    )
    if (-not (Test-Path -LiteralPath $HandoverDir)) { New-Item -ItemType Directory -Path $HandoverDir -Force | Out-Null }
    $path = Get-SpecrewRollingHandoverPath -HandoverDir $HandoverDir
    # F-174 iter-10 (T002 fix F2): the agent body-author does NOT capture the HOOK-owned mechanical sections -
    # notably 'Recent conversation', which only the Stop/PostToolUse hook reads from the host transcript. Left
    # alone, the shared writer would placeholder any section the agent's packet omits, so authoring the
    # boundary packet ERASES the hook-captured conversation. Mirror Write-SpecrewRollingHandover's overlay
    # preserve in reverse: carry forward any AUTHORED hook-owned mechanical section the agent omitted. Scoped
    # to the mechanical complement + gated on authored (surgical, NOT a blanket preserve-on-missing -
    # interpretive sections the agent intentionally clears stay cleared).
    $merged = @{}
    foreach ($k in $Sections.Keys) { $merged[$k] = $Sections[$k] }
    if (Test-Path -LiteralPath $path) {
        $existing = ConvertFrom-SpecrewHandoverFile -Path $path
        if ($null -ne $existing -and $existing.sections -and $existing.sections.Count -gt 0) {
            # BOUNDARY GATING (Prop-145 P2 finding): a narrative mechanical the agent omits is ERA-scoped, so it
            # must NOT be resurrected from a PRIOR boundary (that would leak stale "What I just did" / "Context"
            # across a boundary change) - same boundary-gate the sibling hook writer applies to its preserve.
            # The TIME-scoped conversation tail is the exception: it carries across boundaries (cross-session
            # continuity is the point), so it is preserved regardless of the existing file's boundary.
            $sameBoundary = (([string]$existing.active_boundary) -eq ([string]$ActiveBoundary))
            $timeScoped = Get-SpecrewHandoverTimeScopedSections
            foreach ($mt in (Get-SpecrewHandoverMechanicalSections)) {
                $agentSupplied = $merged.Contains($mt) -and -not [string]::IsNullOrWhiteSpace([string]$merged[$mt])
                if ($agentSupplied) { continue }
                if (-not ($existing.sections.Contains($mt) -and (Test-SpecrewHandoverSectionAuthored -Content ([string]$existing.sections[$mt])))) { continue }
                if (($timeScoped -contains $mt) -or $sameBoundary) {
                    $merged[$mt] = [string]$existing.sections[$mt]
                }
            }
        }
    }
    return (Write-SpecrewRollingHandoverContent -Path $path -Source $Source -FromHost $FromHost -RecordedAt $RecordedAt `
            -FromCommit $FromCommit -ActiveFeature $ActiveFeature -ActiveBoundary $ActiveBoundary -Sections $merged)
}

function Get-SpecrewRollingHandover {
    # Read the single rolling handover (session-handover.md) with a `fresh` flag. Fail open.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string] $HandoverDir,
        [Parameter(Mandatory)][string] $NowUtc,
        [Parameter()][int] $FreshnessHours = 24
    )
    $path = Get-SpecrewRollingHandoverPath -HandoverDir $HandoverDir
    # Crash-recovery fallback (F-174 T050): if the live file is missing or unparseable (a kill landed inside
    # an agent's delete+recreate window, or mid-write), fall back to the .old backup the atomic writer keeps.
    # One version stale beats nothing - the resume rides it plus the in-flight disk scan.
    $parsed = $null
    if (Test-Path -LiteralPath $path) { $parsed = ConvertFrom-SpecrewHandoverFile -Path $path }
    # M3 (iter-10): treat a STRUCTURALLY-INVALID parse (a truncated/corrupt file whose frontmatter has no
    # recorded_at) the SAME as missing/unparseable and fall back to .old - previously only a fully-null parse
    # triggered the fallback, so a partially-written file was accepted as a valid (but broken) handover.
    $isValid = { param($p) ($null -ne $p) -and -not [string]::IsNullOrWhiteSpace([string]$p.recorded_at) }
    if (-not (& $isValid $parsed) -and (Test-Path -LiteralPath "$path.old")) {
        $oldParsed = ConvertFrom-SpecrewHandoverFile -Path "$path.old"
        if (& $isValid $oldParsed) { $parsed = $oldParsed }
    }
    if (-not (& $isValid $parsed)) { return $null }
    $fresh = $false
    try {
        $rec = [datetime]::Parse($parsed.recorded_at).ToUniversalTime()
        $now = [datetime]::Parse($NowUtc).ToUniversalTime()
        $age = ($now - $rec).TotalHours
        $fresh = ($age -ge 0 -and $age -le $FreshnessHours)
    }
    catch { $fresh = $false }
    $parsed | Add-Member -NotePropertyName fresh -NotePropertyValue $fresh -Force
    $parsed | Add-Member -NotePropertyName path -NotePropertyValue $path -Force
    return $parsed
}

function Get-SpecrewHandoverAgeText {
    # "12 min", "3 h", "2 days" - how long ago the previous session's notes were written. $null when unknown.
    param([AllowNull()][string]$RecordedAt, [Parameter(Mandatory)][string]$NowUtc)
    try {
        $minutes = ([DateTimeOffset]::Parse($NowUtc, [Globalization.CultureInfo]::InvariantCulture) - [DateTimeOffset]::Parse($RecordedAt, [Globalization.CultureInfo]::InvariantCulture)).TotalMinutes
    }
    catch { return $null }
    if ($minutes -lt 0) { return $null }
    if ($minutes -lt 60) { return ('{0} min' -f [int][Math]::Floor($minutes)) }
    if ($minutes -lt 48 * 60) { return ('{0} h' -f [int][Math]::Round($minutes / 60)) }
    return ('{0} days' -f [int][Math]::Round($minutes / 1440))
}

function Get-SpecrewIterationLedgerProgress {
    # Co-review round 4 (202, FR-019): progress of a later iteration, from its own ledger
    # (specs/<feature>/iterations/<NNN>/tasks-progress.yml), in ledger order. The first task that is not done - in
    # progress, blocked or pending - is the next one. $null when the ledger is absent or unreadable; never guessed.
    param([Parameter(Mandatory)][string]$ProjectRoot, [Parameter(Mandatory)][string]$FeatureRef, [Parameter(Mandatory)][int]$Iteration)
    $iterationsDir = Join-Path $ProjectRoot (Join-Path 'specs' (Join-Path $FeatureRef 'iterations'))
    $ledger = $null
    foreach ($name in @(('{0:000}' -f $Iteration), [string]$Iteration)) {
        $candidate = Join-Path (Join-Path $iterationsDir $name) 'tasks-progress.yml'
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { $ledger = $candidate; break }
    }
    if ($null -eq $ledger) { return $null }
    $tasks = New-Object System.Collections.Generic.List[object]
    $current = $null
    foreach ($line in [IO.File]::ReadAllLines($ledger, [Text.Encoding]::UTF8)) {
        $id = [regex]::Match($line, '^\s{2}(?<id>T\d{3,}):\s*$')
        if ($id.Success) { $current = [pscustomobject]@{ id = $id.Groups['id'].Value; title = ''; status = '' }; $tasks.Add($current) | Out-Null; continue }
        if ($null -eq $current) { continue }
        $field = [regex]::Match($line, '^\s{4}(?<k>title|status):\s*"?(?<v>.*?)"?\s*$')
        if ($field.Success) { $current.($field.Groups['k'].Value) = $field.Groups['v'].Value }
    }
    if ($tasks.Count -eq 0) { return $null }
    $done = @($tasks | Where-Object { $_.status -eq 'done' }).Count
    $open = @($tasks | Where-Object { $_.status -ne 'done' } | Select-Object -First 1)
    $next = $null
    if ($open.Count -gt 0) {
        $title = ([string]$open[0].title).Trim().TrimEnd('.')
        if ($title.Length -gt 70) { $title = $title.Substring(0, 70).TrimEnd() + '...' }
        $next = [pscustomobject]@{ id = [string]$open[0].id; title = $title }
    }
    return [pscustomobject]@{ done = $done; total = $tasks.Count; next = $next }
}

function Get-SpecrewTaskListProgress {
    # Task progress from the feature's task list (specs/<feature>/tasks.md) - read only, no tracking file written.
    # $null when there is no task list.
    #
    # Co-review round 4 (202, FR-019): the root task list is ITERATION 1's (task-progress.ps1 says the same, and that
    # later iterations must not derive status from it - it is often left unchecked). For iteration 2 or later the
    # progress comes from that iteration's own ledger, or is left out.
    #
    # Feature 207 T004 rework (round 1 finding-b94d248194b78dff): when the task-progress helpers are loaded - they are
    # in both callers of Get-SpecrewResumeFromDisk, the resume block (coordinator-resume.ps1) and the session-start hook
    # (specrew-bootstrap-provider.ps1), which load coordinator-resume.ps1 - the progress comes from the SAME in-memory
    # derivation as the resume's task summary (Get-TaskProgressResumeView), for every iteration. Since the summary stopped
    # writing the ledger (T004), reading the file here named a task the plan had dropped ("Starting now: T001") while the
    # summary named the right one. Nothing is loaded for it here; without the helpers, or with no iteration plan, the
    # reading below stands.
    param([Parameter(Mandatory)][string]$ProjectRoot, [AllowNull()][string]$FeatureRef, [AllowNull()][string]$IterationNumber)
    if ([string]::IsNullOrWhiteSpace($FeatureRef)) { return $null }
    if (-not [string]::IsNullOrWhiteSpace($IterationNumber) -and (Get-Command -Name 'Get-TaskProgressResumeView' -ErrorAction SilentlyContinue)) {
        $view = $null
        try { $view = Get-TaskProgressResumeView -ProjectRoot $ProjectRoot -FeatureRef $FeatureRef -IterationNumber $IterationNumber.Trim() } catch { $view = $null }
        if ($null -ne $view) {
            if ($null -ne $view.next) {
                $title = ([string]$view.next.title).Trim().TrimEnd('.')
                if ($title.Length -gt 70) { $title = $title.Substring(0, 70).TrimEnd() + '...' }
                $view = [pscustomobject]@{ done = $view.done; total = $view.total; next = [pscustomobject]@{ id = [string]$view.next.id; title = $title } }
            }
            return $view
        }
    }
    # The fallback reading. No caller of Get-SpecrewResumeFromDisk lacks task-progress.ps1 today: both load it through
    # coordinator-resume.ps1 (task-progress-read-only case 11 runs the session-start provider, both copies, and proves
    # the derivation is reached). It is reached when the iteration has no plan.md (the view is $null: iteration 001
    # before its plan exists, where tasks.md is the list), or when this file is loaded on its own without the helpers.
    $iteration = 0
    if (-not [string]::IsNullOrWhiteSpace($IterationNumber) -and [int]::TryParse($IterationNumber.Trim(), [ref]$iteration) -and $iteration -ge 2) {
        return (Get-SpecrewIterationLedgerProgress -ProjectRoot $ProjectRoot -FeatureRef $FeatureRef -Iteration $iteration)
    }
    $path = Join-Path $ProjectRoot (Join-Path 'specs' (Join-Path $FeatureRef 'tasks.md'))
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $null }
    $done = 0; $total = 0; $next = $null
    foreach ($line in [IO.File]::ReadAllLines($path, [Text.Encoding]::UTF8)) {
        $m = [regex]::Match($line, '^\s*-\s+\[(?<mark>[ xX])\]\s+(?<id>T\d{3,})\b(?<rest>.*)$')
        if (-not $m.Success) { continue }
        $total++
        if ($m.Groups['mark'].Value -ne ' ') { $done++; continue }
        if ($null -eq $next) {
            $rest = $m.Groups['rest'].Value
            $bold = [regex]::Match($rest, '\*\*(?<t>[^*]+)\*\*')
            $title = if ($bold.Success) { $bold.Groups['t'].Value } else { ($rest -replace '\[[^\]]*\]', '') }
            $title = $title.Trim().TrimEnd('.')
            if ($title.Length -gt 70) { $title = $title.Substring(0, 70).TrimEnd() + '...' }
            $next = [pscustomobject]@{ id = $m.Groups['id'].Value; title = $title }
        }
    }
    if ($total -eq 0) { return $null }
    return [pscustomobject]@{ done = $done; total = $total; next = $next }
}

function Get-SpecrewResumeFromDisk {
    # Feature 202 T012 (FR-019; B4F-089): where a resumed session stands, read from DISK ONLY - the pending decision
    # (the ledger), the commits since the previous session's notes (from_commit..HEAD), and task progress - and the
    # standing of those notes. The notes are context, never the position: B4F-089's two resumes repeated a narrative
    # ("at iteration-closeout ... starting now: validating and committing") while the disk held the closeout commit,
    # the next iteration's plan and the plan decision pending.
    #
    # The notes are STALE - flagged, and not repeated - when they were written at another boundary than the disk's
    # (a sync moves the session's boundary to its target, so current notes carry the disk's boundary), when the ledger
    # recorded a decision after them, or when they name another feature. Fail-soft: any part that cannot be read is
    # left out, never guessed.
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [AllowNull()][string]$FeatureRef,
        [AllowNull()]$Handover,
        [Parameter(Mandatory)][string]$NowUtc,
        # The caller's session boundary, when it holds one (a launch writes its contract before start-context.json does).
        [AllowNull()][string]$WorkingBoundary
    )
    $ctx = $null
    try { $ctx = Get-Content -LiteralPath (Join-Path $ProjectRoot '.specrew/start-context.json') -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop } catch { $ctx = $null }
    $prop = { param($o, [string]$n) if ($null -ne $o -and $o -is [pscustomobject] -and $o.PSObject.Properties[$n]) { $o.$n } else { $null } }
    $enforcement = & $prop $ctx 'boundary_enforcement'
    $session = & $prop $ctx 'session_state'
    $lastAuthorized = [string](& $prop $enforcement 'last_authorized_boundary')
    if ([string]::IsNullOrWhiteSpace($FeatureRef)) { $FeatureRef = [string](& $prop $session 'feature_ref') }

    $pending = $null
    if (Get-Command Get-SpecrewPendingVerdictState -ErrorAction SilentlyContinue) {
        try { $pending = Get-SpecrewPendingVerdictState -ProjectRoot $ProjectRoot } catch { $pending = $null }
    }
    $hasPending = ($null -ne $pending -and [bool]$pending.HasPendingVerdict -and -not [string]::IsNullOrWhiteSpace([string]$pending.PendingToMarkerBoundary))
    $featureText = if ([string]::IsNullOrWhiteSpace($FeatureRef)) { 'the current feature' } else { "feature $FeatureRef" }
    $diskBoundary = $null
    if ($hasPending) {
        $from = [string]$pending.PendingFromMarkerBoundary; $to = [string]$pending.PendingToMarkerBoundary
        $diskBoundary = $to
        $where = ("Where we are, read from disk: {0} is waiting for the human's decision on '{1}' (from '{2}')." -f $featureText, $to, $from)
        $starting = ("Starting now: show the human the '{0} -> {1}' decision again and wait for their typed reply." -f $from, $to)
    }
    else {
        $diskBoundary = $WorkingBoundary
        if ([string]::IsNullOrWhiteSpace($diskBoundary)) { $diskBoundary = [string](& $prop $session 'boundary_type') }
        if ([string]::IsNullOrWhiteSpace($diskBoundary)) { $diskBoundary = $lastAuthorized }
        # Nothing pending: the boundary the disk is at (the session's, which the ledger's last approval equals once one
        # is recorded). Not "no step approved yet" - a launch writes its contract a moment before it records the ledger.
        $where = if ([string]::IsNullOrWhiteSpace($diskBoundary)) { ("Where we are, read from disk: {0}; no decision is waiting." -f $featureText) }
                 else { ("Where we are, read from disk: {0} is at '{1}'; no decision is waiting." -f $featureText, $diskBoundary) }
        $starting = $null
    }

    $progress = $null
    $iterationNumber = [string](& $prop $session 'iteration_number')
    try { $progress = Get-SpecrewTaskListProgress -ProjectRoot $ProjectRoot -FeatureRef $FeatureRef -IterationNumber $iterationNumber } catch { $progress = $null }
    $progressLine = if ($null -ne $progress) { ("Tasks: {0} of {1} done{2}." -f $progress.done, $progress.total, $(if ($null -ne $progress.next) { ("; next {0} {1}" -f $progress.next.id, $progress.next.title) } else { '' })) } else { $null }
    if ($null -eq $starting) {
        $starting = if ($null -ne $progress -and $null -ne $progress.next) { ("Starting now: {0} {1}, the next open task." -f $progress.next.id, $progress.next.title) }
                    else { 'Starting now: the next lifecycle step from the position above.' }
    }

    $commitsLine = $null; $age = $null; $reasons = New-Object System.Collections.Generic.List[string]
    if ($null -ne $Handover) {
        $age = Get-SpecrewHandoverAgeText -RecordedAt ([string]$Handover.recorded_at) -NowUtc $NowUtc
        $fromCommit = [string](& $prop $Handover 'from_commit')
        if (-not [string]::IsNullOrWhiteSpace($fromCommit)) {
            try {
                $log = @(& git -C $ProjectRoot log --format=%s ("{0}..HEAD" -f $fromCommit) 2>$null | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
                if ($LASTEXITCODE -eq 0 -and $log.Count -gt 0) {
                    $commitsLine = ("{0} commit{1} since the previous session's notes (newest: {2})." -f $log.Count, $(if ($log.Count -eq 1) { '' } else { 's' }), $log[0])
                }
            }
            catch { $commitsLine = $null }
        }
        $notesFeature = [string](& $prop $Handover 'active_feature')
        if (-not [string]::IsNullOrWhiteSpace($notesFeature) -and -not [string]::IsNullOrWhiteSpace($FeatureRef) -and $notesFeature -ne $FeatureRef) {
            $reasons.Add(("they are about feature {0}, not {1}" -f $notesFeature, $FeatureRef)) | Out-Null
        }
        $notesBoundary = [string](& $prop $Handover 'active_boundary')
        $canon = { param($b) if ([string]::IsNullOrWhiteSpace([string]$b)) { '' } elseif (Get-Command Normalize-SpecrewCanonicalBoundaryType -ErrorAction SilentlyContinue) { [string](Normalize-SpecrewCanonicalBoundaryType -Boundary $b) } else { ([string]$b).ToLowerInvariant() } }
        if (-not [string]::IsNullOrWhiteSpace($notesBoundary) -and -not [string]::IsNullOrWhiteSpace($diskBoundary) -and (& $canon $notesBoundary) -ne (& $canon $diskBoundary)) {
            $reasons.Add(("they were written at '{0}', and the disk is at '{1}'" -f $notesBoundary, $diskBoundary)) | Out-Null
        }
        try {
            $notesAt = [DateTimeOffset]::Parse([string]$Handover.recorded_at, [Globalization.CultureInfo]::InvariantCulture)
            $latestDecision = $null
            foreach ($entry in @(& $prop $enforcement 'verdict_history')) {
                $at = & $prop $entry 'recorded_at'
                if ($null -eq $at) { continue }
                try { $t = [DateTimeOffset]$at } catch { continue }
                if ($null -eq $latestDecision -or $t -gt $latestDecision) { $latestDecision = $t }
            }
            if ($null -ne $latestDecision -and $latestDecision -gt $notesAt) { $reasons.Add('a decision was recorded after them') | Out-Null }
        }
        catch { $null = $_ }
    }
    return [pscustomobject]@{
        where_line     = $where
        commits_line   = $commitsLine
        progress_line  = $progressLine
        starting_line  = $starting
        notes_age      = $age
        notes_stale    = ($reasons.Count -gt 0)
        notes_reasons  = $reasons.ToArray()
    }
}

function Format-SpecrewResumeNotesFlag {
    # The one line a stale set of notes gets instead of being repeated (FR-019).
    param([Parameter(Mandatory)]$Resume, [string]$Pointer = 'file:///.specrew/handover/session-handover.md')
    $ageText = if ([string]::IsNullOrWhiteSpace([string]$Resume.notes_age)) { '' } else { (", recorded {0} ago," -f $Resume.notes_age) }
    return ("[!] The previous session's notes{0} are older than the disk: {1}. They are not repeated here; the where-we-are lines are the position. The notes stay at {2}." -f $ageText, (@($Resume.notes_reasons) -join '; '), $Pointer)
}

function Get-SpecrewRuntimeHostFromEnv {
    # F-174 iter-10 (T004): best-effort detection of which AI host is running THIS process, from its env
    # signals. The design-workshop refresh runs the handover provider WITHOUT --host-kind (it is invoked by
    # the agent, not the per-host hook dispatcher) and, in the pre-specify window, the anchor has no committed
    # host either - so from_host fell back to the literal 'host' sentinel (dogfood 2026-06-12). Detecting the
    # LIVE host here is correct-by-construction across the shared .agents skill root (codex vs antigravity
    # resolve by their DISTINCT session vars, which per-host skill baking could not), never stale (live env,
    # not a stored marker), and degrades to $null -> the honest 'host' when nothing matches (never a deceptive
    # value). Mirrors the per-host signal sets in hosts/<kind>/handlers.ps1 (Get-<Kind>Signals) - keep in sync;
    # the credential-only vars (CODEX_API_KEY etc., often globally set) are deliberately excluded to avoid a
    # false match in a different host's session. Returns the host kind or $null.
    [CmdletBinding()]
    [OutputType([string])]
    param()
    $signals = [ordered]@{
        codex       = @('CODEX_SESSION_ID', 'OPENAI_CODEX_CLI')
        claude      = @('CLAUDECODE', 'CLAUDE_CODE_SESSION_ID', 'CLAUDE_PROJECT_DIR')
        copilot     = @('COPILOT_AGENT_SESSION_ID', 'COPILOT_CLI', 'COPILOT_CLI_BINARY_VERSION')
        cursor      = @('CURSOR_AGENT', 'CURSOR_TRACE_ID')
        antigravity = @('ANTIGRAVITY_SESSION_ID')
    }
    foreach ($kind in $signals.Keys) {
        foreach ($var in $signals[$kind]) {
            if (-not [string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($var))) { return $kind }
        }
    }
    return $null
}

function Sync-SpecrewPendingVerdictArtifactAfterAuthorization {
    # Boundary sync writes the pending-verdict stop artifact before asking the human. The hook-owned verdict
    # capture advances authorization after the human replies, so it must also retire or refresh that artifact.
    # Otherwise a later resume can see a stale "awaiting verdict" file even though verdict_history already moved.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string] $ProjectRoot,
        [Parameter()][string] $NowUtc = ((Get-Date).ToUniversalTime().ToString('o'))
    )

    if (-not (Get-Command Get-SpecrewPendingVerdictState -ErrorAction SilentlyContinue)) { return }

    try {
        $root = [System.IO.Path]::GetFullPath($ProjectRoot)
        $artifactPath = Join-Path $root '.specrew\runtime\pending-verdict-stop.md'
        $pending = Get-SpecrewPendingVerdictState -ProjectRoot $root

        if ($null -eq $pending -or -not [bool]$pending.HasPendingVerdict) {
            if (Test-Path -LiteralPath $artifactPath -PathType Leaf) {
                Remove-Item -LiteralPath $artifactPath -Force -ErrorAction Stop
            }
            return
        }

        # FR-024 (iteration 002, T015): the SAME guard the sync-side writer has carried since FR-068
        # (sync-boundary-state.ps1, 'the stage owes evidence it has not produced'). This writer runs
        # immediately after a capture and re-mints the artifact for the NEXT crossing; without the guard it
        # hands over an approval phrase and a verdict marker for a stage that has produced nothing, which is
        # exactly what the sync refuses to write. The asymmetry was the defect: suppressing the demand in the
        # provider while still supplying the marker through this file is a partial correction under a
        # complete-sounding claim. A POSITIVE evidence-absent reading withholds; unverifiable does not.
        $stageEvidenceAbsentForArtifact = ($pending.PSObject.Properties.Name -contains 'StageEvidenceAbsent') -and [bool]$pending.StageEvidenceAbsent -and
            -not (($pending.PSObject.Properties.Name -contains 'StageEvidenceUnverifiable') -and [bool]$pending.StageEvidenceUnverifiable)
        if ($stageEvidenceAbsentForArtifact) {
            if (Test-Path -LiteralPath $artifactPath -PathType Leaf) {
                Remove-Item -LiteralPath $artifactPath -Force -ErrorAction Stop
            }
            try {
                $whJournal = Join-Path $ProjectRoot '.specrew/runtime/handover-journal.jsonl'
                $whDir = Split-Path -Parent $whJournal
                if ($whDir -and -not (Test-Path -LiteralPath $whDir)) { New-Item -ItemType Directory -Path $whDir -Force | Out-Null }
                (([pscustomobject]@{ event = 'pending-verdict-artifact-withheld-stage-evidence-absent'; recorded_at = $NowUtc; to = [string]$pending.PendingToMarkerBoundary; missing = @($pending.StageEvidenceMissing) }) | ConvertTo-Json -Compress) | Add-Content -LiteralPath $whJournal -Encoding UTF8
            }
            catch { $null = $_ }
            return
        }

        $fromMarkerBoundary = [string]$pending.PendingFromMarkerBoundary
        $toMarkerBoundary = [string]$pending.PendingToMarkerBoundary
        if ([string]::IsNullOrWhiteSpace($fromMarkerBoundary) -or [string]::IsNullOrWhiteSpace($toMarkerBoundary)) {
            if (Test-Path -LiteralPath $artifactPath -PathType Leaf) {
                Remove-Item -LiteralPath $artifactPath -Force -ErrorAction Stop
            }
            return
        }

        $contextPath = Join-Path $root '.specrew\start-context.json'
        $featureRef = '(none)'
        $boundaryCommit = if ([string]::IsNullOrWhiteSpace([string]$pending.BoundaryCommitHash)) { '(none)' } else { [string]$pending.BoundaryCommitHash }
        $crossingId = if ([string]::IsNullOrWhiteSpace([string]$pending.CrossingId)) { '(legacy-unscoped)' } else { [string]$pending.CrossingId }
        $artifactStateKind = if ([string]::IsNullOrWhiteSpace([string]$pending.ArtifactStateKind)) { '(none)' } else { [string]$pending.ArtifactStateKind }
        $artifactStateId = if ([string]::IsNullOrWhiteSpace([string]$pending.ArtifactStateId)) { '(none)' } else { [string]$pending.ArtifactStateId }
        $workingBoundary = [string]$pending.WorkingBoundary
        if (Test-Path -LiteralPath $contextPath -PathType Leaf) {
            try {
                $ctx = Get-Content -LiteralPath $contextPath -Raw -Encoding UTF8 | ConvertFrom-Json
                $ss = $ctx.PSObject.Properties['session_state'].Value
                if ($ss) {
                    $featureValue = $ss.PSObject.Properties['feature_ref'].Value
                    if (-not [string]::IsNullOrWhiteSpace([string]$featureValue)) { $featureRef = [string]$featureValue }
                }
                # working boundary via the CANONICAL v1/v2-tolerant reader (was session_state.boundary_type only,
                # which read $null on a v2 start-context). $pending.WorkingBoundary still takes precedence above.
                if ([string]::IsNullOrWhiteSpace($workingBoundary)) {
                    $bv = Get-SpecrewStartContextBoundary -StartContext $ctx
                    if (-not [string]::IsNullOrWhiteSpace([string]$bv)) { $workingBoundary = [string]$bv }
                }
            }
            catch { $null = $_ }
        }
        if ([string]::IsNullOrWhiteSpace($workingBoundary)) { $workingBoundary = '(none)' }

        $boundary = ('{0} -> {1}' -f $fromMarkerBoundary, $toMarkerBoundary)
        $approvalPhrase = ('approved for {0}' -f $toMarkerBoundary)
        # FR-024 (T014): the marker carries the crossing identity when the pending state has one.
        $marker = if ([string]::IsNullOrWhiteSpace([string]$pending.CrossingId)) { ('<!-- SPECREW-VERDICT-BOUNDARY: {0} -->' -f $boundary) } else { ('<!-- SPECREW-VERDICT-BOUNDARY: {0} @ {1} -->' -f $boundary, [string]$pending.CrossingId) }
        $lastAuthorized = if ([string]::IsNullOrWhiteSpace([string]$pending.LastAuthorizedBoundary)) { '(none recorded yet)' } else { [string]$pending.LastAuthorizedBoundary }

        $lines = @(
            '# Specrew Pending Verdict Stop',
            '',
            'STOP NOW for human verdict. Render the full six-section boundary re-entry packet, using the exact values below. Do not infer the marker from the phase you are about to enter.',
            '',
            ('Boundary to ask for: {0}' -f $boundary),
            ('Human approval phrase: {0}' -f $approvalPhrase),
            ('Approval choice: {0}' -f $approvalPhrase),
            'Numeric labels are non-authoritative; reply with the full human approval phrase.',
            'Marker last line exactly:',
            $marker,
            '',
            ('Working boundary: {0}' -f $workingBoundary),
            ('Last authorized boundary: {0}' -f $lastAuthorized),
            ('Feature: {0}' -f $featureRef),
            ('Crossing ID: {0}' -f $crossingId),
            ('Boundary commit hash: {0}' -f $boundaryCommit),
            ('Artifact state: {0} {1}' -f $artifactStateKind, $artifactStateId),
            ('Multi-boundary gap: {0}' -f ([bool]$pending.IsMultiBoundaryGap).ToString().ToLowerInvariant()),
            ('Recorded at: {0}' -f $NowUtc),
            '',
            'After rendering the packet, stop. Do not record authorization yourself; the Stop/UserPromptSubmit verdict capture writes authorization only after the human replies.'
        )

        $artifactDir = Split-Path -Parent $artifactPath
        if ($artifactDir -and -not (Test-Path -LiteralPath $artifactDir -PathType Container)) {
            New-Item -ItemType Directory -Path $artifactDir -Force | Out-Null
        }
        [System.IO.File]::WriteAllText($artifactPath, (($lines -join [Environment]::NewLine) + [Environment]::NewLine), [System.Text.UTF8Encoding]::new($false))
    }
    catch {
        [Console]::Error.WriteLine("[specrew-handover] WARN PENDING_VERDICT_ARTIFACT_REFRESH_FAILED $($_.Exception.Message)")
    }
}

function Get-SpecrewVerdictCaptureDisclosure {
    # FR-010 (iteration 002, T024; DRIFT-199-I002-004, -008): when a crossing is pending and the human's
    # turn CARRIES the approval phrase but the classifier did not accept it, say so - at PROMPT-ENTRY,
    # where the phrase first appears, not in a recap two retries later.
    #
    # Measured twice on 2026-08-29, both the maintainer's own text, both costing a retry: a leading
    # terminal quote bar, and four paragraphs of prose before the phrase. In both the leading text, not the
    # phrase, decided the classification, and nothing said so until the agent happened to check.
    #
    # DELIBERATELY NARROW: it fires only when the exact phrase for the PENDING crossing is present in the
    # text and the classifier still refused. Ordinary conversation - including a turn that merely mentions a
    # boundary - produces nothing. The recognizer is untouched; this only makes its silence audible.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [AllowNull()][string]$HumanText,
        [AllowNull()][string]$NowUtc,
        [AllowNull()][string]$Source,
        # Feature 203 T005 (FR-019): the capture's refusal of a verdict whose packet has left the tail, when it made one.
        [AllowNull()][string]$CaptureReason,
        # Feature 203 T007 (FR-002): the refusal's own sentence, for a reason that carries one.
        [AllowNull()][string]$CaptureDetail,
        # B5F-044 (maintainer ruling 2026-11-11): the host, so a phrase inside a paste it marks is said to be inside it.
        [AllowNull()][string]$HostKind
    )
    if ([string]::IsNullOrWhiteSpace($HumanText)) { return $null }
    # 203 T004 (co-review round 11, finding 3): AN ACT OF ANOTHER FAMILY IS NOT A BOUNDARY VERDICT. `approved for review
    # round` was captured as a round approval, and this line then told the human nothing was recorded and to send
    # `approved for review` (twice on 2026-11-05, at 21:53 and 23:40 local): the boundary token reads 'review' in it. The
    # authority table recognizes the round approval, the reset, the pause decisions and the rest; their own writers and the
    # not-recorded report speak for them.
    if (Get-Command Get-SpecrewTypedAuthorityShape -ErrorAction SilentlyContinue) {
        $otherFamily = $null
        try { $otherFamily = Get-SpecrewTypedAuthorityShape -Text ([string]$HumanText).Trim() } catch { $otherFamily = $null }
        if ($null -ne $otherFamily) { return $null }
    }
    if (-not (Get-Command Get-SpecrewPendingVerdictState -ErrorAction SilentlyContinue)) { return $null }
    if (-not (Get-Command Test-SpecrewHumanVerdictToken -ErrorAction SilentlyContinue)) { return $null }
    $pending = $null
    try { $pending = Get-SpecrewPendingVerdictState -ProjectRoot $ProjectRoot } catch { return $null }
    if ($null -eq $pending) { return $null }
    $text = [string]$HumanText
    # Feature 203 T007 (FR-002): the verdict was refused for its review budget. The refusal is complete as written (what was
    # not recorded, the ceiling and where it is set, the way on), so it is said as it stands, before any reading of what is
    # pending: the verdict matched its crossing and was refused for the budget alone.
    if ([string]$CaptureReason -ceq 'review-budget-refused' -and -not [string]::IsNullOrWhiteSpace($CaptureDetail)) {
        Write-SpecrewVerdictDisclosureJournal -ProjectRoot $ProjectRoot -Action 'review-budget-refused' -From ([string]$pending.LastAuthorizedBoundary) -To 'before-implement' -LeadingText '' -NowUtc $NowUtc -Source $Source
        return [string]$CaptureDetail
    }
    # Feature 207 E84a P1: an order refusal is complete as written (what was not recorded, why, the way on). E103: so is the
    # refusal of an approval given to a message that named one boundary and was prepared for another.
    if ([string]$CaptureReason -cin @('verdict-typed-before-crossing', 'verdict-crossing-time-unknown', 'boundary-line-contradicts-marker') -and -not [string]::IsNullOrWhiteSpace($CaptureDetail)) {
        Write-SpecrewVerdictDisclosureJournal -ProjectRoot $ProjectRoot -Action ([string]$CaptureReason) -From ([string]$pending.PendingFromMarkerBoundary) -To ([string]$pending.PendingToMarkerBoundary) -LeadingText '' -NowUtc $NowUtc -Source $Source
        return [string]$CaptureDetail
    }
    # Feature 203 T006 (DRIFT-039 item a): A BOUNDARY ALREADY APPROVED IS SAID TO BE APPROVED. `approved for tasks` typed after
    # tasks was authorized was told that no crossing was pending and to send the phrase again when the crossing is presented,
    # a crossing that will never come back.
    $canonicalOf = { param([string]$b) $v = ([string]$b).Trim().ToLowerInvariant(); if (Get-Command Normalize-SpecrewCanonicalBoundaryType -ErrorAction SilentlyContinue) { try { $v = [string](Normalize-SpecrewCanonicalBoundaryType -Boundary $v) } catch { $null = $_ } }; $v }
    # The last authorized boundary only: an older one may be crossed again in a later iteration.
    $approvedBoundaries = @(& $canonicalOf ([string]$pending.LastAuthorizedBoundary))
    $approvedBoundaries = @($approvedBoundaries | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    $alreadyApproved = {
        param([string]$Named)
        if (@($approvedBoundaries) -cnotcontains (& $canonicalOf $Named)) { return $null }
        $next = if ([bool]$pending.HasPendingVerdict -and -not [string]::IsNullOrWhiteSpace([string]$pending.PendingToMarkerBoundary)) { (" The crossing waiting now is '{0} -> {1}'; to authorize it, send: approved for {1}" -f [string]$pending.PendingFromMarkerBoundary, [string]$pending.PendingToMarkerBoundary) } else { ' Nothing is waiting for your approval now.' }
        Write-SpecrewVerdictDisclosureJournal -ProjectRoot $ProjectRoot -Action 'already-approved' -From ([string]$pending.LastAuthorizedBoundary) -To $Named -LeadingText '' -NowUtc $NowUtc -Source $Source
        return ("Specrew: '{0}' is already approved, so nothing was recorded from this reply and nothing more is needed from you for it.{1}" -f $Named, $next)
    }
    # B4F-043, THIRD CONSUMER INSTANCE (PRED-BETA4-026): a verdict-shaped reply with NO crossing pending, or
    # naming a boundary OTHER than the pending crossing's, used to vanish here - `return $null` on both. The
    # audible standard one file over (the partial-signoff override: "a phrase that matched and was then
    # rejected is a human trying to authorize something, and their attempt must never vanish") applies to
    # the boundary family exactly as it reads. One line back: what is pending, or that nothing is.
    if (-not [bool]$pending.HasPendingVerdict) {
        $shape = $null
        try { $shape = Test-SpecrewHumanVerdictToken -Text $text } catch { $shape = $null }
        if ($null -eq $shape -or -not [bool]$shape.IsApproval) { return $null }
        $named = @($shape.NamedBoundaries | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
        if ($named.Count -eq 0) { return $null }
        $approvedLine = & $alreadyApproved ([string]$named[0])
        if (-not [string]::IsNullOrWhiteSpace([string]$approvedLine)) { return $approvedLine }
        $lastAuth = [string]$pending.LastAuthorizedBoundary
        $lastAuthText = if ([string]::IsNullOrWhiteSpace($lastAuth)) { 'no boundary has been authorized yet' } else { ("the last authorized boundary is '{0}'" -f $lastAuth) }
        $message = ("Specrew: your reply reads as a verdict for '{0}', but NO crossing is pending right now, so nothing was recorded - {1}, and the crossing to '{0}' has not been reached (it is recorded when the crew runs that boundary's sync and presents the packet). Nothing you wrote is lost and no approval was changed. When the '{0}' crossing is presented, send the phrase again: approved for {0}" -f [string]$named[0], $lastAuthText)
        Write-SpecrewVerdictDisclosureJournal -ProjectRoot $ProjectRoot -Action 'no-pending-crossing' -From $lastAuth -To ([string]$named[0]) -LeadingText '' -NowUtc $NowUtc -Source $Source
        return $message
    }
    $to = [string]$pending.PendingToMarkerBoundary
    $from = [string]$pending.PendingFromMarkerBoundary
    if ([string]::IsNullOrWhiteSpace($to)) { return $null }
    $phrase = ('approved for {0}' -f $to)
    # Feature 203 T005 (FR-019): the verdict's packet has left the tail, and the reply could not pair without it.
    $outOfTailBecause = switch ([string]$CaptureReason) {
        'no-named-target' { 'its packet is no longer in view and the reply does not name the boundary'; break }
        'packet-not-shown' { 'this session has no record of showing you that decision''s packet'; break }
        'reviewed-artifacts-changed' { 'the files its packet linked have changed since it was shown'; break }
        default { $null }
    }
    if (-not [string]::IsNullOrWhiteSpace([string]$outOfTailBecause)) {
        Write-SpecrewVerdictDisclosureJournal -ProjectRoot $ProjectRoot -Action ([string]$CaptureReason) -From $from -To $to -LeadingText '' -NowUtc $NowUtc -Source $Source
        $nextStep = if ([string]$CaptureReason -ceq 'no-named-target') { ('To authorize this crossing, send: {0}' -f $phrase) } else { ('The packet will be shown again. To authorize this crossing after reading it, send: {0}' -f $phrase) }
        return ("Specrew: your reply was received but NOT recorded as a verdict for '{0} -> {1}', because {2}. Nothing you wrote is lost and no approval was changed. {3}" -f $from, $to, $outOfTailBecause, $nextStep)
    }
    $idx = $text.IndexOf($phrase, [StringComparison]::OrdinalIgnoreCase)
    if ($idx -lt 0) {
        # The pending crossing's phrase is absent. If the reply is still a verdict naming SOME boundary, it
        # is a verdict for the wrong crossing - said, not swallowed.
        $shape = $null
        try { $shape = Test-SpecrewHumanVerdictToken -Text $text } catch { $shape = $null }
        if ($null -eq $shape -or -not [bool]$shape.IsApproval) { return $null }
        # Feature 203 T005 (FR-020): `review` is `review-signoff` by another name, not a verdict for another crossing.
        $named = @($shape.NamedBoundaries | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) -and -not (Test-SpecrewVerdictNamesBoundary -Named @([string]$_) -Boundary @($to)) })
        if ($named.Count -eq 0) { return $null }
        $approvedLine = & $alreadyApproved ([string]$named[0])
        if (-not [string]::IsNullOrWhiteSpace([string]$approvedLine)) { return $approvedLine }
        $message = ("Specrew: your reply reads as a verdict for '{0}', but the crossing pending right now is '{1} -> {2}', so nothing was recorded. Nothing you wrote is lost and no approval was changed. To authorize the pending crossing, send: {3}" -f [string]$named[0], $from, $to, $phrase)
        Write-SpecrewVerdictDisclosureJournal -ProjectRoot $ProjectRoot -Action 'other-boundary-named' -From $from -To $to -LeadingText ([string]$named[0]) -NowUtc $NowUtc -Source $Source
        return $message
    }
    # Feature 203 iteration 002 ("Fix codex", 2026-11-26): the reply is this crossing's approval, and the capture found the
    # turn it read resolved to an approval already on record, so nothing was written. Said here, in the turn, instead of the
    # "captured" line the hook used to print on the writer's silence. Measured on Codex: the turn end of this reply records
    # the waiting approval once, so a later send of the phrase is answered "already approved".
    if ([string]$CaptureReason -ceq 'verdict-not-recorded') {
        Write-SpecrewVerdictDisclosureJournal -ProjectRoot $ProjectRoot -Action 'verdict-not-recorded' -From $from -To $to -LeadingText '' -NowUtc $NowUtc -Source $Source
        return ("Specrew: your reply was received but NOT recorded as a verdict for '{0} -> {1}', because it was matched to an approval already on record from an earlier decision. Nothing you wrote is lost and no approval was changed. To authorize this crossing, send: {2}" -f $from, $to, $phrase)
    }
    # B5F-044 (maintainer ruling 2026-11-11): AN APPROVAL INSIDE A PASTE IS SAID TO BE INSIDE THE PASTE. Read on the raw
    # message, the sentence below quoted the paste tag as "what comes before the phrase" and told the human to put the
    # phrase first, which leaves it inside the paste. On a host that marks pastes, when the phrase is in a paste and not in
    # the human's own text, the sentence says so. Message text only: the capture has already refused, and what it
    # accepts or refuses is unchanged.
    if (-not [string]::IsNullOrWhiteSpace($HostKind) -and (Get-Command Test-SpecrewHostMarksPastes -ErrorAction SilentlyContinue) -and
        (Get-Command Remove-SpecrewPairedPastes -ErrorAction SilentlyContinue) -and (Test-SpecrewHostMarksPastes -HostKind $HostKind)) {
        $ownText = Remove-SpecrewPairedPastes -Text $text
        if ($ownText -cne $text -and $ownText.IndexOf($phrase, [StringComparison]::OrdinalIgnoreCase) -lt 0) {
            Write-SpecrewVerdictDisclosureJournal -ProjectRoot $ProjectRoot -Action 'phrase-inside-paste' -From $from -To $to -LeadingText '' -NowUtc $NowUtc -Source $Source
            return ("Specrew: your reply was received but NOT recorded as a verdict for '{0} -> {1}'. The approval is inside text you pasted, so it is not your own line, and only a line you type yourself can authorize a crossing. Nothing you wrote is lost and no approval was changed. To authorize this crossing, type it yourself on a line of its own, outside any paste; a message that is only this line always counts: {2}" -f $from, $to, $phrase)
        }
    }
    $verdict = $null
    try { $verdict = Test-SpecrewHumanVerdictToken -Text $text } catch { return $null }
    if ($null -eq $verdict -or [bool]$verdict.IsApproval) { return $null }
    $lead = $text.Substring(0, [Math]::Min($idx, $text.Length))
    $leadTrimmed = ($lead -replace '\s+', ' ').Trim()
    $leadShown = if ($leadTrimmed.Length -le 48) { $leadTrimmed } else { ($leadTrimmed.Substring(0, 45) + '...') }
    $because = if ([string]::IsNullOrWhiteSpace($leadShown)) {
        'the phrase is not the first thing in the message'
    }
    else {
        ("'{0}' comes before the phrase" -f $leadShown)
    }
    $message = if ([string]$verdict.Action -ceq 'refused-multi-line') {
        ("Specrew: your reply was received but NOT recorded as a verdict for '{0} -> {1}'. Its first line is the phrase, but the message continues past it, and a verdict is ONE line - the phrase alone, or the phrase with a same-line instruction after a dash; a pasted transcript or a block of notes under the phrase is not a verdict. Nothing you wrote is lost and no approval was changed. To authorize this crossing, send a message that is exactly one line: '{2}' or '{2} - <your instructions>'." -f $from, $to, $phrase)
    }
    else {
        ("Specrew: your reply was received but NOT recorded as a verdict for '{0} -> {1}'. It reads as '{2}' because {3}, and the classification is decided by what comes FIRST in the message - not by the first of the verdict lines. Nothing you wrote is lost and no approval was changed. To authorize this crossing, send a message whose FIRST characters are: {4}" -f $from, $to, [string]$verdict.Action, $because, $phrase)
    }
    Write-SpecrewVerdictDisclosureJournal -ProjectRoot $ProjectRoot -Action ([string]$verdict.Action) -From $from -To $to -LeadingText $leadShown -NowUtc $NowUtc -Source $Source
    return $message
}

function Get-SpecrewVerdictCapturedDirective {
    # B4F-086 / PRED-BETA4-042: the line the coordinator reads the moment a verdict is CAPTURED. Measured on the
    # 9154f72b walk: after `approved for specify` the coordinator asked "What would you like next - run
    # /speckit.clarify, skip straight to plan, or something else?"; after `approved for clarify`, "Next stage is
    # plan ... that's your call whenever you're ready." Two human turns per boundary, because nothing at capture
    # told the coordinator that the approval WAS the instruction - rule 14A's "advance, then halt and ask again"
    # was all it had. This names the stage the approval began and the command that begins it, in the launch
    # contract's own names; the host's Replace coordinator rules (Codex: sync-* -> pwsh form) render it as the
    # contract renders on that host. The two closeout crossings, whose next stage branches, name both exits and
    # never ask. Returns $null for an unknown boundary so an unexpected shape says nothing rather than something
    # wrong.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$AuthorizedBoundary,
        [AllowNull()][string]$HostKind
    )
    $to = ([string]$AuthorizedBoundary).Trim().ToLowerInvariant()
    if ([string]::IsNullOrWhiteSpace($to)) { return $null }
    $stages = @{
        'specify'            = @('clarify', '/speckit.clarify, then /speckit.specrew-speckit.sync-clarify')
        'clarify'            = @('plan', '/speckit.specrew-speckit.before-plan, then /speckit.plan, then /speckit.specrew-speckit.sync-plan')
        'plan'               = @('tasks', '/speckit.tasks, then /speckit.specrew-speckit.sync-tasks')
        'tasks'              = @('before-implement preparation', '/speckit.specrew-speckit.after-tasks, then /speckit.specrew-speckit.before-implement - the packet, then the stop for the human''s verdict')
        'before-implement'   = @('implementation', '/speckit.implement')
        'review-signoff'     = @('retro', 'the retrospective, closed by /speckit.specrew-speckit.sync-retro')
        'retro'              = @('iteration-closeout', '/speckit.specrew-speckit.sync-iteration-closeout')
    }
    $line = $null
    if ($stages.ContainsKey($to)) {
        $stage = [string]$stages[$to][0]
        $command = [string]$stages[$to][1]
        $line = ("Verdict captured: approved for {0}. The {1} stage begins in this turn: {2}. Do not ask the human to start it; the approval was the instruction." -f $to, $stage, $command)
    }
    elseif ($to -eq 'iteration-closeout') {
        $line = "Verdict captured: approved for iteration-closeout. Two exits follow and the record decides: work remaining in the plan begins the next iteration's plan stage (/speckit.specrew-speckit.before-plan); a delivered feature begins feature closeout (/speckit.specrew-speckit.sync-feature-closeout). Begin the one the record supports in this turn; do not ask the human which."
    }
    elseif ($to -eq 'feature-closeout') {
        $line = "Verdict captured: approved for feature-closeout. The feature is closed; nothing is pending. The next feature begins with the design workshop when the human brings one - do not ask them to start a stage."
    }
    if ($null -eq $line) { return $null }
    # Render as the launch contract renders on this host (FR-014: Codex has no slash surface for the sync
    # commands). The host's coordinator rules are the one source (hosts/<kind>/coordinator-rules.psd1); the
    # hook context has not loaded the surgery module or the registry, so the file is read directly. Only
    # Replace rules apply to a single line; Strip rules are for whole directives.
    if (-not [string]::IsNullOrWhiteSpace($HostKind)) {
        try {
            $rules = @()
            if (Get-Command Get-SpecrewHostCoordinatorRules -ErrorAction SilentlyContinue) {
                $rules = @(Get-SpecrewHostCoordinatorRules -HostKind $HostKind)
            }
            else {
                $moduleRoot = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))   # bootstrap -> internal -> scripts -> module root
                $rulesPath = Join-Path (Join-Path (Join-Path $moduleRoot 'hosts') ([string]$HostKind).ToLowerInvariant()) 'coordinator-rules.psd1'
                if (Test-Path -LiteralPath $rulesPath -PathType Leaf) {
                    $data = Import-PowerShellDataFile -LiteralPath $rulesPath
                    if ($data.ContainsKey('Rules')) { $rules = @($data.Rules) }
                }
            }
            foreach ($rule in $rules) {
                if ([string]$rule.Kind -eq 'Replace' -and -not [string]::IsNullOrWhiteSpace([string]$rule.Pattern)) {
                    $line = [regex]::Replace($line, [string]$rule.Pattern, [string]$rule.Replacement)
                }
            }
        }
        catch { $null = $_ }
    }
    return $line
}

function Write-SpecrewVerdictDisclosureJournal {
    # One row per disclosure, whichever branch produced it; fail-silent bookkeeping.
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [AllowNull()][string]$Action,
        [AllowNull()][string]$From,
        [AllowNull()][string]$To,
        [AllowNull()][string]$LeadingText,
        [AllowNull()][string]$NowUtc,
        [AllowNull()][string]$Source
    )
    try {
        $journal = Join-Path $ProjectRoot '.specrew/runtime/handover-journal.jsonl'
        $dir = Split-Path -Parent $journal
        if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        $when = if ([string]::IsNullOrWhiteSpace($NowUtc)) { (Get-Date).ToUniversalTime().ToString('o') } else { $NowUtc }
        (([pscustomobject]@{ event = 'verdict-not-captured-disclosed'; recorded_at = $when; from = $From; to = $To; action = [string]$Action; leading_text = [string]$LeadingText; source = $Source }) | ConvertTo-Json -Compress) | Add-Content -LiteralPath $journal -Encoding UTF8
    }
    catch { $null = $_ }
}

function Get-SpecrewOutOfTailPromptVerdict {
    # Feature 203 T005 (FR-019; maintainer's design decision verdict-pairing-out-of-tail, option 4): THE WAITING CROSSING'S
    # PACKET HAS LEFT THE TRANSCRIPT TAIL, AND THE HUMAN IS TYPING THEIR VERDICT NOW.
    #
    # The live prompt is the evidence, as on a host with no transcript, and the durable crossing is the pair. This is not
    # the disabled fallback (DEC-198-GOV-003), which paired stale or machinery turns from the transcript during the agent's
    # own stop cycle: no transcript turn is read here, and the turn end never comes here. With no packet in view the reply
    # has to say which boundary it approves, and the crossing's packet must be one this session verifiably showed, with
    # what it linked unchanged; a marker missing from the tail cannot tell "left the tail" from "never shown" alone.
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [AllowNull()][string]$LastUserMessage,
        [AllowNull()][string]$HostKind,
        [AllowNull()][string]$SessionId
    )
    $verdict = Get-SpecrewPromptEntryBoundaryVerdict -ProjectRoot $ProjectRoot -LastUserMessage $LastUserMessage -HostKind $HostKind -RequireNamedTarget
    if (-not [bool]$verdict.Found) { return $verdict }
    $reason = 'packet-not-shown'
    if ((Get-Command Get-SpecrewShownCrossingDecision -ErrorAction SilentlyContinue) -and (Get-Command Get-SpecrewTurnEndPaths -ErrorAction SilentlyContinue)) {
        try {
            $paths = Get-SpecrewTurnEndPaths -ProjectRoot $ProjectRoot -HostKind $HostKind -SessionId $SessionId
            # Only for a session the host identified: without one, another session's presentation would vouch for this one.
            if ([bool]$paths.Anchored) {
                $pending = Get-SpecrewPendingVerdictState -ProjectRoot $ProjectRoot
                $reason = [string](Get-SpecrewShownCrossingDecision -TurnEndRoot ([string]$paths.TurnEndRoot) -CrossingId (Get-SpecrewPresentedCrossingKey -Pending $pending)).reason
            }
        }
        catch { $reason = 'packet-not-shown' }
    }
    if ($reason -ceq 'shown') { return $verdict }
    $verdict.Found = $false
    $verdict.Reason = $reason
    return $verdict
}

function Write-SpecrewOutOfTailVerdictReport {
    # Feature 203 T005 (FR-019): the turn end never pairs without the waiting crossing's marker, so a verdict the prompt
    # hook never received is not recorded, and it says so at the human's next message. Only the newest human turn: this
    # reports, it grants nothing. A message the prompt hook did see was answered at its prompt event.
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [AllowNull()][string]$TranscriptPath,
        [AllowNull()][string]$HostKind,
        [AllowNull()][string]$SessionId,
        [AllowNull()][string]$NowUtc
    )
    $pending = Get-SpecrewPendingVerdictState -ProjectRoot $ProjectRoot
    if ($null -eq $pending -or -not [bool]$pending.HasPendingVerdict) { return $false }
    $to = [string]$pending.PendingToMarkerBoundary
    $humans = @(@(Get-SpecrewTranscriptParsedTurns -TranscriptPath $TranscriptPath) | ForEach-Object { Format-SpecrewConversationTurnText -Turn $_ -Raw } |
            Where-Object { $null -ne $_ -and (Test-SpecrewTurnIsHumanVerdictEvidence -Turn $_) })
    if ($humans.Count -eq 0) { return $false }
    $newest = $humans[$humans.Count - 1]
    $raw = [string]$newest.text
    $text = Resolve-SpecrewBoundaryVerdictText -Text $raw -HostKind $HostKind
    $token = Test-SpecrewHumanVerdictToken -Text $text
    if (-not [bool]$token.IsApproval -or $text.TrimStart() -notmatch '^(?i)approv(?:e|ed)\b') { return $false }
    if ($null -ne (Get-SpecrewTypedAuthorityShape -Text $text)) { return $false }
    $named = @($token.NamedBoundaries)
    if ($named.Count -gt 0 -and -not (Test-SpecrewVerdictNamesBoundary -Named $named -Boundary @($to, [string]$pending.PendingToBoundary))) { return $false }
    $hash = Get-SpecrewHumanAuthorityHash -Text $raw.Trim()
    $times = [System.Collections.Generic.List[string]]::new()
    $sameText = 0
    foreach ($human in $humans) {
        if ((Get-SpecrewHumanAuthorityHash -Text ([string]$human.text).Trim()) -cne $hash) { continue }
        $sameText++
        if ($human.PSObject.Properties['timestamp'] -and -not [string]::IsNullOrWhiteSpace([string]$human.timestamp)) { $times.Add([string]$human.timestamp) | Out-Null }
    }
    $when = if ($newest.PSObject.Properties['timestamp']) { [string]$newest.timestamp } else { '' }
    $earliest = if ($times.Count -gt 0) { $times[0] } else { $when }
    $pairTimes = if ($times.Count -eq $sameText -and $sameText -gt 0) { [string[]]$times.ToArray() } else { $null }
    if (Test-SpecrewPromptChannelSawContent -ProjectRoot $ProjectRoot -ContentHash $hash -HostKind $HostKind -SinceUtc $earliest -SessionId $SessionId -ExpectedCount $sameText -MessageTimesUtc $pairTimes) { return $false }
    $key = if ($newest.PSObject.Properties['entry_id'] -and -not [string]::IsNullOrWhiteSpace([string]$newest.entry_id)) { [string]$newest.entry_id } else { ($hash + '|' + $when) }
    $shape = [pscustomobject]@{ Kind = 'boundary-verdict'; Retype = ('approved for {0}' -f $to) }
    return (Write-SpecrewAuthorityNotRecordedReport -ProjectRoot $ProjectRoot -Shape $shape -EntryKey $key -HostKind $HostKind -SessionId $SessionId -NowUtc $NowUtc)
}

function Get-SpecrewVerdictEntryIdSet {
    # The authorization ids of every stored verdict entry (the raw history, an id derived for a legacy entry without one),
    # taken before a write so the entry the write added can be told from the ones it found ("Fix codex", 2026-11-26).
    [OutputType([System.Collections.Generic.HashSet[string]])]
    param([Parameter(Mandatory)][string]$ProjectRoot)
    $ids = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $state = Get-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot
    if ($null -ne $state.State -and $state.State.Contains('verdict_history')) {
        foreach ($entry in @($state.State['verdict_history'])) {
            $id = Get-SpecrewBoundaryAuthorizationEntryId -Entry $entry
            if (-not [string]::IsNullOrWhiteSpace([string]$id)) { [void]$ids.Add([string]$id) }
        }
    }
    return , $ids
}

function Find-SpecrewVerdictEntryWrittenFor {
    # The stored verdict entry for the crossing <FromBoundary> -> <ToBoundary> that was not among EntriesBefore, or $null when
    # the write added none. A writer that returned without writing (an older verdict handed back) is $null here.
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [Parameter(Mandatory)][AllowEmptyCollection()][System.Collections.Generic.HashSet[string]]$EntriesBefore,
        [AllowNull()][AllowEmptyString()][string]$FromBoundary,
        [Parameter(Mandatory)][string]$ToBoundary
    )
    $canonical = { param([string]$b) if ([string]::IsNullOrWhiteSpace($b)) { '' } else { [string](Normalize-SpecrewCanonicalBoundaryType -Boundary $b) } }
    $from = & $canonical $FromBoundary
    $to = & $canonical $ToBoundary
    $state = Get-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot
    if ($null -eq $state.State -or -not $state.State.Contains('verdict_history')) { return $null }
    $history = @($state.State['verdict_history'])
    for ($i = $history.Count - 1; $i -ge 0; $i--) {
        $map = ConvertTo-SpecrewBoundaryMap -Value $history[$i]
        if ($null -eq $map) { continue }
        if ($EntriesBefore.Contains([string](Get-SpecrewBoundaryAuthorizationEntryId -Entry $map))) { continue }
        if ((& $canonical ([string]$map['from_boundary'])) -ceq $from -and (& $canonical ([string]$map['to_boundary'])) -ceq $to) { return $map }
    }
    return $null
}

function Invoke-SpecrewBoundaryVerdictCapture {
    # THE verdict-authority write path, shared by Stop and prompt-entry hooks. Stop is still the backstop, but
    # UserPromptSubmit/PreInvocation captures immediately after the human types the verdict so a weak host cannot
    # spend the next turn re-running sync/search loops before state catches up. This never authorizes from agent text: the reader
    # requires a real user turn from transcript or the current prompt, then the pending-crossing contiguity guard
    # below binds it to exactly one unpaid boundary.
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string] $ProjectRoot,
        [Parameter()][AllowNull()][string] $TranscriptPath,
        [Parameter()][AllowNull()][string] $LastUserMessage,
        [Parameter()][AllowNull()][string] $LastAuthorizedBoundary,
        [Parameter()][string] $Source = 'stop',
        [Parameter()][string] $NowUtc = ((Get-Date).ToUniversalTime().ToString('o')),
        # Co-review round 6 (iteration 002): where the dispatcher says the prompt came from; empty at Stop.
        [Parameter()][AllowNull()][string] $TurnOrigin = $null,
        # Co-review round 8 (iteration 002, FR-029): the host, so a boundary approval takes the approval form there.
        [Parameter()][AllowNull()][string] $HostKind = $null,
        # Feature 203 T004 (FR-022): the host's id for the prompt's message and its kind ('declared' | 'stand-in' | 'position-key'), from the
        # dispatcher; the citation of a verdict read from the prompt itself rather than from a transcript entry.
        [Parameter()][AllowNull()][string] $MessageId = $null,
        [Parameter()][AllowNull()][string] $MessageIdentity = $null,
        # Co-review round 8 (T004): the key the router reserved this prompt's message under, cited as it is.
        [Parameter()][AllowNull()][string] $PromptActIdentity = $null,
        # Feature 203 T005 (FR-019): the session a shown packet is looked up in, when the packet has left the tail.
        [Parameter()][AllowNull()][string] $SessionId = $null
    )

    $result = [pscustomobject]@{ captured = $false; authorized = $false; reason = 'not-attempted'; source = $Source; waiting_marker_in_tail = $null }
    # Co-review round 6 (iteration 002): a prompt the dispatcher did not find typed by the human - a replay of the hook's own
    # output, or a message whose records it could not read - authorizes no boundary, as it records no other approval.
    if ($Source -in @('UserPromptSubmit', 'userPromptSubmit', 'user-prompt-submit', 'PreInvocation', 'preInvocation', 'pre-invocation') -and
        -not [string]::IsNullOrWhiteSpace($TurnOrigin) -and $TurnOrigin -cne 'typed-user') {
        $result.reason = 'not-typed-by-human'
        return $result
    }
    # W45 (2026-08-22): a prompt-entry event with no transcript is no longer a dead end. On hosts whose
    # prompt event carries no transcript path (Copilot), capture used to land only at Stop - AFTER the
    # turn that was processing the verdict - so a mid-turn controller read told the session the crossing
    # was unauthorized while the human's approval sat one hook away, and the session re-asked. The
    # prompt text itself is the evidence (the W44 round-approval shape); the boundary tie comes from the
    # deterministic pending state. A transcript-bearing call takes the marker reader first, with every
    # transcript-path conservatism, including refusing to scan past a send-back; it reaches the prompt text
    # only when the waiting crossing's marker is not in the tail (Get-SpecrewOutOfTailPromptVerdict).
    $promptEntrySources = @('UserPromptSubmit', 'userPromptSubmit', 'user-prompt-submit', 'PreInvocation', 'preInvocation', 'pre-invocation')
    $promptOnlyEligible = ([string]::IsNullOrWhiteSpace($TranscriptPath) -and
        ($Source -in $promptEntrySources) -and
        -not [string]::IsNullOrWhiteSpace($LastUserMessage) -and
        (Get-Command Get-SpecrewPromptEntryBoundaryVerdict -ErrorAction SilentlyContinue))
    if ([string]::IsNullOrWhiteSpace($TranscriptPath) -and -not $promptOnlyEligible) { $result.reason = 'no-transcript'; return $result }
    if (-not ((Get-Command Get-SpecrewCapturedBoundaryVerdict -ErrorAction SilentlyContinue) -and
            (Get-Command Add-SpecrewBoundaryAuthorization -ErrorAction SilentlyContinue) -and
            (Get-Command Get-SpecrewBoundaryOrder -ErrorAction SilentlyContinue) -and
            (Get-Command Get-SpecrewPendingBoundaryCrossing -ErrorAction SilentlyContinue) -and
            (Get-Command Normalize-SpecrewCanonicalBoundaryType -ErrorAction SilentlyContinue))) {
        $result.reason = 'missing-verdict-capture-components'
        return $result
    }

    try {
        $captured = if ([string]::IsNullOrWhiteSpace($TranscriptPath)) {
            Get-SpecrewPromptEntryBoundaryVerdict -ProjectRoot $ProjectRoot -LastUserMessage $LastUserMessage -HostKind $HostKind
        }
        else {
            Get-SpecrewCapturedBoundaryVerdict -TranscriptPath $TranscriptPath -ProjectRoot $ProjectRoot -LastUserMessage $LastUserMessage -HostKind $HostKind
        }
        if ($captured.PSObject.Properties['WaitingMarkerInTail']) { $result.waiting_marker_in_tail = $captured.WaitingMarkerInTail }
        # Feature 203 T005 (FR-019): only at this message's own prompt event, only a message the dispatcher found typed.
        if (-not [bool]$captured.Found -and $result.waiting_marker_in_tail -eq $false -and $Source -in $promptEntrySources -and
            $TurnOrigin -ceq 'typed-user' -and -not [string]::IsNullOrWhiteSpace($LastUserMessage)) {
            $captured = Get-SpecrewOutOfTailPromptVerdict -ProjectRoot $ProjectRoot -LastUserMessage $LastUserMessage -HostKind $HostKind -SessionId $SessionId
        }
        if (-not $captured.Found) {
            $result.reason = $captured.Reason
            # Feature 207 E103: a refusal that is complete as written travels with its text.
            if ($captured.PSObject.Properties['Detail'] -and -not [string]::IsNullOrWhiteSpace([string]$captured.Detail)) { $result | Add-Member -NotePropertyName 'reason_detail' -NotePropertyValue ([string]$captured.Detail) -Force }
            return $result
        }

        $result.captured = $true
        $bOrder = @(Get-SpecrewBoundaryOrder)
        $authIdx = if ([string]::IsNullOrWhiteSpace([string]$LastAuthorizedBoundary)) { -1 } else { [Array]::IndexOf($bOrder, (Normalize-SpecrewCanonicalBoundaryType -Boundary $LastAuthorizedBoundary)) }
        $toIdx = [Array]::IndexOf($bOrder, (Normalize-SpecrewCanonicalBoundaryType -Boundary $captured.ToBoundary))
        $pendingCrossing = Get-SpecrewPendingBoundaryCrossing -LastAuthorizedBoundary $LastAuthorizedBoundary -WorkingBoundary $captured.ToBoundary
        $actualFrom = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$captured.FromBoundary)
        $actualTo = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$captured.ToBoundary)
        $expectedFrom = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$pendingCrossing.PendingFromMarkerBoundary)
        $expectedTo = Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$pendingCrossing.PendingToMarkerBoundary)

        if ([bool]$pendingCrossing.HasPendingVerdict -and $actualFrom -eq $expectedFrom -and $actualTo -eq $expectedTo) {
            # Pre-tag slice #4 (stale-marker-captures-before-refusal, run-f198-beta2-4e7d002c-certify):
            # a crossing whose stage evidence is CHECKED-AND-ABSENT must not be authorizable — the
            # human is replying to a packet that should never have offered approval, and capture runs
            # BEFORE the conformance refusal (order 30 vs 40, and alone on prompt-submit). Refuse
            # LOUDLY — stderr WARN plus a journal record carrying the verdict text — so nothing is
            # silently lost and the human is re-prompted once the evidence exists. Lose-no-verdict
            # applies to legitimate boundaries, not evidence-less ones. Only a POSITIVE
            # evidence-absent reading refuses; unreadable or unavailable state keeps today's capture
            # behavior (the same fail direction as the demand side's unverifiable-suppresses rule).
            $stageEvidenceAbsentForCapture = $false
            $stageEvidenceMissingForCapture = @()
            if (Get-Command Get-SpecrewPendingVerdictState -ErrorAction SilentlyContinue) {
                try {
                    $pvForCapture = Get-SpecrewPendingVerdictState -ProjectRoot $ProjectRoot
                    # CHECKED-AND-ABSENT only: an UNVERIFIABLE evidence read (no bound tree id, tree
                    # unreadable) must not refuse — "could not verify" is not "verified absent", and
                    # the legacy-unscoped branch is unverifiable by shape.
                    if ($null -ne $pvForCapture -and ($pvForCapture.PSObject.Properties.Name -contains 'StageEvidenceAbsent') -and [bool]$pvForCapture.StageEvidenceAbsent -and
                        -not (($pvForCapture.PSObject.Properties.Name -contains 'StageEvidenceUnverifiable') -and [bool]$pvForCapture.StageEvidenceUnverifiable)) {
                        $stageEvidenceAbsentForCapture = $true
                        $stageEvidenceMissingForCapture = @($pvForCapture.StageEvidenceMissing)
                    }
                }
                catch { $stageEvidenceAbsentForCapture = $false }
            }
            if ($stageEvidenceAbsentForCapture) {
                [Console]::Error.WriteLine(("[specrew-handover] WARN VERDICT_REFUSED_STAGE_EVIDENCE_ABSENT captured '{0}' for '{1}->{2}' but the stage's evidence is absent from the bound tree ({3}); NOT authorizing. Produce the evidence, re-run the boundary sync, and ask the human again." -f [string]$captured.VerdictText, $actualFrom, $actualTo, (@($stageEvidenceMissingForCapture) -join ', ')))
                try {
                    $evJournal = Join-Path $ProjectRoot '.specrew/runtime/handover-journal.jsonl'
                    $evDir = Split-Path -Parent $evJournal
                    if ($evDir -and -not (Test-Path -LiteralPath $evDir)) { New-Item -ItemType Directory -Path $evDir -Force | Out-Null }
                    (([pscustomobject]@{ event = 'verdict-refused-stage-evidence-absent'; recorded_at = $NowUtc; verdict_text = [string]$captured.VerdictText; from = $actualFrom; to = $actualTo; missing = @($stageEvidenceMissingForCapture); source = $Source }) | ConvertTo-Json -Compress) | Add-Content -LiteralPath $evJournal -Encoding UTF8
                }
                catch { $null = $_ }
                $result.reason = 'stage-evidence-absent-refused'
                return $result
            }
            # FR-024 (T014): a marker that names a crossing identity must name THE pending one. Two
            # identities share the label `<from> -> <to>` when a crossing is re-minted against a new
            # commit; a stale marker must not authorize its successor.
            #
            # A bare marker (no identity) STILL CAPTURES. This comment previously said that held "until
            # T015 makes every renderer emit the identity"; T015 shipped without doing so, and the claim
            # went stale while the code stayed the same. Stating it accurately instead: the gap is OPEN
            # and DEFERRED, not scheduled-and-handled. It is a partial improvement rather than a
            # regression - a bare marker behaves exactly as it did before this batch, and the
            # superseded-identity case above is genuinely refused now. It closes when every packet
            # renderer emits `@ <crossing-id>`; the writer (Get-SpecrewVerdictMarkerText) already does,
            # but .claude/skills/specrew-gate-stop/SKILL.md and its host mirrors still instruct the bare
            # form. When they no longer do, refuse a bare marker whenever the pending state carries a
            # CrossingId. Pinned with its closure condition at tests/unit/crossing-mint-gate.tests.ps1
            # (case 4c); recorded as DRIFT-199-I002-016.
            $capturedMarkerId = if ($captured.PSObject.Properties.Name -contains 'MarkerCrossingId') { [string]$captured.MarkerCrossingId } else { '' }
            $pendingCrossingId = ''
            if (-not [string]::IsNullOrWhiteSpace($capturedMarkerId) -and (Get-Command Get-SpecrewPendingVerdictState -ErrorAction SilentlyContinue)) {
                try {
                    $pvId = Get-SpecrewPendingVerdictState -ProjectRoot $ProjectRoot
                    if ($null -ne $pvId -and ($pvId.PSObject.Properties.Name -contains 'CrossingId')) { $pendingCrossingId = [string]$pvId.CrossingId }
                }
                catch { $pendingCrossingId = '' }
            }
            if (-not [string]::IsNullOrWhiteSpace($capturedMarkerId) -and -not [string]::IsNullOrWhiteSpace($pendingCrossingId) -and ($capturedMarkerId -ne $pendingCrossingId.ToLowerInvariant())) {
                [Console]::Error.WriteLine(("[specrew-handover] WARN VERDICT_REFUSED_MARKER_IDENTITY_MISMATCH captured '{0}' for '{1}->{2}' against marker identity '{3}', but the pending crossing is '{4}'; NOT authorizing. The packet was rendered for a crossing that has since been re-minted - re-render the packet from the current pending-verdict artifact and ask the human again." -f [string]$captured.VerdictText, $actualFrom, $actualTo, $capturedMarkerId, $pendingCrossingId))
                try {
                    $idJournal = Join-Path $ProjectRoot '.specrew/runtime/handover-journal.jsonl'
                    $idDir = Split-Path -Parent $idJournal
                    if ($idDir -and -not (Test-Path -LiteralPath $idDir)) { New-Item -ItemType Directory -Path $idDir -Force | Out-Null }
                    (([pscustomobject]@{ event = 'verdict-refused-marker-identity-mismatch'; recorded_at = $NowUtc; verdict_text = [string]$captured.VerdictText; from = $actualFrom; to = $actualTo; marker_crossing_id = $capturedMarkerId; pending_crossing_id = $pendingCrossingId; source = $Source }) | ConvertTo-Json -Compress) | Add-Content -LiteralPath $idJournal -Encoding UTF8
                }
                catch { $null = $_ }
                $result.reason = 'marker-identity-mismatch'
                return $result
            }
            $evidenceSource = switch ([string]$captured.Reason) {
                'captured-pending-artifact-fallback' { 'hook-captured-from-transcript-pending-artifact' }
                # W45: the live prompt is the evidence - the same channel and the same label the other
                # prompt-entry authority writers use, so the ledger says exactly which surface saw it.
                'captured-prompt-entry' { 'hook-captured-user-prompt' }
                default { 'hook-captured-from-transcript' }
            }
            # F-198 FR-005: an authorization for a boundary BEHIND the working crossing is a
            # reconciliation of already-done work - record it distinctly as retroactive.
            $authorizationKind = if ((Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$pendingCrossing.PendingToBoundary)) -ne (Normalize-SpecrewCanonicalBoundaryType -Boundary ([string]$pendingCrossing.WorkingBoundary))) { 'retroactive' } else { 'standard' }
            # Feature 203 T004 (FR-022): the writer records a captured verdict only from the turn it cites, which it reads
            # back and classifies itself. A transcript entry is cited by its act identity, because Claude gives a queued
            # message the running turn's promptId; a verdict read from the prompt is cited by the dispatcher's message id,
            # and the prompt hook's reservation of that message is the record it is checked against.
            $citation = @{ TurnIdentity = ''; TranscriptPath = $null; PromptText = $null; MessageIdentity = $MessageIdentity }
            $capturedMessageId = if ($captured.PSObject.Properties['MessageId']) { [string]$captured.MessageId } else { '' }
            $capturedEntryId = if ($captured.PSObject.Properties['EntryId']) { [string]$captured.EntryId } else { '' }
            if (-not [string]::IsNullOrWhiteSpace($capturedMessageId) -and (Get-Command Get-SpecrewTypedActIdentity -ErrorAction SilentlyContinue)) {
                # Co-review round 8: the entry is cited by its own record when the host gives one, so two messages with the
                # same id and text are never taken for each other.
                $citation.TurnIdentity = if (-not [string]::IsNullOrWhiteSpace($capturedEntryId)) { 'entry:' + $capturedEntryId } else {
                    [string](Get-SpecrewTypedActIdentity -Turn ([pscustomobject]@{ host = ([string]$HostKind).Trim().ToLowerInvariant(); message_id = $capturedMessageId; message_identity = 'declared'; text = [string]$captured.TurnText })).Identity
                }
                $citation.TranscriptPath = $TranscriptPath
                $citation.MessageIdentity = 'declared'
            }
            elseif (-not [string]::IsNullOrWhiteSpace($PromptActIdentity)) {
                $citation.TurnIdentity = [string]$PromptActIdentity
                $citation.PromptText = $LastUserMessage
            }
            elseif (-not [string]::IsNullOrWhiteSpace($MessageId)) {
                $citation.TurnIdentity = [string]$MessageId
                $citation.PromptText = $LastUserMessage
            }
            # Feature 203 iteration 002 (the maintainer's "Fix codex", 2026-11-26; the reviewer session's ruling): THE OUTCOME IS
            # THE RECORD'S, NEVER THE WRITER'S SILENCE. The writer returns without writing when the turn it re-derives is
            # already a recorded verdict, and hands back that older entry. On Codex a transcript line carries no record id
            # and no session, so its entry could take an earlier Claude reservation with the same text (the claim step in
            # Resolve-SpecrewTranscriptEntryActIdentity, a hand-back item); the writer then returned iteration 001's sign-off,
            # this function said "authorized", the prompt hook said "Verdict captured", and the newest verdict's turn was
            # registered as minted by Codex. A verdict counts here only when an entry for THIS crossing exists after the
            # write that was not there before it: verdict entries carry no crossing id, and while a crossing is pending its
            # from-boundary is the last authorized one, so no older entry for the same pair can be the newest - a new entry
            # for the pair is this capture's, or another writer's for the same crossing in the same moment.
            $entriesBefore = Get-SpecrewVerdictEntryIdSet -ProjectRoot $ProjectRoot
            $null = Add-SpecrewBoundaryAuthorization -ProjectRoot $ProjectRoot `
                -CurrentBoundary $pendingCrossing.PendingFromBoundary -AuthorizedBoundary $pendingCrossing.PendingToBoundary `
                -AuthorizingHuman 'unattributed' -VerdictText $captured.VerdictText `
                -EvidenceSource $evidenceSource -Kind $authorizationKind -HostKind $HostKind @citation
            $recorded = Find-SpecrewVerdictEntryWrittenFor -ProjectRoot $ProjectRoot -EntriesBefore $entriesBefore `
                -FromBoundary ([string]$pendingCrossing.PendingFromBoundary) -ToBoundary ([string]$pendingCrossing.PendingToBoundary)
            if ($null -eq $recorded) {
                [Console]::Error.WriteLine(("[specrew-handover] WARN VERDICT_NOT_RECORDED captured '{0}' for '{1}->{2}', but no verdict for that crossing was written: the turn it was read from resolved to an approval already on record. NOT authorizing." -f [string]$captured.VerdictText, $actualFrom, $actualTo))
                try {
                    $nrJournal = Join-Path $ProjectRoot '.specrew/runtime/handover-journal.jsonl'
                    $nrDir = Split-Path -Parent $nrJournal
                    if ($nrDir -and -not (Test-Path -LiteralPath $nrDir)) { New-Item -ItemType Directory -Path $nrDir -Force | Out-Null }
                    (([pscustomobject]@{ event = 'verdict-not-recorded'; recorded_at = $NowUtc; verdict_text = [string]$captured.VerdictText; from = $actualFrom; to = $actualTo; cited_turn = [string]$citation.TurnIdentity; host = $HostKind; source = $Source }) | ConvertTo-Json -Compress) | Add-Content -LiteralPath $nrJournal -Encoding UTF8
                }
                catch { $null = $_ }
                $result.reason = 'verdict-not-recorded'
                return $result
            }
            # Feature 203 T013 (B5F-066; T013 triage, gap 2): a verdict read from the transcript is registered on the turn
            # ledger with the transcript it came from, as Write-SpecrewTypedAct does, so the sender check finds its turn when
            # the verdict is used. The prompt hook registers the turns it reserves; this is the turn it did not see. The turn
            # is the one on the entry just written ("Fix codex": the newest entry was another session's turn when nothing was).
            if (-not [string]::IsNullOrWhiteSpace([string]$citation.TranscriptPath) -and (Get-Command Register-SpecrewExhaustedTurn -ErrorAction SilentlyContinue)) {
                try {
                    $recordedTurn = if ($recorded.Contains('turn_identity')) { [string]$recorded['turn_identity'] } else { '' }
                    if (-not [string]::IsNullOrWhiteSpace($recordedTurn)) {
                        $null = Register-SpecrewExhaustedTurn -ProjectRoot $ProjectRoot -TurnId $recordedTurn -HostKind $HostKind -SourceEvent $Source `
                            -MintedWriters 'boundary-verdict' -ContentHash (Get-SpecrewHumanAuthorityHash -Text ([string]$captured.VerdictText).Trim()) `
                            -SessionId $SessionId -Identity 'typed-act' -TurnOrigin 'typed-user' -TranscriptPath ([string]$citation.TranscriptPath) -MessageId $capturedMessageId -NowUtc $NowUtc
                    }
                }
                catch { $null = $_ }
            }
            Sync-SpecrewPendingVerdictArtifactAfterAuthorization -ProjectRoot $ProjectRoot -NowUtc $NowUtc
            $result.authorized = $true
            $result.reason = 'authorized'
            # B4F-086: the caller says which stage this began; it needs the boundary the verdict paid.
            $result | Add-Member -NotePropertyName 'authorized_boundary' -NotePropertyValue ([string]$pendingCrossing.PendingToBoundary) -Force
            return $result
        }
        elseif ($toIdx -gt $authIdx) {
            [Console]::Error.WriteLine(("[specrew-handover] WARN MARKER_CURSOR_MISMATCH captured '{0}->{1}' but expected '{2}->{3}' from authorized cursor '{4}'; NOT authorizing (one-boundary-at-a-time)." -f $captured.FromBoundary, $captured.ToBoundary, $expectedFrom, $expectedTo, $LastAuthorizedBoundary))
            try {
                $mmJournal = Join-Path $ProjectRoot '.specrew/runtime/handover-journal.jsonl'
                $mmDir = Split-Path -Parent $mmJournal
                if ($mmDir -and -not (Test-Path -LiteralPath $mmDir)) { New-Item -ItemType Directory -Path $mmDir -Force | Out-Null }
                (([pscustomobject]@{ event = 'marker-cursor-mismatch'; recorded_at = $NowUtc; captured_from = $captured.FromBoundary; captured_to = $captured.ToBoundary; expected_from = $expectedFrom; expected_to = $expectedTo; authorized_cursor = [string]$LastAuthorizedBoundary; source = $Source }) | ConvertTo-Json -Compress) | Add-Content -LiteralPath $mmJournal -Encoding UTF8
            }
            catch { $null = $_ }
            $result.reason = 'marker-cursor-mismatch'
            return $result
        }

        $result.reason = 'not-pending'
        return $result
    }
    catch {
        # Feature 203 T007 (FR-002): a before-implement verdict whose review budget the snapshot refused is not recorded,
        # and the human is told why in the refusal's own words, with the way on.
        $failure = $_.Exception
        $budgetRefused = $false
        while ($null -ne $failure) {
            if ($null -ne $failure.Data -and [string]$failure.Data['specrew_reason'] -ceq 'review-budget-refused') { $budgetRefused = $true; break }
            $failure = $failure.InnerException
        }
        if ($budgetRefused) {
            [Console]::Error.WriteLine("[specrew-handover] WARN VERDICT_NOT_RECORDED_REVIEW_BUDGET $($failure.Message)")
            $result.reason = 'review-budget-refused'
            $result | Add-Member -NotePropertyName 'reason_detail' -NotePropertyValue ([string]$failure.Message) -Force
            return $result
        }
        # Feature 207 E84a P1: a verdict typed before its crossing was waiting, or one whose order cannot be told, is not
        # recorded, and the human is told so in one plain sentence with the way on.
        if (Get-Command ConvertTo-SpecrewVerdictOrderCaptureRefusal -ErrorAction SilentlyContinue) {
            $orderTo = ''
            try {
                $orderPending = Get-Variable -Name pendingCrossing -Scope Local -ValueOnly -ErrorAction SilentlyContinue
                if ($null -ne $orderPending -and $orderPending.PSObject.Properties['PendingToMarkerBoundary']) { $orderTo = [string]$orderPending.PendingToMarkerBoundary }
            }
            catch { $orderTo = '' }
            $orderRefusal = ConvertTo-SpecrewVerdictOrderCaptureRefusal -Exception $_.Exception -ToBoundary $orderTo
            if ($null -ne $orderRefusal) {
                [Console]::Error.WriteLine("[specrew-handover] WARN VERDICT_NOT_RECORDED_ORDER $($orderRefusal.Reason)")
                $result.reason = [string]$orderRefusal.Reason
                $result | Add-Member -NotePropertyName 'reason_detail' -NotePropertyValue ([string]$orderRefusal.Detail) -Force
                return $result
            }
        }
        [Console]::Error.WriteLine("[specrew-handover] WARN VERDICT_CAPTURE_FAILED $($_.Exception.Message)")
        $result.reason = 'capture-failed'
        return $result
    }
}

function Invoke-SpecrewTypedAuthorityCapture {
    # ONE TABLE, BOTH CAPTURE BRANCHES. Round-24 finding (DRIFT-199-I001-138) reported the pause
    # decisions missing from the Stop transcript backstop. The cause was older and larger than the
    # report: prompt-entry and the Stop backstop each carried their OWN hand-copied list of authority
    # writers, and the lists had silently drifted - seven writers on one side, three on the other. So
    # on a host whose prompt event carries no text (claude, which is the entire reason the backstop
    # exists) a typed `stop the review here` never landed and every later --pause-choice 2 refused
    # forever; a typed WITHDRAWAL never landed either, which fails OPEN and leaves an approval the
    # human retracted still spendable. A rule kept at the call sites instead of at the one place every
    # caller passes through - the same shape as the path comparer and the fact-file classifier before it -
    # so it now lives here.
    #
    # Offering the turn to every writer grants nothing: each applies its own recognizer, at most one
    # can match, and a turn that matches none writes nothing. Fully fail-open - a writer that throws
    # must never break the end of a human's turn.

    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ProjectRoot,
        [AllowEmptyString()][AllowNull()][string]$Response,
        [AllowEmptyString()][AllowNull()][string]$HostKind,
        [AllowEmptyString()][AllowNull()][string]$SourceEvent,
        [AllowEmptyString()][AllowNull()][string]$NowUtc,
        [AllowEmptyString()][AllowNull()][string]$TurnPosition,
        [AllowEmptyString()][AllowNull()][string]$TurnArrival,
        # Feature 202 iteration 002, T017 (FR-027): the host's own ID for this message, when it gives one. Both
        # paths pass the same value for the same message, so the identity below is one key, not one per path.
        [AllowEmptyString()][AllowNull()][string]$MessageId,
        # Co-review round 1 (iteration 002): the session the message belongs to, recorded on the reservation.
        [AllowEmptyString()][AllowNull()][string]$SessionId,
        # Feature 203 T013 (B5F-066): where the message's transcript record will be, kept on the turn's ledger row.
        [AllowEmptyString()][AllowNull()][string]$TranscriptPath,
        # Co-review round 6 (iteration 002): where the dispatcher says the message came from (typed-user | host-injected |
        # unknown). Empty from a path that reads no origin (the turn end), which keeps its own checks.
        [AllowEmptyString()][AllowNull()][string]$TurnOrigin,
        # Feature 203 T004: the kind of the message id ('declared' | 'stand-in' | 'position-key'), from the dispatcher.
        [AllowEmptyString()][AllowNull()][string]$MessageIdentity,
        # Co-review round 8 (T004): this prompt event's own id, which the hook prints and the host records under the
        # message's own transcript record (Claude). Empty from the turn end and from hosts that keep no such record.
        [AllowEmptyString()][AllowNull()][string]$PromptEvent
    )
    # The key this message was reserved under, for the prompt path's verdict capture to cite (one key per message).
    $script:SpecrewTypedAuthorityLastKey = ''
    # Feature 207 iteration 003 T023 (FR-102): what this message's one writer recorded, for the prompt step's sentence.
    $script:SpecrewTypedAuthorityLastCapture = $null
    if ([string]::IsNullOrWhiteSpace($Response)) { return }
    # Co-review round 9 (T004, finding 1): THE MESSAGE IN THE FORM THE TRANSCRIPT READER GIVES IT. The turn end reads the
    # text with the host's and the redaction's wrappers removed and trimmed, and this path keyed it as received, so a
    # message carrying '[REDACTED]' or '<user_query>' had two keys and was recorded again by the turn end once spent. Both
    # paths now key, hash and classify the same text. A message that is nothing but a wrapper keeps its own text.
    if (Get-Command ConvertTo-SpecrewTypedActText -ErrorAction SilentlyContinue) {
        $cleaned = ''
        try { $cleaned = ([string](ConvertTo-SpecrewTypedActText -Text $Response)).Trim() } catch { $cleaned = '' }
        if (-not [string]::IsNullOrWhiteSpace($cleaned)) { $Response = $cleaned }
    }
    # Co-review round 6 (iteration 002): ONLY A MESSAGE THE HUMAN TYPED RECORDS AN APPROVAL. The dispatcher labels a replay
    # of the hook's own output 'host-injected', and a message whose records it could not read 'unknown', and the workshop
    # receipt refused both while every writer here still ran - so 'approved for review round' arriving as a replay was a
    # spendable round. Neither reaches a writer that records authority. The withdrawal still runs, for the reason it runs
    # on a quoted menu: it removes authority, and refusing it would leave an approval the human retracted spendable. An
    # unknown origin may be the human's own typing, so it is reported and said in this turn, with the phrase to retype.
    $originRefused = (-not [string]::IsNullOrWhiteSpace($TurnOrigin) -and $TurnOrigin -cne 'typed-user')
    # Feature 202 iteration 002, T018 (FR-029, DA-3): the writers decide on the approval form. On a host that marks pastes
    # that is the human's own authority line outside every paste; a quoted menu, and every message on a host that marks
    # no pastes, reaches them unchanged, and the one-line rule refuses it. Both recording paths reduce the same message
    # the same way, so its identity below is still one key.
    $receivedResponse = [string]$Response
    # Co-review round 5 (iteration 002): A QUOTED MENU MINTS NOTHING, whichever writer would take it. The one-line rule
    # lives in each recognizer, and the partial sign-off's reason runs to the end of the message, so a menu that began
    # with 'approved for partial review signoff - ...' was saved as an override while the disclosure said nothing was
    # approved. Only the withdrawal still runs: it removes authority, and refusing it fails open.
    # Co-review round 7: EVERY REASON THE FORM GIVES TO REFUSE binds every writer the same way. A qualified message (a
    # condition typed beside the approval line) was left to the writers' one-line rule, and the partial sign-off writer has
    # none, so 'approved for partial review signoff - <reason>' above 'provided the security checks pass' was saved as an
    # override. A message in a host envelope is the same case.
    # Co-review round 3 (iteration 003): A FORM THAT CANNOT BE READ REFUSES. The catch kept the raw message and refused
    # nothing, and a missing form function skipped the check, so a condition typed beside the partial sign-off reached its
    # writer again. Unlike the boundary readers, these writers have no refusal of their own to fall back on. The
    # withdrawal still runs on the raw message.
    $formRefused = $true
    # Co-review round 9 (T004, finding 4): A MESSAGE WITH NOTHING TYPED OUTSIDE ITS PASTES IS STILL A MESSAGE. It used to
    # return here before its reservation, so the ledger's newest prompt reservation was the message before it, and a writer
    # CLI citing the newest typed turn (record-design-decision) took that earlier reply for the newest. It is reserved
    # under its own text like any other, and reaches no writer.
    $formEmpty = $false
    # Feature 203 T006 (B4F-151): a form reader that throws is a form that cannot be read, and that is said below.
    $formUnreadable = $false
    if (Get-Command Resolve-SpecrewApprovalForm -ErrorAction SilentlyContinue) {
        $form = $null
        try { $form = Resolve-SpecrewApprovalForm -Text $Response -HostKind $HostKind } catch { $form = $null; $formUnreadable = $true }
        if ($null -ne $form) {
            if ([string]::IsNullOrWhiteSpace([string]$form.Text)) { $formEmpty = $true }
            else {
                $Response = [string]$form.Text
                $formRefused = ([string]$form.Reason -cin @('quoted-menu', 'qualified', 'machinery-envelope'))
            }
        }
    }
    # W69 (maintainer ruling, 2026-08-26): A TURN MINTS AT MOST ONCE, EVER.
    #
    # The Stop backstop re-offers the most recent human turn at the end of EVERY assistant turn. Once a
    # capture was spent, the writer's unspent-and-same-hash return no longer applied and it fell
    # through to a fresh unspent write - so one typed phrase became an unlimited supply of authority,
    # with a ledger that looked correct because a human really had typed it, once.
    #
    # THE CHECK RUNS HERE, BEFORE THE WRITER LOOP, and is not conditioned on any slot's spent state -
    # that conditioning is what the defect was. A turn already exhausted reaches no writer at all, so
    # every writer below inherits the rule and one added later cannot miss it.
    $turnId = ''
    if (Get-Command Get-SpecrewTypedTurnIdentity -ErrorAction SilentlyContinue) {
        try {
            $turnId = [string](Get-SpecrewTypedTurnIdentity -Response $Response -HostKind $HostKind `
                    -SourceEvent $SourceEvent -TurnPosition $TurnPosition -TurnArrival $TurnArrival -MessageId $MessageId)
        }
        catch { $turnId = '' }
    }
    # Co-review round 1 (iteration 002): the content hash is of the TRIMMED text. The turn end reads the message back
    # from the transcript trimmed, so a prompt with a trailing space hashed raw here never matched it, and a message
    # the hook did record was reported to the human as not recorded.
    $contentHash = ''
    if (Get-Command Get-SpecrewHumanAuthorityHash -ErrorAction SilentlyContinue) {
        try { $contentHash = [string](Get-SpecrewHumanAuthorityHash -Text (([string]$Response).Trim())) } catch { $contentHash = '' }
    }
    $identityKind = if ([string]::IsNullOrWhiteSpace($MessageId)) { '' } else { 'message-id' }
    # Feature 203 T004 (FR-016, FR-022; DRIFT-006, DRIFT-012): ONE MESSAGE, ONE KEY, AND IT IS THE ACT IDENTITY. The 202 key
    # was the message id alone, and Claude hands a message queued while a turn runs that RUNNING turn's prompt_id, so the
    # queued approval read as the turn already recorded and was dropped without a word. The act identity is the message
    # id with the text (Get-SpecrewTypedActIdentity), the key the classifier and the re-deriving writer use, so the turn
    # end citing this message finds it. A message recorded under the 202 key is still this message when its content
    # hash matches too (the update from 202), and a queued one, whose text differs, is not.
    $messageKeyRecorded = $false
    if (-not [string]::IsNullOrWhiteSpace($MessageId) -and (Get-Command Get-SpecrewTypedActIdentity -ErrorAction SilentlyContinue)) {
        $messageKey = $turnId
        try {
            $keyTurn = [pscustomobject]@{ host = ([string]$HostKind).Trim().ToLowerInvariant(); message_id = [string]$MessageId; text = $receivedResponse }
            $turnId = [string](Get-SpecrewTypedActIdentity -Turn $keyTurn).Identity
            $identityKind = 'typed-act'
            # Co-review round 8 (T004): THE SAME TEXT UNDER THE SAME ID IS STILL ANOTHER MESSAGE. The human retypes
            # 'approved for review round' while the turn that carried it ends; Claude hands the retype the running turn's
            # prompt_id, so the id-and-text key is the first message's, and the retype was dropped as already recorded.
            # A prompt event that finds that key reserved by another prompt event keys this message by its own event.
            # Only where the host records each message (the prompt event's id is printed and stored under it), and never
            # on a stand-in or position key, whose hosts may fire one message twice.
            if (-not [string]::IsNullOrWhiteSpace($PromptEvent) -and ([string]$MessageIdentity).Trim() -cnotin @('stand-in', 'position-key') -and
                (Test-SpecrewPromptEventKeyTaken -ProjectRoot $ProjectRoot -TurnId $turnId)) {
                $keyTurn | Add-Member -NotePropertyName occurrence -NotePropertyValue ('prompt-event:' + $PromptEvent.Trim())
                $turnId = [string](Get-SpecrewTypedActIdentity -Turn $keyTurn).Identity
            }
            $messageKeyRecorded = [bool](Test-SpecrewMessageKeyRecorded -ProjectRoot $ProjectRoot -MessageKey $messageKey -ContentHash $contentHash)
        }
        catch { $turnId = ''; $messageKeyRecorded = $true }
        if ($messageKeyRecorded) { return }
    }
    $script:SpecrewTypedAuthorityLastKey = $turnId
    if (-not [string]::IsNullOrWhiteSpace($turnId) -and (Get-Command Test-SpecrewTypedTurnExhausted -ErrorAction SilentlyContinue)) {
        $exhausted = $true
        try {
            $exhausted = [bool](Test-SpecrewTypedTurnExhausted -ProjectRoot $ProjectRoot -TurnId $turnId `
                    -ContentHash $contentHash -HostKind $HostKind -SourceEvent $SourceEvent)
        }
        catch { $exhausted = $true }
        if ($exhausted) { return }
    }
    # Co-review round 1 (iteration 002): a message recorded before the message-ID key existed is history under the old
    # key, and the turn end's first pass after an update must not record it again. Fails closed, like the check above.
    if (-not [string]::IsNullOrWhiteSpace($MessageId) -and (([string]$SourceEvent).Trim().ToLowerInvariant() -in @('stop', 'stop-transcript')) -and
        (Get-Command Test-SpecrewLegacyTurnRecorded -ErrorAction SilentlyContinue)) {
        $legacy = $true
        try {
            $legacyTurnId = [string](Get-SpecrewTypedTurnIdentity -Response $Response -HostKind $HostKind `
                    -SourceEvent $SourceEvent -TurnPosition $TurnPosition -TurnArrival $TurnArrival)
            # Co-review round 4: an old record matched on time alone vouches for this message only if it recorded the
            # same kind of act, so the check is told which writer records this phrase.
            $expectedWriter = ''
            if (Get-Command Get-SpecrewTypedAuthorityShape -ErrorAction SilentlyContinue) {
                $legacyShape = Get-SpecrewTypedAuthorityShape -Text $Response
                if ($null -ne $legacyShape) {
                    $expectedWriter = switch ([string]$legacyShape.Kind) {
                        'pause-decision' { 'Write-SpecrewPauseDecisionAuthorization' }
                        'allowance-reset' { 'Write-SpecrewAllowanceResetAuthorization' }
                        'coverage-deferral' { 'Write-SpecrewCoverageDeferralAuthorization' }
                        'partial-review-signoff' { 'Write-SpecrewReviewSignoffOverrideAuthorization' }
                        'workshop-repair' { 'Write-SpecrewWorkshopRepairAuthorization' }
                        default { '' }
                    }
                }
                # Feature 203 T008 step (iii): a review stop line (allow reviewer, defer/drop/fix finding) is recorded by
                # the stop-answer writer.
                elseif ((Get-Command Get-SpecrewStopAnswerShape -ErrorAction SilentlyContinue) -and $null -ne (Get-SpecrewStopAnswerShape -Text $Response)) {
                    $expectedWriter = 'Write-SpecrewStopAnswerAuthorization'
                }
                # Feature 207 E187c: a typed item deferral is recorded by its own writer.
                elseif ((Get-Command Get-SpecrewItemDeferralShape -ErrorAction SilentlyContinue) -and $null -ne (Get-SpecrewItemDeferralShape -Text $Response)) {
                    $expectedWriter = 'Write-SpecrewItemDeferralAuthorization'
                }
            }
            $legacy = [bool](Test-SpecrewLegacyTurnRecorded -ProjectRoot $ProjectRoot -LegacyTurnId $legacyTurnId `
                    -ContentHash $contentHash -HostKind $HostKind -SinceUtc $TurnArrival -ExpectedWriter $expectedWriter)
        }
        catch { $legacy = $true }
        if ($legacy) { return }
    }
    # W70 / round-27 finding, reported BLOCKING: RESERVE BEFORE MINTING, SO A LIMIT THAT CANNOT BE
    # RECORDED IS A LIMIT THAT REFUSES.
    #
    # The registration used to run AFTER the writers, piped to Out-Null with its exceptions swallowed -
    # the report-don't-control shape this session has corrected four times, reintroduced in my own fix
    # for it. If the ledger could not be appended the approval existed and the turn was never marked,
    # so the next Stop re-offered it and the one-turn rule silently stopped applying. A limit that
    # quietly stops limiting is worse than none, because the ledger still looks like one.
    #
    # Reserving first makes the failure unmissable by construction: no ledger line, no mint. The cost
    # is a reservation line for turns that mint nothing, which is a bounded, auditable price for a
    # control that cannot be switched off by a full disk.
    if (-not [string]::IsNullOrWhiteSpace($turnId)) {
        if (-not (Get-Command Register-SpecrewExhaustedTurn -ErrorAction SilentlyContinue)) { return }
        $reserved = $false
        try {
            $reserved = [bool](Register-SpecrewExhaustedTurn -ProjectRoot $ProjectRoot -TurnId $turnId `
                    -HostKind $HostKind -SourceEvent $SourceEvent -MintedWriters '' -ContentHash $contentHash `
                    -SessionId $SessionId -Identity $identityKind -TurnOrigin $TurnOrigin -PromptEvent $PromptEvent -TranscriptPath $TranscriptPath -MessageId $MessageId -NowUtc $NowUtc)
        }
        catch { $reserved = $false }
        if (-not $reserved) {
            # Iteration review round D finding 2 (FR-026): NO RESERVATION, NO MINT - AND THE HUMAN IS TOLD. The refusal stays;
            # an authority phrase whose turn could not be recorded is reported as not saved, through the same journal the
            # other not-recorded reasons use, and said at the next message. A withdrawal is not reported as 'approved
            # nothing'; it has its own path below, which a failed reservation never reaches.
            if (-not $formEmpty -and (Get-Command Get-SpecrewTypedAuthorityShape -ErrorAction SilentlyContinue) -and
                (Get-Command Write-SpecrewAuthorityNotRecordedReport -ErrorAction SilentlyContinue)) {
                try {
                    $unreservedShape = Get-SpecrewTypedAuthorityShape -Text $Response
                    if ($null -eq $unreservedShape -and (Get-Command Get-SpecrewStopAnswerShape -ErrorAction SilentlyContinue) -and
                        $null -ne (Get-SpecrewStopAnswerShape -Text $Response)) {
                        $unreservedShape = [pscustomobject]@{ Kind = 'stop-answer'; Retype = ((([string]$Response).Trim()) -split '\r?\n')[0].Trim() }
                    }
                    if ($null -ne $unreservedShape -and [string]$unreservedShape.Kind -cne 'approval-withdrawal') {
                        $null = Write-SpecrewAuthorityNotRecordedReport -ProjectRoot $ProjectRoot -Shape $unreservedShape -EntryKey $turnId -HostKind $HostKind `
                            -SessionId $SessionId -Reason 'not-saved' -NowUtc $NowUtc
                    }
                }
                catch { $null = $_ }
            }
            return
        }
    }
    # A message with nothing typed outside its pastes is reserved and records nothing, the withdrawal included.
    if ($formEmpty) { return }
    $mintedBy = [System.Collections.Generic.List[string]]::new()
    $writerFailed = $false
    # Feature 203 T004 (FR-014, FR-018; DA-1 option B): ONE ACT PER TYPED TURN. The turn used to be offered to every
    # writer, each applying its own reading rules; now the classifier reads it once, against what waits, and only the
    # act it derives reaches the one writer for that kind. A boundary verdict is recorded by the verdict capture and a
    # workshop reply by the receipt, each from the same reading.
    $act = $null
    if ($mintedBy.Count -eq 0 -and -not $formRefused -and -not $originRefused -and (Get-Command Resolve-SpecrewTypedAct -ErrorAction SilentlyContinue)) {
        $origin = if (-not [string]::IsNullOrWhiteSpace($TurnOrigin)) { $TurnOrigin.Trim() } elseif ((([string]$SourceEvent).Trim().ToLowerInvariant()) -in @('stop', 'stop-transcript')) { 'typed-user' } else { 'unknown' }
        $turnRecord = [pscustomobject]@{
            host = ([string]$HostKind).Trim().ToLowerInvariant(); message_id = [string]$MessageId
            message_identity = $(if (([string]$MessageIdentity).Trim() -cin @('stand-in', 'position-key')) { ([string]$MessageIdentity).Trim() } else { 'declared' }); origin = $origin; text = $receivedResponse
        }
        # Co-review round 8: the classifier keys the act as this router reserved it (a second message with the same id and
        # text is keyed by its own prompt event).
        if ($identityKind -ceq 'typed-act' -and -not [string]::IsNullOrWhiteSpace($turnId)) { $turnRecord | Add-Member -NotePropertyName act_identity -NotePropertyValue $turnId }
        try {
            $typedPending = Get-SpecrewTypedActPendingState -ProjectRoot $ProjectRoot
            $act = Resolve-SpecrewTypedAct -Turn $turnRecord -Pending $typedPending -RecordedIdentities (Get-SpecrewTypedActRecordedIdentities -ProjectRoot $ProjectRoot)
            if ([string]$act.Kind -cnotin @('none', 'boundary-verdict', 'workshop-reply')) {
                $writerName = Get-SpecrewTypedActWriterName -Act $act
                $written = Invoke-SpecrewTypedActSink -ProjectRoot $ProjectRoot -Act $act -Text $Response -HostKind $HostKind -SourceEvent $SourceEvent -NowUtc $NowUtc
                if ($null -ne $written) { [void]$mintedBy.Add($writerName); $script:SpecrewTypedAuthorityLastCapture = $written }
            }
        }
        catch { $writerFailed = $true }
    }
    # Feature 203 T006 (FR-026; B4F-151): A STANDALONE PHRASE THAT RECORDED NOTHING IS SAID, WITH ITS OWN REASON, IN THIS TURN.
    # The classifier names why (its Report flag); nothing read it here, so a stop answer with no review stop waiting, a
    # deferral with no destination, an answer no writer records yet and a form that could not be read all went unsaid. The
    # boundary verdict is the verdict capture's to report (Get-SpecrewVerdictCaptureDisclosure), `not-standalone` has its own
    # one-line refusal below, `already-recorded` is not a loss, and an unconfirmed origin and a failed writer are reported
    # by their own blocks.
    if ($mintedBy.Count -eq 0 -and -not $writerFailed -and -not $originRefused -and -not [string]::IsNullOrWhiteSpace($turnId) -and
        (Get-Command Write-SpecrewAuthorityNotRecordedReport -ErrorAction SilentlyContinue)) {
        try {
            $typedLine = ((([string]$receivedResponse).Trim()) -split '\r?\n')[0].Trim()
            $rawShape = Get-SpecrewTypedAuthorityShape -Text ([string]$receivedResponse).Trim()
            $rawStop = if (Get-Command Get-SpecrewStopAnswerShape -ErrorAction SilentlyContinue) { Get-SpecrewStopAnswerShape -Text ([string]$receivedResponse).Trim() } else { $null }
            $nrReason = ''; $nrShape = $null
            if ($formUnreadable) {
                if ($null -ne $rawShape -and [string]$rawShape.Kind -cne 'approval-withdrawal') { $nrReason = 'form-unreadable'; $nrShape = $rawShape }
                elseif ($null -ne $rawStop) { $nrReason = 'form-unreadable'; $nrShape = [pscustomobject]@{ Kind = 'stop-answer'; Retype = $typedLine } }
            }
            elseif ($null -ne $act -and [string]$act.Kind -ceq 'none' -and [bool]$act.Report -and [string]$act.Shape -cne 'boundary-verdict' -and
                [string]$act.Reason -cnotin @('not-standalone', 'already-recorded', 'origin-unconfirmed')) {
                $nrReason = [string]$act.Reason
                $nrShape = if ($null -ne $rawShape) { $rawShape } else { [pscustomobject]@{ Kind = $(if ([string]::IsNullOrWhiteSpace([string]$act.Shape)) { 'stop-answer' } else { [string]$act.Shape }); Retype = $typedLine } }
                if ($nrReason -ceq 'missing-destination') {
                    # Feature 207 E187c: an item deferral's line keeps its own kind, so it is said as deferring an item.
                    $nrKind = if ([string]$act.Shape -ceq 'item-deferral') { 'item-deferral' } else { 'stop-answer' }
                    $nrShape = [pscustomobject]@{ Kind = $nrKind; Retype = ('{0} to <destination>' -f (($typedLine.TrimEnd('.').Trim()) -replace '(?i)\s+to$', '')) }
                }
            }
            elseif ($null -ne $act -and [string]$act.Kind -cnotin @('none', 'boundary-verdict', 'workshop-reply') -and [string]$act.Answer -cne 'judgment' -and
                [string]::IsNullOrWhiteSpace((Get-SpecrewTypedActWriterName -Act $act))) {
                # Routed to what waits, and no writer records that kind yet (the review stop answers are T008's).
                $nrReason = 'no-writer'; $nrShape = [pscustomobject]@{ Kind = [string]$act.Kind; Retype = $typedLine }
            }
            elseif ($null -ne $act -and [string]$act.Kind -ceq 'stop-answer' -and [string]$act.Answer -cne 'judgment') {
                # Feature 203 T008 step (iii): routed to a stop, its writer exists, and it bound nothing (the stop closed or
                # could not be read when the line arrived). Received is not recorded, and the human is told so.
                # Feature 207 E100: said as no review stop waiting, in the stop line's own words.
                $nrReason = 'no-stop-waiting'; $nrShape = [pscustomobject]@{ Kind = 'stop-answer'; Retype = $typedLine }
            }
            if (-not [string]::IsNullOrWhiteSpace($nrReason)) {
                # Feature 207 E100: a stop line with no stop waiting names what does wait - the boundary crossing - so the human
                # knows where an answer is wanted. Read from the same pending state the classifier was given; nothing is bound.
                $waitingNow = ''
                if ($nrReason -ceq 'no-stop-waiting' -and (Get-Variable -Name typedPending -Scope Local -ErrorAction SilentlyContinue) -and $null -ne $typedPending -and
                    $typedPending.PSObject.Properties['Crossing'] -and $null -ne $typedPending.Crossing -and -not [string]::IsNullOrWhiteSpace([string]$typedPending.Crossing.To)) {
                    $waitingNow = ('the boundary crossing for {0} -> {1}' -f [string]$typedPending.Crossing.From, [string]$typedPending.Crossing.To)
                }
                $null = Write-SpecrewAuthorityNotRecordedReport -ProjectRoot $ProjectRoot -Shape $nrShape -EntryKey $turnId -HostKind $HostKind -SessionId $SessionId `
                    -Reason $nrReason -Typed $(if ($nrReason -ceq 'missing-destination') { $typedLine } else { '' }) -Waiting $waitingNow -NowUtc $NowUtc
            }
        }
        catch { $null = $_ }
    }
    if ($originRefused -and $TurnOrigin -ceq 'unknown' -and $mintedBy.Count -eq 0 -and -not [string]::IsNullOrWhiteSpace($turnId) -and
        (Get-Command Get-SpecrewTypedAuthorityShape -ErrorAction SilentlyContinue) -and (Get-Command Write-SpecrewAuthorityNotRecordedReport -ErrorAction SilentlyContinue)) {
        try {
            $unconfirmedShape = Get-SpecrewTypedAuthorityShape -Text $Response
            if ($null -ne $unconfirmedShape -and [string]$unconfirmedShape.Kind -cne 'approval-withdrawal') {
                Write-SpecrewAuthorityNotRecordedReport -ProjectRoot $ProjectRoot -Shape $unconfirmedShape -EntryKey $turnId -HostKind $HostKind `
                    -SessionId $SessionId -Reason 'origin-unconfirmed' -NowUtc $NowUtc | Out-Null
            }
        }
        catch { $null = $_ }
    }
    # Co-review round 2 (iteration 002): RECEIVED IS NOT SAVED. The reservation above proves the hook saw the message, and
    # the turn end on a single-path host reads it that way. When a writer threw and nothing was stored, the act is reported
    # here, by the path that knows it failed, and said at the next message - never left as a reservation that reads as
    # recorded.
    if ($writerFailed -and $mintedBy.Count -eq 0 -and -not [string]::IsNullOrWhiteSpace($turnId) -and
        (Get-Command Get-SpecrewTypedAuthorityShape -ErrorAction SilentlyContinue) -and (Get-Command Write-SpecrewAuthorityNotRecordedReport -ErrorAction SilentlyContinue)) {
        try {
            $failedShape = Get-SpecrewTypedAuthorityShape -Text $Response
            if ($null -ne $failedShape) {
                Write-SpecrewAuthorityNotRecordedReport -ProjectRoot $ProjectRoot -Shape $failedShape -EntryKey $turnId -HostKind $HostKind `
                    -SessionId $SessionId -Reason 'not-saved' -NowUtc $NowUtc | Out-Null
            }
        }
        catch { $null = $_ }
    }
    # PRED-BETA4-022 (B4F-065): a turn that minted NOTHING because its first line was an authority phrase
    # and the message went on - a pasted transcript, a block of notes - is disclosed here, once for the
    # turn, whichever writer refused it. Silent refusal is what let a 136-line paste pass unremarked
    # until it was minted; a refusal that speaks names the one-line retype.
    if ($mintedBy.Count -eq 0 -and (Get-Command Get-SpecrewAuthorityMultiLineRefusal -ErrorAction SilentlyContinue) -and
        (Get-Command Write-SpecrewAuthorityMultiLineDrop -ErrorAction SilentlyContinue)) {
        try {
            $refusal = Get-SpecrewAuthorityMultiLineRefusal -Text $receivedResponse -HostKind $HostKind
            if ($null -ne $refusal) {
                # A store older than T012 has no -TurnIdentity; the refusal is still journaled, without the turn.
                $dropArgs = @{ ProjectRoot = $ProjectRoot; Refusal = $refusal; HostKind = $HostKind; SourceEvent = $SourceEvent; NowUtc = $NowUtc }
                if ((Get-Command Write-SpecrewAuthorityMultiLineDrop).Parameters.ContainsKey('TurnIdentity')) { $dropArgs['TurnIdentity'] = [string]$turnId }
                Write-SpecrewAuthorityMultiLineDrop @dropArgs | Out-Null
            }
        }
        catch { $null = $_ }
    }
    # W71: OBSERVE the second channel, do not block it. If another channel already minted this content
    # on this host, that is the bounded residual the ruling accepts - at most two mints from one typed
    # act - and it is recorded so its rate can be measured rather than assumed.
    #
    # Co-review round 1 (iteration 002): not under a message-ID key. One message has one key there, so another
    # channel's mint of the same text is a different message, and the observation would record a double mint
    # that did not happen (it did, on the maintainer's round-1 approval, against a phrase typed days earlier).
    if ($mintedBy.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace($contentHash) -and [string]::IsNullOrWhiteSpace($MessageId) -and
        (Get-Command Get-SpecrewCrossChannelMint -ErrorAction SilentlyContinue)) {
        try {
            $prior = Get-SpecrewCrossChannelMint -ProjectRoot $ProjectRoot -ContentHash $contentHash `
                -HostKind $HostKind -SourceEvent $SourceEvent
            if ($null -ne $prior -and (Get-Command Write-SpecrewCrossChannelMintObservation -ErrorAction SilentlyContinue)) {
                Write-SpecrewCrossChannelMintObservation -ProjectRoot $ProjectRoot -TurnId $turnId `
                    -ContentHash $contentHash -HostKind $HostKind -SourceEvent $SourceEvent `
                    -PriorTurnId ([string]$prior.turn_id) -PriorSourceEvent ([string]$prior.source_event) `
                    -MintedWriters ($mintedBy -join ',') -NowUtc $NowUtc | Out-Null
            }
        }
        catch { $null = $_ }
    }
    # Phase two: record WHAT minted, which is what the observation above reads.
    if ($mintedBy.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace($turnId) -and
        (Get-Command Register-SpecrewExhaustedTurn -ErrorAction SilentlyContinue)) {
        try {
            Register-SpecrewExhaustedTurn -ProjectRoot $ProjectRoot -TurnId $turnId -HostKind $HostKind `
                -SourceEvent $SourceEvent -MintedWriters ($mintedBy -join ',') -ContentHash $contentHash `
                -SessionId $SessionId -Identity $identityKind -PromptEvent $PromptEvent -TranscriptPath $TranscriptPath -MessageId $MessageId -NowUtc $NowUtc | Out-Null
        }
        catch { $null = $_ }
    }
}

function Update-SpecrewRollingHandover {
    # F-174 iter-9.1: THE single handover-save orchestration. Every trigger source - the Stop hook, the
    # PostToolUse hook, and the design-workshop skill - calls THIS; none re-implement the save. It resolves
    # the current feature/boundary/host from committed session state (+ the branch fallback for the
    # anchorless workshop window), runs the material-change gate (so it is cheap to call on EVERY tool call),
    # computes the git/fs delta, authors the MECHANICAL sections (accumulating "What I just did" newest-first
    # across the boundary window, reset on a boundary change), writes via the atomic writer, and records a
    # true-empty hollow. Composes ClassificationEngine (Test-SpecrewHandoverMaterialChange) +
    # ProjectMetadataAccessor (Resolve-SpecrewBranchFeatureRef, Get-SpecrewSessionDelta) - all co-loaded by
    # the caller. Returns a result object; callers stay fail-open. (F-174 iter-9.1.)
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string] $ProjectRoot,
        [Parameter()][AllowNull()][string] $HostKind,                 # authoritative current host (--host-kind); else resolved
        [Parameter()][string] $Source = 'stop',                       # trigger label: stop | agentStop | PostToolUse | workshop
        [Parameter()][string] $NowUtc = ((Get-Date).ToUniversalTime().ToString('o')),
        [Parameter()][AllowNull()][string] $TranscriptPath = $null,   # F-174 iter-10 (T002): host transcript_path for conversation capture
        [Parameter()][AllowNull()][string] $LastAssistantMessage = $null,
        [Parameter()][AllowNull()][string] $LastUserMessage = $null,
        [Parameter()][AllowNull()][string] $TurnOrigin = $null,       # Feature 202 (FR-006): typed-user | host-injected | unknown, from the dispatcher
        [Parameter()][AllowNull()][string] $SessionId = $null,        # Feature 202 (co-review round 2): binds the recovery question to the session asked
        # Feature 202 iteration 002, T017 (FR-027, DA-2): the host's ID for the prompt's message (prompt events only),
        # and whether the host binding declares one at all: 'declared', 'none', or empty from a caller that predates it.
        [Parameter()][AllowNull()][string] $MessageId = $null,
        [Parameter()][AllowNull()][string] $MessageIdentity = $null,
        # Co-review round 8 (T004): this prompt event's own id, printed in the hook's output (prompt events only).
        [Parameter()][AllowNull()][string] $PromptEvent = $null,
        # Feature 207 iteration 003 T023 (FR-102): what the dispatcher says of the host's binding at a prompt event - 'shown'
        # when the host shows Specrew's lines to the human, 'carried' when it does not. Empty from any other caller.
        [Parameter()][AllowNull()][string] $HumanLine = $null
    )

    $getProp = {
        param($o, $n)
        if ($null -eq $o) { return $null }
        $p = $o.PSObject.Properties[$n]
        if ($p) { return $p.Value } else { return $null }
    }

    # Current context from the committed session state. (F-174 iter-10: T002 adds best-effort transcript
    # capture and T003 surfaces the authorized gate + workshop phase - all read from this same committed state.)
    $feature = $null; $boundary = $null; $fromHost = 'host'
    $lastAuthBoundary = $null; $lastVerdict = $null
    $ctxPath = Join-Path $ProjectRoot '.specrew/start-context.json'
    if (Test-Path -LiteralPath $ctxPath) {
        try {
            $ctx = Get-Content -LiteralPath $ctxPath -Raw | ConvertFrom-Json
            $ss = & $getProp $ctx 'session_state'
            $feature = & $getProp $ss 'feature_ref'
            # HOST is read FIRST: it must never be lost to a later throw in this try (a caller that did
            # not co-load the canonical boundary reader used to blow past this line via the catch, so the
            # committed host was skipped and env detection wrongly won - the WorkshopHostDetection (d)
            # regression that shipped red CI from 2026-07-01).
            $h = & $getProp $ss 'host'; if ([string]::IsNullOrWhiteSpace($h)) { $h = & $getProp $ctx 'host' }
            if (-not [string]::IsNullOrWhiteSpace($h)) { $fromHost = [string]$h }
            # working boundary via the CANONICAL v1/v2-tolerant reader (was session_state.boundary_type only ->
            # $null on a v2 start-context; the boundary:null half of the hollow-handover symptom). GUARDED:
            # when a caller has not co-loaded the reader, fall back to the v1 field rather than throwing.
            $boundary = if (Get-Command -Name 'Get-SpecrewStartContextBoundary' -ErrorAction SilentlyContinue) {
                Get-SpecrewStartContextBoundary -StartContext $ctx
            }
            else { & $getProp $ss 'boundary_type' }
            # T003: the AUTHORIZED gate (deterministic governance state, not agent behavior) - DISTINCT from
            # session_state.boundary_type (the WORKING position above). last_authorized_boundary + the richest
            # human-legible proof from verdict_history[-1].
            $be = & $getProp $ctx 'boundary_enforcement'
            if ($null -ne $be) {
                $effectiveBe = $be
                if (Get-Command -Name 'Get-SpecrewBoundaryEnforcementState' -ErrorAction SilentlyContinue) {
                    $enforcementRead = Get-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot
                    if ($null -ne $enforcementRead.EffectiveState -and $enforcementRead.Issues.Count -eq 0) {
                        $effectiveBe = [pscustomobject]$enforcementRead.EffectiveState
                    }
                }
                $lab = & $getProp $effectiveBe 'last_authorized_boundary'
                if (-not [string]::IsNullOrWhiteSpace($lab)) { $lastAuthBoundary = [string]$lab }
                $vhArr = @(& $getProp $effectiveBe 'verdict_history')
                if ($vhArr.Count -gt 0) {
                    $lastV = $vhArr[$vhArr.Count - 1]
                    $vtext = & $getProp $lastV 'verdict_text'
                    if (-not [string]::IsNullOrWhiteSpace($vtext)) {
                        $lastVerdict = [string]$vtext
                        $vhuman = & $getProp $lastV 'authorizing_human'
                        $vcommit = & $getProp $lastV 'auth_commit_hash'
                        if (-not [string]::IsNullOrWhiteSpace($vhuman)) { $lastVerdict += " by $vhuman" }
                        if (-not [string]::IsNullOrWhiteSpace($vcommit)) { $lastVerdict += " @$vcommit" }
                    }
                }
            }
        }
        catch { $null = $_ }
    }
    # Anchorless workshop window: resolve the feature from the branch so the handover is surfaceable (T050).
    if ([string]::IsNullOrWhiteSpace([string]$feature)) { $feature = Resolve-SpecrewBranchFeatureRef -ProjectRoot $ProjectRoot }
    # T004: when neither the trigger nor the committed session-state named a host (the pre-specify workshop
    # refresh, where the anchor is not yet committed), detect the LIVE host from its env signals before
    # falling back to the literal 'host' sentinel. Only fills the gap (runs when $fromHost is still 'host'),
    # so it never overrides a known session-state host; --host-kind below still wins as the authoritative source.
    if ($fromHost -eq 'host') {
        $envHost = Get-SpecrewRuntimeHostFromEnv
        if (-not [string]::IsNullOrWhiteSpace($envHost)) { $fromHost = $envHost }
    }
    # The trigger passes the authoritative host; prefer it over the start-context value or the 'host' default.
    if (-not [string]::IsNullOrWhiteSpace($HostKind)) { $fromHost = $HostKind }

    if ($Source -in @('UserPromptSubmit', 'userPromptSubmit', 'user-prompt-submit', 'PreInvocation', 'preInvocation', 'pre-invocation')) {
        # Feature 203 T004 (FR-016; maintainer's decision 2026-11-04, option 1): Cursor and Antigravity send no message id,
        # and their bindings declare the prompt event's own position key from feature 202 as the substitute. It is
        # computed once, here, so the router, the receipt and the verdict capture cite one key for this message. One
        # prompt event per message is an unverified assumption on those hosts, so a second event with the same session
        # and text inside the window is this message again and records nothing (Request-SpecrewPromptRepeatClaim).
        if (([string]$MessageIdentity).Trim() -ceq 'position-key' -and [string]::IsNullOrWhiteSpace($MessageId) -and
            -not [string]::IsNullOrWhiteSpace($LastUserMessage) -and (Get-Command Get-SpecrewTypedTurnIdentity -ErrorAction SilentlyContinue)) {
            $firstEvent = $true
            if (Get-Command Request-SpecrewPromptRepeatClaim -ErrorAction SilentlyContinue) {
                $firstEvent = [bool](Request-SpecrewPromptRepeatClaim -ProjectRoot $ProjectRoot -SessionId $SessionId -Text $LastUserMessage -NowUtc $NowUtc)
            }
            if (-not $firstEvent) {
                return [pscustomobject]@{ wrote = $false; reason = 'prompt-submit-repeat'; source = $Source; feature = $feature; boundary = $boundary; disclosure = $null }
            }
            try {
                $MessageId = [string](Get-SpecrewTypedTurnIdentity -Response $LastUserMessage -HostKind $fromHost -SourceEvent $Source `
                        -TurnPosition 'prompt-entry' -TurnArrival $NowUtc)
            }
            catch { $MessageId = '' }
        }
        # W66 / round-24 finding (DRIFT-199-I001-138): the six hand-written writer blocks that used to
        # stand here are one call now, because the Stop backstop's copy of the same list had drifted
        # from this one and nobody could see it from either side.
        # A prompt event IS one arrival, so the event's own clock is its arrival and there is no
        # position to speak of. A second submit of the same text is a second event with a later clock,
        # which is a second act - correctly.
        Invoke-SpecrewTypedAuthorityCapture -ProjectRoot $ProjectRoot -Response $LastUserMessage `
            -HostKind $fromHost -SourceEvent $Source -NowUtc $NowUtc `
            -TurnPosition 'prompt-entry' -TurnArrival $NowUtc -MessageId $MessageId -SessionId $SessionId -TurnOrigin $TurnOrigin -MessageIdentity $MessageIdentity -PromptEvent $PromptEvent -TranscriptPath $TranscriptPath
        $promptActKey = [string]$script:SpecrewTypedAuthorityLastKey
        $promptCapture = $script:SpecrewTypedAuthorityLastCapture
        # Feature 207 E187c: a typed item deferral captured earlier is written to the ledger once its message can be checked (the
        # prompt hook runs before the host records the message, so the turn end and the next message both run this).
        $landingOutcomes = @()
        if (Get-Command Invoke-SpecrewItemDeferralLanding -ErrorAction SilentlyContinue) {
            # Feature 207 iteration 003 T027 (FR-108): the capture this same step has just made is not looked up here. The host
            # has not written its message yet; the turn end lands it.
            $justCaptured = if ($null -ne $promptCapture -and $promptCapture.PSObject.Properties['fact_type'] -and [string]$promptCapture.fact_type -ceq 'item-deferral' -and
                $promptCapture.PSObject.Properties['turn_identity']) { [string]$promptCapture.turn_identity } else { '' }
            try { $landingOutcomes = @(Invoke-SpecrewItemDeferralLanding -ProjectRoot $ProjectRoot -NowUtc $NowUtc -JustCapturedTurnIdentity $justCaptured) } catch { $landingOutcomes = @() }
        }
        # Feature 207 iteration 003 T023 (FR-102): a line captured here and written later is said to the agent in one
        # sentence, so that it does not go looking for it. For the agent only: the human is told when the line is written.
        $capturedSentence = ''
        if ($null -ne $promptCapture -and (Get-Command Get-SpecrewTypedLineCapturedSentence -ErrorAction SilentlyContinue)) {
            try { $capturedSentence = [string](Get-SpecrewTypedLineCapturedSentence -Fact $promptCapture -LandingOutcomes $landingOutcomes -HumanLine $HumanLine) } catch { $capturedSentence = '' }
        }
        # T017 (DA-2 condition 2): an approval an earlier turn end found not recorded on this host is said here,
        # once, in the turn the human reads.
        $notRecordedDisclosure = $null
        # Feature 207 iteration 003 T023 (FR-102): the lines among them that report something written, for the provider to mark as notes.
        $writtenLines = [System.Collections.Generic.List[string]]::new()
        if (Get-Command Get-SpecrewAuthorityNotRecordedDisclosure -ErrorAction SilentlyContinue) {
            try { $notRecordedDisclosure = Get-SpecrewAuthorityNotRecordedDisclosure -ProjectRoot $ProjectRoot -HostKind $fromHost -SessionId $SessionId -NowUtc $NowUtc -RecordedLines $writtenLines } catch { $notRecordedDisclosure = $null }
        }
        # The workshop RECEIPT is not one of them: it records that a phrase was seen, which is
        # evidence rather than authority, and it belongs only to the branch the human types into.
        $workshopDisclosure = $null
        # Feature 202 T004 (FR-009): an open reply-recording recovery question is answered first. A typed yes that
        # approves the recovery is used for that and nothing else - it is never also a workshop answer.
        $recoveryDisclosure = $null
        $recoveryAnswered = $false
        if (Get-Command Invoke-SpecrewReplyRecordingRecoveryIfApproved -ErrorAction SilentlyContinue) {
            try { $recoveryDisclosure = Invoke-SpecrewReplyRecordingRecoveryIfApproved -ProjectRoot $ProjectRoot -Response $LastUserMessage -NowUtc $NowUtc -TurnOrigin $TurnOrigin -SessionId $SessionId } catch { $recoveryDisclosure = $null }
            $recoveryAnswered = -not [string]::IsNullOrWhiteSpace([string]$recoveryDisclosure)
        }
        if (-not $recoveryAnswered -and (Get-Command Get-SpecrewReplyRecordingRecoveryAsk -ErrorAction SilentlyContinue)) {
            try { $recoveryDisclosure = Get-SpecrewReplyRecordingRecoveryAsk -ProjectRoot $ProjectRoot -NowUtc $NowUtc -SessionId $SessionId } catch { $recoveryDisclosure = $null }
        }
        if (-not $recoveryAnswered -and (Get-Command Write-SpecrewWorkshopAuthorityReceipt -ErrorAction SilentlyContinue) -and
            -not [string]::IsNullOrWhiteSpace($LastUserMessage)) {
            $receiptArgs = @{ ProjectRoot = $ProjectRoot; Response = $LastUserMessage; HostKind = $fromHost; SourceEvent = $Source; TurnOrigin = $TurnOrigin; SessionId = $SessionId }
            # T020 (FR-031): every receipt one message produces is bound to that message's ID.
            if ((Get-Command Write-SpecrewWorkshopAuthorityReceipt).Parameters.ContainsKey('MessageId')) { $receiptArgs['MessageId'] = $MessageId }
            # Feature 203 T013 (B5F-066): the receipt carries the typed turn the router reserved, for the sender check when used.
            if ((Get-Command Write-SpecrewWorkshopAuthorityReceipt).Parameters.ContainsKey('TurnIdentity') -and -not [string]::IsNullOrWhiteSpace($promptActKey)) { $receiptArgs['TurnIdentity'] = $promptActKey }
            # Feature 207 E84b: the host's transcript, so the reply is used only for the question that was on screen. Always
            # passed, empty too: empty is "the host named none", which the store answers for each host.
            if ((Get-Command Write-SpecrewWorkshopAuthorityReceipt).Parameters.ContainsKey('TranscriptPath')) { $receiptArgs['TranscriptPath'] = [string]$TranscriptPath }
            $receipt = Write-SpecrewWorkshopAuthorityReceipt @receiptArgs
            # T020 (FR-031, DA-4): a delegation says what it covered - every remaining lens, or only this one while others
            # are still open, with the phrase that covers them.
            if ($null -ne $receipt -and (Get-Command Get-SpecrewWorkshopDelegationLine -ErrorAction SilentlyContinue)) {
                try { $workshopDisclosure = Get-SpecrewWorkshopDelegationLine } catch { $workshopDisclosure = $null }
            }
            # Feature 207 E84b: a recorded answer says which question it was recorded for, so a wrong one is seen at once. A
            # delegation line already names its lenses; the line is added to it only when the question could not be checked.
            if ($null -ne $receipt -and (Get-Command Get-SpecrewWorkshopRecordedLine -ErrorAction SilentlyContinue)) {
                try {
                    $recordedLine = [string](Get-SpecrewWorkshopRecordedLine)
                    if ([string]::IsNullOrWhiteSpace([string]$workshopDisclosure)) { $workshopDisclosure = $recordedLine }
                    elseif ($recordedLine.Contains('could not check')) { $workshopDisclosure = ([string]$workshopDisclosure + "`n" + $recordedLine) }
                }
                catch { $null = $_ }
            }
            # PRED-BETA4-053: a confirmation the receipt could not bind is said here, in the turn, with the
            # remedy - not discovered later when the persist throws.
            if ($null -eq $receipt -and (Get-Command Get-SpecrewWorkshopReceiptDisclosure -ErrorAction SilentlyContinue)) {
                try { $workshopDisclosure = Get-SpecrewWorkshopReceiptDisclosure -ProjectRoot $ProjectRoot -Response $LastUserMessage } catch { $workshopDisclosure = $null }
            }
            # Feature 202 T004 (FR-007, FR-010): every other refused or degraded workshop reply is said in this turn
            # too, naming its actual cause and that the reply was not used. Ordinary conversation (no open workshop
            # question) yields no outcome worth saying, so it stays silent.
            if ($null -eq $receipt -and [string]::IsNullOrWhiteSpace([string]$workshopDisclosure) -and
                (Get-Command Get-SpecrewWorkshopReceiptOutcomeDisclosure -ErrorAction SilentlyContinue)) {
                try { $workshopDisclosure = Get-SpecrewWorkshopReceiptOutcomeDisclosure -Outcome (Get-SpecrewWorkshopLastReceiptOutcome) } catch { $workshopDisclosure = $null }
            }
            # FR-007: while reply recording is degraded, the affected turn says so and whether the reply was used. The
            # recovery question, when it is asked this turn, already says it, so the two are never both shown.
            if ([string]::IsNullOrWhiteSpace([string]$recoveryDisclosure) -and
                (Get-Command Get-SpecrewReplyRecordingDegradedDisclosure -ErrorAction SilentlyContinue)) {
                $degradedLine = $null
                try { $degradedLine = Get-SpecrewReplyRecordingDegradedDisclosure -ProjectRoot $ProjectRoot -Outcome (Get-SpecrewWorkshopLastReceiptOutcome) } catch { $degradedLine = $null }
                if (-not [string]::IsNullOrWhiteSpace([string]$degradedLine)) {
                    $workshopDisclosure = @(@([string]$workshopDisclosure, [string]$degradedLine) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }) -join "`n"
                }
            }
        }
        $captureOutcome = Invoke-SpecrewBoundaryVerdictCapture -ProjectRoot $ProjectRoot -TranscriptPath $TranscriptPath `
            -LastUserMessage $LastUserMessage -LastAuthorizedBoundary $lastAuthBoundary `
            -Source $Source -NowUtc $NowUtc -TurnOrigin $TurnOrigin -HostKind $fromHost -MessageId $MessageId -MessageIdentity $MessageIdentity -PromptActIdentity $promptActKey -SessionId $SessionId
        # FR-010 (T024): a verdict-shaped turn that did NOT authorize must say so HERE - the prompt entry is
        # where the phrase first appears, and the alternative is the human learning it from a recap two
        # retries later (DRIFT-199-I002-004, both instances the maintainer's own text).
        $disclosure = $null
        # Feature 203 T006 (FR-027): the lines the human must read in this turn, apart from what the crew is told.
        $verdictNotCaptured = $null
        $typedDisclosure = $null
        if ($null -eq $captureOutcome -or -not [bool]$captureOutcome.authorized) {
            $captureReason = if ($null -ne $captureOutcome) { [string]$captureOutcome.reason } else { '' }
            $captureDetail = if ($null -ne $captureOutcome -and $captureOutcome.PSObject.Properties['reason_detail']) { [string]$captureOutcome.reason_detail } else { '' }
            $disclosure = Get-SpecrewVerdictCaptureDisclosure -ProjectRoot $ProjectRoot -HumanText $LastUserMessage -NowUtc $NowUtc -Source $Source -CaptureReason $captureReason -CaptureDetail $captureDetail -HostKind $fromHost
            $verdictNotCaptured = $disclosure
        }
        elseif ((Get-Command Get-SpecrewVerdictCapturedDirective -ErrorAction SilentlyContinue)) {
            # B4F-086 / PRED-BETA4-042: a CAPTURED verdict says so in the turn and names the stage it began. The
            # boundary just paid is the ledger's newest authorization; the outcome object carries none.
            try {
                $justAuthorized = if ($captureOutcome.PSObject.Properties['authorized_boundary']) { [string]$captureOutcome.authorized_boundary } else { '' }
                if ([string]::IsNullOrWhiteSpace($justAuthorized) -and (Get-Command Get-SpecrewBoundaryEnforcementState -ErrorAction SilentlyContinue)) {
                    $enf = Get-SpecrewBoundaryEnforcementState -ProjectRoot $ProjectRoot
                    if ($null -ne $enf -and $null -ne $enf.EffectiveState) { $justAuthorized = [string]([pscustomobject]$enf.EffectiveState).last_authorized_boundary }
                }
                if (-not [string]::IsNullOrWhiteSpace($justAuthorized)) {
                    $disclosure = Get-SpecrewVerdictCapturedDirective -AuthorizedBoundary $justAuthorized -HostKind $fromHost
                }
            }
            catch { $null = $_ }
        }
        # PRED-BETA4-022: a typed authority (round approval, pause, reset, deferral) refused for continuing
        # past its line is said HERE too, in the turn, where the human reads - the drop journal and the
        # stderr line are the record, this is the disclosure.
        if ((Get-Command Get-SpecrewAuthorityMultiLineRefusal -ErrorAction SilentlyContinue) -and
            (Get-Command Get-SpecrewAuthorityMultiLineDisclosure -ErrorAction SilentlyContinue)) {
            try {
                $typedRefusal = Get-SpecrewAuthorityMultiLineRefusal -Text $LastUserMessage -HostKind $fromHost
                if ($null -ne $typedRefusal) {
                    $typedDisclosure = Get-SpecrewAuthorityMultiLineDisclosure -Refusal $typedRefusal
                    $disclosure = if ([string]::IsNullOrWhiteSpace([string]$disclosure)) { $typedDisclosure } else { ([string]$disclosure + "`n" + $typedDisclosure) }
                }
            }
            catch { $null = $_ }
        }
        if (-not [string]::IsNullOrWhiteSpace([string]$workshopDisclosure)) {
            $disclosure = if ([string]::IsNullOrWhiteSpace([string]$disclosure)) { $workshopDisclosure } else { ([string]$disclosure + "`n" + $workshopDisclosure) }
        }
        if (-not [string]::IsNullOrWhiteSpace([string]$recoveryDisclosure)) {
            $disclosure = if ([string]::IsNullOrWhiteSpace([string]$disclosure)) { $recoveryDisclosure } else { ([string]$disclosure + "`n" + $recoveryDisclosure) }
        }
        if (-not [string]::IsNullOrWhiteSpace([string]$notRecordedDisclosure)) {
            $disclosure = if ([string]::IsNullOrWhiteSpace([string]$disclosure)) { $notRecordedDisclosure } else { ([string]$disclosure + "`n" + $notRecordedDisclosure) }
        }
        if (-not [string]::IsNullOrWhiteSpace($capturedSentence)) {
            $disclosure = if ([string]::IsNullOrWhiteSpace([string]$disclosure)) { $capturedSentence } else { ([string]$disclosure + "`n" + $capturedSentence) }
        }
        $visible = @(@([string]$verdictNotCaptured, [string]$typedDisclosure, [string]$notRecordedDisclosure) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }) -join "`n"
        return [pscustomobject]@{ wrote = $false; reason = 'prompt-submit-verdict-capture'; source = $Source; feature = $feature; boundary = $boundary; disclosure = $disclosure; visible = $visible; noted = (@($writtenLines) -join "`n") }
    }

    # T003: the workshop phase, surfaced ONLY while in-flight (the pre-specify intake window); quiet otherwise.
    # Reads the SAME deterministic disk truth the bootstrap directive uses (Get-SpecrewWorkshopProgress);
    # guarded because the workshop-skill/test paths may not have co-loaded ProjectMetadataAccessor.
    $workshopDone = $null; $workshopRemaining = $null
    if (-not [string]::IsNullOrWhiteSpace([string]$feature) -and (Get-Command Get-SpecrewWorkshopProgress -ErrorAction SilentlyContinue)) {
        try {
            $wp = Get-SpecrewWorkshopProgress -ProjectRoot $ProjectRoot -FeatureRef ([string]$feature)
            if ($null -ne $wp -and $wp.in_flight) {
                $wd = @($wp.done); $wr = @($wp.remaining)
                if ($wd.Count -gt 0) { $workshopDone = ($wd -join ', ') }
                if ($wr.Count -gt 0) { $workshopRemaining = ($wr -join ', ') }
            }
        }
        catch { $null = $_ }
    }

    $handoverDir = Join-Path $ProjectRoot '.specrew/handover'

    # Material-change gate (the call-cheapness guarantee - PostToolUse fires on every tool call): refresh only
    # when the boundary moved OR there is a tracked-file change since the last write.
    $existing = Get-SpecrewRollingHandover -HandoverDir $handoverDir -NowUtc $NowUtc
    $lastBoundary = if ($null -ne $existing) { $existing.active_boundary } else { $null }
    $hasChange = $false
    # Prop-145 round-6 (HIGH, write-path half of Finding 1): this `git status` is the HOTTER instance of the
    # parent-repo-scan defect - it fires on EVERY PostToolUse, not once per session-start. Gate it on the SAME
    # repo-root check Get-SpecrewSessionDelta uses: from a nested / non-repo root under a parent git repo or
    # worktree, an ungated `git status` walks the whole parent tree (unbounded -> hangs the hook; try/catch
    # cannot bound a hung process) AND would report the PARENT'S dirty files as this project's change. Not a
    # repo root -> no tracked change to detect here (consistent with the empty Get-SpecrewSessionDelta below).
    # iter-007 fix: subtree-scoped material-change detection (was gated on is-repo-ROOT, so a project NESTED in a
    # larger repo always saw "no change" -> the hollow handover / no re-orientation). InWorkTree keeps the
    # parent-scan fail-safe; `-- .` confines this (hotter, per-PostToolUse) status to $ProjectRoot's subtree.
    $changeScope = Get-SpecrewGitScanScope -ProjectRoot $ProjectRoot
    if ($changeScope.InWorkTree) {
        # ':(exclude).specrew' - the handover/runtime dir this very function writes must never count as
        # the material change (self-trigger: the untracked .specrew seed made EVERY nested PostToolUse
        # "material", and the parent-scan pin in WritePathRepoRootGate red since the iter-007 scoped-scan
        # change). Materiality means the USER changed something; Specrew's own runtime churn does not.
        # Feature 203 T025: the hook run's one git snapshot lists the same scope (`-- .`, every untracked file); a change
        # is any entry outside the project's .specrew, which is what the exclude pathspec below asks git for.
        $changeSnapshot = if (Get-Command -Name 'Get-SpecrewHookGitSnapshot' -ErrorAction SilentlyContinue) { Get-SpecrewHookGitSnapshot -ProjectRoot $ProjectRoot } else { $null }
        if ($null -ne $changeSnapshot -and [bool]$changeSnapshot.status_ok) {
            # Feature 207 round 2 sweep: schema 2 carries the shared reader's entries; each path is git's own, never re-parsed.
            # The prefix as git gave it, never trimmed or rewritten (feature 207 round 5 sweep, D): trimmed, a project under
            # ' lead café' matched no path and its own .specrew writes counted as the user's change.
            $changePrefix = [string]$changeSnapshot.prefix
            $hasChange = @(@($changeSnapshot.status_entries) | Where-Object {
                    $entryPath = [string]$_.path
                    if ($changePrefix -and $entryPath.StartsWith($changePrefix, [System.StringComparison]::Ordinal)) { $entryPath = $entryPath.Substring($changePrefix.Length) }
                    -not ($entryPath -ceq '.specrew' -or $entryPath.StartsWith('.specrew/', [System.StringComparison]::Ordinal))
                }).Count -gt 0
        }
        else {
            try { $st = (& git -C $ProjectRoot status --porcelain -- . ':(exclude).specrew' 2>$null); $hasChange = -not [string]::IsNullOrWhiteSpace(($st -join "`n")) } catch { $null = $_ }
        }
    }
    $mc = Test-SpecrewHandoverMaterialChange -CurrentBoundary $boundary -LastBoundary $lastBoundary -HasTrackedChange $hasChange -HandoverExists ($null -ne $existing)
    # Prop-145 round-4 (HIGH): a conversation-only turn (clean tree, same boundary) is NOT a git/boundary "material
    # change", but it IS new context that T002 promises to capture. END-OF-TURN events (Stop/agentStop/stop) fire
    # once per turn, so refresh on them regardless - capturing the latest transcript tail + recorded_at. PostToolUse
    # (per-tool-call) and the workshop refresh STAY gated (the call-cheapness guarantee). The activity-bullet logic
    # below stays delta-gated so a no-delta refresh never flushes real work out of the 6-bullet window.
    $isEndOfTurn = $Source -in @('Stop', 'agentStop', 'stop')
    if (-not $mc.material -and -not $isEndOfTurn) { return [pscustomobject]@{ wrote = $false; reason = $mc.reason; source = $Source; feature = $feature; boundary = $boundary } }
    $refreshReason = if ($mc.material) { $mc.reason } else { 'end-of-turn conversation refresh (no git/boundary delta)' }

    $head = ''
    $headSnapshot = if (Get-Command -Name 'Get-SpecrewHookGitSnapshot' -ErrorAction SilentlyContinue) { Get-SpecrewHookGitSnapshot -ProjectRoot $ProjectRoot } else { $null }
    if ($null -ne $headSnapshot -and [bool]$headSnapshot.head_ok) { $head = ([string]$headSnapshot.head_short).Trim() }
    else { try { $head = ([string](& git -C $ProjectRoot rev-parse --short HEAD 2>$null)).Trim() } catch { $null = $_ } }
    $sinceCommit = if ($null -ne $existing) { [string]$existing.from_commit } else { $null }
    $delta = Get-SpecrewSessionDelta -ProjectRoot $ProjectRoot -SinceCommit $sinceCommit

    $featureLabel = if ([string]::IsNullOrWhiteSpace([string]$feature)) { '(no active feature)' } else { [string]$feature }
    $boundaryLabel = if ([string]::IsNullOrWhiteSpace([string]$boundary)) { '(pre-boundary / workshop)' } else { [string]$boundary }

    # One activity line for THIS refresh, accumulated newest-first across the boundary window. Lead with the
    # user's REAL changed files; the Specrew-managed scaffolding is noted by count, never listed (dogfood:
    # the ~53 managed paths were drowning the real work + filling the file cap).
    $userShownList = @($delta.user_files)
    $userShown = if ($userShownList.Count -gt 0) { ($userShownList -join ', ') } else { '(none)' }
    if (([int]$delta.user_file_count) -gt $userShownList.Count) { $userShown = "$userShown, +more" }
    $managedNote = if (([int]$delta.managed_file_count) -gt 0) { (" (+{0} Specrew-managed)" -f $delta.managed_file_count) } else { '' }
    $fileNote = " [$userShown]$managedNote"
    $commitNote = if ($delta.new_commit_count -gt 0) { ("; {0} new commit(s): {1}" -f $delta.new_commit_count, ((@($delta.new_commits)) -join ' | ')) } else { '' }
    $stamp = if ($NowUtc.Length -ge 19) { ($NowUtc.Substring(0, 19) + 'Z') } else { $NowUtc }
    $stopBullet = ("- [{0}] ({1}) {2} changed user file(s){3}; HEAD {4} ({5}){6}" -f $stamp, $Source, $delta.user_file_count, $fileNote, $delta.head_short, $delta.head_subject, $commitNote)

    $activityTitle = 'What I just did (last 3-5 turns or last boundary work)'
    $priorBullets = @()
    if ($null -ne $existing -and ([string]$existing.active_boundary -eq [string]$boundary) -and $existing.sections -and $existing.sections.Contains($activityTitle)) {
        $prev = [string]$existing.sections[$activityTitle]
        if (-not [string]::IsNullOrWhiteSpace($prev) -and $prev -notlike '(placeholder*') {
            $priorBullets = @($prev -split "`n" | Where-Object { $_ -match '^\s*-\s' })
        }
    }
    # Only PREPEND a new activity bullet when this refresh did REAL work (changed user files or new commits). A
    # no-delta end-of-turn refresh (a pure analysis/conversation turn) carries the prior bullets forward UNCHANGED,
    # so a run of conversation-only turns cannot flush the last real-work bullet out of the 6-bullet window with
    # "0 changed" noise (Prop-145 round-4). With nothing prior + no real work, the single bullet is the floor.
    $hasRealWork = (([int]$delta.user_file_count) -gt 0) -or (([int]$delta.new_commit_count) -gt 0)
    $activity = if ($hasRealWork) {
        ((@($stopBullet) + $priorBullets) | Select-Object -First 6) -join "`n"
    }
    elseif ($priorBullets.Count -gt 0) {
        (@($priorBullets) | Select-Object -First 6) -join "`n"
    }
    else {
        $stopBullet
    }

    $whyStopping = ("Hook-captured at trigger '{0}' (the agent did not author a handover this turn). Boundary: {1}. Refresh reason: {2}." -f $Source, $boundaryLabel, $refreshReason)
    $recNext = if (([int]$delta.user_file_count) -gt 0) {
        ("Resume feature {0} at boundary {1}. {2} of YOUR file(s) are uncommitted [{3}]{4} - review/commit them before advancing." -f $featureLabel, $boundaryLabel, $delta.user_file_count, $userShown, $managedNote)
    }
    elseif ($delta.has_uncommitted) {
        ("Resume feature {0} at boundary {1}. Only Specrew-managed scaffolding is uncommitted ({2} file(s)) - that is the init baseline; commit it at a boundary." -f $featureLabel, $boundaryLabel, $delta.managed_file_count)
    }
    else {
        ("Resume feature {0} at boundary {1}. Working tree is clean; continue the next lifecycle step." -f $featureLabel, $boundaryLabel)
    }
    $uncommittedNote = if (([int]$delta.user_file_count) -gt 0) {
        $mn = if (([int]$delta.managed_file_count) -gt 0) { (" ({0} Specrew-managed files also uncommitted.)" -f $delta.managed_file_count) } else { '' }
        (" Your uncommitted work: {0}.{1}" -f $userShown, $mn)
    }
    elseif ($delta.has_uncommitted) { (" No user files changed; {0} Specrew-managed scaffolding file(s) uncommitted." -f $delta.managed_file_count) }
    else { '' }
    # Feature 207 round 2 sweep: when the uncommitted files could not be listed, orientation says so, once.
    $statusNote = if ($delta.PSObject.Properties['status_warning'] -and -not [string]::IsNullOrWhiteSpace([string]$delta.status_warning)) { ' ' + [string]$delta.status_warning } else { '' }
    $context = ("branch {0}, HEAD {1} ({2}). Active feature {3}, boundary {4}.{5}{6}" -f $delta.branch, $delta.head_short, $delta.head_subject, $featureLabel, $boundaryLabel, $uncommittedNote, $statusNote)

    # F-174 iter-10 (T002, FR-022): the best-effort conversation tail. Fail-open + additive - only when the
    # capture component is loaded (the handover provider co-loads it; the workshop-skill/test paths may not)
    # and it yields content. Bounded inside Get-SpecrewConversationTail; never grows with the session.
    $conversation = $null
    if (Get-Command Get-SpecrewConversationTail -ErrorAction SilentlyContinue) {
        try { $conversation = Get-SpecrewConversationTail -HostKind $fromHost -TranscriptPath $TranscriptPath -LastAssistantMessage $LastAssistantMessage } catch { $conversation = $null }
    }

    # F-174 iter-11 (T002, FR-022 / DF-3): capture the VERBATIM rendered boundary packet + compute the forward-only
    # working boundary. The agent renders/authors the packet; PERSISTING it is mechanical here so a resume inherits
    # the AUTHORED packet, not placeholders (DF-3). Guarded on the same helpers the verdict capture needs (the Stop
    # handover provider co-loads shared-governance; the workshop-skill / test paths do not and correctly skip both
    # the packet capture AND the marker-based active-boundary advance, falling back to the session-state boundary).
    # active_boundary = the forward-MOST of {the session-state working position, the prior file value, the marker's
    # FROM} - the marker is a forward-only floor (the maintainer's "set active_boundary from the captured marker"),
    # and it NEVER regresses an already-forward boundary. The packet is WRITTEN only when the new active boundary is
    # NOT already PAST the marker's TO (the freshness/stale guard): a packet from a boundary we have moved beyond is
    # dropped to the placeholder, while a forward boundary change naturally REPLACES the prior packet. Fail-open.
    $activeBoundary = $boundary
    $capturedPacketBody = $null
    if (-not [string]::IsNullOrWhiteSpace($TranscriptPath) -and
        (Get-Command Get-SpecrewCapturedBoundaryPacket -ErrorAction SilentlyContinue) -and
        (Get-Command Get-SpecrewBoundaryOrder -ErrorAction SilentlyContinue) -and
        (Get-Command Normalize-SpecrewCanonicalBoundaryType -ErrorAction SilentlyContinue)) {
        try {
            $pkt = Get-SpecrewCapturedBoundaryPacket -TranscriptPath $TranscriptPath
            if ($pkt.Found) {
                $bOrder = @(Get-SpecrewBoundaryOrder)
                $idxOf = { param($b) if ([string]::IsNullOrWhiteSpace([string]$b)) { -1 } else { [Array]::IndexOf($bOrder, (Normalize-SpecrewCanonicalBoundaryType -Boundary $b)) } }
                $boundaryIdx = & $idxOf $boundary
                $priorIdx = & $idxOf $lastBoundary
                $fromIdx = & $idxOf $pkt.FromBoundary
                $toIdx = & $idxOf $pkt.ToBoundary
                # forward-most; a -1 (unrecognized boundary) never bumps the cursor (mirrors the T004 -ge 0 guards).
                $newActiveIdx = ([int[]]@($boundaryIdx, $priorIdx, $fromIdx) | Measure-Object -Maximum).Maximum
                if ($newActiveIdx -ge 0 -and $newActiveIdx -lt $bOrder.Count) { $activeBoundary = $bOrder[$newActiveIdx] }
                # FRESHNESS: write iff the active boundary is within the marker's [FROM..TO] range, i.e. not already
                # past TO. A -1 on either side fails OPEN (cannot rank -> do not reject), mirroring T004.
                $isFresh = ($toIdx -lt 0) -or ($newActiveIdx -lt 0) -or ($newActiveIdx -le $toIdx)
                if ($isFresh) { $capturedPacketBody = [string]$pkt.PacketBody }
            }
        }
        catch { [Console]::Error.WriteLine("[specrew-handover] WARN PACKET_CAPTURE_FAILED $($_.Exception.Message)") }
    }

    $mechanical = @{
        $activityTitle                                                = $activity
        "Why I'm stopping (the switch trigger)"                       = $whyStopping
        'Recommended next-immediate-step'                             = $recNext
        "Context the receiving host needs that artifacts don't carry" = $context
    }
    if (-not [string]::IsNullOrWhiteSpace($conversation)) {
        $mechanical['Recent conversation (last few exchanges, hook-captured)'] = $conversation
    }

    Write-SpecrewRollingHandover -HandoverDir $handoverDir -Source $Source -FromHost $fromHost `
        -RecordedAt $NowUtc -FromCommit $head -ActiveFeature $feature -ActiveBoundary $activeBoundary `
        -MechanicalSections $mechanical -CapturedPacket $capturedPacketBody `
        -LastAuthorizedBoundary $lastAuthBoundary -LastVerdict $lastVerdict `
        -WorkshopDone $workshopDone -WorkshopRemaining $workshopRemaining | Out-Null

    # F-174 iteration 011 (T004, FR-026 / decision f174-i011-verdict-authority-stop-hook): THE HOOK IS THE
    # VERDICT AUTHORITY. On an end-of-turn stop, read the transcript for the human's verdict on the most recently
    # rendered boundary packet. The only tie here is the waiting crossing's packet marker (Feature 203 T005): the turn
    # end never pairs without one, and a verdict it could not pair is reported at the next message. A CLEAR human
    # approval is still required before recording an authorization.
    # This is what replaces boundary-sync's DELETED fabrication (T005): the gate advances ONLY on a
    # real, captured human verdict - never invented. Guarded: runs only when
    # BOTH the reader and the writer are loaded (the Stop-hook handover provider co-loads shared-governance; the
    # design-workshop-refresh / test paths do not and correctly skip the authorization). Identity is left
    # UNATTRIBUTED unless a host surface proves it (none reliably does yet) - honest over invented. CONTIGUOUS
    # one-boundary-at-a-time (the gate-contiguity guard below; the reader's contradiction/ambiguity guards already
    # gate Found); fully fail-open - a capture failure degrades to "un-authorized", surfaced by the resume (T006),
    # and NEVER blocks the stop.
    if ($isEndOfTurn) {
        $stopCapture = Invoke-SpecrewBoundaryVerdictCapture -ProjectRoot $ProjectRoot -TranscriptPath $TranscriptPath `
            -LastAuthorizedBoundary $lastAuthBoundary -Source $Source -NowUtc $NowUtc -HostKind $fromHost
        # Feature 203 T005 (FR-019): the waiting crossing's marker is out of the tail, so this turn end paired nothing.
        if ($null -ne $stopCapture -and -not [bool]$stopCapture.authorized -and $stopCapture.waiting_marker_in_tail -eq $false -and
            -not [string]::IsNullOrWhiteSpace($TranscriptPath)) {
            try { $null = Write-SpecrewOutOfTailVerdictReport -ProjectRoot $ProjectRoot -TranscriptPath $TranscriptPath -HostKind $fromHost -SessionId $SessionId -NowUtc $NowUtc } catch { $null = $_ }
        }
        # W44 Stop backstop for the typed authority acts: on hosts where prompt-entry does not deliver the prompt
        # text (observed on claude - verdict capture lands at Stop), read the MOST RECENT genuine human
        # turn from the transcript and offer it to the same writers. One turn only, verified human, every
        # recognizer guard still applied - never agent text, never an older utterance resurrected. Feature 203 T008:
        # gated on the shared capture, not on the round-approval writer it was named for, which no longer exists.
        if ((Get-Command Invoke-SpecrewTypedAuthorityCapture -ErrorAction SilentlyContinue) -and
            (Get-Command Get-SpecrewTranscriptParsedTurns -ErrorAction SilentlyContinue) -and
            (Get-Command Format-SpecrewConversationTurnText -ErrorAction SilentlyContinue) -and
            (Get-Command Test-SpecrewTurnIsHumanVerdictEvidence -ErrorAction SilentlyContinue) -and
            -not [string]::IsNullOrWhiteSpace($TranscriptPath)) {
            try {
                # W54 OBSERVATION (never authority): a phrase arriving inside a tool RESULT is the
                # question-UI shape - the turn parser drops tool_result parts by design, so capture
                # rightly refuses it, but silently, and the agent then re-asks through the same tool.
                # Record what was seen, so the review CLI's refusal can name the actual cause. The
                # raw-line detector is deliberately narrow: the record must carry a tool-RESULT
                # marker (never tool_use - the question naming the phrase as an option is not a
                # reply), and the phrase must sit in a SHORT quoted JSON string - a picker reply is
                # the chosen option text, while CLI output echoing an advisory is one long string
                # whose quotes are nowhere near the phrase. False negatives are acceptable; a false
                # positive would misdiagnose a human who simply has not replied yet. Runs BEFORE the
                # mint loop, so a genuine typed capture in the same pass clears it.
                if (Get-Command Write-SpecrewQuestionUiPhraseObservation -ErrorAction SilentlyContinue) {
                    $w54Kinds = @(
                        @{ Phrase = 'approved for allowance reset'; Kind = 'allowance-reset' }
                        @{ Phrase = 'continue without coverage until the review phase'; Kind = 'coverage-deferral' }
                    )
                    foreach ($rawLine in @(Get-SpecrewTranscriptTailLines -Path $TranscriptPath)) {
                        if ($rawLine -notmatch '(?i)(tool_result|function_call_output|tool\.result|toolresult|tool_output)') { continue }
                        $obsKind = $null
                        foreach ($k in $w54Kinds) {
                            if ($rawLine -match ('"(?:[^"\\]|\\.){0,200}?' + [regex]::Escape([string]$k.Phrase) + '(?:[^"\\]|\\.){0,200}?"')) { $obsKind = [string]$k.Kind; break }
                        }
                        if ($null -ne $obsKind) {
                            Write-SpecrewQuestionUiPhraseObservation -ProjectRoot $ProjectRoot -PhraseKind $obsKind `
                                -HostKind $fromHost -SourceEvent 'stop-transcript' -NowUtc $NowUtc | Out-Null
                            break
                        }
                    }
                }
                $roundApprovalTurns = New-Object System.Collections.Generic.List[object]
                foreach ($ratRaw in @(Get-SpecrewTranscriptParsedTurns -TranscriptPath $TranscriptPath)) {
                    $ratTurn = Format-SpecrewConversationTurnText -Turn $ratRaw -Raw
                    if ($null -ne $ratTurn) { $roundApprovalTurns.Add($ratTurn) | Out-Null }
                }
                for ($rat = $roundApprovalTurns.Count - 1; $rat -ge 0; $rat--) {
                    if (-not (Test-SpecrewTurnIsHumanVerdictEvidence -Turn $roundApprovalTurns[$rat])) { continue }
                    # Feature 202 iteration 002, T017 (FR-027, DA-2). The host binding decides what this path may do:
                    #   declared - the host gives each message its own ID (Claude promptId, Codex turn_id). The turn
                    #              end records under THAT key, the same key the message hook used, so the first path
                    #              to see the message wins and every later turn end is a no-op. A typed entry with no
                    #              ID is not recorded here: a second, different key is exactly the B4F-127 shape.
                    #   none     - the host gives the prompt no ID (Copilot), so the message hook is the only path.
                    #              The turn end records nothing; an approval-shaped message the hook did not see is
                    #              reported, once, and said at the next message.
                    #   empty    - a caller from before T017: the position-based identity, as before.
                    # A declared host's typed entry that carries no ID is handled as 'none': this path cannot record it.
                    #
                    $ratMessageId = ''
                    if ($roundApprovalTurns[$rat].PSObject.Properties['message_id']) { $ratMessageId = [string]$roundApprovalTurns[$rat].message_id }
                    $identityMode = ([string]$MessageIdentity).Trim().ToLowerInvariant()
                    if ($identityMode -eq 'none' -or ($identityMode -eq 'declared' -and [string]::IsNullOrWhiteSpace($ratMessageId))) {
                        try {
                            $ratText = [string]$roundApprovalTurns[$rat].text
                            $shape = if (Get-Command Get-SpecrewTypedAuthorityShape -ErrorAction SilentlyContinue) { Get-SpecrewTypedAuthorityShape -Text $ratText } else { $null }
                            if ($null -ne $shape -and (Get-Command Test-SpecrewPromptChannelSawContent -ErrorAction SilentlyContinue)) {
                                $ratHash = Get-SpecrewHumanAuthorityHash -Text $ratText.Trim()
                                $ratWhen = if ($roundApprovalTurns[$rat].PSObject.Properties['timestamp']) { [string]$roundApprovalTurns[$rat].timestamp } else { '' }
                                # Every human message in the window with this text, and the earliest one's arrival: the
                                # message hook must have seen each of them in this session, not just one like it.
                                # Co-review round 2: and each is paired with a reservation near its own arrival.
                                $sameText = 0; $earliest = $ratWhen
                                $sameTimes = [System.Collections.Generic.List[string]]::new()
                                for ($st = 0; $st -le $rat; $st++) {
                                    $sameTurn = $roundApprovalTurns[$st]
                                    if (-not (Test-SpecrewTurnIsHumanVerdictEvidence -Turn $sameTurn)) { continue }
                                    if ((Get-SpecrewHumanAuthorityHash -Text ([string]$sameTurn.text).Trim()) -cne $ratHash) { continue }
                                    $sameText++
                                    $sameWhen = if ($sameTurn.PSObject.Properties['timestamp']) { [string]$sameTurn.timestamp } else { '' }
                                    if ($sameText -eq 1 -and -not [string]::IsNullOrWhiteSpace($sameWhen)) { $earliest = $sameWhen }
                                    if (-not [string]::IsNullOrWhiteSpace($sameWhen)) { $sameTimes.Add($sameWhen) | Out-Null }
                                }
                                $pairTimes = if ($sameTimes.Count -eq $sameText -and $sameText -gt 0) { [string[]]$sameTimes.ToArray() } else { $null }
                                if (-not (Test-SpecrewPromptChannelSawContent -ProjectRoot $ProjectRoot -ContentHash $ratHash -HostKind $fromHost `
                                            -SinceUtc $earliest -SessionId $SessionId -ExpectedCount $sameText -MessageTimesUtc $pairTimes)) {
                                    $ratKey = if ($roundApprovalTurns[$rat].PSObject.Properties['entry_id'] -and -not [string]::IsNullOrWhiteSpace([string]$roundApprovalTurns[$rat].entry_id)) { [string]$roundApprovalTurns[$rat].entry_id } else { ($ratHash + '|' + $ratWhen) }
                                    # Feature 203 T008: a retired phrase (the per-round approval or its withdrawal) recorded
                                    # nothing wherever it arrived, so its loss here is no loss and is not reported as one.
                                    if ([string]$shape.Kind -cnotin @('approval-withdrawal', 'review-round-approval')) {
                                        Write-SpecrewAuthorityNotRecordedReport -ProjectRoot $ProjectRoot -Shape $shape -EntryKey $ratKey -HostKind $fromHost -SessionId $SessionId -NowUtc $NowUtc | Out-Null
                                    }
                                }
                            }
                        }
                        catch { $null = $_ }
                        break
                    }
                    # THE SAME TABLE the prompt-entry branch calls. It used to be a copy of it, three
                    # writers short - see Invoke-SpecrewTypedAuthorityCapture for what that cost.
                    # POSITION AND ARRIVAL COME FROM THE TURN, NOT FROM THIS PASS. $NowUtc is the clock
                    # of the Stop event, which is different every time the same turn is re-offered - so
                    # using it here would make each re-offer look like a new act, which is the whole
                    # defect. The transcript is append-only, so a turn's index is stable, and a retype
                    # lands at a later index.
                    $ratArrival = ''
                    if ($roundApprovalTurns[$rat].PSObject.Properties['timestamp']) { $ratArrival = [string]$roundApprovalTurns[$rat].timestamp }
                    # Feature 203 T004 (FR-014, FR-022): THE TURN END RECOVERS, IT DOES NOT READ. It cites the newest human
                    # entry by its act identity (unique even when Claude gave a queued message the running turn's promptId)
                    # to the re-deriving writer, which reads it back, classifies it, and records only an act no path has
                    # recorded.
                    $ratText = [string]$roundApprovalTurns[$rat].text
                    $recovered = $null
                    if (-not [string]::IsNullOrWhiteSpace($ratMessageId) -and (Get-Command Write-SpecrewTypedAct -ErrorAction SilentlyContinue)) {
                        $citedTurn = [pscustomobject]@{ host = ([string]$fromHost).Trim().ToLowerInvariant(); message_id = $ratMessageId; message_identity = 'declared'; text = $ratText }
                        # Co-review round 8: by its own record when the host gives one (two messages may share id and text).
                        $ratEntryId = if ($roundApprovalTurns[$rat].PSObject.Properties['entry_id']) { [string]$roundApprovalTurns[$rat].entry_id } else { '' }
                        $citation = if (-not [string]::IsNullOrWhiteSpace($ratEntryId)) { 'entry:' + $ratEntryId } else { [string](Get-SpecrewTypedActIdentity -Turn $citedTurn).Identity }
                        try {
                            $recovered = Write-SpecrewTypedAct -ProjectRoot $ProjectRoot -HostKind $fromHost -TurnIdentity $citation -TranscriptPath $TranscriptPath `
                                -SourceEvent 'stop-transcript' -SessionId $SessionId -LegacyTurnPosition ([string]$rat) -LegacyTurnArrival $ratArrival -ExceptBoundaryVerdict -NowUtc $NowUtc
                        }
                        catch { $recovered = $null }
                    }
                    if ($null -eq $recovered) {
                        $null = Invoke-SpecrewTypedAuthorityCapture -ProjectRoot $ProjectRoot `
                            -Response $ratText -HostKind $fromHost `
                            -SourceEvent 'stop-transcript' -NowUtc $NowUtc `
                            -TurnPosition ([string]$rat) -TurnArrival $ratArrival -MessageId $ratMessageId -SessionId $SessionId -TranscriptPath $TranscriptPath
                    }
                    break
                }
            }
            catch { $null = $_ }
        }
        # Feature 207 E187c: a typed item deferral captured earlier is written to the ledger once its message can be checked (the
        # prompt hook runs before the host records the message, so the turn end and the next message both run this).
        if (Get-Command Invoke-SpecrewItemDeferralLanding -ErrorAction SilentlyContinue) {
            try { $null = Invoke-SpecrewItemDeferralLanding -ProjectRoot $ProjectRoot -NowUtc $NowUtc } catch { $null = $_ }
        }
    }

    # M2 (iter-10): hollow = the git delta GENUINELY produced nothing (git unavailable / the fail-safe empty
    # shape), NOT the formatted-section count. The old check counted $mechanical.Values, which are always-
    # non-empty formatted strings, so $mechAuthored was always >=4 and $hollow was always false -> the WARN +
    # journal backstop below was dead code, and a genuinely information-poor handover surfaced as authoritative.
    $hollow = ([string]::IsNullOrWhiteSpace([string]$delta.branch) -and `
        [string]::IsNullOrWhiteSpace([string]$delta.head_short) -and `
        (-not $delta.has_uncommitted) -and `
        (([int]$delta.new_commit_count) -eq 0))
    if ($hollow) {
        [Console]::Error.WriteLine(("[specrew-handover] WARN HOLLOW_HANDOVER boundary='{0}' reason='{1}' - the hook captured no session delta (git unavailable?); the next session inherits a hollow handover." -f $boundary, $mc.reason))
        try {
            $jpath = Join-Path $ProjectRoot '.specrew/runtime/handover-journal.jsonl'
            $jdir = Split-Path -Parent $jpath
            if ($jdir -and -not (Test-Path -LiteralPath $jdir)) { New-Item -ItemType Directory -Path $jdir -Force | Out-Null }
            $rec = [pscustomobject]@{ event = 'hollow-handover-at-stop'; recorded_at = $NowUtc; boundary = $boundary; feature = $feature; from_host = $fromHost; material_reason = $mc.reason; source = $Source }
            ($rec | ConvertTo-Json -Compress) | Add-Content -LiteralPath $jpath -Encoding UTF8
        }
        catch { $null = $_ }
    }

    # Feature 203 T006 (FR-026, FR-027): what this turn end found not recorded is said in this turn, not at the next message.
    $visibleAtEnd = $null
    # Feature 207 iteration 003 T023 (FR-102): the lines among them that report something written (see the prompt path).
    $writtenAtEnd = [System.Collections.Generic.List[string]]::new()
    if ($isEndOfTurn -and (Get-Command Get-SpecrewAuthorityNotRecordedDisclosure -ErrorAction SilentlyContinue)) {
        try { $visibleAtEnd = Get-SpecrewAuthorityNotRecordedDisclosure -ProjectRoot $ProjectRoot -HostKind $fromHost -SessionId $SessionId -NowUtc $NowUtc -RecordedLines $writtenAtEnd } catch { $visibleAtEnd = $null }
    }
    return [pscustomobject]@{ wrote = $true; reason = $mc.reason; source = $Source; feature = $feature; boundary = $boundary; from_host = $fromHost; hollow = $hollow; visible = $visibleAtEnd; noted = (@($writtenAtEnd) -join "`n") }
}
