# Finished work

> Closed work only: a summary, the evidence pointer, and the historical appendix.
> Never restate a spec here; link to it. Never keep an open item here.

## Summary

### 2027-01-01 — S8：动画核心 + skeleton / morph + 形变阴影与拾取（`demo/07-animated-gltf`）（已验收）

- spec：`specs/开始规划第8阶段.md`；证据：`.agents/implementations/2026-12-31_1728_s8-animation-core.md`、`2027-01-01_0247_s8-third-party-review-fixes.md`、`2027-01-01_0356_s8-upstream-goldens-fixtures-and-scratch-closure.md`、`2027-01-01_0457_s8-third-party-review-lifecycle-and-evidence-fixes.md`。
- 动画核心（`core` 纯层）：glTF sampler（LINEAR/STEP/CUBICSPLINE）、group/controller/manager、强类型 property target + 自定义 binding、weight/fade/crossfade、mask/additive、18 easing、curve inspection/editing、frame interpolation；skeleton/morph runtime、形变阴影 bounds/caster、形变 GPU picking 与 `compute_deformed_position_to_ref`。
- 端到端：`gltf` 装配 animation/skin/morph + `AssetContainer.animation_groups`；`material` morph/skeleton fragment 与 Standard skeleton opt-in；`web` manager rAF 启停；`demo/07-animated-gltf` 五模式（default/blend/property/pick/std-skel）。
- 差异与数据：DIV-176–DIV-191（共 184 行登记）；205 `ported` + 153 `partial`；pinned 上游黄金（easing/sampler/resource/controller/mixer/property/curve + WGSL/UBO/动态 bounds/picking）逐值/逐字节消费。
- 验收：2027-01-01 崔总确认视为验收通过（S4–S8 一并确认）。

### 2026-12-31 — S7：非 CSM 阴影 + GPU picking + 核心生命周期（`demo/06-shadows`）（已验收）

- spec：`specs/继续第7阶段.md`；证据：`.agents/implementations/2026-12-31_0219_s7-shadows-picking-lifecycle.md`、`2026-12-31_0306_s7-third-party-review-fixes.md`。
- 新纯包 `picking`（1×1 ID/depth/detail targets、24-bit ID、detail barycentric/normal/UV、thin ignore、串行队列、dispose 守卫）；`material` receiver PCF/ESM/omni fragment、caster/soft-transparent Bayer dither；`core` 方向 ESM+blur、方向/聚光/点光六面 PCF 生成器与 task、`register_scene_with_shadow_support`、灯光筛选、Mesh 字符串 id/receive_shadows/pickable/lazy CPU geometry、生命周期入口（`on_scene_dispose`/`unregister_scene`/`rebuild_scene_renderables`/`remove_mesh(es)_from_task`/`wait_for_gpu_idle`/`wait_for_gpu_resource_retirements`）；`web` `pick_async`。
- `demo/06-shadows` 五模式（ESM/PCF/spot/point/pick）；DIV-143–DIV-175；150 `ported` + 137 `partial`。
- 备注：本机 SwiftShader 缺 `primitive-index`，detailed picking 真 Chrome 路径按 feature 门控（mock 与 basic 路径已覆盖）。
- 验收：2027-01-01 视为验收通过。

### 2026-12-30 — S6：glTF / GLB 静态加载 + 常用扩展 + 完整非 culling thin instances（`demo/05-gltf-viewer`）（已验收）

- spec：`specs/开始第6阶段spec.md`；证据：`.agents/implementations/2026-12-30_2013_s6-gltf-thin-instances.md`、`2026-12-30_2044_s6-third-party-review-fixes.md`、`2026-12-30_2110_s6-completion-material-interleave-evidence.md`、`2026-12-30_2230_s6-review-hardening.md`、`2026-12-30_2239_s6-interleave-lazy-destride.md`。
- 新纯包 `gltf`（GLB/JSON、accessor/sparse/interleave、层级 RH→LH、材质/扩展、灯光/可见性/EXT 实例、`build_gltf_asset`）；`core` `AssetContainer`/共享几何引用计数/submit-fence 退役/完整 thin instances；`material` tangent/flat/UV2/vertex color/unlit/specAA/thin WGSL；`web` `load_gltf`（Url/Bytes/Blob、外部资源、KTX2、ORM 合成）。
- `demo/05-gltf-viewer`（BoomBox 默认 + `?mode=instancing` + fixture 矩阵）；DIV-125–DIV-138；146 `ported` + 105 `partial`。
- 验收：2027-01-01 视为验收通过。

### 2026-12-30 — S5：环境 / IBL / 纹理变体与 `demo/04-environment`（已验收）

- spec：`specs/来吧-第5阶段-还是先调研做spec.md`；证据：`.agents/implementations/2026-12-30_0847_s5-ibl-ktx-ktx2-demo-04-environment.md`、`2026-12-30_0937_s5-gpu.md`。
- 新纯包 `environment`（HDR/RGBE、SH、`.env`、equirect→cube、GGX prefilter、BRDF LUT、RGBD decode）；`texture` 增 `CubeTexture`/`EnvironmentTextures`/prefilter/逐面 mipmap/KTX1/KTX2 上传；`material` 增 IBL fragment、Standard tone mapping/cube reflection；`core` 增 image processing/环境/背景天空盒、optional device features；`web` 增 URL 纹理/cube/KTX/HDR/`.env` loaders 与自托管 KTX2 decoder。
- `demo/04-environment` 五模式（hdr/env/standard/ktx/lighting）；DIV-100–DIV-124，退役 DIV-064；135 `ported` + 99 `partial`。
- 验收：2027-01-01 视为验收通过。

### 2026-12-30 — S4：PBR 核心 + WGSL 组合器 + 场景构建收口（`demo/03-pbr-sphere`）（已验收）

- spec：`specs/开始第4阶段的spec.md`；证据：`.agents/implementations/2026-12-30_0631_s4-pbr-composer-and-demo03.md`、`2026-12-30_0658_s4-third-party-review-fixes.md`。
- 新纯包 `shader`（`compose_shader`、`compute_ubo_layout`、368-byte SceneUniforms、通用黄金）；`material` 增 PBR props/factory/setter/feature、上游 Standard/PBR WGSL 模板与 UBO writers；`core` 增 renderable/material-group/variant/pipeline/bind-group 缓存、显式 material dirty/rebuild、368-byte scene UBO、opaque/transparent 稳定排序、回调式 `register_scene` / `register_frame_graph_context_async`、首帧预编译。
- `demo/03-pbr-sphere` 材质矩阵 + 综合球 + Standard 地面；DIV-086–DIV-099（退役 DIV-020/035）；130 `ported` + 82 `partial`。
- 验收：2027-01-01 视为验收通过。

### 2026-12-30 — S3：几何工厂 + 纹理基础 + Standard 纹理/高光 + 相机/灯光补漏（`demo/02-lit-sphere`）

- spec：`specs/准备第三阶段的规划spec.md`（v1 批准；批注落实：`check_demo.sh` 支持多 demo、README 写 demo 用法、键盘控制延后）；证据：`.agents/implementations/2026-12-30_0427_s3-geometry-texture-standard-material-and-camera-light-follo.md`。
- 新纯包 `moonbaby/texture`：`Texture2D`（契约 GPU 句柄）、`create_texture_2d_from_pixels` / `create_texture_2d_from_external_source`、采样器池、GPU mipmap 生成、`acquire_texture` / `release_texture` 引用计数、`clone_texture_2d`、`TextureError`。
- `moonbaby/mesh` 新增 ground / plane / torus 数据工厂与选项；`core` 新增 `create_ground` / `create_plane` / `create_torus`、`create_mesh_from_data` 真正上传 UV、点光/聚光与 `set_max_lights`、`set_camera_limits`；自写 standard WGSL 加 diffuse 纹理采样、Blinn-Phong 高光、环境光、alpha 裁剪与点/聚光衰减，材质/纹理 build-time 变化重建 bind group/管线。
- `moonbaby/material` `StandardMaterialProps` 扩展 specular/ambient/diffuse 纹理/uv 变换/alpha 裁剪；`moonbaby/web` `attach_control` 加右键平移、触控单指旋转/双指捏合与 `AttachControlOptions`，并新增 `create_texture_2d_from_external_image`。
- demo 与验收：`demo/02-lit-sphere`（纹理球+地面+圆环、四种灯光、轨道/平移/捏合 + limits），`tools/check_demo.sh` 支持多 demo（默认 `01-clear 02-lit-sphere`；02 额外断言中心像素带色彩证明纹理采样），截图存 `demo/02-lit-sphere/screenshot.png`；`tools/check_pure_layers.sh` / `tools/ci.sh` 纳入 `texture`。
- 差异与清单：`docs/divergences.md` 更新既有行、退役 DIV-012、新增 DIV-077–DIV-085；`docs/parity.md` 126 `ported` + 68 `partial`；`docs/demos.md`、README 英中（含 demo 用法）、PORTING、SKILL、`specs/PLAN.md`、ARCHITECTURE/FUTURE 同步。
- 验证：js 测试、纯层 wasm-gc 155/155、全部库包 100% 分支覆盖、纯层门、parity 8/8 与生成物复现、无头 Chrome 冒烟与两个 demo 检查通过。

### 2026-12-30 — S2 补漏收口：`IWorldMatrixProvider` / `IParentable` 父级体系、相机层级与审查残留修复

- spec：`specs/根据上面的测评提供完整解决的方案-还有哪些漏的全部要补上.md`（v2 批准）；证据：`.agents/implementations/2026-12-30_0335_s2-parent-hierarchy-and-review-residuals.md`。
- 完整父级体系：`SceneNode` 继承 `IWorldMatrixProvider + IParentable`，节点、灯光与相机均可作为父级；`ArcRotateCamera` 支持 `parent` 与父版本快照缓存，世界矩阵按上游合成；`add_to_scene` 为含 Camera 的所有实体子节点设置父级，`remove_from_scene` 清除 Camera 自身父级，`DIV-073` 闭环并退役。
- 残留修复：`create_engine_with` 对 `pub(all)` 字面量构造的 MSAA 参数也归一化为 1 或 4；`register_scene` 的 disposed 守卫登记为 `DIV-076`；`IWorldMatrixProvider` 与 `IParentable` 登记为 `DIV-074`/`DIV-075`。
- parity 与文档：`tools/parity.mbtx` 顶层函数候选只收自由函数，消除 `setParent` 误配方法的问题；`docs/parity.md` 为 110 `ported`、58 `partial`、`setParent` 如实 deferred；PORTING、SKILL、README、PLAN 与架构记忆同步。
- 验证：`tools/ci.sh` 全绿（JS 161/161、纯层 wasm-gc 130/130、全部库包 100% 分支覆盖、parity 8/8、真 Chrome 冒烟与 demo 检查通过）。

### 2026-12-30 — S2 核心渲染闭环与第一个真实 demo（`demo/01-clear`）与差异登记机制

- spec：`specs/开始进入第三阶段-先调研做spec-注意这一阶段需要做第一个demo了.md`（v1 批准，崔总批注 3 条 open question 已落实为 D17–D19 / 架构 D14）；证据见 `.agents/implementations/2026-12-30_0230_s2-core-rendering-loop-and-demo-01-clear.md`。
- 差异登记机制（崔总追加要求）：`docs/divergences.md` 为上游差异唯一登记处，`AGENTS.md` 硬规则 11 + 变更影响索引；`tools/parity.mbtx` fail-closed 校验登记表并产出 `partial` 状态（`docs/divergences.md#DIV-xxx` 链接）与 `deferred:S3+`（支持 `#alias`、`pub(open) trait`、显式 evidence 符号映射）；`tools/parity-evidence.txt` 维护 evidence。
- 新包：`moonbaby/mesh`（`create_box_data`/`create_sphere_data` 与上游数值一致）、`moonbaby/material`（`Material` enum + `StandardMaterialProps` + `create_standard_material`）、`moonbaby/core`（engine/surface/scene/node/camera/light/mesh、frame graph 最小集 + `FrameGraphContext`、`standard` 半球+方向漫反射 WGSL、MSAA 1|4 默认 4 + `depth24plus` reverse-Z、`render_frame`、`capture_screenshot`、显式 dispose、`create_default_camera`、`MoonbabyError`/`decode_error` + 生成器全量移植 1532 条上游错误文案表）、`moonbaby/web`（`create_engine`/`start_engine`/`stop_engine`/`resize_engine`/`set_engine_size`/`attach_control`/`get_canvas_by_id`/`bind_surface_canvas`）。
- demo 与验收：`demo/01-clear`（4x MSAA 光照球和方块 + 轨道相机拖拽/滚轮），`tools/check_demo.sh` 无头 Chrome 实测通过（status `MOONBABY_DEMO01_OK`、中心像素与角像素不同、CDP 拖拽后帧 hash 改变），截图存 `demo/01-clear/screenshot.png`；`tools/check_demo.sh` 已串入 `tools/ci.sh`。
- 顺带修复 `gpu/js` 真实 WebGPU 暴露的问题：无符号 u32 字段生成 `set_u32`（避免 `0xffffffff` 变成 `-1` 触发 WebIDL EnforceRange 异常）；`core` 修复 mid-frame capture 在 `COPY_SRC` 未配置时提前拷贝（对齐上游 `_swapchainCopySrc` 检查）与 `unmap()` 后再读 mapped 数据的问题。
- 验证：`tools/ci.sh` 全绿（js/wasm-gc 测试、全部库包 100% 分支覆盖、纯层门、`parity.mbtx` 与生成物复现、WebGPU 生成器/签名门、错误表生成器测试与复现、`demo/00-smoke` 冒烟与 `demo/01-clear` 检查）。

### 2026-12-30 — S1 收口：生成式 WebGPU 绑定、契约 optional/nullable 语义与签名级验收

- spec：`specs/s0已经完成-s1可以开工-同时加入s1-增补工作项-提前做好webgpu接口抽.md`（并入 `specs/S1-gpu-contract.md`）+ 收口 spec `specs/调研制定完全完成s1目标所需要做的工作spec-准备继续实施.md`；证据见 `.agents/implementations/` 收口 change record。
- 生成边界：固定 TypeScript 5.9.3 compiler API（`.repos/` + sha256，无 npm 运行时依赖）解析 pinned `@webgpu/types@0.1.74`；生成 33 枚举/25 features（位序保持源码顺序）、106 接口完整签名 schema、53 个描述符转换器与 111 个逐 overload 调用/属性壳；手写部分只保留公开纯契约与后端 owner/error scope/Promise/事件/入口适配及 5 个字段级小 helper。
- 契约补齐：`copy_buffer_to_buffer` 可选 size（`0L` offset 走 WebGPU shorthand overload）、`CommandBufferDescriptor` 可选 finish descriptor、`entry_point : String?`（None 省略 key）、nullable 集合槽位（`color_attachments` / `color_formats` / `buffers` / `bind_group_layouts` 中 `None` → JS `null`）、read-only depth/stencil 可省略 load/store/clear、`Buffer?` 解绑 vertex buffer；`bind_group_layouts` 允许空槽。
- 门禁与验证：生成器与 `check_webgpu_surface.mjs` 共用 `webgpu_contract_map.mjs`；签名门读 `.mbti` 比对参数/optional/返回/字段/枚举/flags，检查生成函数可达、无平行手写转换表、无后端绕过生成壳的直接调用；Node `node:test` 8 个测试含负向变异用例。`tools/ci.sh` 全绿（js 51/51、纯包 wasm-gc 33/33、覆盖率 gpu 1171/1171·gpu/js 1990/1990·gpu/mock 700/700·math 345/345·moonkit/js 2/2、生成物可复现、冒烟 `MOONBABY_SMOKE_OK 51,102,153,255`）。

### 2026-12-29 — S0 仓库骨架、治理文件与 WebGPU 冒烟

- spec：`specs/moonbit-生态引入-babylon-lite-moonbaby-库方案调研.md`（v1 批准）；证据：`.agents/implementations/2026-12-29_2018_s0-skeleton-webgpu-smoke.md`、`.agents/implementations/2026-12-29_2024_s0-flat-module-layout-packaging-fix.md`。
- 布局：模块目录平级 —— `moonbaby/`（andares/moonbaby）、`moonkit/`（andares/moonkit）、`demo/00-smoke/`；仓库根不是模块（否则 `.moonignore` 继承会让 moonkit 空归档，实测见架构归档）。
- 交付：`moon.work` 工作区（`andares/moonbaby` + `andares/moonkit` + `demo/00-smoke`）；`moonkit/js`（JsValue/JsPromise 桥）、`gpu`（清屏 + 像素回读最小 WebGPU 绑定，Node mock 测试 100% 分支覆盖）；`demo/00-smoke`（纯 MoonBit ESM 页）；`tools/{ci,check_coverage,smoke_chrome,build_demo_site,fetch_upstream,parity.mbtx}`；`docs/parity.md`（2262 个上游符号，0 ported）、`docs/toolkit.md`、`docs/demos.md`；`README.mbt.md`/`README.zh-CN.md`；`LICENSE`/`NOTICE`/`PORTING.md`；`skills/moonbaby/SKILL.md`；`.github/workflows/ci.yml`；`AGENTS.md` 硬规则（阶段纪律、API 严格跟随上游、三张清单、工具库规则、命名）。
- 验证：`tools/ci.sh` 全绿（fmt/check/test 12、coverage 54/54 + 2/2、parity 无 diff、无头 Chrome 冒烟 `MOONBABY_SMOKE_OK 51,102,153,255`）。首次本地 commit 见 git log。

## Historical appendix

_None yet._
