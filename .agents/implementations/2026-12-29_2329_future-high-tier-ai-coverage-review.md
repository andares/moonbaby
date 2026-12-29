# 2026-12-29T23:29+08:00 — FUTURE.md 记入:10 阶段全部完成后做高阶 AI 覆盖率复审 + bug 修补

按崔总 2026-12-29 指示，在 `.agents/memory/FUTURE.md` 追加一条 deferred 条目：

- **全阶段完成后：召唤高阶 AI 复审单元测试覆盖率并修 bug** — 10 个阶段（S0–S9）全部完成后，做一轮「高阶 AI 检查单元测试覆盖率 + bug 修补」的专项。

条目按 FUTURE.md 契约写齐三要素：what（高阶 AI 覆盖率复审 + bug 修补）、why it waits（阶段内已有 100% 分支覆盖门 `tools/check_coverage.sh` 与逐阶段验收；复审放在全部 API/后端落地后才有全局视角，能横向比对跨阶段漏测/投机测试/覆盖率造假/边界 bug）、trigger（S9 阶段验收通过、10 个阶段全部完成）。

## 改动的文件

- `.agents/memory/FUTURE.md`（新增 1 条，置于文末，位于 native 后端条目之前）

## 证据

- `grep -n "高阶" .agents/memory/FUTURE.md` → 第 12 行命中
- 写作前已读 `.agents/memory/README.md`（FUTURE.md 规则：每条必须有 trigger）
