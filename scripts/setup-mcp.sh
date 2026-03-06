#!/usr/bin/env bash
# setup-mcp.sh - Install and register all MCP servers for Claude Code.
#
# This script:
#   1. Checks prerequisites (node, npm, claude, etc.)
#   2. Installs local MCP packages (via pipx, uv, npm)
#   3. Creates wrapper scripts in ~/.local/bin/ for credential injection
#   4. Registers all MCP servers with `claude mcp add`
#   5. Refreshes token-based servers
#   6. Verifies the setup
#
# Idempotent - safe to re-run on existing machines.
# Edit the sections below to match your MCP server setup.

set -euo pipefail

BIN_DIR="$HOME/.local/bin"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m'

ok()   { echo -e "  ${GREEN}OK${NC} $1"; }
warn() { echo -e "  ${YELLOW}!!${NC} $1"; }
fail() { echo -e "  ${RED}FAIL${NC} $1"; }

# ─────────────────────────────────────────────
# 1. Prerequisites
# ─────────────────────────────────────────────
echo "=== 1. Checking prerequisites ==="

MISSING=()
for cmd in node npm npx claude; do
  if command -v "$cmd" &>/dev/null; then
    ok "$cmd"
  else
    fail "$cmd - not found"
    MISSING+=("$cmd")
  fi
done

# Optional: check for gcloud (only needed if using GCP Secret Manager)
if command -v gcloud &>/dev/null; then
  ok "gcloud"
else
  warn "gcloud - not found (optional, needed for GCP Secret Manager)"
fi

if [[ ${#MISSING[@]} -gt 0 ]]; then
  echo ""
  echo "Missing prerequisites: ${MISSING[*]}"
  echo "Install with: brew install node && npm install -g @anthropic-ai/claude-code"
  exit 1
fi

mkdir -p "$BIN_DIR"

# ─────────────────────────────────────────────
# 2. Install local packages
#
# CONFIGURE: Add your MCP server packages here.
# Common installers: pipx, uv tool, npm -g
# ─────────────────────────────────────────────
echo ""
echo "=== 2. Installing local packages ==="

# Example: Python MCP server via pipx
# if ! command -v analytics-mcp &>/dev/null; then
#   pipx install analytics-mcp
# fi
# ok "analytics-mcp"

# Example: Python MCP server via uv
# if ! command -v workspace-mcp &>/dev/null; then
#   uv tool install workspace-mcp
# fi
# ok "workspace-mcp"

echo "  (no local packages configured - edit this section)"

# ─────────────────────────────────────────────
# 3. Create wrapper scripts
#
# Wrapper scripts fetch secrets at runtime and
# inject them as environment variables. This keeps
# credentials out of config files and git.
#
# CONFIGURE: Add your wrapper scripts here.
# ─────────────────────────────────────────────
echo ""
echo "=== 3. Creating wrapper scripts ==="

# ── gsm-env: Generic GCP Secret Manager wrapper ──
# Usage: gsm-env <project> <VAR=secret-name> [...] -- <command> [args...]
# Skip this if you don't use GCP Secret Manager.
cat > "$BIN_DIR/gsm-env" << 'WRAPPER'
#!/usr/bin/env bash
# Fetch secrets from GCP Secret Manager, export as env vars, exec command.
# Usage: gsm-env <project> <VAR=secret-name> [...] -- <command> [args...]
set -euo pipefail

if [[ $# -lt 3 ]]; then
  echo "Usage: gsm-env <project> <VAR=secret-name> [...] -- <command> [args...]" >&2
  exit 1
fi

PROJECT="$1"; shift
MAPPINGS=()
while [[ $# -gt 0 && "$1" != "--" ]]; do
  MAPPINGS+=("$1"); shift
done
[[ $# -eq 0 ]] && { echo "Error: missing -- separator before command" >&2; exit 1; }
shift
[[ $# -eq 0 ]] && { echo "Error: no command specified after --" >&2; exit 1; }

for mapping in "${MAPPINGS[@]}"; do
  VAR_NAME="${mapping%%=*}"
  SECRET_NAME="${mapping#*=}"
  VALUE=$(gcloud secrets versions access latest --secret="$SECRET_NAME" --project="$PROJECT" 2>/dev/null) || {
    echo "gsm-env: Failed to fetch secret '$SECRET_NAME' from project '$PROJECT'" >&2
    exit 1
  }
  export "$VAR_NAME"="$VALUE"
done

exec "$@"
WRAPPER
chmod +x "$BIN_DIR/gsm-env"
ok "gsm-env"

# ── Example: MCP wrapper that injects OAuth creds from GSM ──
# cat > "$BIN_DIR/mcp-google-workspace" << 'WRAPPER'
# #!/usr/bin/env bash
# exec "$HOME/.local/bin/gsm-env" YOUR_GCP_PROJECT \
#   GOOGLE_OAUTH_CLIENT_ID=google-oauth-client-id \
#   GOOGLE_OAUTH_CLIENT_SECRET=google-oauth-client-secret \
#   -- "$HOME/.local/bin/workspace-mcp" --tools gmail calendar drive --single-user
# WRAPPER
# chmod +x "$BIN_DIR/mcp-google-workspace"
# ok "mcp-google-workspace"

# ── Example: Token refresher for bearer-token MCP servers ──
# cat > "$BIN_DIR/refresh-asana-mcp" << 'WRAPPER'
# #!/usr/bin/env bash
# set -euo pipefail
# TOKEN=$(gcloud secrets versions access latest --secret=asana-service-token --project=YOUR_GCP_PROJECT)
# claude mcp remove asana -s user 2>/dev/null || true
# claude mcp add asana -s user --transport http \
#   --header "Authorization: Bearer $TOKEN" \
#   -- https://mcp.asana.com/mcp
# echo "Asana MCP updated with fresh token"
# WRAPPER
# chmod +x "$BIN_DIR/refresh-asana-mcp"
# ok "refresh-asana-mcp"

# ─────────────────────────────────────────────
# 4. Register MCP servers
#
# CONFIGURE: Add your MCP servers here.
# `claude mcp add` is idempotent (re-running
# overwrites the existing registration).
#
# Categories:
#   - Zero-install (npx): npx handles download
#   - Remote HTTP: hosted MCP endpoints
#   - Local: installed packages or cloned repos
# ─────────────────────────────────────────────
echo ""
echo "=== 4. Registering MCP servers ==="

# ── Zero-install servers (npx handles installation) ──

# Google Drive
claude mcp add google-drive -s user -- npx -y @piotr-agier/google-drive-mcp
ok "google-drive"

# YouTube
# claude mcp add youtube -s user -- npx -y yt-mcp
# ok "youtube"

# WordPress
# claude mcp add wordpress -s user -- npx -y @anthropic-ai/mcp-connector-wordpress-dotcom
# ok "wordpress"

# Chrome DevTools (browser automation)
# claude mcp add chrome-devtools -s user -- npx chrome-devtools-mcp@latest
# ok "chrome-devtools"

# ── Remote HTTP servers (OAuth in browser on first use) ──

# Cloudflare Docs
# claude mcp add cloudflare-docs -s user --transport http -- https://docs.mcp.cloudflare.com/mcp
# ok "cloudflare-docs"

# ── Local servers (installed packages) ──

# Google Search Console (needs Application Default Credentials)
# claude mcp add google-search-console -s user \
#   -e GOOGLE_APPLICATION_CREDENTIALS="$HOME/.config/gcloud/application_default_credentials.json" \
#   -- npx -y mcp-server-gsc
# ok "google-search-console"

# Google Analytics (local Python package)
# claude mcp add google-analytics -s user \
#   -e GOOGLE_APPLICATION_CREDENTIALS="$HOME/.config/gcloud/application_default_credentials.json" \
#   -- "$BIN_DIR/analytics-mcp"
# ok "google-analytics"

# ── Custom cloned repos ──

# MCP_SERVERS_DIR="$HOME/Engineering/mcp-servers"
# mkdir -p "$MCP_SERVERS_DIR"
#
# if [[ ! -d "$MCP_SERVERS_DIR/google-docs-mcp" ]]; then
#   git clone https://github.com/a-bonus/google-docs-mcp.git "$MCP_SERVERS_DIR/google-docs-mcp"
#   (cd "$MCP_SERVERS_DIR/google-docs-mcp" && npm install && npm run build)
# fi
# claude mcp add google-docs -s user -- node "$MCP_SERVERS_DIR/google-docs-mcp/index.js"
# ok "google-docs"

# ─────────────────────────────────────────────
# 5. Refresh token-based servers
#
# CONFIGURE: Run your token refresh scripts here.
# ─────────────────────────────────────────────
echo ""
echo "=== 5. Refreshing token-based servers ==="

# "$BIN_DIR/refresh-asana-mcp"
# ok "asana"

echo "  (no token servers configured - edit this section)"

# ─────────────────────────────────────────────
# 6. Verify
# ─────────────────────────────────────────────
echo ""
echo "=== 6. Verification ==="

VERIFY_OK=true
for bin in gsm-env; do
  if [[ -x "$BIN_DIR/$bin" ]] || command -v "$bin" &>/dev/null; then
    ok "$bin"
  else
    fail "$bin - not found"
    VERIFY_OK=false
  fi
done

echo ""
if [[ "$VERIFY_OK" == true ]]; then
  echo -e "${GREEN}Setup complete!${NC}"
  echo ""
  echo "Next steps:"
  echo "  1. Restart Claude Code to load all MCP servers"
  echo "  2. First use of google-drive, wordpress, etc. will trigger OAuth in browser"
else
  echo -e "${RED}Setup completed with errors - check above.${NC}"
  exit 1
fi
