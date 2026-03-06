#!/usr/bin/env bash
# setup-memory.sh - Symlink Claude Code auto-memory to canonical repo files.
#
# Claude Code stores auto-memory at ~/.claude/projects/{cache-key}/memory/MEMORY.md
# where cache-key is derived from your repo's absolute path.
#
# This script creates symlinks from those cache paths to the canonical files
# in your git repo, making memory portable across machines.
#
# Run after cloning on any new machine. Idempotent (safe to re-run).

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CLAUDE_PROJECTS="$HOME/.claude/projects"

# ──────────────────────────────────────────────────────────────
# CONFIGURE: Map directories to memory file slugs.
#
# Format: [directory]="slug"
# - "." means the current (parent) repo
# - The canonical memory file must exist at: memory/{slug}-memory.md
#
# For a single project, you only need one entry:
#   ["."]="my-project"
#
# For multi-project setups with child repos cloned inside this one:
#   ["child-repo-1"]="child-repo-1"
#   ["child-repo-2"]="child-repo-2"
# ──────────────────────────────────────────────────────────────
declare -A PROJECTS=(
  ["."]="my-project"
  # ["child-repo"]="child-repo"
)

# ──────────────────────────────────────────────────────────────
# CONFIGURE: Topic files to symlink into auto-memory.
#
# These are additional reference files in memory/ that you want
# accessible from the auto-memory directory. They won't auto-load
# (only MEMORY.md auto-loads), but Claude can read them on-demand.
# ──────────────────────────────────────────────────────────────
TOPIC_FILES=(
  # "api-reference.md"
  # "conventions.md"
  # "deploy-guide.md"
)

# ──────────────────────────────────────────────────────────────
# Phase 1: MEMORY.md symlinks
# ──────────────────────────────────────────────────────────────
echo "=== MEMORY.md symlinks ==="

created=0
skipped=0
updated=0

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
    skipped=$((skipped + 1))
    continue
  fi

  # Derive cache key: /Users/foo/bar -> -Users-foo-bar
  cache_key="-$(echo "$repo_path" | sed 's|^/||; s|/|-|g')"
  cache_dir="$CLAUDE_PROJECTS/$cache_key/memory"
  target="$cache_dir/MEMORY.md"

  mkdir -p "$cache_dir"

  if [[ -L "$target" ]]; then
    current=$(readlink "$target")
    if [[ "$current" == "$memory_file" ]]; then
      echo "  OK: $slug (already linked)"
      skipped=$((skipped + 1))
      continue
    fi
    rm "$target"
    ln -s "$memory_file" "$target"
    echo "  UP: $slug (relinked -> $memory_file)"
    updated=$((updated + 1))
  elif [[ -f "$target" ]]; then
    mv "$target" "${target}.bak"
    ln -s "$memory_file" "$target"
    echo " NEW: $slug (backed up existing to MEMORY.md.bak)"
    created=$((created + 1))
  else
    ln -s "$memory_file" "$target"
    echo " NEW: $slug"
    created=$((created + 1))
  fi
done

echo ""
echo "Done. Created: $created, Updated: $updated, Skipped: $skipped"

# ──────────────────────────────────────────────────────────────
# Phase 2: Topic file symlinks (parent project only)
# ──────────────────────────────────────────────────────────────

if [[ ${#TOPIC_FILES[@]} -gt 0 ]]; then
  echo ""
  echo "=== Topic file symlinks ==="

  PARENT_CACHE_KEY="-$(echo "$REPO_ROOT" | sed 's|^/||; s|/|-|g')"
  PARENT_AUTOMEM="$CLAUDE_PROJECTS/$PARENT_CACHE_KEY/memory"

  topic_created=0
  topic_skipped=0

  for tf in "${TOPIC_FILES[@]}"; do
    source="$REPO_ROOT/memory/$tf"
    target="$PARENT_AUTOMEM/$tf"

    if [[ ! -f "$source" ]]; then
      echo "SKIP: $tf - source does not exist in memory/"
      topic_skipped=$((topic_skipped + 1))
      continue
    fi

    if [[ -L "$target" ]]; then
      current=$(readlink "$target")
      if [[ "$current" == "$source" ]]; then
        echo "  OK: $tf (already linked)"
        topic_skipped=$((topic_skipped + 1))
        continue
      fi
      rm "$target"
    elif [[ -f "$target" ]]; then
      echo "WARN: $tf is a plain file (not portable). Replacing with symlink."
      rm "$target"
    fi

    ln -s "$source" "$target"
    echo " NEW: $tf -> $source"
    topic_created=$((topic_created + 1))
  done

  echo ""
  echo "Topic files: Created: $topic_created, Skipped: $topic_skipped"
fi

# ──────────────────────────────────────────────────────────────
# Phase 3: Warn about loose (non-symlinked) files
# ──────────────────────────────────────────────────────────────
echo ""
echo "=== Portability check ==="

PARENT_CACHE_KEY="-$(echo "$REPO_ROOT" | sed 's|^/||; s|/|-|g')"
PARENT_AUTOMEM="$CLAUDE_PROJECTS/$PARENT_CACHE_KEY/memory"

loose=0
if [[ -d "$PARENT_AUTOMEM" ]]; then
  for f in "$PARENT_AUTOMEM"/*; do
    [[ -e "$f" ]] || continue
    name=$(basename "$f")
    if [[ ! -L "$f" ]] && [[ "$name" != ".DS_Store" ]]; then
      echo "WARN: $name is a plain file in auto-memory (not portable!)"
      echo "  Fix: mv $f $REPO_ROOT/memory/ && ln -s $REPO_ROOT/memory/$name $f"
      loose=$((loose + 1))
    fi
  done
fi

if [[ $loose -eq 0 ]]; then
  echo "All files are symlinks. Fully portable."
else
  echo ""
  echo "$loose plain file(s) found. Move to repo memory/ and replace with symlinks."
fi

echo ""
echo "Symlinks in: $CLAUDE_PROJECTS"
