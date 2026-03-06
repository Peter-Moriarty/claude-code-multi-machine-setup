#!/usr/bin/env bash
# pre-flight.sh - Audit all repos before switching machines.
#
# Checks for uncommitted changes, unpushed commits, stashes,
# local-only branches, and non-portable (plain) files in auto-memory.
#
# Run this on your current machine before moving to another one.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PARENT_DIR="$(dirname "$SCRIPT_DIR")"
CLAUDE_PROJECTS="$HOME/.claude/projects"

cd "$PARENT_DIR"

# ──────────────────────────────────────────────────────────────
# CONFIGURE: List your child repo directories (space-separated).
# Leave empty if you only have one project.
# ──────────────────────────────────────────────────────────────
CHILD_REPOS=""
# CHILD_REPOS="child-project-1 child-project-2"

# ──────────────────────────────────────────────────────────────
# Phase 1: Git sync audit
# ──────────────────────────────────────────────────────────────
echo "=== Git Sync Audit ==="
echo ""

check_repo() {
  local name="$1"
  local dir="$2"

  if [[ ! -d "$dir/.git" ]]; then
    echo "  $name: MISSING (not cloned)"
    return
  fi

  cd "$dir"
  git fetch --quiet 2>&1 || true

  local uncommitted=$(git status -s | wc -l | tr -d ' ')
  local stashes=$(git stash list | wc -l | tr -d ' ')
  local local_branches=$(git branch -vv | grep -v '\[origin/' | wc -l | tr -d ' ')
  local unpushed=$(git log --all --not --remotes --oneline 2>/dev/null | wc -l | tr -d ' ')

  local status="OK"
  local issues=""

  if [[ "$uncommitted" -gt 0 ]]; then
    status="DIRTY"
    issues="$uncommitted uncommitted"
  fi
  if [[ "$stashes" -gt 0 ]]; then
    status="DIRTY"
    [[ -n "$issues" ]] && issues="$issues, "
    issues="${issues}${stashes} stash(es)"
  fi
  if [[ "$local_branches" -gt 0 ]]; then
    [[ "$status" == "OK" ]] && status="WARN"
    [[ -n "$issues" ]] && issues="$issues, "
    issues="${issues}${local_branches} local branch(es)"
  fi
  if [[ "$unpushed" -gt 0 ]]; then
    status="DIRTY"
    [[ -n "$issues" ]] && issues="$issues, "
    issues="${issues}${unpushed} unpushed"
  fi

  if [[ "$status" == "OK" ]]; then
    echo "  $name: OK (clean, fully pushed)"
  else
    echo "  $name: $status - $issues"
  fi

  cd "$PARENT_DIR"
}

# Check parent
check_repo "$(basename "$PARENT_DIR") (parent)" "$PARENT_DIR"

# Check children
for dir in $CHILD_REPOS; do
  check_repo "$dir" "$PARENT_DIR/$dir"
done

# ──────────────────────────────────────────────────────────────
# Phase 2: Auto-memory portability check
# ──────────────────────────────────────────────────────────────
echo ""
echo "=== Auto-Memory Portability ==="

loose_files=0

for project_dir in "$CLAUDE_PROJECTS"/*/memory; do
  [[ -d "$project_dir" ]] || continue

  for f in "$project_dir"/*; do
    [[ -e "$f" ]] || continue
    name=$(basename "$f")
    [[ "$name" == ".DS_Store" ]] && continue

    if [[ -L "$f" ]]; then
      target=$(readlink "$f")
      if [[ ! -f "$target" ]]; then
        echo "  BROKEN: $name -> $target (dangling symlink)"
        loose_files=$((loose_files + 1))
      fi
    elif [[ -f "$f" ]]; then
      project_key=$(basename "$(dirname "$project_dir")")
      echo "  LOOSE: $name in $project_key (plain file - not portable!)"
      loose_files=$((loose_files + 1))
    fi
  done
done

if [[ $loose_files -eq 0 ]]; then
  echo "  All memory files are symlinks. Fully portable."
else
  echo ""
  echo "  $loose_files non-portable file(s) found."
  echo "  Fix: move to repo memory/ and replace with symlinks."
fi

# ──────────────────────────────────────────────────────────────
# Phase 3: Summary
# ──────────────────────────────────────────────────────────────
echo ""
echo "=== Summary ==="
echo ""
echo "If everything is clean: safe to move to another machine."
echo ""
echo "On the new machine:"
echo "  git clone <repo> && cd <repo>"
echo "  ./scripts/setup-memory.sh"
echo "  ./scripts/setup-mcp.sh"
echo "  cp config-backup/global/settings.json ~/.claude/settings.json"
echo "  claude"
