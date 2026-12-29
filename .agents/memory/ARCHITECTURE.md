# Architecture

> Layering, version baseline, decision records (context / decision / consequence / date)
> and the investigation archive. One fact, one home.

## Layering

现状（2026-12-30，S4 实现完成后，待人工验收）：

| 单元 | 目录 | 说明 |
| --- | --- | --- |
| `andares/moonkit/js` | `moonkit/js/` | 工具库：`JsValue`/`JsPromise`/typed-array 桥（js-only package）；**不依赖** `andares/moonbaby` |
| `andares/moonbaby/math` | `moonbaby/math/` | 纯 MoonBit math（Vec2/3/4、Mat4、Quat、Color3/4、Aabb、Ray、Spherical/Polar、Decomposed、Observable*）；js + wasm-gc |
| `andares/moonbaby/gpu` | `moonbaby/gpu/` | 纯 MoonBit WebGPU 形状契约（句柄/描述符/枚举+flags/错误/能力/`GpuBackend`/`Surface`）；js + wasm-gc |
| `andares/moonbaby/gpu/js` | `moonbaby/gpu/js/` | 浏览器 WebGPU 后端（js-only）：生成签名 schema、53 个描述符转换器（无符号 u32 字段走 `set_u32`）与 111 个逐 overload 调用壳 + 手写资源表/owner/error scope/Promise 桥 |
| `andares/moonbaby/gpu/mock` | `moonbaby/gpu/mock/` | 纯 MoonBit 录制型 mock 后端（含 `set_surface_size(w,h)` 让 swapchain 纹理携带尺寸/格式/usage 描述符）；js + wasm-gc |
| `andares/moonbaby/mesh` | `moonbaby/mesh/` | 纯几何数据工厂（`create_box_data` / `create_sphere_data` / `create_ground_data` / `create_plane_data` / `create_torus_data`）；只依赖 `math`（不依赖 `gpu`）；js + wasm-gc |
| `andares/moonbaby/texture` | `moonbaby/texture/` | 纯 2D 纹理（`Texture2D`、`create_texture_2d_from_pixels` / `create_texture_2d_from_external_source`、采样器池、GPU mipmap 生成、`acquire_texture` / `release_texture` / `clone_texture_2d`）；只依赖 `gpu` 契约；工厂接 `@gpu.Device`（不依赖 `core` 避免成环）；js + wasm-gc |
| `andares/moonbaby/shader` | `moonbaby/shader/` | 纯 WGSL 组合器：fragment/template 类型、UBO 布局（`compute_ubo_layout`）、`compose_shader`（拓扑排序、slot 注入、段落替换、去重、binding/BGL/vertex layout 输出）、上游 368-byte SceneUniforms WGSL/字节与通用黄金语料；只依赖 `gpu`；js + wasm-gc |
| `andares/moonbaby/core` | `moonbaby/core/` | 纯层核心：engine/surface/scene/node(transform)/camera/light（半球/方向/点/聚光）/mesh 实体与工厂（含 ground/plane/torus、UV 顶点流与零填充兜底）、`set_camera_limits`、frame graph（`FrameGraph`/`Task`（含默认同步 `preload`）/`TaskTarget`/`RenderTask`/`RenderTarget`/`add_task*`/`FrameGraphContext`，回调式 `register_scene` / `register_frame_graph_context_async`）、上游组合器生成的 Standard/PBR 管线（368-byte SceneUniforms、64-byte/灯 UBO、mesh/material UBO、显式 material dirty/rebuild、opaque/transparent 稳定排序、预编译、纹理引用计数、透明 blend/cull/double-sided）、MSAA 1\|4 + `depth24plus` reverse-Z、`render_frame`、`capture_screenshot`、`MoonbabyError`/`decode_error`（生成表 `generated_error_messages.mbt`）；js + wasm-gc |
| `andares/moonbaby/web` | `moonbaby/web/` | js-only DOM 边界：`create_engine(canvas, …)`、`start_engine`/`stop_engine`（rAF）、`resize_engine`/`set_engine_size`、`attach_control`（轨道+右键平移+滚轮+触控捏合+惯性+`AttachControlOptions`）、`create_texture_2d_from_external_image`、`get_canvas_by_id`、`bind_surface_canvas`；依赖 `core` / `texture` / `gpu/js` / `moonkit/js` |
| `andares/moonbaby`（根包） | `moonbaby/moon.pkg` | 无源码，仅让 `README.mbt.md` 作为可执行文档被 `moon test` 检查；js-only |
| `andares/moonbaby-demo-smoke` | `demo/00-smoke/main/` | 冒烟页模块：契约 + `gpu/js`；js-only |
| `andares/moonbaby-demo-clear` | `demo/01-clear/main/` | S2 第一个真实渲染 demo：球+方块 + 半球/方向光 + 轨道相机 + 每帧 capture 回读写 DOM；依赖 `core`/`web`/`material`/`mesh`（不直接 import `gpu/js`） |
| `andares/moonbaby-demo-lit-sphere` | `demo/02-lit-sphere/main/` | S3 demo：纹理球+地面+圆环 + 四种灯光 + 轨道/平移/捏合相机 + limits + 每帧 capture 回读写 DOM；依赖 `core`/`web`/`material`/`mesh`/`texture`/`gpu` |
| `andares/moonbaby-demo-pbr-sphere` | `demo/03-pbr-sphere/main/` | S4 demo：PBR metallic/roughness 材质矩阵 + baseColor/ORM/normal/emissive 综合球 + Standard 棋盘地面 + 四种灯光 + 轨道相机 + 固定采样点/整帧 hash DOM 契约；依赖 `core`/`web`/`material`/`mesh`/`texture`/`math`/`gpu` |
| 工作区 | `moon.work` | members = `["moonbaby", "moonkit", "demo/00-smoke", "demo/01-clear", "demo/02-lit-sphere", "demo/03-pbr-sphere"]` |

依赖方向：`math` → `mesh`；`gpu` → `texture`；`gpu` → `shader`；`math` + `texture` + `shader` → `material`；`math` + `gpu` + `mesh` + `material` + `texture` + `shader` → `core`（只依赖 `gpu` 契约，不 import `gpu/js`）→ `web`（js-only，另依赖 `gpu/js`、`texture` 与 `moonkit/js`）；demo 只依赖 `core`/`web`/`material`/`mesh`/`texture`/`math`（及 `gpu` 选项枚举）与 `moonkit/js`。模块 `moonbaby/moon.mod` `supported_targets = "+js+wasm-gc"`（`preferred_target = "js"`）；`web`、`gpu/js`、`moonkit/js` 在包级声明 `supported_targets = "js"`；纯层门 `tools/check_pure_layers.sh` 覆盖 `math`、`gpu`、`gpu/mock`、`mesh`、`shader`、`material`、`texture`、`core`（生成文案表 `generated_error_messages.mbt` 列入 data-only 例外，因为英文错误文案里会提到浏览器 `window`/`document`/`navigator` 字样，但不含任何代码调用）。

模块目录平级的原因（2026-12-29 实测）：`.moonignore` 按目录树继承；moonkit 若嵌套在 moonbaby 模块根内，排除它的规则会让 moonkit 自己的归档为空、不排除则主库归档混入 moonkit 文件。

S3+ 的计划分层（纹理/PBR/loaders 等）见 `docs/plan.md` §6.1 与 `docs/plan-v2.md` §3、§6；S2 实际落地的 `mesh`/`material`/`core`/`web` 划分与理由见 D13。

## Version baseline

来自 `docs/plan.md` 头注（2026-12-29 调研时的实测环境，未在仓库内复测）：

| 项 | 版本 |
| --- | --- |
| moon | 0.1.20261218 (6ec65ea 2026-12-18) |
| moonc | v1.0.0-rc3+59b6157b9 (2026-12-22) |
| Node | v26.15 |
| 上游 `@babylonjs/lite` | 1.48.0（2026-12-17 发布，Apache-2.0） |

### Upstream source

- **本地参考副本**：`../Babylon-Lite`（相对仓库根；`https://github.com/BabylonJS/Babylon-Lite`，Apache-2.0，完整 git clone 含全部 tag，位于上层目录、不属 moonbaby 仓库、不入 git）。TS 源码：`../Babylon-Lite/packages/babylon-lite/src/`；官方架构规格：`../Babylon-Lite/docs/lite/architecture/`。仅用于阅读/查上游实现，不参与构建；npm tarball 仍由 `tools/fetch_upstream.sh` 固定到 1.48.0（parity 门读 `.repos/@babylonjs/lite/index.d.ts`）。
- **当前检出**：tag `npm-lite-v1.48.0`（commit `c0f7468ef0a1c29d108b9a8ecc665f1cbce7ded7`，2026-12-17）——对应 npm 基线 1.48.0。2026-12-30 克隆时上游 master 为 `83ecf81c`（2026-12-24，比 v1.48.0 多 11 个提交；当时尚无更新的 `npm-lite-v*` tag）。
- **纪律**：S0–S9 全部完成前保持 `npm-lite-v1.48.0`（API 严格按基线机械映射）。
- **全部阶段完成后的升级/比较流程**（随时可用）：

  ```bash
  git -C ../Babylon-Lite fetch --tags --prune
  git -C ../Babylon-Lite tag --sort=-v:refname | grep '^npm-lite-v' | head -1   # 最新 npm 版本 tag
  git -C ../Babylon-Lite log --oneline npm-lite-v1.48.0..<新tag>               # 版本间提交
  git -C ../Babylon-Lite diff npm-lite-v1.48.0..<新tag> -- packages/babylon-lite   # 源码差异
  git -C ../Babylon-Lite checkout <新tag>                                      # 切到新版本参考
  ```

  升级时同一改动同步：`tools/fetch_upstream.sh` 的 version/sha256、本文件 Version baseline、重生成 `docs/parity.md`（`tools/fetch_upstream.sh && moon run --target native tools/parity.mbtx`）、受影响的 `docs/divergences.md` 与实现。

## Decisions

- **D1 路线：MoonBit 原生重写，不做 npm 绑定**（2026-12-29，崔总确认）。Context：绑定路线三条实测障碍（MoonBit 不能 import npm ESM / `extern "js"` 只能内联或绑全局 / `#external type` = any 且 `extern "js"` 不支持 wasm-gc）。Decision：原生重写，API 形状对齐 Babylon Lite，目标 js 后端，零 npm 运行时依赖。Consequence：工作量按 S0–S9 分期；见 `docs/plan.md` §4、`docs/plan-v2.md` §1。
- **D2 API 机械映射**（2026-12-29，崔总）。对外 API 严格按上游机械映射（`camelCase` → `snake_case`，参数顺序/可选参数/返回语义一致）；内部文件与包组织可调整。细则：`PORTING.md`。
- **D2b API 严格跟随的时限**（2026-12-29，崔总追加）：在 API 进度完全追上 Babylon Lite 之前必须严格跟上游；追上以后视情况再定。已写入 `AGENTS.md` 硬规则 5。
- **D3 命名与发布**（2026-12-29，崔总）：mooncakes `andares/moonbaby` + `andares/moonkit`；npm `moonbaby` + `@andares/moonkit`（unscoped `moonkit` 已被占）；npm 自动发版延后（GitHub CI/CD，已有经验）。
- **D4 阶段纪律**（2026-12-29，崔总）：每阶段必须完整完成，不得把未完成部分往后延，不得虚假进度；后阶段内容可提前并入当前阶段（进度只可超不可拖）。原文见 `AGENTS.md` 硬规则 4 与 S0 spec。
- **D5 提交**（2026-12-29，崔总）：每个单元结束做一次本地 git commit（不 push）。补充原话（2026-12-30，崔总）：「推送我来推，我只说提交就只提交」——「提交」严格等于本地 `git commit`，即使本地 commit 已领先远端、崔总说「全部提交吧」也不得 push；`git push` 只能由崔总本人执行或崔总明确说「推送/push」时执行（2026-12-30 曾因把「全部提交吧」误解为 push 而越界推送过一次，已立此规则防止再犯）。
- **D6 README**（2026-12-29，崔总）：英文 `README.mbt.md` 主 + 中文 `README.zh-CN.md` 副 + `README.md` 软链；目的句「把 Babylon Lite 优雅的 WebGPU 使用体验带到 MoonBit」；底部两行徽章式 powered-by 广告（pi + @andares/pi-toolkits）。
- **D7 早先决策**（2026-12-29 采纳）：S0–S9 顺序由 agent 定；许可证跟随上游 Apache-2.0（LICENSE 原文 + NOTICE + 非官方声明 + 逐文件 provenance 头）；`docs/plan.md` §13 五项按建议通过。
- **D8 spec 粒度**（2026-12-29，崔总）：S0 spec 单单元批准；S1 起各自再写 spec。
- **D9 三张清单与工具库集群**（2026-12-29，崔总）：`docs/parity.md` / `docs/toolkit.md` / `docs/demos.md` 必须持续维护；基础工具库集群 `andares/moonkit`（`moonkit/`），先查 core/x/async/moonbitstack 再自建；es-toolkit 是 TS 库，MoonBit 不能引入（只借鉴 API 设计）。
- **D10 GPU 契约与跨后端路线**（2026-12-29，崔总确认按调研建议执行）：`gpu` 采用「WebGPU 形状的纯 MoonBit 契约 + 可替换后端」；S1 落契约 + `gpu/js` + `gpu/mock`，不实现 native、不自研 Vulkan 级抽象，WGSL 保持唯一 shader 源；未来 native 首期从 offscreen/readback 开始（优先 wgpu-native / `wgpu_mbt`），窗口 surface 后补；一致性按能力查询与降级处理，不要求跨后端像素一致。依据 `docs/research-render-backends.md`，工作项 `specs/S1-gpu-contract.md`；**S1 已按此落地**（2026-12-29，S1 执行 spec `specs/s0已经完成-s1可以开工-同时加入s1-增补工作项-提前做好webgpu接口抽.md`）。**S1 复审进展**：契约补齐 WebGPU 公开方法/描述符/枚举/limits，JS 后端捕获同步异常并路由到 error scope/uncaptured handler、按 owner 清理设备资源与 surface 当前纹理，mock 镜像新增面并追踪已释放句柄；`tools/check_webgpu_surface.mjs` 检查 schema→契约成员存在，`tools/parity.mbtx` 只扫描上游 API 包。**验收未闭合**：`tools/gen_gpu_binding.mjs` 仍只生成枚举/schema，实际描述符与调用壳为手写，尚未满足 spec 的 IDL 生成要求；该完整性门也不校验参数类型与全部重载签名。 **S1 收口（2026-12-30，收口 spec `specs/调研制定完全完成s1目标所需要做的工作spec-准备继续实施.md` 批准实施）**：固定 TypeScript `5.9.3` compiler API（`.repos/typescript` tarball + sha256 缓存，无 package.json/node_modules）解析 pinned `@webgpu/types@0.1.74`；AST 模型含 106 个唯一接口（修正旧正则 `GPU\w+` 漏根接口 `GPU` 的缺陷）、声明合并与 `Omit`/`Required` 继承、`Iterable`/`Record`/`Promise`/重载；`gpu/js` 生成 53 个真实描述符转换器与 111 个逐 overload 方法/属性调用壳并由后端直接调用；公开纯契约保留手写语义层（closed one-of enum、optional entryPoint/copy size、nullable 槽位），`tools/webgpu_contract_map.mjs` 作为生成器与 `tools/check_webgpu_surface.mjs` 共享映射，签名门直接读 `pkg.generated.mbti` 核对参数/optional/返回/字段/枚举变体/flag 常量及生成函数从手写后端的可达性。S1 验收完成。
- **D11 多后端预留为硬约束**（崔总 2026-12-29，S1）：除后端实现包及边界层（`gpu/js`、未来 `gpu/native`、`web`/`facade` 的 JS 边界）外，代码不得使用限定后端/平台的 API（`window`/`document`/`navigator.gpu`/`Promise`/`@js.JsValue`/`extern "js"`/`#external`/DOM 对象）；纯层只用纯 MoonBit 与契约类型、平台能力由调用方注入后端。已写入 `AGENTS.md` 硬规则 10，门：`tools/check_pure_layers.sh`。
- **D12 上游差异唯一登记处 `docs/divergences.md`**（崔总 2026-12-30，原话要求：「与上游实现与调用逻辑明显不一致的地方要定义好一个地方专门记录，这个信息要同步到agents.md，确保贯彻下去，回头要整理文档用」）。Decision：`docs/divergences.md` 固定列表格（10 列、`DIV-xxx` 稳定编号、一行一个上游符号）；`AGENTS.md` 硬规则 11 + 变更影响索引要求实现前登记并同步 `tools/parity-evidence.txt` 与重新生成 `docs/parity.md`；`tools/parity.mbtx` fail-closed 校验该表（重复/格式错/必填列空/上游符号或种类不符/moonbaby 符号不存在/差异类型越界 → 失败）并把「有 evidence + 有 DIV」标为 `partial`（Evidence 列写 `docs/divergences.md#DIV-xxx`），deferred 标记改 `deferred:S3+`。Consequence：整理上游差异文档以 `docs/divergences.md` 为单一事实源，`docs/parity.md` 不手改。
- **D13 S2 异步与包分层、frame graph 与 DOM 边界**（崔总 2026-12-30，S2 spec 问答确认）。Context：上游 Promise、MoonBit 包不能成环、`Mesh extends SceneNode`、`SceneContext` 持有 `RenderTask`、DOM/rAF 不能进纯层。Decision：① 异步统一回调式（`on_done~`/`on_error~`），S2 无异步工作的 `register_scene`/`render_frame`/`start_engine` 同步；② 包分 `mesh`（纯几何数据）+ `material`（纯材质属性）+ `core`（宽包含 engine/scene/camera/light/transform/Mesh/standard 装配/frame graph）+ `web`（js-only DOM 边界）；③ frame graph 做「公开最小 + 独立图」（公开 `FrameGraph`/`Task`/`RenderTask`/`RenderTarget`/`add_task*`/`FrameGraphContext` 家族，不含后处理/MRT/低层 pass API）；④ standard 最小含半球光 + 方向光漫反射，mesh 工厂只做 box+sphere，MSAA `1 | 4` 默认 4，demo 验收用像素读回 + CDP 拖拽。Consequence：写进 `PORTING.md` 的映射规则（Promise→回调/同步、TypedArray→`FixedArray`、union→enum、interface→trait/struct+`set_*`、错误码→`MoonbabyError`/`decode_error`）对后续阶段继续生效。
- **D14 S2 spec 三个 open question 拍板**（崔总 2026-12-30，v1 批注原话：「1、需要，demo需要一个可以被用户看到的结果，而不是测试脚本能探知到 2、一次性移植 3、这个可以延后」）。Decision：① `create_default_camera(scene)` 纳入 S2（`core`）；② `decode_error` 一次性移植上游 `error-messages` 全表——实测表长 **1532 条**（0 基 code，不是初稿估的 1535），由 `tools/gen_error_messages.mjs` 直接 import pinned `lib/error-messages.js` 的 `decodeLiteError` 用哨兵参数探测生成 `moonbaby/core/generated_error_messages.mbt`（上游 `${aN}` 存储为 `{aN}` 以避免 JS 模板字符串转义问题，运行时插值；生成物与 `node --test tools/error_messages_generator_test.mjs` 进 `tools/ci.sh`）；③ `attach_control` 的 panning 与键盘方向键延后（S2 只有左键旋转 + 滚轮 + 惯性）。
- **D15 父级体系使用上游同名 `IWorldMatrixProvider` / `IParentable` trait，属性 setter 与 `setParent` 函数严格区分**（2026-12-30，spec `specs/根据上面的测评提供完整解决的方案-还有哪些漏的全部要补上.md` v2 批准）。Context：上游 `SceneNode.parent` 与 `IParentable.parent` 类型是 `IWorldMatrixProvider | null`，`ArcRotateCamera extends Camera, IWorldMatrixProvider, IParentable` 与 `SceneNode` 同级；S2 把 `SceneNode.parent` 窄化成 `&SceneNode?` 且省略 `ArcRotateCamera.parent`（未登记即偏离 spec），第三方审查只剩 `DIV-073` 相机子节点不继承相机变换。Decision：① `parent()`/`set_parent` 类型统一为 `&IWorldMatrixProvider?`，`SceneNode` 继承 `IWorldMatrixProvider + IParentable`（`&SceneNode` 显式 `pub extend` 父 trait 方法）；② `ArcRotateCamera` 只实现 `IWorldMatrixProvider` + `IParentable`（不实现 `SceneNode`），世界矩阵为 `parent.world_matrix() * local_look_at`（`local_matrix` 与 `world_matrix` 分缓冲），靠 `parent.world_matrix_version()` 快照失效、版本号单调递增；③ `set_parent` 只对应属性赋值 `node.parent = …`（不反算 TRS、不动公开 `.children`），上游 `setParent` 重挂载函数保持 `deferred`（未来映射为同名顶层自由函数，与实例方法不同命名空间可共存）；④ `tools/parity.mbtx` 顶层 `fns` 只收不含 `::` 的自由函数，消除 `setParent` 误配 `T::set_parent`。Consequence：`DIV-073` 修复并从登记表移除（编号退役不复用），`IWorldMatrixProvider`/`IParentable`/`register_scene` disposed 守卫分别登记为 `DIV-074`/`075`/`076`。

- **D16 S3 包拆分、纹理与标准材质扩展、相机/灯光补漏**（崔总 2026-12-30，spec `specs/准备第三阶段的规划spec.md` 批准，批注：`check_demo.sh` 支持多 demo 且 README 写 demo 用法、键盘控制延后）。Context：S2 已提前做完 box/sphere 与半球/方向漫反射；S3 需补齐几何工厂、纹理基础、Standard 纹理/高光，并并入被标 `S3` 的相机/灯光遗留项。Decision：① 新建纯包 `moonbaby/texture`（依赖 `gpu` 契约；工厂接 `@gpu.Device` 而非 `EngineContext`，避免与 `core` 成环，登记 DIV-078）；② `material` 依赖 `texture`，`StandardMaterialProps` 增 specular/ambient/diffuse_texture/diffuse_coord_index/uv_scale/uv_offset/alpha_cut_off；③ `core` 的 `create_mesh_from_data` 真正上传 `uvs`（`float32x2` @location(2)），自写 standard WGSL 扩展纹理采样、逐灯 Blinn-Phong 高光、环境光、alpha 裁剪与点/聚光衰减；`MatUniforms` 扩为 `dc`/`sc`/`ec`/`ac`/`uv_m`/`uv_t` 六个 vec4，group 1 加纹理/采样器绑定（无纹理时绑 1×1 白兜底纹理）；材质 build-time 字段（纹理/uv 变换/invert_y）变化重建 bind group 并按 `has_uv`/textured/禁用光照/cull 选管线；④ 纹理用 `acquire_texture`/`release_texture` 引用计数与 `clone_texture_2d`、每设备采样器池、GPU blit mipmap 生成；外部图片由 `web.create_texture_2d_from_external_image` 桥接（`@gpu_js.external_image` + `copyExternalImageToTexture`），纯层 `create_texture_2d_from_external_source`；⑤ 新增 `PointLight`/`SpotLight` 与 `set_max_lights`（全局 `max_lights`，UBO 大小随其变化）；⑥ `ArcRotateCamera` 加六个 limit 字段 + `set_camera_limits`（立即 clamp + setter 自夹取 + 清零越界惯性，`None` 表示无界，登记 DIV-081）；⑦ `web.attach_control` 加右键平移、触控单指旋转/双指捏合、`AttachControlOptions`（keyboard 延后）；⑧ `tools/check_demo.sh` 扩为多 demo（默认 01-clear + 02-lit-sphere），02 增加中心像素带色彩（纹理采样）断言。Consequence：parity 126 `ported` + 68 `partial`；DIV-077–DIV-085 新增、DIV-012 退役、DIV-013/019/020/040/041/045/072 更新。

- **D17 S4 PBR 核心、WGSL 组合器与场景构建收口**（2026-12-30，spec `specs/开始第4阶段的spec.md` 批准；四项决策：直接光 GGX（IBL 留 S5）、Standard/PBR 均采用显式 `mark_material_ubo_dirty` / `rebuild_material` 语义、DIV-010/DIV-035 并入 S4、demo 用材质矩阵 + 综合球）。Context：S3 的 Standard 还是自写 WGSL 且每帧轮询材质签名；上游 composer 处理拓扑排序/slot 注入/段落替换/UBO 布局/绑定与顶点布局；PBR 需要 baseColor/ORM/法线/emissive 与多灯变体；`register_scene` 与 `register_frame_graph_context_async` 需要 preload/build 回调。Decision：① 新纯包 `moonbaby/shader`（仅依赖 `gpu`）实现 `compose_shader`、`compute_ubo_layout`、上游 368-byte `SceneUniforms` 与通用黄金；② `material` 拥有 `PbrMaterialProps`/factory/setter/guard/family/feature 位/UV opt-in、上游 Standard/PBR WGSL 模板与 fragment、24/UBO-layout writers，Standard 自写 WGSL 删除；③ `core` 内部 renderable/material-group、`RenderTask` variant/bind-group/pipeline 缓存、368-byte scene UBO、`16 + 64*max_lights` lights UBO、mesh/material UBO、显式 dirty version 与 `rebuild_material`、opaque(100)/transparent(150) 稳定排序、纹理 acquire/release、零 UV 缓冲兜底、首帧预编译；④ `Task` 增加默认同步 `preload(on_done~, on_error~)`，`register_scene` / `register_frame_graph_context_async` 改为回调式并在 preload 成功后 build/注册（全部同步 preload 同步 `on_done`；disposed/registered/失败路径不注册）；⑤ 黄金由 `tools/gen_shader_goldens.mjs` 直接加载 pinned `.repos/@babylonjs/lite/lib/*` 生成 Standard/PBR/composer 逐字节与 UBO 布局语料，case id 必须全部消费，生成器测试 + `tools/ci.sh` 复现门；⑥ 新差异 DIV-086–DIV-099 登记，DIV-010/018/019/030/034/045/052 更新，DIV-020/035 退役；⑦ `demo/03-pbr-sphere` 提供六个球 + 综合纹理球 + Standard 地面与 DOM 固定采样契约，`tools/check_demo.sh` 默认加入 03 并断言 smooth/rough 金属差与 composite 色彩/亮度。Consequence：API 覆盖 130 `ported` + 82 `partial`；S4 自动验证全绿，待人工验收后写入 FINISHED。

## Investigation archive

- 2026-12-30 S4 实测（写进 spec 与 change record）：`moonbaby/shader` 的 composer 直接对照 `.repos/@babylonjs/lite/lib/*.js`（minified runtime）逐字节生成黄金；`compose_shader` 的 fragment/BGL 排序要按 UTF-16 code-unit 字典序（JS `sort()`），MoonBit `String` 默认 `<` 不是该顺序；场景 UBO 结构体名等经上游 minify 后是单字符（`struct a{...}`），黄金必须逐字节保真；MoonBit 无 `~` 按位非，`/` 与位运算、`||`/`&&`/`-`/`&` 混用需显式括号；`let` 绑定不可 `+=`（需 `let mut`/Ref 字段重赋）；`#warnings("-unused_error_type")` 可用于保留 `raise MoonbabyError` 签名但当前无错误路径的函数（`rebuild_material`）。
## S2 实测记录（2026-12-30）

- **MoonBit 父 trait 的 impl/extend 实测约束（2026-12-30，双包 `/tmp` 工程实测）**：① `trait Sub : Super` 时，`Super` 的方法在 `&Sub` trait 对象上**不会**自动成为点调用方法，必须 `pub extend &Sub with Super::{...}`（直接 `Sub::` 自身声明的方法在 `&Sub` 上天然可点调用，再写 `pub extend &Sub with Sub::{...}` 会报 `E4056`）；② `pub impl Sub for T` 要求 `Super` 的 `impl` 已显式存在（否则报 `E4018`），父 trait impl 不自动推导；③ 固有方法 `pub fn T::foo` 与 `pub extend T with Trait::{foo}` 同名冲突报 `E4056`——删掉固有包装、由 `pub impl Trait` 直接实现并 `pub extend` 后，`t.foo()` 调用形态不变；④ 顶层自由函数 `fn set_parent(a, b)` 与实例方法 `T::set_parent(self, b)` 可同包同名共存；⑤ 子 trait 对象 `&Sub` 可隐式赋值/转换到 `&Super`，具体 struct 也可隐式转 `&Trait`；⑥ `world_matrix()` 返回的是实体内部复用的 `FixedArray` 引用，测试里跨重算保存快照必须 `.copy()`；⑦ `moon test` 不刷新 `pkg.generated.mbti`，公开契约变化后要跑 `moon info --target js` 刷新并提交 `.mbti`。

- **无头 Chrome swapchain 上屏（`Page.captureScreenshot`）需要 `--use-vulkan=swiftshader`**：现有四旗标 `--enable-unsafe-webgpu --enable-unsafe-swiftshader --enable-features=Vulkan --use-angle=swiftshader` 下，`surface.getCurrentTexture()` 渲染和 `copyTextureToBuffer` 回读像素完全正确（球心 `246,93,70,255`），但 Chrome 合成器截图里 canvas 全白；加上 `--use-vulkan=swiftshader` 后截图与屏幕显示都正常。只给 `--enable-features=Vulkan`（不带 angle swiftshader）则 device 失效、`mapAsync` 报 `A valid external Instance reference no longer exists`。`tools/check_demo.sh` 已带上完整旗标。
- **`GPUBuffer.unmap()` 会 detach mapped ArrayBuffer**：调用后 `getMappedRange()` 返回的 `Uint8Array.length` 立即变 `0`。必须先读出/拷贝数据再 `unmap()`（mock 不会 detach，所以只有真 Chrome 能暴露这个 bug）。
- **WebIDL `unsigned long` 带 `[EnforceRange]` 拒收负 JS number**：`DepthStencilState::new` / `MultisampleState::default()` 默认 `stencilReadMask` / `stencilWriteMask` / `multisample.mask = 0xffffffff`，在 MoonBit `Int32` 里是 `-1`，直接 `from_int` 传给 Chrome 报 `Value is outside the 'unsigned long' value range`。修复：`gpu/js` 生成转换器对无符号 WebGPU typedef（`GPUSize32`/`GPUStencilValue`/`GPUSampleMask`/`GPUFlagsConstant` 等）字段输出 `set_u32`（用 `(v.to_int64() & 0xffffffffL).to_double()` 转为无符号 JS number），已加生成器测试与 `gpu/js` 回归测试。
- **WGSL 同一模块不能有两个同名入口函数**：vertex 和 fragment 都叫 `main` 会报 `redeclaration of 'main'`；moonbaby 用 `vs_main` / `fs_main`（对应 `RenderPipelineDescriptor.vertex.entry_point` / `fragment.entry_point`）。
- **MoonBit 实体身份、闭包引用与 `.mbti` 形态**：`physical_equal` 对 `&Trait` trait 对象不成立（每次包装产生不同引用），对闭包与具体 struct 成立；因此 `core` 给实体和 task 分配显式整数 `id` 做身份比较（`remove_from_scene`、`add_task_after`、`unregister_frame_graph_context` 等按 id 匹配）。`pub type A = B` 在 `.mbti` 里写成 `#alias(A)` 放在 `pub struct B` 上方，`pub(open) trait T` 单独成行——`tools/parity.mbtx` 的 `scan_mbti` 已支持二者，并支持 `parity-evidence.txt` 显式 `(pkg, symbol)` 映射（例如上游 `LightBase` → moonbaby `Light` 枚举）。`create_engine` 的 `on_done` 在 `gpu/js` 经真实 Promise 异步触发，Node 测试里要同步断言需用同步 thenable（`{ then(cb, err) {...} }`，同 `gpu/js` 测试）。


- 2026-12-29 S0 实测（写进 S0 spec 与 `.agents/implementations/` 记录）：headless Chrome 的 WebGPU canvas swap chain 需要 `--enable-features=Vulkan --use-angle=swiftshader`（否则 configure 后 device 立刻 destroyed，`mapAsync` 报 "A valid external Instance reference no longer exists"）；`--virtual-time-budget` 下 `GPUBuffer.mapAsync` 不会在期限内 resolve，故冒烟用 CDP 实时轮询。
- 2026-12-29 跨渲染后端调研归档：`docs/research-render-backends.md`（MoonBit 多目标、moonwgpu/wgpu_mbt/moonnaga、Godot RenderingDevice、提前抽象成本）。
- 2026-12-29 S1 实测（写进 S1 spec 与 change record）：`moonbaby/moon.mod` `supported_targets = "+js+wasm-gc"` 与包级 `supported_targets = "js"` 组合可用；`moon check/test --target wasm-gc <path>` 对纯包生效，且 `moon check --target wasm-gc` 不改写 `pkg.generated.mbti`；`Int64` 负值经 `extern "js"` 变成无符号大数（`-1L` → `18446744073709551615`），不要用负 `Int64` 哨兵。
