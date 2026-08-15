#!/usr/bin/env bash
# privacy-scan.sh — Pre-push privacy scan.
# Fails the push if any tracked file matches known PII patterns.
# See ADR-0002 in this repo's history for the rationale and design.

set -euo pipefail

ROOT="${1:-.}"
# Resolve ROOT to absolute path so `find` outputs absolute paths (required
# for the SELF-exclusion grep to work reliably below).
case "$ROOT" in
  /*) ;;
  *)  ROOT="$(cd "$ROOT" && pwd)" ;;
esac
# Patterns that must NEVER appear in tracked files.
# Anchored to "obvious PII shape" so we don't false-positive on "Documents" etc.
# Note: explicit `<name>` / `<you>` placeholders in docs that TEACH the rule
# are tolerated (we match the real path shape, not the placeholder).
PATTERNS=(
  '(^|[^A-Za-z0-9])/Users/[a-z][a-z0-9._-]+/'   # macOS user home (anchored to start of path)
  '(^|[^A-Za-z0-9])/home/[a-z][a-z0-9._-]+/'    # Linux user home (anchored to start of path)
  '/Users/yancey/'                # explicit hard-coded personal username (defensive)
  'oc_[0-9a-f]{20,}'            # Feishu chat IDs
  '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.(com|org|net|io|me)'  # email addresses
  'sk-[A-Za-z0-9]{20,}'         # OpenAI / Anthropic style API keys
  'ghp_[A-Za-z0-9]{30}'         # GitHub personal access tokens
  'xox[baprs]-[A-Za-z0-9-]+'    # Slack tokens
)

FAILED=0
# Scan all markdown / shell / python / yaml / json files in the repo,
# EXCEPT under .git/ (which is not user-authored content) and EXCEPT
# this script itself (which contains the pattern definitions as
# literal text and would otherwise self-trigger). This catches PII /
# secrets in top-level docs (README.md, CONTRIBUTING.md, CHANGELOG.md),
# in the git-hooks tools (.githooks/), and in any future skill
# subdirs the user might add.
SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
SCAN_TARGETS=$(find "$ROOT" \
  -path "$ROOT/.git" -prune -o \
  -type f \( -name '*.md' -o -name '*.sh' -o -name '*.py' -o -name '*.yaml' -o -name '*.yml' -o -name '*.json' \) \
  -print 2>/dev/null | grep -v -F "$SELF" | grep -v '^$' || true)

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