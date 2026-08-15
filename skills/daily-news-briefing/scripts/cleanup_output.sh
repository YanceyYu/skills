#!/usr/bin/env bash
# cleanup_output.sh — purge daily-news-briefing cron output .md files older than N days.
#
# Usage:
#   bash cleanup_output.sh                # uses DEFAULT_DAYS=7
#   bash cleanup_output.sh --days 14      # custom retention
#   bash cleanup_output.sh --dry-run      # show what would be deleted, don't delete
#
# Registered as a separate cron job (30 7 * * *) that fires after the briefing cron (0 7 * * *)
# so the cleanup never races with an in-flight write.
#
# Idempotent — running it twice in a row produces no extra side effects after the first run.
# Exit 0 = success (whether or not anything was deleted). Exit 1 = operational error.
#
# ⚠️ This script uses `rm -f` (permanent delete, NOT `trash`). Confirmed by user on 2026-08-12.
#    If you ever switch to trash, change the rm line and bump SCRIPT_VERSION.
set -euo pipefail

# ---------- constants ----------
SCRIPT_VERSION="1.0.0"
DEFAULT_DAYS=7
TARGET_DIR="$HOME/.hermes/cron/output/0cec851e5029"
LOG_PREFIX="[cleanup_output v${SCRIPT_VERSION}]"

# ---------- arg parse ----------
days="$DEFAULT_DAYS"
dry_run=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --days)   days="$2"; shift 2 ;;
    --dry-run) dry_run=1; shift ;;
    -h|--help)
      sed -n '2,15p' "$0"
      exit 0
      ;;
    *)
      echo "${LOG_PREFIX} unknown arg: $1" >&2
      exit 1
      ;;
  esac
done

# ---------- sanity checks ----------
if ! [[ "$days" =~ ^[0-9]+$ ]] || [[ "$days" -lt 1 ]]; then
  echo "${LOG_PREFIX} --days must be a positive integer, got: $days" >&2
  exit 1
fi
if [[ ! -d "$TARGET_DIR" ]]; then
  echo "${LOG_PREFIX} target dir missing: $TARGET_DIR" >&2
  exit 1
fi

# ---------- compute cutoff ----------
# Use Python for portable date math (BSD vs GNU date differences on macOS).
cutoff_epoch=$(python3 -c "import datetime, sys; print(int((datetime.datetime.now(datetime.timezone.utc) - datetime.timedelta(days=${days})).timestamp()))")
now_human=$(date '+%Y-%m-%d %H:%M:%S %Z')
echo "${LOG_PREFIX} start | dir=${TARGET_DIR} | retention=${days}d | dry_run=${dry_run} | now=${now_human}"

# ---------- find + delete ----------
deleted=0
kept=0
bytes_freed=0

# Use find with -mtime +N (mtime older than N days). Add 1 day of safety margin
# so files exactly at the boundary aren't deleted prematurely.
while IFS= read -r -d '' f; do
  fname=$(basename "$f")
  # skip non-.md files just in case
  case "$fname" in
    *.md) ;;
    *) continue ;;
  esac
  if [[ "$dry_run" -eq 1 ]]; then
    fsize=$(stat -f '%z' "$f" 2>/dev/null || stat -c '%s' "$f" 2>/dev/null || echo 0)
    echo "  DRY-RUN would delete: $fname (${fsize}B, mtime=$(stat -f '%Sm' "$f" 2>/dev/null || stat -c '%y' "$f" 2>/dev/null))"
    deleted=$((deleted+1))
    bytes_freed=$((bytes_freed+fsize))
    continue
  fi
  fsize=$(stat -f '%z' "$f" 2>/dev/null || stat -c '%s' "$f" 2>/dev/null || echo 0)
  if rm -f "$f"; then
    echo "  deleted: $fname (${fsize}B)"
    deleted=$((deleted+1))
    bytes_freed=$((bytes_freed+fsize))
  else
    echo "  FAILED to delete: $fname" >&2
  fi
done < <(find "$TARGET_DIR" -maxdepth 1 -type f -name '*.md' -mtime "+${days}" -print0)

# ---------- count what remains ----------
remaining=$(find "$TARGET_DIR" -maxdepth 1 -type f -name '*.md' | wc -l | tr -d ' ')

# ---------- report ----------
verb="deleted"
[[ "$dry_run" -eq 1 ]] && verb="would delete"
echo "${LOG_PREFIX} done | ${verb}=${deleted} | bytes_freed=${bytes_freed} | remaining_in_dir=${remaining} | cutoff_epoch=${cutoff_epoch}"

exit 0