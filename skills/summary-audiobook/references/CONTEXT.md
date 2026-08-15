# summary-audiobook

Ebook → summary-style audiobook pipeline. Runs daily, picks books from a local inbox, summarizes each chapter via LLM, and delivers per-chapter MP3 attachments to the user's chat. The core idea is **summary-style listening**, not verbatim narration — the audio sounds like a knowledgeable host explaining the book, not an ebook reader app.

## Language

**Inbox**:
The local directory the skill scans for new ebook files (PDF / EPUB). Files dropped here by the user are auto-detected on the next cron tick.
_Avoid_: watch folder, input folder, source

**Audiobook output**:
The per-book subdirectory under `<output_root>/<book-title>/` where chapter MP3s, transcript JSON, progress, and run logs are written. Immutable once written; later runs append, never overwrite.
_Avoid_: cache, output dir, library

**Segment**:
The atomic unit of audio — either a whole chapter's summary, or a forced slice of a long chapter (>15 min). Every segment becomes exactly one MP3 + one entry in the chapter JSON transcript.
_Avoid_: chunk, slice, block, episode

**Summary-style narration**:
The audio is not the book read aloud. It is an LLM-generated summary in a host voice — third-person guided ("this chapter we see..."), adapted by genre (lecturing tone for non-fiction, conversational for fiction, lyrical for essays). Verbatim quotes (≤3 per chapter) and key data points are preserved; the rest is paraphrased.
_Avoid_: TTS, narration, audiobook mode, read-aloud

**Progress file**:
`<book-title>.progress.json` per book. Records which chapters are done, total runtime produced, and current status. Sole source of truth for resume after crash or interruption.
_Avoid_: state file, checkpoint, ledger

**Dead-letter state**:
When a book fails to produce any audio for 3 consecutive days, it transitions to `dead-letter`. The skill stops auto-scanning it for 7 days and emits a Feishu alert. After 7 days it retries once; persistent failure requires manual unblock.
_Avoid_: failed, broken, poisoned

**Genre**:
Per-book classification detected once on first run, cached in metadata: `non-fiction` (lecturing tone), `fiction-biography` (conversational tone), or `lyrical` (lyrical tone). Determines which prompt template the summarizer uses for every chapter in that book.
_Avoid_: style, voice, mode

**Daily quota**:
≈20 minutes of audio per day per book, measured in estimated TTS duration (chars / 5 c/s). One chapter may be one segment or many; segments are emitted until the quota fills or the chapter ends.
_Avoid_: budget, limit, target duration