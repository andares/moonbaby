# SPEC: moonbaby S1 增补 — gpu 契约与可替换后端（WebGPU 形状）

> 状态：已并入 S1 执行 spec（`specs/s0已经完成-s1可以开工-同时加入s1-增补工作项-提前做好webgpu接口抽.md`）并按之实现；2026-12-30 经收口 spec 完成生成式绑定后验收完成；本文件保留作 gpu 契约细则参考。
> 原状态：S1 增补工作项 spec（崔总 2026-12-29 确认，按 `docs/research-render-backends.md` 的建议执行）。
> 与 S1 原计划的关系：S1 原有工作（`math`、`gpu` 全量 WebGPU 绑定、录制型 mock）不变；本 spec 规定其中 `gpu` 部分的契约、后端边界、目标隔离与验收，避免 S1 生成的 WebGPU 绑定直接把 JS 对象形态固化到上层。`math` 的具体工作由 S1 主 spec 负责，本 spec 不重复。

## Context

S0 已完成（2026-12-29）：当前仓库是 `moon.work` 工作区，主模块在 `moonbaby/`，已有 `moonbaby/gpu` 最小 WebGPU 绑定（约 400 行，`#external` JS 对象 + `extern "js"` 内联）、`moonkit/js`、`demo/00-smoke` 与 CI 门。`moonbaby/moon.mod`、`moonbaby/gpu/moon.pkg` 目前都是 `supported_targets = "js"`。

S1 原计划把 `gpu` 扩成「全量 WebGPU 绑定（spec 生成）+ 录制型 mock」。调研（`docs/research-render-backends.md`）的结论是：

- 上游 Babylon Lite 没有后端抽象（1,499 个 TS 文件中 252 个直接出现 `GPU*` 类型，313 个提到 WGSL）；跨后端的缝必须由 moonbaby 在移植时自己划。
- MoonBit 支持多目标，但 `extern "js"` 只能在 JS 后端使用；跨后端不是「一份代码直接调用所有 GPU API」，而是 **一份 WebGPU 形状的 MoonBit 契约 + 每目标一个后端实现**。
- 当前 `gpu` 还很小（约 400 行），在 S1 生成完整绑定前定契约成本最低；如果直接生成 JS 对象直绑，后面会锁死 JS 后端（参考 `three.mbt` 的 6.5k 行直绑没有后端接口）。
- 原生后端（Vulkan/Metal/D3D12）不在 S1 落地；S1 只把缝留对：纯 MoonBit 契约、JS 后端、mock 后端。未来 native 优先走 `wgpu-native`（`wgpu_mbt`），WGSL 保持唯一 shader 源。
- 一致性要求可以分级：不追求跨后端像素一致；能力/限制用查询与显式降级表达。后续提高一致性的事项已登记在 `.agents/memory/FUTURE.md`。

崔总 2026-12-29 决定：按调研建议执行，把「渲染 API 契约 + 后端 seam」这部分工作加入 S1。

## Goal

S1 结束时，`gpu` 层满足：

1. `moonbaby/gpu` 是**纯 MoonBit 的 WebGPU 形状契约包**：句柄、描述符、枚举/flags、能力与 limits、错误、后端 trait、`Surface`/canvas 语义都在 MoonBit 中定义；公开 API 不出现 `#external` JS 对象、`@js.JsValue`、DOM 类型。
2. `moonbaby/gpu/js` 是浏览器 WebGPU 后端：唯一包含 `extern "js"` 与 `navigator.gpu` 调用的包；承载 S1 原定的全量 WebGPU 绑定（由 WebGPU spec/IDL 生成或半生成），把 JS 对象藏在后端句柄表后面，对上层只输出契约类型。
3. `moonbaby/gpu/mock` 是纯 MoonBit 录制型 mock 后端：记录后端调用序列与参数，可做快照断言；不依赖浏览器/GPU，可在 wasm-gc 上运行测试。
4. 现有 `demo/00-smoke` 经 JS 后端跑通，无头 Chrome 冒烟输出保持 `MOONBABY_SMOKE_OK 51,102,153,255`；所有库包 100% 分支覆盖率门通过。
5. 纯层（契约、mock、根包以外的纯逻辑包）可在 `wasm-gc` 目标检查/测试；JS 专属依赖只在 js-only 包中出现。CI 有「纯层不得泄漏 JS」的自动门。
6. WGSL 保持唯一 shader 源：契约里的 shader module 只接收 WGSL 源码字符串与编译信息；不引入 GLSL/HLSL/MSL 分支，不调用任何外部 shader 转译器。

## Scope

### In（S1 增补交付）

- **包拆分与边界**（命名可按 MoonBit 限制微调，但边界不得改变）：
  - `moonbaby/gpu/`：纯 MoonBit 契约包（public 类型/操作 + `pub(open) trait` 后端接口 + 能力/错误/异步回调约定）。
  - `moonbaby/gpu/js/`：JS 后端实现包，`supported_targets = "js"`，只在这里 import `andares/moonkit/js`、写 `extern "js"`、访问 `navigator.gpu`/canvas。
  - `moonbaby/gpu/mock/`：纯 MoonBit 录制型 mock 后端，可在 js 与 wasm-gc 测试。
  - 暂不建 `gpu/native` 实现；契约接口为未来 native 留位（不把 API 写死成 JS 形态）。
- **契约内容**（覆盖 S1 原计划的全量绑定面；实现时至少覆盖下列对象与语义）：
  - 对象/句柄：`Gpu`/`Instance`、Adapter、Device、Queue、Buffer、Texture、TextureView、Sampler、ShaderModule、BindGroupLayout、BindGroup、PipelineLayout、RenderPipeline、ComputePipeline、CommandEncoder、RenderPassEncoder、ComputePassEncoder、Keyboard/CommandBuffer（按实际生成命名）、QuerySet（如需）；以及 `Surface`/`CanvasContext` 的抽象。
  - 数据：buffer/texture/sampler/pipeline/bind group/encoder/pass 的描述符，usage/format/enum/flags；统一使用 MoonBit 结构体、常量 enum、位 flags 表示。
  - 语义：创建/销毁（显式 lifetime，不依赖 GC）、配置、提交、等待/同步、错误、能力与 limits 查询；`mapAsync`/`requestAdapter`/`requestDevice` 的异步结果。
  - `Surface` 语义：configure / acquire / present / capabilities；canvas 的创建与 `getContext("webgpu")` 留在 `gpu/js`（或未来的 web/platform 包），契约只接收/返回抽象 surface 句柄。
  - WGSL：shader 模块源固定为 WGSL 字符串；编译信息用 MoonBit 结构体（message/kind/line/pos）；不出现后端 shader 语言类型。
- **全量 WebGPU 绑定**：在 `gpu/js` 中按 S1 原计划生成/落地（spec/IDL 驱动；生成文件可提交并标 provenance；不手改生成物），JS 侧对象通过后端资源表映射为 MoonBit 句柄；契约操作转发到后端 trait。
- **mock 后端**：记录每次后端调用的名字与参数（至少覆盖 S0 清屏/回读链路 + S1 代表操作：buffer/texture 创建、shader module、bind group/layout、render/compute pipeline、command encoder/pass、submit、copy/readback）；支持注入返回/失败模式；测试用快照/调用日志断言。原 S0 `gpu_test.mbt` 的 fake-`navigator.gpu` 测试保留为 `gpu/js` 的集成测试或改写为后端测试，不得丢失事件顺序覆盖。
- **目标隔离**：
  - `moonbaby/moon.mod`：`preferred_target` 保持 `js`；`supported_targets` 放开到 `js` + `wasm-gc`（按 MoonBit 清单语法，以工具链实测为准）。
  - `moonbaby/gpu` 与 `moonbaby/gpu/mock`：不设 js-only 限制、不 import `moonkit/js`、无 `extern "js"`；在 `js` 与 `wasm-gc` 上可 check/test。
  - `moonbaby/gpu/js`：`supported_targets = "js"`；`moonkit/js` 只被 js-only 包引用。`moonbaby/moon.pkg`（README 载体包）保持 js-only（其 README 代码块依赖 JS）。
  - 若现有 `moonkit/moon.mod`/工作区清单在 `wasm-gc` 检查时产生限制，按最小改动调整清单（把 js 限制下沉到 `moonkit/js` 包级），不得通过把纯包降到 js-only 来绕过。
- **Demo 与测试**：`demo/00-smoke/main` 改为显式选择 `gpu/js` 后端并传入 canvas 句柄，冒烟 DOM 契约不变；新增/迁移测试覆盖契约、mock、JS 后端和错误路径；纯包在 wasm-gc 上跑测试。
- **CI 门**：
  - 纯层禁止 JS 依赖的自动检查（新增脚本并接入 `tools/ci.sh`）：扫描 `moonbaby/gpu`、`moonbaby/gpu/mock` 以及后续纯逻辑包，禁止 `extern "js"`、`@js`、`@moonkit/js`、`@gpu/js`、`#external`、DOM 相关标识；同时检查 `gpu/js` 不反向被纯包 import。
  - 在 `tools/ci.sh` 增加纯包 `--target wasm-gc` 的 check/test（路径按工具链实际语法）。
  - `tools/check_coverage.sh` 覆盖新增库包（契约/mock/js 后端），仍要求 100% 分支覆盖；JS extern 薄壳用 fake navigator 集成测试或经后端调用覆盖，确不可达分支才用 `#coverage.skip` 并写理由。
- **文档与清单**：`specs/PLAN.md` 记录 S1 增补 spec 指针；`docs/research-render-backends.md` 顶部标注「落地工作项见本 spec」；`docs/toolkit.md` 若新增 moonkit 包则同步（本 spec 原则上不新增 moonkit 包）；不修改 `docs/parity.md`（`gpu` 不是上游公开 API）。

### Out（S1 不做）

- **不实现 native 后端**（Vulkan/Metal/D3D12），不引入 `wgpu_mbt`/`wgpu-native`/`moonwgpu` 依赖，不提交 C stub/native 链接配置；调研报告 §5.2 的 N0 spike 是 S1 之后的独立试验，不阻塞 S1 验收。
- 不做原生窗口/`Surface` 的 native 实现（只有抽象接口和 JS canvas 实现）；不做 offscreen native 渲染。
- 不做 shader 跨语言转译（GLSL/HLSL/MSL 生成）、不接 Naga/Tint/moonnaga；WGSL 只作为字符串进入契约。
- 不追求跨后端像素级一致、不建立跨后端像素差分基线（一致性提升事项在 `.agents/memory/FUTURE.md`）。
- 不改上游公开 API 机械映射规则（`PORTING.md`）；不把 `gpu` 内部契约当作对外 `moonbaby` API 发布面。
- 不做 S1 原计划之外的完整场景/材质/网格功能；`math` 由 S1 主 spec 负责，不在本 spec 重复。

## Decisions

- **D1（崔总 2026-12-29）**：采用 `docs/research-render-backends.md` 的建议：`gpu` 层采用 WebGPU 形状的 MoonBit 契约 + 可替换后端；不自研 Vulkan/D3D/Metal 通吃的低层抽象；Vulkan 等作为未来后端实现（优先 wgpu-native）。
- **D2（崔总 2026-12-29）**：S1 只落「契约 + JS 后端 + mock 后端」的薄抽象；native 后端不在 S1 实现，未来 native 首期从 offscreen/readback 开始，窗口 surface 后补。
- **D3**：公开契约不暴露 JS/DOM：`@js.JsValue`、`#external` JS 对象、`navigator.gpu`、`HTMLCanvasElement` 等只允许出现在 `gpu/js`（及未来的 `web`/`facade`）；纯层不得 import js-only 包。
- **D4**：WGSL 是唯一 shader 源；契约只传 WGSL 字符串/编译信息；不为其他后端起手写 shader 分支。
- **D5**：目标隔离采用「模块放开 `js`+`wasm-gc`、js 专属包声明 `supported_targets = "js"`」，契约/mock 在 wasm-gc 上可测；后续 native 目标按同样模式加 `gpu/native`。
- **D6**：一致性按能力/limits 查询与显式降级处理，不要求跨后端像素一致；一致性提升登记为 FUTURE 事项。

## Approach

**1. 先立契约与清单（不先写新绑定）。** 在 `moonbaby/gpu` 定义纯 MoonBit 的句柄/描述符/枚举/flags、`GpuError`、能力与 limits、回调式异步约定（沿用 S0 `on_done~` / `on_error?` 的气质，或与 S1 主 spec 协商后的统一异步形态，但不能暴露 JS Promise 类型）、`GpuBackend` trait 与 `Surface` 接口。`Gpu`/Device 等对象持有后端引用（trait 对象或等价后端分派），上层只依赖契约。参考 moonwgpu 的 `Hal` 接口分层，但只实现 moonbaby 需要的子集，不搬完整规范校验器。

**2. 生成/实现 JS 后端。** 把 S1 原定的 WebGPU 全量绑定放进 `moonbaby/gpu/js`：生成器从上游 WebGPU spec/IDL（或 `@webgpu/types` 等受控来源）产出描述符与 JS 调用代码；只用 `extern "js"` 内联 lambda 或 `moonkit/js` 桥。后端维护**资源表**把 MoonBit 句柄映射到 JS 对象（对象创建/销毁时登记/移除），并负责：
- 把 MoonBit 描述符转换成 WebGPU JS 对象字面量（不改上层数据）；
- 把 Promise 转成契约回调（含 reject → `on_error` / 统一错误）；
- 把 `DOMException`/验证错误映射为契约错误类型；
- 把 `navigator.gpu`、canvas `getContext("webgpu")` 封装成 `gpu/js` 的入口，向契约返回 `Gpu`/`Surface` 句柄；
- 将 generation/bindings 与手写适配代码分开，生成物有 provenance 头，不手改。

**3. 实现 mock 后端。** `gpu/mock` 用纯 MoonBit 表记录调用序列（调用名 + 关键参数），提供 `new()`、读取记录的方法、注入返回/失败模式的测试辅助（测试辅助可 `#cfg(target="test")` 或私有测试包）。提供与 S0 测试等价的清屏/回读序列断言，并增加 S1 代表操作（buffer/texture、shader module、bind group、render/compute pipeline、submit、copy 等）的快照/差分测试；mock 不用 JS、不碰 GPU。

**4. 迁移上层与 demo。** `demo/00-smoke/main` 从「直接 import `andares/moonbaby/gpu` 的 JS 入口」改为「import `andares/moonbaby/gpu` 契约 + `andares/moonbaby/gpu/js` 后端」，创建 JS 后端与 canvas surface，调用契约 API 完成清屏与读回；页面和 `tools/smoke_chrome.sh` 的 DOM 契约保持 `MOONBABY_SMOKE_OK 51,102,153,255`。原 `gpu_test.mbt` 的 fake-`navigator.gpu` 测试迁移到 `gpu/js`（或保留为集成测试），mock 测试补齐调用序列；确保契约/mock 在 wasm-gc 上运行。

**5. 清单与门禁。** 在 M1 尽早验证 `moonbaby/moon.mod` 的 `supported_targets` 放开与包级 js-only 组合在当前工具链上可用（当前 `moon 0.1.20261218`）；若模块/工作区清单有额外限制，按最小改动处理并在测试记录里写明证据。把纯层检查脚本接入 `tools/ci.sh`，并确认 `tools/check_coverage.sh` 自动纳入新包后能通过 100%。

## Data & contracts

目录树（S1 结束后新增/变更）：

```text
moonbaby/
├── moon.mod                     supported_targets = "+js+wasm-gc"（preferred_target = "js"）
├── moon.pkg                     根载体包，supported_targets = "js"（README.mbt.md 测试）
├── gpu/                        andares/moonbaby/gpu —— 纯 MoonBit 契约（js + wasm-gc）
│   ├── moon.pkg                 无 supported_targets 限制；无 extern "js"
│   ├── types.mbt                句柄/描述符/枚举/flags（公开 API）
│   ├── backend.mbt              pub(open) trait GpuBackend + Surface
│   ├── error.mbt                统一 GpuError（从错误码/消息到验证错误）
│   └── ...                      契约操作（按 S1 绑定面拆文件）
├── gpu/js/                     andares/moonbaby/gpu/js —— 浏览器 WebGPU 后端
│   ├── moon.pkg                 supported_targets = "js"; import gpu + moonkit/js
│   ├── ...                      生成的全量 WebGPU 绑定 + 资源表 + Promise/错误桥
├── gpu/mock/                   andares/moonbaby/gpu/mock —— 录制型 mock
│   ├── moon.pkg                 无 js-only；只 import gpu
│   └── ...                      调用记录、快照断言、返回/失败注入
└── ...
demo/00-smoke/main/
├── moon.pkg                     仍 supported_targets = "js"; import gpu + gpu/js
└── main.mbt                     显式创建 js 后端 + canvas surface
```

契约必须满足的语义清单：

- **句柄与生命周期**：每类 GPU 资源是 MoonBit 自己定义的值/句柄，不透明外部类型只允许在 `gpu/js` 内部出现；提供显式 destroy/release（或等价释放操作），销毁后行为确定（错误或明确定义的 no-op），不依赖 GC 回收 GPU 资源。
- **后端分派**：`gpu` 只依赖 trait/接口，不 import `gpu/js` 或 `gpu/mock`；后端由调用方（demo/facade/测试）显式注入。后端名称与能力可查询。
- **异步**：`request_adapter` / `request_device` / `map_async` / 等 GPU 异步操作通过契约回调或统一异步接口表达；契约代码不出现 `@js.JsPromise`。JS 后端内部包装 Promise，成功/失败都回到契约回调。
- **错误**：JS 异常/`DOMException`/Promise reject 统一映射为契约错误（含错误类别与消息）；mock 可注入失败；上层无需捕获原始 JS 异常。
- **描述符**：所有描述符字段可由纯 MoonBit 构造并断言；JS 后端负责最终 JS 对象字面量转换；不要求与上游 WebGPU JS 对象字段名逐字一致，但语义映射要可核对。
- **Surface**：契约提供 surface/canvas 抽象操作（configure/acquire/present/capabilities 等，按 S1 实际绑定面），浏览器 canvas 获取与 context 创建留在 `gpu/js`；未来 native 可在此接口下实现窗口 surface 或先只做 offscreen target。
- **WGSL**：shader module 描述符只含 WGSL 源字符串（+ label 等）；编译信息以纯 MoonBit 结构体返回；不存在按后端生成 shader 语言的分支。
- **能力**：adapter/device 的 limits/features 映射为纯 MoonBit 结构/查询；JS 后端填真实值，mock 填可配置值。

CI 门示例（脚本名可调整；语义必须落地）：

- `tools/check_pure_layers.sh`（或并入 `tools/ci.sh`）：对 `moonbaby/gpu`、`moonbaby/gpu/mock`、未来 `math`/`shader`/`material` 等纯层文件检查 `extern "js"`、`@js`、`moonkit/js`、`@gpu/js`、`#external` 的零出现；并检查 `gpu/js` 不被 `gpu` 契约/mock import。
- 纯包 wasm-gc 检查：`moon check --target wasm-gc` 与 `moon test --target wasm-gc` 作用于 `moonbaby/gpu`、`moonbaby/gpu/mock`（路径按工具链语法）；若某纯包暂无可测源码，至少确保空包/类型检查通过。
- `tools/check_coverage.sh`：自动纳入 `moonbaby/gpu*` 下的 `pkg.generated.mbti`；每个库包 100% 分支覆盖。新增 JS extern 文件如因薄壳不可覆盖，必须通过 fake `navigator.gpu` 的集成测试触达，不能简单 skip。

mock 记录契约：至少输出「调用名 + 关键参数」的有序日志，测试通过 `debug_inspect` / 字符串断言 / 快照（`moon test --update` 后须 review diff）比较；S0 清屏链路日志包含 `requestAdapter`、`requestDevice`、`getPreferredCanvasFormat`、`configure`、`getCurrentTexture`、`beginRenderPass`、`pass.end`、`submit` 等等价调用；S1 增加代表操作日志。

## Files

| 文件 | 职责 |
| --- | --- |
| `specs/S1-gpu-contract.md` | 本 spec（S1 增补工作项） |
| `moonbaby/moon.mod`、`moonbaby/moon.pkg` | 模块支持目标放开到 js+wasm-gc；根载体包保持 js-only |
| `moonbaby/gpu/moon.pkg`、`moonbaby/gpu/*.mbt` | 纯 MoonBit 契约：句柄/描述符/枚举/flags/错误/能力/`GpuBackend`/`Surface` |
| `moonbaby/gpu/js/moon.pkg`、`moonbaby/gpu/js/*.mbt` | JS 后端：生成的全量 WebGPU 绑定、资源表、Promise/错误桥、canvas 入口；`supported_targets = "js"` |
| `moonbaby/gpu/mock/moon.pkg`、`moonbaby/gpu/mock/*.mbt` | 纯 MoonBit 录制型 mock 后端与测试辅助 |
| `moonbaby/gpu/gpu_test.mbt`（及新增 `*_test.mbt` / `*_wbtest.mbt`） | 契约/mock/js 后端的黑盒/白盒测试；覆盖原 S0 链路与 S1 代表操作 |
| `demo/00-smoke/main/main.mbt`、`moon.pkg` | 显式创建 js 后端 + canvas surface，保持冒烟输出 |
| `tools/check_pure_layers.sh`（或等价 CI 步）、`tools/ci.sh`、`tools/check_coverage.sh` | 纯层无 JS 泄漏门、wasm-gc 检查、覆盖率门接入 |
| `specs/PLAN.md`、`docs/research-render-backends.md` | 记录 S1 增补 spec 指针/调研落地指向 |
| `.agents/memory/ARCHITECTURE.md` | 记录本决策（D10）与后续 native 触发点 |

## Milestones

### M1 契约骨架与清单（先验证目标组合）
- 建 `moonbaby/gpu` 纯契约包与 `gpu/mock` 空/骨架包、`gpu/js` 包边界；定义核心句柄/描述符/错误/后端 trait/Surface 接口与异步错误约定。
- `moonbaby/moon.mod` 放开 `js`+`wasm-gc`，`gpu/js` 保持 js-only；M1 内验证 `moon check --target wasm-gc` 在纯包上可用（记录实测证据；若清单有坑，调整模块/包声明，不降低目标）。
- 验收：契约/mock 无 `extern "js"`/`@js`；`moon fmt --check`、`moon check --deny-warn --target js` 通过；纯包 wasm-gc check 通过。

### M2 JS 后端与全量绑定
- 在 `gpu/js` 落地 S1 原定全量 WebGPU 绑定（spec/IDL 生成，资源表映射句柄，Promise→回调，错误映射，canvas/surface 入口）。
- 把 S0 的 `gpu` 调用、测试与 `demo/00-smoke` 迁到「契约 + js 后端」；冒烟 DOM 契约保持 `MOONBABY_SMOKE_OK 51,102,153,255`。
- 验收：`moon test --target js --deny-warn` 全绿；`tools/smoke_chrome.sh` 通过；全量绑定生成物可复现/有 provenance。

### M3 mock 后端与调用序列差分
- `gpu/mock` 记录 S0 清屏/回读链路和 S1 代表操作的调用序列；测试覆盖成功/失败分支与资源生命周期。
- 纯包在 wasm-gc 上跑 mock 测试；所有库包覆盖率 100%。
- 验收：`moon test --target wasm-gc`（纯包）通过；`tools/check_coverage.sh` 通过；mock 调用日志断言通过。

### M4 门禁与文档收口
- 新增纯层无 JS 泄漏检查并接入 `tools/ci.sh`；补齐 S1 增补文档指针（`specs/PLAN.md`、`docs/research-render-backends.md`、`AGENTS.md` 如需）；记录变更。
- 验收：`tools/ci.sh` 全绿；`git diff --exit-code` 检查生成文件/parity 稳定；无 native 依赖混入。

## Verification

```bash
# 全工作区（js）
moon fmt --check
moon check --deny-warn --target js
moon test --target js --deny-warn

# 纯层（路径按 moon 实际语法调整；至少覆盖 gpu 契约与 mock）
moon check --deny-warn --target wasm-gc moonbaby/gpu moonbaby/gpu/mock
moon test --target wasm-gc --deny-warn moonbaby/gpu moonbaby/gpu/mock

# 覆盖率（新增库包自动纳入，要求 100% 分支）
tools/check_coverage.sh

# 无头 Chrome 冒烟（输出 MOONBABY_SMOKE_OK 51,102,153,255）
tools/smoke_chrome.sh

# 纯层无 JS 泄漏门 + 全部 CI 门
tools/check_pure_layers.sh        # 若独立成脚本
tools/ci.sh
```

人工检查：
- `moonbaby/gpu` 公开 `.mbti` 中无 `@js`、`#external`、`JsValue`、DOM 类型；`gpu/js` 是唯一含 `extern "js"` 的 GPU 包。
- `gpu` 契约不 import `gpu/js`/`gpu/mock`；demo 显式选择 `gpu/js`。
- `demo/00-smoke` 的页面行为/输出与 S0 一致。
- 生成物与手写适配代码分离，生成器可复跑（`git diff --exit-code` 或脚本检查）。

## Risks

- **S1 预算被契约层撑大**：原 S1 估算 10–15k 行（含 math + gpu 全量绑定）。缓解：契约类型与全量绑定尽量同源生成；不搬 moonwgpu 的全套验证核心；mock 只做录制/断言；native 全部 Out；若确实超出，优先保契约边界和核心 API 的正确性，记录偏差到 `specs/PLAN.md` 而非降低边界。
- **MoonBit 多目标清单坑**：`supported_targets` 放开与工作区/依赖模块交互可能有约束。缓解：M1 先做最小清单验证并记录命令/输出；必要时把 js 限制下沉到包级；不得静默退回「纯包也 js-only」。
- **JS 转换开销/覆盖率**：生成绑定与手写适配代码增大覆盖面；extern 薄壳无法直接覆盖。缓解：生成物内部保持薄；fake `navigator.gpu` 集成测试覆盖调用链；确实不可达才 `#coverage.skip` 且写理由。
- **破坏 S0 demo/测试**：迁移包路径与 API 会改动现有调用点。缓解：保持冒烟输出契约与命令不变；先加契约/mock 测试再迁移；每个里程碑跑 `tools/ci.sh`。
- **范围蔓延到 native/shader 转译**：看到 native 路径容易顺手接 `wgpu_mbt`/Naga。缓解：Out 列表明确；native N0 作为 S1 后的独立工作项，不混入本 spec 验收。

## Open questions

（无——崔总 2026-12-29 已确认按 `docs/research-render-backends.md` 建议执行；包/类型命名可在实现时微调，但边界、目标隔离与验收条款不变。）
