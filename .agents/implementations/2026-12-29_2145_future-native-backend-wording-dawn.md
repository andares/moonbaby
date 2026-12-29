# 2026-12-29T21:45+08:00 — 澄清 FUTURE 中 native 后端条目：不直绑 Vulkan，补 Dawn 备选

对 `.agents/memory/FUTURE.md` 的「接入 native 后端」条目做了两处措辞修正（评审外部建议后的记录）：

- 标题由「接入 Vulkan 后端 + 添加 Vulkan 相关 demo」改为「接入 native 后端（wgpu-native；Vulkan 为其后端之一）+ 添加 Vulkan 可运行的 demo」，避免后来者误读成直接绑定 Vulkan API。
- 正文明确「**不直绑 Vulkan**」及其原因（instance/device/swapchain 生命周期、memory allocator/barrier/layout transition、WGSL→SPIR-V、多平台窗口 surface 都由 wgpu-native 等承担），并补上 **Dawn** 作备选：Tint 编 WGSL，但目前没有现成 MoonBit 绑定，需自写 C FFI / `extern "C"` native-stub，成本高于 `wgpu_mbt`。

外部 AI 建议的核心（抽象层对标 WebGPU 模型、native 走 wgpu-native/Dawn 而非直接 Vulkan）与现有 `docs/research-render-backends.md`、`specs/S1-gpu-contract.md` D1/D4、`.agents/memory/ARCHITECTURE.md` D10 一致，无需改方向；Dawn 此前调研报告未覆盖，故只在 FUTURE 备选里备注一句。未改动 `docs/research-render-backends.md`（其为 2026-12-29 事实快照）。
