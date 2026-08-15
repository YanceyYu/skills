# 实时增量核验与数值密集稿实测（2026-08-05）

> 第四样本（含实时增量核验、市场时间标签区分）的实战记录，配套可运行审计脚本 `scripts/audit_tts_script.py`。

## 关键事实

- 第四份加长版稳定 run（2026-08-05 早晨）
- 首次明确"严格核验临近截点的增量新闻"原则：定时任务在抓取完成后仍可能有新稿发布
- 验证了 A 股开盘前任务的"上一交易日收盘"标签使用

## 实时增量核验原则

定时任务在抓取完成后仍可能有新稿发布。若任务时间窗口允许：
1. 在生成最终 Markdown/TTS 前对主源做一次轻量刷新
2. **只有同时核对**文章页标题、发布时间、数字和真实 URL 的新增信息才可纳入
3. 任何纳入播报稿的新增事实都要求重新生成 TTS
4. 最终只引用最后一次返回的 `MEDIA:` 路径

## 市场时间标签规范

| 任务执行时间 | 数据标签 |
|---|---|
| A 股开盘前（07:00-09:30） | "上一交易日收盘"或"最新可得收盘数据" |
| 盘后（15:00 后） | "今日收盘" |
| 隔夜 | "隔夜收盘" |

明确区分**隔夜收盘**、**盘后涨跌**与**实时行情**——不要混用。

## 来源类型透明规则

- 财联社电报没有稳定单条文章 URL 时可链接 `https://www.cls.cn/telegraph`，**但**来源标注必须写"财联社电报（栏目页）"
- 聚合首页行情也要标明"首页行情"，不能伪装成单篇原文
- 36氪 / IT之家 / 华尔街见闻 / 财联社 四站 snapshot 拿到的 URL 是稳定单篇 URL，可直接引用

## 配套审计脚本 `scripts/audit_tts_script.py`

```bash
# 基本质检（CJK 字数 + 时长）
python3 scripts/audit_tts_script.py /tmp/briefing.txt

# 同时校验音频
python3 scripts/audit_tts_script.py /tmp/briefing.txt --audio /path/news.mp3

# JSON 输出（cron 自动验证用）
python3 scripts/audit_tts_script.py /tmp/briefing.txt \
    --min-cjk 1200 --max-cjk 1500 --min-seconds 300 --json
```

退出码：
- 0 = 通过
- 1 = 字数/时长不达标
- 2 = 音频文件不存在/损坏

## 配套引用

- `references/run-2026-08-07-long-briefing.md`：第六样本（数值密集稿容差起点）
- `references/script-length-tuning-2026-07-25.md`：字数与时长公式
- `SKILL.md` § "已知问题与处理"：line 163（增量核验）、line 164（市场时间标签）