# Claude Code Multi-Machine Setup Guide

A comprehensive guide to making Claude Code fully portable across multiple machines - keeping your config, memory, skills, hooks, and MCP servers in sync without iCloud, Dropbox, or any cloud sync tool.

**The core principle**: Git repo as single source of truth. Setup scripts regenerate everything else. No cloud sync needed.

---

## Table of Contents

1. [The Problem](#the-problem)
2. [Architecture Overview](#architecture-overview)
3. [What Lives Where](#what-lives-where)
4. [Directory Structure](#directory-structure)
5. [CLAUDE.md - Project Instructions](#claudemd---project-instructions)
6. [MEMORY.md - Auto-Memory](#memorymd---auto-memory)
7. [Topic Files - On-Demand Reference](#topic-files---on-demand-reference)
8. [Skills (Slash Commands)](#skills-slash-commands)
9. [Hooks](#hooks)
10. [MCP Servers](#mcp-servers)
11. [Settings & Permissions](#settings--permissions)
12. [Secrets & Credentials](#secrets--credentials)
13. [Setup Scripts](#setup-scripts)
14. [Switching Machines Mid-Session](#switching-machines-mid-session)
15. [New Machine Checklist](#new-machine-checklist)
16. [Pre-Flight Audit (Before Moving)](#pre-flight-audit-before-moving)
17. [Conversation Logging to BigQuery](#conversation-logging-to-bigquery)
18. [Memory Maintenance Philosophy](#memory-maintenance-philosophy)
19. [Multi-Project Orchestration](#multi-project-orchestration)
20. [Quick Reference Card](#quick-reference-card)

---

## The Problem

Claude Code stores its configuration across several locations under `~/.claude/`. If you work on multiple machines (desktop + laptop, home + office), you'll quickly discover:

- Your CLAUDE.md instructions load fine (they're in the repo), but your memory, skills, and hooks are missing on the other machine
- Syncing `~/.claude/` via iCloud or Dropbox causes conflicts - it contains session state, caches, credentials, lock files, and telemetry that are machine-specific
- Manually keeping two machines in sync is error-prone and tedious
- MCP server registrations contain absolute paths that break on different machines

The solution: **store all portable config in a git repository** and use **idempotent setup scripts** to bootstrap any new machine in minutes.

---

## Architecture Overview

```
┌──────────────────────────────────────────────────────────┐
│                    Your Git Repository                    │
│                                                          │
│  .claude/                                                │
│    CLAUDE.md              <- Project instructions        │
│    settings.json          <- Project-level permissions    │
│    settings.local.json    <- Local overrides (gitignored) │
│    skills/                <- Custom slash commands        │
│      my-skill/SKILL.md                                   │
│                                                          │
│  memory/                                                 │
│    my-project-memory.md   <- Canonical MEMORY.md source  │
│    topic-reference.md     <- On-demand reference files    │
│                                                          │
│  config-backup/                                          │
│    global/                                               │
│      settings.json        <- Backup of ~/.claude/settings│
│                                                          │
│  scripts/                                                │
│    setup-memory.sh        <- Create MEMORY.md symlinks   │
│    setup-mcp.sh           <- Install + register MCP      │
│    setup-subprojects.sh   <- Clone child repos           │
└──────────────────────────────────────────────────────────┘
                          │
                          │ symlinks + setup scripts
                          ▼
┌──────────────────────────────────────────────────────────┐
│                  ~/.claude/ (per-machine)                 │
│                                                          │
│  settings.json            <- Global config (model, hooks)│
│  .credentials.json        <- OAuth tokens (NOT portable) │
│  hooks/                                                  │
│    my-hook.sh             <- Hook scripts                │
│  projects/                                               │
│    {cache-key}/                                          │
│      memory/                                             │
│        MEMORY.md ──symlink──> repo/memory/file.md        │
│        topic.md  ──symlink──> repo/memory/topic.md       │
│  skills/                  <- Global skills (if any)      │
└──────────────────────────────────────────────────────────┘
```

---

## What Lives Where

| Thing | Location | Portable? | How It Syncs |
|---|---|---|---|
| Project instructions | `{repo}/.claude/CLAUDE.md` | Yes | Git (in repo) |
| Project permissions | `{repo}/.claude/settings.json` | Yes | Git (in repo) |
| Auto-memory (MEMORY.md) | `~/.claude/projects/{key}/memory/MEMORY.md` | Via symlink | Symlink -> git repo file |
| Topic reference files | `~/.claude/projects/{key}/memory/*.md` | Via symlink | Symlink -> git repo file |
| Global settings | `~/.claude/settings.json` | Manual copy | Backed up in git, copied to new machine |
| Skills / slash commands | `{repo}/.claude/skills/*/SKILL.md` | Yes | Git (in repo) |
| Global skills | `~/.claude/skills/*/SKILL.md` | Manual copy | Backed up in git, copied to new machine |
| Hooks (scripts) | `~/.claude/hooks/*.sh` | Manual copy | Backed up in git, re-created by setup script |
| MCP server config | `~/.claude.json` (auto-managed) | Regenerated | Setup script runs `claude mcp add` |
| MCP wrapper scripts | `~/.local/bin/*` | Regenerated | Setup script creates them |
| OAuth credentials | `~/.claude/.credentials.json` | No | Re-auth per machine |
| gcloud auth | `~/.config/gcloud/` | No | Re-auth per machine |
| Session data, caches | `~/.claude/cache/`, `telemetry/`, etc. | No | Machine-specific, don't sync |

**The rule**: If it's portable, it lives in git. If it's machine-specific, a setup script regenerates it. Nothing requires cloud sync.

---

## Directory Structure

### In Your Git Repo

```
your-project/
├── .claude/
│   ├── CLAUDE.md                    # Project instructions (loaded every conversation)
│   ├── settings.json                # Project-level permission overrides
│   ├── settings.local.json          # Local-only overrides (add to .gitignore)
│   └── skills/                      # Project-scoped skills (slash commands)
│       ├── deploy/
│       │   └── SKILL.md
│       ├── review/
│       │   └── SKILL.md
│       └── test-runner/
│           └── SKILL.md
├── memory/                          # Canonical memory files
│   ├── my-project-memory.md         # Main MEMORY.md content
│   ├── api-reference.md             # Topic file (loaded on-demand)
│   └── conventions.md               # Topic file (loaded on-demand)
├── config-backup/
│   └── global/
│       └── settings.json            # Backup of ~/.claude/settings.json
└── scripts/
    ├── setup-memory.sh              # Create symlinks
    ├── setup-mcp.sh                 # Install + register MCP servers
    └── setup-subprojects.sh         # Clone child repos (multi-project setups)
```

### Under ~/.claude/ (Auto-Managed)

```
~/.claude/
├── settings.json              # Global config: model, permissions, hooks, plugins
├── .credentials.json          # OAuth tokens (machine-specific, never commit)
├── hooks/                     # Hook scripts
│   ├── my-hook.sh
│   └── .offsets/              # Hook state (machine-specific)
├── projects/                  # Auto-memory cache (one dir per project path)
│   └── -Users-you-Code-project/
│       └── memory/
│           ├── MEMORY.md -> /Users/you/Code/project/memory/project-memory.md
│           └── api-ref.md -> /Users/you/Code/project/memory/api-reference.md
├── skills/                    # Global skills (available in all projects)
├── cache/                     # Message cache (machine-specific)
├── telemetry/                 # Usage data (machine-specific)
└── todos/                     # Todo state (machine-specific)
```

---

## CLAUDE.md - Project Instructions

**What it is**: Instructions loaded into every Claude Code conversation when you're in that project directory. This is your persistent system prompt.

**Where it lives**: `{repo}/.claude/CLAUDE.md` - checked into git, moves with the repo.

**Nothing to configure for portability** - it just works. `git clone` on a new machine and CLAUDE.md is already there.

### What to put in CLAUDE.md

- Project architecture overview
- Key patterns and conventions
- File locations and what they contain
- How to build, test, and deploy
- Guardrails and constraints
- Links to reference docs (these don't get loaded automatically - they're read on-demand)

### What NOT to put in CLAUDE.md

- Secrets, API keys, credentials
- Machine-specific paths
- Frequently-changing information (put that in MEMORY.md topic files)

---

## MEMORY.md - Auto-Memory

**What it is**: A persistent scratchpad that Claude reads and writes across conversations. Loaded into context at the start of every conversation.

**The portability problem**: Claude Code stores auto-memory at `~/.claude/projects/{cache-key}/memory/MEMORY.md`. This path is:
1. Derived from the absolute path of your repo (so it differs between machines)
2. Under `~/.claude/` (which you shouldn't sync)
3. A plain file by default (not git-tracked)

**The solution**: Store the canonical file in your git repo and **symlink** the Claude path to it.

### How the symlink works

```
~/.claude/projects/-Users-you-Code-project/memory/MEMORY.md
    │
    └── symlink ──> /Users/you/Code/project/memory/project-memory.md
                                                    │
                                                    └── git-tracked file
```

Claude Code reads/writes to the symlink path. The actual file lives in your repo. When you `git push` from one machine and `git pull` on another, the memory content syncs.

### Cache key derivation

Claude Code converts your repo's absolute path into a cache key by replacing `/` with `-` and prepending `-`:

```
/Users/you/Code/project  ->  -Users-you-Code-project
/home/you/dev/my-app     ->  -home-you-dev-my-app
```

### Setup script: setup-memory.sh

This script creates the symlinks. It's idempotent (safe to re-run).

```bash
#!/usr/bin/env bash
# setup-memory.sh - Symlink Claude Code auto-memory to canonical repo files.
# Run after cloning on any new machine.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CLAUDE_PROJECTS="$HOME/.claude/projects"

# Map: directory -> slug (used in the canonical filename)
# For a single-project setup, you just need one entry:
declare -A PROJECTS=(
  ["."]="my-project"
)

# For multi-project setups with child repos, add them:
# ["child-repo"]="child-repo"

for dir in "${!PROJECTS[@]}"; do
  slug="${PROJECTS[$dir]}"

  if [[ "$dir" == "." ]]; then
    repo_path="$REPO_ROOT"
  else
    repo_path="$REPO_ROOT/$dir"
  fi

  memory_file="$repo_path/memory/${slug}-memory.md"

  if [[ ! -f "$memory_file" ]]; then
    echo "SKIP: $slug - $memory_file does not exist"
    continue
  fi

  # Derive cache key from absolute path
  cache_key="-$(echo "$repo_path" | sed 's|^/||; s|/|-|g')"
  cache_dir="$CLAUDE_PROJECTS/$cache_key/memory"
  target="$cache_dir/MEMORY.md"

  mkdir -p "$cache_dir"

  if [[ -L "$target" ]]; then
    current=$(readlink "$target")
    if [[ "$current" == "$memory_file" ]]; then
      echo "  OK: $slug (already linked)"
      continue
    fi
    rm "$target"
    ln -s "$memory_file" "$target"
    echo "  UP: $slug (relinked)"
  elif [[ -f "$target" ]]; then
    # Back up existing plain file before replacing
    mv "$target" "${target}.bak"
    ln -s "$memory_file" "$target"
    echo " NEW: $slug (backed up existing to MEMORY.md.bak)"
  else
    ln -s "$memory_file" "$target"
    echo " NEW: $slug"
  fi
done

echo "Done. Symlinks in: $CLAUDE_PROJECTS"
```

### Topic file symlinks

You can also symlink additional reference files into the auto-memory directory. Claude won't auto-load these (only MEMORY.md is auto-loaded), but having them symlinked means Claude can read them when you mention a relevant topic, and they stay git-tracked.

Add this to the end of your setup-memory.sh:

```bash
# Topic file symlinks
PARENT_CACHE_KEY="-$(echo "$REPO_ROOT" | sed 's|^/||; s|/|-|g')"
PARENT_AUTOMEM="$CLAUDE_PROJECTS/$PARENT_CACHE_KEY/memory"

TOPIC_FILES=(
  "api-reference.md"
  "conventions.md"
  # Add your topic files here
)

for tf in "${TOPIC_FILES[@]}"; do
  source="$REPO_ROOT/memory/$tf"
  target="$PARENT_AUTOMEM/$tf"

  [[ ! -f "$source" ]] && continue

  if [[ -L "$target" ]]; then
    [[ "$(readlink "$target")" == "$source" ]] && continue
    rm "$target"
  elif [[ -f "$target" ]]; then
    rm "$target"
  fi

  ln -s "$source" "$target"
  echo " NEW: $tf"
done

# Warn about plain (non-portable) files
for f in "$PARENT_AUTOMEM"/*; do
  [[ -e "$f" ]] || continue
  name=$(basename "$f")
  if [[ ! -L "$f" ]] && [[ "$name" != ".DS_Store" ]]; then
    echo "WARN: $name is a plain file in auto-memory (not portable!)"
  fi
done
```

---

## Topic Files - On-Demand Reference

Topic files are reference documents that live in your repo's `memory/` directory. They're NOT loaded into every conversation (that would waste context). Instead, you put a one-line pointer in MEMORY.md, and Claude reads the full file when relevant.

### Example MEMORY.md with pointers

```markdown
# Memory - My Project

## Architecture
- Runtime: Python 3.12 + FastAPI on Cloud Run
- Database: Firestore

## API Access
- Full API patterns, auth details: `memory/api-reference.md`

## Deployment
- Deploy process and gotchas: `memory/deploy-conventions.md`
```

When you mention "deploy" or "API", Claude sees the pointer and reads the full reference file. You get detailed context when needed without burning tokens on every conversation.

### When to use inline vs. topic files

**Inline in MEMORY.md** (loaded every conversation):
- Identity and preferences - used in every interaction
- Critical guardrails that prevent mistakes
- One-line pointers to topic files

**In topic files** (read on-demand):
- Full credential inventories and API patterns
- Deployment procedures and gotchas
- Service-specific conventions and lessons learned
- Anything only relevant when actively working in that domain

**The test**: "Will this prevent a mistake or save a tool call in more than 50% of conversations?" If yes, it goes in MEMORY.md. If no, it goes in a topic file.

---

## Skills (Slash Commands)

Skills are reusable prompts triggered by `/skill-name` in Claude Code. Each skill is a directory containing a `SKILL.md` file with instructions.

### Project-scoped skills (recommended for portability)

Store in `{repo}/.claude/skills/`:

```
.claude/skills/
  deploy/
    SKILL.md
  review/
    SKILL.md
```

These travel with your repo via git. Available in any project that has them.

### Global skills

Store in `~/.claude/skills/`:

```
~/.claude/skills/
  prd/
    SKILL.md
  general-review/
    SKILL.md
```

These are available in ALL projects but are NOT git-tracked by default. To make them portable:

1. Store the canonical copies in your git repo (e.g., `config-backup/skills/`)
2. Copy them to `~/.claude/skills/` on new machines (or add to your setup script)

### SKILL.md format

```markdown
---
name: deploy
description: "Deploy the application to production. Triggers on: deploy, ship it, push to prod"
---

# Deploy

Instructions for the deployment process...

## Steps
1. Run tests
2. Build
3. Deploy
4. Verify
```

The `description` field controls when Claude suggests using the skill. Include trigger phrases.

---

## Hooks

Hooks are shell scripts that run at specific points in the Claude Code lifecycle. Configured in `~/.claude/settings.json`.

### Hook types

| Event | When it fires |
|---|---|
| `UserPromptSubmit` | Before Claude processes your message |
| `Stop` | After Claude finishes its turn |
| `PreToolUse` | Before a tool executes |
| `PostToolUse` | After a tool executes |

### Portability approach

1. Store hook scripts in your git repo (e.g., `scripts/hooks/` or `config-backup/hooks/`)
2. On new machines, copy to `~/.claude/hooks/` or reference the repo path directly
3. Configure in `~/.claude/settings.json` (the hooks section)

### Example: Auto-commit hook

This hook automatically commits all file changes after every Claude turn:

**In `~/.claude/settings.json`:**
```json
{
  "hooks": {
    "Stop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "cd \"$CLAUDE_PROJECT_DIR\" && git add -A && git diff-index --quiet HEAD || git commit -m \"wip\" 2>/dev/null || true"
          }
        ]
      }
    ]
  }
}
```

This is a safety net - every change Claude makes gets committed locally (no push). You can always `git log` to see what changed or `git revert` to undo.

### Example: BigQuery conversation logger

Log every conversation to BigQuery for long-term recall and analysis.

**Hook config in `~/.claude/settings.json`:**
```json
{
  "hooks": {
    "UserPromptSubmit": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "~/.claude/hooks/bq-log-prompt.sh"
          }
        ]
      }
    ],
    "Stop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "~/.claude/hooks/bq-log-response.sh"
          }
        ]
      }
    ]
  }
}
```

**Prompt logger (`~/.claude/hooks/bq-log-prompt.sh`):**
```bash
#!/usr/bin/env bash
# Logs user prompts to BigQuery on every UserPromptSubmit event.
# Reads JSON from stdin: { session_id, user_prompt, cwd }

set -euo pipefail

INPUT=$(cat)
SESSION_ID=$(echo "$INPUT" | python3 -c "import sys,json; print(json.load(sys.stdin).get('session_id',''))" 2>/dev/null)
PROMPT=$(echo "$INPUT" | python3 -c "import sys,json; print(json.load(sys.stdin).get('user_prompt',''))" 2>/dev/null)

[[ -z "$PROMPT" ]] && exit 0

# Detect client (VS Code vs Terminal)
if [[ -n "${VSCODE_PID:-}" ]]; then
  CLIENT="vscode"
elif [[ "${TERM_PROGRAM:-}" == "Apple_Terminal" || "${TERM_PROGRAM:-}" == "iTerm.app" ]]; then
  CLIENT="terminal"
else
  CLIENT="unknown"
fi

TIMESTAMP=$(date -u +"%Y-%m-%dT%H:%M:%S")

# Escape for JSON
ESCAPED=$(python3 -c "import json,sys; print(json.dumps(sys.stdin.read()))" <<< "$PROMPT")

echo "{\"session_id\":\"$SESSION_ID\",\"timestamp\":\"$TIMESTAMP\",\"role\":\"user\",\"content\":$ESCAPED,\"client\":\"$CLIENT\"}" | \
  bq insert --project_id=YOUR_GCP_PROJECT YOUR_DATASET.messages 2>/dev/null || true
```

**Response logger (`~/.claude/hooks/bq-log-response.sh`):**
```bash
#!/usr/bin/env bash
# Logs assistant responses to BigQuery on every Stop event.
# Reads the transcript JSONL file and tracks offsets for incremental logging.

set -euo pipefail

INPUT=$(cat)
SESSION_ID=$(echo "$INPUT" | python3 -c "import sys,json; print(json.load(sys.stdin).get('session_id',''))" 2>/dev/null)
TRANSCRIPT=$(echo "$INPUT" | python3 -c "import sys,json; print(json.load(sys.stdin).get('transcript_path',''))" 2>/dev/null)

[[ -z "$TRANSCRIPT" || ! -f "$TRANSCRIPT" ]] && exit 0

# Track offset per session (incremental logging)
OFFSET_DIR="$HOME/.claude/hooks/.offsets"
mkdir -p "$OFFSET_DIR"
OFFSET_FILE="$OFFSET_DIR/$SESSION_ID"

if [[ -f "$OFFSET_FILE" ]]; then
  OFFSET=$(cat "$OFFSET_FILE")
else
  OFFSET=0
fi

TOTAL_LINES=$(wc -l < "$TRANSCRIPT")
[[ "$TOTAL_LINES" -le "$OFFSET" ]] && exit 0

# Detect client
if [[ -n "${VSCODE_PID:-}" ]]; then
  CLIENT="vscode"
elif [[ "${TERM_PROGRAM:-}" == "Apple_Terminal" || "${TERM_PROGRAM:-}" == "iTerm.app" ]]; then
  CLIENT="terminal"
else
  CLIENT="unknown"
fi

# Process new lines since last offset
tail -n +"$((OFFSET + 1))" "$TRANSCRIPT" | while IFS= read -r line; do
  ROLE=$(echo "$line" | python3 -c "import sys,json; print(json.load(sys.stdin).get('role',''))" 2>/dev/null || true)
  [[ -z "$ROLE" ]] && continue

  CONTENT=$(echo "$line" | python3 -c "
import sys,json
msg = json.load(sys.stdin)
parts = []
for block in msg.get('message',{}).get('content',[]):
    if isinstance(block, str):
        parts.append(block)
    elif isinstance(block, dict) and block.get('type') == 'text':
        parts.append(block.get('text',''))
print(json.dumps(' '.join(parts)))
" 2>/dev/null || echo '""')

  TIMESTAMP=$(date -u +"%Y-%m-%dT%H:%M:%S")

  echo "{\"session_id\":\"$SESSION_ID\",\"timestamp\":\"$TIMESTAMP\",\"role\":\"$ROLE\",\"content\":$CONTENT,\"client\":\"$CLIENT\"}" | \
    bq insert --project_id=YOUR_GCP_PROJECT YOUR_DATASET.messages 2>/dev/null || true
done

echo "$TOTAL_LINES" > "$OFFSET_FILE"
```

**BigQuery table schema:**
```sql
CREATE TABLE your_dataset.messages (
  session_id STRING,
  timestamp TIMESTAMP,
  role STRING,          -- 'user', 'assistant', 'system'
  content STRING,       -- Full message text
  client STRING         -- 'vscode', 'terminal', or null
);
```

This creates a searchable archive of every conversation. You can query it later to find past discussions:

```sql
-- Find conversations about a topic
SELECT session_id, timestamp, SUBSTR(content, 1, 200)
FROM your_dataset.messages
WHERE LOWER(content) LIKE '%deployment%'
ORDER BY timestamp DESC LIMIT 50;
```

---

## MCP Servers

MCP (Model Context Protocol) servers give Claude access to external tools and APIs. The registration lives in `~/.claude.json`, which is machine-specific.

### Why NOT to sync MCP config directly

- `~/.claude.json` contains session state, OAuth tokens, and feature flags alongside MCP registrations
- MCP servers may reference absolute paths (`/Users/you/...`) that differ between machines
- OAuth tokens are machine-specific and will fail on another machine

### The portable approach

Use a setup script that registers all MCP servers via `claude mcp add`. This:
1. Uses `$HOME` for all paths (works regardless of username)
2. Pulls secrets from a secret manager at runtime (not stored in config)
3. Is idempotent (safe to re-run)

### Example: setup-mcp.sh

```bash
#!/usr/bin/env bash
# Install and register all MCP servers. Idempotent.
set -euo pipefail

BIN_DIR="$HOME/.local/bin"
mkdir -p "$BIN_DIR"

# ─── 1. Check prerequisites ───
echo "=== Checking prerequisites ==="
for cmd in node npm npx python3 gcloud claude; do
  command -v "$cmd" &>/dev/null && echo "  OK: $cmd" || { echo "  MISSING: $cmd"; exit 1; }
done

# ─── 2. Install local packages ───
echo ""
echo "=== Installing packages ==="

# Example: install an MCP server via pipx
if ! command -v analytics-mcp &>/dev/null; then
  pipx install analytics-mcp
fi

# Example: install via uv
if ! command -v workspace-mcp &>/dev/null; then
  uv tool install workspace-mcp
fi

# ─── 3. Create wrapper scripts ───
echo ""
echo "=== Creating wrapper scripts ==="

# Generic secret-fetcher wrapper (GCP Secret Manager)
cat > "$BIN_DIR/gsm-env" << 'WRAPPER'
#!/usr/bin/env bash
# Fetch secrets from GCP Secret Manager and export as env vars, then exec a command.
# Usage: gsm-env <project> <VAR=secret-name> [...] -- <command> [args...]
set -euo pipefail

PROJECT="$1"; shift
MAPPINGS=()
while [[ $# -gt 0 && "$1" != "--" ]]; do MAPPINGS+=("$1"); shift; done
[[ "$1" == "--" ]] && shift

for mapping in "${MAPPINGS[@]}"; do
  VAR="${mapping%%=*}"
  SECRET="${mapping#*=}"
  VALUE=$(gcloud secrets versions access latest --secret="$SECRET" --project="$PROJECT" 2>/dev/null) || {
    echo "gsm-env: Failed to fetch secret '$SECRET'" >&2; exit 1
  }
  export "$VAR"="$VALUE"
done

exec "$@"
WRAPPER
chmod +x "$BIN_DIR/gsm-env"

# Workspace MCP wrapper (fetches OAuth creds from GSM)
cat > "$BIN_DIR/mcp-google-workspace" << 'WRAPPER'
#!/usr/bin/env bash
exec "$HOME/.local/bin/gsm-env" YOUR_GCP_PROJECT \
  GOOGLE_OAUTH_CLIENT_ID=google-oauth-client-id \
  GOOGLE_OAUTH_CLIENT_SECRET=google-oauth-client-secret \
  -- "$HOME/.local/bin/workspace-mcp" --tools gmail calendar drive --single-user
WRAPPER
chmod +x "$BIN_DIR/mcp-google-workspace"

# Token refresher for bearer-token MCP servers
cat > "$BIN_DIR/refresh-asana-mcp" << 'WRAPPER'
#!/usr/bin/env bash
set -euo pipefail
TOKEN=$(gcloud secrets versions access latest --secret=asana-service-token --project=YOUR_GCP_PROJECT)
claude mcp remove asana -s user 2>/dev/null || true
claude mcp add asana -s user --transport http \
  --header "Authorization: Bearer $TOKEN" \
  -- https://mcp.asana.com/mcp
WRAPPER
chmod +x "$BIN_DIR/refresh-asana-mcp"

# ─── 4. Register MCP servers ───
echo ""
echo "=== Registering MCP servers ==="

# Zero-install servers (npx handles installation)
claude mcp add google-drive -s user -- npx -y @piotr-agier/google-drive-mcp
claude mcp add youtube -s user -- npx -y yt-mcp
claude mcp add wordpress -s user -- npx -y @anthropic-ai/mcp-connector-wordpress-dotcom
claude mcp add chrome-devtools -s user -- npx chrome-devtools-mcp@latest

# Google Search Console (needs Application Default Credentials)
claude mcp add google-search-console -s user \
  -e GOOGLE_APPLICATION_CREDENTIALS="$HOME/.config/gcloud/application_default_credentials.json" \
  -- npx -y mcp-server-gsc

# Remote HTTP servers (OAuth in browser on first use)
claude mcp add cloudflare-docs -s user --transport http -- https://docs.mcp.cloudflare.com/mcp

# Local servers with wrapper scripts
claude mcp add google-analytics -s user \
  -e GOOGLE_APPLICATION_CREDENTIALS="$HOME/.config/gcloud/application_default_credentials.json" \
  -- "$BIN_DIR/analytics-mcp"

claude mcp add google-workspace -s user \
  -e USER_GOOGLE_EMAIL="you@example.com" \
  -- "$BIN_DIR/mcp-google-workspace"

# Custom cloned repos
MCP_SERVERS_DIR="$HOME/Engineering/mcp-servers"
mkdir -p "$MCP_SERVERS_DIR"

if [[ ! -d "$MCP_SERVERS_DIR/google-docs-mcp" ]]; then
  git clone https://github.com/a-bonus/google-docs-mcp.git "$MCP_SERVERS_DIR/google-docs-mcp"
  (cd "$MCP_SERVERS_DIR/google-docs-mcp" && npm install && npm run build)
fi
claude mcp add google-docs -s user -- node "$MCP_SERVERS_DIR/google-docs-mcp/index.js"

# ─── 5. Refresh token-based servers ───
echo ""
echo "=== Refreshing token servers ==="
"$BIN_DIR/refresh-asana-mcp"

# ─── 6. Verify ───
echo ""
echo "=== Verification ==="
for bin in analytics-mcp workspace-mcp gsm-env mcp-google-workspace; do
  [[ -x "$BIN_DIR/$bin" ]] || command -v "$bin" &>/dev/null && echo "  OK: $bin" || echo "  MISSING: $bin"
done

echo ""
echo "Setup complete. Restart Claude Code to load MCP servers."
echo "First use of google-drive, wordpress, etc. will trigger OAuth in browser."
```

### MCP Server Categories

| Category | Examples | Auth Method | Portability |
|---|---|---|---|
| Zero-install (npx) | google-drive, youtube, wordpress | OAuth (browser) | Fully portable - npx handles install |
| Remote HTTP | Cloudflare, Asana, Ahrefs | Bearer token or OAuth | Token refreshed by wrapper script |
| Local package | analytics-mcp, workspace-mcp | ADC or OAuth via wrapper | Installed by setup script |
| Custom cloned | google-docs-mcp, google-ads | OAuth token file | Cloned + built by setup script |

### Key design decision: `claude mcp add`, not file editing

Never manually edit `~/.claude.json` for MCP config. Always use `claude mcp add` / `claude mcp remove`. This ensures:
- The CLI validates the config
- Paths are resolved correctly
- No JSON formatting errors
- Setup scripts stay idempotent (re-running `claude mcp add` overwrites the existing registration)

---

## Settings & Permissions

### Global settings (~/.claude/settings.json)

This file controls:
- Default model (`model: "opus"`)
- Permission rules (what tools Claude can use without asking)
- Hook configuration
- Plugin registration
- Effort level

**Portability**: This file is NOT in your repo by default. Keep a backup copy in your repo and copy it to new machines.

```bash
# Back up current settings
cp ~/.claude/settings.json your-repo/config-backup/global/settings.json

# Restore on new machine
cp your-repo/config-backup/global/settings.json ~/.claude/settings.json
```

### Project settings ({repo}/.claude/settings.json)

Project-level overrides. Checked into git, fully portable.

```json
{
  "permissions": {
    "acceptEdits": true,
    "respectGitignore": true
  }
}
```

### Permission rules example

```json
{
  "permissions": {
    "allow": [
      "Bash(git add:*)",
      "Bash(git commit:*)",
      "Bash(npm test:*)",
      "Bash(python3:*)",
      "Bash(gcloud:*)",
      "WebSearch",
      "Read(//Users/*/Engineering/**)",
      "mcp__asana__*"
    ]
  }
}
```

These rules let Claude run specific commands without asking for permission each time. The `*` in paths makes them portable across usernames.

---

## Secrets & Credentials

**Never store secrets in git.** Use a secret manager and fetch at runtime.

### Recommended approach: GCP Secret Manager

1. Store all API keys, tokens, and credentials in GCP Secret Manager
2. Create wrapper scripts that fetch secrets and inject them as environment variables
3. MCP servers and hooks use the wrapper scripts

```bash
# The generic pattern: gsm-env wrapper
gsm-env YOUR_PROJECT \
  API_KEY=my-api-key-secret \
  CLIENT_SECRET=my-client-secret \
  -- my-command --flag
```

This fetches the secrets, exports them as env vars, and execs the command. No secrets touch disk.

### Alternatives if you don't use GCP

- **1Password CLI**: `op run -- my-command` (injects secrets from 1Password)
- **AWS Secrets Manager**: `aws secretsmanager get-secret-value`
- **HashiCorp Vault**: `vault kv get`
- **macOS Keychain**: `security find-generic-password`
- **Environment file (less secure)**: `.env` file in `~/.config/` (NOT in repo, add to .gitignore)

### What needs re-authentication on each machine

| Credential | How to re-auth |
|---|---|
| Claude Code OAuth | Automatic on first launch |
| gcloud accounts | `gcloud auth login you@example.com` |
| gcloud ADC | `gcloud auth application-default login --scopes=...` |
| MCP OAuth (Google Drive, WordPress, etc.) | Triggers in browser on first use |
| SSH keys | Copy from old machine or regenerate |

---

## Setup Scripts

Three scripts handle full environment setup. Run in order on a new machine.

### 1. setup-subprojects.sh

Clone or pull all related repositories. Only needed for multi-project setups.

```bash
#!/usr/bin/env bash
set -euo pipefail
PARENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PARENT_DIR"

declare -A PROJECTS=(
  ["child-repo-1"]="https://github.com/org/child-repo-1.git"
  ["child-repo-2"]="https://github.com/org/child-repo-2.git"
)

for dir in "${!PROJECTS[@]}"; do
  url="${PROJECTS[$dir]}"
  if [ -d "$dir/.git" ]; then
    echo ">> Pulling $dir..."
    git -C "$dir" pull --ff-only 2>&1 | sed "s/^/   /"
  else
    echo ">> Cloning $dir..."
    git clone "$url" "$dir" 2>&1 | sed "s/^/   /"
  fi
done

echo "All subprojects ready."
```

### 2. setup-memory.sh

Create symlinks from Claude's auto-memory paths to git-tracked files. (Full script in the [MEMORY.md section](#setup-script-setup-memorysh) above.)

### 3. setup-mcp.sh

Install packages, create wrapper scripts, register MCP servers. (Full script in the [MCP Servers section](#example-setup-mcpsh) above.)

### Running them

```bash
git clone https://github.com/you/your-project.git
cd your-project
./scripts/setup-subprojects.sh   # Clone child repos (if any)
./scripts/setup-memory.sh        # Create MEMORY.md symlinks
./scripts/setup-mcp.sh           # Install + register MCP servers
```

All three are idempotent. Re-run any time to fix a broken state.

---

## Switching Machines Mid-Session

When you want to pick up work on another machine:

### On the current machine

```bash
# Claude's auto-commit hook handles local commits, but push manually:
cd your-project
git push

# If you have child repos with changes:
cd child-repo && git push && cd ..
```

### On the other machine

```bash
cd your-project
git pull

# Child repos:
cd child-repo && git pull && cd ..
```

Memory files, CLAUDE.md changes, skill updates, and code changes all travel with the git commits because they're either in the repo directly or symlinked to repo files.

### What doesn't sync automatically

- Session state (conversations don't transfer between machines)
- Todo lists (machine-local)
- MCP OAuth tokens (already authenticated per-machine)

---

## New Machine Checklist

Full setup from scratch:

```
1. Install prerequisites
   brew install node python pipx uv gh
   brew install --cask google-cloud-sdk
   npm install -g @anthropic-ai/claude-code

2. Authenticate
   gcloud auth login you@example.com
   gcloud auth application-default login --scopes='...'

3. Clone and setup
   git clone https://github.com/you/your-project.git
   cd your-project
   ./scripts/setup-subprojects.sh
   ./scripts/setup-memory.sh
   ./scripts/setup-mcp.sh

4. Restore global settings
   cp config-backup/global/settings.json ~/.claude/settings.json

5. Launch Claude Code
   claude
   (OAuth flows trigger in browser on first MCP server use)

6. Verify
   /machine-move receiving    # If you have the skill
```

---

## Pre-Flight Audit (Before Moving)

Before switching to a new machine, audit for uncommitted or unpushed work:

```bash
# Check all repos for uncommitted/unpushed changes
for dir in . child-repo-1 child-repo-2; do
  if [ -d "$dir/.git" ]; then
    echo "=== $dir ==="
    (cd "$dir" && git fetch --quiet 2>&1)
    (cd "$dir" && git status -s)
    (cd "$dir" && git stash list)
    (cd "$dir" && git log --all --not --remotes --oneline)
  fi
done
```

Also check for plain (non-symlinked) files in auto-memory:

```bash
AUTOMEM=~/.claude/projects/-Users-*-your-project/memory
for f in $AUTOMEM/*; do
  [[ -e "$f" ]] || continue
  if [[ ! -L "$f" ]]; then
    echo "WARNING: $(basename $f) is a plain file (not portable!)"
  fi
done
```

---

## Conversation Logging to BigQuery

Optional but powerful: log every Claude Code conversation to BigQuery for long-term recall.

### Why

- Search past conversations for "how did I solve X last month?"
- Audit trail of all AI-assisted work
- Find old context when starting a new session on a topic you worked on weeks ago
- Analytics on usage patterns

### Architecture

```
Claude Code Session
    │
    ├── UserPromptSubmit hook ──> bq-log-prompt.sh ──> BigQuery
    │                                                    │
    └── Stop hook ──────────────> bq-log-response.sh ──> BigQuery
                                                         │
                                                    ┌────┴────┐
                                                    │ messages │
                                                    │ table    │
                                                    └─────────┘
```

### Setup

1. Create a BigQuery dataset and table (see schema in [Hooks section](#example-bigquery-conversation-logger))
2. Place hook scripts in `~/.claude/hooks/`
3. Add hook config to `~/.claude/settings.json`
4. Ensure `bq` CLI is authenticated (`gcloud auth login`)

### Querying past conversations

```sql
-- Sessions from the last week
SELECT session_id, MIN(timestamp) as start, COUNT(*) as messages
FROM your_dataset.messages
WHERE timestamp >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 7 DAY)
GROUP BY session_id ORDER BY start DESC;

-- Full conversation about a topic
SELECT timestamp, role, SUBSTR(content, 1, 500)
FROM your_dataset.messages
WHERE session_id = 'abc-123'
ORDER BY timestamp ASC;

-- Search all history
SELECT session_id, timestamp, SUBSTR(content, 1, 200)
FROM your_dataset.messages
WHERE LOWER(content) LIKE '%memory portability%'
ORDER BY timestamp DESC LIMIT 20;
```

---

## Memory Maintenance Philosophy

### The hierarchy

```
MEMORY.md (loaded every conversation)
  ~80 lines max. Guardrails + pointers only.
    │
    ├── Topic files (read on-demand)
    │   Full reference data, API patterns, credentials.
    │
    └── Child project memory (loaded in child directory)
        ALL project-specific knowledge.
```

### Rules

1. **MEMORY.md = guardrails + pointers** - Only keep: identity, preferences, critical guardrails, and one-line pointers to topic files. No lookup data.

2. **Topic files = reference data** - Account IDs, API patterns, credential locations, project-specific conventions. Read on-demand when relevant.

3. **Child project memory = project knowledge** - If a project has its own directory with a memory file, ALL project-specific work belongs there.

4. **Auto-memory directory = symlinks only** - Every file must symlink to a git-tracked file. No plain files, no backups, no loose state.

5. **No duplication** - Information exists in exactly one canonical location. MEMORY.md can contain a guardrail summary + pointer, but never a full copy.

6. **Periodic audit** - After sessions that create new topic files, check for plain files in the auto-memory directory that need symlinking.

---

## Multi-Project Orchestration

For setups with multiple related projects (monorepo-style with separate git repos):

### Structure

```
parent-project/              # Orchestrator repo
├── .claude/CLAUDE.md        # Routes work to child projects
├── child-project-1/         # Separate git repo (.gitignored from parent)
│   ├── .claude/CLAUDE.md
│   └── memory/
├── child-project-2/
│   ├── .claude/CLAUDE.md
│   └── memory/
└── scripts/
    └── setup-subprojects.sh # Clones all child repos
```

### Key patterns

- **Git isolation**: Each child has its own `.git`. Parent's `.gitignore` excludes child directories.
- **setup-subprojects.sh**: Clones or pulls all child repos in one command.
- **setup-memory.sh**: Creates MEMORY.md symlinks for ALL projects (parent + children).
- **CLAUDE.md routing**: Parent's CLAUDE.md contains a project registry and instructions to delegate work to the right child project.
- **Sub-agents**: Claude Code can spawn sub-agents that work inside child directories with their own CLAUDE.md context.

---

## Quick Reference Card

### Files that are portable (git-tracked)

```
{repo}/.claude/CLAUDE.md              # Project instructions
{repo}/.claude/settings.json          # Project permissions
{repo}/.claude/skills/*/SKILL.md      # Project skills
{repo}/memory/*.md                    # Memory + topic files
{repo}/scripts/setup-*.sh             # Setup scripts
{repo}/config-backup/                 # Global settings backup
```

### Files that are machine-specific (regenerated)

```
~/.claude/settings.json               # Copy from backup
~/.claude/.credentials.json           # Auto-generated on login
~/.claude.json                        # Regenerated by setup-mcp.sh
~/.claude/hooks/*.sh                  # Copy from backup or repo
~/.local/bin/*                        # Created by setup-mcp.sh
~/.config/gcloud/                     # Re-auth per machine
```

### New machine in 5 minutes

```bash
# Prerequisites
brew install node python pipx uv gh
npm install -g @anthropic-ai/claude-code

# Auth
gcloud auth login you@example.com

# Setup
git clone https://github.com/you/project.git && cd project
./scripts/setup-subprojects.sh    # Child repos
./scripts/setup-memory.sh         # MEMORY.md symlinks
./scripts/setup-mcp.sh            # MCP servers + wrappers
cp config-backup/global/settings.json ~/.claude/settings.json

# Launch
claude
```

### Switching machines

```bash
# Machine A: push
git add -A && git commit -m "wip" && git push

# Machine B: pull
git pull
```

### Pre-flight check

```bash
git status -s                                    # Uncommitted?
git log --all --not --remotes --oneline          # Unpushed?
ls -la ~/.claude/projects/*/memory/              # Loose files?
```

---

## Copy-Paste CLAUDE.md Instructions

If you want Claude Code to help maintain this system, add this to your CLAUDE.md:

```markdown
## Memory Portability

All auto-memory files MUST be symlinks to git-tracked files. Never create plain files in the
auto-memory directory (~/.claude/projects/{key}/memory/).

When creating a new topic file:
1. Create it in the repo: memory/new-topic.md
2. Symlink it: ln -s $(pwd)/memory/new-topic.md ~/.claude/projects/{key}/memory/new-topic.md
3. Git add: git add memory/new-topic.md

When updating MEMORY.md:
- Keep it under 80 lines (it loads into every conversation)
- Use one-line pointers to topic files for detailed reference data
- Never duplicate content that exists in a topic file

Setup scripts for new machines:
- ./scripts/setup-memory.sh   - Create all symlinks
- ./scripts/setup-mcp.sh      - Install and register all MCP servers
- ./scripts/setup-subprojects.sh - Clone all child repos

Before moving to a new machine, run the pre-flight audit to check for uncommitted/unpushed work
and loose (non-symlinked) files in auto-memory.
```

---

*This guide documents a battle-tested approach to Claude Code portability across machines. The system has been running in production across desktop and laptop workflows since February 2026.*
