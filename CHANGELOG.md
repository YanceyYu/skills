# Changelog

All notable changes to this repo are documented here. The format follows [Keep a Changelog](https://keepachangelog.com/), and this project adheres to [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Initial public release (pending)

First time this repo is published to GitHub. The two skills bundled here have been in personal use for several months; this is the first open-source release.

### Added
- `skills/summary-audiobook/` — ebook-to-audiobook pipeline (PDF/EPUB → LLM summary → edge-tts MP3 → Feishu)
- `skills/daily-news-briefing/` — daily AI + Finance news briefing cron
- `bin/privacy-scan.sh` — pre-push hook that blocks commits containing personal paths / secrets / chat IDs
- Top-level `LICENSE` (MIT), `README.md`, `CONTRIBUTING.md`, `.gitignore`

### Notes
- Initial visibility: **private**. Public-flip happens after a review period.
- The commit history of this repo starts at this initial release; per-skill development history that contains personal information stays in the author's private pre-publication archive.