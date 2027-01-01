<!-- markdownlint-disable MD033 MD013 -->

# moonbaby

**把 Babylon Lite 优雅的 WebGPU 使用体验带到 MoonBit。**

moonbaby 是 [Babylon Lite](https://doc.babylonjs.com/lite/) 的 MoonBit 移植版——Babylon Lite 是 Babylon.js 衍生的 WebGPU-first、可 tree-shake 的渲染库。它用 MoonBit 重写了 Lite 的「纯数据 + 工厂函数」API，目标后端为 MoonBit 的 JavaScript 后端与浏览器原生 WebGPU：零 npm 运行时依赖，无 WebGL fallback，没有类实例。

> **非官方社区移植。** 与 Babylon.js 项目无隶属或背书关系。Babylon.js 与 Babylon Lite 的商标归其各自所有者。见 [NOTICE](./NOTICE) 与 [LICENSE](./LICENSE)。
>
> [English README](./README.mbt.md)

## 当前状态

**阶段 S9——发布形态：JS/TS `mount` facade + npm 包配置 + `<moonbaby-scene>` Web Component（`demo/08-embed`）。** S0–S8 已完成验收；S9 自动门全绿（待人工验收）。本轮只做发布前准备，**尚未发布任何包/skill/npm 产物**（见 [docs/release.md](../docs/release.md)）。`andares/moonbaby` 下的包：

- `andares/moonbaby/math` —— 纯 MoonBit 数学（Vec2/Vec3/Vec4/Mat4/Quat/Color3/Color4/Aabb/Ray/Spherical/Polar/Observable*），js + wasm-gc，100% 分支覆盖。
- `andares/moonbaby/gpu` —— 纯 MoonBit WebGPU 形状契约（句柄、描述符、枚举/flags、error scope、limits/features、`GpuBackend` trait、`Surface`）；公开 API 不含 JS/DOM 类型。
- `andares/moonbaby/gpu/js` —— 浏览器 WebGPU 后端（仅 js）：由固定 TypeScript AST 解析 `@webgpu/types` 生成签名 schema、描述符转换器（无符号 32 位字段按无符号值输出）与逐 overload 调用壳，配合手写资源/owner/error scope/Promise 桥。
- `andares/moonbaby/gpu/mock` —— 纯 MoonBit 录制型 mock 后端（有序调用日志、注入返回/失败、已释放句柄追踪），可在 wasm-gc 上测试。
- `andares/moonbaby/mesh` —— 纯几何数据工厂 `create_box_data` / `create_sphere_data` / `create_ground_data` / `create_plane_data` / `create_torus_data`（数值与上游一致，js + wasm-gc）。
- `andares/moonbaby/texture` —— 纯纹理：`Texture2D`、`CubeTexture`（契约句柄 + 元数据 struct）、`EnvironmentTextures`（镜面 cube、BRDF LUT、27-float 多项式 + 36-float pre-scaled SH）、`prefilter_cube_texture` / `dispose_prefiltered_cube_texture`（GGX 预过滤、mip0 精确 copy）、逐面 `generate_mipmaps(..., face?)`、`parse_ktx1` / `upload_ktx1`、`upload_ktx2_decoded` / `device_ktx2_caps` / `srgb_format`、双线性/三线性采样器池与引用计数（只用契约 GPU 句柄，js + wasm-gc，100% 分支覆盖）。
- `andares/moonbaby/environment` —— 纯环境解析与 GPU 管线（无 DOM/Promise/JS）：RGBE `.hdr` flat + RLE 解析（`parse_rgbe`）、irradiance SH 积分与 `polynomial_to_pre_scaled_harmonics`、`.env` manifest/二进制解析（`parse_env_file`）、equirect→cube compute、GGX 预过滤、256×256 BRDF split-sum LUT、RGBD cube/BRDF compute 解码与 `load_hdr_environment_from_bytes`（js + wasm-gc，100% 分支覆盖）。
- `andares/moonbaby/shader` —— 纯 WGSL 着色器组合器：fragment / template 类型、UBO 布局（`compute_ubo_layout`）、`compose_shader`（fragment 拓扑排序、slot 注入、段落替换、去重、binding/BGL/顶点布局输出）、上游 368-byte `SceneUniforms` WGSL/字节与通用黄金语料；只依赖 `gpu`，js + wasm-gc，100% 分支覆盖。
- `andares/moonbaby/material` —— 纯材质属性与 shader 装配：封闭枚举 `Material`（`Standard` / `Pbr`）、`StandardMaterialProps`、`PbrMaterialProps` + `create_pbr_material` + `set_pbr_emissive` / `set_pbr_alpha_cutoff`、guard / family / 显式 dirty+rebuild 辅助、feature 位、上游 Standard 与 PBR WGSL 模板（直接光 GGX、cotangent normal、alpha test/blend、UV 变换）与材质 UBO 写入器。
- `andares/moonbaby/picking` —— 纯 GPU picking（js + wasm-gc）：`create_gpu_picker`、`enable_detailed_picking`（仅在 `primitive-index` feature 存在时启用 detailed）、`pick_async_pixels`、`dispose_picker`、`PickingInfo` / `PickOptions` / `PickIgnore` / `ThinInstanceRange`、`get_picked_normal` / `get_picked_uv`；1×1 rgba8unorm + r32float + depth24plus（detailed 增加 rgba32uint）target、24-bit ID shader、精确 triangle barycentric/normal/UV、thin index/range GPU discard、逐 picker 串行队列、lazy interleaved CPU de-stride、dispose/晚到回调保护。
- `andares/moonbaby/core` —— 纯层的 engine / surface / scene / 跨节点、灯光与相机的 `IParentable` / `IWorldMatrixProvider` 父子层级 / `ArcRotateCamera`（含 `create_default_camera`、`set_camera_limits`）/ 半球光、方向光、点光与聚光（`set_max_lights`）/ `Mesh` 工厂（`create_box` / `create_sphere` / `create_ground` / `create_plane` / `create_torus` / `create_mesh_from_data` 含 UV 上传与零填充 UV 兜底）/ `AssetContainer`、`SceneEntity::Container`、`get_container_meshes`、共享几何引用计数与 submit-fence GPU 退役、完整非 culling thin instances（`set_thin_instances`、matrix/color/count/draw-count/world-bounds API）、raw-matrix node / 最小 `FrameGraph`、`Task`、`RenderTask`、`RenderTarget`、`FrameGraphContext` 家族 / 回调式 `register_scene` / `register_frame_graph_context_async`（task preload + 首帧 variant 预编译）/ `render_frame` / `capture_screenshot` / `dispose_scene` / `dispose_engine` / `MoonbabyError` + `decode_error`（全量 1532 条上游错误文案表）。Standard/PBR 管线使用上游组合器输出、368-byte SceneUniforms、每灯 64-byte UBO、显式 material UBO dirty/rebuild 语义、opaque/transparent 稳定排序、纹理引用计数、4x MSAA 与 reverse-Z 深度；S5 新增 IBL（`PBR_HAS_ENV`）与默认 Standard 指数 tone mapping（`PBR_HAS_TONEMAP`）scene feature、环境/image-processing 368-byte SceneUniforms 切片、`install_scene_environment`、`set_scene_image_processing`、`set_environment_*` 四个旋转/blur 入口、`set_environment_primary_color`、order-0 solid/HDR/Standard 背景天空盒与上游 `OPTIONAL_DEVICE_FEATURES` 可选特性交集请求；S6 新增 tangent-space/flat-normal/UV2/vertex-color/unlit/specular-AA/thin-instance PBR shader 特性与 UBO 写入；S7 新增非 CSM 阴影（方向光 ESM + Gaussian blur、方向光/聚光 PCF、点光六面 omni PCF、`register_scene_with_shadow_support`、caster 集、readiness/enabled）、逐 mesh 灯光筛选/选择（四类 LightBase include/exclude，对象与字符串 ID 优先级）、Mesh 字符串 `id` + `receive_shadows`/`pickable` + lazy CPU geometry + `dispose_mesh_gpu`，以及生命周期 API（`on_scene_dispose`、`unregister_scene`、`rebuild_scene_renderables`、`remove_mesh(es)_from_task`、`wait_for_gpu_idle`、`wait_for_gpu_resource_retirements`）。S8 新增纯层动画核心（求值/缓动、group/manager/task、强类型属性 target 与混合 mixer、mask、fade、曲线编辑、frame interpolation、glTF TRS/skin/morph controller）、skeleton/morph GPU 运行时与 Standard/PBR 形变 shader、形变阴影与拾取，以及 `demo/07-animated-gltf`。
- `andares/moonbaby/web` —— js-only DOM 边界（`create_engine(canvas, …)`、`start_engine` / `stop_engine`、`resize_engine` / `set_engine_size`、`attach_control` 旋转/平移/滚轮/触控捏合 + 惯性 + `AttachControlOptions`、`create_texture_2d_from_external_image`），以及 URL loader 与 decoder 边界：`load_texture_2d`（URL+options 缓存）、`load_ktx_texture_2d`（KTX1 + PNG fallback）、`load_ktx2_texture_2d` 与 `set_ktx2_decoder_url`（自托管主线程 KTX2 decoder，实例缓存与失败重试）、`load_cube_texture`（共享六面缓存）、`load_hdr_environment` / `load_environment`（join-owned face/BRDF 解码与上游 image-processing 副作用）、`load_skybox`，以及 `load_gltf`（`GltfSource::Url`/`Bytes`/`Blob` 回调、外部 buffer/图片、KTX2 纹理、Canvas2D ORM 合成、未知扩展警告），以及 S7 `pick_async`（CSS 坐标换算为 backing 像素后委托纯 `picking.pick_async_pixels`）。
- `andares/moonbaby/facade` —— js-only JS/TS 边界：`FacadePlatform` trait（`WebPlatform` 委托 `@web`，测试注入 stub + `@gpu/mock`）、带 `FacadeError` 校验的 JS 选项解析、`mount(canvas, options) -> Promise<App>`（唯一 `#export_name`；`mount_with_platform` 为同入口的可注入版本），覆盖 model / environment（`.hdr` / `.env`）/ camera / shadows（方向 PCF）/ background / primitives（sphere、box、ground、plane、torus，PBR 或 Standard 材质）/ animation（按 clip 名 play/pause/stop/seek）/ toneMapping / onPick；失败时先逆序释放半建成资源再 reject `{ code, message }`；app 方法 `setCamera`、`resize`、`playAnimation`、`pauseAnimation`、`stopAnimation`、`seekAnimation`、`capture` 与幂等 `dispose`；`npm/` 提供手写 `moonbaby.d.ts`、`element.js`（`<moonbaby-scene>`）、`element.d.ts`、`README.md` 与 tsc 类型测试。
- `andares/moonbaby/gltf` —— 纯层 glTF 2.0/GLB 加载器（js + wasm-gc）：容器/JSON 解析、多 buffer/data-URI 解析、accessor 提取（sparse/interleaved/stride/normalized）、primitive 几何、层级世界矩阵（RH→LH root）、PBR 材质/采样器/通道装配与常用扩展（KHR_texture_transform、EXT_texture_webp、KHR_texture_basisu、KHR_materials_emissive_strength/unlit、KHR_lights_punctual、KHR_node_visibility、EXT_mesh_gpu_instancing）与 `build_gltf_asset`。
- `andares/moonkit/js` —— 工具包（`JsValue` 与 `JsPromise` 桥）。

demo：`demo/00-smoke`（清屏与像素回读）、`demo/01-clear`（光照球和方块）、`demo/02-lit-sphere`（纹理 Standard 场景与四种灯光）、`demo/03-pbr-sphere`（PBR 材质矩阵 + 综合球）、`demo/04-environment`（CC0 `studio_small_09` HDR IBL + HDR 天空盒、`.env` + solid 背景、Standard 六面天空盒 + cube 反射、KTX1/KTX2 自测，全部离线使用自托管 decoder 资产）、`demo/05-gltf-viewer`（BoomBox GLB PBR 查看器 + `?mode=instancing` EXT/手动 thin instances 控制），**`demo/06-shadows`**（默认方向光 ESM + `?mode=pcf|spot|point|pick`：软透明 caster、caster override、GPU picking 与生命周期），**`demo/07-animated-gltf`**（默认动画 + 骨架/形变阴影 + 固定 seek；`?mode=blend|property|pick|std-skel` 展示权重/additive/mask 混合、属性/曲线/frame interpolation、group-3 形变 GPU 拾取与 Standard skeleton 晚启用回归），以及 **`demo/08-embed`**（静态页加载构建好的 npm 包：`mount()` 场景含 model/HDR/阴影/primitives/动画/picking，另有 `<moonbaby-scene>` 元素）。接口覆盖：[docs/parity.md](../docs/parity.md) 中 **205 个 `ported` + 153 个 `partial`**（已登记差异见 [docs/divergences.md](../docs/divergences.md)，共 184 行；其余 1904 个上游符号在 `tools/parity-scope.txt` 中按 0.1.0 收口分为 750 `core-subset-gap` + 294 `adjacent-not-started` + 860 `out-of-scope`）。其它清单：工具库 [docs/toolkit.md](../docs/toolkit.md)、demo [docs/demos.md](../docs/demos.md)。移植约定：[PORTING.md](./PORTING.md)。

移植按十阶段计划推进，见 [docs/plan-v2.md](../docs/plan-v2.md)（S0–S9）。S9 发布准备已实现，实际发版按 `docs/release.md` 执行（见 `specs/PLAN.md`）。

## 开发

依赖：MoonBit 工具链（`moon`）、Node.js 22+（无头冒烟驱动使用内置 WebSocket 客户端）、Chrome/Chromium。Python 3 仅用于下面可选的 `python3 -m http.server` demo 预览。

```bash
moon check --target js
moon test --target js
moon test --target wasm-gc moonbaby/math moonbaby/gpu moonbaby/gpu/mock moonbaby/mesh moonbaby/shader moonbaby/material moonbaby/texture moonbaby/core moonbaby/environment moonbaby/gltf   # 纯层
tools/check_pure_layers.sh     # 纯层无 JS/DOM 泄漏门
tools/check_coverage.sh        # 100% 分支覆盖门（全部库包）
node tools/check_webgpu_surface.mjs   # WebGPU 签名级契约完整性门（读 .mbti）
node --test tools/webgpu_generator_test.mjs   # 绑定生成器 / 签名门测试
node --test tools/error_messages_generator_test.mjs && node tools/gen_error_messages.mjs   # 上游错误文案表生成器
node --test tools/shader_golden_generator_test.mjs && node tools/gen_shader_goldens.mjs   # 上游 WGSL/UBO 黄金生成器
node tools/gen_environment_fixtures.mjs && node --test tools/environment_golden_generator_test.mjs && node tools/gen_environment_goldens.mjs   # S5 环境/KTX fixture 与上游黄金
node tools/gen_gltf_fixtures.mjs && node --test tools/gltf_golden_generator_test.mjs && node tools/gen_gltf_goldens.mjs   # S6 glTF fixture 与上游黄金
node --test tools/shadow_golden_generator_test.mjs && node tools/gen_shadow_goldens.mjs   # S7 阴影黄金（config/UBO/矩阵/WGSL）
node --test tools/picking_golden_generator_test.mjs && node tools/gen_picking_goldens.mjs   # S7 picking 黄金（VP/shader/detail/helpers）
node --test tools/animation_golden_generator_test.mjs && node tools/gen_animation_goldens.mjs   # S8 动画黄金（easing/求值）
tools/check_demo_assets.sh   # 离线 sha256 校验随仓 CC0 HDR 与自托管 KTX2 decoder 资产
tools/smoke_chrome.sh          # 无头 Chrome：demo/00-smoke 清屏 + 像素回读
tools/check_demo.sh            # 无头 Chrome：全部 demo（01–08 及各 demo 模式）；可传单个 demo 名只跑一个
tools/ci.sh                    # 全部门：fmt、check、test、纯层、wasm-gc、coverage、parity、生成物、smoke、check_demo
```

demo 用法：

```bash
tools/build_demo_site.sh            # 把每个 demo/ 构建成 _site/<name>/main.js + index.html
python3 -m http.server -d _site 8080
# 然后用支持 WebGPU 的 Chrome/Chromium 打开：
#   http://localhost:8080/01-clear/        S2：光照球 + 方块，拖拽旋转 / 滚轮缩放
#   http://localhost:8080/02-lit-sphere/   S3：带纹理的球 + 地面 + 圆环，拖拽旋转 / 右键平移 / 滚轮或双指缩放
#   http://localhost:8080/03-pbr-sphere/   S4：PBR 金属度/粗糙度矩阵 + 综合球 + Standard 地面，拖拽旋转
#   http://localhost:8080/04-environment/  S5：CC0 HDR IBL 球 + HDR 天空盒，旋转/blur 滑条（也可加 ?mode=env、?mode=standard、?mode=ktx、?mode=lighting）
#   http://localhost:8080/05-gltf-viewer/  S6：BoomBox GLB PBR 查看器；?mode=instancing 为 EXT + 手动 thin instances
#   http://localhost:8080/06-shadows/      S7：ESM/PCF/聚光/点光阴影、软透明 caster、GPU picking；?mode=pcf|spot|point|pick
tools/check_demo.sh                 # 无头 Chrome 检查 01–08 全模式（像素、GPU/decoder/动画断言、仅本地网络、CDP 交互）
tools/check_demo.sh 04-environment  # 只跑 demo 04（全部 5 个模式）
tools/check_demo.sh 05-gltf-viewer  # 只跑 demo 05（默认 + instancing 模式）
tools/check_demo.sh 08-embed        # 只跑 demo 08（npm mount + <moonbaby-scene> + onPick + dispose）
```

每个 demo 都是纯 MoonBit + 静态 `index.html`；`tools/check_demo.sh` 用无头 Chrome 验证同一批页面（DOM 状态、中心像素 ≠ 角像素、真实 CDP 拖拽改变帧校验和；`02-lit-sphere` 额外检查中心像素带色彩，证明 diffuse 纹理已被采样；`03-pbr-sphere` 额外检查 smooth/rough 金属采样差与 composite 色彩和亮度）。

环境与 KTX 用法要点：

- `load_hdr_environment` / `load_environment` 必须在 `register_scene` **之前**调用（先加好 mesh），让 deferred 天空盒构建器读到 mesh bounds 与注册前的 image-processing 调整。`set_environment_rotation` / `set_environment_skybox_rotation` / `set_environment_blur` 在天空盒构建前各先调一次以安装天空盒 shader patch 路径；之后 lighting rotation 与 blur 更新经 scene UBO 动态生效。
- KTX2 解码默认在首次调用时从上游固定 CDN URL 惰性加载真实 decoder。自托管时在首次 KTX2 前调用 `set_ktx2_decoder_url(script_url, wasm_urls=...)`，把 `MSCTranscoder.JSModuleURL`/`WasmModuleURL`、全部 `LiteTranscoder_UASTC_*` 的 `WasmModuleURL` 和 `ZSTDDecoder.WasmModuleURL` 都指向本地文件（示例见 `demo/04-environment/main/main.mbt` 的 `local_ktx2_urls()` 与 `demo/assets/ktx2-decoder/`）。

发布说明（工具已就位，尚未发布；完整流程见 `docs/release.md`）：

- 一条命令：`pnpm release <patch|minor>`（`--dry-run` / `--prepare-only` / `--manual` / `--resume` 等见 `docs/release.md`）—— 改版本号、重写工作区 pin、归档 `CHANGELOG.dev.md`、跑全量门禁、本地 commit + tag、确认后再外发。
- mooncakes：主库 `andares/moonbaby`，工具库 `andares/moonkit`。moonkit 仅在上次 `moonkit-v<x.y.z>` tag 之后有变更时才按同档位提升并发布，且总是先发 moonkit 再发 moonbaby（registry 会校验精确 pin）。
- npm：JS/TS 入口以 `moonbaby` 发布（`tools/build_npm_package.sh` 产出；`@andares/moonkit` 不发 npm——facade 产物已含 `moonkit/js`）。推 `v<x.y.z>` tag 触发 `.github/workflows/publish.yml`，经 OIDC 可信发布只做 `npm stage publish`，需维护者 2FA 批准后才公开；首版用 `--manual` 本机 2FA 直发（同时建库）。
- skill：`skills/moonbaby`（`tools/check_skill_package.sh` 校验）用独立的 `pnpm release-skill` 发布；`scripts/install-skills.sh` 连同配套 `babylite` skill 一起安装。

## 许可

[Apache-2.0](./LICENSE)，跟随上游。归属与修改声明见 [NOTICE](./NOTICE)。

---

<p align="center">
  <sub>Built with <a href="https://github.com/earendil-works/pi-coding-agent"><b>pi</b></a> + <a href="https://github.com/andares/pi-toolkits"><b>@andares/pi-toolkits</b></a> — an agent-driven toolkit for pi.</sub><br/>
  <a href="https://www.npmjs.com/package/@andares/pi-toolkits"><img alt="npm" src="https://img.shields.io/npm/v/@andares/pi-toolkits?label=pi-toolkits&logo=npm"></a>
  <a href="https://github.com/andares/pi-toolkits"><img alt="GitHub" src="https://img.shields.io/badge/github-andares%2Fpi--toolkits-181717?logo=github"></a>
</p>
