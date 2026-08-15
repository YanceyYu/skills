# 完整版补发版变体（2026-07-27 首样本）

> "补发"任务的另一形态：**完整版** = 带真实可点击 URL + 带语音。**用户偏好**："补发 = 补齐缺失 = 完整版，不是降级"。

## 与纯文本补发版的差异

| 维度 | 纯文本补发版 | 完整版补发版 |
|---|---|---|
| 音频附件 | ✗ | ✓（必须重生成 TTS） |
| 真实可点击 URL | ✓ | ✓ |
| 工具预算 | ≤ 6 次 | ≤ 8 次（含 text_to_speech） |
| 字数目标 | 1500-2200 | 2200+ |
| 时长 | 不适用 | 5+ 分钟 |
| 适用场景 | 用户明确说"只要文本" | 默认（用户没说降级） |

**用户偏好（2026-07-27 反馈）**：纯文本补发版"和之前不一样/不能点击/没有语音"——补发 = 补齐缺失 = 完整版，不是降级。**只有用户显式说"只要文本/不要语音"时才走纯文本补发版**。

## `__NEXT_DATA__` JSON 提取 cls.cn 实操模板

`browser_console` 跑：

```javascript
JSON.stringify(
  Array.from(document.querySelectorAll('script#__NEXT_DATA__'))
    .map(s => JSON.parse(s.textContent).props.initialState)
    .flatMap(state => Object.values(state?.telegraph?.list || {}))
    .slice(0, 20)
    .map(item => ({
      title: item.title || '',
      url: 'https://www.cls.cn/detail/' + item.id,
      time: item.ctime || ''
    }))
    .filter(item => item.title.length > 5)
).slice(0, 4000)
```

**注意**：
- 返回值长度截到 4000 chars 防溢出
- 实际提取前先在 console 验证 `JSON.parse(s.textContent)` 不抛错（防 cls 改结构）

## `__NEXT_DATA__` 提取 wallstreetcn 实操模板

⚠️ **2026-08-06 验证已失效** —— wallstreetcn 首页返回纯 SPA shell（2.8KB HTML，body 仅 `<div id="app"></div>`），`__NEXT_DATA__` script tag 不存在于首屏。

**唯一可行路径**：`browser_navigate` 拿 snapshot，snapshot 中文章 URL 已经是真实可用的 `https://wallstreetcn.com/articles/<id>` 形式。

## 36kr `__NEXT_DATA__` 失败兜底

36kr 的 `__NEXT_DATA__` 偶尔被压缩/混淆导致 JSON.parse 抛错。**兜底**：

```javascript
Array.from(document.querySelectorAll('a[href*="/p/"]'))
  .map(a => a.textContent.trim() + ' | ' + a.href)
  .filter(s => s.length > 10)
  .slice(0, 20)
  .join('\n---\n')
```

走 querySelectorAll 兜底——比 `__NEXT_DATA__` 慢但 100% 可靠。

## 用户 bug 反馈的预防清单

- **"链接不可点击"**：所有 URL 必须用 `https://` 绝对 URL（不是 `/detail/xxx` 相对路径），否则飞书不渲染成可点链接
- **"无语音"**：TTS 必须重生成——不能复用上次 cron 的 MP3（"补发"逻辑要求补齐缺失）
- **"字太少"**：2200+ 中文字目标不要砍——5+ 分钟音频是用户硬要求

## 完整版工具预算分配 ≤ 8 次的约束

| 工具 | 典型次数 | 备注 |
|---|---|---|
| `browser_navigate` | 4（四站首页） | — |
| `browser_console` | ≤ 3 | 必要时跑 JSON 提取 |
| `text_to_speech` | 1 | 整段合成 |
| `terminal` | 0-1 | 仅 `afinfo` 验证 |
| `read_file` | 0 | 无 PDF 输入 |

**总计 8-9 次**——预算紧张时优先砍 `browser_console` 改走 snapshot。

## 配套引用

- `references/text-only-reissue-2026-07-27.md`：纯文本变体
- `references/run-2026-08-13-long-briefing.md`：cls.cn snapshot URL 可用性
- `SKILL.md` § "已知问题与处理"：line 244（wallstreetcn `__NEXT_DATA__` 失效）、line 246（ithome AI 栏目 URL 变更）