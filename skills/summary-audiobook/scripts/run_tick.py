#!/usr/bin/env python3
"""run_tick.py — Single-tick driver for summary-audiobook.
Scans inbox, picks ONE new book, runs the full pipeline for chapter 1:
  extract_epub.py → LLM summarizer → Edge TTS → outputs.

Designed to be called manually first (verification), then by cron later.

Usage:
  python3 run_tick.py [--dry-run] [--chapter N] [--book "书名"]

Outputs land in ${HOME}/Documents/media/audiobook/audio/<book-slug>/
"""
import argparse
import datetime
import json
import os
import re
import subprocess
import sys
from pathlib import Path
import os

# ---------- paths ----------
# Resolve ${HOME} placeholder at runtime so paths work regardless of the host user's
# actual home directory. Default to ~/Documents/media/audiobook/{book,audio} when the
# BOOK_ROOT / AUDIO_ROOT env vars are not set.
def _resolve(home_template: str, env_var: str, default_subpath: str) -> Path:
    explicit = os.environ.get(env_var)
    if explicit:
        return Path(explicit)
    expanded = os.path.expanduser(home_template)
    return Path(expanded.replace('${HOME}', str(Path.home()))) / default_subpath

BOOK_ROOT  = _resolve('${HOME}', 'BOOK_ROOT',  'Documents/media/audiobook/book')
AUDIO_ROOT = _resolve('${HOME}', 'AUDIO_ROOT', 'Documents/media/audiobook/audio')
SKILL_ROOT = Path.home() / ".hermes/skills/summary-audiobook"
EXTRACT_SCRIPT = SKILL_ROOT / "scripts/extract_epub.py"
PROMPTS_FILE = SKILL_ROOT / "templates/prompts.md"

EBOOK_EXTS = {'.epub', '.pdf'}


def slugify(s: str) -> str:
    """Slug for book directory name: strip Z-library tails, slug-safe."""
    # remove common Z-library / OCR tails
    s = re.sub(r"\s*\([zZ]-[Ll]ibrary[^)]*\)\s*", "", s)
    s = re.sub(r"\s*\([zZ]?[-\s]?[Ll]ibrary[^)]*\)\s*", "", s)
    s = re.sub(r"\s*\([01]lib\.sk\)\s*", "", s)
    # collapse double-spaces
    s = re.sub(r"\s+", " ", s).strip()
    # filesystem-safe
    s = re.sub(r"[\\/:*?\"<>|]", "_", s)
    # collapse spaces to single underscore for nicer dir names
    s = re.sub(r"\s+", "_", s)
    return s[:80] or "untitled"


def scan_inbox():
    """Return list of (book_slug, ebook_path, layout) tuples.

    Supports both Layout A (flat) and Layout B (subdirectory).
    """
    if not BOOK_ROOT.exists():
        return []
    found = []
    for entry in sorted(BOOK_ROOT.iterdir()):
        if entry.name.startswith('.'):
            continue
        if entry.is_file() and entry.suffix.lower() in EBOOK_EXTS:
            slug = slugify(entry.stem)
            found.append((slug, entry, 'flat'))
        elif entry.is_dir():
            # find the first ebook inside
            for inner in sorted(entry.iterdir()):
                if inner.is_file() and inner.suffix.lower() in EBOOK_EXTS:
                    slug = slugify(entry.name)
                    found.append((slug, inner, 'subdir'))
                    break
    return found


def book_state_path(slug: str) -> Path:
    d = AUDIO_ROOT / slug
    return d / f"{slug}.progress.json"


def book_metadata_path(slug: str) -> Path:
    return AUDIO_ROOT / slug / f"{slug}.metadata.json"


def load_state(slug: str) -> dict:
    p = book_state_path(slug)
    if p.exists():
        return json.loads(p.read_text(encoding='utf-8'))
    return {
        "book": slug,
        "last_chapter_completed": 0,
        "status": "active",
        "total_runtime_sec": 0.0,
    }


def save_state(state: dict):
    p = book_state_path(state['book'])
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(json.dumps(state, ensure_ascii=False, indent=2), encoding='utf-8')


def extract(ebook_path: Path, out_dir: Path) -> dict:
    """Run extract_epub.py and return parsed JSON."""
    out_dir.mkdir(parents=True, exist_ok=True)
    r = subprocess.run(
        ['python3', str(EXTRACT_SCRIPT), str(ebook_path), str(out_dir)],
        capture_output=True, text=True, timeout=60,
    )
    if r.returncode != 0:
        raise RuntimeError(f"extract_epub.py failed: {r.stderr}")
    return json.loads(r.stdout)


def synthesize_tts(text: str, output_path: Path, voice: str = 'zh-CN-XiaoxiaoNeural') -> dict:
    """Call edge-tts CLI to synthesize text to MP3. Returns afinfo summary."""
    output_path.parent.mkdir(parents=True, exist_ok=True)
    r = subprocess.run(
        ['edge-tts', '--voice', voice, '--text', text, '--write-media', str(output_path)],
        capture_output=True, text=True, timeout=120,
    )
    if r.returncode != 0 or not output_path.exists():
        raise RuntimeError(f"edge-tts failed: {r.stderr or 'no output'}")
    # get duration via afinfo
    ar = subprocess.run(['afinfo', str(output_path)], capture_output=True, text=True)
    duration = None
    for line in ar.stdout.splitlines():
        if 'estimated duration' in line:
            try:
                duration = float(line.split(':')[1].strip().split()[0])
            except (IndexError, ValueError):
                pass
    return {
        "path": str(output_path),
        "bytes": output_path.stat().st_size,
        "duration_sec": duration,
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--dry-run', action='store_true', help='scan only, do nothing')
    parser.add_argument('--chapter', type=int, default=0,
                        help='chapter number (1-based, EPUB index). 0 = auto from progress.json. '
                             'Use --book + --chapter to manually target a specific chapter.')
    parser.add_argument('--book', type=str, default=None,
                        help='book slug to target. If omitted, rotation C picks today\'s book.')
    parser.add_argument('--list', action='store_true', help='list detected books and exit')
    parser.add_argument('--no-silent', action='store_true',
                        help='do not silently exit when today\'s book already produced a chapter')
    args = parser.parse_args()

    books = scan_inbox()
    if args.list:
        for slug, path, layout in books:
            done = book_metadata_path(slug).exists()
            print(f"  {'[done]' if done else '[new] '} {slug:40s} layout={layout:6s}  file={path.name}")
        return

    if not books:
        print("No ebooks found in", BOOK_ROOT, file=sys.stderr)
        sys.exit(1)

    # Build candidate list: books with substantive progress (metadata.json + last_chapter_completed > 0)
    candidates = []
    skipped_empty = []
    for slug, path, layout in books:
        meta_p = book_metadata_path(slug)
        if not meta_p.exists():
            candidates.append((slug, path, layout))
            continue
        try:
            state = load_state(slug)
        except Exception:
            candidates.append((slug, path, layout))
            continue
        if state.get('last_chapter_completed', 0) > 0:
            candidates.append((slug, path, layout))
        else:
            skipped_empty.append(slug)
    candidates.sort(key=lambda x: x[0])

    if args.list:
        for slug, path, layout in candidates:
            print(f"  [candidate] {slug:40s} layout={layout:6s}  file={path.name}")
        for slug in skipped_empty:
            print(f"  [empty-shell, ignored] {slug}")
        return

    if not candidates:
        print("No ebook candidates (all books unstarted).", file=sys.stderr)
        sys.exit(0)

    # Rotation strategy C: hash(slug + date) % len(candidates)
    import hashlib
    date_str = datetime.date.today().isoformat()
    # Use a hash of (slug + date) for each candidate; pick the one whose hash matches the modulo.
    # We want the same book to be chosen all day even if multiple ticks run.
    # Deterministic: pick candidate with min |hash(slug+date) % len| that matches the same modulo class.
    # Simpler: stable sort by (hash(slug+date) % len, slug), pick first.
    def rank(b):
        h = int(hashlib.sha256((b[0] + date_str).encode('utf-8')).hexdigest(), 16)
        return (h % len(candidates), b[0])
    ranked = sorted(candidates, key=rank)
    target = ranked[0]
    print(f"[tick] rotation C: date={date_str}, candidates={len(candidates)}, selected={target[0]}")

    slug, epub_path, layout = target
    print(f"[tick] target book: {slug}")
    print(f"[tick] source: {epub_path}")
    print(f"[tick] layout: {layout}")

    # Check silent condition: if today's book already produced a chapter today, no-op
    existing_state = load_state(slug) if book_metadata_path(slug).exists() else None
    if existing_state and existing_state.get('last_produced_date') == date_str and not args.no_silent:
        print(f"[tick] silent: {slug} already produced a chapter on {date_str}; exiting no-op")
        return

    # Resolve --chapter: 0 means auto (last_chapter_completed + 1, skipping into next chapter after prologue)
    if args.chapter == 0:
        if existing_state and existing_state.get('last_chapter_completed', 0) > 0:
            # Next chapter is whatever comes after the last completed one in EPUB index.
            # Use progress.json's "first_chapter_real" hint if present to map book_chapter_num back to EPUB idx.
            # Simpler: just advance last_chapter_completed by 1 in EPUB index space.
            args.chapter = existing_state['last_chapter_completed'] + 1
            print(f"[tick] auto chapter from progress: next={args.chapter}")
        else:
            args.chapter = 1
            print(f"[tick] auto chapter: starting fresh at chapter 1")
    print(f"[tick] chapter: {args.chapter}")

    if args.dry_run:
        print("[dry-run] stopping before extract")
        return

    # Set up output dir
    book_out = AUDIO_ROOT / slug
    chapters_dir = book_out / "chapters"
    book_out.mkdir(parents=True, exist_ok=True)

    # Extract
    print("[tick] extracting chapters...")
    extract_result = extract(epub_path, chapters_dir)
    chapter_count = extract_result['chapter_count']
    title = extract_result['title']
    author = extract_result['author']
    print(f"[tick] extracted: '{title}' by {author} ({chapter_count} chapters)")

    if args.chapter > chapter_count:
        print(f"ERROR: chapter {args.chapter} > total {chapter_count}", file=sys.stderr)
        sys.exit(1)

    chapter_path = chapters_dir / f"chapter-{str(args.chapter).zfill(2)}.txt"
    chapter_text = chapter_path.read_text(encoding='utf-8')
    chapter_title = next(c['title'] for c in extract_result['chapters']
                         if c['index'] == args.chapter)
    print(f"[tick] chapter {args.chapter}: {chapter_title} ({len(chapter_text)} chars)")

    # Compute new audio filename: <book-slug>_第<NN>章_<chapter-title-slug>.mp3
    # NN is zero-padded for stable sort; book_chapter_num skips prologue/TOC/序言
    book_chapter_num = args.chapter
    audio_filename = f"{slug}_第{str(book_chapter_num).zfill(2)}章_{slugify(chapter_title)}.mp3"
    audio_path = book_out / audio_filename
    print(f"[tick] audio will be: {audio_filename}")

    # State + metadata
    state = load_state(slug)
    state['title'] = title
    state['author'] = author
    state['total_chapters'] = chapter_count
    save_state(state)

    meta_p = book_metadata_path(slug)
    if not meta_p.exists():
        # First run: write metadata (genre probe deferred to skill agent)
        meta = {
            "book": slug,
            "title": title,
            "author": author,
            "source": str(epub_path),
            "total_chapters": chapter_count,
            "first_run": True,
            "genre_pending": True,
        }
        meta_p.write_text(json.dumps(meta, ensure_ascii=False, indent=2), encoding='utf-8')
        print(f"[tick] wrote metadata: {meta_p}")

    # Print context for the LLM summarizer (handled by the calling agent).
    # This script does NOT call an LLM — that's the agent's job in cron mode.
    # For manual verification, we provide the chapter text + a prompt template.

    print()
    print("=" * 60)
    print(f"NEXT STEP (manual mode): run LLM summary + TTS")
    print("=" * 60)
    print(f"Chapter file: {chapter_path}")
    print(f"Prompt template: {PROMPTS_FILE}")
    print()
    print(f"Book state: {state}")


if __name__ == "__main__":
    main()