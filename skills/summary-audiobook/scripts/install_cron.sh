#!/usr/bin/env bash
# install_cron.sh — register the 06:30 daily summary-audiobook tick with Hermes cron.
#
# The cron prompt loads this skill and runs the tick algorithm in a fresh agent
# session. The agent produces the summary (LLM), generates TTS audio (edge-tts),
# and delivers to the user's Home channel.
#
# Run once after install: bash scripts/install_cron.sh
set -euo pipefail

PROMPT='你是 summary-audiobook skill 的每日 6:30 cron tick 执行 agent。

按 ~/.hermes/skills/summary-audiobook/SKILL.md 描述的完整流程跑这一轮：

1. 扫描 ${HOME}/Documents/media/audiobook/book/ 下的所有 .epub / .pdf 文件（layout A 平铺 + layout B 子目录）
2. 对每本书：
   a. 读 <book-slug>.progress.json（如存在）拿到 last_chapter_completed 和 last_produced_date
   b. 如果今天已经产出过 → silent 退出（这一步保证一天只产 1 段）
   c. 否则算下一章：默认 last_chapter + 1，跳过"序言/目录/前言/简介/致谢"等非正文
3. 抽章节文本：直接调 ~/.hermes/skills/summary-audiobook/scripts/extract_epub.py <path> <chapters_dir>
   （这个脚本会复用 chapters/ 目录里已抽好的 .txt，不会重复抽）
4. LLM 摘要（按 ~/.hermes/skills/summary-audiobook/templates/prompts.md 的文体模板）：
   - non-fiction → 主播讲书腔（A）
   - fiction-biography → 对话式（B）
   - lyrical → 抒情腔（C）
   文体探测在 metadata.json 缺失或 genre_pending=true 时跑一次：让 LLM 看一个样本章节输出 non-fiction / fiction-biography / lyrical 之一
5. TTS 合成：edge-tts --voice zh-CN-XiaoxiaoNeural --text <摘要> --write-media <output_path>
   - 输出文件名格式：<book-slug>_第NN章_<chapter-title-slug>.mp3 （NN 是书的正文章节编号，零填充）
   - 输出路径：${HOME}/Documents/media/audiobook/audio/<book-slug>/<book-slug>_第NN章_<title>.mp3
6. afinfo 验证音频时长（中文字数 / 5 c/s 估算 ≥ 200 秒 < 600 秒）
7. 更新 <book-slug>.progress.json：写入 produced_chapters 条目，更新 last_chapter_completed = NN，写 last_produced_date = 今天
8. 投递到 Feishu Home 频道（卡片格式见 SKILL.md Delivery 段），章节 MP3 作为 MEDIA: 附件
9. 不阻塞：单章失败 → 跳过该书今天，明天再试；整本书 extract 失败 → Feishu 发警示
10. 完成后输出本 tick 摘要（选中的书、章节、字数、音频时长），作为 cron 投递的最终响应
11. Obsidian 同步（必跑，best-effort，不阻塞）：投递完成后调用 ~/.hermes/skills/summary-audiobook/scripts/save_to_obsidian.sh 把摘要文本写入 vault 的 学习/听书/<book_title>/<chapter_title>.md
    - 调用方式见 SKILL.md 的 "Obsidian sync" 段
    - frontmatter 至少包含：author, chapter_num, produced_at, duration_sec, mp3_filename, mp3_path, summary_chars, source, tags, voice, rate_chars_per_sec, book_full_title
    - **book_full_title 用人类可读的书名全称**（如 "底层逻辑：看清这个世界的底牌"），不是文件系统 slug——索引页用它显示书名
    - 如果 Obsidian 没运行导致同步失败 → 在 cron 响应里追加一句警告，不算 fatal
12. 重建索引页（必跑，紧接 Obsidian 同步）：调用 ~/.hermes/skills/summary-audiobook/scripts/rebuild_obsidian_index.sh 重新生成 学习/听书/听书.md
    - 索引页会按书名全称分组（H2），列出每本书的章节 wikilink、进度、累计时长
    - 即使 Obsidian 没运行（Obsidian 必须开着），也跳过这步，不算 fatal
    - 注意 book_full_title 必须先正确写入章节 .md 的 frontmatter，索引页才能读到全称

如果所有书今天都已产出过 → silent 退出，不投递任何内容。'

hermes cron create \
  --name "summary-audiobook daily tick" \
  --schedule "30 6 * * *" \
  --deliver origin \
  --skill summary-audiobook \
  "$PROMPT"

echo "Cron registered. Verify with: hermes cron list | grep summary-audiobook"