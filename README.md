# Multi-Machine Setup

> Keep Claude Code fully portable across multiple machines - config, memory, skills, hooks, and MCP servers - without iCloud, Dropbox, or any cloud sync tool.

**Disclaimer**: This guide was born from a question in the [Dynamite Circle](https://www.dynamitecircle.com/) community about syncing Claude Code across machines. The system described here was built iteratively with Claude Code itself (yes, the tool documented its own setup). Some patterns draw from established open-source projects credited below. If you recognise something here that originated from your work and you'd like to be credited, please [open an issue](https://github.com/Peter-Moriarty/claude-code-multi-machine-setup/issues) or reach out.

## What It Does

If you use Claude Code on more than one computer (desktop + laptop, home + office), you've probably hit the problem: your CLAUDE.md loads fine, but your memory, skills, hooks, and MCP servers are missing on the other machine. Syncing `~/.claude/` via iCloud or Dropbox causes conflicts because it's full of machine-specific state.

This workflow solves that with a simple principle: **git repo as single source of truth, setup scripts regenerate everything else.** Three idempotent scripts bootstrap any new machine in minutes.

## Claude Code Features Used

- [x] CLAUDE.md Instructions
- [x] Hooks
- [x] MCP Servers
- [x] Skills (Slash Commands)
- [x] Auto-Memory (MEMORY.md)

## Prerequisites

- `git` (for repo-based config sync)
- `node`, `npm`, `npx` (for MCP server installation)
- `claude` CLI (Claude Code itself)
- Optional: `gcloud` (if using GCP Secret Manager for credentials)
- Optional: `pipx`, `uv` (if using Python-based MCP servers)

## The Problem

Claude Code stores configuration across several locations under `~/.claude/`:

```
~/.claude/
├── settings.json          # Global config (model, permissions, hooks)
├── .credentials.json      # OAuth tokens (machine-specific!)
├── hooks/                 # Hook scripts
├── skills/                # Global skills
├── projects/              # Auto-memory (one dir per project path)
│   └── {cache-key}/
│       └── memory/
│           └── MEMORY.md  # Auto-memory file
├── cache/                 # Message cache (machine-specific!)
├── telemetry/             # Usage data (machine-specific!)
└── session-env/           # Session state (machine-specific!)
```

The catch: only some of this is portable. The rest is machine-specific state that will conflict if synced directly.

## The Solution: What Lives Where

| Thing | Location | Portable? | How It Syncs |
|---|---|---|---|
| Project instructions | `{repo}/.claude/CLAUDE.md` | Yes | Git (in repo) |
| Project permissions | `{repo}/.claude/settings.json` | Yes | Git (in repo) |
| Auto-memory (MEMORY.md) | `~/.claude/projects/{key}/memory/MEMORY.md` | Via symlink | Symlink to git repo file |
| Topic reference files | `~/.claude/projects/{key}/memory/*.md` | Via symlink | Symlink to git repo file |
| Global settings | `~/.claude/settings.json` | Manual copy | Backed up in git, copied to new machine |
| Skills (slash commands) | `{repo}/.claude/skills/*/SKILL.md` | Yes | Git (in repo) |
| Global skills | `~/.claude/skills/*/SKILL.md` | Manual copy | Backed up in git, copied to new machine |
| Hooks (scripts) | `~/.claude/hooks/*.sh` | Manual copy | Stored in git, re-created by setup script |
| MCP server config | `~/.claude.json` (auto-managed) | Regenerated | Setup script runs `claude mcp add` |
| MCP wrapper scripts | `~/.local/bin/*` | Regenerated | Setup script creates them |
| OAuth credentials | `~/.claude/.credentials.json` | No | Re-auth per machine |
| Session data, caches | `~/.claude/cache/`, `telemetry/`, etc. | No | Machine-specific, don't sync |

**The rule**: If it's portable, it lives in git. If it's machine-specific, a setup script regenerates it.

## Installation

### 1. Create the directory structure in your repo

```
your-project/
├── .claude/
│   ├── CLAUDE.md                    # Your project instructions
│   ├── settings.json                # Project-level permissions
│   └── skills/                      # Project-scoped skills
│       ├── machine-move/SKILL.md    # Pre-flight + new machine setup
│       └── codex-review/SKILL.md    # Second-opinion code review
├── memory/                          # Canonical memory files
│   ├── my-project-memory.md         # Main MEMORY.md content
│   └── api-reference.md             # Topic files (loaded on-demand)
├── config-backup/
│   └── global/
│       └── settings.json            # Backup of ~/.claude/settings.json
├── scripts/
│   ├── setup-memory.sh              # Create MEMORY.md symlinks
│   ├── setup-mcp.sh                 # Install + register MCP servers
│   ├── setup-subprojects.sh         # Clone/pull child repos (multi-project)
│   └── pre-flight.sh               # Audit before switching machines
├── hooks/
│   ├── bq-log-prompt.sh            # Log user prompts to BigQuery
│   ├── bq-log-response.sh          # Log assistant responses to BigQuery
│   └── hooks.json                   # Hook config reference
└── docs/
    ├── claude-md-standard.md        # CLAUDE.md template for child projects
    ├── debug-logging.md             # Chat webhook logging convention
    └── session-start.md             # Session start protocol
```

### 2. Copy the setup scripts into your repo

Copy the scripts from the [scripts/](scripts/) directory in this workflow into your project's `scripts/` directory.

### 3. Configure your memory file

Create your canonical memory file at `memory/{project-slug}-memory.md`. Edit `setup-memory.sh` to point to it.

### 4. Configure your MCP servers

Edit `setup-mcp.sh` to register the MCP servers you use. The provided script shows the pattern for:
- Zero-install servers (npx-based)
- Remote HTTP servers
- Local packages with wrapper scripts
- Token-based servers with refresh scripts

### 5. Back up your global settings

```bash
cp ~/.claude/settings.json your-repo/config-backup/global/settings.json
git add config-backup/global/settings.json
```

### 6. Run setup on each machine

```bash
./scripts/setup-memory.sh    # Create MEMORY.md symlinks
./scripts/setup-mcp.sh       # Install + register MCP servers
```

Both scripts are idempotent - safe to re-run any time.

## Usage

### New machine bootstrap

```bash
# Prerequisites (macOS)
brew install node python pipx uv gh
npm install -g @anthropic-ai/claude-code

# Auth (if using GCP for secrets)
gcloud auth login you@example.com

# Clone and setup
git clone https://github.com/you/your-project.git
cd your-project
./scripts/setup-memory.sh
./scripts/setup-mcp.sh
cp config-backup/global/settings.json ~/.claude/settings.json

# Launch - OAuth flows trigger in browser on first MCP server use
claude
```

### Switching machines mid-session

```bash
# Machine A: push
git add -A && git commit -m "wip" && git push

# Machine B: pull
git pull
```

Memory files, CLAUDE.md changes, skill updates, and code changes all travel with the git commits because they're either in the repo directly or symlinked to repo files.

### Pre-flight audit (before switching machines)

```bash
# Check for uncommitted/unpushed changes
git status -s
git log --all --not --remotes --oneline

# Check for non-portable (plain) files in auto-memory
for f in ~/.claude/projects/*/memory/*; do
  [[ -e "$f" ]] || continue
  if [[ ! -L "$f" ]] && [[ "$(basename "$f")" != ".DS_Store" ]]; then
    echo "WARNING: $(basename $f) is a plain file (not portable!)"
  fi
done
```

## How It Works

### MEMORY.md Symlinks

Claude Code stores auto-memory at `~/.claude/projects/{cache-key}/memory/MEMORY.md`. The cache key is derived from your repo's absolute path:

```
/Users/you/Code/project  ->  -Users-you-Code-project
/home/you/dev/my-app     ->  -home-you-dev-my-app
```

The `setup-memory.sh` script creates symlinks from these cache paths to canonical files in your git repo:

```
~/.claude/projects/-Users-you-Code-project/memory/MEMORY.md
    └── symlink -> /Users/you/Code/project/memory/project-memory.md
                                                   └── git-tracked
```

Claude reads/writes to the symlink. The actual file lives in git. Push from one machine, pull on another, and the memory content syncs.

### MCP Server Registration

Never manually edit `~/.claude.json` for MCP config. The setup script uses `claude mcp add` to register each server, which:
- Validates the config
- Resolves paths correctly
- Is idempotent (re-running overwrites the existing registration)

Wrapper scripts in `~/.local/bin/` handle credential injection at runtime, using `$HOME` for all paths so they work regardless of username.

### Secret Management

Secrets should never be stored in git. The recommended patterns:

| Method | How |
|---|---|
| GCP Secret Manager | Wrapper script fetches at runtime via `gcloud secrets` |
| 1Password CLI | `op run -- my-command` injects secrets |
| AWS Secrets Manager | `aws secretsmanager get-secret-value` |
| macOS Keychain | `security find-generic-password` |
| .env file (less secure) | In `~/.config/`, NOT in repo |

The provided `gsm-env` wrapper script demonstrates the GCP pattern: fetch secrets, export as env vars, exec the command. No secrets on disk.

### What Needs Re-Auth on Each Machine

| Credential | How |
|---|---|
| Claude Code OAuth | Automatic on first launch |
| gcloud accounts | `gcloud auth login you@example.com` |
| gcloud ADC | `gcloud auth application-default login --scopes=...` |
| MCP OAuth (Google Drive, WordPress, etc.) | Triggers in browser on first use |
| SSH keys | Copy from old machine or regenerate |

### Memory Maintenance Philosophy

Keep MEMORY.md lean - it loads into every conversation:

1. **MEMORY.md = guardrails + pointers** (~80 lines max). Identity, preferences, critical guardrails, and one-line pointers to topic files.
2. **Topic files = reference data** (in `memory/`). Account IDs, API patterns, detailed conventions. Symlinked into auto-memory, read on-demand.
3. **No duplication.** Information exists in one canonical location. MEMORY.md can pointer to a topic file, but never duplicate its content.
4. **Auto-memory directory = symlinks only.** Every file must symlink to a git-tracked file. Plain files are not portable.

**The test**: "Will this prevent a mistake or save a tool call in more than 50% of conversations?" If yes, it goes in MEMORY.md. If no, it goes in a topic file.

### CLAUDE.md Instructions for Maintenance

Add this to your CLAUDE.md so Claude helps maintain the system:

```markdown
## Memory Portability

All auto-memory files MUST be symlinks to git-tracked files. Never create plain files
in the auto-memory directory (~/.claude/projects/{key}/memory/).

When creating a new topic file:
1. Create it in the repo: memory/new-topic.md
2. Symlink it: ln -s $(pwd)/memory/new-topic.md ~/.claude/projects/{key}/memory/
3. Git add: git add memory/new-topic.md

When updating MEMORY.md:
- Keep it under 80 lines
- Use one-line pointers to topic files for detailed reference data
- Never duplicate content from topic files

Setup scripts for new machines:
- ./scripts/setup-memory.sh   - Create all symlinks
- ./scripts/setup-mcp.sh      - Install and register all MCP servers
```

## Optional: Conversation Logging to BigQuery

You can log every Claude Code conversation to BigQuery for long-term recall and search. This uses two hooks:

- **UserPromptSubmit**: Logs user messages before Claude processes them
- **Stop**: Logs assistant responses after each turn

See the [hooks/](hooks/) directory for the complete hook scripts and BigQuery schema. Once set up, you can search past conversations:

```sql
SELECT session_id, timestamp, SUBSTR(content, 1, 200)
FROM your_dataset.messages
WHERE LOWER(content) LIKE '%deployment%'
ORDER BY timestamp DESC LIMIT 50;
```

## Optional: Multi-Project Orchestration

For setups with multiple related repos (a parent orchestrator with child projects):

```
parent-project/              # Orchestrator repo
├── .claude/CLAUDE.md        # Routes work to child projects
├── child-project-1/         # Separate git repo (.gitignored from parent)
│   ├── .claude/CLAUDE.md
│   └── memory/
├── child-project-2/
└── scripts/
    ├── setup-subprojects.sh # Clones all child repos
    ├── setup-memory.sh      # Symlinks for ALL projects
    └── setup-mcp.sh
```

The `setup-subprojects.sh` script clones or pulls all child repos. The `setup-memory.sh` script creates MEMORY.md symlinks for every project (parent + children). Each child has its own `.git`, `.claude/CLAUDE.md`, and `memory/` directory.

## Quick Reference

### Portable (git-tracked)

```
{repo}/.claude/CLAUDE.md              # Project instructions
{repo}/.claude/settings.json          # Project permissions
{repo}/.claude/skills/*/SKILL.md      # Project skills
{repo}/memory/*.md                    # Memory + topic files
{repo}/scripts/setup-*.sh             # Setup scripts
{repo}/config-backup/                 # Global settings backup
```

### Machine-specific (regenerated)

```
~/.claude/settings.json               # Copy from backup
~/.claude/.credentials.json           # Auto-generated on login
~/.claude.json                        # Regenerated by setup-mcp.sh
~/.claude/hooks/*.sh                  # Copy from backup or repo
~/.local/bin/*                        # Created by setup-mcp.sh
~/.config/gcloud/                     # Re-auth per machine
```

### The 5-Minute Bootstrap

```bash
git clone <repo> && cd <repo>
./scripts/setup-memory.sh         # MEMORY.md symlinks
./scripts/setup-mcp.sh            # MCP servers + wrappers
cp config-backup/global/settings.json ~/.claude/settings.json
claude                             # Launch + OAuth on first MCP use
```

## Skills (Slash Commands)

Reusable skills you can drop into your `.claude/skills/` directory. Each skill is a `SKILL.md` file that Claude Code loads as a slash command.

### [Machine Move](skills/machine-move/SKILL.md)

Pre-flight check before switching machines, or new-machine setup after cloning. Two modes:

- **Sending**: Audits all repos for uncommitted/unpushed work, checks memory symlink portability, verifies credentials and MCP wrappers
- **Receiving**: Runs prerequisites check, setup scripts, and environment verification on the new machine

Usage: `/machine-move` (Claude will ask which mode, or infer from context)

### [Codex Review](skills/codex-review/SKILL.md)

Use OpenAI's Codex CLI as a second-opinion reviewer. Runs Codex headlessly to get independent analysis from a different AI model, then synthesizes findings with Claude's own assessment. Five modes:

- **Code**: Review diffs, files, or branches
- **Decision**: Stress-test an architectural or business decision
- **Plan**: Critique an implementation plan before building
- **Build**: Post-implementation audit
- **Codebase**: General health check or targeted area review

Requires: [Codex CLI](https://github.com/openai/codex) (`npm install -g @openai/codex`)

Usage: `/codex-review code src/api/handler.py`

## Docs (Reference Guides)

Conventions and protocols you can adapt for your own setup.

### [CLAUDE.md Standard](docs/claude-md-standard.md)

Template and convention guide for writing CLAUDE.md files in multi-project setups. Defines the standard section order, what belongs in child vs parent instructions, and how to run mass updates across projects.

### [Debug Logging](docs/debug-logging.md)

Centralised debug logging convention using chat webhooks (Google Chat, Slack, Discord). One-line summaries posted from sync jobs, crons, and automated processes. Includes ready-to-use snippets in Bash, PHP, JavaScript, Python, and Google Apps Script.

### [Session Start Protocol](docs/session-start.md)

Pattern for making Claude Code context-aware at the start of every conversation. Reads active task files before responding so Claude knows what you were working on last session. Includes the multi-project extension for orchestrator setups.

## Acknowledgements

This project wouldn't exist without the community and prior art that informed it:

**Community**
- [Taylor Pearson](https://taylorpearson.me/) and [Gael Breton](https://www.authorityhacker.com/) - conversations about their Claude Code projects and strategies in the [Dynamite Circle](https://www.dynamitecircle.com/) community were instrumental to the formation of this system

**Prior Art**
- [Trail of Bits - claude-code-config](https://github.com/trailofbits/claude-code-config) - pioneered the audit logging hook pattern for Claude Code
- [disler - claude-code-hooks-mastery](https://github.com/disler/claude-code-hooks-mastery) - comprehensive documentation of all Claude Code hook events
- [Berglas](https://github.com/GoogleCloudPlatform/berglas) (Google Cloud) and [Chamber](https://github.com/segmentio/chamber) (Segment) - the "fetch secrets from a secret manager and exec" wrapper pattern that inspired `gsm-env`
- [Anthropic's Claude Code docs](https://docs.anthropic.com/en/docs/claude-code) - the official documentation for hooks, auto-memory, MCP configuration, and CLAUDE.md

**Tools**
- Built with [Claude Code](https://claude.ai/claude-code) (Opus) - the system that documented its own setup

## Author

Peter Moriarty - [itgenius.com](https://www.itgenius.com)

## License

MIT
