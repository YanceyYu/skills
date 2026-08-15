# Summary-style narration, not verbatim TTS

The audio delivered to the user is an LLM-generated summary of each chapter in a host voice, not a literal read-aloud of the source text. This is the core design choice of summary-audiobook and is reflected in the skill name.

## Context

Generic "TTS an ebook" workflows produce audio that sounds like an ebook reader app reading the page. For long non-fiction (20万字+) this is impractical for daily commute listening and exposes every weakness of off-the-shelf TTS (pronunciation of jargon, awkward sentence flow, lack of narrative arc). The user explicitly asked for "提炼性的总结" — listening that compresses and explains rather than reads.

## Decision

Per-chapter pipeline:

1. LLM summarizes the chapter into 400-1500 中文字 depending on chapter length (see ADR-0002 for adaptive rules).
2. Summary is rewritten in a **host voice** (lecturing / conversational / lyrical) determined by the book's genre (cached once).
3. Up to 3 verbatim quotes and key data points are preserved verbatim; everything else is paraphrased.
4. Edge TTS (zh-CN-XiaoxiaoNeural) speaks the summary.

## Consequences

- The user gets ~20 minutes/day of meaningfully compressed content, not a 4-hour dump.
- The output is not a substitute for reading — it's a companion layer.
- LLM cost is non-zero per chapter but bounded (one short summarization call per chapter).
- Hallucination risk: the LLM may introduce factual errors. Mitigated by retaining verbatim quotes for the load-bearing claims and a hard rule that the summary must not introduce facts absent from the source.