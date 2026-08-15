# Local inbox as primary input path

The skill scans `${HOME}/Documents/media/audiobook/book/` for new ebooks. Each book lives in a one-level subdirectory named after the book. Feishu conversation uploads are a secondary path that funnels into the same directory structure.

## Context

Several options were considered for how the user gets an ebook into the skill:

- Feishu conversation upload only — mobile-friendly but requires the upload pipeline to handle 50MB+ PDFs reliably and breaks offline.
- URL only — no local ownership, breaks if link dies.
- Local inbox only — simplest, offline-first, but requires the user to copy files in.

The user explicitly chose the local inbox path with the directory `${HOME}/Documents/media/audiobook/book/` and output `${HOME}/Documents/media/audiobook/audio/<书名>/`. The inbox is the source of truth; chat uploads are a convenience layer that writes to the same location.

## Decision

```
book_root  = ${HOME}/Documents/media/audiobook/book/
audio_root  = ${HOME}/Documents/media/audiobook/audio/
```

Layout per book:

```
book_root/<book-title>/
  source.pdf | source.epub
audio_root/<book-title>/
  chapter-01.mp3
  chapter-02.mp3
  ...
  <book-title>.progress.json
  <book-title>.metadata.json   (genre, detected_at, source_hash)
  run.log                      (append-only JSONL)
  transcript.json              (chapter → segments → {start_sec, text})
```

The skill scans `book_root/` for new/modified subdirectories each cron tick. Subdirectory name = book title (slugged). The skill never deletes from `book_root/`; lifecycle of source files is the user's responsibility.

## Consequences

- The user can drag-and-drop via Finder; no special tooling needed.
- Backup strategy is just `rsync` of the audio_root; source files can live wherever.
- Subdirectory naming becomes the canonical book identifier — collisions (two books slugged the same) fail loudly and require user disambiguation.
- Adding a new book is a Finder operation; the cron picks it up at next 6:30 tick with no command-line interaction needed.