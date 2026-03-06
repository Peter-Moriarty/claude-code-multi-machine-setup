#!/usr/bin/env bash
# bq-log-prompt.sh - Log user prompts to BigQuery.
#
# Claude Code hook: UserPromptSubmit
# Reads JSON from stdin: { session_id, user_prompt, cwd }
# Inserts a row into BigQuery with the user's message.
#
# CONFIGURE: Set YOUR_GCP_PROJECT and YOUR_DATASET below.
#
# Hook config for ~/.claude/settings.json:
# {
#   "hooks": {
#     "UserPromptSubmit": [{
#       "hooks": [{
#         "type": "command",
#         "command": "~/.claude/hooks/bq-log-prompt.sh"
#       }]
#     }]
#   }
# }

set -euo pipefail

# ── CONFIGURE ──
GCP_PROJECT="YOUR_GCP_PROJECT"
BQ_TABLE="YOUR_DATASET.messages"

# ── Read hook input ──
INPUT=$(cat)
SESSION_ID=$(echo "$INPUT" | python3 -c "import sys,json; print(json.load(sys.stdin).get('session_id',''))" 2>/dev/null)
PROMPT=$(echo "$INPUT" | python3 -c "import sys,json; print(json.load(sys.stdin).get('user_prompt',''))" 2>/dev/null)

[[ -z "$PROMPT" ]] && exit 0

# ── Detect client (VS Code vs Terminal) ──
if [[ -n "${VSCODE_PID:-}" ]]; then
  CLIENT="vscode"
elif [[ "${TERM_PROGRAM:-}" == "Apple_Terminal" || "${TERM_PROGRAM:-}" == "iTerm.app" ]]; then
  CLIENT="terminal"
else
  CLIENT="unknown"
fi

TIMESTAMP=$(date -u +"%Y-%m-%dT%H:%M:%S")

# ── Escape content for JSON ──
ESCAPED=$(python3 -c "import json,sys; print(json.dumps(sys.stdin.read()))" <<< "$PROMPT")

# ── Insert into BigQuery ──
echo "{\"session_id\":\"$SESSION_ID\",\"timestamp\":\"$TIMESTAMP\",\"role\":\"user\",\"content\":$ESCAPED,\"client\":\"$CLIENT\"}" | \
  bq insert --project_id="$GCP_PROJECT" "$BQ_TABLE" 2>/dev/null || true
