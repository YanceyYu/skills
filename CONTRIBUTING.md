# Contributing

Thanks for your interest. This repo is small and personal — most contributions will be bug fixes, doc improvements, or new skills that fit the same monorepo pattern.

## Workflow

1. Fork this repo on GitHub.
2. Create a branch: `git checkout -b fix/something-or-other`
3. Make your changes.
4. Run `bash bin/privacy-scan.sh` locally to confirm no personal data leaked into your diff.
5. Push: `git push origin fix/something-or-other`. The pre-push hook runs `privacy-scan.sh` automatically and will refuse the push if patterns are matched.
6. Open a PR against the `dev` branch (not `main`). The author reviews and merges.

## Branch conventions

- `main` — reviewed stable. Public-facing tag source.
- `dev` — pre-release integration. Default PR target.
- `feature/*`, `fix/*` — your branches. Squash-merge to `dev`.

## Adding a new skill

Drop a new directory under `skills/<your-skill-name>/` with at minimum:
- `SKILL.md` (Hermes contract: frontmatter + body)
- `scripts/` (any executable code)
- `references/` (methodology docs, optional)

Then add a row to the table in `README.md`.

## Privacy is non-negotiable

This is the **only** hard rule for contributions. The privacy scan blocks:

- Personal paths (`/Users/<you>/`, `/home/<you>/`)
- Feishu / Slack / Discord chat IDs
- Real email addresses (use `noreply` addresses or env vars)
- Any API keys / tokens (env vars only)
- First-person narration about the author's daily routine

If your PR needs an absolute path or credential, set it via env var (`$BOOK_ROOT`, `$AUDIO_OUTPUT_DIR`, `$OBSIDIAN_VAULT_DIR`, etc.) and document the env var in your skill's `SKILL.md`.

## Style

- Match the existing tone in each skill's `SKILL.md` — terse, action-oriented, no marketing prose.
- Shell scripts: `set -euo pipefail` at the top, use `trash` instead of `rm` for recoverable deletes, prefer NUL-delimited `find -print0` for paths with spaces.
- Python scripts: 3.10+ syntax OK, no type hints required but encouraged.