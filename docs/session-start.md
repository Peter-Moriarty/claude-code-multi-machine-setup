# Session Start Protocol

A pattern for making Claude Code context-aware at the start of every conversation by automatically reading active task files.

## The Pattern

Add this to your CLAUDE.md:

```markdown
## Session Start Protocol

At the start of every conversation, read `memory/{project}-active.md` before responding
to the user's first message. Surface any items due or overdue based on today's date.
If nothing is due, proceed normally - no need to announce "nothing overdue."

This applies to the first substantive interaction, not quick factual questions. If the
user opens with something like "what time is it?" or "convert 500 USD to AUD", answer
that directly. But if the first message involves project work, planning, or is open-ended,
read active.md first.
```

## Why It Matters

Without this, Claude Code starts every session with amnesia - it knows your MEMORY.md (loaded automatically) but has no idea what you were working on yesterday. The session start protocol bridges that gap by reading your active task file before responding.

## Active File Format

Keep `memory/{project}-active.md` as a simple task tracker:

```markdown
# Active Tasks

## In Progress

- [ ] Build user auth module - started 2026-03-05
- [ ] Fix rate limiting bug (#142) - blocked on API team response

## Due Soon

- [ ] Deploy v2.1 - target 2026-03-08
- [ ] Write migration guide - due 2026-03-10

## Recently Completed

- [x] Set up CI pipeline (2026-03-04)
- [x] Database schema migration (2026-03-03)
```

## Multi-Project Extension

For orchestrator setups with multiple child projects, extend the protocol for cross-project awareness:

```markdown
## Child Project Scan (on-demand)

When the session involves cross-project coordination, portfolio-level status, or a broad
update across projects, scan child active files for actionable items:

1. Read `{directory}/memory/{project-name}-active.md` for each relevant project
2. Surface anything in-progress, blocked, or overdue
3. Summarise cross-project status concisely

This is NOT required for every session - only when relevant.
```

## Tips

- **Keep it lean**: The active file should be scannable in seconds. No prose - just tasks with dates and status.
- **Update as you go**: Mark tasks complete during the session, not just at the end.
- **Date everything**: Due dates and start dates make the "overdue" check possible.
- **Separate from decisions**: Use a separate `memory/{project}-decisions.md` for the append-only decision log. Active.md is mutable; decisions.md is append-only.
