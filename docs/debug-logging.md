# Debug Logging - Chat Webhook Convention

Centralised debug log for sync jobs, crons, and automated processes across all projects. Each event posts a one-line summary to a shared chat space via webhook.

This pattern works with Google Chat, Slack, Discord, or any webhook-based chat system. The examples below use a generic webhook URL - replace with your platform of choice.

## Webhook Setup

Store the webhook URL as a secret (never in code):

```bash
# Example: GCP Secret Manager
gcloud secrets create debug-log-webhook --project=YOUR_PROJECT
echo -n "https://chat.googleapis.com/v1/spaces/..." | \
  gcloud secrets versions add debug-log-webhook --data-file=- --project=YOUR_PROJECT

# Retrieve at runtime
WEBHOOK_URL="$(gcloud secrets versions access latest --secret=debug-log-webhook --project=YOUR_PROJECT)"
```

Alternatives: 1Password CLI (`op`), AWS Secrets Manager, macOS Keychain, or `.env` file in `~/.config/`.

## Message Format

```
{emoji} [{Project}] {message} ({duration}s)
```

Status emojis:
- Success - completed normally
- Warning - completed with issues (rate limits, retries, partial failures)
- Failure - did not complete

### Examples

```
[OK] [Intercom Sync] 142 contacts synced, 3 updated (47s)
[WARN] [Intercom Sync] Completed with 2 rate limit retries (89s)
[FAIL] [Intercom Sync] API 500 after 3 retries
[OK] [Budget Monitor] No overspend projects detected
[FAIL] [Budget Monitor] Billing API auth failure - check SA permissions
```

## Rules

1. **One line per event** - no multi-line messages. Keep it scannable.
2. **Include duration** when the job takes measurable time.
3. **Project name in brackets** - use the short name from your project registry.
4. **No PII** - don't include email addresses, user IDs, or credentials in the message.
5. **Comprehensive logs stay local** - the webhook is for summaries only. Full details go to Cloud Logging (GCP services) or file logs (non-GCP servers).

## Language Snippets

### curl (shell scripts)

```bash
WEBHOOK_URL="$(gcloud secrets versions access latest --secret=debug-log-webhook --project=YOUR_PROJECT)"
curl -s -X POST "$WEBHOOK_URL" \
  -H "Content-Type: application/json" \
  -d "{\"text\": \"[OK] [Project] Message here (${SECONDS}s)\"}"
```

### PHP

```php
function postDebugLog($status, $message, $webhookUrl) {
    $prefix = ['ok' => '[OK]', 'warn' => '[WARN]', 'fail' => '[FAIL]'][$status] ?? '[INFO]';
    $text = "{$prefix} {$message}";
    $ch = curl_init($webhookUrl);
    curl_setopt_array($ch, [
        CURLOPT_POST => true,
        CURLOPT_HTTPHEADER => ['Content-Type: application/json'],
        CURLOPT_POSTFIELDS => json_encode(['text' => $text]),
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_TIMEOUT => 5,
    ]);
    $result = curl_exec($ch);
    $httpCode = curl_getinfo($ch, CURLINFO_HTTP_CODE);
    curl_close($ch);
    return $httpCode >= 200 && $httpCode < 300;
}
```

### JavaScript (Cloud Functions / Node.js)

```javascript
async function postDebugLog(status, message, webhookUrl) {
    const prefix = { ok: '[OK]', warn: '[WARN]', fail: '[FAIL]' }[status] || '[INFO]';
    try {
        const res = await fetch(webhookUrl, {
            method: 'POST',
            headers: { 'Content-Type: application/json' },
            body: JSON.stringify({ text: `${prefix} ${message}` }),
        });
        return res.ok;
    } catch {
        return false;
    }
}
```

### Google Apps Script

```javascript
function postDebugLog(status, message) {
    var prefix = { ok: '[OK]', warn: '[WARN]', fail: '[FAIL]' }[status] || '[INFO]';
    var webhookUrl = PropertiesService.getScriptProperties().getProperty('debug_webhook_url');
    if (!webhookUrl) return;
    UrlFetchApp.fetch(webhookUrl, {
        method: 'post',
        contentType: 'application/json',
        payload: JSON.stringify({ text: prefix + ' ' + message }),
        muteHttpExceptions: true,
    });
}
```

### Python (httpx / Cloud Run)

```python
import httpx

def post_debug_log(status: str, message: str, webhook_url: str) -> bool:
    prefix = {"ok": "[OK]", "warn": "[WARN]", "fail": "[FAIL]"}.get(status, "[INFO]")
    try:
        r = httpx.post(webhook_url, json={"text": f"{prefix} {message}"}, timeout=5.0)
        return r.is_success
    except httpx.HTTPError:
        return False
```

## Adding a New Service

1. Copy the snippet for your language
2. Store the webhook URL securely:
   - **GCP services**: Secret Manager
   - **PHP apps**: App settings or database config
   - **Apps Script**: Script Properties
   - **Local scripts**: `.env` in `~/.config/` or Keychain
3. Post at the end of your job's main try/catch
4. Add your service to your internal registry table
