# SPEC: moonbaby S1 — math 库、gpu 契约与可替换后端

> 状态：已完成（2026-12-30 经收口 spec `specs/调研制定完全完成s1目标所需要做的工作spec-准备继续实施.md` 补齐 TypeScript AST 生成式描述符转换器与逐 overload 调用壳、契约签名差异修正及 `.mbti` 签名级门后验收通过；证据见 `.agents/implementations/`）。本 spec 并入 `specs/S1-gpu-contract.md` 的全部 gpu 契约工作项（该文件保留作细则参考，两处冲突时以本 spec 为准）；上游基线 `@babylonjs/lite@1.48.0`，工具链基线 `moon 0.1.20261218`。

## Context

S0 已完成（2026-12-29）：仓库骨架、治理文件、`moonkit/js`、`gpu` 最小绑定（约 400 行，`#external` JS 对象 + `extern "js"` 直通）、`demo/00-smoke`、三张清单与 `tools/ci.sh` 全部就位。S1 按 `docs/plan-v2.md` §3 做「`math` + `gpu` 全量 WebGPU 绑定 + 录制型 mock」。

跨渲染后端调研（`docs/research-render-backends.md`）的结论是：上游 Babylon Lite 没有后端抽象；MoonBit 跨后端的正确姿势是「一份 WebGPU 形状的 MoonBit 契约 + 每目标一个后端实现」。当前 `gpu` 还很小、上层尚未依赖其 JS 形态，是划缝成本最低的时刻。崔总 2026-12-29 已确认按调研建议执行，增补工作项写在 `specs/S1-gpu-contract.md`（`gpu` 契约 + `gpu/js` + `gpu/mock`，native 不在 S1）。

崔总同时要求：尽量提前做，能在本轮完成的就本轮完成，不要往后推；并判断第一个真正跑起来的 demo 应在哪个阶段出现——光有库和测试不足以判断做得对不对。

## Goal

S1 结束时：

1. `moonbaby/math` 是纯 MoonBit 数学包，按上游机械映射提供全部纯数学符号（Vec2/Vec3/Vec4/Mat4/Quat/Color3/Color4/Aabb/Ray/Spherical/Polar/Decomposed/Observable* 及纯函数），100% 分支覆盖，js 与 wasm-gc 均可 check/test。
2. `moonbaby/gpu` 是纯 MoonBit 的 WebGPU 形状契约：句柄、描述符、枚举/flags、错误、能力/limits、后端 trait、`Surface`、回调式异步；公开 API 不出现 `#external` JS 对象、`@js.JsValue`、DOM 类型。
3. `moonbaby/gpu/js` 是浏览器 WebGPU 后端：唯一含 `extern "js"`/`navigator.gpu`/canvas 的 GPU 包；承载全量 WebGPU 绑定（spec/IDL 生成）与资源表，向契约只输出纯 MoonBit 类型。
4. `moonbaby/gpu/mock` 是纯 MoonBit 录制型 mock：记录调用序列与参数、支持注入返回/失败，可在 wasm-gc 上跑测试。
5. `demo/00-smoke` 迁到「契约 + `gpu/js` 后端 + canvas surface」，无头 Chrome 冒烟仍输出 `MOONBABY_SMOKE_OK 51,102,153,255`。
6. 目标隔离与 CI 门落地：纯层（`math`/`gpu`/`gpu/mock`）无 JS 泄漏，wasm-gc check/test 通过，纯层无 JS 泄漏检查、覆盖率 100% 门、生成物可复现检查全部接入 `tools/ci.sh`。
7. 清单与文档同步：`docs/parity.md` 反映 math 已移植符号（`gpu` 不是上游公开 API，不进 parity），`docs/toolkit.md`/`docs/demos.md`/`specs/PLAN.md`/`AGENTS.md`/README/skill 更新，写 change record 并本地 commit。

## Scope

### In（S1 交付）

- **`math` 包**（`moonbaby/math/`，纯 MoonBit，js + wasm-gc）：上游全部纯数学类型与函数（清单见 Data & contracts），严格按 `PORTING.md` 机械映射（snake_case、参数顺序、可选参数、返回语义一致）。
- **`gpu` 契约 + 后端拆分**（并入 `specs/S1-gpu-contract.md`）：`moonbaby/gpu` 纯契约；`moonbaby/gpu/js` JS 后端（js-only）；`moonbaby/gpu/mock` 纯录制 mock。
- **全量 WebGPU 绑定**：在 `gpu/js` 由固定来源（WebGPU 类型定义/IDL）生成，生成物提交并带 provenance 头、不手改；描述符/枚举/flags/对象方法覆盖 WebGPU 公开面。
- **契约语义**：显式生命周期（destroy/release）、后端 trait 注入、`on_done~`/`on_error?` 回调式异步、统一 `GpuError`、能力与 limits 查询、`Surface` 抽象、WGSL 唯一 shader 源。
- **mock 后端**：有序调用日志（调用名 + 关键参数）、注入返回/失败、S0 清屏/回读链路 + S1 代表操作（buffer/texture、shader module、bind group/layout、render/compute pipeline、command encoder/pass、submit、copy/readback）的快照/差分断言。
- **目标隔离与清单**：`moonbaby/moon.mod` `supported_targets` 放开 `+js+wasm-gc`（`preferred_target = "js"`）；`math`/`gpu`/`gpu/mock` 不设 js-only 限制；`gpu/js` 与 `moonbaby/moon.pkg` 保持 `supported_targets = "js"`；`moonkit` 清单按最小改动处理（把 js 限制下沉到包级；现状 `moonkit/js/moon.pkg` 已是包级 js-only，M1 实测确认）。
- **测试**：math 全量单测（边界 + out 参数 + 列主序/退化/镜像分解等）；契约/mock/js 后端测试；原 `gpu/gpu_test.mbt` 的 fake-`navigator.gpu` 链路迁移到 `gpu/js`（保留事件顺序覆盖）；纯包 wasm-gc 测试；所有库包 100% 分支覆盖。
- **demo 迁移**：`demo/00-smoke/main` 改为 import 契约 + `gpu/js` 后端并显式传 canvas；DOM 契约与 `tools/smoke_chrome.sh` 命令不变。S1 不新增真实渲染 demo（见 D2）。
- **CI 门**：新增 `tools/check_pure_layers.sh`（纯层无 JS 泄漏）并接入 `tools/ci.sh`；`tools/ci.sh` 加纯包 wasm-gc check/test；`tools/check_coverage.sh` 自动覆盖新库包；WebGPU 来源获取 + 生成器可复跑（`git diff --exit-code`）。
- **文档与清单**：`specs/PLAN.md`、`docs/research-render-backends.md` 指针、`docs/parity.md`（math 状态 + 证据）、`docs/toolkit.md`、`docs/demos.md`、`AGENTS.md`（布局/命令/索引）、README 英中、`skills/moonbaby/SKILL.md`、`.agents/memory/ARCHITECTURE.md`（layering/决策）、change record、本地 commit。

### Out（S1 不做）

- **第一个真实渲染 demo（`demo/01-clear`：清屏 + 纯色 mesh + 轨道相机）与 S2 的 `core`/`scene`/`camera`/`mesh`/`material`**：按 D2 留在 S2；S2 开工即可用 S1 的 math + gpu 契约/JS 后端做 demo 01。S1 的实跑验证是迁移后的 `demo/00-smoke` 无头 Chrome 冒烟 + 后端测试。
- **native 后端**（Vulkan/Metal/D3D12）：不引入 `wgpu_mbt`/`wgpu-native`/`moonwgpu`/`moonnaga` 依赖，不提交 C stub/native 链接配置；不做原生窗口 surface 或 native offscreen。
- **shader 跨语言转译**（GLSL/HLSL/MSL）、Naga/Tint；WGSL 只作为字符串进入契约。
- **跨后端像素级一致 / 像素差分基线**（已登记 `.agents/memory/FUTURE.md`）；一致性只做能力/limits 查询与显式降级。
- **依赖 Scene/Camera/Engine 的数学函数**（`getViewMatrix`/`getProjectionMatrix`/`getViewProjectionMatrix`、`pickWithRay*`、`setClipPlane` 等）与场景层/网格工厂（`createPlane` 等），留到对应阶段并在 parity 标 deferred。
- **不改上游 API 机械映射规则**（`PORTING.md`）；`gpu` 内部契约不作为对外 `moonbaby` 发布面。
- npm/mooncakes/skill 发布（S9）。

## Decisions

- **D1（崔总 2026-12-29）**：跨渲染后端按 `docs/research-render-backends.md` 建议执行：`gpu` 采用 WebGPU 形状的纯 MoonBit 契约 + 可替换后端；S1 只落契约 + `gpu/js` + `gpu/mock`，native 不在 S1；不自研 Vulkan/D3D/Metal 通吃抽象，Vulkan 等留作未来后端（优先 wgpu-native）。细则同 `specs/S1-gpu-contract.md` D1/D2。
- **D2（崔总 2026-12-29，本轮问答）**：**第一个真实渲染 demo 放在 S2**（`demo/01-clear`：清屏 + 纯色 mesh + 轨道相机）。S1 不新增真实渲染 demo；S1 的「实际跑的东西」是迁移到新契约后的 `demo/00-smoke`（无头 Chrome 真 WebGPU 清屏 + 回读）与 `gpu/js` / mock 后端测试。理由：S1 只有 math + gpu，真实场景 demo 还需要 `core`/`scene`/`camera`/`mesh`（S2）；全量绑定的正确性由 00-smoke + mock 调用序列 + JS 后端集成测试覆盖；S2 起每阶段出口保持一个可跑 demo。
- **D3（崔总 2026-12-29，本轮问答）**：S1 `math` 覆盖上游**全部纯数学符号**（见 Data & contracts），依赖 Scene/Camera 的辅助函数按阶段 deferred。
- **D4（同 `specs/S1-gpu-contract.md` D3–D6）**：公开契约不暴露 JS/DOM；WGSL 唯一 shader 源；目标隔离（模块放开 js+wasm-gc、js-only 下沉到包级）；能力/limits 查询与显式降级，不追求跨后端像素一致。
- **D5（崔总 2026-12-29 / AGENTS 硬规则 4）**：S1 必须完整做完；能在本轮完成的就在本轮完成，不往后推；后阶段内容可提前做（进度只超不拖），但不得有虚假进度。
- **D6**：`math` 中上游 `Float32Array`/`Float64Array` 参数映射为 MoonBit `FixedArray[Double]`（纯类型，js/wasm-gc 可测）；JS TypedArray 互转留给 JS 边界层，不在 `math` 里写 `extern "js"`。

## Approach

**1. 先验清单与目标组合，再写代码。** M1 先把 `moonbaby/moon.mod` 的 `supported_targets` 改为 `+js+wasm-gc`（保持 `preferred_target = "js"`），建 `math`/`gpu`/`gpu/js`/`gpu/mock` 包骨架，实测 `moon check --target wasm-gc` 在纯包上可用；若模块/工作区清单有约束，按最小改动处理（js 限制只下沉到包级），不降低目标。

**2. `math` 包按上游机械映射实现。** `moonbaby/math/` 按领域拆文件（`vec2`/`vec3`/`vec4`/`mat4`/`quat`/`color`/`aabb`/`ray`/`spherical`/`polar`/`transform`/`observable`），公共 API 与上游 `index.d.ts` 逐一对照（`camelCase` → `snake_case`，`*InPlace`/`*ToRef`/`*IntoBuffer` 三套语义保留）；矩阵列主序（`m[col*4+row]`）；`Vec3Up` → `vec3_up`；`ObservableVec3`/`ObservableQuat` 保留 `on_dirty` 回调 + `version` + 只在值变化时触发；期望值以上游 `lib/*.js` 实现与 `babylite` skill 为准，测试覆盖正常路径 + 边界（零向量归一化、奇异矩阵求逆、镜像/退化轴分解、可选 epsilon 默认值）。

**3. `gpu` 契约与包拆分（并入 S1-gpu-contract）。** `moonbaby/gpu` 定义纯 MoonBit 契约：句柄结构体（内部持有后端 handle id + `&GpuBackend`）、描述符结构体、常量枚举 + 位 flags、`GpuError { kind, message }`、`GpuLimits`/`GpuFeatures`、`pub(open) trait GpuBackend`、`Surface` 接口、`Gpu::from_backend(...)` 构造入口；异步统一为 `on_done~ : (T) -> Unit` / `on_error? : (GpuError) -> Unit`（与 S0 气质一致，不出现 `JsPromise`）。`gpu` 不 import `gpu/js` 或 `gpu/mock`；调用方显式注入后端。

**4. `gpu/js` 浏览器后端与全量绑定。** `tools/fetch_webgpu_types.sh` 拉取固定版本的 `@webgpu/types`（版本 + sha256 写入脚本，缓存 `.repos/`，dev-only）；`tools/gen_gpu_binding.mjs`（Node 脚本，dev-only）从它生成 `moonbaby/gpu/js/generated_*.mbt` 的类型/描述符/调用壳（带 provenance 头，不手改，重跑 `git diff --exit-code`）。手写适配层放 `gpu/js/` 其余文件：资源表（Int handle ↔ JS 对象，创建登记、destroy 移除）、描述符转换（MoonBit 结构体 → JS 对象字面量）、Promise → `on_done`/`on_error` 桥、`DOMException`/验证错误 → `GpuError`、`navigator.gpu` 与 canvas `getContext("webgpu")` 入口（`navigator_gpu() -> @gpu.Gpu?`、`canvas_context(canvas : @js.JsValue) -> @gpu.Surface?`，保留 S0 名字）。`gpu/js` 是唯一包含 `extern "js"` 与 DOM 的 GPU 包。

**5. `gpu/mock` 录制型 mock。** `gpu/mock` 用纯 MoonBit 实现 `GpuBackend`：按调用顺序记录「调用名 + 关键参数」，支持字符串/结构化断言；提供注入开关（adapter 为 None、requestDevice/mapAsync 拒绝、可配置 limits/features/回读字节）；测试既跑契约 → mock 的调用序列（S0 清屏/回读链路 + S1 代表操作），也覆盖成功/失败/生命周期分支。mock 不碰 JS，可在 wasm-gc 跑测试。

**6. `demo/00-smoke` 迁移。** `demo/00-smoke/main` 改为 import `andares/moonbaby/gpu` 契约 + `andares/moonbaby/gpu/js` 后端；画布仍由页面的 `document.getElementById('gpu')` 传入 `gpu/js` 的 `canvas_context`；清屏/回读调用改走契约句柄；`#smoke-status` 写 `MOONBABY_SMOKE_OK 51,102,153,255` 不变，`tools/smoke_chrome.sh` 不变。原 `gpu/gpu_test.mbt` 的 fake `navigator.gpu` 测试迁到 `gpu/js`（保留事件顺序断言），纯契约测试留在 `gpu`。

**7. 门禁、清单与收口。** 新增 `tools/check_pure_layers.sh` 扫描 `moonbaby/math`、`moonbaby/gpu`、`moonbaby/gpu/mock`（及后续纯层）的 `extern "js"`/`@js`/`@moonkit/js`/`@gpu/js`/`#external`/DOM 标识并检查 `gpu/js` 不被纯层 import；接入 `tools/ci.sh` 并加纯包 wasm-gc check/test。`tools/parity.mbtx` 增加人工证据清单（`tools/parity-evidence.txt`：上游符号 → moonbaby 符号 + 测试文件），math 已移植符号标 `ported`，其余按阶段 `deferred:S<n>`；重新生成 `docs/parity.md` 并保持 `git diff --exit-code`。

## Data & contracts

目录树（S1 结束后新增/变更）：

```text
moonbaby/
├── moon.mod                     supported_targets = "+js+wasm-gc"（preferred_target = "js"）
├── moon.pkg                     根载体包保持 supported_targets = "js"
├── math/                        纯 MoonBit 数学（js + wasm-gc，无 extern "js"）
│   ├── moon.pkg
│   ├── vec2.mbt / vec3.mbt / vec4.mbt / mat4.mbt / quat.mbt / color.mbt
│   ├── aabb.mbt / ray.mbt / spherical.mbt / polar.mbt / transform.mbt / observable.mbt
│   └── *_test.mbt
├── gpu/                         纯 MoonBit 契约（js + wasm-gc）
│   ├── moon.pkg
│   ├── types.mbt / descriptors.mbt / backend.mbt / error.mbt / surface.mbt / ...
├── gpu/js/                      浏览器 WebGPU 后端（supported_targets = "js"）
│   ├── moon.pkg
│   ├── generated_*.mbt          生成的 WebGPU 绑定（provenance 头，不手改）
│   └── resource_table.mbt / convert.mbt / promise.mbt / canvas.mbt / ...
├── gpu/mock/                    纯 MoonBit 录制型 mock（js + wasm-gc）
│   ├── moon.pkg
│   └── mock.mbt / ...
demo/00-smoke/main/              迁移到 gpu 契约 + gpu/js 后端
tools/check_pure_layers.sh       纯层无 JS 泄漏门
tools/fetch_webgpu_types.sh      拉取固定版本 @webgpu/types（dev-only，sha256 校验）
tools/gen_gpu_binding.mjs        WebGPU 绑定生成器（dev-only，生成物可复现）
tools/parity-evidence.txt        parity 人工证据清单（数学符号 → moonbaby 符号 + 测试）
```

`math` 符号范围（D3；上游 `index.d.ts`）：

- 类型：`Vec2`、`Vec3`、`Vec3Tuple`、`Vec3Up`（→ `vec3_up`）、`Vec4`、`Mat4`、`Quat`、`Color3`、`Color4`、`CompatColor4`、`Aabb`、`GridVec3`、`Ray`、`SphericalCoordinates`、`PolarCoordinates`、`DecomposedTransform`、`ObservableVec3`、`ObservableQuat`。
- Vec3 函数：`vec3`、`writeVec3`、`addVec3`/`addVec3InPlace`/`addVec3ToRef`、`subtractVec3`/`subtractVec3InPlace`/`subtractVec3ToRef`、`scaleVec3`/`scaleVec3InPlace`/`scaleVec3ToRef`、`crossVec3`/`crossVec3InPlace`/`crossVec3ToRef`、`dotVec3`、`lengthVec3`、`lerpVec3`/`lerpVec3InPlace`/`lerpVec3ToRef`、`negateVec3`/`negateVec3InPlace`/`negateVec3ToRef`、`normalizeVec3`/`normalizeVec3InPlace`/`normalizeVec3ToRef`、`normalizeVec3TupleOrUp`、`slerpVec3ToRef`。
- Vec2/Polar：`normalizeVec2ToRef`、`polarFromVec2ToRef`、`polarToVec2ToRef`、`addPolarToRef`、`subtractPolarToRef`、`multiplyPolarToRef`、`dividePolarToRef`、`scalePolarToRef`。
- Spherical：`sphericalFromVec3ToRef`、`sphericalToVec3ToRef`、`addSphericalToRef`、`subtractSphericalToRef`、`multiplySphericalToRef`、`divideSphericalToRef`、`scaleSphericalToRef`。
- Mat4：`createIdentityMat4`、`createScalingMat4`、`createTranslationMat4`、`createLookAtMat4LH`、`createMat4FromQuat`、`createPerspectiveMat4LH`、`composeMat4`、`composeMat4IntoBuffer`、`decomposeMat4`、`invertMat4`、`tryInvertMat4ToRef`、`multiplyMat4`、`multiplyMat4IntoBuffer`、`maximizeMat4InPlace`、`setMat4Translation`、`writeLookAtMat4LHIntoBuffer`、`writeMat4FromLookDirectionLHIntoBuffer`、`writeMat4FromLookDirectionRHIntoBuffer`、`writeMat4FromQuatIntoBuffer`。
- Quat：`createQuatFromLookDirectionRH`、`createQuatFromRotationMat4`、`writeQuatFromRotationMat4IntoRef`、`eulerXYZToQuatTuple`、`quatToEulerXYZTuple`、`quatToBabylonEulerToRef`、`quatToBabylonAlphaBetaGammaToRef`。
- Aabb/Ray：`computeAabb`、`createPickingRay`。
- Observable：`ObservableVec3`（`constructor(x, y, z, on_dirty)`、getter/setter `x`/`y`/`z`、`set`、`copyFrom`、`toArray`）、`ObservableQuat`（`constructor(x, y, z, w, on_dirty)`、getter/setter `x`/`y`/`z`/`w`、`set`、`copyFrom`、`toArray`、`version`）。

契约语义清单（并入 `specs/S1-gpu-contract.md`）：

- **句柄与生命周期**：每类 GPU 资源是 MoonBit 结构体（内部 handle id + 后端引用），`#external`/JS 对象只允许在 `gpu/js` 内部；显式 `destroy`/`release`，销毁后行为确定（定义好的错误或 no-op），不依赖 GC。
- **后端分派**：`gpu` 只依赖 `pub(open) trait GpuBackend`/接口，不 import `gpu/js`/`gpu/mock`；后端由调用方显式注入（`Gpu::from_backend` 或等价入口）；后端名与能力可查询。
- **异步**：`request_adapter`/`request_device`/`map_async` 等统一 `on_done~` / `on_error? : (GpuError) -> Unit` 回调；契约不出现 `@js.JsPromise`；JS 后端内部桥接 Promise，成功/失败都回调契约。
- **错误**：JS 异常/`DOMException`/Promise reject/validation error 统一映射为 `GpuError { kind, message }`；mock 可注入失败；上层不捕获原始 JS 异常。
- **描述符/枚举/flags**：全部是纯 MoonBit 结构体、常量 enum、位 flags（`Int32`/`Int64` 掩码 + 常量，如 `BUFFER_USAGE_MAP_READ`），可纯构造与断言；JS 后端负责转 JS 对象字面量；字段名不要求与 WebGPU JS 逐字一致，但语义映射可核对。
- **Surface**：契约提供 `configure` / `current_texture`（或 `current_texture_view`）/ `present`（JS 后端 no-op）/ capabilities 查询；canvas 获取与 `getContext("webgpu")` 留在 `gpu/js`；`gpu/js` 入口保留 S0 名字：`navigator_gpu() -> @gpu.Gpu?`、`canvas_context(canvas : @js.JsValue) -> @gpu.Surface?`。
- **WGSL**：shader module 描述符只含 WGSL 源字符串（+ label 等）；编译信息用纯 MoonBit 结构（message/kind/line/pos）；不存在按后端生成 shader 语言的分支。
- **能力**：adapter/device 的 `features`/`limits` 映射为 `GpuFeatures`（位集合）与 `GpuLimits`（纯 struct）；JS 后端填真实值，mock 可配置。
- **全量绑定清单**：至少覆盖 `Gpu`/Adapter/Device/Queue/Buffer/Texture/TextureView/Sampler/ShaderModule/BindGroupLayout/BindGroup/PipelineLayout/RenderPipeline/ComputePipeline/CommandEncoder/RenderPassEncoder/ComputePassEncoder/CommandBuffer/QuerySet/Surface 与对应描述符/枚举/flags/copy/readback；按 WebGPU 生成面补全。

mock 记录契约：有序日志「调用名 + 关键参数」；测试用字符串/快照断言（`debug_inspect` 或字符串比较，`moon test --update` 后必须 review diff）；S0 清屏链路日志包含 `requestAdapter`、`requestDevice`、`getPreferredCanvasFormat`、`configure`、`getCurrentTexture`、`beginRenderPass`、`pass.end`、`submit` 等等价调用；S1 增加 buffer/texture 创建、shader module、bind group/layout、render/compute pipeline、command encoder/pass、copy/readback 等价调用。

CI 门契约：

- `tools/check_pure_layers.sh`：扫描 `moonbaby/math`、`moonbaby/gpu`、`moonbaby/gpu/mock`（及后续纯层）源码，禁止 `extern "js"`、`@js`、`@moonkit/js`、`@gpu/js`、`#external`、DOM 标识（`navigator`/`document`/`window`/`HTMLCanvasElement` 等）；并检查纯层不 import `gpu/js`；违规非零退出。
- `tools/ci.sh`：加入 `tools/check_pure_layers.sh` 与纯包 wasm-gc check/test（`moon check --deny-warn --target wasm-gc`、`moon test --target wasm-gc --deny-warn`，路径指向 `moonbaby/math`、`moonbaby/gpu`、`moonbaby/gpu/mock`；实测 M1 后写定）。
- `tools/check_coverage.sh`：自动纳入新增库包（`math`、`gpu`、`gpu/js`、`gpu/mock`）；每个库包 100% 分支；JS extern 薄壳用 fake `navigator.gpu` 集成测试触达，确不可达才 `#coverage.skip` 并写理由。
- 生成物可复现：CI 里跑 `tools/fetch_webgpu_types.sh` + `node tools/gen_gpu_binding.mjs`，`git diff --exit-code -- moonbaby/gpu/js/generated_*.mbt`（`tools/parity.mbtx` 同理保持 `git diff --exit-code -- docs/parity.md`）。

## Files

| 文件 | 职责 |
| --- | --- |
| `specs/s0已经完成-s1可以开工-同时加入s1-增补工作项-提前做好webgpu接口抽.md` | 本 spec（S1 执行 spec，并入 S1-gpu-contract） |
| `specs/S1-gpu-contract.md` | S1 gpu 契约增补细则（保留参考，本文并入执行） |
| `specs/PLAN.md` | 路线状态更新：S1 交付与 D2/D3 决策 |
| `moonbaby/moon.mod`、`moonbaby/moon.pkg` | 模块支持目标放开到 js+wasm-gc；根载体包保持 js-only |
| `moonbaby/math/moon.pkg`、`moonbaby/math/*.mbt` | 纯 MoonBit math 包（全部纯数学符号 + 测试） |
| `moonbaby/gpu/moon.pkg`、`moonbaby/gpu/*.mbt` | 纯 MoonBit gpu 契约：类型/描述符/枚举/flags/错误/能力/`GpuBackend`/`Surface` |
| `moonbaby/gpu/js/moon.pkg`、`moonbaby/gpu/js/*.mbt` | JS 后端：生成的全量 WebGPU 绑定、资源表、描述符转换、Promise/错误桥、canvas 入口（js-only） |
| `moonbaby/gpu/mock/moon.pkg`、`moonbaby/gpu/mock/*.mbt` | 纯 MoonBit 录制型 mock 后端与测试辅助 |
| `moonbaby/math/*_test.mbt`、`moonbaby/gpu/*_test.mbt`、`moonbaby/gpu/js/*_test.mbt`、`moonbaby/gpu/mock/*_test.mbt` | math/契约/mock/js 后端测试；S0 fake navigator 链路迁移到 gpu/js |
| `demo/00-smoke/main/main.mbt`、`demo/00-smoke/main/moon.pkg` | 显式 import gpu 契约 + gpu/js 后端，保持冒烟输出 |
| `tools/check_pure_layers.sh` | 纯层无 JS 泄漏门 |
| `tools/fetch_webgpu_types.sh`、`tools/gen_gpu_binding.mjs` | 固定 WebGPU 类型来源与可复现绑定生成器 |
| `tools/ci.sh`、`tools/check_coverage.sh`、`tools/parity.mbtx`、`tools/parity-evidence.txt` | CI 门接入、覆盖率门、parity 证据与生成 |
| `docs/parity.md`、`docs/toolkit.md`、`docs/demos.md`、`docs/research-render-backends.md` | 三张清单与调研落地指针 |
| `AGENTS.md`、`moonbaby/README.mbt.md`、`moonbaby/README.zh-CN.md`、`skills/moonbaby/SKILL.md` | 现状/命令/布局索引同步 |
| `.agents/memory/ARCHITECTURE.md`、`.agents/implementations/<record>.md` | layering/决策记录与 change record |

## Milestones

### M1 契约骨架与目标隔离验证
- 改 `moonbaby/moon.mod` `supported_targets = "+js+wasm-gc"`；建 `moonbaby/math`、`moonbaby/gpu`、`moonbaby/gpu/js`、`moonbaby/gpu/mock` 包骨架；`gpu` 定义核心契约（句柄/描述符/枚举/flags/错误/`GpuBackend`/`Surface`/异步回调约定）；`gpu/js` 声明 `supported_targets = "js"`；`moonkit` 清单按最小改动处理（现状已包级 js-only，实测确认）。
- 验收：`moon fmt --check`；`moon check --deny-warn --target js`；`moon check --deny-warn --target wasm-gc moonbaby/math moonbaby/gpu moonbaby/gpu/mock` 通过；纯包无 `extern "js"`/`@js`；把实测命令/输出记进 change record 或调研笔记。

### M2 math 全量纯数学符号
- `moonbaby/math` 实现 Data & contracts 列出的全部类型/函数与 Observable 类；测试覆盖正常路径 + 边界（列主序、LH 矩阵、退化/奇异/镜像分解、零向量、epsilon 默认、out 参数、on_dirty 仅在变化时触发）。
- 验收：`moon test --target js --deny-warn`（math）与 `moon test --target wasm-gc --deny-warn moonbaby/math` 通过；math 覆盖率 100%；`pkg.generated.mbti` 与上游机械映射核对。

### M3 gpu 契约完整化 + gpu/js 全量绑定 + smoke 迁移
- 补齐契约全部对象/描述符/枚举/flags/能力/limits/异步/错误/Surface；`tools/fetch_webgpu_types.sh` + `tools/gen_gpu_binding.mjs` 生成 `gpu/js` 全量绑定（固定版本+sha256、provenance 头、可复跑）；手写资源表/描述符转换/Promise 桥/错误映射/`navigator_gpu()`/`canvas_context`；迁移原 `gpu_test.mbt` fake navigator 链路到 `gpu/js`（保留事件顺序覆盖）；`demo/00-smoke` 迁移。
- 验收：`moon test --target js --deny-warn` 全绿；`tools/smoke_chrome.sh` 通过并输出 `MOONBABY_SMOKE_OK 51,102,153,255`；生成器重跑 `git diff --exit-code`；`gpu` 公开 `.mbti` 无 JS/DOM；`gpu/js` 是唯一含 `extern "js"` 的 GPU 包。

### M4 gpu/mock 录制后端与调用序列差分
- `gpu/mock` 实现 `GpuBackend`：有序日志（调用名 + 关键参数）、注入返回/失败、可配置 limits/features/回读字节；契约 + mock 测试覆盖 S0 清屏/回读链路与 S1 代表操作；失败/生命周期分支覆盖。
- 验收：`moon test --target wasm-gc --deny-warn moonbaby/gpu moonbaby/gpu/mock` 通过；mock 日志断言通过；所有库包 100% 分支覆盖（`tools/check_coverage.sh`）。

### M5 门禁、清单与文档收口
- `tools/check_pure_layers.sh` 落盘并接入 `tools/ci.sh`；`tools/ci.sh` 加纯包 wasm-gc check/test；`tools/check_coverage.sh` 实测纳入新包；`tools/parity.mbtx` + `tools/parity-evidence.txt` 生成 `docs/parity.md`（math 已移植 `ported`，其余按阶段 deferred）；更新 `docs/toolkit.md`/`docs/demos.md`/`specs/PLAN.md`/`docs/research-render-backends.md`/`AGENTS.md`/README/skill/`ARCHITECTURE.md`；写 change record；本地 git commit。
- 验收：`tools/ci.sh` 全绿；`git diff --exit-code` 检查 parity/生成物稳定；无 native 依赖/无跨语言 shader 代码；change record 落盘。

## Verification

```bash
# 工作区（js）
moon fmt --check
moon check --deny-warn --target js
moon test --target js --deny-warn

# 纯层（wasm-gc；路径按 moon 实际语法）
moon check --deny-warn --target wasm-gc moonbaby/math moonbaby/gpu moonbaby/gpu/mock
moon test --target wasm-gc --deny-warn moonbaby/math moonbaby/gpu moonbaby/gpu/mock

# 覆盖率（新增库包自动纳入，要求 100% 分支）
tools/check_coverage.sh

# 纯层无 JS 泄漏门
tools/check_pure_layers.sh

# 清单/生成物可复现
tools/fetch_upstream.sh && moon run --target native tools/parity.mbtx && git diff --exit-code -- docs/parity.md
tools/fetch_webgpu_types.sh && node tools/gen_gpu_binding.mjs && git diff --exit-code -- moonbaby/gpu/js/generated_*.mbt

# 无头 Chrome 冒烟（输出 MOONBABY_SMOKE_OK 51,102,153,255）
tools/smoke_chrome.sh

# 全部 CI 门
tools/ci.sh
```

人工检查：
- `moonbaby/gpu/pkg.generated.mbti` 与 `moonbaby/math/pkg.generated.mbti` 中无 `@js`、`#external`、`JsValue`、DOM 类型；`gpu/js` 是唯一含 `extern "js"` 的 GPU 包。
- `gpu` 契约不 import `gpu/js`/`gpu/mock`；demo 显式选择 `gpu/js`。
- `demo/00-smoke` 页面行为/输出与 S0 一致（DOM 契约不变）。
- 生成物与手写适配代码分离，生成器可复跑；无 native/shader 转译代码混入。
- 第一个真实渲染 demo 按 D2 留在 S2；S1 的可跑验证是 00-smoke + mock/JS 后端测试。

## Risks

- **S1 体量偏大**：math 约 70 个函数 + 全量 gpu 绑定 + 契约 + mock + CI 门。缓解：math 机械映射且有上游实现可对照；绑定生成保持薄；契约只做 WebGPU 形状、不搬验证核心；native/真实 demo 明确 Out；若确实超出，优先保契约边界与核心 API 正确性，把偏差记进 `specs/PLAN.md`，不降低边界。
- **MoonBit 多目标清单坑**：`supported_targets = "+js+wasm-gc"` 与包级 js-only、工作区/依赖交互可能有约束；wasm-gc `moon check` 还可能刷新 `pkg.generated.mbti`。缓解：M1 先做最小实测并记录命令/输出；必要时 wasm-gc 检查加 `--no-mbti`、js 限制只下沉到包级；不得静默退回「纯包也 js-only」。
- **覆盖率和 extern 薄壳**：生成绑定与手写转换增大覆盖面；`extern "js"` 薄壳无法直接覆盖。缓解：生成物保持薄；fake `navigator.gpu` 集成测试 + mock 触达调用链；`#coverage.skip` 仅确不可达且写理由。
- **迁移破坏 S0 demo/测试**：包路径与 API 改动涉及现有调用点。缓解：保持冒烟输出契约与命令不变；先写契约/mock 测试再迁移；每个里程碑跑 `tools/ci.sh`。
- **math 语义漂移**：列主序、左手系、镜像/退化分解、epsilon 默认等容易与上游不一致。缓解：以 `babylite` skill 与上游 `lib/*.js` 为准写边界测试；parity evidence 记录测试文件；数学公式对照上游逐一核。
- **范围蔓延到 native/shader/demo**：看到 native 路径容易顺手接 `wgpu_mbt` 或提前做 S2 demo。缓解：Out 列表与 D2/D3 明确；native N0 是 S1 之后的独立工作项，不混入本 spec 验收。

## Open questions

（无——崔总 2026-12-29 已确认：S0 完成、S1 开工并并入 S1-gpu-contract；第一个真实 demo 在 S2（D2）；math 覆盖上游全部纯数学符号（D3）。）
