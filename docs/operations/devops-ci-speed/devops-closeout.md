# devops/ci-speed: closeout

**Status: OPEN.** Prepared on 17 December. It is not closed: the merge and the maintainer's word are missing.

## What was applied

Commit 0e49d7e7c, with records after it. Nothing is on `main` yet.

| Change | Where |
| --- | --- |
| The release census runs in four shards, longest files first | `release-census.yml`, the sweep |
| The census and the nightly check use one definition | `release-census.yml`, `specrew-nightly-census.yml` |
| A failed night opens one issue | `nightly-census-issue.ps1` |
| Ubuntu and Docker downloads are tried at most three times | `retry-download.sh`, three workflows |
| The F-198 registry starts its longest suites first | `tests/f198-regression-suite.ps1` |
| Cross-Platform Validation also runs on `devops/**`, `docs/**` and `fix/**` | `cross-platform-validation.yml` |

## Evidence

| Required | Record | State |
| --- | --- | --- |
| Risk and rollback plan | `risk-rollback-plan.md` | done |
| Dry-run evidence | `dry-run-evidence.md` | done: dry runs 10, 11 and 12 green |
| CI evidence | `ci-evidence.md` | done for 0e49d7e7c; open for the merged commit |
| Operational retro | `operational-retro.md` | done |
| Closeout | this file | open |

## Rollback

- **The start order only:** add `-StartOrder Path` in `release-census.yml`. The suite tests this switch.
- **The nightly check only:** disable it on its page in "Actions".
- **One change:** see its part of `risk-rollback-plan.md`. The reverts there are not tested; test one before use.

## Before it closes

- [ ] The maintainer decides when the branch goes into 207.
- [ ] The trial merge is repeated on that day's heads. On 17 December it had no conflict.
- [ ] The merged commit is green in the three workflows and in its own dry run, before any tag.
- [ ] The maintainer decides about the items in `leftovers.md`.
- [ ] The maintainer gives the word to close.

## Open after it closes

- The nightly's first night, once its file is on `main`: the checklist is in `docs/operations/nightly-census.md`.
- The follow-ups in `operational-retro.md`.
