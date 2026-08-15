# skills

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](./LICENSE)
![Skills: 2](https://img.shields.io/badge/skills-2-brightgreen)
![Cron-ready](https://img.shields.io/badge/cron-ready-orange)
![Feishu delivery](https://img.shields.io/badge/feishu--delivery-blue)
![TTS: edge-tts](https://img.shields.io/badge/TTS-edge--tts-purple)
![Language: 中文](https://img.shields.io/badge/language-中文-red)

由 [@YanceyYu](https://github.com/YanceyYu) 维护的 Hermes 兼容 skill 集合。把日常工作里"重复但有判断空间"的部分自动化掉，但保留关键时刻的人工介入。

**解决的问题**：

- 📰 **每天早晨自动整理 AI + 财经新闻**，5 分钟主播腔语音简报投到飞书 → [`daily-news-briefing`](./skills/daily-news-briefing/)（每日 07:00 cron）
- 🎧 **把 epub / pdf 电子书自动转成通勤可听的章节摘要 MP3**，每天一章，自动续 → [`summary-audiobook`](./skills/summary-audiobook/)（每日 06:30 cron）

两个 skill 都**自带隐私扫描**（`bin/privacy-scan.sh` + `.githooks/pre-push`），push 前自动拦截 PII / secrets / 飞书 chat ID。MIT license，Hermes 用户即装即用。

## 这是什么

一个 monorepo，装着几个独立可用的 Hermes skill。每个 skill 是一个独立的目录，含自己的 `SKILL.md`（agent 加载格式）、`scripts/`（可执行代码）、`references/`（方法论文档）。

适合这些场景：

- **想给自己的 agent 加新能力**，但不想从零写 —— 直接 clone 这个 repo，Hermes 会自动发现
- **想 fork / 改一个 skill** 适配自己的数据源或 LLM —— 每个 skill 是独立的，改一个不影响其他
- **想参考别人怎么写 Hermes skill** —— 这些都是带完整 preflight / cron / Obsidian 集成的真实生产用例

## 仓库里有什么

### Skill 索引（按触发时机分组）

#### ⏰ Cron 自动触发（不需要用户操作）

| Skill | 调度 | 解决什么 |
|---|---|---|
| [`summary-audiobook`](./skills/summary-audiobook/README.md) | 每日 06:30 | 把电子书（PDF / EPUB）变成通勤路上能听的摘要 MP3，自动续下一章 |
| [`daily-news-briefing`](./skills/daily-news-briefing/README.md) | 每日 07:00 | 每天早晨自动整理 AI + 财经资讯，发主播腔语音简报到飞书 |

两个 skill 都是 cron 触发 → 自己跑 → 自己投递。用户不需要手动操作，到时间看飞书就行。

#### 👆 用户主动触发（说出来才跑）

（暂无）

> 想加新 skill？详见 [CONTRIBUTING.md](./CONTRIBUTING.md) 的 "Adding a new skill" 段。

## 怎么使用

### 1. 克隆到 Hermes skills 目录

```bash
git clone https://github.com/YanceyYu/skills.git ~/.hermes/skills/yanceyyu-skills
```

Hermes 会自动发现 `skills/<name>/SKILL.md` 加载。如果你的 Hermes 配置需要不同的目录布局，建一个 symlink 指过去即可：

```bash
ln -s ~/.hermes/skills/yanceyyu-skills/skills/summary-audiobook ~/.hermes/skills/summary-audiobook
```

### 2. 跑依赖检查

`summary-audiobook` 有 `scripts/preflight.sh` 检查 PATH 工具、环境变量、目标目录是否就位：

```bash
bash skills/summary-audiobook/scripts/preflight.sh
```

`daily-news-briefing` 没有 preflight——它的依赖是 LLM 调用 + Edge TTS + feishu 投递，由 cron 任务自身在首次 tick 时按需报错并提示。

两个 skill 共同依赖：

- **LLM provider**：通过 `MINIMAX_API_KEY`（或你 provider 用的环境变量）+ `HERMES_BASE_URL` 配置
- **PATH 工具**：`edge-tts`、`jq`、`afinfo`、`pdftotext`、`tesseract`
- **飞书 chat ID**：配置成你自己的 Home 频道 ID（详见各 skill 的 `SKILL.md`）

`summary-audiobook` 额外需要：

- `BOOK_ROOT`：电子书 inbox 目录（默认 `${HOME}/Documents/media/audiobook/book`）
- `AUDIO_ROOT`：音频 + 进度文件输出目录（默认 `${HOME}/Documents/media/audiobook/audio`）
- （可选）`OBSIDIAN_VAULT_DIR`：要同步摘要到 Obsidian vault 才需要配

`daily-news-briefing` 额外需要：

- `AUDIO_OUTPUT_DIR`：简报 MP3 永久存档目录（默认 `${HOME}/Documents/media/news/`）
- （可选）`TAVILY_API_KEY`：配了就不用降级到浏览器抓取

### 3. 第一次手动跑一次（确认 OK 再注册 cron）

**先手动跑一次**，看输出是否符合预期：

```bash
# 模拟 summary-audiobook 当天的 tick
bash ~/.hermes/skills/yanceyyu-skills/skills/summary-audiobook/scripts/install_cron.sh --dry-run

# 模拟 daily-news-briefing 当天的 tick
bash ~/.hermes/skills/yanceyyu-skills/skills/daily-news-briefing/scripts/audit_tts_script.py \
  --input "$(cat some-test-news.md)"
```

跑成功 → 看飞书 Home 频道有没有收到 → 没问题再注册 cron：

```bash
hermes cron create \
  --name "summary-audiobook daily tick" \
  --schedule "30 6 * * *" \
  --skill summary-audiobook \
  --deliver origin

hermes cron create \
  --name "每日AI与金融资讯简报" \
  --schedule "0 7 * * *" \
  --skill daily-news-briefing \
  --deliver origin
```

每个 skill 的 `SKILL.md` 里有完整的 cron 注册脚本 / prompt 模板。

### 4. 验证 cron 在跑

```bash
hermes cron list | grep -E "summary-audiobook|daily-news"
hermes cron status <job_id>     # 看最近一次运行结果
hermes cron runs <job_id>       # 看历史 tick
```

### 5. 常用维护操作

```bash
# 手动重跑今天的 tick（覆盖当天产出）
hermes cron run <job_id>

# 暂停 cron
hermes cron pause <job_id>

# 删 skill（不会动 ~/.hermes/skills/ 里的目录，只是从加载列表移除）
hermes cron remove <job_id>
```

### 6. 故障排查

| 症状 | 检查 |
|---|---|
| cron 跑了但没收到飞书消息 | `hermes cron runs <job_id>` 看最近一条的 Response 段；`afinfo` 验证 MP3 文件确实生成了 |
| TTS 提示 API 限流 | `skill_view` 看对应 skill 文档；fallback 链可能没配 |
| Obsidian 同步失败 | 看 Obsidian 是不是开着（CLI 依赖 live instance），vault 路径是不是对的 |
| 音频时长不对（< 5 分钟或 > 20 分钟） | 看 skill 文档里的 c/s 容差表，按稿子类型（纯叙述 vs 数值密集）调字数目标 |

## 隐私保护

这个仓库**绝对不能**包含个人数据、API key、或绝对文件系统路径。`bin/privacy-scan.sh` 是一个可手动运行的扫描脚本（运行 `bash bin/privacy-scan.sh`），并通过 `.githooks/pre-push` 在 push 时自动执行——**自动执行需要先启用**：运行 `git config core.hooksPath .githooks` 一次。启用后，pre-push hook 会拦截任何匹配以下模式的提交：

- `/Users/<name>/` 或 `/home/<name>/` 路径
- 飞书 chat ID（`oc_*`）
- 邮箱格式字符串
- `sk-*` / `TAVILY_API_KEY=<value>` 形式的密钥
- 其他 PII 模式（详见 `bin/privacy-scan.sh`）

如果你的 fork 真的需要某个真实路径或凭据，请通过环境变量传递（`$BOOK_ROOT`、`$AUDIO_OUTPUT_DIR` 等），永远不要硬编码。

手动运行扫描：

```bash
bash bin/privacy-scan.sh
```

## 贡献 / 加新 skill

详见 [CONTRIBUTING.md](./CONTRIBUTING.md)。简短版：

- Fork → 新建分支 → PR（PR 默认目标 `dev`）
- 加新 skill：drop 一个目录到 `skills/<your-skill-name>/`，含 `SKILL.md` + `scripts/` + 可选 `references/`，然后在根 README 的 skill 索引表格加一行
- PR 会触发隐私扫描

## 许可证

[MIT](./LICENSE)。作者 [@YanceyYu](https://github.com/YanceyYu)。

## 🔍 Tags

`hermes-agent` · `ai-agent` · `claude` · `summarization` · `tts` · `cron` · `feishu` · `lark` · `ebook` · `audiobook` · `chinese-nlp` · `edge-tts` · `obsidian`

点任意 tag 进入 GitHub 同类项目搜索。