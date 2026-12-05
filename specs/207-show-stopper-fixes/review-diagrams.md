# Review Diagrams: show-stopper fixes

**Feature**: 207-show-stopper-fixes
**Phase**: pre-implementation (planning artifact for reviewer)

## Component Diagram (Iteration 1)

```mermaid
flowchart LR
  subgraph Hooks
    U[update path] -->|writes short form| S[project hook settings]
    S --> L[project launcher] --> D[dispatcher]
    B[(Claude host manifest: bound)] --> H[hook health check]
    B --> T[length test]
    S --> H
  end
  subgraph BoundarySync[boundary sync]
    LS[lint step] -->|batches under 8,000| LT[lint tool]
    LS -->|repaired files| WT[working-tree check]
    WT --> ST[state check]
  end
  subgraph State
    P[task-progress read] -->|reads only| R[(ledger, state.md)]
    W[status change / sync] -->|writes on change| R
  end
```

## Sequence: a Boundary Sync's Lint Step

```mermaid
sequenceDiagram
  participant Crew
  participant Sync as boundary sync
  participant Lint as lint step
  participant Tool as lint tool
  participant WT as working-tree check
  Crew->>Sync: sync (or -PreflightOnly)
  Sync->>Lint: changed Markdown files
  Lint->>Lint: drop managed paths; batch under 8,000 characters
  alt preflight-only
    Lint->>Tool: check pass per batch
  else real sync
    Lint->>Tool: repair pass, then check pass, per batch
  end
  Tool-->>Lint: findings (or: could not start)
  Lint-->>Sync: findings, repaired files, count left alone
  Sync->>WT: uncommitted paths minus repaired-and-clean-before
  WT-->>Crew: refusal listing paths (20, then "and N more"), or pass
```

## Sequence: a Project on the Release Updates

```mermaid
sequenceDiagram
  participant Human
  participant Update as specrew update (next beta)
  participant Settings as project hook settings
  participant Health as hook health check
  Human->>Update: update
  Update->>Settings: replace Specrew's long entries; keep the user's
  Update->>Settings: host setting with the current origin rules
  Human->>Health: hook health
  Health-->>Human: commands under the bound; measured on Claude Code <version>
```
