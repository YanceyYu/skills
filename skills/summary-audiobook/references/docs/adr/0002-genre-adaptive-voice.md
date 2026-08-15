# Genre-adaptive host voice

Each book's chapters are summarized using one of three host-voice templates, selected once on first run and cached in `<book>.metadata.json`:

- `non-fiction` → **lecturing tone** (得到 / 樊登 style, "本章我们看到……")
- `fiction-biography` → **conversational tone** ("你有没有想过……")
- `lyrical` → **lyrical tone** (slower cadence, image-led, no引导词)

## Context

A single fixed prompt template ("summarize this chapter") produces flat output that sounds the same for a technical treatise and a novel. The user explicitly asked for "听书不要按原文直接转换成文字，要有提炼性的总结" and for the voice to adapt to the source. Three distinct templates are cheap to author and easy to audit; per-book caching avoids paying the genre-detection cost on every chapter.

## Decision

On first encounter with a book, the skill asks the LLM to classify the book into one of the three genres based on a sample chapter. The result is cached. Every subsequent chapter uses that genre's prompt template.

Each template includes the same hard TTS-safety rules (no markdown symbols, digits spoken as 中文, 段间用换气连接词, no opener like "此外", hook sentence at end) but differs in opener phrases, sentence cadence, and quote density.

## Consequences

- The first chapter takes a few seconds longer (genre probe). Acceptable — paid once per book.
- Cached genre can become stale if the book shifts tone mid-read (rare for non-fiction, common for memoirs). Mitigated by allowing per-chapter override via manual command: "用对话腔重做 Ch7".
- The three templates must stay short and identical in structure so failures are easy to compare and debug.