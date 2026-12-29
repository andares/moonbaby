# 2026-12-29T20:09+08:00 — 跨渲染后端调研报告（MoonBit 多目标、Godot RenderingDevice 与提前抽象成本）

新增 `docs/research-render-backends.md`（300 行），回答三个问题：

- MoonBit 多后端下把 Babylon Lite 扩到 Vulkan 等其他渲染层的可行性：核心结论是采用「WebGPU 形状的 MoonBit 契约 + 可替换后端」，不要自研 Vulkan 级抽象。核对 `moonbitstack/moonwgpu@0.3.2`（38,407 行；四目标 234 测试；Vulkan/Metal 实现；无 Vulkan surface；moonnaga 的 SPIR-V writer 拒绝 dpdx/dpdy、textureStore、原子、arrayLength 等 Babylon Lite 实际使用的特性）与 `Milky2018/wgpu_mbt@0.16.2`（wgpu-native v29.0.1.1；45,178 行；native-only；macOS supported / Linux·Windows experimental）。本机实测 moonwgpu GLES 后端 clear+compute 通过、render pipeline 跳过；Vulkan 因缺开发头文件未跑。
- 上游 `@babylonjs/lite` v1.48.0 的 WebGPU 耦合度：1,499 个 TS 文件中 252 个出现 GPU* 类型、313 个提 WGSL、58 个调 createRenderPipeline；`EngineContextInternal` 暴露 GPUDevice；上游 `babylon-lite-gl` 的 backend family 仅覆盖 WebGL2 微引擎子集，不是完整 3D 方案。
- Godot 案例：RenderingDevice 与 WebGPU 同级抽象，拆为 API 无关核心 + Vulkan/D3D12/Metal 的 RenderingDeviceDriver；OpenGL Compatibility 不走 RD；官方 Web 导出只支持 WebGL2 Compatibility、明确不支持 WebGPU；着色器经 SPIR-V→DXIL/MSL 转译；即使一致性要求不高仍需维护核心+多驱动+转译链。引用 PR #83452 的拆分规模与 WebGPU 同步模型不兼容讨论。
- 成本分析：当前 `gpu/gpu.mbt` 约 400 行；建议 S1 先落纯 MoonBit 句柄/描述符/后端 trait + JS 后端 + mock，估算增量约为 S1 的 15–30%（标注为估算），native 首期先做 offscreen/readback，再考虑 surface；列出需崔总拍板的 4 个问题与复核证据。
