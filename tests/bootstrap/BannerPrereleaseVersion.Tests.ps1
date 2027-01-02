# specrew-test-home: not-a-writer - runs the bootstrap provider only; specrew-start.ps1 is named in a comment (census 2026-11-11, docs/beta5-findings.md B5F-039)
$ErrorActionPreference = 'Stop'

# Trace: T011 / FR-019 / SC-010 / ledger obs-2.
#
# The orientation banner dropped the prerelease tag, so a consumer running a beta build read
# "Specrew version 0.40.0" and could not tell they were on the beta channel. The version is
# resolved by the bootstrap provider from the module manifest; the reference composition already
# exists in scripts/specrew-start.ps1 (Get-ManifestSpecrewVersionText).
#
# Driven through the REAL event entry point (FR-023): the provider is invoked as the dispatcher
# invokes it, with --event-json, and the assertion reads its emitted directive.
#
# METHOD RULE, learned from the round-1 finding that caught this suite (major): the first version
# of this file DERIVED its expectation from the same manifest the code under test reads, and only
# checked that SOME prerelease suffix existed. It therefore passed while the manifest still said
# beta2 and SC-010 (0.40.0-beta3) was false - it verified plumbing, not the requirement.
# An acceptance criterion that fixes a LITERAL value gets a LITERAL assertion; derived assertions
# are for invariants only.
Describe 'Orientation banner renders the full prerelease version (T011 / FR-019)' {
    BeforeAll {
        $script:RepoRoot = (Resolve-Path "$PSScriptRoot/../..").Path
        $script:Provider = Join-Path $script:RepoRoot 'scripts/internal/specrew-bootstrap-provider.ps1'
        # SC-010 names this value. It is asserted LITERALLY, independent of the manifest under test.
        # Beta4 (ruled 2026-09-11): the channel moved with the Prerelease line; this literal moves with it.
        # Beta4.1 (ruled 2026-10-25): 'beta41', since a gallery prerelease label may not contain a dot.
        # beta42 (the user's plan, 2026-12-14): feature 207 iteration 1 cut as an interim beta.
        # beta43 (the user's plan, 2026-12-19): feature 207 iteration 1 after beta42.
        # beta44 (the reviewer session's ruling, 2026-12-21): feature 207 iteration 1 after beta43.
        # beta45 (iteration 002's plan, T016, 2026-12-28): feature 207 iteration 2 after beta44.
        # beta46 (iteration 003's release text, 2027-01-02): feature 207 iteration 3 after beta45.
        $script:ExpectedVersion = '0.40.0-beta46'
        $script:ModuleVersion = '0.40.0'
        $manifest = Import-PowerShellDataFile -Path (Join-Path $script:RepoRoot 'Specrew.psd1')
        $script:ManifestVersionText = '{0}-{1}' -f [string]$manifest.ModuleVersion, ([string]$manifest.PrivateData.PSData.Prerelease).Trim()

        function script:Invoke-BootstrapProvider {
            param([Parameter(Mandatory)][string]$ProjectRoot)
            $previous = $env:SPECREW_MODULE_PATH
            $env:SPECREW_MODULE_PATH = $script:RepoRoot
            try {
                return (& pwsh -NoProfile -File $script:Provider --event-json '{"source":"startup","session_id":"t011-banner"}' --project-root $ProjectRoot) -join "`n"
            }
            finally { $env:SPECREW_MODULE_PATH = $previous }
        }
    }

    BeforeEach {
        $script:Project = Join-Path ([IO.Path]::GetTempPath()) ('t011-banner-' + [Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path (Join-Path $script:Project '.specrew') -Force | Out-Null
    }

    AfterEach {
        if ($script:Project -and (Test-Path -LiteralPath $script:Project)) {
            Remove-Item -LiteralPath $script:Project -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'the shipped manifest declares the version SC-010 requires' {
        # The literal check the derived version could not make: the source identity itself must be
        # beta4, or every build from this tree tells a consumer they are on the previous channel.
        $script:ManifestVersionText | Should -Be $script:ExpectedVersion
    }

    It 'the published RELEASE NOTES describe the version the manifest declares' {
        # Signoff-round finding: the manifest read Prerelease = 'beta3' while
        # PrivateData.PSData.ReleaseNotes still described 0.40.0-beta2 and linked the beta2 tag. Those
        # notes are what a consumer reads on the gallery page BEFORE installing, and the reason they
        # read them is the "known limitations" line - so a stale label sends them to the wrong
        # release's limitations at exactly the moment they are deciding whether to trust this one.
        #
        # Derived from the manifest rather than hardcoded, so the next version bump cannot satisfy it by
        # leaving both halves stale together.
        $manifest = Import-PowerShellDataFile -Path (Join-Path $script:RepoRoot 'Specrew.psd1')
        $notes = [string]$manifest.PrivateData.PSData.ReleaseNotes
        $expected = $script:ManifestVersionText

        $notes | Should -Match ([regex]::Escape("Specrew $expected")) -Because 'the notes must name the version they describe'
        $notes | Should -Match ([regex]::Escape("releases/tag/v$expected")) -Because 'the known-limitations link must point at THIS release, not the previous one'

        # And it must not still be advertising a different prerelease of the same version. A label is
        # matched whole: '0.40.0-beta4' is a prefix of '0.40.0-beta41', and must not match inside it.
        $otherLabels = @('beta1', 'beta2', 'beta3', 'beta4', 'beta41', 'beta42', 'beta43', 'beta44', 'beta45', 'beta46', 'rc1') | Where-Object { $expected -notlike "*-$_" }
        foreach ($stale in $otherLabels) {
            $notes | Should -Not -Match ([regex]::Escape("0.40.0-$stale") + '(?![0-9A-Za-z])') -Because "the notes still mention $stale while the package ships $expected"
        }
    }

    It 'the rendered directive carries the FULL prerelease version' {
        $output = script:Invoke-BootstrapProvider -ProjectRoot $script:Project

        $output | Should -Not -BeNullOrEmpty
        $output | Should -Match ([regex]::Escape($script:ExpectedVersion))
    }

    It 'the rendered directive never states the bare version without its prerelease tag' {
        $output = script:Invoke-BootstrapProvider -ProjectRoot $script:Project

        # Every occurrence of the module version must be followed by the prerelease suffix.
        $bare = [regex]::Matches($output, [regex]::Escape($script:ModuleVersion) + '(?!-)')
        $bare.Count | Should -Be 0
    }
}
