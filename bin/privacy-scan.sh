#!/usr/bin/env bash
# privacy-scan.sh — Pre-push privacy scan.
# Fails the push if any tracked file matches known PII patterns.
# See ADR-0002 in this repo's history for the rationale and design.

set -euo pipefail

ROOT="${1:-.}"
# Patterns that must NEVER appear in tracked files.
# Anchored to "obvious PII shape" so we don't false-positive on "Documents" etc.
PATTERNS=(
  '/Users/yancey'                 # macOS user home
  '/Users/[^/[:space:]]+'         # any macOS user home (defensive)
  '/home/yancey'                  # Linux variant (defensive)
  'oc_[0-9a-f]{20,}'              # Feishu chat IDs
  '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.(com|org|net|io|me)'  # email addresses
  'sk-[A-Za-z0-9]{20,}'           # OpenAI / Anthropic style API keys
  'ghp_[A-Za-z0-9]{30,}'          # GitHub personal access tokens
  'xox[baprs]-[A-Za-z0-9-]+'      # Slack tokens
)

FAILED=0
SCAN_TARGETS=$(find "$ROOT/skills" -type f \( -name '*.md' -o -name '*.sh' -o -name '*.py' -o -name '*.yaml' -o -name '*.yml' -o -name '*.json' \) 2>/dev/null || true)

for p in "${PATTERNS[@]}"; do
  HITS=$(echo "$SCAN_TARGETS" | xargs grep -lEn "$p" 2>/dev/null || true)
  if [[ -n "$HITS" ]]; then
    echo ""
    echo "❌ Privacy scan FAILED. Pattern matched: $p"
    echo "   Files:"
    echo "$HITS" | sed 's/^/   - /'
    FAILED=1
  fi
done

if [[ $FAILED -ne 0 ]]; then
  echo ""
  echo "Push aborted. Replace offending content with env-var references or placeholders."
  echo "See CONTRIBUTING.md and ADR-0002 for guidance."
  exit 1
fi

echo "✅ privacy-scan: OK ($(echo "$SCAN_TARGETS" | wc -l | tr -d ' ') files scanned)"