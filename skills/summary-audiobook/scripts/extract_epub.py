#!/usr/bin/env python3
"""extract_epub.py — Extract chapter texts from an EPUB file using ebooklib + BeautifulSoup.

Usage:
  python3 extract_epub.py <path-to.epub> [<path-to-output-dir>]

If output-dir omitted, defaults to ./<book-stem>/chapters/.

Outputs one .txt file per chapter to <output-dir>/chapter-<NN>.txt where NN is zero-padded.
Returns JSON to stdout: {"title": ..., "author": ..., "chapter_count": N, "chapters": [...]}

Idempotent — overwrites existing .txt files.
"""
import json
import os
import re
import sys
from pathlib import Path

from ebooklib import epub, ITEM_DOCUMENT
from bs4 import BeautifulSoup


def slugify(s: str) -> str:
    """Make a filesystem-safe slug from arbitrary text."""
    s = re.sub(r"[\\/:*?\"<>|]", "_", s)
    s = re.sub(r"\s+", "_", s.strip())
    return s[:80] or "untitled"


def extract_toc_items(book):
    """Walk the EPUB TOC recursively and return ordered list of (section_id, title)."""
    items = []

    def walk(toc_list):
        for entry in toc_list:
            if isinstance(entry, tuple):
                section, nested = entry
                if section and getattr(section, 'href', None):
                    items.append((section.href.split('#')[0], section.title))
                walk(nested or [])
            elif entry is not None:
                if getattr(entry, 'href', None):
                    items.append((entry.href.split('#')[0], entry.title))

    walk(book.toc)
    return items


def get_chapter_texts(book, toc_items):
    """Return ordered [(chapter_title, text)] by reading referenced spine items in order.
    Fallback: if toc_items is empty, walk all ITEM_DOCUMENT items in spine order."""
    docs = {}
    for item in book.get_items_of_type(ITEM_DOCUMENT):
        href = item.get_name()
        soup = BeautifulSoup(item.get_content(), 'lxml')
        for tag in soup(['script', 'style', 'nav']):
            tag.decompose()
        text = soup.get_text(separator='\n', strip=True)
        docs[href] = text

    if not toc_items:
        # Fallback: every document is a chapter
        return [(f"Chapter {i+1}", t) for i, t in enumerate(docs.values())]

    seen_hrefs = set()
    out = []
    for href, title in toc_items:
        if href in seen_hrefs or href not in docs:
            continue
        out.append((title, docs[href]))
        seen_hrefs.add(href)
    # Catch any docs not referenced by TOC (rare)
    for href, text in docs.items():
        if href not in seen_hrefs and len(text) > 200:  # skip tiny fragments
            out.append((f"Section {len(out)+1}", text))
            seen_hrefs.add(href)
    return out


def main():
    if len(sys.argv) < 2:
        print(__doc__, file=sys.stderr)
        sys.exit(1)
    epub_path = Path(sys.argv[1]).expanduser().resolve()
    if not epub_path.exists():
        print(f"ERROR: file not found: {epub_path}", file=sys.stderr)
        sys.exit(1)
    if epub_path.suffix.lower() != '.epub':
        print(f"ERROR: not an .epub file: {epub_path}", file=sys.stderr)
        sys.exit(1)

    book = epub.read_epub(str(epub_path))
    meta_title = (book.get_metadata('DC', 'title') or [['untitled']])[0][0]
    meta_author = (book.get_metadata('DC', 'creator') or [['unknown']])[0][0]

    toc = extract_toc_items(book)
    chapters = get_chapter_texts(book, toc)

    # Filter empty chapters
    chapters = [(t, x) for t, x in chapters if x and len(x.strip()) > 50]

    stem = slugify(epub_path.stem)
    if len(sys.argv) >= 3:
        out_dir = Path(sys.argv[2]).expanduser().resolve()
    else:
        out_dir = Path(f"./{stem}").resolve()
    out_dir.mkdir(parents=True, exist_ok=True)

    n = len(chapters)
    pad = max(2, len(str(n)))
    written = []
    for i, (title, text) in enumerate(chapters, start=1):
        path = out_dir / f"chapter-{str(i).zfill(pad)}.txt"
        path.write_text(f"# {title}\n\n{text}\n", encoding='utf-8')
        written.append(str(path))

    result = {
        "title": meta_title,
        "author": meta_author,
        "source_file": str(epub_path),
        "output_dir": str(out_dir),
        "chapter_count": n,
        "chapters": [
            {"index": i+1, "title": t, "path": p, "char_count": len(x)}
            for i, (t, x), p in zip(range(n), chapters, written)
        ],
    }
    print(json.dumps(result, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()