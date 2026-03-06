#!/usr/bin/env bash
# setup-subprojects.sh - Clone or pull all child project repos.
#
# For multi-project setups where you have a parent orchestrator repo
# with child project repos cloned inside it. Each child has its own
# .git, .claude/CLAUDE.md, and memory/.
#
# Skip this script if you only have a single project.
# Idempotent - safe to re-run.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PARENT_DIR="$(dirname "$SCRIPT_DIR")"

cd "$PARENT_DIR"

# ──────────────────────────────────────────────────────────────
# CONFIGURE: Define your child projects.
#
# Format: ["directory-name"]="git-clone-url"
# HTTPS URLs recommended for compatibility across machines.
# ──────────────────────────────────────────────────────────────
declare -A PROJECTS=(
  # ["child-project-1"]="https://github.com/org/child-project-1.git"
  # ["child-project-2"]="https://github.com/org/child-project-2.git"
)

if [[ ${#PROJECTS[@]} -eq 0 ]]; then
  echo "No child projects configured. Edit this script to add repos."
  exit 0
fi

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

echo ""
echo "All subprojects ready."
