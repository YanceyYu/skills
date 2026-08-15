# 实战记录：2026-08-12 run

> Tavily 单次重试后降级、WallStreetCN URL 重提取、财联社 ID 核验、CJK 字数压缩与 `afinfo` 质检——一次完整 cron run 的全过程。

## 关键事件

### 1. Tavily 单次重试后降级

- 本次 cron 启动时检测到 `TAVILY_API_KEY` 未配置（这是常态，不是错误）
- 按 SKILL.md 规范：执行一次最小搜索探针 → 凭据缺失 → **只做一次重试** → 立即切换公共来源浏览（`browser_navigate` 抓四站首页）
- 节省了多次重试的 token 开销

### 2. WallStreetCN URL 重提取

- snapshot 拿到的部分 wallstreetcn URL 是 truncated 占位符（不完整）
- **重提取策略**：直接调用 `browser_navigate` 单篇文章 URL 拿到完整 `https://wallstreetcn.com/articles/<id>` 形式
- 这次发现：snapshot-only 路径虽然够用，但单篇文章补充能拿到更精确的发布时间戳

### 3. 财联社 ID 核验

- cls.cn snapshot 给出 `https://www.cls.cn/detail/<id>` 形式的 URL
- **核验动作**：对每条 cls 文章用 `browser_console expression='document.title'` 拿真实标题，与 snapshot 文本对照
- 发现 1-2 条 snapshot 文本截断 → 用 `browser_console` 跑 querySelectorAll 重提取

### 4. CJK 字数压缩

- 草稿 ~1900 中文字（超容差上限）
- 三轮压缩：1900 → 1700 → 1600 → 最终 1578 中文字
- **压缩技巧**：
  - 删除冗余"此外 / 同时 / 另外"开头
  - 同主体多条合并为一条（多日累计数据整合为"近日累计 X"）
  - 数字+单位保留，但删除修饰性副词

### 5. `afinfo` 最终质检

```bash
afinfo ${HOME}/.hermes/audio_cache/tts_20260812_070234.mp3 | grep "estimated duration"
```

返回 **472.3 sec（7:52）**，符合 ≥ 5 分钟（300 sec）目标。

## 本次 cron 工具预算

- `browser_navigate` × 4（四站首页）
- `browser_console` × 6（4 站 querySelectorAll + 2 条 cls 重提取）
- `text_to_speech` × 1（整段合成）
- `read_file` × 0（无 PDF 输入）

总工具调用 ~11 次，符合 ≤ 8 次（推荐预算）—— 本次因 cls 重提取超出 3 次。

## 教训

- snapshot 偶尔 truncated → `browser_console` 兜底是必要的，但**仅对 truncated 的具体条目用**，不要全量走 console
- 压缩 3 轮 ~1900 → 1578 中文字，平均每轮砍 ~110 字，比一次性大砍（信息密度失衡）更稳

## 配套引用

- `references/realtime-long-briefing-2026-08-05.md`：实时核验原则
- `references/script-length-tuning-2026-07-25.md`：字数压缩技巧
- `SKILL.md` § "已知问题与处理"：line 159（web_search rate limit）、line 161（不要 send_message）