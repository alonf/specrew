# Specrew Start Summary

## Session
- **Mode**: intake-or-resume
- **Project State**: greenfield-new
- **Feature Request**: (none provided)
- **Active Feature Path**: (create or resolve during lifecycle)

## Crew Interaction Profile (current user)
**Crew Interaction Profile (current user):**
_How much you want Specrew to ask, explain, recommend, and auto-decide across four decision areas. Higher settings get concise, expert-level questions (you make the call); lower or `auto` settings get more explanation, recommended defaults, and transparent auto-decisions. These are your collaboration settings — they do not rename Specrew's internal persona lenses._
- Product Strategy: auto (Specrew recommends defaults and explains)
- UX/UI Design: auto (Specrew recommends defaults and explains)
- Software Architecture: auto (Specrew recommends defaults and explains)
- AI Delivery Planning: auto (Specrew recommends defaults and explains)
To update: use `/specrew-user-profile edit` or `/specrew-user-profile reset`

## Launch Contract
- **Approval Mode**: allow-all
- **Launch Mode**: none
- **Host Autopilot** (Copilot --autopilot / Codex --dangerously-bypass-approvals-and-sandbox; Claude has no equivalent): False
- **Operator Note**: gate-respecting mode (default): Specrew stops at every lifecycle approval boundary for human verdict. allow-all controls tool-call approval only; it does not bypass lifecycle boundary approval.

## Human Gates
- Clarify is mandatory for newly generated specs unless a concrete skip rationale is recorded first.
- After spec + clarify, Squad presents the final team and asks for explicit implementation approval.
- Review/closure use a no-gap policy: known gaps are fixed now or explicitly deferred with human approval and recorded in artifacts.
- End-of-run handoff includes a developer-facing implementation briefing.

## Delegated Routing
- **Enabled Agents**: claude, copilot
- **Independent Oversight Active**: True
  - Implementer | requested=copilot | actual=copilot | model=(platform default) | status=honored | fallback=(none)
  - Spec Steward | requested=copilot | actual=claude | model=claude-sonnet-4.5 | status=fell-back | fallback=independent oversight requires a different agent than Implementer
  - Planner | requested=copilot | actual=copilot | model=(platform default) | status=honored | fallback=(none)
  - Reviewer | requested=copilot | actual=claude | model=claude-sonnet-4.5 | status=fell-back | fallback=independent oversight requires a different agent than Implementer
  - Retro Facilitator | requested=copilot | actual=copilot | model=(platform default) | status=honored | fallback=(none)

## Quality Focus
- **Applicable Attributes**: Maintainability & Testability
