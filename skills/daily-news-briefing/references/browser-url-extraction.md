# 浏览器第三级降级：URL 提取 JS 模板

当 `tavily` 和 `web_search` 都不可用时，直接用 `browser_navigate` 打开新闻站首页或栏目页，再跑 `browser_console` 一次性拿标题+链接。这比逐条点击 + 复制快得多。

## 工作流

1. `browser_navigate(url=...)` 打开新闻站首页或栏目页（如 `https://36kr.com/information/AI/`）。
2. 等页面加载完（首页 + 文章列表）。
3. `browser_console(expression="...JS...")` 一次拿所有标题+href。
4. 重复 step 1-3 抓每个目标站点（AI 站 2-3 个，财经站 2-3 个）。
5. 用拿到的 (title, href) 对在最终 Markdown 资讯里组装 `[标题](URL) - 来源`。

## 各站点 URL 模式

| 站点 | 列表页 URL 模板 | href 匹配 | 备注 |
|---|---|---|---|
| 36 氪 | `https://36kr.com/information/AI/` | `a[href*="/p/"]` | 标题会重复（缩略图+文字链接同一 URL），用 Map 去重 |
| 36 氪（创投） | `https://36kr.com/information/VC/` | `a[href*="/p/"]` | 同上 |
| 机器之心 | `https://www.jiqizhixin.com/articles` | `a[href*="/articles/"]` | |
| IT 之家（推荐） | `https://www.ithome.com/tags/AI/` | `a[href*="ithome.com/0/"]` 或 `a[href.match(/ithome\.com\/\d+\/\d+\/\d+\.htm/)]` | 栏目页比首页更聚焦，URL 形如 `0/966/690.htm` 或 `0/967/185.htm`（纯数字路径） |
| IT 之家（备选） | `https://www.ithome.com/` | `a[href*="ithome.com/0/"]` | 首页头部"最新"区 + 博客版 |
| 雷峰网 | `https://www.leiphone.com/` | `a[href.match(/leiphone\.com\/.+\.html/)]` | **2026-06-24 验证**：真实 URL 形如 `https://www.leiphone.com/category/<cat>/<slug>.html`（如 `/category/industrynews/SmlYKtAdXG3bGMMu.html`），**不是 `/news/...` 路径**——`/news/` 路径现已不返回文章，会 404 或重定向到首页 |
| 华尔街见闻 | `https://wallstreetcn.com/` | `a[href*="/articles/"]` | **过滤掉 `/member/articles/`**（会员限定）；只保留 `/articles/数字` |
| 财联社（电报流） | `https://www.cls.cn/telegraph` | **无单条 URL** | 每条都是电报格式，整页即文章，Markdown 用 `https://www.cls.cn/` 作来源 |
| 财联社（首页头条 + 长文） | `https://www.cls.cn/` | `a[href*="/detail/"]`（长文真实 URL）或全文 `a[href*="cls.cn"]` | 长文 URL 形如 `https://www.cls.cn/detail/<id>`（如 `/detail/2404765`）；电报型短讯不带 `/detail/` 路径。**两种 URL 模式必须明确区分**：长文用真实 `/detail/<id>`，电报块用 `https://www.cls.cn/` |
| 东方财富 | `https://stock.eastmoney.com/` | `a[href*="eastmoney.com/a/"]` | |

## JS 模板（去重 + 长度过滤 + 截断）

```js
(() => {
  const items = document.querySelectorAll('a[href*="/p/"]');   // 替换为对应站点的 href 模式
  const set = new Map();
  items.forEach(a => {
    const t = a.innerText.trim();
    if (t && t.length > 6 && t.length < 100 && !set.has(t)) set.set(t, a.href);
  });
  return Array.from(set.entries()).slice(0, 30);
})()
```

返回结构：`[["标题1", "https://..."], ["标题2", "https://..."], ...]`

## 华尔街见闻特殊处理

华尔街见闻首页的 href 模式需要先确认是否加载了主文章流：

```js
(() => {
  const all = Array.from(document.querySelectorAll('a'));
  return all
    .filter(a => a.href && a.href.startsWith('https://wallstreetcn.com/') && a.href.length > 30)
    .map(a => ({t: a.innerText.trim().slice(0, 60), h: a.href}));
})()
```

带时间/作者前缀的标题会拼出 "标题\n时间\n作者" 形式，组装 Markdown 时取第一行。

## 财联社去前缀

财联社列表项前面带 `•` 圆点：

```js
const t = a.innerText.trim().replace(/^•/, '').trim();
```

## 实用经验

**2026-06-20 run 验证（旧）：**
- 36 氪首页 `36kr.com/information/AI/` 一次性返回 12+ 条 AI 相关资讯，够用。
- IT 之家首页 `ithome.com/` 头部"最新"区 10 条左右 + 博客版 9 条，总共 19 条，含热搜头条。
- 华尔街见闻首页前 5 条是顶部焦点图轮播，下面"快讯"区是分钟级短讯，"文章"区才有完整正文 URL。
- 财联社首页"头条"+"电报"区是混合的，单条 `•` 前缀的标题直接是文章 URL。

**2026-06-22 run 增量验证：**
- IT 之家优先用 `https://www.ithome.com/tags/AI/` 而不是首页——栏目页更聚焦，且 `a[href*="ithome.com/0/"]` 命中率高（IT 之家文章 URL 形如 `ithome.com/0/966/690.htm`，纯数字路径）。
- 华尔街见闻首页 `https://wallstreetcn.com/` 的 `a[href*="/articles/"]` 直接拿到文章 ID——**`/articles/数字` 形式是公开文章**，`/member/articles/数字` 是会员限定（不要用会员限定链接）。
- 财联社 `https://www.cls.cn/telegraph`（电报页）是分钟级流式快讯，**每条都没有独立 URL**（整页就是文章）。Markdown 资讯里财联社条目直接用 `https://www.cls.cn/` 作为来源链接——不要硬找单条 URL。
- 36 氪 `a[href*="/p/"]` 提取时标题会重复出现（每个 article 一张缩略图链接 + 一个文字链接 → 同一 URL），需要去重（用 Map 维护 title → href）。
- **关键校验规则**：跑完 `browser_console` 后**必须肉眼/正则校验 URL**——浏览器或子代理有时候返回的是栏目页 URL（`/`、`/information/AI/`、`https://wallstreetcn.com/`），这些要丢弃。规则：`href.length > 35` 且 href 含 `/p/` 或 `/articles/` 或 `/detail/` 或 `0/`（IT之家）才算有效。

**通用原则：**
- `browser_navigate` 返回的 compact snapshot 已经包含前 10-20 条标题+链接，对 cron 任务通常足够。**`browser_console` JS 提取只在 snapshot 标题 URL 是空（"#", "/", 栏目页）时才需要**——别每次都跑 JS。
- 不要试图点击"加载更多"按钮——JS query 已经能拿到首屏全部数据，足够 10+ 条组装简报。
- 雷峰网首页有"业界""人工智能"等分类，列表格式稳定但需要更细的栏目定位（首页杂讯多）。

## 拼装 Markdown 模板

```python
# 拿到 [[title, href], ...] 后
for title, href in pairs:
    if is_ai:
        ai_items.append(f"- [{title}]({href}) - 来源域名")
    else:
        fin_items.append(f"- [{title}]({href}) - 来源域名")
```

按 4 大类分组（🔥 热门 / 💰 融资 / 🧠 模型 / 📱 产业 对 AI；🔥 头条 / 💹 市场 / 📊 财报 / 🌏 政策 对财经），每类手动挑选 2-5 条，总条数 ≥ 20。

## Pitfalls

- **不要在 cron 里 `execute_code` 跑 JS 提取**——会被拒（cron 限制）。必须用 `browser_console` 工具调用。
- **href 中包含锚点或子路由**时（如 `/a/123#section`），仍然可用，飞书 Markdown 渲染能识别。
- **避免选择"首页"链接**（如 `https://wallstreetcn.com/`），通过 `a.href.length > 30` 或具体路径过滤。
- **新闻聚合页**（如财联社 `/?cls157563`）包含大量摘要但是单条 URL 不明显，优先用 `/detail/` 路径。
- **`browser_console` 返回值会被二次包装**（2026-06-23 验证）：如果 JS 表达式返回的是裸 `JSON.stringify(...)` 字符串（外层是 `{}`），工具会用 `{"result": "{}", "result_type": "dict"}` 显示——空对象看上去像失败。**正确做法**是返回 `.join('\n')` 拼好的多行字符串，工具会用 `result_type: "str"` 显示真实内容；或返回数组（数组不会被错认成空对象）。如果实在要返回对象，最外层不要是 `{}`。
- **2026-06-27 增量**：本轮 `browser_console` 返回 `JSON.stringify([{href, text}, ...])` 数组（用 `.filter().map().slice().join` 拼成 `[{...}]` 形式而非 `.join('\n')` 字符串），工具结果为 `{"result": "[{...}, ...]", "result_type": "list"}`——数组形式工作正常，不被错认为空对象。这是更结构化的返回方式之一，比 `.join('\n')` 更易解析（保留 URL 与标题的映射关系）。

## 第三级降级补充：`curl + grep -oE` 提取 URL（2026-06-26 run 验证）

`browser_console` JS 提取在多站场景里**不一定全部生效**——2026-06-26 实测：5 个 `browser_navigate` 并行抓 5 站后，5 个 `browser_console` 并行 JS 提取，**只有最后被绑定上下文的 1 站（leiphone）返回有效结果**，其他 4 站返回空字符串。可能是浏览器工具的 console 上下文只绑定到某个 page handle，多站切换时丢失。**单站场景一般没问题，但多站并行必须配兜底方案。**

`curl -sL + grep -oE` 直接从 HTML 源码抓 URL，对 wallstreetcn / ithome / leiphone / 36kr 都验过有效（财联社 `cls.cn/detail/<id>` 是 JS 渲染后才出现，curl 看不到，仍要走浏览器）：

```bash
# 华尔街见闻：抓所有 /articles/<id>（公开文章，curl 看到的是完整列表）
curl -sL --max-time 15 \
  -H "User-Agent: Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36" \
  "https://wallstreetcn.com/" 2>/dev/null \
  | grep -oE 'https?://wallstreetcn\.com/articles/[0-9]+' | sort -u | head -25

# IT 之家：抓所有 ithome.com/<子域>/<a>/<b>/<c>.htm 文章 URL
curl -sL --max-time 15 \
  -H "User-Agent: Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36" \
  "https://www.ithome.com/" 2>/dev/null \
  | grep -oE 'https?://[a-z]+\.ithome\.com/[0-9]+/[0-9]+/[0-9]+\.htm' | sort -u | head -25

# 36 氪：抓 /p/<id> 路径
curl -sL --max-time 15 \
  -H "User-Agent: Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36" \
  "https://36kr.com/information/AI/" 2>/dev/null \
  | grep -oE 'https?://36kr\.com/p/[0-9]+' | sort -u | head -25
```

**核心优势**：不依赖浏览器 JS 水合状态；单命令 < 2 秒；`sort -u` 去重干净。

**核心限制 / 陷阱**：
- `curl -sIL` 验证 wallstreetcn 文章 URL 会返回 **404**（站点检查 Referer/Cookie 反爬）——但浏览器访问完全正常。**别用 `curl -I` 验 wallstreetcn 单篇可达性**，验 wallstreetcn 单篇用 `browser_navigate(url=<article_url>)` 看返回的 snapshot title 是否等于期望标题
- `ithome` / `leiphone` / `36kr` 单篇 URL 用 `curl -sIL` 返回 **200**，可放心批量验证
- `cls.cn`（财联社）首页 `cls.cn/detail/<id>` 在 SSR HTML 里看不到（动态水合后才出现），`curl` 路线对财联社仍无效——继续走浏览器 snapshot 或电报页
- 拿到的只是 URL 列表，**没有标题**——和 `browser_navigate` 的 snapshot 配合用（snapshot 给标题 + URL，curl 给缺失的 URL 补充，或反向：从 snapshot 拿标题但 URL 是栏目页占位时，用 curl 列表补真实 URL）

## 多站 URL 提取的推荐组合拳（2026-06-26 run 工作流）

1. **5 个 `browser_navigate` 并行**抓 5 站首页（36kr AI / ithome / wallstreetcn / cls / leiphone）——拿到每站前 10-20 条标题
2. **5 个 `terminal(curl + grep)` 并行**抓 URL 列表——5 站中 wallstreetcn / ithome / leiphone / 36kr 都有效
3. **1 个 `browser_navigate(cls.cn/telegraph)`** 拿财联社电报流（每条都是快讯，无单条 URL，直接用 `https://www.cls.cn/` 作来源）
4. **拿 (title, url) 组装 Markdown**——从 snapshot 里挑标题，从 curl 列表里挑匹配的 URL；财联社条目直接用首页 URL
5. **`terminal(curl -sIL | grep -m1 ...)`** 抽查 2-3 个 URL 可达性（避开 wallstreetcn 用 `browser_navigate` 验）

**这套组合拳在 cron 单轮 turn 内可完成，无 `execute_code` 依赖，无 `web_search` 依赖，无 Tavily key 依赖。**
