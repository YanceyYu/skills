# summary-audiobook

> 把电子书（PDF / EPUB）变成通勤路上能听的摘要 MP3，每天一章，自动投到飞书。

## 这是什么

读电子书快，但**通勤时**读不了。原文朗读又太长 —— 一本《底层逻辑》46 章全文播完要 30+ 小时。

这个 skill 做的是**摘要式听书**：

1. 扫描你电脑上的 `book_root/` 文件夹，发现新电子书
2. 用 `pdftotext` 或 EPUB 解析器抽章节文本
3. 按章节调 LLM 生成 1000-4000 字的中文摘要（不同流派用不同模板：非虚构主播腔 / 小说对话式 / 抒情散文腔）
4. 用 `edge-tts`（zh-CN-XiaoxiaoNeural）合成 MP3
5. 验证音频时长，落盘到 `audio_root/<书名>/`
6. 写进度到 `<书名>.progress.json`，明天自动续下一章
7. **投递**：飞书卡片 + MP3 附件
8. **同步**：把摘要文本写到 Obsidian vault 的 `学习/听书/<书名>/第 N 章 <标题>.md`
9. **索引**：重建 `学习/听书/听书.md` 索引页（按书名分组，章节 wikilink）

## 它解决什么场景

- 📚 **通勤听书**：每天 20 分钟一节，听完一节自动续下一节 —— 不是原文朗读，是有结构、有钩子、能让你第二天想起来"昨天讲了什么"的有声摘要
- 🔖 **可检索的笔记**：听完想翻回去复习某段？不用拖进度条，直接在 Obsidian 搜章节名就能找到当时的摘要 + 关键数据 + TTS 时长
- 📤 **被动接收**：不用手动触发，cron 6:30 自动跑，今天该讲什么讲什么
- 🔄 **抗失败**：API 限流 / 单章失败 / 整本书 extract 失败都有降级路径，cron 失败了不会让你当天啥也听不到

## 不解决什么

- ❌ **不是原文朗读** —— 这是设计选择。要听原文你应该用 Speechify / 有声书平台
- ❌ **不主动选书** —— 你的书库放什么它就讲什么，由你来决定优先级
- ❌ **不做翻译** —— 英文书目前不支持（skill 只用了中文 LLM 摘要 + 中文 TTS）

## 工作流（一天 6:30 的 tick）

```
[book_root/]                          [audio_root/]
  ├ 底层逻辑.epub                       └ 底层逻辑/
  ├ 小岛经济学.epub                         ├ 底层逻辑_第01章_...mp3
  └ ...                                     ├ chapters/
                                            │   ├ chapter-01..46.txt
                                            │   └ chapter-04-summary.txt
                                            ├ chapters/                ← 缓存章节文本
                                            ├ .lock                    ← tick 锁
                                            ├ *.progress.json          ← 每本书进度
                                            ├ transcript.json          ← 全部 segment
                                            └ run.log                  ← JSONL 操作日志
```

每 tick：
1. 扫 book_root，找到 metadata + 进度 > 0 的书
2. 按日期 hash 选今天该讲哪本
3. extract 下一章（章节文本会缓存，没变就不重抽）
4. LLM 摘要（2000 字上下，4.5 c/s 左右速率）
5. TTS 合成（9-15 分钟音频，取决于章节长度）
6. 写 progress、transcript、run.log
7. 投递飞书
8. 同步 Obsidian
9. 重建索引页

## 配置

通过环境变量覆盖默认路径：

| 变量 | 默认值 | 说明 |
|---|---|---|
| `BOOK_ROOT` | `${HOME}/Documents/media/audiobook/book` | 电子书 inbox 目录 |
| `AUDIO_ROOT` | `${HOME}/Documents/media/audiobook/audio` | 音频 + 进度文件输出目录 |
| `OBSIDIAN_VAULT_DIR` | macOS iCloud 默认路径 | Obsidian vault 根目录 |

## 安装到 Hermes

```bash
git clone https://github.com/YanceyYu/skills.git ~/.hermes/skills/yanceyyu-skills
```

Hermes 会自动加载 `skills/summary-audiobook/SKILL.md`。

或者手动跑：

```bash
bash skills/summary-audiobook/scripts/install_cron.sh
```

注册一个每日 6:30 的 cron tick。

## 依赖

```bash
brew install poppler tesseract jq ffmpeg   # pdftotext, tesseract, jq, afinfo
pip install edge-tts
```

`bash skills/summary-audiobook/scripts/preflight.sh` 会检查所有依赖。

## 详细文档

- [SKILL.md](./SKILL.md) —— skill 完整描述（Hermes 加载格式）
- [references/CONTEXT.md](./references/CONTEXT.md) —— 领域术语表
- [references/docs/adr/](./references/docs/adr/) —— 三个架构决策记录
  - 0001: 为什么做"摘要式"而不是"原文朗读"
  - 0002: 为什么分三种文体模板而不是一种
  - 0003: 为什么用本地 inbox 而不是云盘