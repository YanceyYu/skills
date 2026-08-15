# daily-news-briefing

> 每天早上 7 点，自动整理当天的 AI + 财经新闻，生成 5+ 分钟主播腔语音简报，投到飞书。

## 这是什么

一个跑在 cron 上的"每日资讯简报机器人"。每天早晨你醒来时，飞书已经收到：

1. 一段 5+ 分钟的语音 MP3（主播腔，1200-1500 字，节奏适合通勤路上听）
2. 一段完整文字简报（按"开场 → AI 板块 → 财经板块 → 结尾"组织，带具体公司名/数字/数据源）

简报内容来自 36 氪 / 华尔街见闻 / 财联社 / IT 之家四站头条，全部真实可点击 URL（不编造任何资讯）。

## 它解决什么场景

- ☀️ **早晨被动接收**：不用刷新闻 app，飞书自动推过来
- 🎙️ **通勤路上听**：起床 + 通勤 30 分钟，刚好吃完一份简报
- 📊 **结构化整理**：所有新闻按"热门头条 / 融资 / 财报 / 模型 / 应用"分类，不用自己梳理
- 🔗 **可溯源**：每条新闻带原始链接，想深挖可以点过去

## 不解决什么

- ❌ **不是深度分析** —— 这是早报，定位 5 分钟带过当天关键事件。要深挖自己去读原文
- ❌ **不覆盖所有行业** —— 只做 AI + 财经。要科技全行业 / 体育 / 娱乐请用其他简报
- ❌ **不持久存档** —— 7 天前的简报会被自动清理（避免磁盘膨胀）。重要内容请自己保存

## 工作流（每天 7:00 的 tick）

```
[tavily API]                  [LLM provider]                [edge-tts]                [飞书 Home]
    │                              │                            │                          │
    └─ search ──────────────────▶ │                            │                          │
                                   │ summarize (1200-1500字) ──▶│                          │
                                   │                            │ render MP3 ──────────────▶ │
                                   │                            │                          │
                                   │ post text + media_tag ───────────────────────────────▶ │
                                   │                            │                          │
                                   ▼                            ▼                          ▼
                          [Tavily 失败时降级]                [~/.hermes/audio_cache/]   [Home 频道]
                          直接 curl 4 站首页                    [或 ${AUDIO_OUTPUT_DIR}/]   [用户手机]
                          snapshot 抓前 20 条
```

## 关键技术决策

### 字数下限硬钉

不管 LLM 多懒，**最少 1200 中文字**。短于这个数 = 简报不合格。这是抗 LLM 缩水的硬钉子，不是偏好。

### TTS 速率容差

按中文 c/s 计：

| 稿子类型 | 速率 | 时长/字数 |
|---|---|---|
| 纯叙述 | 4.5-5.3 c/s | ~0.2-0.22 sec/字 |
| 数值密集（≥5% 数字 / 百分比 / 英文术语） | **3.38-3.95 c/s** | ~0.25-0.3 sec/字 |

**数值密集稿**（几乎所有财经稿都满足）必须把字数目标提到 1500-1700 才能稳定达到 5 分钟。短于 1500 字会跌出 5 分钟。

### Tavily 降级

`TAVILY_API_KEY` 通常在 cron 环境里没配 —— 这是常态，不是异常。脚本会自动降级到浏览器直接抓 4 站首页，不重试。

## 配置

通过环境变量：

| 变量 | 默认值 | 说明 |
|---|---|---|
| `AUDIO_OUTPUT_DIR` | `${HOME}/Documents/media/news/` | 简报 MP3 永久存档目录 |
| `TAVILY_API_KEY` | （无） | 可选，配了就不用降级到浏览器抓取 |

## 安装到 Hermes

```bash
git clone https://github.com/YanceyYu/skills.git ~/.hermes/skills/yanceyyu-skills
```

Hermes 会自动加载 `skills/daily-news-briefing/SKILL.md`。

注册 cron（每日 7:00）：

```bash
hermes cron create \
  --name "每日AI与金融资讯简报" \
  --schedule "0 7 * * *" \
  --prompt "<见 SKILL.md 的 prompt 模板>" \
  --deliver origin
```

或者参考仓库里 cron 注册脚本。

## 依赖

```bash
brew install jq
pip install edge-tts
# Tavily key（可选）
export TAVILY_API_KEY="tvly-..."
```

> **依赖检查**：本 skill 没有 `preflight.sh`——依赖是 LLM 调用 + Edge TTS + feishu 投递。`summary-audiobook` 的 `preflight.sh` 不适用于本 skill。第一次 cron tick 跑时如发现缺依赖，按错误提示补装即可。

## 详细文档

- [SKILL.md](./SKILL.md) —— skill 完整描述（Hermes 加载格式）
- [references/web-search-queries.md](./references/web-search-queries.md) —— Tavily 降级后的搜索 query 模板
- [references/browser-url-extraction.md](./references/browser-url-extraction.md) —— 4 站 snapshot-only 路径
- [references/china-network-fallback-sources.md](./references/china-network-fallback-sources.md) —— 国内网络环境下的数据源选择
- [references/script-length-tuning-2026-07-25.md](./references/script-length-tuning-2026-07-25.md) —— 加长版字数 / 速率容差的校准记录
- [references/maintenance-patterns.md](./references/maintenance-patterns.md) —— 三个可复用的运维模式
- [references/short-briefing-quality-control-2026-07-14.md](./references/short-briefing-quality-control-2026-07-14.md) —— 短版质量控制经验