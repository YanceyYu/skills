# Maintenance Patterns for daily-news-briefing

Reusable patterns for editing/extending this skill (and any other user-local Hermes skill that uses cron + scripts + paths). Three techniques cover path-anchoring, script-wrapping, and prompt recovery.

---

## Pattern 1 — Path / output-location anchor (centralized variables in skill docs)

**Problem.** A skill like `daily-news-briefing` originally had the audio path `~/.hermes/audio_cache/tts_YYYYMMDD_HHMMSS.mp3` repeated ~46 times across `SKILL.md` (in historical example paragraphs + method descriptions) and in the cron prompt. Changing the path required editing 46+ places — high risk of missing one.

**Fix.** Single editable anchor in the SKILL.md body. History paragraphs that cite the old path stay untouched (they're evidence), but every **future-oriented** mention routes through the anchor.

```markdown
## 路径约定  (anchor — edit ONLY this block to relocate outputs)

- AUDIO_OUTPUT_DIR = ${HOME}/Documents/media/news/
- File naming: news-YYYYMMDD.mp3
- Invocation: text_to_speech(text, output_path="${AUDIO_OUTPUT_DIR}/news-YYYYMMDD.mp3")
- media_tag shape: MEDIA:${HOME}/Documents/media/news/news-YYYYMMDD.mp3

历史实测段落里的 `~/.hermes/audio_cache/...` 引用**保持不动**——那些是当时实际发生的文件名记录，改了等于造假。
```

**Why "历史不动" matters.** `daily-news-briefing` doubles as a TTS-rate audit log — its SKILL.md contains dated c/s observations, each citing the audio file path from that day. Replacing those paths would falsify the historical record.

**Generalize.** Any time a skill mentions an output location both as (a) "where new outputs go" and (b) "this is where output X went on date Y", split into one anchor (a) and history block (b). Don't try to refactor history.

---

## Pattern 2 — Skill-script + Hermes-scripts/ wrapper

**Problem.** `hermes cron create --script <path>` requires the script to live under `~/.hermes/scripts/`. But the canonical cleanup logic is part of `daily-news-briefing` skill — it must travel with the skill (when the skill is moved, deleted, or ported, the script should go with it).

**Fix.** Two-file pattern:

```
~/.hermes/scripts/cleanup_daily_news_output.sh    (wrapper, ~13 lines, hardlink-free)
  └─ exec $HOME/.hermes/skills/<cat>/<skill>/scripts/cleanup_output.sh    (logic, ~50 lines)
```

Wrapper does one thing: `exec <skill-script> "$@"`. All real logic lives in the skill's `scripts/` subdir. Single source of truth: the skill. Wrapper is just a path-bridge to satisfy Hermes's cron constraint.

**Skill-script must be `chmod +x` and the wrapper must sanity-check it** (`[[ -x "$SCRIPT" ]] || exit 1`) so a moved/deleted skill doesn't silently no-op the cron.

**Why not just symlink?** Symlinks break when the skill is moved; wrapper is explicit and traceable in logs.

---

## Pattern 3 — Recovering a cron job's full prompt

**Problem.** `hermes cron edit` accepts `--prompt` but doesn't have a `--show` subcommand. To update a job's prompt you need to know the current prompt — but `hermes cron list` only shows schedule/name/last_run, not the prompt body.

**Fix.** Every cron run writes a full transcript (including the prompt) to `~/.hermes/cron/output/<job_id>/<YYYY-MM-DD_HH-MM-SS>.md`. The latest file in that dir contains the prompt verbatim under `## Prompt`. To safely edit:

```bash
# 1. Locate latest run
LATEST=$(ls -t ~/.hermes/cron/output/<job_id>/ | head -1)
# 2. Extract current prompt
sed -n '/^## Prompt$/,/^## Response$/p' ~/.hermes/cron/output/<job_id>/"$LATEST" \
  | sed '1d;$d' > /tmp/current_prompt.txt
# 3. Edit /tmp/current_prompt.txt with patch/write_file
# 4. Re-apply
hermes cron edit <job_id> --prompt "$(cat /tmp/current_prompt.txt)"
```

**Bonus sanity check.** After edit, immediately re-extract from the same `latest.md` (it won't reflect the new prompt until next tick — it captures the prompt that *ran*). Verification instead: run a tick manually with `hermes cron run <job_id>` and check the new tick's `## Prompt` block.

**Don't try to use `hermes cron show`.** It doesn't exist. Subcommands are: `list, create, add, edit, pause, resume, run, remove, rm, delete, status, runs, history, notepad, tick`.

---

## Anti-patterns (don't do)

- **`execute_code` from cron context.** Returned `BLOCKED: ... cron jobs run without a user present` even when running in an interactive session — Hermes's safety wrapper can't tell the difference. Always use `terminal` + `write_file` for cron-related work.
- **`hermes cron edit` with positional `--prompt` AND `--schedule`.** The `--schedule` flag is rejected when you also pass `--prompt`. Schedule is **positional**, prompt is `--prompt`. Two separate calls if you need both.
- **`--script` with absolute or `~/...` path.** Hermes requires path **relative to `~/.hermes/scripts/`** — must be just `<filename>.sh`.
- **Trying to update `--prompt` from inside the cron.** The cron runs in a fresh session with no chat history. Any instructions to "remember to update the prompt" must go in the prompt itself OR be done in the outer session.

---

## Stagger cron schedules for related jobs

When you have N crons that touch overlapping resources, **stagger them by ≥15 minutes** to avoid lock contention, output race conditions, and confusing last_run timestamps:

```
0 7 * * *    daily-news-briefing        (writes today's .md output)
30 7 * * *   cleanup daily-news output  (deletes .md files >7 days old)
```

Same-hour runs compete for the same `~/.tick.lock` if any of them uses the new tick-locking mechanism, and same-minute runs make log forensics harder.

---

## Verification checklist for skill-edit sessions

Before announcing "done" on any skill modification:

- [ ] `skill_view(name="<skill>")` returns `readiness_status: "available"`
- [ ] `linked_files` lists all `references/`, `templates/`, `scripts/` paths actually created
- [ ] If a cron was modified: `hermes cron list | grep <job_id>` shows updated schedule / next run
- [ ] If a cron was created: `hermes cron runs <job_id>` doesn't error (will show last run after first tick)
- [ ] If paths changed: grep the OLD path across the skill dir — should appear only in historical/example blocks marked "保留不动"
- [ ] `chmod +x` set on any new `scripts/*.sh` files
- [ ] MEMORY.md updated if a user preference emerged (path conventions, retention windows, etc.)