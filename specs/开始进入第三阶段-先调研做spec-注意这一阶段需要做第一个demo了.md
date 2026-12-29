# SPEC: S2 核心渲染闭环与第一个真实 demo（demo/01-clear）

> 状态：已实现并通过验收（2026-12-30；证据见 `.agents/memory/FINISHED.md` 与 `.agents/implementations/` 对应 change record，Verification 全部实跑通过）。S2 是阶段计划里的第三个阶段（S0 骨架 → S1 math + gpu → **S2 核心渲染闭环**），依据 `docs/plan-v2.md` §3 与 `specs/PLAN.md` 的「下一步 S2」。文末 Open questions 已按崔总批注定案（见 D17–D19）。

## Context

S1 已收口：`moonbaby/math` 覆盖上游全部纯数学符号，`moonbaby/gpu` 是纯 MoonBit 的 WebGPU 形状契约，`moonbaby/gpu/js` 与 `moonbaby/gpu/mock` 是两个可替换后端，`tools/ci.sh` 全绿（含 `.mbti` 签名级门与无头 Chrome 冒烟）。

但仓库到今天为止没有任何一个真实渲染 demo。`demo/00-smoke` 只做「请求 adapter/device → 清屏 → 1×1 纹理回读」，没有场景、相机、网格、材质、渲染循环；上游 `core` 的调用逻辑（engine / scene / camera / light / transform / mesh / material / frame graph）一条都没有移植，`docs/parity.md` 里 2171 个符号仍是 `deferred:S2+`。

S2 是第一个必须做出「实体 + 生命周期 + 渲染闭环」的阶段，也必然是第一个大量偏离上游的阶段。上游是 JS 模块互相 import（允许环）、用 Promise、用 `Float32Array`、在类型里塞满 S2 用不到的字段与任务；MoonBit 包不能成环、纯层不能碰 Promise/DOM（AGENTS 硬规则 10）、GPU 资源必须显式释放。若不先定好登记机制，这些偏离会散进代码注释和 commit message，回头整理文档时无从追溯。

崔总本轮明确要求：与上游实现与调用逻辑明显不一致的地方必须有**一个专门的地方**记录，并把这件事写进 `AGENTS.md` 贯彻下去。因此本 spec 把「差异登记机制」放在 M1，先于任何实现代码。

## Goal

在无头 Chrome 里打开 `demo/01-clear`，能看到一个受半球光与方向光照明、带 4x MSAA 的标准材质球和方块，轨道相机能用鼠标拖拽旋转；页面把 swapchain 的中心像素与整帧校验和写进 DOM，`tools/check_demo.sh` 自动证明「画出来了」且「拖拽之后画面变了」。同时，S2 引入的每一处公开 API 形状或调用逻辑偏离都逐条登记在 `docs/divergences.md`，由 `AGENTS.md` 硬规则与 CI 门强制执行，`docs/parity.md` 能机械地反映这些偏离。

## Scope

### In

`moonbaby/mesh`（新，纯）：`create_box_data`、`create_sphere_data`，以及 `BoxOptions` / `SphereOptions` / `BoxData` / `SphereMeshData`。

`moonbaby/material`（新，纯）：`Material`（封闭 enum，S2 只有 `Standard` 变体）、`StandardMaterialProps`（实现字段见 Data & contracts）、`create_standard_material()`。

`moonbaby/core`（新，纯）—— engine 与 surface：`EngineContext`、`SurfaceContext`、`EngineOptions` / `SurfaceOptions`（子集）、`create_engine_with`（纯层入口）、`render_frame`、`dispose_engine`、`on_engine_gpu_error`、`capture_screenshot`。

`moonbaby/core` —— scene 与实体：`SceneContext`、`SceneContextOptions`、`SceneEntity`、`create_scene_context`、`add_to_scene`、`remove_from_scene`、`register_scene`（同步）、`on_before_render`、`dispose_scene`、`set_mesh_visible`；`SceneNode`（trait）、`create_transform_node`；`Camera`（trait）、`ArcRotateCamera`、`create_arc_rotate_camera`、`create_default_camera`；`Light`（enum）、`HemisphericLight`、`DirectionalLight`、`create_hemispheric_light`、`create_directional_light`；`Mesh`、`create_mesh_from_data`（子集参数）、`create_box`、`create_sphere`。

`moonbaby/core` —— frame graph：`FrameGraph`、`Task`（trait）、`TaskTarget`（trait）、`RenderTask`、`RenderTaskConfig`（子集）、`create_render_task`、`RenderTarget`、`RenderTargetDescriptor`（子集）、`create_render_target`、`dispose_render_target`、`add_task` / `add_task_before` / `add_task_after` / `add_task_at_start`、`add_mesh_to_task` / `add_meshes_to_task`、`FrameGraphContext`、`FrameGraphContextOptions`、`create_frame_graph_context`、`register_frame_graph_context`、`unregister_frame_graph_context`、`dispose_frame_graph_context`。

`moonbaby/core` —— 错误：`MoonbabyError::LiteError(Int)`（保留上游 code）与 `decode_error`（按 D18 一次性移植上游 `error-messages` 全表，生成器产出，code 为上游 0 基索引）。

`moonbaby/web`（新，js-only）：`create_engine(canvas, options?, on_done~, on_error~)`、`start_engine`、`attach_control(camera, canvas, scene?) -> () -> Unit`、`resize_engine`、`set_engine_size`。

`demo/01-clear`（新）：`moon.mod` + `main`（`foreign_library` / ESM）+ `index.html`；`tools/check_demo.sh`（新）。

治理与清单：`docs/divergences.md`（新）、`AGENTS.md`（硬规则 + 变更影响索引 + Layout）、`tools/parity.mbtx`（`partial` 状态 + DIV 编号 + fail-closed 校验）、`tools/parity-evidence.txt`、`docs/parity.md`、`docs/demos.md`、`tools/check_pure_layers.sh`、`tools/ci.sh`、`moon.work`、`specs/PLAN.md`、`.agents/memory/*`、README 英中、`skills/moonbaby/SKILL.md`。

### Out

纹理、PBR、高光、point / spot 灯、阴影、后处理任务、MRT、transmission、GPU 计时、设备丢失恢复、null engine 与 headless 步进——全部不做。

`create_surface`（多画布）、`create_device` 与 `EngineDeviceOptions` 重载、`set_max_lights`、灯光 include/exclude 集合、`shadowGenerator` 字段——不做。

`set_camera_limits`、键盘与触控捏合控制、`AttachControlOptions`、panning——不做（轨道相机 S2 只有左键拖拽旋转与滚轮缩放；按 D19 延后）。

`add_render_pass` 与 `Pass` / `RenderPass` 低层 pass API、`build_frame_graph_task`、frame graph 的资源虚拟化与依赖图——不做。

`create_mesh_from_data` 的 `uvs2` / `tangents` / `colors` 参数、mesh 几何更新类 API、thin instances、`clone_transform_node`、跨场景 mesh 引用计数与共享几何——不做。

上游 `enable_error_decoding`——不做（`error-messages` 全表按 D18 一次性移植）。

与上游 WGSL 逐字节一致（S4）、与上游的 GPU 调用序列差分测试、native 后端——不做。

## Decisions

- **D1（崔总，本 spec 问答）**：异步模型用回调。上游返回 Promise 的入口在 moonbaby 变成 `on_done~` / `on_error~` 回调或同步返回；S2 没有真正的异步工作，所以 `register_scene`、`render_frame` 同步，`start_engine` 在 `web` 边界同步返回。这条映射写进 `PORTING.md`。
- **D2（崔总，本 spec 问答）**：包布局为 `mesh`（纯几何数据）+ `material`（纯材质属性）+ `core`（engine/scene/camera/light/transform + Mesh 实体与工厂 + standard 装配 + frame graph）+ `web`（js-only DOM 边界）。`core` 是宽包，因为上游 `Mesh extends SceneNode`、`SceneContext` 持有 `RenderTask`，MoonBit 包不能成环。
- **D3（崔总，本 spec 问答）**：frame graph 做「公开最小 + 独立图」——公开 `FrameGraph` / `Task` / `RenderTask` / `RenderTarget` / `add_task*` / `add_mesh_to_task(s)` / `render_frame`，并额外支持 scene-less 的 `FrameGraphContext` 家族；不含后处理 / MRT / transmission / GPU 计时 / 低层 pass API。
- **D4（崔总，本 spec 问答）**：DOM 边界新建 js-only 的 `moonbaby/web`（canvas → surface、rAF 循环、指针/滚轮输入、devicePixelRatio）；`core` 保持纯层，`attach_control` 只用公开相机字段与 `on_before_render`。
- **D5（崔总，本 spec 问答）**：standard 材质最小集含半球光 + 方向光漫反射（无高光、无纹理）；`core` 里仍有 light 实体与 `add_to_scene`，shader 读灯光 UBO。
- **D6（崔总，本 spec 问答）**：几何工厂只做 `create_box` / `create_sphere`（含上游导出的 `create_box_data` / `create_sphere_data`）；ground / plane / torus 留给 S3。
- **D7（崔总，本 spec 问答）**：渲染目标支持 `msaa_samples = 1 | 4`，默认 4（与上游 `SurfaceOptions` 一致）；depth 用 `depth24plus` + reverse-Z（clear 0、compare `greater-equal`）。
- **D8（崔总，本 spec 问答）**：demo 验收用「页面内像素读回 + DOM 标记 + CDP 真实鼠标拖拽」，新增 `tools/check_demo.sh`；`demo/00-smoke` 与 `tools/smoke_chrome.sh` 保持不变。
- **D9（崔总，本轮追加要求）**：所有与上游在公开 API 形状或调用逻辑上明显不一致的地方，唯一登记处是 `docs/divergences.md`；`AGENTS.md` 增加硬规则与变更影响索引；`tools/parity.mbtx` 解析该文件产出 `partial` 状态与 DIV 编号，并对表格做 fail-closed 校验。机制在 M1 落地，先于任何实现代码。
- **D10**：上游基线继续固定 `@babylonjs/lite@1.48.0`；`docs/parity.md` 的未实现标记从 `deferred:S2+` 改为 `deferred:S3+`（生成器里的硬编码字符串）。
- **D11**：S2 的 standard WGSL 是 moonbaby 自写的最小 shader，不是上游 `standard-template`；光照公式照上游（见 Data & contracts），逐字节对比留 S4。
- **D12**：内部实现自由（mesh GPU 状态、pipeline 缓存、UBO 打包、`RenderTarget` 实现、camera-to-world 矩阵 helper），不必登记；但**调用逻辑**差异（顺序、前置条件、副作用、资源生命周期、错误行为）必须登记。
- **D13**：生命周期显式：`remove_from_scene` / `dispose_scene` / `dispose_engine` 必须在 S2 落地（MoonBit GC 不能替代 GPU 释放）；S2 无跨场景引用计数，这一点登记为差异。
- **D14**：实体结构一律带 `mut` 字段（MoonBit 引用语义），使 scene / `attach_control` / demo 共享同一实体；M2 用「实体身份测试」验证这一前提。
- **D15**：新增纯包（`mesh` / `material` / `core`）进 `tools/check_pure_layers.sh` 与 `tools/ci.sh` 的 wasm-gc 门；`moonbaby/web` 用 Node fake DOM 达到 100% 分支覆盖；所有库包保持 100% 分支覆盖。
- **D16**：不新增 `moonkit` 包。f32 / u32 字节打包用 `moonbitlang/core/buffer`（已实测有 `Buffer::write_float_le` / `write_uint_le` / `to_bytes`）；若实施中发现确实需要新工具包，按工具库规则先查 core/x/async/moonbitstack，再登记 `docs/toolkit.md`。
- **D17（崔总，v1 批注）**：`create_default_camera(scene)` 纳入 S2。理由：demo 需要一个用户看得到的结果，而不是只有测试脚本能探知的读数。
- **D18（崔总，v1 批注）**：`decode_error` 一次性移植上游 `error-messages` 全表（1532 条，0 基索引 code），由生成器从 pinned 上游产出 MoonBit 表并带 provenance；生成物可复现并进 CI 门。`enable_error_decoding` 仍不做。
- **D19（崔总，v1 批注）**：`attach_control` 的 panning（右键拖拽）与键盘方向键延后，S2 只做左键拖拽旋转 + 滚轮缩放 + 惯性。

## Approach

### 1. 先立差异登记机制（M1）

新增 `docs/divergences.md` 作为唯一登记处：固定列的 pipe 表格，一行一条，ID 形如 `DIV-001` 且稳定不复用。`AGENTS.md` 加一条硬规则（「与上游不一致的公开 API 形状或调用逻辑，实现前必须先在 `docs/divergences.md` 登记；同一改动里同步 `docs/parity.md` 与 `tools/parity-evidence.txt`」）以及变更影响索引的一行。

`tools/parity.mbtx` 解析这张表，把 DIV 编号带进 `docs/parity.md`：有 evidence 行且无 DIV 行的符号是 `ported`；有 evidence 行且有 DIV 行的是 `partial`（Evidence 列写 `docs/divergences.md#DIV-xxx`）；两者都没有的是 `deferred:S3+`。解析是 fail-closed 的：ID 重复或格式不对、上游符号在 pinned `index.d.ts` 里不存在、moonbaby 符号在被扫描包的 `.mbti` 里不存在、必填列为空——都直接失败并让 CI 红。

「尚未实现」不需要登记（parity 的 `deferred` 已经覆盖）；只有**有意识的差异或取舍**才登记。这样表不会膨胀成 2000 行。

### 2. 包与依赖方向

`math`（已有）→ `mesh`（几何数据，只依赖 `math`）与 `material`（材质属性，只依赖 `math`）→ `core`（依赖 `math` / `gpu` / `mesh` / `material`）→ `web`（js-only，依赖 `core` / `gpu/js` / `moonkit/js`）。

`core` 只通过 `@gpu` 契约句柄碰 GPU，不 import `gpu/js`、不 import `moonkit/js`、不出现 DOM/Promise/`extern "js"`——`tools/check_pure_layers.sh` 把 `mesh` / `material` / `core` 一起纳入检查。`demo/01-clear` 只 import `core` 与 `web`，不直接碰 `gpu/js`。

### 3. 纯层实体：transform / camera / light / mesh 数据 / material

`SceneNode` 是一个 trait（`name` / `children` / `parent` / `position` / `rotation_quaternion` / `scaling` / `world_matrix` / `world_matrix_version`），由 `TransformNode`、`Mesh`、两种灯实现；`position` / `rotation_quaternion` / `scaling` 直接用 `math` 里已有的 `ObservableVec3` / `ObservableQuat`，其 `on_dirty` 回调给节点的世界矩阵打脏标，世界矩阵惰性重算并递增 `world_matrix_version`。

`Camera` 也是一个 trait（`fov` / `near_plane` / `far_plane` / `children` / `world_matrix` / `world_matrix_version`），S2 只有 `ArcRotateCamera` 实现。相机按上游做法存 camera-to-world 矩阵（内部 helper 直接写，不走公开 `math` 面），view = `try_invert_mat4_to_ref`，projection = `create_perspective_mat4_lh`（reverse-Z、0..1），viewProjection 用 `multiply_mat4_into_buffer`。上游默认值照抄（`fov` 0.8、`nearPlane` 0.1、`farPlane` 1000、`inertia` 0.9、`angularSensibility` 1000、`wheelPrecision` 3 等）。

灯是 `Light` enum（`Hemispheric` / `Directional` 两个变体），字段名照上游（半球光是 `diffuseColor` / `specularColor` / `groundColor`，方向光是 `diffuse` / `specular`——上游本身就不统一，必须照抄）。`moonbaby/mesh` 只产出 CPU 几何数据；`create_box` / `create_sphere` / `create_mesh_from_data` 在 `core` 里上传 GPU buffer 并组装 `Mesh`。

`material` 包里 `Material` 是封闭 enum（S2 只有 `Standard(StandardMaterialProps)`），`create_standard_material()` 返回 `StandardMaterialProps` 并带上游默认值（`diffuseColor` [1,1,1]、`alpha` 1、`emissiveColor` [0,0,0]、`backFaceCulling` true、`disableLighting` false）。

### 4. 引擎与场景生命周期

`create_engine_with(gpu, surface, options?, on_done~, on_error~)` 是纯层入口：请求 adapter → 请求 device → 用 `preferred_canvas_format`（或 `options.format`）配置 surface → 建 `EngineContext`（它同时是 primary `SurfaceContext`，`surfaces[0]` 就是自己）→ 装 uncaptured error handler → 回调。`moonbaby/web` 的 `create_engine(canvas, …)` 只负责 `navigator_gpu()` + `canvas_context(canvas)`（按 DPR 设 canvas 尺寸）后转调它。

`create_scene_context(surface, options?)` 建 `SceneContext`（`clearColor` 默认 `{r:0.2,g:0.2,b:0.3,a:1}`、`camera` 为空、`lights` / `meshes` 空、`fixedDeltaMs` 0）。`add_to_scene` 按上游分派：mesh 进 `meshes`、灯进 `lights`、相机赋给 `camera`，并递归加子节点。`register_scene` 在 S2 是同步的：建默认 `RenderTask`（目标 = surface 的 `sc_rt`，`clear` 用 `scene.clear_color`），把 scene 挂到 surface 的渲染列表。`on_before_render(scene, cb)` 存回调，`render_frame` 每帧先跑回调（delta 用 `fixed_delta_ms`（>0 时）或引擎 delta），再执行 frame graph，最后 submit。

`remove_from_scene` / `dispose_scene` / `dispose_engine` 显式释放 GPU 资源（buffer / texture / pipeline / bind group / surface），并让后续 `add_to_scene` 对已释放的 mesh 抛错（上游同语义）。

### 5. 渲染闭环：frame graph 最小 + GPU 资源 + WGSL + MSAA/depth

`FrameGraph` 持有有序 task 列表，`build()` 逐个 `record()`，`execute()` 逐个执行并返回 draw call 数，`dispose()` 释放。`Task` 是 trait（`name` / `engine` / `scene?` / `record()` / `execute?()` / `dispose()`）。`add_task*` 家族的目标参数用 `&TaskTarget` trait（`FrameGraph` 与 `SceneContext` 都实现），保持上游「一个函数、两种目标」的形状。

`RenderTask` 按 `RenderTaskConfig` 渲染 scene 的 meshes 到 `rt`：每帧写 scene UBO 与 lights UBO，为每个 mesh 写 mesh UBO 与 material UBO（`queue_write_buffer`），按 pipeline 缓存键取或建 `RenderPipeline`，然后 `set_bind_group` / `set_vertex_buffer` / `set_index_buffer` / `draw_indexed`。pipeline 缓存键 = shader + vertex layout + color format + sample count + depth format/compare + cull mode。

MSAA：sample count 4 时建 multisampled color texture + depth texture，color attachment 的 `resolve_target` 指向 swapchain 视图；sample count 1 时直接画进 swapchain。尺寸每帧从 `surface.get_current_texture()` 的 `texture_width` / `texture_height` 读，变化时重建 MSAA / depth 纹理（纯层拿不到 DOM 尺寸）。

`FrameGraphContext` 家族提供 scene-less 的独立图：`create_frame_graph_context(surface, options?)` → `register_frame_graph_context` → `render_frame` 会执行它 → `unregister_frame_graph_context` / `dispose_frame_graph_context`。

### 6. 截图回读

`capture_screenshot(surface, on_done~, on_error~)` 照上游语义：请求排队到 surface；下一帧在取 swapchain 纹理**之前**，若还没开 `COPY_SRC` 就重新 configure 一次（`usage = RENDER_ATTACHMENT | COPY_SRC`）；场景录制完成后把 copy 录进同一帧的 encoder（`bytes_per_row` 按 256 对齐）；submit 之后 map staging buffer，按行解包成紧密 RGBA8 `Bytes`，回调 `Screenshot { width, height, data }`。同一帧的多个请求共享一次 copy。

### 7. web 边界与 demo

`moonbaby/web`：`create_engine(canvas, options?, on_done~, on_error~)`（canvas 尺寸 = `clientWidth × clientHeight × min(devicePixelRatio, max_device_pixel_ratio)`，再转调 `create_engine_with`）、`start_engine(engine)`（rAF 循环，每帧 `render_frame(engine, delta_ms)`；无 `requestAnimationFrame` 时是 no-op，照上游）、`attach_control(camera, canvas, scene?)`（`pointerdown/move/up` 左键拖拽写 `inertial_alpha_offset` / `inertial_beta_offset`，`wheel` 写 `inertial_radius_offset`，并注册 `on_before_render` 回调按 `inertia` 衰减并应用偏移；返回清理函数）、`resize_engine(engine)`（读 DOM 尺寸后设 canvas 尺寸）、`set_engine_size(engine, width_px, height_px)`。

`demo/01-clear`：canvas + 状态元素；`create_engine` → `create_scene_context` → 相机 `create_arc_rotate_camera` → 半球光 + 方向光 → 球与方块（standard 材质）→ 全部 `add_to_scene` → `register_scene` → `attach_control` → `start_engine`。每帧 `capture_screenshot`，把结果写进 DOM（契约见 Data & contracts）。模块名 `andares/moonbaby-demo-clear`，`main` 包是 `foreign_library` + ESM，与 `demo/00-smoke` 同构。

### 8. 测试策略

纯层逻辑用 `gpu/mock` 录制后端做「调用序列断言」：engine 创建、buffer/pipeline/bind group 创建、每帧的 write_buffer / set_bind_group / draw_indexed / resolve 顺序、dispose 释放。`mesh` / `material` / `core` 全部在 wasm-gc 下可测。`moonbaby/web` 在 Node 里装 fake DOM（`document` / canvas / `addEventListener` / `requestAnimationFrame`），断言监听器注册、拖拽与滚轮到惯性偏移的映射、清理函数行为——`extern "js"` 薄壳本身不测真实浏览器。所有库包 100% 分支覆盖。

## Data & contracts

### 公开类型的字段子集

| 类型 | S2 实现字段 | 省略字段（登记 DIV） |
| --- | --- | --- |
| `EngineContext` | `device`、`surfaces`、`draw_call_count` | `gpuFrameTimeMs`、`useHighPrecisionMatrix`、`useFloatingOrigin` |
| `SurfaceContext` | `engine`、`surface`（`@gpu.Surface` 句柄，替代上游 `canvas`）、`format`、`msaa_samples`、`max_device_pixel_ratio`、`sc_rt` | `canvas`（DOM） |
| `EngineOptions` / `SurfaceOptions` | `msaa_samples`、`alpha_mode`、`format`、`max_device_pixel_ratio` | `device`、`requiredLimits`、`srgb` |
| `SceneContext` | `surface`、`name`、`clear_color`、`camera`、`lights`、`meshes`、`fixed_delta_ms`、`default_render_task` | `imageProcessing`、`animationGroups`、`fog`、`clipPlane`、`shadowGenerators`、`environmentPrimaryColor` |
| `SceneNode`（trait） | `name`、`children`、`position`、`rotation_quaternion`、`scaling`、`parent`、`world_matrix`、`world_matrix_version`、`visible` | `rotation`（Euler 代理）、`metadata` |
| `Camera`（trait） / `ArcRotateCamera` | `name`、`fov`、`near_plane`、`far_plane`、`children`、`world_matrix`、`world_matrix_version`；`alpha`、`beta`、`radius`、`target`、`inertia`、`panning_inertia`、`angular_sensibility`、`panning_sensibility`、`wheel_precision`、五个 `inertial_*_offset`、`parent` | `viewport`、`ortho`、`lower*Limit` / `upper*Limit` |
| `Light`（enum） | 两种灯的全部颜色/方向/强度字段、`light_type` | `excludedMeshIds`、`includedOnlyMeshIds`、`excludedMeshes`、`includedOnlyMeshes`、`shadowGenerator` |
| `Mesh` | `SceneNode` 全部 + `material`、`bound_min`、`bound_max` | `id`、`receiveShadows`、`skeleton`、`vat`、`morphTargets`、`thinInstances`、`renderOrder`、`renderOnTop`、`hasVertexAlpha`、`pickable`、`meshBlendingTag` |
| `StandardMaterialProps` | `diffuse_color`、`emissive_color`、`alpha`、`disable_lighting`、`back_face_culling` | 其余全部（纹理、specular、ambient、lightmap、reflection、uv 变换、stencil、plugins） |
| `RenderTaskConfig` | `name`、`rt`、`rst`、`clr_color`、`clr`、`depth_clear`、`cam` | `depth`（外部深度）、`shared_rt`、`cs`、`transmission`、`auto_mirror` |
| `RenderTargetDescriptor` | `lbl`、`format`、`d_format`、`depth_clear_value`、`depth_compare`、`samples`、`size` | 采样深度 facade（`RenderTargetDepthSampler`） |
| `FrameGraphContext` | `name`、`surface`、`frame_graph`、`clear_color` | — |

### WGSL、UBO 与管线状态

绑定组布局照上游（group 0 = scene + lights；group 1 = 每个 mesh 一组，binding 0 是 mesh UBO、binding 1 是 material UBO），字段名尽量与上游一致，便于 S3/S4 接着长：

```wgsl
struct SceneUniforms { viewProjection: mat4x4<f32>, vEyePosition: vec4<f32>, }
struct LightEntry { vLightData: vec4<f32>, vLightDiffuse: vec4<f32>, vLightSpecular: vec4<f32>, vLightDirection: vec4<f32>, }
struct LightsUniforms { count: u32, _p0: u32, _p1: u32, _p2: u32, lights: array<LightEntry, 16>, }
struct MeshUniforms { world: mat4x4<f32>, lc: u32, li: array<vec4<u32>, 4>, }
struct MatUniforms { dc: vec4<f32>, ec: vec4<f32>, }

@group(0) @binding(0) var<uniform> scene: SceneUniforms;
@group(0) @binding(1) var<uniform> lights: LightsUniforms;
@group(1) @binding(0) var<uniform> mesh: MeshUniforms;
@group(1) @binding(1) var<uniform> mat: MatUniforms;
```

每盏灯占 16 个 f32（64 字节），`MAX_LIGHTS` 固定 16（上游默认），`vLightData.w` 是类型码（方向光 1、半球光 3），`vLightDiffuse` / `vLightSpecular` / `vLightDirection` 存已乘 `intensity` 的颜色（S2 用不到 specular 槽位但保留布局）。S2 不做 per-mesh 灯光筛选：`lc = lights.count`、`li[i] = i`（恒等映射）。

`MatUniforms` 只保留 `dc` 与 `ec`，并把 `ec` 补齐成 `vec4<f32>`（上游的 `matUniforms` 是 `dc` / `sc` / `ec` / `bs` / `ac` 等更大的结构）——这属于「自写最小 shader」差异的一部分。

顶点布局：position `float32x3` @location(0)、normal `float32x3` @location(1)，各自独立 buffer（stride 12），index buffer `uint32`；uv 在 S2 不进 shader（无纹理）。

光照公式照上游 `standardLightingFunction`（去掉高光与阴影项）：

```wgsl
// 半球光（t == 3u）
let nl = 0.5 + 0.5 * dot(N, normalize(L.vLightData.xyz));
let diff = mix(L.vLightDirection.xyz, L.vLightDiffuse.rgb, nl);
// 方向光（t == 1u）
let lv = normalize(-L.vLightData.xyz);
let diff = max(0.0, dot(N, lv)) * L.vLightDiffuse.rgb;
// 合成（disableLighting == false）
let finalDiffuse = clamp(diffuseBase * mat.dc.rgb + mat.ec.rgb, vec3<f32>(0.0), vec3<f32>(1.0));
return vec4<f32>(finalDiffuse, mat.dc.a);
// disableLighting == true
return vec4<f32>(clamp(mat.ec.rgb * mat.dc.rgb, vec3<f32>(0.0), vec3<f32>(1.0)), mat.dc.a);
```

法线按上游做法用世界矩阵前三列变换后归一化；片元不做 sRGB / tone mapping / image processing（对应能力未移植，登记）。

管线状态：`topology` `triangle-list`、`frontFace` `ccw`、`cullMode` = `back_face_culling ? "back" : "none"`、depth `depth24plus` + `greater-equal` + 写深度（不混合）、`multisample.count` = 目标 sample count、color format = surface format。

### 差异登记表格式（`docs/divergences.md`）

| ID | 上游符号 | 种类 | moonbaby 包 | moonbaby 符号 | 差异类型 | 差异内容 | 原因 | 计划追平 | 证据 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| DIV-001 | createEngine | function | andares/moonbaby/web | create_engine | 返回语义 | 上游 `Promise<EngineContext>`；moonbaby `on_done~` / `on_error~` 回调 | 纯层不能用 Promise（硬规则 10） | 不追平（长期映射） | `PORTING.md` |

规则：列固定、顺序固定、一行一条；`ID` 形如 `DIV-\d{3}`、唯一、稳定不复用；一行只写一个上游符号与一个 moonbaby 符号（下方「预期差异」表为了阅读把同类项合并成一行，落到 `docs/divergences.md` 时必须拆开）；`上游符号` 必须是 pinned `index.d.ts` 里的导出符号，`种类` 必须与上游声明一致（function / interface / type / const / enum / class / let）；不绑定具体符号的全局约定行写 `*`，描述性文字不能出现在符号列；`moonbaby 符号` 必须能在被扫描包的 `pkg.generated.mbti` 里找到（延后实现类写 `—`）；`差异类型` 取自固定枚举：`签名` / `返回语义` / `字段子集` / `类型映射` / `新增入口` / `调用逻辑` / `生命周期` / `错误行为` / `延后实现`；`计划追平` 写阶段号或「不追平」加理由；`证据` 写测试文件或 change record。

`tools/parity.mbtx` 的状态规则：有 evidence 行且无 DIV 行 → `ported`；有 evidence 行且有 DIV 行 → `partial`（Evidence 列 = `docs/divergences.md#DIV-xxx`）；都没有 → `deferred:S3+`。校验 fail-closed：任一列缺失、ID 重复或格式错、上游符号不存在或种类不符、moonbaby 符号不存在、差异类型不在枚举内，都让生成失败。

### S2 预期登记的差异（实施时逐条落行，编号可调整）

| 上游符号 | 差异类型 | 差异内容 | 计划追平 |
| --- | --- | --- | --- |
| `createEngine` / `registerScene` / `startEngine` / `createDevice` | 返回语义 | Promise → 回调或同步 | 不追平（长期映射） |
| `createEngine` | 新增入口 | 纯层 `create_engine_with(gpu, surface, …)`，canvas 版在 `web` | 保留 |
| `SurfaceContext` | 字段子集 | `canvas: RenderCanvas` → 持有 `@gpu.Surface` 句柄 | 不追平（纯层不持有 DOM） |
| `EngineContext` / `EngineOptions` / `SurfaceOptions` | 字段子集 | 省略高精度矩阵、浮动原点、GPU 计时、`requiredLimits`、`device`、`srgb` | S5 / S7 / S3+ |
| `SceneContext` | 字段子集 | 省略 imageProcessing / animationGroups / fog / clipPlane / shadowGenerators / environmentPrimaryColor | S3–S7 |
| `Material` | 类型映射 | 上游开放 interface → moonbaby 封闭 enum（仅 `Standard`） | 随材质种类扩展 |
| `StandardMaterialProps` | 字段子集 | 只实现 diffuse / emissive / alpha / disableLighting / backFaceCulling | S3 |
| `Mesh` | 字段子集 | 省略 skeleton / vat / morphTargets / thinInstances / renderOrder / renderOnTop / hasVertexAlpha / pickable / meshBlendingTag / id / receiveShadows | S3–S8 |
| `createMeshFromData` | 签名 | 省略 `uvs2` / `tangents` / `colors` | S3 |
| `addMeshToTask` / `addMeshesToTask` | 签名 | 省略 `opts.material` per-pass 覆盖 | S3+ |
| `RenderTaskConfig` / `RenderTargetDescriptor` | 字段子集 | 省略外部 depth、`sharedRt`、`cs`、`transmission`、`autoMirror`、采样深度 facade | S3+ |
| `LightBase` | 字段子集 | 省略 include/exclude 集合与 `shadowGenerator` | S3 / S7 |
| `Camera` / `ArcRotateCamera` | 字段子集 | 省略 `viewport`、`ortho`、六个 limit 字段 | S3 |
| `attachControl` | 调用逻辑 | 只做左键拖拽旋转 + 滚轮缩放 + 惯性；无 panning / 键盘 / 触控捏合；`AttachControlOptions` 省略；实现位置在 `web`（上游在 `lib/camera/arc-rotate-controls.js`） | S3 |
| `addToScene` / `removeFromScene` | 生命周期 | 无跨场景引用计数与共享几何；移除即释放，重新加入抛错 | S6 |
| `registerScene` | 调用逻辑 | 上游做延迟构建、renderable 排序、material group、bundle 缓存；S2 同步建默认 `RenderTask` 并直接录制 | S4 |
| `renderFrame` | 调用逻辑 | 每帧从 swapchain 当前纹理读尺寸并按需重建 RT（上游在 `buildRenderTarget` 时解析）；无 GPU 计时 marker | S7 |
| `createStandardMaterial` | 调用逻辑 | moonbaby 自写最小 WGSL（非上游 `standard-template`），`MatUniforms` 只有 `dc` / `ec`；光照公式照上游 | S4（逐字节对比） |
| `captureScreenshot` | 返回语义 + 类型映射 | Promise → 回调；`data: Uint8ClampedArray` → `Bytes`（紧密 RGBA8） | 不追平 |
| `decodeError` | 类型映射 | 上游 `decodeError(error: unknown)`；moonbaby `decode_error(err : MoonbabyError)`，文案表按 D18 全量移植（未知 code 返回 `Error #<code>`，与上游一致） | 不追平（参数类型） |
| `enableErrorDecoding` | 延后实现 | S2 不做全局解码开关 | S9 |
| `*`（全局） | 类型映射 | `Float32Array` / `Uint32Array` → `FixedArray[Double]` / `FixedArray[Int]`，上传时转 f32 / u32 字节；颜色三元组 → `Color3`、方向 / 位置三元组 → `Vec3` | 不追平 |
| `*`（全局） | 类型映射 | 上游 interface（字段 + 方法）→ moonbaby trait（只有方法）+ struct（持有字段）；上游联合类型 → 封闭 enum | 不追平 |
| `addTask` 家族 | 类型映射 | `target: FrameGraph \| SceneContext` → `&TaskTarget` trait | 不追平 |
| `registerFrameGraphContextAsync` | 延后实现 | S2 只做同步 `register_frame_graph_context` | S4 |

### 类型映射补充（写进 `PORTING.md`）

- 上游 Promise 返回 → moonbaby `on_done~` / `on_error~` 回调，或在无异步工作时同步返回（D1）。
- 上游 `Float32Array` / `Uint32Array` → `FixedArray[Double]` / `FixedArray[Int]`；GPU 上传时用 `moonbitlang/core/buffer` 打包成 `Bytes`。
- 颜色类三元组 `[r,g,b]` → `Color3`；方向 / 位置类三元组 → `Vec3`。
- 上游联合类型（`SceneEntity`、`Material`、灯）→ 封闭 enum。
- 上游「同一函数、两种目标参数」（`addTask(target: FrameGraph | SceneContext, task)`）→ `&TaskTarget` trait。
- 错误：上游 `throw new Error("#<code>")` → `raise MoonbabyError::LiteError(code)`；异步失败走 `on_error~` 收到同一个错误类型；`decode_error` 用上游 `error-messages` 的 0 基索引 code。

### demo/01-clear 的 DOM 契约

| 元素 | 内容 | 何时写 |
| --- | --- | --- |
| `#demo01-status` | `MOONBABY_DEMO01_OK` 或 `MOONBABY_DEMO01_FAIL <原因>` | 首次成功 / 失败时 |
| `#demo01-pixel` | 最新一帧中心像素 `r,g,b,a`（0–255） | 每次 capture 成功 |
| `#demo01-corner` | 最新一帧左上角像素 `r,g,b,a`（0–255） | 每次 capture 成功 |
| `#demo01-hash` | 最新一帧整帧字节的 FNV-1a 校验和（十六进制） | 每次 capture 成功 |

`tools/check_demo.sh` 的判定：等到 `#demo01-status` 为 `MOONBABY_DEMO01_OK`；中心像素与左上角像素不同（证明网格画在画面中心，而不是只有背景）；用 CDP `Input.dispatchMouseEvent` 在 canvas 中心按下、移动若干步、松开；等到 `#demo01-hash` 变化（证明轨道相机生效）。任一条件超时或失败即非零退出。判据不写死具体颜色值，避免依赖 unorm8 的取整细节。

## Files

| 文件 | 职责 |
| --- | --- |
| `docs/divergences.md` | 上游差异唯一登记处（固定列表格 + DIV 编号） |
| `AGENTS.md` | 新增硬规则（差异先登记）、变更影响索引行、Layout 条目 |
| `tools/parity.mbtx` | 解析 `docs/divergences.md`，产出 `partial` 与 DIV 编号，fail-closed 校验；deferred 标记改 `S3+` |
| `tools/parity-evidence.txt` | 新增 S2 已移植符号的 evidence 行 |
| `docs/parity.md` | 重新生成（含 `partial` 与 DIV 引用） |
| `moonbaby/mesh/`（新） | `box_data.mbt`、`sphere_data.mbt`、`types.mbt`、`mesh_test.mbt`、`moon.pkg` |
| `moonbaby/material/`（新） | `material.mbt`、`standard.mbt`、`material_test.mbt`、`moon.pkg` |
| `moonbaby/core/`（新） | `engine.mbt`、`surface.mbt`、`scene.mbt`、`node.mbt`、`camera.mbt`、`light.mbt`、`mesh.mbt`、`mesh_factories.mbt`、`material_binding.mbt`、`frame_graph.mbt`、`render_task.mbt`、`render_target.mbt`、`frame_graph_context.mbt`、`pipeline_cache.mbt`、`uniforms.mbt`、`standard_wgsl.mbt`、`screenshot.mbt`、`error.mbt`、`generated_error_messages.mbt`（生成物，禁手改）及对应 `_test.mbt` / `_wbtest.mbt`、`moon.pkg` |
| `tools/gen_error_messages.mjs`（新） | 从 pinned 上游 `lib/error-messages.js` 生成 `moonbaby/core/generated_error_messages.mbt`（带 provenance） |
| `tools/error_messages_generator_test.mjs`（新） | 生成器与解析的正负向测试（`node:test`） |
| `moonbaby/web/`（新，js-only） | `web.mbt`（`create_engine` / `start_engine` / `attach_control` / `resize_engine` / `set_engine_size`）、`dom_ffi.mbt`、`web_test.mbt`（fake DOM）、`moon.pkg` |
| `demo/01-clear/`（新） | `moon.mod`（模块名 `andares/moonbaby-demo-clear`，`tools/build_demo_site.sh` 按模块名找产物）、`main/main.mbt`、`main/moon.pkg`、`index.html` |
| `tools/check_demo.sh`（新） | 无头 Chrome 跑 `demo/01-clear`：DOM 标记 + 中心像素 + CDP 拖拽后校验和变化 |
| `tools/check_pure_layers.sh` | `pure_packages` 增加 `moonbaby/mesh`、`moonbaby/material`、`moonbaby/core` |
| `tools/ci.sh` | wasm-gc 门与纯层门纳入新纯包；新增 `tools/check_demo.sh` 一步 |
| `moon.work` | members 增加 `demo/01-clear` |
| `docs/demos.md` | 登记 `demo/01-clear` 行 |
| `moonbaby/PORTING.md` | 补 Promise→回调、TypedArray→FixedArray、union→enum、`&TaskTarget`、错误码映射 |
| `moonbaby/README.mbt.md`、`README.zh-CN.md`、`skills/moonbaby/SKILL.md` | 同步 S2 状态、可用 API、差异登记处与开发命令 |
| `specs/PLAN.md`、`.agents/memory/ARCHITECTURE.md`、`.agents/memory/FINISHED.md`、`.agents/implementations/` | 阶段状态、分层现状、决策、change record（首行带分钟级时间） |

## Milestones

### M1 差异登记机制与包骨架

落地 `docs/divergences.md`（含 S2 预期差异行）、`AGENTS.md` 硬规则与索引、`tools/parity.mbtx` 的 `partial` + DIV 编号 + fail-closed 校验、deferred 标记改 `S3+`；建 `moonbaby/mesh` / `material` / `core` / `web` 空包骨架并接入 `moon.work`、`tools/check_pure_layers.sh`、`tools/ci.sh` 的 wasm-gc 门。

验收：`tools/ci.sh` 在空骨架下全绿；`docs/parity.md` 能显示 `partial` 与 `docs/divergences.md#DIV-xxx`；故意写坏一行（重复 ID / 不存在的上游符号 / 空的必填列）时生成器失败、CI 变红。

### M2 纯层实体与数据

`mesh` 的 `create_box_data` / `create_sphere_data`（数值与上游一致）；`material` 的 `Material` / `StandardMaterialProps` / `create_standard_material`；`core` 的 `SceneNode` / `create_transform_node`（惰性世界矩阵 + version）、`Camera` / `ArcRotateCamera` / `create_arc_rotate_camera` / `create_default_camera`（view / projection / viewProjection）、两种灯、`EngineContext` / `SurfaceContext` / `create_engine_with`、`SceneContext` / `create_scene_context` / `add_to_scene` / `remove_from_scene` / `on_before_render`、`MoonbabyError` / `decode_error`（含生成器产出的全量错误文案表）。

验收：新纯包 wasm-gc `check` / `test` 通过；`mesh` / `material` / `core` 100% 分支覆盖；`gpu/mock` 下 `create_engine_with` 走通 adapter → device → surface configure；「实体身份测试」通过（在 scene 外改相机 / 材质 / 节点字段，scene 内读到同步变化）；几何数据与上游同参数逐值一致（有对照测试）；错误文案表条数与上游一致、抽样 code 文案逐字相同、重跑生成器无 diff。

### M3 渲染闭环

frame graph 最小集（`FrameGraph` / `Task` / `TaskTarget` / `RenderTask` / `RenderTarget` / `add_task*` / `add_mesh_to_task(s)` / `render_frame` / `FrameGraphContext` 家族）、GPU 资源（vertex / index buffer、UBO、pipeline 缓存）、最小 standard WGSL（半球 + 方向漫反射）、MSAA 1|4 + `depth24plus` reverse-Z、`register_scene`、`dispose_scene` / `dispose_engine`、`capture_screenshot`、`on_engine_gpu_error`。

验收：`gpu/mock` 差分测试断言调用序列（buffer / pipeline / bind group 创建、每帧 write_buffer → set_bind_group → set_vertex_buffer → set_index_buffer → draw_indexed → resolve、dispose 释放）；纯包 100% 覆盖且 wasm-gc 门通过；`register_scene` 前后与 `remove_from_scene` / `dispose_scene` 之后的资源状态有断言（无泄漏）。

### M4 web 边界与 demo/01-clear

`moonbaby/web` 的 `create_engine` / `start_engine` / `attach_control` / `resize_engine` / `set_engine_size`；`demo/01-clear`；`tools/check_demo.sh`；`docs/demos.md` 与站点构建。

验收：`tools/check_demo.sh` 在无头 Chrome 通过（status OK、中心像素与角像素不同、CDP 拖拽后校验和变化）；`demo/00-smoke` 仍绿；`moonbaby/web` 用 fake DOM 达到 100% 分支覆盖；人工在浏览器里看一遍 demo（网格、光照、MSAA 边缘、拖拽与滚轮）。

### M5 收口

三张清单（`docs/parity.md` / `docs/toolkit.md` / `docs/demos.md`）、`PORTING.md`、README 英中、skill、`specs/PLAN.md`、`.agents/memory/*`、change record、本地 commit。

验收：干净检出跑 `tools/ci.sh` 全绿；逐条核对「实现里的偏离」与 `docs/divergences.md` 一致（没有未登记的偏离，也没有登记了但没实现的行）；S2 才标为完成并写入 `FINISHED.md`。

## Verification

```bash
# 全部门
tools/ci.sh

# 纯层与后端无关性
tools/check_pure_layers.sh
moon check --deny-warn --target wasm-gc moonbaby/math moonbaby/gpu moonbaby/gpu/mock moonbaby/mesh moonbaby/material moonbaby/core
moon test --target wasm-gc --deny-warn moonbaby/math moonbaby/gpu moonbaby/gpu/mock moonbaby/mesh moonbaby/material moonbaby/core

# 覆盖率（全部库包 100% 分支）
tools/check_coverage.sh

# 差异登记与 parity
moon run --target native tools/parity.mbtx
git diff --exit-code -- docs/parity.md

# 错误文案表生成物可复现
tools/fetch_upstream.sh
node --test tools/error_messages_generator_test.mjs
node tools/gen_error_messages.mjs
git diff --exit-code -- moonbaby/core/generated_error_messages.mbt

# demo
tools/build_demo_site.sh && tools/check_demo.sh
tools/smoke_chrome.sh
```

人工验收必须逐项确认：

- `demo/01-clear` 在浏览器里真的画出带光照的球与方块，拖拽与滚轮都能动相机，边缘有 MSAA。
- `docs/divergences.md` 覆盖 S2 全部有意识的偏离；`docs/parity.md` 的 `partial` 行都能点回 DIV 编号。
- `moonbaby/core` / `mesh` / `material` 的 `.mbti` 里没有 JS / DOM / Promise 类型；`web` 是唯一新增的 js-only 包。
- 新增公开符号都有上游对应（`docs/parity.md` 里不是 name-only 命中），新增的非上游入口（`create_engine_with`）已登记。
- 没有用批量 `#coverage.skip` 换覆盖率；`tools/ci.sh` 没有为了 S2 放宽任何既有门。
- `demo/00-smoke` 的 DOM 契约与 `tools/smoke_chrome.sh` 未被改动。

## Risks

- **实体身份假设可能不成立。** 整个设计依赖「带 `mut` 字段的 struct 是引用语义」（D14）；若某个实体结构漏了 `mut` 字段或被包进值语义容器，`attach_control` 改相机、demo 改材质就不会反映到 scene。缓解：M2 的「实体身份测试」把这条前提变成会失败的测试；实体结构统一带 `mut` 字段并在 code review 里检查。
- **`moonbaby/web` 的 100% 覆盖与真实浏览器行为的差距。** fake DOM 只能证明「我们注册了哪些监听器、把事件映射成什么偏移」，证明不了浏览器真的派发事件。缓解：`tools/check_demo.sh` 用 CDP 真实拖拽做端到端验证；fake DOM 只覆盖分支，不作为行为证据。
- **MSAA + resolve + 每帧回读在无头 SwiftShader 上的稳定性。** 现有冒烟只做过清屏与 1×1 回读；4x MSAA resolve 与整帧回读是新路径，可能出现时序或对齐问题（`bytes_per_row` 256 对齐、map 期间 buffer 复用）。缓解：capture 用「每帧一次 + 单 staging buffer + pending 标志」，M3 先在 mock 上断言调用序列，M4 再上真机；若真机不稳定，先降 `msaa_samples` 到 1 定位，不放宽验收。
- **S2 体量与「上游字段取舍」的膨胀。** 上游类型字段极多，S2 只实现子集，登记行数可能失控。缓解：只登记「有意识的差异或取舍」，未实现符号交给 parity 的 `deferred`；M5 逐条核对，删掉登记了但没实现的行。

## Open questions

已按崔总 v1 批注定案，无遗留问题：

1. `create_default_camera(scene)` → **纳入 S2**（D17）。
2. `decode_error` → **一次性移植上游 `error-messages` 全表**（D18）。
3. `attach_control` 的 panning 与键盘方向键 → **延后**（D19）。
