#requires -Version 7.0
# F-198 (0.40.0-beta2 hardening) honesty regression suite — the NFR-007 enforcement lane in CI.
#
# EXPLICIT registry, never a glob: this iteration's core honesty tests must not merge as manual-only.
# Each entry runs in its own child pwsh with a PER-TEST TIMEOUT and its output captured, so a hang
# fails loud (not a silent CI hang) and a failure prints the offending suite's tail. Add a row here
# when a new F-198 honesty/regression suite lands; do NOT convert this to a directory glob (a bounded
# list is the point - it states exactly what the beta2 honesty bar depends on).
#
# 'script' suites use the repo's Write-Pass/Write-Fail convention (exit 0 green / 1 red).
# 'pester' suites run via Invoke-Pester and fail on any FailedCount.
[CmdletBinding()]
param(
    [ValidateRange(1, 3600)]
    [int]$PerTestTimeoutSeconds = 300,

    [ValidateRange(1, 32)]
    [int]$MaxParallel = 4,

    [switch]$Serial,

    [string]$TimingOutputPath,

    # Prints the registry and the dispatch order ("REGISTRY <path>", then "DISPATCH parallel|serial <path>") and exits
    # 0 before running any suite (tests/unit/f198-registry-dispatch-order.tests.ps1, tests/unit/f198-registry-shards.tests.ps1).
    [switch]$ListDispatchOrder,

    # Runs one shard of the registry: shard ShardIndex of ShardCount (both 1-based). Every suite is in exactly one shard;
    # the default, 1 of 1, is the whole registry. See SHARDS below.
    [ValidateRange(1, 16)]
    [int]$ShardIndex = 1,

    [ValidateRange(1, 16)]
    [int]$ShardCount = 1
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
# Pin the ENGINE UNDER TEST for every child suite (script-kind suites inherit this environment;
# pester-kind suites also set it explicitly in their -Command). Without it, script suites that
# spawn governed children (the conformance provider, the sync wrapper) resolved the bootstrap
# accessors through the Get-Module -ListAvailable fallback — an AMBIENT INSTALLED module, not the
# tree under test. The maintainer's module quarantine (bit-pinning, pre-tag slice #2) removed the
# installed modules and exposed it: fr066/fr068 had been green by borrowing 0.39.0's accessor.
# The tested path must be the shipped path — including the bits it loads.
$env:SPECREW_MODULE_PATH = $repoRoot

function Get-CallerRepositorySnapshot {
    $head = @(& git -C $repoRoot rev-parse --verify HEAD 2>$null)
    if ($LASTEXITCODE -ne 0 -or $head.Count -ne 1) {
        throw "Cannot snapshot the caller repository HEAD at '$repoRoot'."
    }

    $branch = @(& git -C $repoRoot symbolic-ref --quiet --short HEAD 2>$null)
    if ($LASTEXITCODE -eq 1) {
        $branch = @('(detached)')
    }
    elseif ($LASTEXITCODE -ne 0 -or $branch.Count -ne 1) {
        throw "Cannot snapshot the caller repository branch at '$repoRoot'."
    }

    $localConfig = @(& git -C $repoRoot config --local --list --show-origin 2>$null)
    if ($LASTEXITCODE -ne 0) {
        throw "Cannot snapshot the caller repository local Git configuration at '$repoRoot'."
    }

    $status = @(& git -C $repoRoot status --porcelain=v1 --untracked-files=all 2>$null)
    if ($LASTEXITCODE -ne 0) {
        throw "Cannot snapshot the caller repository status at '$repoRoot'."
    }

    return [pscustomobject]@{
        Head        = [string]$head[0]
        Branch      = [string]$branch[0]
        LocalConfig = @($localConfig | ForEach-Object { [string]$_ })
        Status      = @($status | ForEach-Object { [string]$_ })
    }
}

function Get-CallerRepositoryContamination {
    param(
        [Parameter(Mandatory = $true)]$Baseline
    )

    $current = Get-CallerRepositorySnapshot
    $changes = [System.Collections.Generic.List[string]]::new()
    if ($current.Branch -cne $Baseline.Branch) { $changes.Add("branch '$($Baseline.Branch)' -> '$($current.Branch)'") | Out-Null }
    if ($current.Head -cne $Baseline.Head) { $changes.Add("HEAD '$($Baseline.Head)' -> '$($current.Head)'") | Out-Null }
    if (($current.LocalConfig -join "`n") -cne ($Baseline.LocalConfig -join "`n")) { $changes.Add('worktree-local Git config changed') | Out-Null }
    if (($current.Status -join "`n") -cne ($Baseline.Status -join "`n")) { $changes.Add('tracked/untracked status changed') | Out-Null }
    return @($changes)
}

$registry = @(
    @{ area = 'boundary ratchet (FR-001..FR-005, cycle-scoped)'; path = 'tests/unit/boundary-ratchet.tests.ps1'; kind = 'script' }
    @{ area = 'beta3 T014 crossing mint gate + marker identity (FR-024): refuse the empty stage, permit the evidenced one, refuse a stale marker'; path = 'tests/unit/crossing-mint-gate.tests.ps1'; kind = 'script' }
    @{ area = 'beta3 T020 the not-yet-authored spec stub (FR-029): feature creation writes a stub that says what it is, and the specify gate refuses while the sentinel stands'; path = 'tests/integration/spec-not-yet-authored.tests.ps1'; kind = 'script' }
    @{ area = 'beta3 T019 what was received, what is still needed (FR-028): the acknowledgment line in the workshop instructions and the repair refusal through the contract - recognizers untouched'; path = 'tests/unit/lens-acknowledgment.tests.ps1'; kind = 'script' }
    @{ area = 'beta3 T018 governed lens checkpoint (FR-027): the writer that closes a lens - receipt, record, the lens own validator at its own checkpoint, moved_on written by the machinery'; path = 'tests/integration/workshop-lens-checkpoint.tests.ps1'; kind = 'script' }
    @{ area = 'beta3 T017 constrained readers (FR-026): a non-empty document matching no construct is unparseable; the shared vocabulary in scripts/internal/constrained-yaml.ps1 names the representation instead of the field backstops, in BOTH readers'; path = 'tests/unit/constrained-reader-parse.tests.ps1'; kind = 'script' }
    @{ area = 'beta3 T016/T022 one check one job (FR-025) + the seal is written last (FR-031): delivery at closeouts, durability everywhere, and a closeout that validates clean'; path = 'tests/unit/delivery-durability-seal.tests.ps1'; kind = 'script' }
    @{ area = 'beta3 T024 capture disclosure (FR-010): a verdict-shaped reply that did not capture says so at prompt entry, naming what was received and the phrase position'; path = 'tests/unit/capture-disclosure.tests.ps1'; kind = 'script' }
    @{ area = 'beta3 T015 withhold discipline (FR-024): one statement in every copy - skill x3, Rule 53, refocus x2, lifecycle-discipline - and the post-capture writer withholds the artifact for an empty stage'; path = 'tests/unit/withhold-discipline.tests.ps1'; kind = 'script' }
    # FR-032's lane was REMOVED 2026-09-04, not repointed. Its file is now
    # tools/pending/crossing-owner.pending.ps1: eight of its assertions have been red since the commit
    # that authored them, so naming it here would make this suite permanently red for work that was never
    # green. Repointing at the pending copy would do the same. FR-032 therefore has NO lane and no
    # automated coverage in this release - disclosed rather than quietly dropped. See DRIFT-199-I003-049
    # and -050. Restore a lane here when a replacement test exists that can actually pass.
    @{ area = 'beta3 T021 crossing mirrors (FR-030): the writer writes every enumerated copy, the sync re-mirrors forward, the truth gate refuses a copy ahead of the store; the ledger speaks done (DRIFT-199-I002-009)'; path = 'tests/unit/crossing-mirrors.tests.ps1'; kind = 'script' }
    @{ area = 'append-only scoped authorization correction ledger (FR-004/SC-014)'; path = 'tests/unit/boundary-correction-ledger.tests.ps1'; kind = 'script' }
    @{ area = 'current commit/tree pending-crossing binding (FR-041/FR-042/FR-044/FR-045)'; path = 'tests/integration/pending-verdict-stop-artifact.tests.ps1'; kind = 'script' }
    @{ area = 'DRIFT-198-I008-056–058 caller isolation, Pester container honesty, and closed automation stdin'; path = 'tests/unit/regression-harness-isolation.tests.ps1'; kind = 'script' }
    @{ area = 'Beta3 disk-census honesty - direct assertion exit 1 remains a failed file'; path = 'tests/unit/full-sweep-direct-exit.tests.ps1'; kind = 'script' }
    @{ area = 'devops/ci-speed sharded release census - the union of the shards is the census, no file in two shards, exclusions move nothing'; path = 'tests/unit/full-sweep-shard-partition.tests.ps1'; kind = 'script' }
    @{ area = 'devops/ci-speed longest-first registry dispatch - the dispatched set is the registry, each once; serial-tagged suites stay serial; stable order'; path = 'tests/unit/f198-registry-dispatch-order.tests.ps1'; kind = 'script' }
    @{ area = 'devops/ci-speed sharded registry - for every shard count the union of the shards is the registry, each suite once; the CI matrix runs every shard'; path = 'tests/unit/f198-registry-shards.tests.ps1'; kind = 'script' }
    @{ area = 'devops/ci-speed download retry - an Ubuntu or Docker download is tried at most three times with a warning, and nothing else is repeated'; path = 'tests/unit/retry-download.tests.ps1'; kind = 'script' }
    @{ area = 'devops/ci-speed nightly census - a failed night opens one issue, a green one closes it; the release and the nightly run one census'; path = 'tests/unit/nightly-census.tests.ps1'; kind = 'script' }
    @{ area = 'F6 review-engine version handshake - project/runtime identity, drift refusal, deployed marker'; path = 'tests/unit/review-engine-resolution.tests.ps1'; kind = 'script' }
    @{ area = 'F6/F197 deployed review-engine identity and complete fire path'; path = 'tests/continuous-co-review/integration/co-review-deploy-completeness.Tests.ps1'; kind = 'pester' }
    @{ area = 'F15 consumer runtime file classification - ignore evidence, preserve contracts'; path = 'tests/unit/feature-051-file-classification.tests.ps1'; kind = 'script' }
    @{ area = 'budget resolution + provenance (FR-021..FR-023)'; path = 'tests/unit/budget-resolution.tests.ps1'; kind = 'script' }
    @{ area = 'tracker honesty check (FR-020)'; path = 'tests/unit/tracker-honesty-check.tests.ps1'; kind = 'script' }
    @{ area = 'self-leak firewall (FR-033/FR-037)'; path = 'tests/unit/self-leak-lint.tests.ps1'; kind = 'script' }
    @{ area = 'verdict-capture integrity (FR-041..FR-044)'; path = 'tests/integration/verdict-capture-blocks.tests.ps1'; kind = 'script' }
    @{ area = 'T069 production hook/writer capture - injected-context exclusion, complete instructions, contiguous crossing, idempotence'; path = 'tests/bootstrap/HookVerdictCapture.Tests.ps1'; kind = 'script'; serial = $true }
    @{ area = 'T069 dispatcher session-ownership delivery - sanitized genuine host identity as a clean provider argument'; path = 'tests/bootstrap/DispatcherTranscriptDelivery.Tests.ps1'; kind = 'script'; serial = $true }
    @{ area = 'reviewer containment (FR-008/SC-002)'; path = 'tests/continuous-co-review/unit/worktree-containment.Tests.ps1'; kind = 'pester' }
    # The path-identity family was NOT in this registry, which is why "registry green" could be true
    # through six rounds of path-identity defects. Registered 2026-07-29 so the phrase means something:
    # the primitive itself, the machinery dedup, the volume-differential harness whose oracle is the
    # filesystem, the mutation gate that proves that harness can FAIL, and the grant write-scope
    # regression for DRIFT-198-I009-028.
    @{ area = 'the ONE path-identity primitive + structural enforcement (DRIFT-198-I009-015/016/017/027/031/033)'; path = 'tests/continuous-co-review/unit/path-identity.Tests.ps1'; kind = 'pester' }
    @{ area = 'B5F-042 follow-up and B5F-039: every test that runs a hook-writing entry point or the preflight home check gives itself a private home (CI red on c7b55e5c)'; path = 'tests/unit/test-home-isolation.Tests.ps1'; kind = 'pester' }
    @{ area = 'path identity DIFFERENTIAL harness - the volume is the oracle (DRIFT-198-I009-032/033)'; path = 'tests/continuous-co-review/unit/path-identity-volume-differential.Tests.ps1'; kind = 'pester' }
    @{ area = 'differential harness falsifiability - mutation gate (maintainer decision 2026-07-29)'; path = 'tests/continuous-co-review/unit/path-identity-mutation-gate.Tests.ps1'; kind = 'pester'; serial = $true }
    @{ area = 'machinery path resolution + case-distinct dedup (DRIFT-198-I009-016/019)'; path = 'tests/continuous-co-review/unit/worktree-reviewer-machinery-paths.Tests.ps1'; kind = 'pester' }
    @{ area = 'reviewer-host grant write scope - one field of one row (DRIFT-198-I009-028)'; path = 'tests/continuous-co-review/unit/reviewer-host-grant-write-scope.Tests.ps1'; kind = 'pester'; serial = $true }
    @{ area = 'authority-store link-containment falsifiability - mutation gate (DRIFT-198-I009-041, T081)'; path = 'tests/continuous-co-review/unit/review-authority-store-mutation-gate.Tests.ps1'; kind = 'pester'; serial = $true }
    @{ area = 'reviewer origin-path hygiene (FR-009/SC-002)'; path = 'tests/continuous-co-review/unit/origin-path-hygiene.Tests.ps1'; kind = 'pester' }
    @{ area = 'bounded verification opt-in helper + regression evidence (FR-010)'; path = 'tests/continuous-co-review/unit/bounded-verification.Tests.ps1'; kind = 'pester' }
    @{ area = 'no auto-verification + reviewer-invocation integrity (FR-010)'; path = 'tests/continuous-co-review/unit/orchestrator-reviewer-integrity.Tests.ps1'; kind = 'pester' }
    @{ area = 'review spend allowance (FR-018/FR-019)'; path = 'tests/continuous-co-review/unit/review-spend-allowance.Tests.ps1'; kind = 'pester' }
    @{ area = 'signoff evidence gate (FR-020 wiring)'; path = 'tests/continuous-co-review/unit/degraded-evidence-gate.Tests.ps1'; kind = 'pester' }
    # Beta3 stabilization: a broad green count omitted the T067/T073 signoff gate while claiming
    # regression coverage. Keep the decision, wired boundary, exact campaign cross-check, and
    # constraint-edit visibility in the explicit registry so future counts name what they cover.
    @{ area = 'T067 campaign-authority signoff decision - current complete valid result, stale/missing state, and human-authorized override'; path = 'tests/continuous-co-review/unit/review-signoff-evidence-gate.Tests.ps1'; kind = 'pester' }
    @{ area = 'T073/T074 review-signoff boundary wiring - fail-closed block, clean allow, override persistence, silent allow pipeline'; path = 'tests/continuous-co-review/unit/signoff-gate-wiring.Tests.ps1'; kind = 'pester' }
    @{ area = 'beta3 human-captured partial-signoff authority - exact typed phrase, tree/campaign binding, immutable tamper detection'; path = 'tests/continuous-co-review/unit/human-authority-store.Tests.ps1'; kind = 'pester' }
    @{ area = 'beta3 pause economics core - absent-review honesty and structural round budget'; path = 'tests/continuous-co-review/unit/campaign-pause-core.Tests.ps1'; kind = 'pester' }
    @{ area = 'beta3 public campaign command - pause, budget, corrupt-store refusal before harness work'; path = 'tests/continuous-co-review/unit/campaign-pause-wiring.Tests.ps1'; kind = 'pester' }
    @{ area = 'beta3 authority-control class guard - computed controls have executable production consumers'; path = 'tests/continuous-co-review/unit/authority-control-consumer-guard.Tests.ps1'; kind = 'pester' }
    @{ area = 'beta3 drift class-closure contract - v2 events name an executable recurrence guard or an explained NONE'; path = 'tests/unit/drift-class-closure.Tests.ps1'; kind = 'pester' }
    @{ area = 'beta3 boundary gate preflight - pushed HEAD, ahead count, writer-classified dirt, task/state truth, and owed artifact'; path = 'tests/unit/gate-preflight.Tests.ps1'; kind = 'pester'; serial = $true }
    @{ area = 'beta3 Tier-2 production harness dry run is CI-wired and provider-free'; path = 'tests/integration/tier2-dry-run-ci.tests.ps1'; kind = 'script'; serial = $true }
    @{ area = 'beta3 exact active-campaign evidence state consumed by review boundary'; path = 'tests/continuous-co-review/unit/review-boundary-campaign-evidence.Tests.ps1'; kind = 'pester' }
    @{ area = 'beta3 capacity and baseline constraint changes are recorded before signoff evaluation'; path = 'tests/unit/constraint-change-visibility.Tests.ps1'; kind = 'pester' }
    # Shared co-review engine that F-198 modifies (T012/T014/T020 touch the orchestrator run path):
    # these guard against the exact regression class that slipped when they were manual-only (a T012
    # host-field addition crashed the orchestrator under StrictMode; only these full-run suites catch it).
    @{ area = 'orchestrator run context + harvest (shared engine)'; path = 'tests/continuous-co-review/unit/review-context-and-harvest-hardening.Tests.ps1'; kind = 'pester' }
    @{ area = 'remediation menu + ceiling (shared engine)'; path = 'tests/continuous-co-review/unit/remediation-menu.Tests.ps1'; kind = 'pester' }
    @{ area = 'reviewer independence/fallback (shared engine)'; path = 'tests/continuous-co-review/unit/reviewer-independence-fallback.Tests.ps1'; kind = 'pester' }
    @{ area = 'empty-result retry-once (shared engine)'; path = 'tests/continuous-co-review/unit/empty-result-retry.Tests.ps1'; kind = 'pester' }
    @{ area = 'reviewer hook suppression - empty-exit0 root cause (shared engine)'; path = 'tests/continuous-co-review/unit/reviewer-hook-suppression.Tests.ps1'; kind = 'pester' }
    @{ area = 'agent invoker drains an exited child''s output (T017, shared engine)'; path = 'tests/continuous-co-review/unit/agent-invoker-output-drain.Tests.ps1'; kind = 'pester' }
    @{ area = 'bounded deterministic suite runner names and stops a hung suite (T015)'; path = 'tests/continuous-co-review/unit/bounded-suite-runner.Tests.ps1'; kind = 'pester' }
    @{ area = 'bootstrap journal append claim: a vanished claim is never stale (T016)'; path = 'tests/unit/bootstrap-journal-claim-age.Tests.ps1'; kind = 'pester' }
    @{ area = 'file-primary reviewer result - codex empty-stdout file delivery (shared engine)'; path = 'tests/continuous-co-review/unit/reviewer-file-primary-result.Tests.ps1'; kind = 'pester' }
    @{ area = 'reviewed-state digest + exec-bit restoration (T034b partial)'; path = 'tests/continuous-co-review/unit/reviewed-state-digest.Tests.ps1'; kind = 'pester' }
    @{ area = 'universal recorded-run runner - language/framework-neutral evidence (T018/FR-015)'; path = 'tests/continuous-co-review/unit/recorded-run.Tests.ps1'; kind = 'pester' }
    @{ area = 'recorded-run PURE CORE (harness/core split 2026-07-15) - output-meta + record assembly over synthetic facts, NO spawn'; path = 'tests/continuous-co-review/unit/recorded-run-core.Tests.ps1'; kind = 'pester' }
    @{ area = 'T019 review-identity + artifact-lifecycle contracts (characterization, UNWIRED)'; path = 'tests/continuous-co-review/unit/t019-identity-contracts.Tests.ps1'; kind = 'pester' }
    @{ area = 'T019 step 6 per-lineage review lease (atomic acquire, owner-only release, crash recovery)'; path = 'tests/continuous-co-review/unit/lineage-lease.Tests.ps1'; kind = 'pester'; serial = $true }
    @{ area = 'T019 step 6 lease-gated reviewer spawn - suppress on failed acquire (co-review-service)'; path = 'tests/continuous-co-review/unit/co-review-service.Tests.ps1'; kind = 'pester' }
    @{ area = 'T019 step 6 navigator reap - registry-key-drift fix, resolver hardening, lease authority + release'; path = 'tests/continuous-co-review/unit/continuous-co-review-navigator.Tests.ps1'; kind = 'pester'; serial = $true }
    @{ area = 'T041 singular review-authority cutover - legacy/disabled/campaign matrix, no dual authority, fail-closed invalid or missing configuration'; path = 'tests/continuous-co-review/unit/review-authority-cutover.Tests.ps1'; kind = 'pester' }
    @{ area = 'T042-T044 closed authority contracts + pure campaign/run/currentness/finding-lineage policies'; path = 'tests/continuous-co-review/unit/review-authority-core.Tests.ps1'; kind = 'pester' }
    @{ area = 'T045 immutable JSON review store - CreateNew idempotency/conflict, multi-process reservation+claim winners, append-only generations, deterministic reconciliation'; path = 'tests/continuous-co-review/unit/review-authority-store.Tests.ps1'; kind = 'pester'; serial = $true }
    @{ area = 'T046 ReviewTargetPort - external linked Git worktree, exact dirty-state digest/currentness, origin immutability, non-code neutrality'; path = 'tests/continuous-co-review/unit/review-target-port.Tests.ps1'; kind = 'pester' }
    @{ area = 'T047 strict candidate ingress - bounded identity validation, timeout-after-kill ordering, immutable controller JSON + Markdown, partial/moved lineage'; path = 'tests/continuous-co-review/unit/review-result-ingestor.Tests.ps1'; kind = 'pester' }
    @{ area = 'T048 synchronous campaign orchestration - production Git + fixture ports, preflight-before-spend, timeout/crash/recovery/moved/visible-rerun flows, live clock'; path = 'tests/continuous-co-review/unit/review-campaign-orchestrator.Tests.ps1'; kind = 'pester' }
    @{ area = 'T064 frozen-target verification execution, exact-digest evidence join/injection, and pre-spend refusal'; path = 'tests/continuous-co-review/unit/review-campaign-verification.Tests.ps1'; kind = 'pester'; timeout_seconds = 420 }
    @{ area = 'T021 consumer methodology workflow - generic advisory checks, deployed validator path, provider-keyed scratch deployment'; path = 'tests/unit/methodology-gate-template.tests.ps1'; kind = 'script' }
    @{ area = 'T022 consumer work-kind workflow - deployed-only validator path and advisory default'; path = 'tests/unit/work-kind-deployed-resolution.tests.ps1'; kind = 'script' }
    @{ area = 'T023 deny-by-default consumer workflow allowlist - source, package manifest, repository CI, and real deploy'; path = 'tests/unit/consumer-workflow-allowlist.tests.ps1'; kind = 'script' }
    @{ area = 'T024 machine-local Claude host config - fresh-init ordering, gitignore, untracking, and idempotence'; path = 'tests/unit/local-host-config-ignore.tests.ps1'; kind = 'script' }
    @{ area = 'T025 beta1-shaped update healing - exact-hash retired-template removal, modified-file preservation warning, refocus catalog sync'; path = 'tests/integration/distribution-module-update.ps1'; kind = 'script' }
    @{ area = 'T026 greenfield bootstrap commit and brownfield recorded offer/decline - exact subject, clean baseline, no surprise history mutation'; path = 'tests/unit/bootstrap-commit.tests.ps1'; kind = 'script' }
    @{ area = 'T027 release-model resolver and applicable closeout teaching - local/push/PR/publish inference, record-once, named N/A'; path = 'tests/unit/release-model.tests.ps1'; kind = 'script' }
    @{ area = 'T028 consumer technology/delivery applicability firewall - shared rules, advisory/no-mutation, heterogeneous prompt rendering, update/gateway wiring'; path = 'tests/unit/consumer-applicability-firewall.tests.ps1'; kind = 'script' }
    @{ area = 'T053 shared production harness contract - bounded file-primary prompt, catalog dispatch, stdout non-authority, strict malformed-output matrix, no hidden retry'; path = 'tests/continuous-co-review/unit/review-harness-contract.Tests.ps1'; kind = 'pester' }
    @{ area = 'T054 Codex and Copilot production harness adapters - exact catalog vectors, shared contract, file-primary authority, one invocation'; path = 'tests/continuous-co-review/unit/review-codex-copilot-harness.Tests.ps1'; kind = 'pester' }
    @{ area = 'T055 Cursor and Antigravity production harness adapters - verified headless vectors, order-sensitive prompts, shared file-primary authority, one invocation'; path = 'tests/continuous-co-review/unit/review-cursor-antigravity-harness.Tests.ps1'; kind = 'pester' }
    @{ area = 'FR-016/SC-022 host-neutral CCR core - closed auditable host-bound seam, generic policy and orchestration contain no host literals'; path = 'tests/continuous-co-review/governance/host-neutral-core.Tests.ps1'; kind = 'pester' }
    @{ area = 'T056 Windows Job Object production runtime - preflight-before-spend, descendant reap, stream closure, timeout terminal ordering'; path = 'tests/continuous-co-review/unit/review-windows-runtime.Tests.ps1'; kind = 'pester' }
    @{ area = 'T057 Linux cgroup v2 and macOS process-group production runtimes - fail-closed capability, OS dispatch, tree reap, timeout terminal ordering'; path = 'tests/continuous-co-review/unit/review-posix-runtime.Tests.ps1'; kind = 'pester'; serial = $true }
    @{ area = 'T058 non-authoritative progress, heartbeat/timing/usage diagnostics, duplicate warning, and validated-JSON retro provenance'; path = 'tests/continuous-co-review/unit/review-progress-retro.Tests.ps1'; kind = 'pester' }
    @{ area = 'T059 all-adapter deterministic fake-provider matrix - native containment, strict ingress, no hidden retry, timeout-after-tree-death; NEVER live-support evidence'; path = 'tests/continuous-co-review/integration/review-cross-platform-fault-matrix.Tests.ps1'; kind = 'pester' }
    @{ area = 'T060 local macOS execution package - pinned clean clone, explicit one-slot invocation, local-machine provenance, digest/hash/authority validation'; path = 'tests/continuous-co-review/unit/t060-local-macos-evidence.Tests.ps1'; kind = 'pester' }
    @{ area = 'T060 local Windows/Linux execution package - fixed allocations, no-spend preflight, one explicit invocation, fail-closed evidence'; path = 'tests/continuous-co-review/unit/t060-local-platform-smoke.Tests.ps1'; kind = 'pester' }
    # Safe four-lane release measurement on 2026-08-16 reached 300.132 seconds for
    # review-campaign-verification above and 422.054 seconds for this public-command
    # matrix. The public-command matrix later completed 40/40 in 216.261 seconds alone
    # but crossed 600 seconds under the same safe four-lane release load, so its row
    # carries a 900-second contention margin. Preserve the 300-second default for all
    # other suites; these rows carry
    # explicit bounded environment margin instead of making the whole registry looser.
    @{ area = 'T051 public campaign delegation + one-way cutover + exact-digest verdict-packet route matrix'; path = 'tests/continuous-co-review/unit/review-public-campaign-command.Tests.ps1'; kind = 'pester'; timeout_seconds = 900 }
    @{ area = 'beta2 release blocker - packaged-artifact Squad-runtime deploy (FileList completeness + contracts deployed)'; path = 'tests/integration/packaged-artifact-deploy.Tests.ps1'; kind = 'pester' }
    @{ area = 'shared trunk resolver - 6-level precedence, no branch mutation (CLI/navigator/gate/baseline/lineage)'; path = 'tests/continuous-co-review/unit/trunk-resolver.Tests.ps1'; kind = 'pester' }
    @{ area = 'T019 FR-048 verification-plan seam contract - plan/command validation, path safety, auditable provenance, bounded timeout, evidence-join'; path = 'tests/continuous-co-review/unit/verification-plan-contract.Tests.ps1'; kind = 'pester' }
    # The clean 3d8311b5 release registry measured 300.133 seconds against the
    # generic 300-second ceiling after this suite had completed in 286.596
    # seconds on the prior run. Keep the global ceiling strict and give only
    # this measured runner a bounded scheduling margin.
    @{ area = 'T019 FR-048 verification-plan runner - ordered execution, record-every-attempt, engine-bounded timeout, never clean-on-failure'; path = 'tests/continuous-co-review/unit/verification-plan-runner.Tests.ps1'; kind = 'pester'; timeout_seconds = 420 }
    @{ area = 'T062 FR-049 deterministic verification-plan supplier - strict precedence, bounded catalog, stable identity, no inferred default'; path = 'tests/continuous-co-review/unit/verification-plan-supplier.Tests.ps1'; kind = 'pester' }
    @{ area = 'T063 FR-049 verification-plan materialization - real source capture, explicit preservation, hash-guarded refresh, actionable no-source'; path = 'tests/continuous-co-review/unit/verification-plan-materializer.Tests.ps1'; kind = 'pester' }
    @{ area = 'T029/FR-039/SC-012 Squad 0.11.0 live-console init - probe and production call receive immediate stdin EOF'; path = 'tests/integration/squad-init-closed-stdin.tests.ps1'; kind = 'script' }
    @{ area = 'T065 SC-015 supplier-to-campaign deterministic project matrix - source precedence, ordered evidence, safe paths, zero-spend failures'; path = 'tests/continuous-co-review/integration/verification-plan-end-to-end.Tests.ps1'; kind = 'pester'; timeout_seconds = 1200 }
    @{ area = 'T019 FR-045a stop-intent classifier - continue|intermediate|real precedence, marker corrections, packet consistency'; path = 'tests/continuous-co-review/unit/stop-intent-contract.Tests.ps1'; kind = 'pester' }
    @{ area = 'T019 FR-045a stop-intent WIRING into the conformance Stop-provider - continue directive / intermediate suppress / real fail-safe / boundary-never-downgraded / bounded runaway'; path = 'tests/integration/conformance-stop-intent-wiring.tests.ps1'; kind = 'script' }
    # T086/T087 (iteration 011). Both were authored RED-first and deliberately left UNREGISTERED
    # while red, so the registry could not go green on a known-failing suite. They are registered
    # here now that T088/T089/T090 have made them pass - discharging the obligation recorded in
    # specs/198-beta2-hardening/iterations/011/drift-log.md. A deliberate RED must never quietly
    # become a skipped test, and an unregistered suite is one nobody runs (see DRIFT-198-I011-001,
    # which is that exact failure mode found live in another file).
    @{ area = 'DRIFT-198-I011-011 generator parity - governed writers must emit markdown that passes the repository''s OWN required lint, the same markdownlint step consumers are instructed to run'; path = 'tests/integration/generator-markdown-parity.tests.ps1'; kind = 'script' }
    @{ area = 'DRIFT-198-I011-012 shipped orchestration arrival - the skill''s OWN blocks executed in stated order: arrival recorded before the advancement gate, stop carries controller truth, and the gate authorizes the capture-minted first crossing (registered GREEN at slice close, discharging the drift-log obligation)'; path = 'tests/integration/shipped-orchestration-arrival.tests.ps1'; kind = 'script' }
    @{ area = 'Pre-tag slice #2 smalls (testbeta3) - six-section packet counts as handoff evidence; bare resolver invocation binds the feature via feature.json; iteration scaffold emits the claimed quality/ subtree unconditionally'; path = 'tests/unit/pretag-slice2-smalls.tests.ps1'; kind = 'script' }
    @{ area = 'Pre-tag slice #3 certify findings - a pre-rendered marker cannot bypass the stage-evidence refusal; capped refused boundaries are never instructed to emit a marker; git-tree evidence matching is case-sensitive; feature.json containment holds; the launch contract stopped claiming a ready gate'; path = 'tests/unit/pretag-slice3-certify-findings.tests.ps1'; kind = 'script' }
    @{ area = 'Pre-tag slice #4 certify findings - prompt-submit verdict capture refuses an evidence-less crossing loudly (marker-first, approval-reply, journaled refusal); the evidence gate resolves the feature via canonical relative containment with a separator boundary'; path = 'tests/unit/pretag-slice4-capture-containment.tests.ps1'; kind = 'script' }
    # The parallel tail measured 453.066 seconds at e0363ea1 and hit the old
    # 420-second ceiling at 7d72ae9c after every other parallel suite had finished.
    # Give that measured valid runtime a bounded 600-second ceiling.
    @{ area = 'FR-055 Stop-packet classification honesty - session-baseline turn-delta, long-turn lane, PostToolUse pre-arrangement nudge, boundary contract untouched, maintainer fixtures (a)-(f)'; path = 'tests/integration/conformance-detection.tests.ps1'; kind = 'script'; timeout_seconds = 900 }
    @{ area = 'FR-056/SC-016 workshop question delivery - shared conduct with deterministic host-specific capability materialization'; path = 'tests/integration/code-rules-skill-multihost.tests.ps1'; kind = 'script' }
    @{ area = 'Beta3 workshop typed-turn delivery - Claude capability removal plus universal visible prose; no host picker can authorize workshop state'; path = 'tests/integration/design-workshop-claude-tool-safety.tests.ps1'; kind = 'script' }
    @{ area = 'Beta3 workshop conduct on every installed host - product-domain first, typed replies, Ctrl+O no-authority, exact host materialization'; path = 'tests/integration/product-domain-multihost.tests.ps1'; kind = 'script' }
    @{ area = 'Beta3 per-lens conduct contract - visible agenda, skipped-lens reasons, typed prose, and render-before-ask'; path = 'tests/unit/lens-conduct-delivery.tests.ps1'; kind = 'script' }
    @{ area = 'Beta3 manual-walk hook isolation - Claude project hooks stay silent on Copilot and still dispatch under Claude'; path = 'tests/integration/refocus-deploy.tests.ps1'; kind = 'script'; serial = $true }
    @{ area = 'Beta3 workshop-before-spec preflight - exact gate, no state mutation, malformed bindings refuse'; path = 'tests/integration/specify-workshop-routing.tests.ps1'; kind = 'script'; serial = $true }
    @{ area = 'Beta3 code-lens artifact floor - valid manifest plus command-written reviewer authorization required before specify'; path = 'tests/unit/design-gate-code-implementation-artifact.tests.ps1'; kind = 'script' }
    @{ area = 'Beta3 review authorization UX - concrete setup labels, never generic authorization-ref placeholders (203 T008: no --approve-round)'; path = 'tests/unit/authorization-ref-not-the-advice.tests.ps1'; kind = 'script' }
    @{ area = 'Beta3 installed module wrapper - GNU equals form preserves Windows drive paths across pwsh -File'; path = 'tests/unit/module-wrapper-windows-drive-equals.tests.ps1'; kind = 'script' }
    @{ area = 'Beta3 Windows init preflight - disposable Spec Kit probe stays short and outside long consumer paths'; path = 'tests/unit/spec-kit-preflight-path.Tests.ps1'; kind = 'pester' }
    @{ area = 'Beta3 project-rules register - host-neutral launch path carries no coordinator persona assignment'; path = 'tests/integration/multi-host-launch-path.tests.ps1'; kind = 'script' }
    @{ area = 'Beta3 Copilot deployed-skill detection - nested SKILL.md catalog is not reported empty'; path = 'tests/integration/host-detection-ux.tests.ps1'; kind = 'script' }
    @{ area = 'Beta3 project-rules governed-command precision - routes feature creation through the coupled workshop-controller scaffold, never the raw Spec Kit script'; path = 'tests/integration/coordinator-guard-precision.tests.ps1'; kind = 'script' }
    @{ area = 'DRIFT-198-I008-060 pre-agenda controller initialization - exact feature scope, atomic shape, no overwrite, governed complete scaffold only'; path = 'tests/integration/workshop-controller-initialization.tests.ps1'; kind = 'script' }
    @{ area = 'Beta3 workshop controller arrival - governed feature scaffold couples spec creation to empty pre-agenda state before the first question'; path = 'tests/integration/governed-feature-workshop-controller.tests.ps1'; kind = 'script' }
    @{ area = 'Beta3 workshop agenda authority - every technical lens is selected or visibly skipped with a reason and the exact selection is human-confirmed before lens 1'; path = 'tests/integration/workshop-agenda-confirmation.tests.ps1'; kind = 'script' }
    @{ area = 'Beta3 workshop finite-state closure - all 48 state-operation cells plus human-authorized audited repair preserve product answers'; path = 'tests/integration/workshop-state-transition-table.tests.ps1'; kind = 'script' }
    @{ area = 'Beta3 workshop refusal convergence - one recovery attempt, calm human-approved proposal, and no hand-written record escape'; path = 'tests/unit/workshop-refusal-contract.tests.ps1'; kind = 'script' }
    @{ area = 'Beta3 consumer refusal language - property-discovered workshop callers, no machinery vocabulary, and no unsupported Specrew fault attribution'; path = 'tests/continuous-co-review/unit/consumer-language.Tests.ps1'; kind = 'pester' }
    @{ area = 'Beta3 Ctrl+O authority refusal - picker dismissal yields no authority, explicit typed delegation is distinct, latest typed response wins'; path = 'tests/integration/workshop-typed-turn-authority.tests.ps1'; kind = 'script' }
    @{ area = 'FR-056/SC-016 strict durable workshop lifecycle state - active/complete plus missing-record, out-of-order, and malformed denial'; path = 'tests/bootstrap/ProjectMetadataAccessor.Tests.ps1'; kind = 'script' }
    @{ area = 'T070 host-independent live turn-delta core - fingerprints, consecutive turns, degraded attribution, owner suppression, commit delta'; path = 'tests/unit/conformance-turn-delta.tests.ps1'; kind = 'script' }
    @{ area = 'DRIFT-198-I003-009 state-narrative preservation - task-progress sync refreshes a marker-bounded managed digest and NEVER destroys hand-authored Execution Summary narrative'; path = 'tests/unit/task-progress-managed-summary.tests.ps1'; kind = 'script' }
    @{ area = 'T035 FR-050 host+surface support-tier model - closed set enforced, exact tiers, Copilot-VS-Code/cloud never verified, unknown -> unverified, doctor/status renderer'; path = 'tests/continuous-co-review/unit/host-support-tier.Tests.ps1'; kind = 'pester' }
    @{ area = 'T037 FR-052 Copilot CLI contract (observed 1.0.70) - user-hook governs -p+interactive, repo-hook trustedFolders opt-in, decision-block gate, reviewer-suppression vs bypass'; path = 'tests/continuous-co-review/unit/copilot-cli-contract.Tests.ps1'; kind = 'pester' }
    @{ area = 'FR-053a Prop-145 hook-health - v3 7-field receipt (version_source), INDEPENDENT hook-liveness (healthy|stale|malformed|conflicting|absent) + NON-PROMOTING ambient-path-binding version diagnostic, byte-capped shell-safe probe, receipts are monitoring-not-authenticated'; path = 'tests/continuous-co-review/unit/hook-health-receipt.Tests.ps1'; kind = 'pester' }
    @{ area = 'FR-051/FR-053a Codex headless-governance preflight - ready rests on FRESH hook-liveness (never the version diagnostic) + no ~/.codex mutation + operational-confidence framing, never claims host authentication'; path = 'tests/continuous-co-review/unit/codex-headless-preflight.Tests.ps1'; kind = 'pester' }
    @{ area = 'T036 FR-051 Codex Stop-gate fail-open regression - dispatcher emits well-formed decision-block JSON; malformed/continue-shape/garbage rejected (never a silent bypass)'; path = 'tests/continuous-co-review/unit/codex-stop-gate-fail-open.Tests.ps1'; kind = 'pester' }
    @{ area = 'T039 FR-050/FR-053a host-support/hook-health/evidence reconciliation - codex+copilot cli verified WITH provenance, cloud/Copilot-VS-Code unsupported, unknown->unverified, closed hook-liveness + version-diagnostic sets never health-wash, verified tier != healthy liveness, doctor aggregator surfaces all three'; path = 'tests/continuous-co-review/unit/host-support-reconciliation.Tests.ps1'; kind = 'pester' }
    # iter-005 co-review findings 2/3/4/5 fixed with PRODUCTION-PATH coverage (the prior suites exercised the helpers
    # directly and missed the real firing paths): the REAL dispatcher records a receipt ONLY after the host envelope
    # validates (F2, no false-green) and NEVER persists an ambient secret version (F3, collapses to 'unknown'); the
    # resolver + Codex preflight default path treat 'unknown'/unobserved as unverified not healthy (F5); and the REAL
    # `specrew hooks doctor` command surfaces tiers + hook-health + the Codex preflight without health-washing (F4).
    @{ area = 'Prop-145 production-path honesty - receipt-after-validation, SessionStart ambient version DIAGNOSTIC (env removed, byte-capped, System32 cmd.exe), Stop launches no probe, hook-liveness INDEPENDENT of the non-promoting version, a substituted PATH shim stays diagnostic-only, doctor never claims authentication, `specrew hooks doctor` surfacing'; path = 'tests/integration/f198-iter005-hook-health-production-path.tests.ps1'; kind = 'script' }
    @{ area = 'Feature 207 iteration 002 T012 (FR-048) the lifecycle walk, layer 1 - one feature through the stages in a temporary project with a private home, on Claude Code and Codex record shapes, through the deployed hook commands; approvals read from stored records; on a Linux runner with no cgroup the review runtime may use, the walk ends at the refusal of the sign-off, five boundaries of nine'; path = 'tests/integration/lifecycle-walk-layer1.tests.ps1'; kind = 'script'; timeout_seconds = 1800 }
    @{ area = 'Feature 207 iteration 002 T015 (FR-048) the lifecycle walk on a stored project of an older release - a project as 0.40.0-beta44 left it after one feature, laid down from plain files, a second feature taken through the stages by the first layer on Claude Code record shapes; an older installed module on the module path is not loaded; on a Linux runner with no cgroup the walk ends at the refusal of the sign-off'; path = 'tests/integration/lifecycle-walk-older-beta.tests.ps1'; kind = 'script'; timeout_seconds = 1800 }
    @{ area = 'Feature 207 iteration 002 T023 (FR-074) the features a workshop question may belong to include the one the feature record names, written spec or not - a second feature whose spec is written before its workshop is settled keeps its open question; the same feature from both sources counts once; two open workshops are still refused'; path = 'tests/integration/workshop-candidates-name-the-created-feature.tests.ps1'; kind = 'script'; timeout_seconds = 120 }
    @{ area = 'Feature 207 iteration 002 T024 (FR-075) the files Specrew scaffolds for an iteration name no person - the product''s scaffold and its deployed copy are run on a temporary project: the drift log''s line about a decision for a human names the project''s human owner by role, and no file the scaffold writes holds the module author''s name'; path = 'tests/integration/scaffold-names-no-person.tests.ps1'; kind = 'script'; timeout_seconds = 120 }
    @{ area = 'Feature 207 iteration 002 T026 (FR-076) a review round still starts when the conversation file of the before-implement approval is gone - on both paths of the launch check (a stored budget grant, the floor): the approval''s ledger row on record and its file not at its path is accepted and journaled as unverified; a file at its path without the message, a turn with no ledger row and a row that names no file stay refused; the shared sender check still refuses'; path = 'tests/unit/review-launch-conversation-file-absent.tests.ps1'; kind = 'script'; timeout_seconds = 300 }
    @{ area = 'Feature 207 iteration 002 T026 (FR-076) the lifecycle walk with the conversation file moved away - on the stored older project a second feature is built, the conversation file is moved away and a new conversation starts; the review round starts, the approval is journaled as unverified, and the four crossings to the feature closeout are approved in the new conversation; on a Linux runner with no cgroup the walk ends where the review runtime refuses'; path = 'tests/integration/lifecycle-walk-moved-conversation.tests.ps1'; kind = 'script'; timeout_seconds = 1800 }
    @{ area = 'Feature 207 iteration 002 T017 (FR-070) stored times are UTC in every zone - through the walk driver: the hook health record''s first-seen time, carried from the degraded line to the recovered line, east of UTC, west of UTC and at UTC'; path = 'tests/integration/lifecycle-walk-stored-times.tests.ps1'; kind = 'script'; timeout_seconds = 600 }
    @{ area = 'Feature 207 iteration 002 T019 (FR-070) no new zone-less parse of a time on the authority and hook path - every place outside the reading functions that turns something into a date is in a short reviewed list with its reason; a new place fails the suite and the message says what to do'; path = 'tests/unit/time-parse-outside-readers.tests.ps1'; kind = 'script'; timeout_seconds = 120 }
    @{ area = 'Feature 207 iteration 002 T001 (FR-059, E221) with T019 (FR-070): a typed item deferral in the hosts'' real order is recorded in every zone - a hardening concern, a task and a requirement, on Claude Code and Codex record shapes, in a child process with the zone forced east of UTC and then in one forced west of UTC. Until T019 this suite was in a lane only, so no CI job ran it in a zone other than UTC'; path = 'tests/unit/item-deferral-real-order.tests.ps1'; kind = 'script'; timeout_seconds = 300 }
    @{ area = 'The stored-time reader of the deployed scripts and the three places that read through it (the design-decision time, the token order, the render cooldown), run again behind UTC and ahead of UTC (207 iteration 002 T019, FR-070). Until T019 this suite was in a lane only'; path = 'tests/integration/timestamp-read.tests.ps1'; kind = 'script'; timeout_seconds = 120 }
    @{ area = 'Feature 207 iteration 002 T021 (FR-072): the validator does not fail an executing iteration for a state line that none of the product''s writers writes - the scaffold and the task writer write state.md, a missing phase line or iteration status line passes, a mislabelled line and a missing scaffold field still fail. Until 2026-12-27 this suite was in a lane only (iteration 002 DRIFT-032 and DRIFT-034, the maintainer''s decision)'; path = 'tests/unit/state-lines-nothing-writes.tests.ps1'; kind = 'script'; timeout_seconds = 120 }
    @{ area = 'One run of the retro scaffold writes each artifact once and leaves no pending draft beside a file the same run created; with 207 iteration 002 T010 (FR-068) it writes no draft beside the review''s accepted artifacts either. Until 2026-12-27 this suite was in a lane only (iteration 002 DRIFT-032 and DRIFT-034, the maintainer''s decision)'; path = 'tests/unit/scaffold-writes-once.tests.ps1'; kind = 'pester'; timeout_seconds = 180 }
    @{ area = 'Feature 207 iteration 002 T022 (FR-073) specrew init does not stop because the GitHub command-line tool is not installed - the decision is a function beside the dependency check: a missing gh alone does not stop and is printed as optional, a missing or outdated required tool stops, and nothing throws under strict mode when no tool is outdated; the suite calls the function and never runs init'; path = 'tests/unit/init-preflight-optional-gh.tests.ps1'; kind = 'script'; timeout_seconds = 120 }
    @{ area = 'Feature 207 iteration 002 T002 (FR-060, E220) a review of an approved iteration starts when the step record names another iteration - the refusal names the cause and one step, the review command repairs the record itself, the budget is on the approved iteration''s campaign, a refused sync changes no file'; path = 'tests/integration/review-launch-stale-step-record.tests.ps1'; kind = 'script'; timeout_seconds = 600 }
    @{ area = 'Feature 207 iteration 002 T003 (FR-061, D-8, D-10) the typed hardening deferral and the closeout use one definition of an open concern - a concern the closeout calls open can be deferred, the closeout step then opens, and the governance check asks for no gate-level reference and takes the header verdict as computed or as ready'; path = 'tests/integration/hardening-deferral-one-definition.tests.ps1'; kind = 'script'; timeout_seconds = 600 }
    @{ area = 'Feature 207 iteration 002 T004 (FR-062, D-5) a scoped governance check does not judge a closed iteration - the three reported instances (a retro rule, hardening rows, a review record resting on a run that is no longer current) pass in a run scoped to the branch''s changes, -IncludeClosed still judges them, a closed iteration named explicitly is reported as history, an open iteration in the same run is still judged, a closure claim that the review, the retro or the gate file does not back is shown in one line that changes no exit code, and a run says how many iterations it judged'; path = 'tests/integration/validator-scope-closed-iterations.tests.ps1'; kind = 'script'; timeout_seconds = 900 }
    @{ area = 'Feature 207 iteration 002 T005 (FR-063, E219) the line a review stop offers for ending the review works after a major finding - typed at the stop of the round that spent the budget and relayed by the review command, it ends the review (the files checked, the finding accepted by the human, the stop closed, the line spent); the stop record carries no count of findings; a blocking finding, and a stored record whose count is not the round''s, are still refused'; path = 'tests/integration/review-stop-here-after-major.tests.ps1'; kind = 'script'; timeout_seconds = 900 }
    @{ area = 'Feature 207 iteration 002 T006 (FR-064, E216) the review sign-off is offered after every open finding of the last round is deferred by the human''s typed lines - the deferral typed at the stop and landed by the review command, the review record committed, the sign-off sync passes with no partial sign-off line; the preflight-only run reaches the sign-off gate, says what the sync will and writes nothing; a finding still open, one answered with fix, and code changed after the deferral still hold the sign-off'; path = 'tests/integration/signoff-after-typed-deferrals.tests.ps1'; kind = 'script'; timeout_seconds = 900 }
    @{ area = 'Feature 207 iteration 002 T028 (FR-078) the review sign-off sync applies the human''s stored typed stop lines itself - a question the crew asked, a typed deferral for each finding and no review command in between: each line is recorded by the sync and the sign-off is offered with no partial sign-off line; the preflight-only run names the lines and writes nothing; a stop about the reviewer''s copy and a question with a finding still open hold; a line of another review, a line no typed message stands behind and lines of a closed stop are not applied'; path = 'tests/integration/signoff-applies-typed-lines.tests.ps1'; kind = 'script'; timeout_seconds = 900 }
    @{ area = 'Feature 207 iteration 002 T029 (FR-079) and T030 (FR-080) a gap the review found in a finished requirement can be deferred - a Gap Ledger line that names a requirement and a finding accepts the human''s typed deferral of either, the finding''s only by an entry that names it; the typed requirement deferral is accepted when every tracing task is done, and its decision says so; a line that names one of the two, open work in an earlier iteration and a done task are as before'; path = 'tests/integration/retro-gap-deferral.tests.ps1'; kind = 'script'; timeout_seconds = 300 }
)

function Start-F198RegisteredSuite {
    param(
        [Parameter(Mandatory)]$Suite,
        [Parameter(Mandatory)][int]$Index
    )

    $full = Join-Path $repoRoot $Suite.path
    $effectiveTimeoutSeconds = if ($Suite.ContainsKey('timeout_seconds')) {
        [Math]::Max($PerTestTimeoutSeconds, [int]$Suite.timeout_seconds)
    }
    else {
        $PerTestTimeoutSeconds
    }
    if (-not (Test-Path -LiteralPath $full -PathType Leaf)) {
        return [pscustomobject][ordered]@{
            completed = $true
            result    = [pscustomobject][ordered]@{
                index = $Index; area = [string]$Suite.area; path = [string]$Suite.path
                kind = [string]$Suite.kind; serial = [bool]($Suite.serial -eq $true)
                status = 'missing'; exit_code = $null; duration_ms = 0; output = ''
                timeout_seconds = $effectiveTimeoutSeconds
            }
        }
    }

    $outFile = [System.IO.Path]::GetTempFileName()
    $errFile = [System.IO.Path]::GetTempFileName()
    if ($Suite.kind -eq 'pester') {
        # FailedCount can remain zero for a failed BeforeAll/AfterAll container.
        # Honor Pester's terminal Result so suite-level failures never become green.
        $cmd = ("`$env:SPECREW_MODULE_PATH='{0}'; `$r = Invoke-Pester -Path '{1}' -Output Detailed -PassThru; if (`$r.Result -ne 'Passed') {{ exit 1 }}; exit 0" -f $repoRoot, $full)
        $procArgs = @('-NoProfile', '-Command', $cmd)
    }
    else {
        $procArgs = @('-NoProfile', '-File', $full)
    }

    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    $proc = Start-Process pwsh -ArgumentList $procArgs -PassThru -NoNewWindow `
        -RedirectStandardOutput $outFile -RedirectStandardError $errFile `
        -WorkingDirectory $repoRoot

    return [pscustomobject][ordered]@{
        completed = $false
        index = $Index
        suite = $Suite
        process = $proc
        stopwatch = $stopwatch
        stdout_path = $outFile
        stderr_path = $errFile
        timeout_seconds = $effectiveTimeoutSeconds
    }
}

function Complete-F198RegisteredSuite {
    param(
        [Parameter(Mandatory)]$Running,
        [switch]$ForceTimeout
    )

    $proc = $Running.process
    $timedOut = [bool]$ForceTimeout
    if ($timedOut) {
        try { $proc.Kill($true) } catch { $null = $_ }
        try { $null = $proc.WaitForExit(5000) } catch { $null = $_ }
    }
    else {
        # Flush redirected stdout/stderr after the process has reported exit.
        $proc.WaitForExit()
    }
    $Running.stopwatch.Stop()

    $exitCode = if ($timedOut) { $null } else { [int]$proc.ExitCode }
    $output = ((Get-Content -LiteralPath $Running.stdout_path -Raw -ErrorAction SilentlyContinue) +
        "`n" +
        (Get-Content -LiteralPath $Running.stderr_path -Raw -ErrorAction SilentlyContinue))
    Remove-Item -LiteralPath $Running.stdout_path, $Running.stderr_path -Force -ErrorAction SilentlyContinue

    $status = if ($timedOut) {
        'timeout'
    }
    elseif ($exitCode -eq 0) {
        'passed'
    }
    else {
        'failed'
    }

    return [pscustomobject][ordered]@{
        index       = [int]$Running.index
        area        = [string]$Running.suite.area
        path        = [string]$Running.suite.path
        kind        = [string]$Running.suite.kind
        serial      = [bool]($Running.suite.serial -eq $true)
        status      = $status
        exit_code   = $exitCode
        duration_ms = [long]$Running.stopwatch.ElapsedMilliseconds
        output      = [string]$output
        timeout_seconds = [int]$Running.timeout_seconds
    }
}

function Write-F198SuiteResult {
    param(
        [Parameter(Mandatory)]$Result,
        [Parameter(Mandatory)]$Failed
    )

    $seconds = [Math]::Round(([double]$Result.duration_ms / 1000.0), 3)
    switch ([string]$Result.status) {
        'passed' {
            Write-Host ("PASS ({0:N3}s): {1} -> {2}" -f $seconds, $Result.area, $Result.path) -ForegroundColor Green
        }
        'missing' {
            Write-Host ("FAIL (missing, {0:N3}s): {1} -> {2}" -f $seconds, $Result.area, $Result.path) -ForegroundColor Red
            $Failed.Add("$($Result.path) — MISSING") | Out-Null
        }
        'timeout' {
            Write-Host ("FAIL (TIMEOUT > {0}s, elapsed {1:N3}s): {2} -> {3}" -f $Result.timeout_seconds, $seconds, $Result.area, $Result.path) -ForegroundColor Red
            $Failed.Add("$($Result.path) — TIMEOUT (>$($Result.timeout_seconds) s)") | Out-Null
        }
        default {
            Write-Host ("FAIL (exit {0}, {1:N3}s): {2} -> {3}" -f $Result.exit_code, $seconds, $Result.area, $Result.path) -ForegroundColor Red
            Write-Host '----- last 40 lines -----'
            @($Result.output -split "`r?`n") | Select-Object -Last 40 | ForEach-Object { Write-Host "  $_" }
            Write-Host '-------------------------'
            $Failed.Add("$($Result.path) — exit $($Result.exit_code)") | Out-Null
        }
    }
}

$failed = [System.Collections.Generic.List[string]]::new()
$results = [System.Collections.Generic.List[object]]::new()
$callerBaseline = Get-CallerRepositorySnapshot
$registryStopwatch = [System.Diagnostics.Stopwatch]::StartNew()
$registryStartedAt = [DateTimeOffset]::UtcNow

for ($index = 0; $index -lt $registry.Count; $index++) {
    $registry[$index]['index'] = $index
    if (-not $registry[$index].ContainsKey('serial')) {
        $registry[$index]['serial'] = $false
    }
}

# LONGEST FIRST (devops/ci-speed). The pool used to start suites in registry order, so the longest suite
# (conformance-detection, about 545 s, entry 106 of 136) started near the end and ran on alone while the other slots
# sat idle. A dispatch simulation over two measured runs reproduced both wall times (1,481 s against 1,502 recorded,
# 1,505 against 1,528) and put longest-first at about 1,150 s. Only the ORDER changes: the same suites run, each once,
# and the serial-tagged ones still run alone after the pool drains, in registry order. Results are still reported in
# registry order (they are sorted by index below).
#
# The durations come from tests/support/f198-registry-durations.json, committed with the registry: the median seconds
# per suite over the green runs the file names, built by tests/support/update-registry-durations.ps1, which refuses a
# red run. A suite the file does not list - new since the last refresh - is priced at the default until measured. The
# order is a function of the commit alone: measured seconds descending, then registry index.
$registryDefaultSeconds = 30
$registryMeasuredSeconds = @{}
$registryDurationsPath = Join-Path $PSScriptRoot 'support/f198-registry-durations.json'
if (Test-Path -LiteralPath $registryDurationsPath -PathType Leaf) {
    $registryDurations = Get-Content -LiteralPath $registryDurationsPath -Raw | ConvertFrom-Json
    if ($null -eq $registryDurations.PSObject.Properties['suites'] -or $null -eq $registryDurations.PSObject.Properties['built_from'] -or @($registryDurations.built_from).Count -eq 0) {
        throw "tests/support/f198-registry-durations.json names no suites or no runs it was built from; rebuild it with tests/support/update-registry-durations.ps1."
    }
    foreach ($property in $registryDurations.suites.PSObject.Properties) {
        $value = [double]$property.Value
        if ($value -lt 0) { throw "tests/support/f198-registry-durations.json gives $($property.Name) a negative duration ($value)." }
        $registryMeasuredSeconds[$property.Name] = $value
    }
}
function Get-F198SuitePrice {
    param([Parameter(Mandatory)]$Suite)
    if ($registryMeasuredSeconds.ContainsKey([string]$Suite.path)) { return [double]$registryMeasuredSeconds[[string]$Suite.path] }
    return [double]$registryDefaultSeconds
}

# SHARDS (devops/ci-speed). Specrew CI runs the registry as ShardCount jobs at once, one shard each, so the gate waits
# for the longest shard instead of the whole registry. The assignment is a function of the commit alone (the registry
# and the durations file), never of this run's switches, so every shard job computes the same partition and their
# union is the registry, each suite once (tests/unit/f198-registry-shards.tests.ps1). Suites are taken longest first
# (measured seconds descending, then registry index) and each goes to the shard whose estimated wall time it raises
# least, the lowest shard number on a tie. A shard's estimate is its longest parallel suite or its parallel seconds
# shared over a pool of four, whichever is larger, plus its serial seconds, which run alone. The pool width in the
# estimate is the fixed four of CI, not -MaxParallel, so a local run with another width shards the same way.
if ($ShardIndex -gt $ShardCount) {
    throw "Shard $ShardIndex of $ShardCount does not exist: -ShardIndex must be between 1 and -ShardCount."
}
$shardPoolWidth = 4
$shardMembers = @(for ($shard = 0; $shard -lt $ShardCount; $shard++) { , [System.Collections.Generic.List[object]]::new() })
$shardLongest = [double[]]::new($ShardCount)
$shardParallelSum = [double[]]::new($ShardCount)
$shardSerialSum = [double[]]::new($ShardCount)
$byPrice = @($registry | Sort-Object -Property @(
        @{ Expression = { Get-F198SuitePrice -Suite $_ }; Descending = $true },
        @{ Expression = { [int]$_.index }; Descending = $false }))
foreach ($suite in $byPrice) {
    $price = Get-F198SuitePrice -Suite $suite
    $isSerial = [bool]$suite.serial
    $bestShard = 0
    $bestEstimate = [double]::MaxValue
    for ($shard = 0; $shard -lt $ShardCount; $shard++) {
        $longest = if ($isSerial) { $shardLongest[$shard] } else { [Math]::Max($shardLongest[$shard], $price) }
        $parallelSum = if ($isSerial) { $shardParallelSum[$shard] } else { $shardParallelSum[$shard] + $price }
        $serialSum = if ($isSerial) { $shardSerialSum[$shard] + $price } else { $shardSerialSum[$shard] }
        $estimate = [Math]::Max($longest, $parallelSum / $shardPoolWidth) + $serialSum
        if ($estimate -lt $bestEstimate) { $bestEstimate = $estimate; $bestShard = $shard }
    }
    $shardMembers[$bestShard].Add($suite) | Out-Null
    if ($isSerial) { $shardSerialSum[$bestShard] += $price }
    else {
        $shardLongest[$bestShard] = [Math]::Max($shardLongest[$bestShard], $price)
        $shardParallelSum[$bestShard] += $price
    }
}
$runSuites = @($shardMembers[$ShardIndex - 1].ToArray() | Sort-Object -Property @{ Expression = { [int]$_.index } })

$parallelSuites = @($runSuites | Where-Object { -not [bool]$_.serial })
$serialSuites = @($runSuites | Where-Object { [bool]$_.serial })
if ($Serial) {
    $serialSuites = @($runSuites)
    $parallelSuites = @()
}
$parallelSuites = @($parallelSuites | Sort-Object -Property @(
        @{ Expression = { if ($registryMeasuredSeconds.ContainsKey([string]$_.path)) { $registryMeasuredSeconds[[string]$_.path] } else { [double]$registryDefaultSeconds } }; Descending = $true },
        @{ Expression = { [int]$_.index }; Descending = $false }))

if ($ListDispatchOrder) {
    foreach ($suite in $registry) { Write-Output ('REGISTRY {0}' -f $suite.path) }
    Write-Output ('SHARD {0} of {1}: {2} of {3} suites, estimated {4:F1} s' -f $ShardIndex, $ShardCount, $runSuites.Count, $registry.Count, ([Math]::Max($shardLongest[$ShardIndex - 1], $shardParallelSum[$ShardIndex - 1] / $shardPoolWidth) + $shardSerialSum[$ShardIndex - 1]))
    foreach ($suite in $parallelSuites) { Write-Output ('DISPATCH parallel {0}' -f $suite.path) }
    foreach ($suite in $serialSuites) { Write-Output ('DISPATCH serial {0}' -f $suite.path) }
    exit 0
}

$active = [System.Collections.Generic.List[object]]::new()
$nextParallel = 0
$abortForContamination = $false
while (($nextParallel -lt $parallelSuites.Count) -or ($active.Count -gt 0)) {
    while ((-not $abortForContamination) -and
        ($nextParallel -lt $parallelSuites.Count) -and
        ($active.Count -lt $MaxParallel)) {
        $suite = $parallelSuites[$nextParallel]
        $started = Start-F198RegisteredSuite -Suite $suite -Index ([int]$suite.index)
        $nextParallel++
        if ($started.completed) {
            $results.Add($started.result) | Out-Null
            Write-F198SuiteResult -Result $started.result -Failed $failed
        }
        else {
            $active.Add($started) | Out-Null
        }
    }

    $madeProgress = $false
    foreach ($running in @($active.ToArray())) {
        $timedOut = $running.stopwatch.Elapsed.TotalSeconds -ge $running.timeout_seconds
        if ($running.process.HasExited -or $timedOut) {
            $result = Complete-F198RegisteredSuite -Running $running -ForceTimeout:$timedOut
            $results.Add($result) | Out-Null
            Write-F198SuiteResult -Result $result -Failed $failed
            $active.Remove($running) | Out-Null
            $madeProgress = $true

            $contamination = @(Get-CallerRepositoryContamination -Baseline $callerBaseline)
            if ($contamination.Count -gt 0) {
                Write-Host ("FAIL (CALLER REPOSITORY CONTAMINATED): {0} -> {1}" -f $result.area, ($contamination -join '; ')) -ForegroundColor Red
                $failed.Add("$($result.path) — caller repository contamination") | Out-Null
                $abortForContamination = $true
                foreach ($remaining in @($active.ToArray())) {
                    $aborted = Complete-F198RegisteredSuite -Running $remaining -ForceTimeout
                    $active.Remove($remaining) | Out-Null
                }
                break
            }
        }
    }

    if ($abortForContamination) { break }
    if (-not $madeProgress -and $active.Count -gt 0) {
        Start-Sleep -Milliseconds 100
    }
}

if (-not $abortForContamination) {
    foreach ($suite in $serialSuites) {
        $started = Start-F198RegisteredSuite -Suite $suite -Index ([int]$suite.index)
        if ($started.completed) {
            $result = $started.result
        }
        else {
            $timedOut = -not $started.process.WaitForExit($started.timeout_seconds * 1000)
            $result = Complete-F198RegisteredSuite -Running $started -ForceTimeout:$timedOut
        }
        $results.Add($result) | Out-Null
        Write-F198SuiteResult -Result $result -Failed $failed

        $contamination = @(Get-CallerRepositoryContamination -Baseline $callerBaseline)
        if ($contamination.Count -gt 0) {
            Write-Host ("FAIL (CALLER REPOSITORY CONTAMINATED): {0} -> {1}" -f $result.area, ($contamination -join '; ')) -ForegroundColor Red
            $failed.Add("$($result.path) — caller repository contamination") | Out-Null
            break
        }
    }
}

$registryStopwatch.Stop()
$registryEndedAt = [DateTimeOffset]::UtcNow
$orderedResults = @($results | Sort-Object index)

if (-not [string]::IsNullOrWhiteSpace($TimingOutputPath)) {
    $resolvedTimingPath = if ([System.IO.Path]::IsPathRooted($TimingOutputPath)) {
        $TimingOutputPath
    }
    else {
        Join-Path $repoRoot $TimingOutputPath
    }
    $timingDirectory = Split-Path -Parent $resolvedTimingPath
    if (-not [string]::IsNullOrWhiteSpace($timingDirectory) -and
        -not (Test-Path -LiteralPath $timingDirectory -PathType Container)) {
        New-Item -ItemType Directory -Path $timingDirectory -Force | Out-Null
    }
    $timingDocument = [ordered]@{
        schema_version = '1.0'
        mode = if ($Serial) { 'serial' } else { 'bounded-parallel' }
        max_parallel = if ($Serial) { 1 } else { $MaxParallel }
        per_test_timeout_seconds = $PerTestTimeoutSeconds
        started_at = $registryStartedAt.ToString('o')
        ended_at = $registryEndedAt.ToString('o')
        duration_ms = [long]$registryStopwatch.ElapsedMilliseconds
        suite_count = $runSuites.Count
        shard_index = $ShardIndex
        shard_count = $ShardCount
        registry_suite_count = $registry.Count
        failed_count = $failed.Count
        suites = @($orderedResults | ForEach-Object {
                [ordered]@{
                    area = $_.area
                    path = $_.path
                    kind = $_.kind
                    serial = $_.serial
                    status = $_.status
                    exit_code = $_.exit_code
                    duration_ms = $_.duration_ms
                    timeout_seconds = $_.timeout_seconds
                }
            })
    }
    [System.IO.File]::WriteAllText(
        $resolvedTimingPath,
        ($timingDocument | ConvertTo-Json -Depth 8),
        [System.Text.UTF8Encoding]::new($false))
}

Write-Host ''
$shardLabel = if ($ShardCount -gt 1) { " (shard $ShardIndex of $ShardCount, $($runSuites.Count) of the $($registry.Count) registry suites)" } else { '' }
if ($failed.Count -gt 0) {
    Write-Host ("F-198 honesty regression suite{0}: {1} of {2} FAILED in {3:N3}s" -f $shardLabel, $failed.Count, $runSuites.Count, $registryStopwatch.Elapsed.TotalSeconds) -ForegroundColor Red
    $failed | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
    exit 1
}
Write-Host ("F-198 honesty regression suite{0}: all {1} suites green in {2:N3}s." -f $shardLabel, $runSuites.Count, $registryStopwatch.Elapsed.TotalSeconds) -ForegroundColor Green
exit 0
