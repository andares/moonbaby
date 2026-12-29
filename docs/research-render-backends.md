# moonbaby 跨渲染后端调研报告（2026-12-29）

> 范围：moonbaby 后续是否/如何从「WebGPU 浏览器直绑」扩展到 Vulkan 等原生 3D 渲染层；Godot 的多后端做法；在一致性要求不高时提前抽象渲染 API 层的成本。
> 事实基线（均按 2026-12-29 可访问版本核对）：本仓库 S0 状态；上游 `@babylonjs/lite` v1.48.0；MoonBit `moon 0.1.20261218` / `moonc v1.0.0-rc3+59b6157b9`；MoonBit 生态的 `moonbitstack/moonwgpu@0.3.2`、`moonbitstack/moonnaga@0.2.2`、`Milky2018/wgpu_mbt@0.16.2`、`moonbit-community/three@0.2.1`；Godot 4.8 文档与 4.6 源码。
> 标注：文中的「估算」均为工程量级判断，不是实测；版本相关的「目前」均截至上述日期。
> 落地状态（2026-12-29）：崔总已确认按本报告建议执行；S1 增补工作项见 `specs/S1-gpu-contract.md`，决策记录见 `.agents/memory/ARCHITECTURE.md` D10。

---

## 0. 结论摘要

1. **可以，而且现在动手最便宜。** MoonBit 确实支持多后端同一份源码（`js` / `wasm-gc` / `native` 等），但跨后端的正确姿势不是「把 WebGPU 调用换成 Vulkan 调用」——而是在 **MoonBit 里定义一层 WebGPU 形状的渲染 API 契约**，让浏览器 WebGPU 和原生 Vulkan/Metal/D3D12 分别作为它的后端实现。**不要自研 Vulkan 级抽象**；Vulkan 只是后端之一。
2. **MoonBit 生态已经有两条可走的原生路径，但都不是零成本：**
   - `Milky2018/wgpu_mbt`：绑定 `wgpu-native`（WebGPU C API，内部用 Rust wgpu 接 Vulkan/Metal/DX12/GLES），**自包含完整 WGSL 编译（Naga）**；45k 行 MoonBit，native-only；macOS 已支持，Linux/Windows 仍为实验性（headless Vulkan CI 跑通，真实窗口 surface 未验证）。这是最现实的 native 渲染路径。
   - `moonbitstack/moonwgpu` + `moonnaga`：纯 MoonBit 的 WebGPU API + HAL 后端分层，**设计非常好、可当参考/未来依赖**；已有 memory/Vulkan/Metal/GLES 后端，234 个测试在 wasm/wasm-gc/js/native 四目标同跑；但 Vulkan 只做 offscreen（无 surface）、D3D12/web 是桩、**moonnaga 的 SPIR-V 后端目前拒绝 `dpdx/dpdy` 导数、`textureStore`、原子操作、`arrayLength` 等 Babylon Lite 着色器实际使用的特性**。短期不能直接拿它跑完整 PBR/阴影。
3. **上游 Babylon Lite 没有后端抽象。** 在 `@babylonjs/lite` v1.48.0 的 `packages/babylon-lite/src` 中，1,499 个 `.ts` 文件里有 **252 个文件**直接出现 `GPU*` 类型，313 个文件提到 WGSL，58 个文件直接调 `createRenderPipeline`；`EngineContextInternal` 直接持有 `GPUDevice` / `GPUCanvasContext`。因此跨后端的缝必须由 moonbaby 在移植时自己划；上游另有一个 `@babylonjs/lite-gl`（WebGL2 微引擎）和「backend family」类型契约，但只覆盖 effects/sprites/2D 子集，不是完整 3D 场景引擎，不能当作现成的双后端方案。
4. **Godot 的答案是「是，但漂亮话少说」。** Godot 4 的 `RenderingDevice`（RD）就是 **WebGPU 同级的低层抽象**，上接 Forward+/Mobile 渲染器，下挂 Vulkan / D3D12 / Metal 驱动（`RenderingDeviceDriver` 接口 + 各 API 驱动）。OpenGL Compatibility 是**另一套不走 RD 的渲染器**。着色器从 GLSL 编到 SPIR-V，再按后端转 DXIL（Mesa NIR）或 MSL（SPIRV-Cross）。**官方 Web 导出仍是 WebAssembly + WebGL2（只有 Compatibility），官方明确说不支持 WebGPU**；Forward+/Mobile 不能上 Web。也就是说，Godot 的多后端能力是「native 多 API」而非「Web 与 native 统一」；它接受功能/画质不完全一致，但仍为此维护约 0.9–1.1 万行的 RD 核心（实现 + 头文件）+ Vulkan/D3D12 各约 6 千行级驱动 + 着色器转译管线。
5. **如果只要求渲染 API 层的部分一致性，提前抽象的成本不高**——前提是抽象选「WebGPU 形状的 MoonBit 界面」而不是「Vulkan/D3D 通吃的自有模型」。当前 `moonbaby/gpu/gpu.mbt` 约 400 行且是 JS 对象直通；在 S1 全量 WebGPU 绑定落地前定下：纯 MoonBit 句柄/描述符/枚举、后端 trait、`Surface` 独立、核心包不出现 `@js.JsValue`，增量大约是 S1 的 15–30%（估算，主要是类型/句柄层、转换与 mock），不是翻倍，更不是重写。
6. **「一致性不高」能省什么、不能省什么：**
   - 能省：像素级一致、全功能对等、所有特性都支持、原生窗口首期就要有。
   - 不能省：shader 编译路径、资源生命周期、surface/上下文分离、异步模型差异、格式/limits/能力查询、MoonBit 目标拆分与打包、每后端测试。
   - 首期 native 建议只做 **offscreen 渲染 + readback**（可证明纹理/管线/提交/读回全链路），窗口 surface 放到后面；这样可以把「接入 Vulkan」的验证成本压到很低。

---

## 1. 本仓库与上游的现状

### 1.1 当前仓库（S0）

- `moonbaby/moon.mod`：`preferred_target = "js"`，`supported_targets = "js"`。
- `moonbaby/gpu/gpu.mbt`：约 400 行（写作时 403 行），S0 的最小 WebGPU 绑定；类型全是 `#external`（在 JS 后端映射为 `any`），函数内部直接写 JS lambda，例如 `GpuQueue::submit` 的命令缓冲参数是 `@js.JsValue`、`canvas_context(canvas : @js.JsValue)`。
- `moonbaby/gpu/moon.pkg`：`supported_targets = "js"`，依赖 `andares/moonkit/js`（同样是 `extern "js"` 包）。
- `docs/plan-v2.md`：S1 计划做「`gpu` 全量 WebGPU 绑定（spec 生成）+ 录制型 mock」；`docs/plan.md` §6.1 已把 `gpu` 描述为「可替换的 seam」，预期远期接 moonwgpu Hal / native wgpu。
- 总结：**现在正是画缝的时间点**。`gpu` 还很小，上层还没有大量代码依赖它的具体 JS 形态；到 S1 生成完整绑定后，JS 对象类型和描述符构造会渗透到更多调用点，再改成本会高很多。

### 1.2 MoonBit 的真实跨后端能力（已核实）

| 能力 | 事实 | 对渲染后端的意义 |
| --- | --- | --- |
| 目标后端 | `moon` 支持 `wasm` / `wasm-gc` / `js` / `native`；`moon check --target all` 覆盖四个（不含实验性 `llvm`） | 同一份纯 MoonBit 逻辑可以编到多个目标 |
| FFI | `extern "js"` 只在 JS 后端可用（wasm-gc 报 E4156）；`extern "C"` 用于 native（可配 `native-stub` C 文件、链接参数）；`extern "wasm"` 用于 wasm 内联 | GPU 调用层必须按目标分实现 |
| 条件编译 | `moon.pkg` 的 `options(targets: { "file.mbt": ["js"] })` 按文件裁剪；源码可写 `#cfg(target="js")` / `#cfg(target="native")` | 可在同一模块内分目标提供后端文件，但 `moon.mod` 的 `supported_targets` 要放开 |
| 原生 C 互操作 | MoonBit native 可调用 C ABI、通过 `moonbit.h` 管理外部对象；moonwgpu 的 Vulkan/Metal/GLES 后端就是这么做的（C stub 合计约 9,095 行） | native 渲染可行，但需要 C stub/外部库和平台链接 |
| 浏览器 WASM | `wasm-gc` 不能用 `extern "js"`，且当前 artifact 不导出可调用函数 | **浏览器 WebGPU 只能走 JS 后端**；wasm-gc 适合 headless/纯逻辑（memory/mock 后端） |

因此，「真正利用 MoonBit 跨后端」的准确含义是：**引擎的纯逻辑部分（math、scene、animation、glTF 解析、shader 组合、资源状态机）确实可以一份源码多目标；渲染 API 层需要一份共同契约 + 每目标一个实现**，而不是一份二进制到处跑。

### 1.3 上游 Babylon Lite 的 WebGPU 耦合度

对 `@babylonjs/lite` v1.48.0 源码（`packages/babylon-lite/src`）的统计：

| 指标 | 数值（约） | 说明 |
| --- | ---: | --- |
| `.ts` 文件 | 1,499 | 不含测试/vendor |
| 出现 `GPU*` 类型的文件 | 252 | `GPUDevice` 241 次、`GPUBuffer` 506 次、`GPUTexture` 275 次、`GPUBindGroupLayout` 150 次、`GPUBindGroup` 146 次等 |
| 提到 WGSL 的文件 | 313 | 着色器模板、fragment 组合器、材质/shader 模块 |
| 调用 `createRenderPipeline` 的文件 | 58 | 管线创建分散在多个模块 |
| WGSL 特性出现（模板/代码，粗略 grep） | `textureSample` 95、`textureSampleCompare` 15、`textureSampleLevel` 89、`textureLoad` 189、`textureStore` 26、`dpdx` 42、`dpdy` 44、`atomic` 47、`arrayLength` 2 | 含少量注释/说明；但导数、纹理比较采样、storage 写入、原子在源码中均有实际使用 |

结论：

- **上游引擎内部没有 GPU 抽象层**；`EngineContextInternal` 直接暴露 `device: GPUDevice`、`context: GPUCanvasContext`，`RenderTask` 等接口直接操作 `GPUCommandEncoder`、`GPUBindGroupLayout` 等。移植到 MoonBit 时不能靠「照着上游文件逐个翻」自动获得多后端，必须主动把 `gpu` 包做成稳定契约。
- **但上游的 shader 组合器和描述符数据是结构化的**：WGSL fragment、bind group layout 描述、vertex layout、UBO 字段都是纯数据/字符串，这对 MoonBit 侧迁移很友好；WGSL 保持单一 shader 源，跨后端时由后端编译器处理（wgpu-native 自带 Naga；moonwgpu 用 moonnaga）。
- 上游另有 `packages/babylon-lite-gl`（WebGL2 微引擎，`@babylonjs/lite-gl`），带一个 **类型层面**的 `GLFamily` / `GLOps` 后端族契约（WebGL2 + Babylon Native GL），**明确是 carve-out，只覆盖 fullscreen effects/sprites/textures**，没有场景图/PBR/阴影/3D 网格管线。它说明「backend family 只做类型契约、零运行时开销」是可行的，但也说明上游自己并没有把完整 3D 引擎抽象到多后端。

---

## 2. MoonBit 生态里可用的 GPU 路径

### 2.1 `Milky2018/wgpu_mbt` — wgpu-native 的 MoonBit 绑定（native）

事实（2026-12-29 拉取 `moonbit-community/wgpu-mbt` 源码）：

- 版本 `0.16.2`；`preferred_target = "native"`，仅 native 目标。
- 绑定对象：`gfx-rs/wgpu-native` v29.0.1.1（WebGPU C API）。`wgpu-native` 内部基于 Rust `wgpu`/`naga`，本身实现 Vulkan / Metal / DX12 / GLES 后端，WGSL 编译在库内完成。
- 规模：`src` 下约 45,178 行 MoonBit、182 个文件；另有 C 动态加载/shim 文件，采用运行期 `dlopen`/`LoadLibrary` 定位 `libwgpu_native`（支持静态/动态链接模式）。
- 平台证据：macOS 为 supported（Metal 运行时 + host-backed surface 测试在 CI）；Linux/Windows 为 experimental（Lavapipe Vulkan headless CI 跑通；surface 描述符级测试有，但**真实 Wayland/XCB/Xlib/HWND 窗口呈现未验证**）；Android 明确 unsupported。
- API 面：非常完整，尤其覆盖 `SurfaceConfiguration`、`create_surface_from_window` 等 surface API；同时提供高层 managed helper（如 `with_default_device_queue_managed`）用于快速 smoke。

判断：

- **优点**：无需自己写 Vulkan/Metal/GLES 驱动或 WGSL 编译器；WebGPU API 形状与 Babylon Lite 天然对齐；native 后端可以较快在 offscreen/headless 上验证。
- **代价**：native 包携带一个外部二进制库 `wgpu-native`（分发、许可、版本、平台产物都要管）；Linux/Windows 真实窗口呈现仍需补证据；绑定 API 很大，moonbaby 只需要其中子集，建议做薄封装而不是把 45k 行 API 全部暴露给上层；另外当前是 native-only，不能用于浏览器。
- 来源：https://github.com/moonbit-community/wgpu-mbt 、https://github.com/gfx-rs/wgpu-native

### 2.2 `moonbitstack/moonwgpu` + `moonnaga` — 纯 MoonBit WebGPU 栈

事实（2026-12-29 拉取 `moonbitstack/moonwgpu` 源码，版本 `0.3.2`，commit `223227d`）：

- 定位：**WebGPU 规范的 MoonBit API，一层前端 + 可替换 HAL 后端**。分层：`moonwgpu`（对象 API）/ `types`（描述符/枚举/格式表）/ `core`（校验、状态追踪、命令录制）/ `hal`（`Hal` trait：buffer/texture/pipeline/command 等）+ 各后端。
- 规模：`src/**/*.mbt` 共 38,407 行；其中 `core` 6,390、`types` 6,877、`hal/vulkan` 3,705、`hal/metal` 8,215、`hal/gles` 1,104、`hal/memory` 849；另有 `stub.c` 合计约 9,095 行。`hal/backend.mbt` 的 `Hal` trait 约 180 行（接口本体很薄）。
- 测试与后端：
  - `conformance/targets.json` 记录 `wasm` / `wasm-gc` / `js` / `native` 各 234 个测试通过（公开记录，2026-12-18 工具链）。
  - memory 后端：在内存中真实执行复制/clear/写入，所有目标可用，适合测试与 headless。
  - Vulkan：动态加载 Vulkan loader；`lavapipe` CI 实测渲染三角形/计算/回读；WGSL 经 moonnaga 编 SPIR-V；但**没有 surface/presentation 实现**（源码中仅见「surface-backed textures are not implemented」）。
  - Metal：macOS 真机 UI 路径，含 `CAMetalLayer` surface、MSL 编译、resource/pipeline 缓存，CI 跑 Metal 测试。
  - GLES：CI 跑 headless EGL/GLES 3.1；**只执行 clear/copy/compute，不执行 render pipeline**；本机 Linux llvmpipe 实测输出 `clear` 与 `compute` 正确，三角形步骤直接跳过。
  - D3D12 与 web：目前是 `Unbound` 桩；web 的 `navigator.gpu` 桥明确写着「bridge is not written yet」。
- `moonnaga`（`moonbitstack/moonnaga@0.2.2`）：WGSL 前端 + 校验 + 后端 writer（WGSL / SPIR-V 1.3 / MSL / HLSL / GLSL）。限制：
  - README 记录 conformance 74 个 WGSL 回归样例中只有 4 个逐字节一致，24 个被拒绝，46 个语义等价但文本不同；示例 SPIR-V 通过 `spirv-val`。
  - **SPIR-V writer 源码明确拒绝**：`Derivative`（`dpdx`/`dpdy` 等）、`ImageStore`（`textureStore`）、原子操作、`arrayLength`、workgroup uniform load、pipeline constants、binding arrays 等。Babylon Lite 的 PBR/法线扰动、阴影比较采样、compute 模块实际用到这些特性，因此当前 moonwgpu 不能直接承载完整 Babylon Lite native 着色器。
- 其他：Apache-2.0；`moon.mod` 依赖 `moonnaga` / `moonrgba` / `moonstl`；`src/examples/05-device` 可用 native 执行，本机无 Vulkan 开发头文件，故 Vulkan 在本地未跑，只跑通 GLES 的 clear/compute。

判断：

- **优点**：架构几乎就是本报告推荐的「WebGPU 契约 + HAL」参考实现；纯 MoonBit、可测、memory 后端跨四目标；Vulkan/Metal 已真机验证；如果未来想「纯 MoonBit 全栈」很有吸引力。
- **当前不适合直接作为 moonbaby 唯一 GPU 层**：浏览器 WebGPU 后端是桩（需要新增 navigator.gpu 桥）；moonnaga 对完整 WGSL 的支持还不够；Vulkan surface 缺失；D3D12 未实现。
- 来源：https://github.com/moonbitstack/moonwgpu 、https://github.com/moonbitstack/moonnaga

### 2.3 `moonbit-community/three` — 反例/风险提示

- `three.mbt` 版本 `0.2.1`，`preferred_target = "js"`；`src/renderers/gpu` 约 6,511 行，是从 WebGPU IDL 生成的 **`extern "js"` 直绑**（`GPU::request_adapter`、`GPUDevice::...` 直接对 `o.foo()` 调用），没有后端接口。它证明了 MoonBit 能完整移植大型 Web 渲染器，也说明**如果一开始按 JS WebGPU 对象直绑，后面仍然锁死 JS 后端**。

### 2.4 路径对比

| 路径 | API 形状 | 支持目标 | Shader | Surface | 成熟度（2026-12-29） | 对 moonbaby 的定位 |
| --- | --- | --- | --- | --- | --- | --- |
| 自研 `gpu` 契约 + JS 直绑（现状延伸） | WebGPU 形 MoonBit API | js（+ mock 可全目标） | WGSL（浏览器） | `navigator.gpu` canvas | S0 已起步 | **S1 推荐起点** |
| `wgpu_mbt`（wgpu-native） | WebGPU C API | native | WGSL 由 wgpu/naga 编译 | 有图元，但 Linux/Win 真实窗口未验证 | macOS 可用；Linux/Win 实验性 | **native 首选试验路径** |
| `moonwgpu` + `moonnaga` | WebGPU 形 MoonBit API + HAL | 四目标（memory）；真 GPU 仅 native | WGSL→SPIR-V/MSL/GLSL，但覆盖面不足 | 仅 Metal 有 | Vulkan/Metal 真机；web 桩 | **架构参考 / 长期纯 MoonBit 方案** |
| `three.mbt` 式直绑 | JS WebGPU 对象 | js | WGSL | 浏览器 canvas | 成熟（但锁 JS） | 不推荐作为跨后端基础 |

---

## 3. Godot 案例：多渲染层抽象到底怎么做

### 3.1 Godot 4 的架构

- **RenderingDevice（RD）**：官方文档明确描述为「working with modern low-level graphics APIs such as Vulkan」的抽象，文档原话：**"The RenderingDevice presents a similar level of abstraction as WebGPU."** 说明抽象层与 WebGPU 处于同一层级，而不是 Vulkan 裸绑定。
- **驱动分层**：PR #83452 把 `RenderingDevice` 拆成 API 无关的公共部分（`rendering_device.cpp`，约 8.7k 行；`rendering_device_driver.h` 接口约 0.9k 行）和每个 API 的 `RenderingDeviceDriver`（Vulkan 驱动约 6.6k 行、D3D12 驱动约 6.3k 行、Metal 驱动另计），合并时该 PR 为 +37,356 / −31,621、83 个文件。核心思路：**校验、状态记录、资源表等 API 无关逻辑只写一份；每个后端只做薄薄的 API 调用与转换**。
- **渲染器**：Forward+ 与 Mobile 都建在 RD 上；**Compatibility（OpenGL）不走 RD**，是独立渲染器（`drivers/gles3`），只支持传统 forward，功能和效果明显更少。官方文档列出可行组合：Vulkan/Forward+、Vulkan/Mobile、D3D12/Forward+、D3D12/Mobile、Metal/Forward+、Metal/Mobile、OpenGL/Compatibility。没有任何一个组合同时覆盖 Web 与 native 的 RD 渲染器。
- **着色器**：核心 shader 用 GLSL 写；Vulkan 走 SPIR-V；D3D12 从 SPIR-V 经 Mesa NIR 转 DXIL；Metal 从 GLSL 经 SPIRV-Cross 转 MSL。Godot 自己维护着色器编译/转译链，而不是让每个后端直接吃同一份 GLSL。

### 3.2 Web 导出与一致性

- 官方 4.8 文档「Exporting for the Web」原文：**"Godot 4 can only target WebGL 2.0 (using the Compatibility rendering method). Forward+/Mobile are not supported on the web platform... Godot currently does not support WebGPU."**
- 所以 Godot 的 Web 导出是 **WASM + WebGL2（Compatibility）**，不是 RD/Vulkan/Metal/D3D12 那条多后端路径；Forward+/Mobile 场景与 Compatibility 场景在光照、阴影、后处理、纹理格式（RGBA16F vs R10G10B10A2）等方面都**不保证一致**。官方并不承诺「一份场景所有后端看起来一样」。
- 即使在 RD 内部，抽象也会漏出 API 差异：PR #83452 讨论中有人指出 WebGPU 没有 `vkWaitForFences`/`vkDeviceWaitIdle` 这类阻塞等待、只有回调，与 RD 当前的同步模型不兼容；D3D12 对 combined image sampler 的支持也不同；驱动返回的 shader binary 格式是各后端自己的（Vulkan SPIR-V / D3D12 DXIL / Metal MSL）。这说明 **RD 只能抽象到某一层，跨 API 的模型差异需要显式适配，不能靠一层接口消灭**。

### 3.3 对 moonbaby 的启示

1. **抽象层放在「WebGPU 级别」是合理的**：Godot 花了十余年/大量人力把 RD 做到接近 WebGPU 的抽象级别；而 Babylon Lite 本来就是 WebGPU 语义，所以 **WebGPU 本身就可以作为 moonbaby 的内部契约**，无需自创一套 RD 级模型。
2. **跨后端需要「先定共同语义 + 每后端适配」，不是「一份代码直接编译到所有 API」**：Godot 用 RD 统一 Vulkan/D3D12/Metal，但 OpenGL 另起炉灶；Web 另走 WebGL2。moonbaby 可以接受同样的现实：浏览器用 JS WebGPU，native 用 WebGPU 实现（wgpu-native / moonwgpu），OpenGL/WebGL 不做或以后再说。
3. **着色器是跨后端的硬骨头**：Godot 要维护 GLSL→SPIR-V→DXIL/MSL 转译链；moonbaby 的独特优势是 **WGSL 是单一源**，且 `wgpu-native` 已内置完整 WGSL 编译（Naga）——这能显著降低跨后端成本。但若走纯 MoonBit `moonnaga` 路线，就要补 SPIR-V writer 的导数/纹理存储/原子等缺口。
4. **一致性可以分级**：Godot 接受 Compatibility 与 Forward+ 的功能/画质差异；moonbaby 也应在文档和 API 上明确「core subset / advanced features」在各后端的能力矩阵，而不是承诺全功能一致。

---

## 4. 提前抽象的成本分析

### 4.1 先划清「抽象什么、不抽象什么」

**不推荐（贵且偏）**：自研 Vulkan/D3D/Metal 通吃的低层 API，自己管理 barrier、内存分配、descriptor set、render pass、shader 转译。Godot 的 RD 路径有约 0.9–1.1 万行核心 + Vulkan/D3D12 各 6k 行以上 C++ 驱动 + 独立 shader 转译链；moonbaby 没有这个人力，也没有必要重复 wgpu 已做的工作。

**推荐（便宜且顺）**：在 MoonBit 里定义 **WebGPU 规范的子集契约**：

```text
math / shader(WGSL 模板与组合) / texture / material / mesh / core / frame_graph
                              │  （纯 MoonBit，目标无关）
                              ▼
        gpu 契约（MoonBit 句柄、描述符、枚举、错误、能力查询、后端 trait）
              ┌───────────────┼────────────────┐
        gpu/js           gpu/mock          gpu/native（以后）
   navigator.gpu     内存/录制回放       wgpu-native 等
                              │
                   web / platform 包（DOM canvas、rAF、fetch/图片加载）
```

关键设计点：

1. **句柄替代 JS 对象**：`GpuDevice` / `GpuBuffer` / `GpuTexture` / `GpuPipeline` 等是 MoonBit 结构体（内部可能是整数 id 或索引），而不是 `#external` JS 对象。`gpu` 契约的公开 API 不出现 `@js.JsValue`、不暴露 `GPUBuffer` 之类外部类型。
2. **描述符用 MoonBit 数据**：`BufferDesc`、`TextureDesc`、`RenderPipelineDesc`、`BindGroupLayoutDesc` 等全部是 MoonBit struct/enum/flags；JS 后端只在最内层把它转成 JS 对象字面量。这样 native 后端可以复用同一份描述符数据。
3. **后端 trait/接口**：参考 moonwgpu 的 `Hal`（约 180 行接口）：create/destroy/write/read buffer、texture/view/sampler、shader module、bind group layout/group、pipeline、encoder/pass、submit、wait、read/write texture；再加独立 `Surface`（acquire/present/configure）接口。上层只依赖契约。
4. **表面/画布分离**：`create_engine(canvas)` 里的 canvas 只在 `web`/`platform` 包出现；`gpu` 层只认 `Surface` / `offscreen target`。原生首期可以只提供 offscreen 纹理目标，不实现窗口 surface。
5. **异步/错误模型统一**：浏览器 `requestAdapter` / `requestDevice` / `mapAsync` 是 Promise；native 可以是同步或回调。在契约里统一成 MoonBit 回调/异步接口（或引擎层的 async 接口），由 JS 后端内部桥接 Promise。否则 native 会复制一套控制流。
6. **WGSL 是唯一 shader 源**：仓库已有的 shader 组合器继续产出 WGSL 字符串；native 后端用 wgpu-native（Naga）或 moonnaga 编译。不要学 Godot 先写 GLSL 再逐后端转译；也不要在 shader 模板里写 JS 特有代码。
7. **核心包纯净**：`math`、`shader`、`texture`、`material`、`mesh`、`core`、`frame_graph` 等不 import `moonkit/js`、不出现 `extern "js"`；浏览器相关只分布在 `gpu/js`、`web`、`facade`。
8. **目标拆分**：当前 `moonbaby/moon.mod` / `moonbaby/gpu` / `moonkit/js` 都是 `supported_targets = "js"`。要支持 native，至少需要：
   - 纯 MoonBit 的 `gpu` 契约包（声明支持所有目标）；
   - `gpu/js`（或按文件 `options(targets)`）只在 js 目标编译；
   - `gpu/native` 只在 native 目标编译并带 `native-stub` / 链接 flags；
   - 根模块的 `supported_targets` 相应放开（如 `+js+native+wasm-gc`，按 MoonBit 清单语法），并给纯逻辑包加 wasm-gc/native 测试；
   - `moonkit/js` 只能被 js 包引用，不能成为纯逻辑包的传递依赖。

### 4.2 成本量级（估算，非实测）

| 项目 | 量级 | 说明 |
| --- | ---: | --- |
| `gpu` 契约：句柄/描述符/枚举/能力/接口 | 0.8–1.5k 行 MoonBit | WebGPU 子集；可参考 moonwgpu `types`（6.9k 行是完整规范表）裁剪 |
| JS 后端适配 + 描述符转换 | S1 `gpu` 工作量的 +15–30% | 相比直接生成 `extern "js"` 绑定，多一层数据转换与句柄表；同时换来可录制 mock 与可测试性 |
| mock/memory 后端 | 0.5–1.5k 行 | 录制调用序列 + 可校验/回放；纯 MoonBit，全目标可测 |
| native 后端（走 `wgpu_mbt`） | 薄封装子集约 1–3k 行（不含 wgpu-native 本体） | 需要 C/native 打包、平台库分发、surface 验证 |
| 自研 Vulkan 驱动 | 数万行级（不推荐） | 参考 Godot 单 Vulkan 驱动 ~6.6k 行 C++，且还需同步/内存/着色器/窗口 |
| 完整 cross-backend 引擎验证 | 每后端一套像素/调用回归 + 能力矩阵 | 一致性要求低可只测核心子集，但仍需 CI 矩阵 |

估算依据：当前 `moonbaby/gpu/gpu.mbt` 约 400 行；moonwgpu 的 HAL trait 约 180 行、完整 `types` 6,877 行、memory 后端 849 行、Vulkan 后端 3,705 行 MoonBit + 3,123 行 C。**moonbaby 的规模远小于 Godot**，且不需要自研驱动，所以「接口层 + JS 后端 + mock」是一个周末到数个会话量级的改动，不是重构整个 S1；但它必须从第一版全量绑定开始就按契约写，否则后期会回补。

### 4.3 「一致性要求不高」的边界

可以明确降低要求的部分：

- 不要求浏览器与 native 像素级一致（色彩管理、MSAA、精度、纹理压缩格式差异天然存在）；只做核心场景的结构/像素容差对比。
- 不要求 native 支持 browser 专属能力（DOM canvas、OffscreenCanvas、WebXR、Web Audio、HTML image、文本 slug 等）。
- 不要求原生首期支持窗口 surface：先 offscreen + readback，能跑通数学、场景、shader、管线、提交、回读即可；surface 后补。
- 不要求所有后端实现全部 WebGPU 特性：用能力表/feature flags 降级，文档里标明未支持项（类似 Godot 的 renderer 能力差异）。

无法降低的部分：

- shader 必须能编译（moonnaga 需要补特性，或直接用 wgpu-native 的 Naga）。
- 资源生命周期（GPU 资源不能靠 GC，仍要显式 destroy/release）。
- surface 与 device 的分离、异步/错误模型。
- MoonBit 多目标清单与包拆分、每后端 CI 至少编译 + memory/mock 测试。

---

## 5. 建议路线与给开发中的 agent 的要点

### 5.1 S1 就做「薄抽象」，不等待

> 已确认并整理为 S1 增补工作项：`specs/S1-gpu-contract.md`（2026-12-29）。

在 S1 生成完整 WebGPU 绑定与 mock 的同一阶段：

1. **定义 `gpu` 契约包**（纯 MoonBit，所有目标可编译）：句柄类型、描述符/枚举/flags、能力与 limits、错误、后端 trait、`Surface` 接口。先覆盖 Babylon Lite S2–S4 需要的子集（buffer/texture/sampler/shader module/bind group/pipeline/command encoder/render pass/copy/readback），其余接口按同一模式后续加。
2. **JS 后端实现契约**：`gpu/js` 负责 `extern "js"` 调用和 JS 对象/数组转换；它是唯一接触 `navigator.gpu` 和 DOM canvas 的包（浏览器 canvas 取图走 `web`/`platform`）。公开 API 不返回 JS 对象。
3. **mock 后端**：`gpu/mock` 录制调用并支持快照断言；纯 MoonBit，跑在 wasm-gc/native 也能测；保留 `moon test --target js` 真浏览器 smoke 作为端到端。
4. **把「无 JS 泄漏」变成 CI 门**：核心包 grep/依赖检查禁止 `extern "js"`、`@js`、`@gpu/js`、DOM 类型；`moon check --target all` 至少让纯逻辑包与 mock 路径在 wasm-gc/native 编译通过（在 `moon.mod` 放开支持目标后）。
5. **保持 WGSL 为唯一 shader 源**：shader fragment 只输出字符串与结构化 layout；不生成 GLSL/HLSL 分支。这样 native 后端只需要一个 WGSL 编译器。

### 5.2 Native 分阶段验证（不阻塞 S1–S9）

- **阶段 N0（spike，先不进入主线交付）**：在 `gpu/native` 或独立实验包中接 `wgpu_mbt`（wgpu-native）做 offscreen：clear → 三角形 → 一个带 `dpdx/dpdy` 与 `textureSampleCompareLevel` 的 Babylon Lite 代表 WGSL → 读回像素。先在 Linux lavapipe 和 macOS 上跑通。这是验证「WebGPU 形状契约 + 现有 WGSL + wgpu-native」三件事的最小闭环。
- **阶段 N1**：用同一 `gpu` 契约跑通 math/scene/material 核心到 native 的 PBR 球（不加窗口），比较调用序列（mock 差分）与像素容差；记录能力表（不支持项显式报错/降级）。
- **阶段 N2**：需要窗口时再接 `wgpu_mbt` 的 surface（Linux/Windows 目前它只到描述符级验证，需要补真实窗口测试）；或评估 `moonwgpu` 的 Metal surface（macOS）作为第二实现。
- **备选纯 MoonBit 路径**：若未来希望不依赖外部 `wgpu_native` 二进制，跟踪 `moonwgpu`+`moonnaga` 的 SPIR-V writer 是否补齐 `dpdx/dpdy`、`textureStore`、原子、`arrayLength`、binding arrays，以及 Vulkan surface；条件满足时再考虑把它作为 `gpu/native` 实现（其 HAL 设计可直接复用）。当前它更适合作为**契约设计的参考实现**，不是首选运行时依赖。

### 5.3 当时提出、现已确认的问题（2026-12-29：按本报告建议执行）

1. **native 是「近期真实目标」还是「保留未来选项」？** 若只是保留选项：S1 只做契约 + JS 后端 + mock，native 一行实现不写；若近期要做：先选 `wgpu_mbt`（wgpu-native 二进制依赖）还是等/投入纯 MoonBit `moonwgpu` 路线。
2. **原生首期只做 offscreen/readback 是否接受？** 这能把窗口 surface、平台抽象、rAF 的复杂度推迟，成本大幅下降。
3. **原生允许的能力子集与视觉容差**：是否接受「核心 PBR/glTF/阴影可用，其它 browser-only 特性不支持」以及非像素级一致？
4. **是否接受在 `moonbaby` 核心包里加入 `gpu` 契约带来的少量样板代码**（每个 GPU 调用多一层 MoonBit 结构体/句柄转换），换取未来多后端与更快的 mock 测试？

---

## 6. 证据与复核记录

### 6.1 本仓库

- `moonbaby/moon.mod`：`preferred_target = "js"`、`supported_targets = "js"`。
- `moonbaby/gpu/gpu.mbt`（约 400 行）：`#external` 类型 + `extern "js"` 内联；`GpuQueue::submit(command_buffer : @js.JsValue)`、`canvas_context(canvas : @js.JsValue)` 显示 JS 对象直接进入公开层。
- `moonbaby/gpu/moon.pkg`：`supported_targets = "js"`，import `andares/moonkit/js`。
- `docs/plan-v2.md`：S0–S9；S1 = math + gpu 全量绑定 + 录制型 mock；S2–S9 为引擎/材质/加载器/动画/发布。
- `docs/plan.md` §6.1：原方案已把 `gpu` 标为可替换 seam，并提到远期接 moonwgpu Hal / wgpu_mbt。

### 6.2 上游 `@babylonjs/lite` v1.48.0（tag `npm-lite-v1.48.0`，commit `c0f7468`）

- 源码规模：`packages/babylon-lite/src` 下 1,499 个 `.ts`；`GPU*` 类型出现文件 252；`wgsl` 字样文件 313；`createRenderPipeline` 文件 58。
- `src/engine/engine.ts`：`EngineContextInternal` 含 `device: GPUDevice`、`context: GPUCanvasContext`。
- WGSL 使用示例：`shader/wgsl-helpers.ts` 使用 `textureSample`、`dpdx`、`dpdy`；`shader/fragments/shadow-fragment-*.ts` 使用 `textureSampleCompareLevel`；`material/node/blocks/biplanar-block.ts` / `triplanar-block.ts` 使用导数与 `textureSample`。
- `packages/babylon-lite-gl`：WebGL2 micro-engine + 类型级 `GLFamily` backend family（WebGL2 / Babylon Native GL），明确「不包含 scene graph / materials / meshes / skinning / PBR」，且 WebGL2 包与主包互不 import。

### 6.3 MoonBit 工具链与生态（2026-12-29 核对）

- 本机 `moon version --all`：`moon 0.1.20261218 (6ec65ea 2026-12-18)` / `moonc v1.0.0-rc3+59b6157b9 (2026-12-22)` / `moonrun 0.1.20261218`。
- MoonBit 多目标/条件编译/FFI：`.agents/skills/moonbit`（本地 skill）`references/topics/01-workflow.md`、`02-project.md`、`08-ffi.md`；`extern "js"` 在 wasm-gc 不可用、native `extern "C"` + `native-stub` 可用。
- `moonbitstack/moonwgpu` 0.3.2（commit `223227d`, 2026-12-26）：38,407 行 `.mbt`；`conformance/targets.json` 记录 wasm/wasm-gc/js/native 各 234 测试通过；`hal/vulkan` 3,705 行、`hal/metal` 8,215 行、`hal/gles` 1,104 行、`hal/memory` 849 行；C stub 9,095 行；Vulkan 无 surface（`src/hal/vulkan/btex.mbt` 提示 "surface-backed textures are not implemented"）；web backend 为桩（`src/web/backend.mbt`）。
- 本机实测 `moon run src/examples/05-device --target native`（在 `/tmp/research-repos/moonwgpu`）：Metal 无设备；Vulkan 因缺开发头文件不可用；GLES 用 llvmpipe，`clear` 4x4 回读 `51,102,153,255`、`compute` 1024 个 word 回读 `2n+1`，三角形步骤明确跳过（该后端不执行 render pipeline）。
- `moonbitstack/moonnaga` 0.2.2（commit `ac88ddf`, 2026-12-26）：README conformance 74 个样例 4 个逐字节一致 / 24 个拒绝 / 46 个文本差异；`src/back/spv/expression.mbt` 对 `Derivative`、`ArrayLength`、`AtomicResult`、`Override` 抛 `unsupported`，`src/back/spv/statement.mbt` 对 `ImageStore`、`Atomic`、workgroup uniform load 抛 `unsupported`。
- `Milky2018/wgpu_mbt` 0.16.2（commit `79d1bb2`, 2026-12-29）：绑定 `wgpu-native` v29.0.1.1；约 45,178 行 `.mbt` / 182 文件；`docs/platform_support_status.md`：macOS supported，Linux/Windows experimental（headless Vulkan CI + descriptor-level surface，真实窗口未验证），Android unsupported。
- `moonbit-community/three` 0.2.1：`src/renderers/gpu` 约 6,511 行，直接 `extern "js"` WebGPU 绑定；`preferred_target = "js"`。

### 6.4 Godot

- 官方文档「Internal rendering architecture」：https://docs.godotengine.org/en/stable/engine_details/architecture/internal_rendering_architecture.html
  - "The RenderingDevice presents a similar level of abstraction as WebGPU."
  - 渲染驱动列表与组合：Vulkan / Direct3D 12 / Metal / OpenGL；OpenGL 只支持 Compatibility；Compatibility 不使用 RenderingDevice。
  - D3D12：core shaders 与 Vulkan 共享，SPIR-V → DXIL 使用 Mesa NIR；Metal：GLSL → MSL 使用 SPIRV-Cross。
- 官方文档「RenderingDevice」：https://docs.godotengine.org/en/stable/classes/class_renderingdevice.html
- 官方文档「Exporting for the Web」：https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_web.html
  - "Godot 4 can only target WebGL 2.0 (using the Compatibility rendering method). Forward+/Mobile are not supported on the web platform... Godot currently does not support WebGPU."
- PR #83452「Split RenderingDevice into API-agnostic and RenderingDeviceDriver parts」：https://github.com/godotengine/godot/pull/83452
  - 合并规模 +37,356 / −31,621，83 文件；把 API 无关 bookkeeping/validation 与各 API driver 分开；讨论中提到 WebGPU 的异步等待模型与 RD 差异、D3D12 combined image sampler 差异。
- 源码行数（Godot 4.6 分支，`curl raw` 统计）：`servers/rendering/rendering_device.cpp` 8,745 行；`rendering_device.h` 1,825 行；`rendering_device_driver.h` 857 行；`drivers/vulkan/rendering_device_driver_vulkan.cpp` 6,598 行；`drivers/d3d12/rendering_device_driver_d3d12.cpp` 6,316 行。

### 6.5 参考链接（纯文本）

- https://github.com/BabylonJS/Babylon-Lite
- https://github.com/moonbitstack/moonwgpu
- https://github.com/moonbitstack/moonnaga
- https://github.com/moonbit-community/wgpu-mbt
- https://github.com/moonbit-community/three.mbt
- https://github.com/gfx-rs/wgpu-native
- https://docs.godotengine.org/en/stable/engine_details/architecture/internal_rendering_architecture.html
- https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_web.html
- https://github.com/godotengine/godot/pull/83452

### 6.6 局限与待确认

- 本机未安装 Vulkan 开发头文件（只有 loader/lavapipe 驱动），故未在本机跑通 moonwgpu 的 Vulkan 示例；Vulkan 的结论依据其 CI 记录与源码。`wgpu_mbt` 也未在本机实际链接运行，其平台结论来自仓库平台文档与 CI。
- moonwgpu 的 README 状态表对 GLES 的描述与源码/本机实测有出入（README 说 GLES 被命名但拒绝，源码/CI/本机实测支持 clear/copy/compute、不支持 render pipeline）；报告以后者为准。
- 行数、出现次数为 2026-12-29 的源码快照统计；上游 Babylon Lite 周更，后续版本数字会变。
- 成本估算为经验量级，不是实测工时；实际增量取决于 S1 是否把 `gpu` 契约做得足够薄以及 JS 后端描述符转换的复用程度。
