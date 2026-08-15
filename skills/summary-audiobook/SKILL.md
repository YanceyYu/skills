---
name: summary-audiobook
description: Convert ebooks (PDF / EPUB) into summary-style audiobooks delivered to Feishu. Each chapter becomes a 1-8 minute MP3 with a host-voice LLM summary (lecturing for non-fiction, conversational for fiction/biography, lyrical for essays). Daily cron tick scans a local inbox directory, resumes from `<book>.progress.json`, and emits per-chapter MP3 attachments to the user's Home channel. Verbatim quotes (≤3 per chapter) and key data points are preserved; the rest is paraphrased. Use when the user asks to convert an ebook to audio, set up a daily listening schedule, or mentions 听书 / 有声书 / audio summary.
---

# summary-audiobook

Turn ebooks into **summary-style audiobooks**, delivered one chapter per cron tick.

The audio is not the book read aloud. It is an LLM-generated summary in a host voice, then spoken by Edge TTS. The user gets ~20 minutes/day of meaningfully compressed content — useful for commute listening, not a substitute for reading.

## When to invoke

- User says "把这本书转成听书" / "把这本做成有声书" / "daily bookcast" / "每天讲这本书"
- User drops a PDF/EPUB into the inbox directory and asks "今天讲什么"
- The daily cron tick fires (6:30 by default — see ADR-0003) and needs to scan for new work

## Paths

```
book_root   = ${HOME}/Documents/media/audiobook/book/
audio_root  = ${HOME}/Documents/media/audiobook/audio/
```

User drops `book_root/<book-title>/source.pdf` (or `.epub`). Output lands in `audio_root/<book-title>/`.

## How a single tick works

1. **Scan inbox.** Detect layout and build book list:
   - **Layout A (flat)** — files live directly in `book_root/` (e.g. `小岛经济学.epub`, `底层逻辑.epub`). Each file IS one book.
   - **Layout B (subdirectory)** — files live in `book_root/<book-title>/source.epub` (or any single ebook inside). Each subdirectory IS one book.
   - Detection rule: scan `book_root/*`; for each entry, if it's a file with `.epub` / `.pdf` extension → flat layout, book-title = filename stem. If it's a directory containing exactly one ebook file → subdirectory layout, book-title = directory name.
   - Skip non-ebook files (`.DS_Store`, etc.).
   - Filter to **only books with substantive progress** (metadata.json exists AND `last_chapter_completed > 0`). Books with empty metadata but no chapters completed are NOT considered "started" — they re-enter the candidate pool.
2. **Pick today's book.** Apply rotation strategy C (deterministic per-date):
   - Sort all candidate books by `book_slug` ascending (stable order).
   - Compute `i = (hash(slug + date_str)) % len(candidates)` where `date_str = YYYY-MM-DD` (local time).
   - Selected book is `candidates[i]`.
   - If selected book already produced a chapter today (check `last_produced_date` in progress.json) → this tick is silent / no-op for the day.
3. **Acquire lock.** Write `audio_root/<book>/.lock`. If lock exists and is fresh (< 4 minutes old), abort this tick. If stale, take over.
4. **Genre probe** (first run only). LLM classifies the book into `non-fiction` / `fiction-biography` / `lyrical` and writes `<book>.metadata.json`.
5. **Extract & split.** Parse the ebook into chapters. PDF: try `pdftotext` first; if avg < 100 字/页 → OCR via `tesseract` (zh). EPUB: parse `nav.xhtml` / `toc.ncx`. If chapter detection fails, LLM scans the first ~5 pages to find chapter headings.
6. **Pick next segment.** Read `<book>.progress.json` → resume from `last_chapter + 1, segment 0`. Estimate remaining daily quota (≈ 20 min target − already-produced today). Continue chapter-by-chapter until quota fills or book completes.
7. **Summarize.** Send chapter text + genre-specific prompt (see `templates/prompts.md`) to the LLM. Hard rules: 400-1500 字 adaptive; verbatim quotes ≤ 3; markdown forbidden; digits spoken as 中文; opening禁用 "此外/综上"; closing hook required.
8. **Force-split long output.** If summary > 15 min TTS estimate → split on sentence boundaries into ≤15 min segments. Each segment is independently summarized (not just truncated) for TTS continuity.
9. **Synthesize.** Edge TTS (`zh-CN-XiaoxiaoNeural`) renders each segment to MP3. Verify with `afinfo` and report byte/duration.
10. **Write outputs.** Name audio `<book-slug>_第<NN>章_<chapter-title-slug>.mp3` (e.g. `底层逻辑_第01章_是非对错的底层逻辑.mp3`). `<NN>` is zero-padded for stable sort. The number is the **book chapter number** (skips prologue/TOC/序言/前言/简介/致谢 — only counts substantive chapters), `<chapter-title-slug>` is the original chapter title slugified. Append entry to `transcript.json` (segment → `{start_sec, text}`). Move progress pointer. Append JSONL line to `run.log`. Drop `.lock`.
11. **Deliver.** Compose Feishu card (see Delivery section) and post to Home channel. Each chapter MP3 attached as `MEDIA:...`. Card includes progress bar `已完成 N/总章`.
12. **Save transcript to Obsidian.** Mirror the chapter summary text into the user's Obsidian vault at `学习/听书/<book_title>/<chapter_title>.md` so the user can grep/review later without playing audio. Use `scripts/save_to_obsidian.sh` — see "Obsidian sync" section for details. This step runs after Feishu delivery; failure here does NOT block delivery (best-effort).

## Obsidian sync (always-on, best-effort)

Every produced chapter is mirrored to the user's Obsidian vault under `学习/听书/<book-title>/<chapter-title>.md`. Use the bundled script:

```bash
scripts/save_to_obsidian.sh "<book_title>" "<chapter_title>" "<summary_txt_path>" \
  author="..." chapter_num=1 produced_at="2026-08-13T07:02:00+08:00" \
  duration_sec=544.992 mp3_filename="..." summary_chars=2272 \
  mp3_path="<absolute path to MP3>" \
  book_full_title="<human-readable full book name, e.g. '底层逻辑：看清这个世界的底牌'>" \
  source="..." tags="[听书, ...]" \
  voice="zh-CN-XiaoxiaoNeural" rate_chars_per_sec=4.17
```

Notes:
- Requires Obsidian to be running locally (the `obsidian` CLI targets a live instance). If Obsidian is closed, the script logs a warning and exits non-zero — cron continues, Feishu delivery already happened.
- Folder `学习/听书/<book>/` is auto-created via `obsidian eval app.vault.adapter.mkdir(...)` if missing.
- YAML frontmatter includes: `title, book, book_full_title, author, chapter_num, produced_at, duration_sec, mp3_filename, mp3_path, summary_chars, source, tags, voice, rate_chars_per_sec, created`.
- Filename uses the **actual book chapter title** (e.g. "第1章 是非对错的底层逻辑.md"), NOT a slugified form — readability in Obsidian's file tree matters more than URL safety.
- For merged-chapter runs (multiple EPUB subsections combined into one audio, e.g. Ch01 v2 covering 4 subsections), still use the **parent chapter title** as the filename. The `source` frontmatter field can note the merge scope.
- `book_full_title` (human-readable full book name) is **distinct from** `book` (filesystem folder slug like "底层逻辑"). Pass it as a kv pair so the index page can group chapters by the proper full title. Falls back to `book` then folder name if missing.

## Index page (always-on, best-effort)

Every chapter save triggers a rebuild of `学习/听书/听书.md` via `scripts/rebuild_obsidian_index.sh`. The index:
- Reads the YAML frontmatter of every `学习/听书/<book>/*.md` (no filesystem ↔ progress.json mapping required, so the index is robust to slug changes)
- Groups chapters by `book_full_title` (full human name), falling back to `book` then folder name
- For each book: shows author, chapter count, total runtime, total summary char count, last updated date
- Lists chapter wikilinks with display text `Ch<NN> · <original chapter title>`
- Uses `app.vault.adapter.write()` via `obsidian eval` (not `obsidian create`) to avoid auto-rename conflicts on name collisions
- Content is JSON-escaped via `scripts/encode_for_obsidian.py` to preserve UTF-8 bytes and newlines through bash argument passing

## Failure handling

| Failure | Action |
|---|---|
| LLM summary fails | Retry 2× (10s, 30s). On 3rd fail, mark segment `failed` in progress file, emit "Ch3 摘要失败，明日重试" in card, continue with other chapters. |
| TTS fails | Same retry policy. On hard fail, drop the segment from delivery list, log to `run.log`, alert in card. |
| Chapter text empty after extraction | Mark chapter `skipped`, advance to next, log warning. |
| Book produces 0 segments for 3 consecutive days | Transition to `dead-letter` state. Stop auto-scanning for 7 days. Emit one Feishu alert. After 7 days, retry once. |
| Lock file stale > 4 min | Assume previous tick crashed; take over after logging a warning. |
| **Provider fully unavailable** (LLM API returns 429 / 5xx / connection error for ALL configured providers — primary + fallback) | Detect at the first summarizer call: if retry budget (2× with 10s/30s backoff, per the single-chapter policy) is exhausted AND the error is a provider-level failure (HTTP 429/5xx, `ConnectionError`, `Timeout`, `RuntimeError: HTTP 429`, etc.) rather than a per-chapter issue (bad text, empty extraction), treat the whole tick as **silent** — emit `[SILENT]` and write a single-line warning to `run.log`. Do NOT raise to the scheduler; do NOT emit a Feishu failure card. Next tick (24h later) will retry automatically. This is a class-A failure (infrastructure), distinct from class-B (single-chapter content) — they must not share the same escalation path. |

## Delivery format (Feishu card)

```markdown
📚 **今日听书：《<书名>》 Ch<N>–Ch<M>（约 <X> 分钟）**

- **Ch<N>**：<一句话概要> · 关键词：<kw1>、<kw2>
- **Ch<M>**：<一句话概要> · 关键词：<kw1>、<kw2>

进度：<已完成>/<总章> ▓▓▓▓▓░░░░░ 50%

📎 附件见下方音频消息
```

Each chapter MP3 attached via `MEDIA:${HOME}/Documents/media/audiobook/audio/<book>/<book-slug>_第<NN>章_<chapter-title-slug>.mp3`.

## Manual commands

The user can interrupt the daily schedule with these natural-language intents (the skill should recognize):

- **"今天讲 Ch<N>"** — bump a specific chapter to today, regardless of progress pointer
- **"换讲《<书名>》"** — switch the active book for today's tick
- **"重做 Ch<N>"** — re-summarize and re-synthesize a previously-produced chapter (overwrites after confirm)
- **"暂停《<书名>》"** — mark book `paused`; cron ignores until resumed
- **"完成《<书名>》"** — manually mark a book complete (skip remaining chapters)

## Cron registration

The skill is meant to run on a daily cron at 06:30 local time. To register (see `scripts/install_cron.sh`):

```bash
hermes cron add \
  --name "summary-audiobook daily tick" \
  --schedule "30 6 * * *" \
  --prompt "<see scripts/install_cron.sh for the canned prompt>" \
  --deliver origin \
  --skills summary-audiobook
```

The cron prompt must be self-contained — it runs in a fresh session with no chat history. It should:

1. Load this skill
2. Run the tick algorithm
3. Compose and send the delivery card

## Verification

After install, run:

```bash
hermes skill view summary-audiobook   # readiness_status must be "available"
ls ~/.hermes/skills/summary-audiobook/  # must contain SKILL.md, templates/, scripts/, references/
bash ~/.hermes/skills/summary-audiobook/scripts/preflight.sh   # checks deps: pdftotext, tesseract, edge-tts, jq
```

## Files

- `SKILL.md` — this file
- `templates/prompts.md` — three genre-specific summarizer prompts (non-fiction / fiction-biography / lyrical)
- `scripts/preflight.sh` — dependency check
- `scripts/install_cron.sh` — cron registration helper
- `references/CONTEXT.md` — domain glossary (ubiquitous language)
- `references/docs/adr/0001-summary-style-narration.md` — why summary, not verbatim
- `references/docs/adr/0002-genre-adaptive-voice.md` — why three prompt templates, not one
- `references/docs/adr/0003-local-inbox-as-primary-input.md` — why local inbox, not URL-only