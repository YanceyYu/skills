#!/usr/bin/env bash
# preflight.sh — verify all dependencies summary-audiobook needs before the first tick.
# Run after install: bash scripts/preflight.sh
# Exit 0 = all good. Exit non-zero = missing dep, with explanation on stderr.
set -euo pipefail

red()   { printf '\033[31m%s\033[0m\n' "$*" >&2; }
green() { printf '\033[32m%s\033[0m\n' "$*"; }
have()  { command -v "$1" >/dev/null 2>&1; }

ok=1

check() {
  local what="$1" hint="$2"
  if have "$what"; then
    green "  ✓ $what"
  else
    red "  ✗ $what  —  $hint"
    ok=0
  fi
}

echo "== summary-audiobook preflight =="

echo "Required:"
check pdftotext       "brew install poppler"
check epub-meta        "brew install epub-utils  (calibre)"
check tesseract        "brew install tesseract tesseract-lang"
check jq               "brew install jq"

echo "TTS / Python:"
check edge-tts         "pipx install edge-tts  (or: pip install edge-tts)"
check python3          "needs python3 for edge-tts + tooling"

echo "Optional (improves accuracy):"
have pdfinfo   && green "  ✓ pdfinfo"        || red "  ~ pdfinfo missing (pdftotext still works)"
have ffmpeg    && green "  ✓ ffmpeg"         || red "  ~ ffmpeg missing (can't re-encode audio)"

echo "Paths:"
book_root="${HOME}/Documents/media/audiobook/book"
audio_root="${HOME}/Documents/media/audiobook/audio"
if [[ -d "$book_root" ]]; then
  green "  ✓ inbox $book_root"
else
  red "  ✗ inbox $book_root — will be created on first run"
  mkdir -p "$book_root" && green "    (created)"
fi
mkdir -p "$audio_root" && green "  ✓ output $audio_root"

echo "Hermes tooling:"
if have hermes; then
  green "  ✓ hermes CLI"
else
  red "  ✗ hermes CLI — needed for cron registration"
  ok=0
fi

if [[ $ok -eq 1 ]]; then
  green "All required deps present."
  exit 0
else
  red "Some required deps missing. See hints above."
  exit 1
fi