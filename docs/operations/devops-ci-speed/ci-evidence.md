# devops/ci-speed: CI evidence

## First push: a0bc167e7 (the sharded census, its partition suite and the risk plan)

| Workflow | Run | Trigger | Result |
| --- | --- | --- | --- |
| Specrew CI | 49419667865 | push | success: Lint, Self-leak firewall, Publish suite, Windows .cmd-shim suites, Deterministic gate, Contract lane |
| Test | 49419667878 | push | success |
| Cross-Platform Validation | 49419805780 | workflow_dispatch | success |

**Cross-Platform was dispatched, not pushed.** Its push filter names `main`, `feature/**` and the
numbered feature branches only, so a `devops/**` branch never runs it on push (a finding of the 202
DRIFT-018 class, recorded in `risk-rollback-plan.md`). The dispatch was this commit's first run of the
workflow, not a rerun.

### The expected Lint red that did not happen

Before the push, the governance step run locally with the wide scope (`origin/main`, the fallback a new
branch's first push takes) gave one failure, on a 207 record outside this item's scope:

```text
FAIL specs/207-show-stopper-fixes/iterations/001
  - plan.md status 'executing' is stale: review.md exists, so the iteration must be in reviewing, retro, or complete
```

On GitHub the same scope passed. The step resolved its base to `origin/main`, validated the same
iteration, and gave `PASS` with one warning: `.specrew/start-context.json` is absent there (it is not
committed), so whether the review-signoff approval is still pending cannot be read. The local red was a
local-context artefact: the check fails only when a local start context names a different feature from
the one being validated, and this worktree's session start wrote such a context. The 207 crew traced it;
it is product finding E110 for feature 207.

From here on, local governance runs in this worktree set `SPECREW_SCOPE_BASE_REF` to the branch's own
base, and a local result is read knowing this worktree's start context can change it.

Scoped to this branch's own commits (base 667ab10bc), the local governance step gave 5 files, 0
iterations, exit 0.

## Dry run of the sharded release gate

publish-module.yml, `workflow_dispatch` with `release_mode` dry-run, on `devops/ci-speed` at a0bc167e7:
run 49425946918. The results, per-shard wall times and slowest files are in `dry-run-evidence.md`.
