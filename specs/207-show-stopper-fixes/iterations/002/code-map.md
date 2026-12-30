# Code Map: Iteration 002

**Schema**: v1
**Reviewed**: 2026-12-29
**Baseline Ref**: a8b363c25eeb6b95b31bc83f5b6c0c175851efad
**Test-to-Code Ratio**: 244:25

> **⚠️ Review Evidence Warning** _(Form-vs-Meaning Gap Detected)_
>
> This iteration's task tracking declares **27 completed task(s)**, but the git diff against baseline `a8b363c25eeb6b95b31bc83f5b6c0c175851efad` contains **300 file(s)**.
>
> **Severity**: WARNING
> **Implication**: Review evidence may be incomplete or misleading.
>
> **Possible causes**:
>
> - Implementation work was not committed before scaffolding review artifacts
> - Task status markers in plan.md or review.md do not match actual progress
> - Baseline reference in state.md is stale or incorrect
>
> **Remediation**:
>
> 1. Verify implementation is committed: `git diff a8b363c25eeb6b95b31bc83f5b6c0c175851efad...HEAD --stat`
> 2. If uncommitted work exists: `git add . && git commit -m "Implementation complete"`
> 3. Re-run scaffolder with `-Force` flag to regenerate review artifacts after commit
> 4. Re-run `validate-governance.ps1` to clear pre-review commit gate error
>
> _See Proposal 073 (Review Evidence Integrity) for background on this validation._

---

## Files Touched

| Path | Lines Added | Lines Removed | Owning Task ID(s) | Owning Role |
| ---- | ----------- | ------------- | ----------------- | ----------- |
| .gitattributes | 4 | 0 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| .markdownlintignore | 4 | 0 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| .specify/extensions/specrew-speckit/.specrew-extension-runtime.json | 8 | 8 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| .specify/extensions/specrew-speckit/refocus/iteration-closeout.md | 1 | 1 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| .specify/extensions/specrew-speckit/scripts/scaffold-iteration-artifacts.ps1 | 1 | 1 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| .specify/extensions/specrew-speckit/scripts/scaffold-retro-artifact.ps1 | 1 | 0 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| .specify/extensions/specrew-speckit/scripts/scaffold-reviewer-artifacts.ps1 | 9 | 1 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| .specify/extensions/specrew-speckit/scripts/shared-governance.ps1 | 115 | 14 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| .specify/extensions/specrew-speckit/scripts/specrew-conformance-provider.ps1 | 51 | 13 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| .specify/extensions/specrew-speckit/scripts/specrew-hook-dispatcher.ps1 | 9 | 1 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| .specify/extensions/specrew-speckit/scripts/validate-governance.ps1 | 194 | 14 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| .specrew/iteration-config.yml | 62 | 1 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| .specrew/verification-plan.json | 198 | 0 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| .squad/decisions.md | 82 | 0 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| .squad/events/lifecycle-events.jsonl | 6 | 0 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| .squad/identity/now.md | 5 | 5 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| CHANGELOG.md | 76 | 0 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| Specrew.psd1 | 4 | 4 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| docs/api-reference.md | 3 | 1 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| docs/release-notes-v0.40.0-beta45.md | 330 | 0 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| docs/review-scope/207-i002-round-1.md | 235 | 0 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| docs/review-scope/207-i002-round-2.md | 226 | 0 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| docs/troubleshooting.md | 3 | 2 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| docs/user-guide.md | 4 | 0 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| extensions/specrew-speckit/refocus/iteration-closeout.md | 1 | 1 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| extensions/specrew-speckit/scripts/scaffold-iteration-artifacts.ps1 | 1 | 1 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| extensions/specrew-speckit/scripts/scaffold-retro-artifact.ps1 | 1 | 0 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| extensions/specrew-speckit/scripts/scaffold-reviewer-artifacts.ps1 | 9 | 1 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| extensions/specrew-speckit/scripts/shared-governance.ps1 | 115 | 14 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| extensions/specrew-speckit/scripts/specrew-conformance-provider.ps1 | 51 | 13 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| extensions/specrew-speckit/scripts/specrew-hook-dispatcher.ps1 | 9 | 1 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| extensions/specrew-speckit/scripts/validate-governance.ps1 | 194 | 14 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| proposals/223-governed-return-to-an-earlier-step.md | 244 | 0 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| proposals/INDEX.md | 2 | 1 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| scripts/init/preflight.ps1 | 81 | 0 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| scripts/internal/bootstrap/HumanAuthorityStore.ps1 | 61 | 3 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| scripts/internal/continuous-co-review/continuous-co-review-navigator.ps1 | 4 | 2 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| scripts/internal/continuous-co-review/review-authority-core.ps1 | 3 | 2 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1 | 275 | 8 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| scripts/internal/continuous-co-review/review-signoff-evidence-gate.ps1 | 84 | 8 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| scripts/internal/continuous-co-review/signoff-gate-wiring.ps1 | 90 | 3 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| scripts/internal/specrew-hook-dispatcher.ps1 | 9 | 1 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| scripts/internal/sync-boundary-state.ps1 | 191 | 35 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| scripts/specrew-init.ps1 | 4 | 40 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| scripts/specrew-review.ps1 | 44 | 12 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| specs/207-show-stopper-fixes/iterations/002/drift-log.md | 3530 | 0 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| specs/207-show-stopper-fixes/iterations/002/plan.md | 359 | 0 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| specs/207-show-stopper-fixes/iterations/002/quality/hardening-gate.md | 52 | 0 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| specs/207-show-stopper-fixes/iterations/002/quality/mechanical-findings.json | 11 | 0 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| specs/207-show-stopper-fixes/iterations/002/quality/quality-evidence.md | 23 | 0 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| specs/207-show-stopper-fixes/iterations/002/review-signoff-listing.json | 10 | 0 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| specs/207-show-stopper-fixes/iterations/002/review.md | 220 | 0 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| specs/207-show-stopper-fixes/iterations/002/state.md | 36 | 0 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| specs/207-show-stopper-fixes/iterations/002/tasks-progress.yml | 167 | 0 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| specs/207-show-stopper-fixes/plan.md | 37 | 1 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| specs/207-show-stopper-fixes/spec.md | 447 | 8 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| specs/207-show-stopper-fixes/tasks.md | 304 | 2 | T001, T002, T003, T004, T005, T006, T008, T010, T011, T012, T013, T014, T015, T016, T017, T019, T020, T021, T022, T023, T024, T025, T026, T027, T028, T029, T030 | Implementer |
| tests/Dockerfile.publish-test | 5 | 2 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/bootstrap/BannerPrereleaseVersion.Tests.ps1 | 3 | 2 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/continuous-co-review/unit/advisory-names-the-humans-act.Tests.ps1 | 11 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/continuous-co-review/unit/campaign-pause-wiring.Tests.ps1 | 5 | 1 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/continuous-co-review/unit/records-only-source-repo-narrowed.Tests.ps1 | 22 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/f198-regression-suite.ps1 | 20 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/README.md | 81 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/branch.txt | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/conversation.jsonl | 31 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.claude/agents/implementer.md | 95 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.claude/agents/planner.md | 68 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.claude/agents/retro-facilitator.md | 85 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.claude/agents/reviewer.md | 96 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.claude/agents/spec-steward.md | 87 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.claude/specrew-hook-launch.ps1 | 31 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.github/agents/squad.agent.md | 234 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.github/copilot-instructions.md | 51 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.gitignore | 30 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.specrew/authority/exhausted-turns.jsonl | 14 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.specrew/authority/turn-senders.jsonl | 9 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.specrew/closed-iterations.yml | 8 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.specrew/config.yml | 3 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.specrew/handoff-evidence.json | 61 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.specrew/review/contracts/findings-result.schema.json | 64 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.specrew/review/contracts/gate-verdict.schema.json | 21 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.specrew/review/contracts/infrastructure-failure.schema.json | 37 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.specrew/review/contracts/mechanical-findings.schema.json | 77 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.specrew/review/contracts/review-request.schema.json | 133 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.specrew/review/contracts/review-thread.schema.json | 37 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.specrew/review/contracts/reviewer-spawn-contract.md | 47 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.specrew/review/contracts/spawn-invocation.schema.json | 31 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.specrew/start-summary.md | 40 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.specrew/team/agents/implementer.md | 88 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.specrew/team/agents/planner.md | 61 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.specrew/team/agents/retro-facilitator.md | 78 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.specrew/team/agents/reviewer.md | 89 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.specrew/team/agents/spec-steward.md | 80 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.specrew/verification-plan.json | 72 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.specrew/verification-plan.templates.md | 48 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.squad/active-features.yml | 6 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.squad/agents/implementer/charter.md | 198 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.squad/agents/implementer/charter.md.specrew-managed | 2 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.squad/agents/implementer/history.md | 9 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.squad/agents/planner/charter.md | 172 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.squad/agents/planner/charter.md.specrew-managed | 2 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.squad/agents/planner/history.md | 9 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.squad/agents/retro-facilitator/charter.md | 132 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.squad/agents/retro-facilitator/charter.md.specrew-managed | 2 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.squad/agents/retro-facilitator/history.md | 9 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.squad/agents/reviewer/charter.md | 199 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.squad/agents/reviewer/charter.md.specrew-managed | 2 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.squad/agents/reviewer/history.md | 9 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.squad/agents/spec-steward/charter.md | 134 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.squad/agents/spec-steward/charter.md.specrew-managed | 2 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.squad/agents/spec-steward/history.md | 9 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.squad/casting/registry.json | 34 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.squad/ceremonies.md | 312 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.squad/config.json | 29 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.squad/decisions.md | 110 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.squad/events/lifecycle-events.jsonl | 8 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.squad/identity/now.md | 20 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/.squad/team.md | 19 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/AGENTS.md | 51 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/CLAUDE.md | 51 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/README.md | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/hail.ps1 | 8 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/closeout.md | 13 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/contracts/hail.md | 3 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/contracts/mechanical-findings.schema.json | 77 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/current-architecture.md | 15 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/data-model.md | 3 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/gates/design-analysis-001.md | 32 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/001/.specrew-iteration-seal.json | 73 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/001/code-map.md | 75 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/001/coverage-evidence.md | 54 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/001/dashboard.md | 63 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/001/dependency-report.md | 48 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/001/design-analysis.md | 85 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/001/drift-log.md | 54 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/001/plan.md | 51 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/001/quality/hardening-gate.md | 50 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/001/quality/mechanical-findings.json | 11 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/001/quality/quality-evidence.md | 17 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/001/retro.md | 54 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/001/review-diagrams.md | 54 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/001/review-signoff-listing.json | 10 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/001/review.md | 52 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/001/reviewer-index.md | 54 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/001/state.md | 33 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/002/code-map.md | 75 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/002/coverage-evidence.md | 54 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/002/dashboard.md | 38 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/002/dependency-report.md | 48 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/002/design-analysis.md | 85 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/002/drift-log.md | 54 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/002/plan.md | 51 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/002/quality/hardening-gate.md | 50 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/002/quality/mechanical-findings.json | 11 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/002/quality/quality-evidence.md | 17 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/002/retro.md | 54 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/002/review-diagrams.md | 54 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/002/review-signoff-listing.json | 10 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/002/review.md | 42 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/002/reviewer-index.md | 54 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/iterations/002/state.md | 33 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/lens-applicability.json | 27 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/plan.md | 45 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/quickstart.md | 4 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/research.md | 3 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/review-diagrams.md | 6 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/spec.md | 49 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/tasks.md | 23 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/workshop/product-domain.md | 3 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/specs/001-hail/workshop/product-domain.yml | 24 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/head/tests/hail.tests.ps1 | 10 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/main/.github/agents/squad.agent.md | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/main/.gitignore | 30 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/main/.specrew/config.yml | 3 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/main/.specrew/verification-plan.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/main/.specrew/verification-plan.templates.md | 48 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/main/.squad/config.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/main/.squad/decisions.md | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/main/.squad/team.md | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/main/README.md | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/origin.json | 11 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.claude/settings.local.json | 48 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/authority/exhausted-turns.jsonl | 15 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/authority/turn-senders.jsonl | 11 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/handoff-evidence.json | 68 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/handover/session-handover.md | 85 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/handover/session-handover.md.old | 84 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/host-history.json | 38 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/last-start-prompt.md | 20 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/last-validator-summary.json | 12 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/review/authority/campaigns/cmp-001-hail-i001/budget-grants/grant-0621e5b20adb0d12b75d.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/review/authority/campaigns/cmp-001-hail-i001/claims/lin-001-hail/00000001-held.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/review/authority/campaigns/cmp-001-hail-i001/claims/lin-001-hail/00000001-released.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/review/authority/campaigns/cmp-001-hail-i001/grants/grant-73b8609400f7b265ce96.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/review/authority/campaigns/cmp-001-hail-i001/reservations/grant-73b8609400f7b265ce96/slot-001/generation-001.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/review/authority/campaigns/cmp-001-hail-i001/runs/run-20261227-195835858-2c1adc96/claimed.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/review/authority/campaigns/cmp-001-hail-i001/runs/run-20261227-195835858-2c1adc96/invoked.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/review/authority/campaigns/cmp-001-hail-i001/runs/run-20261227-195835858-2c1adc96/preflighted.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/review/authority/campaigns/cmp-001-hail-i001/runs/run-20261227-195835858-2c1adc96/recovery.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/review/authority/campaigns/cmp-001-hail-i001/runs/run-20261227-195835858-2c1adc96/report.md | 21 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/review/authority/campaigns/cmp-001-hail-i001/runs/run-20261227-195835858-2c1adc96/requested.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/review/authority/campaigns/cmp-001-hail-i001/runs/run-20261227-195835858-2c1adc96/reserved.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/review/authority/campaigns/cmp-001-hail-i001/runs/run-20261227-195835858-2c1adc96/result.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/review/authority/campaigns/cmp-001-hail-i001/spend/res-f921ef7a4c58ad8bac3f.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/review/signoff-gate/history/20261227T195944Z-02308ebd.json | 30 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/review/signoff-gate/latest.json | 30 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/bootstrap-journal.jsonl | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/co-review-navigator-journal.jsonl | 17 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/conformance-journal.jsonl | 16 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/conformance-sessions/stored-session/last-fire.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/conformance-sessions/stored-session/material-satisfied.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/conformance-sessions/stored-session/turn-baseline.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/conformance-sessions/stored-session/turn-counter.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/conformance-sessions/stored-session/turn-history.jsonl | 16 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/conformance-sessions/stored-session/turn-material.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/conformance-sessions/stored-session/turn-token.lock | 0 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/conformance-sessions/stored-session/workshop-receipt-outcome.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/handover-journal.jsonl | 7 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/hook-bootstrap-orientation-c0306c91-5728-409e-b2f8-802ecaa645db.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/hook-bootstrap-render-c0306c91-5728-409e-b2f8-802ecaa645db-startup.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/hook-health/claude-cli-sessionstart.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/hook-health/claude-cli-stop.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/hook-output-authority.jsonl | 33 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/refocus-channel1.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/refocus-state-c0306c91-5728-409e-b2f8-802ecaa645db.json | 80 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/review-process-kills.jsonl | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/session-marker.json | 8 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/start-written-files.json | 11 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/turn-end/stored-session/presented-crossings.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/turn-end/stored-session/session-start.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/turn-end/stored-session/shown-crossing.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/turn-end/stored-session/turn-1.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/turn-end/stored-session/turn-10.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/turn-end/stored-session/turn-11.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/turn-end/stored-session/turn-12.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/turn-end/stored-session/turn-13.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/turn-end/stored-session/turn-14.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/turn-end/stored-session/turn-2.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/turn-end/stored-session/turn-3.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/turn-end/stored-session/turn-4.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/turn-end/stored-session/turn-5.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/turn-end/stored-session/turn-6.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/turn-end/stored-session/turn-7.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/turn-end/stored-session/turn-8.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/turn-end/stored-session/turn-9.json | 1 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/runtime/workshop-authority.jsonl | 2 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.specrew/start-context.json | 387 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.squad/decisions.md | 119 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.squad/events/lifecycle-events.jsonl | 9 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/.squad/identity/now.md | 18 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/fixtures/beta44/worktree/specs/001-hail/closeout-dashboard.md | 65 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/integration/capacity-grandfather-closed-iterations.tests.ps1 | 4 | 1 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/integration/fixtures/013-validator-hardening/state-noncanonical/missing-baseline-ref.md | 2 | 2 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/integration/hardening-deferral-one-definition.tests.ps1 | 338 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/integration/lifecycle-walk-layer1.tests.ps1 | 376 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/integration/lifecycle-walk-moved-conversation.tests.ps1 | 209 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/integration/lifecycle-walk-older-beta.tests.ps1 | 203 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/integration/lifecycle-walk-stored-times.tests.ps1 | 163 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/integration/non-specrew-session-bypass.tests.ps1 | 3 | 1 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/integration/pr-review-integration.tests.ps1 | 3 | 1 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/integration/retro-gap-deferral.tests.ps1 | 231 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/integration/review-launch-stale-step-record.tests.ps1 | 412 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/integration/review-stop-here-after-major.tests.ps1 | 294 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/integration/scaffold-names-no-person.tests.ps1 | 77 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/integration/signoff-after-typed-deferrals.tests.ps1 | 340 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/integration/signoff-applies-typed-lines.tests.ps1 | 342 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/integration/timestamp-read.tests.ps1 | 13 | 10 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/integration/validate-governance-changed-only.tests.ps1 | 16 | 8 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/integration/validator-hardening-iteration1.ps1 | 35 | 4 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/integration/validator-scope-closed-iterations.tests.ps1 | 475 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/integration/workshop-candidates-name-the-created-feature.tests.ps1 | 193 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/real-host/cases/207/README.md | 152 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/real-host/cases/207/closed-iteration-named-is-history.json | 74 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/real-host/cases/207/hardening-deferral-is-recorded.json | 59 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/real-host/cases/207/hardening-deferral-opens-closeout.json | 95 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/real-host/cases/207/one-major-ends-on-offered-line.json | 68 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/real-host/cases/207/review-override-records-nothing.json | 32 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/real-host/cases/207/signoff-after-deferral-without-commit.json | 149 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/real-host/cases/207/signoff-after-typed-deferral.json | 114 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/real-host/cases/207/signoff-applies-typed-deferrals.json | 152 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/real-host/cases/207/typed-deferral-east-of-utc.json | 42 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/real-host/cases/207/upgrade-from-beta44.json | 431 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/support/f198-registry-durations.json | 50 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/support/lifecycle-walk-stages.ps1 | 856 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/support/lifecycle-walk.ps1 | 511 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/unit/crossing-mirrors.tests.ps1 | 22 | 1 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/unit/init-preflight-optional-gh.tests.ps1 | 152 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/unit/item-deferral-real-order.tests.ps1 | 213 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/unit/overclaim-dirty-check-separator.tests.ps1 | 3 | 1 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/unit/review-end-one-approval.Tests.ps1 | 352 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/unit/review-launch-conversation-file-absent.tests.ps1 | 212 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/unit/review-loop-stops.Tests.ps1 | 22 | 1 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/unit/review-stop-answers-launcher.Tests.ps1 | 5 | 3 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/unit/review-stop-answers.Tests.ps1 | 112 | 2 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/unit/review-verdict-names-status.tests.ps1 | 23 | 3 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/unit/scaffold-writes-once.tests.ps1 | 69 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/unit/state-lines-nothing-writes.tests.ps1 | 136 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/unit/time-parse-outside-readers.tests.ps1 | 234 | 0 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |
| tests/unit/validate-governance.public-readiness.tests.ps1 | 3 | 1 | T001, T002, T011, T012, T019, T026, T027, T028, T029, T030 | Implementer |

## Public-API Delta

### Added

- Get-SpecrewItemDeferralLineForm (.specify/extensions/specrew-speckit/scripts/shared-governance.ps1)
- Get-SpecrewStaleStepRecordIteration (.specify/extensions/specrew-speckit/scripts/shared-governance.ps1)
- Get-SpecrewWorkshopFeatureCandidates (.specify/extensions/specrew-speckit/scripts/specrew-conformance-provider.ps1)
- Get-ClosedIterationUnbackedClaimFacts (.specify/extensions/specrew-speckit/scripts/validate-governance.ps1)
- Get-SpecrewItemDeferralLineForm (extensions/specrew-speckit/scripts/shared-governance.ps1)
- Get-SpecrewStaleStepRecordIteration (extensions/specrew-speckit/scripts/shared-governance.ps1)
- Get-SpecrewWorkshopFeatureCandidates (extensions/specrew-speckit/scripts/specrew-conformance-provider.ps1)
- Get-ClosedIterationUnbackedClaimFacts (extensions/specrew-speckit/scripts/validate-governance.ps1)
- Get-PreFlightDependencyVerdict (scripts/init/preflight.ps1)
- Write-PreFlightDependencyReport (scripts/init/preflight.ps1)
- Get-SpecrewAuthorizationAbsentConversationRow (scripts/internal/bootstrap/HumanAuthorityStore.ps1)
- Add-SpecrewAbsentConversationAcceptance (scripts/internal/bootstrap/HumanAuthorityStore.ps1)
- Get-ReviewCampaignStepRecordOtherIteration (scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1)
- Test-ReviewCampaignAbsentConversationBudgetSource (scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1)
- Get-ReviewCampaignStoredTypedLines (scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1)
- Test-ReviewCampaignFindingDispositionIsTyped (scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1)
- Get-ReviewCampaignTypedClosureLine (scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1)
- Get-ReviewCampaignStopAnswerWaitingLines (scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1)
- Test-ReviewCampaignAskStopAnsweredByLines (scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1)
- Test-ReviewCampaignResultHasGatingFindingOpen (scripts/internal/continuous-co-review/review-signoff-evidence-gate.ps1)
- Invoke-ContinuousCoReviewSignoffTypedLines (scripts/internal/continuous-co-review/signoff-gate-wiring.ps1)
- Get-SpecrewSyncCopySnapshot (scripts/internal/sync-boundary-state.ps1)
- Get-SpecrewSyncCopyWrites (scripts/internal/sync-boundary-state.ps1)
- Get-SpecrewSyncKeptEditSentence (scripts/internal/sync-boundary-state.ps1)
- Restore-SpecrewSyncCopySnapshot (scripts/internal/sync-boundary-state.ps1)
- in (specs/207-show-stopper-fixes/tasks.md)
- Assert-True (tests/integration/hardening-deferral-one-definition.tests.ps1)
- Invoke-FixtureGit (tests/integration/hardening-deferral-one-definition.tests.ps1)
- Save-FixtureCommit (tests/integration/hardening-deferral-one-definition.tests.ps1)
- New-FixtureGateBody (tests/integration/hardening-deferral-one-definition.tests.ps1)
- New-FixtureRow (tests/integration/hardening-deferral-one-definition.tests.ps1)
- New-FixtureProject (tests/integration/hardening-deferral-one-definition.tests.ps1)
- Invoke-FixtureCloseoutStep (tests/integration/hardening-deferral-one-definition.tests.ps1)
- Add-FixtureHostRecord (tests/integration/hardening-deferral-one-definition.tests.ps1)
- Get-FixtureDeferralStore (tests/integration/hardening-deferral-one-definition.tests.ps1)
- Invoke-FixtureTypedLine (tests/integration/hardening-deferral-one-definition.tests.ps1)
- Get-FixtureGateErrors (tests/integration/hardening-deferral-one-definition.tests.ps1)
- Set-FixtureGate (tests/integration/hardening-deferral-one-definition.tests.ps1)
- Assert-True (tests/integration/lifecycle-walk-layer1.tests.ps1)
- Get-Shortened (tests/integration/lifecycle-walk-layer1.tests.ps1)
- Assert-WalkCrossing (tests/integration/lifecycle-walk-layer1.tests.ps1)
- Assert-True (tests/integration/lifecycle-walk-moved-conversation.tests.ps1)
- Get-Shortened (tests/integration/lifecycle-walk-moved-conversation.tests.ps1)
- Get-ApprovalCheck (tests/integration/lifecycle-walk-moved-conversation.tests.ps1)
- Get-AbsentRows (tests/integration/lifecycle-walk-moved-conversation.tests.ps1)
- Assert-Crossing (tests/integration/lifecycle-walk-moved-conversation.tests.ps1)
- Assert-True (tests/integration/lifecycle-walk-older-beta.tests.ps1)
- Assert-True (tests/integration/lifecycle-walk-stored-times.tests.ps1)
- Get-Shortened (tests/integration/lifecycle-walk-stored-times.tests.ps1)
- Read-HealthLines (tests/integration/lifecycle-walk-stored-times.tests.ps1)
- ConvertTo-StoredInstant (tests/integration/lifecycle-walk-stored-times.tests.ps1)
- Assert-True (tests/integration/retro-gap-deferral.tests.ps1)
- New-RetroProject (tests/integration/retro-gap-deferral.tests.ps1)
- Send-RetroTypedLine (tests/integration/retro-gap-deferral.tests.ps1)
- Get-RetroEntries (tests/integration/retro-gap-deferral.tests.ps1)
- Get-RetroSaid (tests/integration/retro-gap-deferral.tests.ps1)
- Get-RetroGapRefusals (tests/integration/retro-gap-deferral.tests.ps1)
- New-RetroLedger (tests/integration/retro-gap-deferral.tests.ps1)
- Assert-True (tests/integration/review-launch-stale-step-record.tests.ps1)
- Invoke-FixtureGit (tests/integration/review-launch-stale-step-record.tests.ps1)
- Get-FixtureHead (tests/integration/review-launch-stale-step-record.tests.ps1)
- Save-FixtureCommit (tests/integration/review-launch-stale-step-record.tests.ps1)
- Read-FixtureContext (tests/integration/review-launch-stale-step-record.tests.ps1)
- New-FixtureDownstreamShape (tests/integration/review-launch-stale-step-record.tests.ps1)
- Copy-FixtureProject (tests/integration/review-launch-stale-step-record.tests.ps1)
- Get-FixtureFileHash (tests/integration/review-launch-stale-step-record.tests.ps1)
- Get-FixtureStatus (tests/integration/review-launch-stale-step-record.tests.ps1)
- Get-FixtureGrants (tests/integration/review-launch-stale-step-record.tests.ps1)
- Invoke-FixtureSync (tests/integration/review-launch-stale-step-record.tests.ps1)
- Get-FixturePathWithoutLintTool (tests/integration/review-launch-stale-step-record.tests.ps1)
- Invoke-FixtureReviewCli (tests/integration/review-launch-stale-step-record.tests.ps1)
- Get-FixtureLaunchAuthority (tests/integration/review-launch-stale-step-record.tests.ps1)
- Get-FixtureStepRecord (tests/integration/review-launch-stale-step-record.tests.ps1)
- Invoke-FixtureRestore (tests/integration/review-launch-stale-step-record.tests.ps1)
- Assert-True (tests/integration/review-stop-here-after-major.tests.ps1)
- Invoke-FixtureGit (tests/integration/review-stop-here-after-major.tests.ps1)
- New-FixtureFinding (tests/integration/review-stop-here-after-major.tests.ps1)
- New-FixtureProject (tests/integration/review-stop-here-after-major.tests.ps1)
- Send-FixtureTypedLine (tests/integration/review-stop-here-after-major.tests.ps1)
- Invoke-FixtureReviewCli (tests/integration/review-stop-here-after-major.tests.ps1)
- Get-FixtureShort (tests/integration/review-stop-here-after-major.tests.ps1)
- Get-FixtureAcceptances (tests/integration/review-stop-here-after-major.tests.ps1)
- Assert-True (tests/integration/scaffold-names-no-person.tests.ps1)
- Invoke-Scaffold (tests/integration/scaffold-names-no-person.tests.ps1)
- Assert-True (tests/integration/signoff-after-typed-deferrals.tests.ps1)
- Invoke-FixtureGit (tests/integration/signoff-after-typed-deferrals.tests.ps1)
- New-FixtureFinding (tests/integration/signoff-after-typed-deferrals.tests.ps1)
- New-FixtureProject (tests/integration/signoff-after-typed-deferrals.tests.ps1)
- Send-FixtureTypedLine (tests/integration/signoff-after-typed-deferrals.tests.ps1)
- Invoke-FixtureReviewCli (tests/integration/signoff-after-typed-deferrals.tests.ps1)
- Get-FixtureShort (tests/integration/signoff-after-typed-deferrals.tests.ps1)
- Add-FixtureRecordsCommit (tests/integration/signoff-after-typed-deferrals.tests.ps1)
- Add-FixtureCodeCommit (tests/integration/signoff-after-typed-deferrals.tests.ps1)
- Send-FixtureDeferral (tests/integration/signoff-after-typed-deferrals.tests.ps1)
- Invoke-FixtureSignoffSync (tests/integration/signoff-after-typed-deferrals.tests.ps1)
- Get-FixtureGateReason (tests/integration/signoff-after-typed-deferrals.tests.ps1)
- Get-FixtureTreeState (tests/integration/signoff-after-typed-deferrals.tests.ps1)
- Get-FixtureOpenCount (tests/integration/signoff-after-typed-deferrals.tests.ps1)
- Get-FixturePacketFile (tests/integration/signoff-after-typed-deferrals.tests.ps1)
- Get-FixtureGateRecord (tests/integration/signoff-after-typed-deferrals.tests.ps1)
- Get-FixtureDigest (tests/integration/signoff-after-typed-deferrals.tests.ps1)
- Assert-True (tests/integration/signoff-applies-typed-lines.tests.ps1)
- Invoke-FixtureGit (tests/integration/signoff-applies-typed-lines.tests.ps1)
- New-FixtureFinding (tests/integration/signoff-applies-typed-lines.tests.ps1)
- New-FixtureProject (tests/integration/signoff-applies-typed-lines.tests.ps1)
- Send-FixtureTypedLine (tests/integration/signoff-applies-typed-lines.tests.ps1)
- Invoke-FixtureReviewCli (tests/integration/signoff-applies-typed-lines.tests.ps1)
- Get-FixtureShort (tests/integration/signoff-applies-typed-lines.tests.ps1)
- Invoke-FixtureSignoffSync (tests/integration/signoff-applies-typed-lines.tests.ps1)
- Get-FixtureGateReason (tests/integration/signoff-applies-typed-lines.tests.ps1)
- Get-FixtureTreeState (tests/integration/signoff-applies-typed-lines.tests.ps1)
- Get-FixtureOpenCount (tests/integration/signoff-applies-typed-lines.tests.ps1)
- Get-FixturePacketFile (tests/integration/signoff-applies-typed-lines.tests.ps1)
- Get-FixtureGateRecord (tests/integration/signoff-applies-typed-lines.tests.ps1)
- Send-FixtureDeferralLine (tests/integration/signoff-applies-typed-lines.tests.ps1)
- Get-FixtureOpenStop (tests/integration/signoff-applies-typed-lines.tests.ps1)
- Get-FixtureStoredLines (tests/integration/signoff-applies-typed-lines.tests.ps1)
- Get-FixtureStampedCount (tests/integration/signoff-applies-typed-lines.tests.ps1)
- Get-FixtureAppliedCount (tests/integration/signoff-applies-typed-lines.tests.ps1)
- Get-FixtureOpenIds (tests/integration/signoff-applies-typed-lines.tests.ps1)
- New-FixtureAskProject (tests/integration/signoff-applies-typed-lines.tests.ps1)
- Get-ConfiguredCapacity (tests/integration/validator-hardening-iteration1.ps1)
- Assert-True (tests/integration/validator-scope-closed-iterations.tests.ps1)
- Set-ContentUtf8 (tests/integration/validator-scope-closed-iterations.tests.ps1)
- Invoke-FixtureGit (tests/integration/validator-scope-closed-iterations.tests.ps1)
- New-SeedFixture (tests/integration/validator-scope-closed-iterations.tests.ps1)
- New-Workspace (tests/integration/validator-scope-closed-iterations.tests.ps1)
- Save-Workspace (tests/integration/validator-scope-closed-iterations.tests.ps1)
- Set-RetroRuleInstance (tests/integration/validator-scope-closed-iterations.tests.ps1)
- Set-HardeningRowsInstance (tests/integration/validator-scope-closed-iterations.tests.ps1)
- Set-ReviewEvidenceInstance (tests/integration/validator-scope-closed-iterations.tests.ps1)
- Set-UnbackedClaimInstance (tests/integration/validator-scope-closed-iterations.tests.ps1)
- Invoke-Validator (tests/integration/validator-scope-closed-iterations.tests.ps1)
- Get-FailureSummary (tests/integration/validator-scope-closed-iterations.tests.ps1)
- Assert-True (tests/integration/workshop-candidates-name-the-created-feature.tests.ps1)
- Get-Offered (tests/integration/workshop-candidates-name-the-created-feature.tests.ps1)
- Resolve-With (tests/integration/workshop-candidates-name-the-created-feature.tests.ps1)
- Get-SpecrewWalkOfferedApproval (tests/support/lifecycle-walk-stages.ps1)
- Get-SpecrewWalkOfferedLine (tests/support/lifecycle-walk-stages.ps1)
- New-SpecrewWalkPacket (tests/support/lifecycle-walk-stages.ps1)
- Get-SpecrewWalkGreetingSpec (tests/support/lifecycle-walk-stages.ps1)
- Get-SpecrewWalkProductRecord (tests/support/lifecycle-walk-stages.ps1)
- Invoke-SpecrewWalkSpecifyStage (tests/support/lifecycle-walk-stages.ps1)
- Invoke-SpecrewWalkBoundary (tests/support/lifecycle-walk-stages.ps1)
- Get-SpecrewWalkToday (tests/support/lifecycle-walk-stages.ps1)
- Get-SpecrewWalkLink (tests/support/lifecycle-walk-stages.ps1)
- Invoke-SpecrewWalkClarifyStage (tests/support/lifecycle-walk-stages.ps1)
- Get-SpecrewWalkDesignAnalysis (tests/support/lifecycle-walk-stages.ps1)
- Get-SpecrewWalkPlanText (tests/support/lifecycle-walk-stages.ps1)
- Invoke-SpecrewWalkAgentCode (tests/support/lifecycle-walk-stages.ps1)
- Invoke-SpecrewWalkPlanStage (tests/support/lifecycle-walk-stages.ps1)
- Invoke-SpecrewWalkTasksStage (tests/support/lifecycle-walk-stages.ps1)
- Get-SpecrewWalkHardeningConcerns (tests/support/lifecycle-walk-stages.ps1)
- Set-SpecrewWalkHardeningRows (tests/support/lifecycle-walk-stages.ps1)
- Invoke-SpecrewWalkGovernance (tests/support/lifecycle-walk-stages.ps1)
- Invoke-SpecrewWalkBeforeImplementStage (tests/support/lifecycle-walk-stages.ps1)
- Invoke-SpecrewWalkBuildStage (tests/support/lifecycle-walk-stages.ps1)
- Get-SpecrewWalkReviewResults (tests/support/lifecycle-walk-stages.ps1)
- Invoke-SpecrewWalkReviewStage (tests/support/lifecycle-walk-stages.ps1)
- Invoke-SpecrewWalkRetroStage (tests/support/lifecycle-walk-stages.ps1)
- Invoke-SpecrewWalkIterationCloseoutStage (tests/support/lifecycle-walk-stages.ps1)
- Invoke-SpecrewWalkFeatureCloseoutStage (tests/support/lifecycle-walk-stages.ps1)
- Get-SpecrewWalkEncoding (tests/support/lifecycle-walk.ps1)
- New-SpecrewWalk (tests/support/lifecycle-walk.ps1)
- Copy-SpecrewWalkStoredProject (tests/support/lifecycle-walk.ps1)
- Install-SpecrewWalkReviewerStandIn (tests/support/lifecycle-walk.ps1)
- Close-SpecrewWalk (tests/support/lifecycle-walk.ps1)
- Add-SpecrewWalkHostRecord (tests/support/lifecycle-walk.ps1)
- Invoke-SpecrewWalkHook (tests/support/lifecycle-walk.ps1)
- Invoke-SpecrewWalkStep (tests/support/lifecycle-walk.ps1)
- Invoke-SpecrewWalkScript (tests/support/lifecycle-walk.ps1)
- Invoke-SpecrewWalkSync (tests/support/lifecycle-walk.ps1)
- Write-SpecrewWalkFile (tests/support/lifecycle-walk.ps1)
- Read-SpecrewWalkFile (tests/support/lifecycle-walk.ps1)
- Invoke-SpecrewWalkCommit (tests/support/lifecycle-walk.ps1)
- Get-SpecrewWalkRecords (tests/support/lifecycle-walk.ps1)
- Start-SpecrewWalkTurn (tests/support/lifecycle-walk.ps1)
- Complete-SpecrewWalkTurn (tests/support/lifecycle-walk.ps1)
- Get-SpecrewWalkBlockReason (tests/support/lifecycle-walk.ps1)
- Assert-True (tests/unit/init-preflight-optional-gh.tests.ps1)
- New-Dep (tests/unit/init-preflight-optional-gh.tests.ps1)
- New-Check (tests/unit/init-preflight-optional-gh.tests.ps1)
- Get-Report (tests/unit/init-preflight-optional-gh.tests.ps1)
- Get-Section (tests/unit/init-preflight-optional-gh.tests.ps1)
- Assert-True (tests/unit/item-deferral-real-order.tests.ps1)
- Add-HostRecord (tests/unit/item-deferral-real-order.tests.ps1)
- New-FixtureProject (tests/unit/item-deferral-real-order.tests.ps1)
- Invoke-Hook (tests/unit/item-deferral-real-order.tests.ps1)
- Get-DeferralStore (tests/unit/item-deferral-real-order.tests.ps1)
- Check (tests/unit/review-launch-conversation-file-absent.tests.ps1)
- New-Root (tests/unit/review-launch-conversation-file-absent.tests.ps1)
- New-TypedRecord (tests/unit/review-launch-conversation-file-absent.tests.ps1)
- New-ApprovalTurn (tests/unit/review-launch-conversation-file-absent.tests.ps1)
- New-Entry (tests/unit/review-launch-conversation-file-absent.tests.ps1)
- Set-Ledger (tests/unit/review-launch-conversation-file-absent.tests.ps1)
- Add-Grant (tests/unit/review-launch-conversation-file-absent.tests.ps1)
- Invoke-WithStderr (tests/unit/review-launch-conversation-file-absent.tests.ps1)
- Resolve-Launch (tests/unit/review-launch-conversation-file-absent.tests.ps1)
- Get-AbsentRows (tests/unit/review-launch-conversation-file-absent.tests.ps1)
- New-Case (tests/unit/review-launch-conversation-file-absent.tests.ps1)
- Assert-True (tests/unit/state-lines-nothing-writes.tests.ps1)
- New-Fixture (tests/unit/state-lines-nothing-writes.tests.ps1)
- Get-StatePath (tests/unit/state-lines-nothing-writes.tests.ps1)
- Invoke-Scaffold (tests/unit/state-lines-nothing-writes.tests.ps1)
- Get-StateIssues (tests/unit/state-lines-nothing-writes.tests.ps1)
- Test-StateHasLine (tests/unit/state-lines-nothing-writes.tests.ps1)
- Assert-True (tests/unit/time-parse-outside-readers.tests.ps1)
- Get-TimeParsePlace (tests/unit/time-parse-outside-readers.tests.ps1)

### Removed

- none

## Module Hotspots

- Threshold: 250 changed lines per file
- docs/release-notes-v0.40.0-beta45.md (330 changed lines)
- scripts/internal/continuous-co-review/review-campaign-orchestrator.ps1 (283 changed lines)
- specs/207-show-stopper-fixes/iterations/002/drift-log.md (3530 changed lines)
- specs/207-show-stopper-fixes/iterations/002/plan.md (359 changed lines)
- specs/207-show-stopper-fixes/spec.md (455 changed lines)
- specs/207-show-stopper-fixes/tasks.md (306 changed lines)
- tests/fixtures/beta44/head/.squad/ceremonies.md (312 changed lines)
- tests/fixtures/beta44/worktree/.specrew/start-context.json (387 changed lines)
- tests/integration/hardening-deferral-one-definition.tests.ps1 (338 changed lines)
- tests/integration/lifecycle-walk-layer1.tests.ps1 (376 changed lines)
- tests/integration/review-launch-stale-step-record.tests.ps1 (412 changed lines)
- tests/integration/review-stop-here-after-major.tests.ps1 (294 changed lines)
- tests/integration/signoff-after-typed-deferrals.tests.ps1 (340 changed lines)
- tests/integration/signoff-applies-typed-lines.tests.ps1 (342 changed lines)
- tests/integration/validator-scope-closed-iterations.tests.ps1 (475 changed lines)
- tests/real-host/cases/207/upgrade-from-beta44.json (431 changed lines)
- tests/support/lifecycle-walk-stages.ps1 (856 changed lines)
- tests/support/lifecycle-walk.ps1 (511 changed lines)
- tests/unit/review-end-one-approval.Tests.ps1 (352 changed lines)
