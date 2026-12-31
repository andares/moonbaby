# 2026-12-31T16:38+08:00 — FUTURE.md 记入：全阶段后性能优化、MoonBit 本土化改写、对外差异映射文档与 AI skill 去上游化

按崔总 2026-12-31 指示，在 `.agents/memory/FUTURE.md` 追加 4 条 deferred 条目（保留崔总原话，每条写齐 what / why it waits / trigger）：

1. **全阶段完成后：性能优化** — 记录 demo CPU 占用偏高的起因与 2026-12-31 代码阅读得到的结构性热路径（每帧 UBO `Buffer` 分配与逐 float 写、`build_draw_plan` 每帧重建+排序、描述符经 `gpu/js` 每帧翻译、`pre_frame` 每帧换 view、rAF 每帧 DOM 读/闭包、正常模式 capture 非主因、需排除 SwiftShader），及优化方向与 bench 门缺口；标注观察属 inference 未实测。触发：S9 验收通过、10 阶段完成。
2. **全阶段完成后：MoonBit 本土化改写** — 把为贴合上游而硬写的部分（字面量联合→枚举/常量、Partial/字段子集等）改成更适合 MoonBit 的写法，平衡跟随上游与本土化；同步 divergences/parity/对外映射文档/skill。触发同上。
3. **全阶段完成后：对外「与上游差异映射」文档** — 文档站独立页面，说明除 snake_case 外还有哪些差异（如字面量值改用枚举）；与内部 `docs/divergences.md` 区分。触发同上。
4. **全阶段完成后：AI skill 去上游化并整理完整接口签名** — skill 不再依赖上游，内容全部跟 moonbaby 自己、接口签名整理好便于 AI 理解。触发同上，与本土化、文档站、skill 发布联动。

写作前已读 `.agents/memory/README.md`（FUTURE 规则：每条必须有 trigger）。
