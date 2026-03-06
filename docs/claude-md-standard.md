# Child Project CLAUDE.md Standard

Convention guide for writing CLAUDE.md files in child projects when using a multi-project orchestrator setup. Keeps each project's instructions focused and avoids duplicating orchestrator-level concerns.

## Principles

- **Project-specific only** - orchestration, session protocols, communication preferences, and generic guardrails live in the parent. Child files contain only what's unique to the project.
- **Lean index** - max 3 lines per topic. Heavy docs go in `docs/`.
- **Canonical name** - the `# Title` line is the project's canonical name. The parent's project registry must match it.
- **Location** - `CLAUDE.md` at the project root (not `.claude/CLAUDE.md`).

## Standard Section Order

Sections appear in this order. Optional sections are skipped if not applicable - don't add empty placeholders.

### 1. `# Project Name`

The canonical project name. Not "CLAUDE.md - Project" - just the project name.

```markdown
# My Project - Brief Description
```

### 2. `## Purpose`

1-3 lines describing what the project does and why it exists.

```markdown
## Purpose

Multi-agent content marketing engine. Automates the full content
marketing flywheel from analysis through publishing and distribution.
```

### 3. `## Tech Stack`

Runtime, framework, language, deployment target. Bullet list, one line each.

```markdown
## Tech Stack

- **Language**: Python 3.12+
- **Framework**: FastAPI with uvicorn
- **Database**: Firestore
- **Deployment**: Cloud Run (us-central1)
```

### 4. `## Commands`

Build, test, dev, deploy commands. The things a developer needs to run the project.

```markdown
## Commands

- `npm run dev` - start dev server
- `npm run build` - production build
- `npm run test` - run test suite
```

### 5. `## Project Structure`

Directory layout showing key files and their purpose. Use a code block.

```markdown
## Project Structure

src/
  agents/          # AI agent implementations
  integrations/    # External service clients
  api/             # FastAPI route handlers
  models/          # Pydantic models
```

### 6. `## Architecture` (optional)

System diagrams, data flow, integration maps. Use when the project has non-obvious design patterns or multi-component architecture.

### 7. `## Key Patterns` (optional)

Important patterns a developer must understand. Use when the project has conventions that aren't obvious from the code (auth flows, sync strategies, caching rules).

### 8. `## Environment Variables`

Required and optional env vars. Group by service if there are many.

### 9. Project-specific sections

Everything unique to this project - integrations, API details, team rosters, deployment config, database notes, testing setup, troubleshooting guides. These vary by project and appear in whatever order makes sense for the project.

### 9a. `## Hardcoded Constants` (recommended for integration-heavy projects)

Document values that will break if external service config changes - API field IDs, batch sizes, sync windows, etc. Makes it obvious what needs updating when services change.

```markdown
## Hardcoded Constants

| Constant | Value | Location | Notes |
|---|---|---|---|
| Category field GID | `1209767730702505` | src/sync.ts | Will break if field is recreated |
| Sync batch size | 100 | src/api.ts | API max per request |
```

### 10. `## Gotchas`

Edge cases, common pitfalls, things that will trip you up. Includes project-specific safety rules (e.g., rate limits, content QA thresholds). Always name this section "Gotchas" - not "Guardrails", "Known Issues", or "Caveats".

### 11. `## Reference Docs` (always last)

Always the final section. Points to session memory files.

```markdown
## Reference Docs

- `memory/{slug}-memory.md` - project-specific context and learnings
- `memory/{slug}-active.md` - current tasks and status
- `memory/{slug}-decisions.md` - append-only decision log
```

## What Does NOT Belong in Child CLAUDE.md

These live in the parent orchestrator and should never be duplicated in child projects:

- Deployment approval rules ("DO NOT DEPLOY WITHOUT PERMISSION")
- Session protocols (read active.md at start, update at end)
- Communication preferences (concise, no emojis, direct)
- Shorthand commands (dcp, etc.)
- Generic guardrails (verify before irreversible, ask for clarification)
- Documentation update rules (when to update which file)

## Mass Update Procedure

When updating CLAUDE.md files across multiple child projects:

1. Update this standard doc if the convention is changing
2. Use the parent orchestrator to spawn sub-agents for each child project
3. Each sub-agent reads the child's CLAUDE.md and applies the changes
4. Parent audits diffs (`git -C {DIRECTORY} diff --stat`) before committing
5. Commit each child repo independently with a descriptive message
6. Push after user approval
