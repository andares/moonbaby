<!-- markdownlint-disable MD033 MD013 -->

# moonbaby

**把 Babylon Lite 优雅的 WebGPU 使用体验带到 MoonBit。**

moonbaby 是 [Babylon Lite](https://doc.babylonjs.com/lite/) 的 MoonBit 移植版——Babylon Lite 是 Babylon.js 衍生的 WebGPU-first、可 tree-shake 的渲染库。它用 MoonBit 重写了 Lite 的「纯数据 + 工厂函数」API，目标后端为 MoonBit 的 JavaScript 后端与浏览器原生 WebGPU：零 npm 运行时依赖，无 WebGL fallback，没有类实例。

> **非官方社区移植。** 与 Babylon.js 项目无隶属或背书关系。Babylon.js 与 Babylon Lite 的商标归其各自所有者。见 [NOTICE](./NOTICE) 与 [LICENSE](./LICENSE)。
>
> [English README](./README.mbt.md)

## 当前状态

**阶段 S4——PBR 核心、WGSL 组合器与场景构建收口（`demo/03-pbr-sphere`）。** S0–S4 已完成。`andares/moonbaby` 下的包：

- `andares/moonbaby/math` —— 纯 MoonBit 数学（Vec2/Vec3/Vec4/Mat4/Quat/Color3/Color4/Aabb/Ray/Spherical/Polar/Observable*），js + wasm-gc，100% 分支覆盖。
- `andares/moonbaby/gpu` —— 纯 MoonBit WebGPU 形状契约（句柄、描述符、枚举/flags、error scope、limits/features、`GpuBackend` trait、`Surface`）；公开 API 不含 JS/DOM 类型。
- `andares/moonbaby/gpu/js` —— 浏览器 WebGPU 后端（仅 js）：由固定 TypeScript AST 解析 `@webgpu/types` 生成签名 schema、描述符转换器（无符号 32 位字段按无符号值输出）与逐 overload 调用壳，配合手写资源/owner/error scope/Promise 桥。
- `andares/moonbaby/gpu/mock` —— 纯 MoonBit 录制型 mock 后端（有序调用日志、注入返回/失败、已释放句柄追踪），可在 wasm-gc 上测试。
- `andares/moonbaby/mesh` —— 纯几何数据工厂 `create_box_data` / `create_sphere_data` / `create_ground_data` / `create_plane_data` / `create_torus_data`（数值与上游一致，js + wasm-gc）。
- `andares/moonbaby/texture` —— 纯 2D 纹理（`Texture2D`、`create_texture_2d_from_pixels`、`create_texture_2d_from_external_source`、`acquire_texture` / `release_texture`、`clone_texture_2d`、采样器池、GPU mipmap 生成；只用契约 GPU 句柄，js + wasm-gc）。
- `andares/moonbaby/shader` —— 纯 WGSL 着色器组合器：fragment / template 类型、UBO 布局（`compute_ubo_layout`）、`compose_shader`（fragment 拓扑排序、slot 注入、段落替换、去重、binding/BGL/顶点布局输出）、上游 368-byte `SceneUniforms` WGSL/字节与通用黄金语料；只依赖 `gpu`，js + wasm-gc，100% 分支覆盖。
- `andares/moonbaby/material` —— 纯材质属性与 shader 装配：封闭枚举 `Material`（`Standard` / `Pbr`）、`StandardMaterialProps`、`PbrMaterialProps` + `create_pbr_material` + `set_pbr_emissive` / `set_pbr_alpha_cutoff`、guard / family / 显式 dirty+rebuild 辅助、feature 位、上游 Standard 与 PBR WGSL 模板（直接光 GGX、cotangent normal、alpha test/blend、UV 变换）与材质 UBO 写入器。
- `andares/moonbaby/core` —— 纯层的 engine / surface / scene / 跨节点、灯光与相机的 `IParentable` / `IWorldMatrixProvider` 父子层级 / `ArcRotateCamera`（含 `create_default_camera`、`set_camera_limits`）/ 半球光、方向光、点光与聚光（`set_max_lights`）/ `Mesh` 工厂（`create_box` / `create_sphere` / `create_ground` / `create_plane` / `create_torus` / `create_mesh_from_data` 含 UV 上传与零填充 UV 兜底）/ 最小 `FrameGraph`、`Task`、`RenderTask`、`RenderTarget`、`FrameGraphContext` 家族 / 回调式 `register_scene` / `register_frame_graph_context_async`（task preload + 首帧 variant 预编译）/ `render_frame` / `capture_screenshot` / `dispose_scene` / `dispose_engine` / `MoonbabyError` + `decode_error`（全量 1532 条上游错误文案表）。Standard/PBR 管线使用上游组合器输出、368-byte SceneUniforms、每灯 64-byte UBO、显式 material UBO dirty/rebuild 语义、opaque/transparent 稳定排序、纹理引用计数、4x MSAA 与 reverse-Z 深度；S4 仅直接光（IBL 留 S5）。
- `andares/moonbaby/web` —— js-only DOM 边界（`create_engine(canvas, …)`、`start_engine` / `stop_engine`、`resize_engine` / `set_engine_size`、`attach_control` 旋转/平移/滚轮/触控捏合 + 惯性 + `AttachControlOptions`、`create_texture_2d_from_external_image`）。
- `andares/moonkit/js` —— 工具包（`JsValue` 与 `JsPromise` 桥）。

demo：`demo/00-smoke`（清屏与像素回读）、`demo/01-clear`（带光照的球和方块、4x MSAA、轨道相机）、`demo/02-lit-sphere`（带纹理的 Standard 球 + 地面 + 圆环、高光、四种灯光、支持平移/捏合/边界限制的轨道相机）与 **`demo/03-pbr-sphere`**（PBR 金属度/粗糙度材质矩阵、baseColor/ORM/normal/emissive 综合球、Standard 棋盘地面、四种灯光，由 `tools/check_demo.sh` 验证）。接口覆盖：[docs/parity.md](../docs/parity.md) 中 **130 个 `ported` + 82 个 `partial`**（82 个带已登记的上游差异；所有差异见 [docs/divergences.md](../docs/divergences.md)）。其它清单：工具库 [docs/toolkit.md](../docs/toolkit.md)、demo [docs/demos.md](../docs/demos.md)。移植约定：[PORTING.md](./PORTING.md)。

移植按十阶段计划推进，见 [docs/plan-v2.md](../docs/plan-v2.md)（S0–S9）。下一阶段为 S5（IBL / 环境光照；见 `specs/PLAN.md`）。

## 开发

依赖：MoonBit 工具链（`moon`）、Node.js 22+（无头冒烟驱动使用内置 WebSocket 客户端）、Chrome/Chromium。Python 3 仅用于下面可选的 `python3 -m http.server` demo 预览。

```bash
moon check --target js
moon test --target js
moon test --target wasm-gc moonbaby/math moonbaby/gpu moonbaby/gpu/mock moonbaby/mesh moonbaby/shader moonbaby/material moonbaby/texture moonbaby/core   # 纯层
tools/check_pure_layers.sh     # 纯层无 JS/DOM 泄漏门
tools/check_coverage.sh        # 100% 分支覆盖门（全部库包）
node tools/check_webgpu_surface.mjs   # WebGPU 签名级契约完整性门（读 .mbti）
node --test tools/webgpu_generator_test.mjs   # 绑定生成器 / 签名门测试
node --test tools/error_messages_generator_test.mjs && node tools/gen_error_messages.mjs   # 上游错误文案表生成器
node --test tools/shader_golden_generator_test.mjs && node tools/gen_shader_goldens.mjs   # 上游 WGSL/UBO 黄金生成器
tools/smoke_chrome.sh          # 无头 Chrome：demo/00-smoke 清屏 + 像素回读
tools/check_demo.sh            # 无头 Chrome：全部 demo（01-clear、02-lit-sphere、03-pbr-sphere）；可传单个 demo 名只跑一个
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
tools/check_demo.sh                 # 无头 Chrome 检查全部 demo（像素 + CDP 拖拽轨道相机）
tools/check_demo.sh 03-pbr-sphere   # 只跑单个 demo（也可写 01-clear、02-lit-sphere）
```

每个 demo 都是纯 MoonBit + 静态 `index.html`；`tools/check_demo.sh` 用无头 Chrome 验证同一批页面（DOM 状态、中心像素 ≠ 角像素、真实 CDP 拖拽改变帧校验和；`02-lit-sphere` 额外检查中心像素带色彩，证明 diffuse 纹理已被采样；`03-pbr-sphere` 额外检查 smooth/rough 金属采样差与 composite 色彩和亮度）。

发布说明（暂未发布）：

- mooncakes：主库 `andares/moonbaby`，工具库 `andares/moonkit`。
- npm（规划中）：主库 `moonbaby`，工具包 `@andares/moonkit`。

## 许可

[Apache-2.0](./LICENSE)，跟随上游。归属与修改声明见 [NOTICE](./NOTICE)。

---

<p align="center">
  <sub>Built with <a href="https://github.com/earendil-works/pi-coding-agent"><b>pi</b></a> + <a href="https://github.com/andares/pi-toolkits"><b>@andares/pi-toolkits</b></a> — an agent-driven toolkit for pi.</sub><br/>
  <a href="https://www.npmjs.com/package/@andares/pi-toolkits"><img alt="npm" src="https://img.shields.io/npm/v/@andares/pi-toolkits?label=pi-toolkits&logo=npm"></a>
  <a href="https://github.com/andares/pi-toolkits"><img alt="GitHub" src="https://img.shields.io/badge/github-andares%2Fpi--toolkits-181717?logo=github"></a>
</p>
