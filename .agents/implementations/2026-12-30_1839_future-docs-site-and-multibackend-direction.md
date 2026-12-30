# 2026-12-30T18:39+08:00 — FUTURE.md 记入：全阶段后文档站（moonbaby.cthun.com / GitHub Pages）与项目长期方向（紧跟上游 + 多后端）

按崔总 2026-12-30 指示，在 `.agents/memory/FUTURE.md` 追加两条 deferred 条目（每条按契约写齐 what / why it waits / trigger，并保留崔总原话）：

1. **全阶段完成后：建设文档站并发布到 moonbaby.cthun.com（GitHub Pages）** — 域名与托管方式已定（GitHub Pages 自定义域名 `moonbaby.cthun.com`）；因 S0–S9 公开 API 与文档仍在演进，放到全部阶段完成后统一做。触发：S9 阶段验收通过、10 个阶段全部完成。
2. **项目长期方向：紧跟上游 Babylon Lite + MoonBit 下多后端支持（后端支持为 API 能力阶段完成后的主攻方向）** — 当前 S0–S9 主线仍是严格机械映射上游 API（硬规则 5）；多后端具体落地（native 后端选型、Vulkan demo、跨后端一致性）指向本文件已有的「提高各渲染后端的一致性能力」「接入 native 后端」条目。触发：API 能力阶段（S0–S9）完善并验收通过后，把多后端支持作为下一阶段主攻方向正式立项（写 spec）。

## 改动的文件

- `.agents/memory/FUTURE.md`（在 native 后端条目之前新增 2 条）

## 证据

- 写作前已读 `.agents/memory/README.md`（FUTURE.md 规则：每条必须有 trigger；保留崔总原话）
- `grep -n "文档站\|项目长期方向" .agents/memory/FUTURE.md` → 第 14、15 行命中
