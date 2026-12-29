# 2026-12-29T21:02+08:00 — 在 FUTURE 登记未来接入 Vulkan 后端与 Vulkan demo

按崔总要求，在 `.agents/memory/FUTURE.md` 增加一条未来待办：接入 Vulkan 后端 + 添加 Vulkan 相关 demo。

条目明确：S1 现阶段只做抽象层（`gpu` 契约 + `gpu/js` + `gpu/mock`），不马上接 Vulkan（对应 `specs/S1-gpu-contract.md` 的 Out）。未来接入时优先评估 `wgpu-native`（`wgpu_mbt`，含 WGSL/Naga）或等 `moonwgpu`+`moonnaga` 补齐 shader 特性；native 首期先 offscreen/readback，再考虑窗口 surface；demo 要能在 Vulkan 上跑通并记录运行命令、能力表及与浏览器后端差异。触发条件：S1 契约与 JS/mock 后端验收通过、开始考虑 native 渲染时。
