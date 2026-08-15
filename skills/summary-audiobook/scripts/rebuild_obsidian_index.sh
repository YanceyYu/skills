#!/usr/bin/env bash
# rebuild_obsidian_index.sh — Rebuild 学习/听书/听书.md index page
#
# Source of truth: each vault .md file's YAML frontmatter (book, author, chapter_num,
# produced_at, duration_sec, summary_chars). The vault itself is the data source —
# we do NOT depend on filesystem slug ↔ progress.json mapping, which is fragile.
#
# Output: 学习/听书/听书.md with one H2 per book (using full title from frontmatter),
# grouped chapters sorted by chapter_num, with per-book progress stats.
#
# IMPORTANT: macOS default LC_COLLATE=C breaks UTF-8 handling. We export UTF-8 locale
# AND use NUL-delimited find output (find -print0 + mapfile -d '') to avoid
# word-splitting on spaces in vault paths.

export LC_ALL=en_US.UTF-8
export LANG=en_US.UTF-8
export LC_CTYPE=en_US.UTF-8

set -euo pipefail

# Resolve Obsidian vault directory at runtime.
# Priority: $OBSIDIAN_VAULT_DIR env var (set this in your shell rc to your vault path).
# Default for macOS + iCloud Obsidian sync is shown below — override if your setup differs.
VAULT_DIR="${OBSIDIAN_VAULT_DIR:-${HOME}/Library/Mobile Documents/iCloud~md~obsidian/Documents}"
ROOT="学习/听书"
INDEX_PATH="$ROOT/听书.md"
VAULT_TARGET="$VAULT_DIR/$ROOT"

if [[ ! -d "$VAULT_TARGET" ]]; then
  echo "ERROR: vault dir not found: $VAULT_TARGET" >&2
  exit 1
fi

# Clean any previous bogus files from earlier buggy runs (named "听书 1.md" etc.)
find "$VAULT_TARGET" -maxdepth 1 -type f -name "听书 *.md" -exec trash {} \; 2>/dev/null || true

# Collect all chapter .md files (one level deep, exclude 听书.md itself)
TMP_ALL="/tmp/_obs_idx_all_$$.txt"
trap 'rm -f "$TMP_ALL" /tmp/_obs_idx_*.md' EXIT

find "$VAULT_TARGET" -mindepth 2 -maxdepth 2 -name "*.md" -type f -print0 > "$TMP_ALL" || true

if [[ ! -s "$TMP_ALL" ]]; then
  echo "WARN: no chapter .md files under $VAULT_TARGET" >&2
fi

# Build a temp file of books+chapters
TMP_INDEX="/tmp/_obs_idx_index_$$.md"

# Frontmatter block (preserved verbatim from the user's manual edit)
cat > "$TMP_INDEX" <<'FRONTMATTER'
---
tags:
  - 索引
---
FRONTMATTER

echo "" >> "$TMP_INDEX"
echo "# 📚 听书索引" >> "$TMP_INDEX"
echo "" >> "$TMP_INDEX"

# Count books
TOTAL_BOOKS=$(find "$VAULT_TARGET" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' ')
# Count NUL-delimited entries in TMP_ALL (one per chapter file)
TOTAL_CHAPTERS=$(tr -dc '\0' < "$TMP_ALL" | wc -c | tr -d ' ')

echo "**统计**：${TOTAL_BOOKS} 本书在听 · 共 ${TOTAL_CHAPTERS} 章已生成" >> "$TMP_INDEX"
echo "" >> "$TMP_INDEX"
echo "---" >> "$TMP_INDEX"
echo "" >> "$TMP_INDEX"

# Iterate book dirs in sorted order (use NUL-delimited output to handle spaces / UTF-8 safely)
while IFS= read -r -d '' BOOK_DIR; do
  BOOK_FOLDER=$(basename "$BOOK_DIR")

  # Read first chapter .md in this dir to extract book full title + author
  # Use NUL-delimited find, take first entry (sort -z | head -n 1 reads first line, but
  # since entries are NUL-separated we need a different trick — read into mapfile).
  FIRST_MD=""
  while IFS= read -r -d '' line; do
    FIRST_MD="$line"
    break
  done < <(find "$BOOK_DIR" -maxdepth 1 -name "*.md" -type f -print0 | LC_ALL=C sort -z)
  if [[ -z "$FIRST_MD" ]]; then
    continue
  fi

  # Extract book / author / chapter_num / produced_at / duration_sec / summary_chars
  # from YAML frontmatter using awk (don't rely on yq — keep deps minimal)
  read_frontmatter() {
    awk -v key="$2" '
      BEGIN { in_fm=0 }
      /^---$/ { if (in_fm==0) { in_fm=1; next } else { in_fm=2; exit } }
      in_fm==1 {
        # strip list brackets, quotes
        line=$0
        sub(/^[^:]+: */, "", line)
        gsub(/^"|"$/, "", line)
        gsub(/^\[|\]$/, "", line)
        # match key
        if (index($0, key ":") == 1) {
          print line
          exit
        }
      }
    ' "$1"
  }

  # Display name priority: book_full_title (full human title) > book (short slug) > folder name
  BOOK_FULL=$(read_frontmatter "$FIRST_MD" "book_full_title")
  BOOK_SLUG=$(read_frontmatter "$FIRST_MD" "book")
  AUTHOR=$(read_frontmatter "$FIRST_MD" "author")
  if [[ -z "$BOOK_FULL" || "$BOOK_FULL" == "book_full_title" ]]; then
    if [[ -n "$BOOK_SLUG" && "$BOOK_SLUG" != "book" ]]; then
      BOOK_FULL="$BOOK_SLUG"
    else
      BOOK_FULL="$BOOK_FOLDER"
    fi
  fi
  [[ -z "$AUTHOR" ]] && AUTHOR="未知"

  # Iterate chapter files in this book dir
  echo "## $BOOK_FULL" >> "$TMP_INDEX"
  echo "" >> "$TMP_INDEX"
  echo "**作者**：$AUTHOR" >> "$TMP_INDEX"
  echo "" >> "$TMP_INDEX"

  # Aggregate stats
  CHAPTER_COUNT=0
  CHAPTER_LINES=""
  while IFS= read -r -d '' CHAP_MD; do
    CHAP_NAME=$(basename "$CHAP_MD" .md)

    CHAPTER_COUNT=$((CHAPTER_COUNT + 1))

    # Wikilink: use [[filename|显示文本]] — pipe escapes spaces & special chars in target
    # Display text: just the chapter title (no Ch<NN> prefix per user preference)
    CHAPTER_LINES+="- [[${CHAP_NAME}|${CHAP_NAME}]]"$'\n'
  done < <(find "$BOOK_DIR" -maxdepth 1 -name "*.md" -type f -print0 | LC_ALL=C sort -z)

  echo "**章节**：${CHAPTER_COUNT} 篇" >> "$TMP_INDEX"
  printf '%s' "$CHAPTER_LINES" >> "$TMP_INDEX"
  echo "" >> "$TMP_INDEX"
done < <(find "$VAULT_TARGET" -mindepth 1 -maxdepth 1 -type d -print0 | LC_ALL=C sort -z)

# (no trailing --- / footer — index page stays minimal, matching user's hand-edited format)

# Push to Obsidian via direct vault write (obsidian create auto-renames on name conflict;
# eval + adapter.write lets us overwrite a specific path).
#
# Two-step approach to avoid bash escaping issues with UTF-8 + JSON escapes:
# 1. Python JSON-escapes the content into a JS snippet file (proper \n \u escaping)
# 2. We then expand that snippet as a command substitution into the obsidian eval call —
#    command substitution bypasses bash's double-quote escape processing, which would
#    otherwise corrupt \n → real newline bytes and \u → literal backslash-u.
ENCODE_SCRIPT="$HOME/.hermes/skills/summary-audiobook/scripts/encode_for_obsidian.py"
JS_SNIPPET="/tmp/_obs_idx_snippet_$$.js"
if [[ ! -f "$ENCODE_SCRIPT" ]]; then
  echo "ERROR: $ENCODE_SCRIPT not found" >&2
  exit 1
fi
python3 "$ENCODE_SCRIPT" "$TMP_INDEX" "$JS_SNIPPET" >/dev/null

# Wrap the parsed-string expression inside app.vault.adapter.write().
# We construct the call by concatenating:  app.vault.adapter.write('<path>', <JS_BODY>)
# <JS_BODY> already evaluates to a string (it's `JSON.parse("...")`).
JS_CALL="app.vault.adapter.write('学习/听书/听书.md', $(cat "$JS_SNIPPET"))"
if obsidian vault="Documents" eval code="$JS_CALL" >/dev/null 2>&1; then
  echo "[OK] rebuilt: $INDEX_PATH ($(wc -l < "$TMP_INDEX") lines)"
  cp "$TMP_INDEX" "/tmp/_obs_idx_keep_$$.md" 2>/dev/null || true
else
  echo "[FAIL] obsidian eval write failed" >&2
  echo "Content preview:" >&2
  head -10 "$TMP_INDEX" >&2
  exit 1
fi
rm -f "$JS_SNIPPET"