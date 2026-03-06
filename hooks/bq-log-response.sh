#!/usr/bin/env bash
# bq-log-response.sh - Log assistant responses to BigQuery.
#
# Claude Code hook: Stop
# Reads the transcript JSONL file, tracks offsets for incremental logging,
# and inserts new messages into BigQuery.
#
# CONFIGURE: Set YOUR_GCP_PROJECT and YOUR_DATASET below.
#
# Hook config for ~/.claude/settings.json:
# {
#   "hooks": {
#     "Stop": [{
#       "hooks": [{
#         "type": "command",
#         "command": "~/.claude/hooks/bq-log-response.sh"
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
TRANSCRIPT=$(echo "$INPUT" | python3 -c "import sys,json; print(json.load(sys.stdin).get('transcript_path',''))" 2>/dev/null)

[[ -z "$TRANSCRIPT" || ! -f "$TRANSCRIPT" ]] && exit 0

# ── Track offset per session (incremental logging) ──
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

# ── Detect client ──
if [[ -n "${VSCODE_PID:-}" ]]; then
  CLIENT="vscode"
elif [[ "${TERM_PROGRAM:-}" == "Apple_Terminal" || "${TERM_PROGRAM:-}" == "iTerm.app" ]]; then
  CLIENT="terminal"
else
  CLIENT="unknown"
fi

# ── Process new lines since last offset ──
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
    bq insert --project_id="$GCP_PROJECT" "$BQ_TABLE" 2>/dev/null || true
done

# ── Update offset ──
echo "$TOTAL_LINES" > "$OFFSET_FILE"
