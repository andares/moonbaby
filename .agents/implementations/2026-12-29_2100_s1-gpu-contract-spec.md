# 2026-12-29T21:00+08:00 — S1 增补 spec：gpu 契约与可替换后端（WebGPU 形状）

按崔总 2026-12-29 决定，把跨渲染后端调研的建议落成 S1 增补工作项：

- 新增 `specs/S1-gpu-contract.md`（215 行）：定义 S1 增补范围 —— 在 S1 原计划（math、gpu 全量 WebGPU 绑定、录制型 mock）之上，把 `gpu` 拆成纯 MoonBit WebGPU 形状契约（`moonbaby/gpu`）、JS 后端（`moonbaby/gpu/js`）、录制型 mock 后端（`moonbaby/gpu/mock`）；明确契约不得暴露 `#external`/`@js.JsValue`/DOM、WGSL 唯一 shader 源、Surface 独立、异步/错误统一、能力与 limits；目标隔离（模块放开 js+wasm-gc、js-only 包下沉到包级）、CI 纯层无 JS 泄漏门、mock 调用序列差分、100% 覆盖率；native 后端、窗口 surface、shader 转译均明确 Out。
- `docs/research-render-backends.md`：顶部加落地状态指针（指向 `specs/S1-gpu-contract.md` 与 `ARCHITECTURE.md` D10）；把仓库路径更新为 S0 重构后的 `moonbaby/gpu/...`、`moonbaby/moon.mod`；§5.1 标注已确认整理，§5.3 标注为已确认问题。
- `specs/PLAN.md`：Route 增加 S1 增补 spec 指针。
- `.agents/memory/ARCHITECTURE.md`：新增 D10 决策记录（WebGPU 形状契约 + 可替换后端，S1 只落契约/js/mock，WGSL 唯一源，native 后续优先 wgpu-native/offscreen）；Layering 注记 S1 计划拆分；Investigation archive 指向调研报告。
