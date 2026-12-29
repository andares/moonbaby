# 2026-12-29T21:48+08:00 — S1：math 库、gpu 契约与可替换后端（gpu/js + gpu/mock）及 demo/CI 收口

按 S1 执行 spec（并入 `specs/S1-gpu-contract.md`）完成 S1 全部工作项：

**math（`moonbaby/math`，纯 MoonBit，js+wasm-gc）**
- 按上游 `index.d.ts` 机械映射实现全部纯数学符号：Vec2/Vec3/Vec4、Mat4（列主序 `FixedArray[Double]`）、Quat、Color3/4、CompatColor4、Aabb、GridVec3、Ray、Spherical/Polar/Decomposed、ObservableVec3/ObservableQuat，以及对应 `*` / `*InPlace` / `*ToRef` / `*IntoBuffer` 函数与三个上游 color 辅助函数；`*Float32Array/Float64Array` 参数按 D6 映射为 `FixedArray[Double]`。
- 100% 分支覆盖（340/340），js 与 wasm-gc 均通过；`docs/parity.md` 由 parity 证据清单标出 81 个 `ported`。

**gpu 契约（`moonbaby/gpu`，纯 MoonBit WebGPU 形状，js+wasm-gc）**
- 句柄（Gpu/Adapter/Device/Queue/Buffer/Texture/TextureView/Sampler/ShaderModule/BindGroupLayout/BindGroup/PipelineLayout/RenderPipeline/ComputePipeline/CommandEncoder/RenderPassEncoder/ComputePassEncoder/CommandBuffer/QuerySet/Surface）、描述符、枚举+位 flags、`GpuError`、`GpuFeatures/GpuLimits`、`CompilationMessage`、`SurfaceCapabilities`、`pub(open) trait GpuBackend`、`Gpu::from_backend`/`Surface::from_backend`；回调式异步 `on_done~`/`on_error?`（无 `@js.JsPromise`），公开 API 无 `#external`/JS/DOM 类型。
- 枚举与 feature 表由 `tools/gen_gpu_binding.mjs` 从固定版本 `@webgpu/types@0.1.74`（tarball sha256 校验，`tools/fetch_webgpu_types.sh`）生成；100% 分支覆盖（919/919）。

**gpu/js（js-only 浏览器后端）**
- 唯一含 `extern "js"`/`navigator.gpu`/canvas 的 GPU 包：资源表、描述符转换、Promise→`on_done/on_error` 桥、DOMException/Error→`GpuError` 映射、`navigator_gpu()`/`canvas_context()`；生成 `generated_webgpu_schema.mbt`（105 个 GPU* 接口元数据）。
- fake `navigator.gpu` 集成测试迁入 `gpu_js_test.mbt`（覆盖 S0 清屏/回读链路与 S1 全部后端操作、错误/空值/释放路径）；100% 分支覆盖（892/892）。

**gpu/mock（纯 MoonBit 录制型 mock，js+wasm-gc）**
- 有序调用日志（`op(details)|...`）+ 注入返回/缺失/失败（adapter/device/map/work/compile）+ 可配置 features/limits/messages/mapped bytes；S0 清屏/回读快照、S1 代表操作与契约全 API 测试；100% 分支覆盖（378/378）。

**demo 与 CI**
- `demo/00-smoke` 迁到 `gpu` 契约 + `gpu/js` 后端，DOM 契约不变；无头 Chrome 冒烟通过（`MOONBABY_SMOKE_OK 51,102,153,255`）。
- `moonbaby/moon.mod` `supported_targets = "+js+wasm-gc"`；{`gpu/js`、根载体包} 保持包级 js-only；`tools/check_pure_layers.sh`（纯层无 JS/DOM 泄漏）+ 纯包 wasm-gc check/test + 生成物可复现检查接入 `tools/ci.sh`。
- `tools/parity.mbtx`：扫描 `pub let`/struct/enum、`Mat4LH` 类 snake_case 修正、读取 `tools/parity-evidence.txt` 输出 `ported`；非移植条目改为 `deferred:S2+`。
- 文档/清单/记忆同步：AGENTS.md 硬规则 10（backend-agnostic by default）、README 英中、skill、docs/{demos,toolkit,parity}.md、specs/PLAN.md、ARCHITECTURE.md（layering + D10 落地 + D11 + 实测）、FINISHED.md、FUTURE.md（S2–S9）。

**证据**：`tools/ci.sh` 全绿（js test 39、纯包 wasm-gc test 25、coverage gpu 919/919·gpu/js 892/892·gpu/mock 378/378·math 340/340·moonkit/js 100%、parity/生成物 git diff clean、无头 Chrome 冒烟 OK）。
