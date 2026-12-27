# Velocity Dashboard Snapshot

**Schema**: v1
**Capture Kind**: feature-closeout
**Captured At**: 2026-12-27T20:01:14Z
**Render Mode**: full
**Rendering Mode**: monochrome
**Color Mode**: monochrome
**Historical Notice**: Historical snapshot captured during feature closeout. Re-running the dashboard later produces a new live view and must not overwrite this file.

## Dashboard

```text
AWAITING YOUR VERDICT: crossing 'crossing-e38744f7e6b8e9bb2920992ec6fac48a2af30b8085706f08d1d62d8d889abab7' (iteration-closeout -> feature-closeout) at commit 89e2192fe6cf80816a4d0b517c149422755059a7, Git tree a9e92cd414ffc73fea1ae472e5c8b9e3dff2d9ac, is NOT human-authorized (last authorized: iteration-closeout). Give the explicit verdict 'approved for feature-closeout' to authorize this exact crossing; numeric replies are not authority.

Boundary enforcement: enabled
Last authorized boundary: iteration-closeout
Pending next boundary: feature-closeout
Last enforcement timestamp: 12/27/2026 20:01:04
Total enforcement events: 8

SPECREW VELOCITY DASHBOARD
------------------------------------------------------------------------
Today: 2026-12-27 | Captured: 2026-12-27T20:01:14Z
Repo: project | Branch: 001-hail
Rendering: monochrome-safe fallback
Summary: > F-001 Hail script (Implementation Complete) | Velocity 2 SP/day (1 closed iterations, low)

ACTIVE WORK
Chosen: Feature 001-hail, as requested with --feature.
Feature: > F-001 | Hail script | status Implementation Complete
No active iteration is recorded for the current feature.

VELOCITY
Headline: 2 SP/day | confidence low
Sample basis: Based on 1 closed iteration(s), 2 SP across 1 calendar day(s) (avg 1 day(s)).
Trend: Need at least two closed iterations before the velocity trend can show a stable direction.

RECENT SHIPPED
[x] F-001 · iter-001 ############################   2.0 SP  1 iter 2026-12-27 Hail script

RECENT ITERATIONS (PLAN VS REALITY)
Iter                  Planned Actual Delta Days
feature-001.iter-001       2      2     0    1

FULL HISTORY
feature-001.iter-001     2 SP ################

ROADMAP
Roadmap unavailable yet; add .specrew/roadmap.yml (see docs/roadmap-maintenance.md) to enable this section.

PROJECTION
Active feature remaining: 0 SP | ETA: implementation complete | confidence low
Current phase remaining: n/a | ETA: TBD | confidence low
Roadmap remaining: n/a | ETA: TBD | confidence low

WARNINGS
WARN: Monochrome-safe fallback forced by --no-color / NO_COLOR.
WARN: Velocity uses only 1 closed iteration(s); confidence remains low until 4+ iterations are available.
WARN: No .specrew/roadmap.yml file found. Add one to enable roadmap progress and remaining-effort projection (see docs/roadmap-maintenance.md).
WARN: Feature '001-hail' has no active iteration artifact; showing feature-level context only.

FOOTER
i Monochrome-safe fallback is active. Re-run without --ASCII / --no-color in a UTF-8 + ANSI-capable terminal to see the richer view.
```
