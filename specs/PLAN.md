# Plan (open work)

> Route-level plan and open questions only. A unit of work gets its own
> `specs/<unit>.md` before implementation starts; closed work moves to
> `.agents/memory/FINISHED.md` as a summary plus an evidence pointer.
> Progress itself lives in the todo tool — never here.

## Route

- 阶段计划：S0–S9 十个阶段，见 `docs/plan-v2.md` §3。
- **S0 已完成**（2026-12-29）：仓库骨架、治理文件、`moonkit/js`、`gpu` 最小绑定、`demo/00-smoke`、三张清单、skill、CI 门。spec：`specs/moonbit-生态引入-babylon-lite-moonbaby-库方案调研.md`。
- **S1 已完成**（2026-12-30 收口验收）：`moonbaby/math`、`moonbaby/gpu` 纯契约、`moonbaby/gpu/js`（TypeScript AST 生成签名 schema/描述符/逐 overload 调用壳 + 手写桥，`.mbti` 签名级门）、`moonbaby/gpu/mock`、`demo/00-smoke` 迁移。spec：`specs/s0已经完成-s1可以开工-同时加入s1-增补工作项-提前做好webgpu接口抽.md`（并入 `specs/S1-gpu-contract.md`）与 `specs/调研制定完全完成s1目标所需要做的工作spec-准备继续实施.md`。
- **S2 已完成**（2026-12-30 收口验收）：核心渲染闭环与第一个真实渲染 demo。spec：`specs/开始进入第三阶段-先调研做spec-注意这一阶段需要做第一个demo了.md`；证据见 `.agents/memory/FINISHED.md` 与对应 change record。
  - 包：`moonbaby/mesh`（`create_box_data` / `create_sphere_data`）、`moonbaby/material`（`Material` / `StandardMaterialProps`）、`moonbaby/core`（纯层 engine/surface/scene/camera/light/transform/mesh + 最小 frame graph / `RenderTask` / `RenderTarget` / `FrameGraphContext` + 半球/方向漫反射 standard WGSL + 4x MSAA/reverse-Z + 截图回读 + 1532 条全量错误文案表）、`moonbaby/web`（js-only DOM 边界 + rAF + `attach_control`）。
  - 治理：`docs/divergences.md` 成为上游差异唯一登记处（AGENTS 硬规则 11），`tools/parity.mbtx` 校验并产出 `partial` 状态（110 `ported` + 58 `partial`）。
  - demo：`demo/01-clear` 通过 `tools/check_demo.sh`（DOM `MOONBABY_DEMO01_OK`、中心像素 ≠ 角像素、CDP 拖拽后帧 hash 变化）与 `tools/ci.sh` 全部门。
  - 补漏收口：完整 `IWorldMatrixProvider` / `IParentable` 父级体系、相机层级与审查残留修复（spec：`specs/根据上面的测评提供完整解决的方案-还有哪些漏的全部要补上.md`；证据见 `.agents/memory/FINISHED.md` 对应补漏记录与 change record）。
- **S3 已完成**（2026-12-30 收口验收）：几何工厂补齐 + Standard 材质高光/纹理 + 纹理基础 + 相机/灯光补漏。spec：`specs/准备第三阶段的规划spec.md`；证据见 `.agents/memory/FINISHED.md` 与对应 change record。
  - 包：`moonbaby/mesh`（新增 `create_ground_data` / `create_plane_data` / `create_torus_data` 与选项类型）、`moonbaby/texture`（新纯包：`Texture2D` / 像素与外部图片纹理 / 采样器池 / mipmap 生成 / 引用计数 `acquire_texture` / `release_texture` / `clone_texture_2d`）、`moonbaby/material`（`StandardMaterialProps` 扩展 specular / ambient / diffuse 纹理 / uv 变换 / alpha 裁剪）、`moonbaby/core`（`create_ground` / `create_plane` / `create_torus`、UV 顶点流、点光/聚光与 `set_max_lights`、`set_camera_limits`、自写 WGSL 扩展纹理采样 + Blinn-Phong 高光 + 环境光 + alpha 裁剪 + 点/聚光衰减、材质/纹理 build-time 重建）、`moonbaby/web`（`attach_control` 平移/触控捏合/`AttachControlOptions`、`create_texture_2d_from_external_image`）。
  - demo 与验收：`demo/02-lit-sphere`（纹理球 + 地面 + 圆环、四种灯光、轨道相机 + 平移/捏合/limits），`tools/check_demo.sh` 支持多 demo（`tools/check_demo.sh [01-clear|02-lit-sphere]`）；README 补齐 demo 用法。
  - 差异与清单：`docs/divergences.md` 新增 DIV-077–DIV-085（并更新既有行），`docs/parity.md` 125 `ported` + 68 `partial`。
- **S4 已实现（自动验证通过，待人工验收）**（2026-12-30）：PBR 核心 + WGSL 组合器 + 场景构建收口（`demo/03-pbr-sphere`）。spec：`specs/开始第4阶段的spec.md`；证据：`.agents/implementations/` S4 change record。
  - 新纯包 `moonbaby/shader`（组合器、UBO 布局、368-byte SceneUniforms、通用黄金）；`moonbaby/material` 增加 `PbrMaterialProps`/factory/setter/guard/family/feature 位/UV opt-in、上游 Standard/PBR WGSL 模板与 fragment、UBO writers（删除 core 自写 Standard WGSL）；`moonbaby/core` 增加内部 renderable/material-group、variant/pipeline/bind-group 缓存、显式 material dirty/rebuild、368-byte SceneUniforms + 动态灯光/mesh/material UBO、opaque/transparent 稳定排序、零 UV 兜底、纹理 acquire/release、回调式 `register_scene` / `register_frame_graph_context_async` 与 `Task::preload`、首帧预编译。
  - 差异与清单：`docs/divergences.md` 更新 DIV-010/018/019/030/034/045/052，退役 DIV-020/035，新增 DIV-086–DIV-099；`docs/parity.md` 130 `ported` + 82 `partial`；`docs/demos.md` 加入 03；`tools/check_demo.sh` 默认跑 01/02/03。
  - 验证：`tools/ci.sh` 全部门（js 226/226、纯层 wasm-gc 189/189、所有库包 100% 分支覆盖、shader 黄金复现、parity、WebGPU 生成门、真 Chrome smoke + 三个 demo）；人工验收通过后再写入 `.agents/memory/FINISHED.md`。
- **S5 已实现（自动验证通过，待人工验收）**（2026-12-30）：环境 / IBL / 纹理变体与 `demo/04-environment`。spec：`specs/来吧-第5阶段-还是先调研做spec.md`；证据：`.agents/implementations/` S5 change record（record_change 生成）。
- **S6 已实现（自动验证通过，待人工验收）**（2026-12-30）：glTF/GLB 静态加载、常用扩展、AssetContainer/共享几何与完整非 culling thin instances，`demo/05-gltf-viewer`。spec：`specs/开始第6阶段spec.md`；证据：`.agents/implementations/` S6 change record。
  - 新纯包 `moonbaby/environment`（HDR/RGBE flat+RLE、SH→pre-scaled、`.env` 解析、equirect→cube、GGX prefilter、BRDF LUT、RGBD compute 解码）；`moonbaby/texture` 增 `CubeTexture`/`EnvironmentTextures`/prefilter/逐面 mipmap/KTX1/KTX2 纯上传；`moonbaby/material` 增上游 IBL fragment、Standard 指数 tone mapping、Standard cube reflection；`moonbaby/core` 增 scene image processing/环境 contributor/rotation/blur、order-0 solid/HDR/Standard 天空盒背景与可选 `OPTIONAL_DEVICE_FEATURES` 请求（退役 DIV-064）；`moonbaby/web` 增 URL 纹理/cube/KTX1/KTX2 loaders 与 HDR/`.env` loaders（join-owned、URL cache 随 `dispose_engine` 清理）、`set_ktx2_decoder_url` 自托管真实 decoder。
  - 差异与清单：更新 DIV-019/030/086/099，退役 DIV-064，新增 DIV-100–DIV-124；`docs/parity.md` 135 `ported` + 99 `partial`；`docs/demos.md` 加 04；`tools/check_demo.sh` 默认跑 01–03 及 04 全部 5 模式并校验本地 origin 网络。
  - 验证：`tools/ci.sh` 全部门（所有库包 100% 分支覆盖，环境/IBL/天空盒/prefilter/KTX 上游黄金逐字节，真 Chrome smoke、01/02/03 与 demo04 全部模式 + 真实 KTX2 decoder ASTC/BC7/RGBA8 路径与零外网请求）。人工验收通过后再写入 `.agents/memory/FINISHED.md`。
- **S8 已实现（自动验证通过，待人工验收）**（2026-12-31）：动画核心 + skeleton/morph 渲染 + 形变阴影与拾取（`demo/07-animated-gltf`）。spec：`specs/开始规划第8阶段.md`；证据：`.agents/implementations/` S8 change record。
  - `moonbaby/core` 新增纯 MoonBit animation 数据/求值/group/manager/property 强类型 target（node/camera/light/material + custom binding）、weight/fade/crossfade、property weighted mixer、glTF weighted/additive TRS+skeleton mixer、mask、18 easing、curve inspection/editing、frame interpolation、controller（glTF TRS/skin/morph）、skeleton/morph runtime、`compute_deformed_position_to_ref`；`moonbaby/material` 增 morph/skeleton fragments、MSH 特征位与 Standard skeleton opt-in；`moonbaby/core` render task/shadow caster 增 morph→skin 绑定与顶点流、动态 shadow bounds/version；`moonbaby/picking` 增 deformed projection、姿态快照、detail face normal、thin/skeleton 守卫；`moonbaby/gltf` 增 animation/skin/morph 装配（6 目标 morph、8-bone rig 合成 fixture）与 AssetContainer.animationGroups；`moonbaby/web` 增 manager rAF start/stop。
  - `demo/07-animated-gltf` 四模式（default/blend/property/pick）+ 两张截图；`docs/demos.md` 加 07；`tools/check_demo.sh` 默认跑 01–07；新增 `tools/gen_animation_goldens.mjs`（执行 pinned upstream easing/evaluate）与 `tools/animation_golden_generator_test.mjs`；更新 DIV-176–DIV-185、parity evidence、PORTING/README/skill。
- **S7 已实现（自动验证通过，待人工验收）**（2026-12-30）：非 CSM 阴影 + GPU picking + 核心生命周期（`demo/06-shadows`）。spec：`specs/继续第7阶段.md`；证据：`.agents/implementations/` S7 change record（record_change 生成）。
  - 新纯包 `moonbaby/picking`（1×1 ID/depth/detail targets、24-bit ID shader、catch 精确 primitive detail/barycentric/normal/UV、thin index/range ignore、串行队列、dispose/late-callback 守卫）；`moonbaby/material` 增 receiver PCF/ESM/omni fragment、no-color/ESM caster 与 soft-transparent Bayer dither；`moonbaby/core` 增四类 shadow generator/task（方向 ESM + Gaussian blur、方向/聚光 PCF、点光六面 PCF）、`register_scene_with_shadow_support`、逐 mesh 灯光筛选与 light selection、Mesh 字符串 id / receive_shadows / pickable / lazy CPU geometry / `dispose_mesh_gpu`、生命周期（on_scene_dispose / unregister_scene / rebuild_scene_renderables / remove_mesh(es)_from_task / wait_for_gpu_idle / wait_for_gpu_resource_retirements）；`moonbaby/web` 增 `pick_async` CSS→backing 边界。
  - 差异与清单：更新既有 DIV-022/027/028/030/031/041/042/043/044/047/052/057/058/076/097，新增 DIV-143–DIV-175（共 168 行）；`docs/parity.md` 150 `ported` + 137 `partial`；`docs/demos.md` 加 06；`tools/check_demo.sh` 默认跑 01–06；shadow/picking 黄金生成器与消耗测试接入 CI。
  - 验证：`tools/ci.sh` 全部门（所有库包 100% 分支覆盖，shadow/picking 黄金复现，真 Chrome smoke + 01–06 全模式通过）。注：本机 SwiftShader 无 `primitive-index` feature，detailed picking 的真实 Chrome 路径未能在当前无 GPU 环境触发（mock 详细路径与 real basic/ignore/queue/dispose 已覆盖；实现按 feature 门控，具备设备时启用）。人工验收通过后再写入 `.agents/memory/FINISHED.md`。

## Open questions

_None._
