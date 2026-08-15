#!/usr/bin/env bash
# save_to_obsidian.sh — Save a chapter summary to Obsidian vault under 学习/听书/<书>/<章节>.md
#
# Usage: save_to_obsidian.sh <book_title> <chapter_title> <chapter_md_path> [frontmatter_key=value ...]
#
# Required args:
#   book_title       — Book display name (folder name under 学习/听书)
#   chapter_title    — Chapter display name (file base name)
#   chapter_md_path  — Path to local .md file with body content
#
# Optional frontmatter (key=value):
#   author, chapter_num, produced_at, duration_sec, mp3_filename, summary_chars, mp3_path, source, tags
#
# Example:
#   save_to_obsidian.sh "底层逻辑" "第1章 是非对错的底层逻辑" /tmp/ch01.md \
#     author="刘润" chapter_num=1 produced_at="2026-08-13T07:02:00+08:00" \
#     duration_sec=544.992 mp3_filename="底层逻辑_第01章_是非对错的底层逻辑.mp3" \
#     summary_chars=2272 mp3_path="${HOME}/Documents/media/audiobook/audio/底层逻辑...mp3" \
#     source="刘润《底层逻辑》Ch01 v2 merged (4 subsections)" tags="[听书, 非虚构, 商学]"

set -euo pipefail

BOOK="${1:-}"
CHAPTER="${2:-}"
MD_PATH="${3:-}"
shift 3 2>/dev/null || true

if [[ -z "$BOOK" || -z "$CHAPTER" || -z "$MD_PATH" ]]; then
  echo "Usage: $0 <book_title> <chapter_title> <chapter_md_path> [key=value ...]" >&2
  exit 2
fi

if [[ ! -f "$MD_PATH" ]]; then
  echo "ERROR: chapter MD file not found: $MD_PATH" >&2
  exit 2
fi

VAULT="Documents"
ROOT="学习/听书"
FOLDER="$ROOT/$BOOK"

# Build frontmatter from remaining args
FM_LINES=("---")
FM_LINES+=("title: $CHAPTER")
FM_LINES+=("book: $BOOK")
# book_full_title is the full human-readable book name (e.g. "底层逻辑：看清这个世界的底牌")
# — distinct from "book" which is the short folder slug ("底层逻辑").
# Caller should pass book_full_title="..." as a frontmatter kv pair; otherwise we
# default it to $BOOK (same as book slug) and the index script falls back through
# book → folder name.
FM_LINES+=("created: $(date '+%Y-%m-%dT%H:%M:%S%z')")

for kv in "$@"; do
  key="${kv%%=*}"
  val="${kv#*=}"
  # Skip empty
  [[ -z "$val" ]] && continue
  # Quote value if contains spaces or special chars
  if [[ "$val" =~ [\ \"\'\(\)\{\}\[\]] ]]; then
    val_q="\"$val\""
  else
    val_q="$val"
  fi
  FM_LINES+=("$key: $val_q")
done
FM_LINES+=("---")

# Build full content
{
  printf '%s\n' "${FM_LINES[@]}"
  printf '\n'
  cat "$MD_PATH"
  printf '\n'
} > "$MD_PATH.tmp"

# Use obsidian create with overwrite; target vault path
# path= is exact from vault root, name= is just basename
# Need to ensure the folder exists first (obsidian create may not auto-create folders on all setups)
obsidian vault="$VAULT" eval "app.vault.adapter.mkdir('$FOLDER')" >/dev/null 2>&1 || true

if obsidian vault="$VAULT" create \
    name="$CHAPTER" \
    path="$FOLDER/$CHAPTER.md" \
    content="$(cat "$MD_PATH.tmp")" \
    overwrite \
    silent 2>&1; then
  echo "[OK] saved to Obsidian: $FOLDER/$CHAPTER.md"
  rm -f "$MD_PATH.tmp"
else
  echo "[FAIL] obsidian create failed" >&2
  cat "$MD_PATH.tmp"
  rm -f "$MD_PATH.tmp"
  exit 1
fi