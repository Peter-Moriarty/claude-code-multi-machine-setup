## Memory Portability

All auto-memory files MUST be symlinks to git-tracked files. Never create plain files in the
auto-memory directory (~/.claude/projects/{key}/memory/).

When creating a new topic file:
1. Create it in the repo: memory/new-topic.md
2. Symlink it: ln -s $(pwd)/memory/new-topic.md ~/.claude/projects/{key}/memory/new-topic.md
3. Git add: git add memory/new-topic.md
4. Add the filename to the TOPIC_FILES array in scripts/setup-memory.sh

When updating MEMORY.md:
- Keep it under 80 lines (it loads into every conversation and consumes context)
- Use one-line pointers to topic files for detailed reference data
- Never duplicate content that already exists in a topic file or child project memory

Memory hierarchy:
- MEMORY.md = guardrails + pointers (loaded every conversation)
- Topic files in memory/ = reference data (read on-demand when relevant)
- Child project memory/ = project-specific knowledge (loaded in child directory only)

Setup scripts for new machines:
- ./scripts/setup-memory.sh     - Create all MEMORY.md symlinks
- ./scripts/setup-mcp.sh        - Install and register all MCP servers
- ./scripts/setup-subprojects.sh - Clone all child repos (multi-project setups)

Before moving to a new machine:
- ./scripts/pre-flight.sh - Check for uncommitted/unpushed work and loose files
