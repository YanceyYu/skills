# web_search 降级查询模板

当 `tavily` 因 `TAVILY_API_KEY` 缺失而失败时，使用内置 `web_search` 工具。`web_search` 支持 `site:` 操作符，但建议**每个查询只用一个站点的 site 限定 + 时间范围词**，比 OR 组合更稳定。

## AI 资讯（任选 2-3 条查询即可覆盖）

```
site:36kr.com AI 新闻
site:ithome.com AI大模型
site:leiphone.com 大模型
site:jiqizhixin.com 融资
site:linux.do AI 2026
```

备选（更具体场景）：
- 找融资：`site:36kr.com OR site:jiqizhixin.com 融资 2026年6月`
- 找模型发布：`site:ithome.com OR site:leiphone.com 发布 模型`
- 找人形机器人：`site:cls.cn OR site:36kr.com 人形机器人`

## 金融财经资讯

```
site:wallstreetcn.com 财经新闻
site:cls.cn 财经
site:finance.sina.com.cn 财经
site:stock.eastmoney.com 股市
```

更具体：
- 美联储/美股：`site:wallstreetcn.com OR site:cls.cn 美联储 沃什`
- A股收盘：`site:cls.cn OR site:finance.sina.com.cn A股 收盘`
- 经济数据 CPI/PPI：`site:finance.sina.com.cn OR site:wallstreetcn.com CPI PPI`

## 实战经验（2026-06-19 验证）

- `web_search` 的 `site:cls.cn` 经常返回 cls.cn 的**话题聚合页**（如 `https://www.cls.cn/?cls157563`），里面包含大量近期快讯摘要，是优质信息源——比直接搜单条新闻命中率更高。
- 某些查询会触发 parallel 搜索引擎的 rate limit（"You've hit the free-tier rate limit"）。这种时候换措辞或换 site 通常能恢复；如果连续 3 次失败，停止搜索直接进入"用已有素材整理"阶段。
- 不要一次搜太多结果（>10），Cron 上下文受限。
