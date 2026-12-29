# SPEC: S3 几何工厂 + Standard 纹理/高光 + 相机/灯光补漏（demo/02-lit-sphere）

> 状态：已实现并通过验收（2026-12-30；证据见 `.agents/memory/FINISHED.md` 与对应 change record）。S3 是阶段计划里的第四个阶段（S0 骨架 → S1 math + gpu → S2 核心渲染闭环 → **S3 几何工厂 + Standard 材质 + 纹理基础**），依据 `docs/plan-v2.md` §3 与 `specs/PLAN.md` 的「下一步 S3」。S2 已提前完成 S3 的部分内容（box/sphere 工厂、半球/方向漫反射、`create_default_camera`、全量 `decode_error`），本 spec 只列**剩余**工作，不重复实现。

## Context

S2 已收口：`moonbaby/core` 有 engine/scene/camera/light/mesh 实体与最小 frame graph，自写的最小 standard WGSL 实现了半球光 + 方向光漫反射，4x MSAA + reverse-Z depth 闭环在真 Chrome 跑通（`demo/01-clear`）。差异登记机制（`docs/divergences.md` + `AGENTS.md` 硬规则 11 + `tools/parity.mbtx` fail-closed 校验）已就位。

但 S3 的主题「几何工厂 + Standard 材质 + 纹理基础」只完成了前半的一小部分：`create_ground` / `create_plane` / `create_torus` 三个工厂仍是 `deferred:S3+`；Standard 材质连一张纹理都贴不了（`create_mesh_from_data` 收了 `uvs` 参数却直接丢弃，shader 里没有 uv 输入与采样）；`StandardMaterialProps` 只实现了 5 个字段，specular / 纹理 / ambient / uv 变换全缺；相机 limit、point / spot 灯、`attach_control` 的 panning / 触控 / options 也都被标了 `S3`。

S2 自写的最小 shader 是一次性的「能画就行」版本，没有纹理、没有高光、没有材质 dirty / rebuild 机制。S3 要把它长成真正可用的 Standard 材质，同时把 S2 里被标 `S3` 的相机 / 灯光遗留项一并补齐——这是本阶段相对 plan-v2 原表多出来的一块（D1）。

## Goal

在无头 Chrome 里打开 `demo/02-lit-sphere`，能看到一个带 diffuse 纹理与 specular 高光的 Standard 材质球 + 地面（ground），由半球光 / 方向光 / 点光 / 聚光照明，轨道相机支持左键旋转、右键 panning、滚轮缩放与触控捏合，并受 `set_camera_limits` 约束；`docs/parity.md` 中 S3 负责的符号从 `deferred:S3+` 推进到 `ported` / `partial`，所有有意识的偏离逐条登记在 `docs/divergences.md`。

## Scope

### In

`moonbaby/mesh`（扩，纯）：新增 `create_ground_data` / `create_plane_data` / `create_torus_data` 与对应 `GroundData` / `PlaneData` / `TorusData`、`GroundOptions` / `PlaneOptions` / `TorusOptions`，数值与上游 `create-ground.ts` / `create-plane.ts` / `create-torus.ts` 一致；`GroundOptions.uvScale` 乘进生成的 uv。

`moonbaby/core`（扩）：`create_ground` / `create_plane` / `create_torus` 工厂（GPU 上传 + 组装 Mesh，复用 `create_mesh_from_data`）；`create_mesh_from_data` 真正消费 `uvs`（建 uv vertex buffer、vertex layout 加 location(2) uv）。

`moonbaby/material`（扩，纯）：`StandardMaterialProps` 增加 `specular_color` / `specular_power` / `ambient_color` / `diffuse_texture : Texture2D?` / `diffuse_coord_index` / `uv_scale` / `uv_offset` / `alpha_cut_off`；`create_standard_material()` 带上游默认值。

`moonbaby/texture`（新，纯）：`Texture2D`（`texture` / `view` / `sampler` / `width` / `height` / `invert_y?` / uv 变换字段）、`Texture2DOptions` / `PixelsTexture2DOptions`、`create_texture_2d_from_pixels` / `create_texture_2d_from_external_image`、`acquire_texture` / `release_texture`（引用计数）、`clone_texture_2d`（uv 变换变体）。GPU 句柄只用 `@gpu` 契约类型。

`moonbaby/core`（渲染）：standard WGSL 增加 uv 输入、diffuse 纹理采样、Blinn-Phong 高光（方向光 / 点光 / 聚光）、环境光项、alpha 裁剪；纹理 dirty → pipeline rebuild 机制（材质或纹理的 build-time 字段变化时重建对应 pipeline）；`MatUniforms` 扩展 `sc`（specular）等字段。

`moonbaby/core`（灯光）：`Light` enum 增加 `Point` / `Spot` 变体与 `PointLight` / `SpotLight`、`create_point_light` / `create_spot_light`；灯光 UBO 布局扩 range / spot 参数；`set_max_lights`。

`moonbaby/core`（相机）：`ArcRotateCamera` 增加六个 limit 字段；`set_camera_limits`（立即 clamp 当前姿态、清零越界方向的惯性）。

`moonbaby/web`（扩）：`attach_control` 增加右键 panning（`inertial_panning_x/y`）、触控单指旋转 + 双指捏合缩放、`AttachControlOptions`（pointerMappings / shouldHandlePointerDown / isExternalDragActive / isExternalPickPending，keyboard 见 Out）。

`demo/02-lit-sphere`（新）：`moon.mod` + `main` + `index.html`；带纹理的 Standard 球 + ground + 多灯 + 轨道相机 + limits，DOM 契约沿用 `demo/01` 模式。

### Out

PBR 材质（S4）、与上游 standard-template 逐字节一致（S4）、WGSL 片段组合器（S4）、env / IBL / 立方体纹理 / HDR（S5）、KTX2 / DDS / 压缩纹理（S5）、glTF / thin instances（S6）、阴影 / picking（S7）、动画（S8）。

`create_capsule` / `create_cylinder` / `create_disc` / `create_torus_knot` / `create_extrude` / `create_polyhedron` 等其余几何工厂——不在本阶段（plan-v2 S3 只列 sphere/box/ground/torus/plane）。

`load_texture_2d`（URL 加载，需 fetch + 解码）、`create_dynamic_texture` / `create_html_texture` / `create_external_texture` / `create_render_texture_2d` / 纹理数组与 3D 纹理——延后。

`enable_arc_rotate_keyboard_controls` 与 `AttachControlOptions.keyboard`——延后（键盘控制属独立 opt-in 模块，S2/S3 均不需要）。

`create_ground_from_height_map`、`createSurface`（多画布）、`createDevice` 重载、灯光 include/exclude 集合与 `shadowGenerator`、`srgb` swapchain view——延后。

纹理 dirty 机制不做跨场景引用计数式的 GPU 资源退役队列（沿用 S2 `DIV-033` 的显式释放语义，S6 再整理）。

## Decisions

- **D1（崔总，本 spec 问答）**：S3 范围 = plan-v2 的「几何工厂 + Standard 纹理基础」**再并入**被标 `S3` 的相机 / 灯光遗留项——point / spot 灯、`set_camera_limits`、`attach_control` 的 panning / 触控 / `AttachControlOptions`。
- **D2（崔总，本 spec 问答）**：纹理覆盖 `create_texture_2d_from_pixels` + `create_texture_2d_from_external_image`（ImageBitmap / `GPUCopyExternalImageSource`）两条路，含 mip 生成、可选 srgb、采样器（filter / address / invertY）。URL 加载 `load_texture_2d` 不做。
- **D3（崔总，本 spec 问答）**：Standard 材质加 specular 高光 + diffuse 纹理采样，shader 仍自写（沿用 `DIV-020`，S4 才对齐上游 `standard-template`）。
- **D4（崔总，本 spec 问答）**：`demo/02-lit-sphere` = textured sphere + ground + 轨道相机，验收沿用像素读回 + CDP 拖拽 + `tools/check_demo.sh` 模式。
- **D5**：纹理类型放独立纯包 `moonbaby/texture`（只依赖 `@gpu` 契约 + `@math`），不塞进 `core`，避免 `core` 继续膨胀；`material` 依赖 `texture`，`core` 依赖二者。新增纯包进 `tools/check_pure_layers.sh` 与 wasm-gc 门。
- **D6**：纹理与材质的 build-time 字段（`uScale` / `vScale` / `uv_scale` / `invert_y` / 是否贴图）变化触发 pipeline rebuild，与上游「build-time 采样、变化需 rebuild」语义一致；per-frame 的 UBO 字段（颜色、高光强度）只写 UBO 不 rebuild。
- **D7**：纹理生命周期用上游 `acquire_texture` / `release_texture` 引用计数（首个 acquire 置 1，release 归零释放 GPU 资源），`clone_texture_2d` 共享底层 GPU 资源但各自持有 uv 变换；释放语义登记为差异。
- **D8**：点光 / 聚光 UBO 复用现有 `LightEntry` 布局，`vLightData.w` 用上游类型码（方向光 1、半球光 3、点光 0、聚光 2），range / angle / exponent 打包进 `vLightDirection.w` 等空槽；`set_max_lights` 改变 `MAX_LIGHTS`（上游默认 16）。
- **D9**：不新增 `moonkit` 包；mip 生成、字节打包用 `@gpu` 契约与 `moonbitlang/core/buffer`（同 S2 D16）。若实施中确需新工具，先查 core/x/async/moonbitstack 再登记 `docs/toolkit.md`。

## Approach

### 1. 几何工厂补齐（ground / plane / torus）

在 `moonbaby/mesh` 按上游 `create-ground.ts` / `create-plane.ts` / `create-torus.ts` 逐值移植：ground 在 XZ 平面按 `subdivisions` 细分、法线 +Y、`uvScale` 乘 uv；plane 在 XY 平面（可 width/height 或 size）；torus 按 `diameter` / `thickness` / `tessellation` 生成。产出与 box/sphere 同构的 `FixedArray[Double]` positions / normals / uvs + `FixedArray[Int]` indices。

`core` 的 `create_ground` / `create_plane` / `create_torus` 走 `create_mesh_from_data`，AABB 由 `@math.compute_aabb` 计算。数值对照测试用同参数比对上游输出。

### 2. uv 顶点流打通

`create_mesh_from_data` 不再丢弃 `uvs`：有 uv 时建独立 uv vertex buffer（`float32x2` @location(2)），vertex layout 含 position / normal / uv 三个 slot。`DIV-045` 相应更新（`uvs` 不再「接收但不用」），`uvs2` / `tangents` / `colors` 仍省略。

### 3. 纹理基础包

`moonbaby/texture` 定义 `Texture2D`（持有 `@gpu.Texture` / `@gpu.TextureView` / `@gpu.Sampler` 契约句柄 + 尺寸 + `invert_y` + uv 变换字段）。`create_texture_2d_from_pixels` 从 RGBA8 字节建纹理（`queue_write_texture` + 按 `mipMaps` 生成 mip 链 + 采样器）；`create_texture_2d_from_external_image` 在纯层定义契约、JS 边界（`web`）提供 `copy_external_image_to_texture` 的实现注入——纯层不碰 DOM，外部图片来源由调用方传入。

采样器池按 descriptor 缓存复用（`addressModeU/V` / `minFilter` / `magFilter`），`srgb` 选 `rgba8unorm-srgb`。`acquire_texture` / `release_texture` 做引用计数，`clone_texture_2d` 共享底层资源、独立 uv 变换。

### 4. Standard 材质 + 自写 WGSL 扩展

`MatUniforms` 在 `dc` / `ec` 之外加 `sc`（specular rgb + power）等。fragment 增加：diffuse 纹理采样（`textureSample(diffuseTex, diffuseSampler, uv)` 结果乘 `dc.rgb`）、Blinn-Phong 高光（`pow(max(dot(N,H),0), specularPower)` 累加 `vLightSpecular`）、环境光项、`alpha_cut_off` 的 `discard`。点光按距离衰减（range），聚光加锥角 / exponent。`disable_lighting` 变体保持纯 emissive * diffuse。

pipeline 缓存键加入「是否有 diffuse 纹理 / 是否 srgb / uv 变换」等 build-time 维度；这些字段变化时 rebuild，per-frame 字段只写 UBO。

### 5. 相机 limits 与 attach_control 补全

`ArcRotateCamera` 加六个 limit 字段，`set_camera_limits` 立即 clamp 当前姿态并清零越界方向惯性（避免 overshoot-snap）。`web.attach_control` 加右键 panning（写 `inertial_panning_x/y`，target 沿相机右 / 上方向平移）、触控单指旋转 + 双指捏合、`AttachControlOptions` 三个谓词 / 映射。

### 6. demo/02-lit-sphere

canvas + 状态元素；`create_engine` → 场景 → 相机（带 limits）→ 半球光 + 方向光 + 点光 / 聚光 → textured Standard 球 + ground（ground 用 `uv_scale` 平铺纹理）→ `register_scene` → `attach_control`（含 panning / 触控）→ `start_engine`。每帧 `capture_screenshot` 写 DOM。纹理用程序化像素（`create_texture_2d_from_pixels`）避免外部资产依赖，保证无头可复现。

## Data & contracts

### StandardMaterialProps 的 S3 字段

| 字段 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `diffuse_color` | `Color3` | (1,1,1) | 已有 |
| `alpha` | `Double` | 1 | 已有 |
| `emissive_color` | `Color3` | (0,0,0) | 已有 |
| `disable_lighting` | `Bool` | false | 已有 |
| `back_face_culling` | `Bool` | true | 已有 |
| `specular_color` | `Color3` | (1,1,1) | 新增（高光颜色） |
| `specular_power` | `Double` | 64 | 新增（Blinn-Phong 指数） |
| `ambient_color` | `Color3` | (0,0,0) | 新增 |
| `diffuse_texture` | `Texture2D?` | None | 新增（null = 纯色） |
| `diffuse_coord_index` | `Int` | 0 | 新增（S3 只支持 UV1） |
| `uv_scale` | `(Double,Double)` | (1,1) | 新增（build-time，变则 rebuild） |
| `uv_offset` | `(Double,Double)` | (0,0) | 新增 |
| `alpha_cut_off` | `Double` | 0 | 新增（alpha < cutoff 时 discard） |

省略仍留后续：specular / ambient / opacity / lightmap / reflection 纹理、parallax、uv2、stencil、plugins、`roughness`（area light）。

### Texture2D / 选项

| 类型 | 字段 | 说明 |
| --- | --- | --- |
| `Texture2D` | `texture : @gpu.Texture`、`view : @gpu.TextureView`、`sampler : @gpu.Sampler`、`width : Int`、`height : Int`、`invert_y : Bool?`、`u_scale/v_scale/u_offset/v_offset/u_ang : Double?` | GPU 句柄用契约类型；uv 变换为 build-time |
| `Texture2DOptions` | `mip_maps?`、`address_mode_u/v?`、`min_filter?`、`mag_filter?`、`invert_y?`、`srgb?`、`premultiply_alpha?` | 同上游 `Texture2DOptions` |
| `PixelsTexture2DOptions` | `address_mode_u/v?`（默认 clamp-to-edge）、`min_filter?`/`mag_filter?`（默认 nearest）、`srgb?` | 同上游 |

`create_texture_2d_from_pixels(engine, data : Bytes?, width, height, options?) -> Texture2D`（同步，上游同）。`create_texture_2d_from_external_image(engine, source, options?, on_done~, on_error~)`（上游返回 Promise，按 D1 回调模型）。

### Light enum 扩展

| 变体 | 关键字段 | light_type |
| --- | --- | --- |
| `Hemispheric` | 已有 | "hemispheric"（3） |
| `Directional` | 已有 | "directional"（1） |
| `Point` | `position`、`diffuse`、`specular`、`intensity`、`range` | "point"（0） |
| `Spot` | `position`、`direction`、`angle`、`exponent`、`diffuse`、`specular`、`intensity`、`range` | "spot"（2） |

`create_point_light(position : Vec3, intensity? : Double) -> PointLight`；`create_spot_light(position : Vec3, direction : Vec3, angle : Double, exponent : Double, intensity? : Double) -> SpotLight`（参数顺序照上游）。

### demo/02-lit-sphere 的 DOM 契约

| 元素 | 内容 |
| --- | --- |
| `#demo02-status` | `MOONBABY_DEMO02_OK` / `MOONBABY_DEMO02_FAIL <原因>` |
| `#demo02-pixel` | 中心像素 `r,g,b,a` |
| `#demo02-corner` | 左上角像素 |
| `#demo02-hash` | 整帧 FNV-1a 校验和（十六进制） |

`tools/check_demo.sh` 扩展支持 `demo/02`（或新增 `tools/check_demo02.sh`，实施时择一并登记）：等 status OK、中心像素 ≠ 角像素、CDP 拖拽后 hash 变化；纹理球另有「采样点命中纹理颜色」的像素断言（不写死精确色值，避免 unorm 取整差异）。

### 差异登记

S3 预期新增 / 更新的差异（逐条落行，编号顺延 `DIV-077+`）：

| 上游符号 | 差异类型 | 差异内容 |
| --- | --- | --- |
| `createTexture2DFromExternalImage` | 返回语义 + 新增入口 | Promise → 回调；纯层契约 + `web` 注入实现 |
| `Texture2D` | 类型映射 | GPU 句柄用 `@gpu` 契约类型而非 WebGPU 原生对象 |
| `releaseTexture` / `acquireTexture` | 生命周期 | 引用计数释放；`clone_texture_2d` 共享底层资源（与上游一致，登记证据） |
| `createMeshFromData` | 签名 | `uvs` 真正消费；`uvs2`/`tangents`/`colors` 仍省略（更新 DIV-045） |
| `StandardMaterialProps` | 字段子集 | 实现到 specular / diffuse 纹理 / uv 变换 / alpha 裁剪；其余纹理与插件仍省略（更新 DIV-019） |
| `createStandardMaterial` | 调用逻辑 | 自写 WGSL 增加高光 / 纹理 / 环境光，仍非上游 `standard-template`（更新 DIV-020） |
| `Light` / `PointLight` / `SpotLight` | 字段子集 | 省略 include/exclude 集合与 `shadowGenerator`（沿用 DIV-041 思路） |
| `setCameraLimits` | — | 按上游语义实现，登记证据 |
| `attachControl` | 调用逻辑 | 加 panning / 触控 / options；keyboard 仍延后（更新 DIV-072 / DIV-013） |

## Files

| 文件 | 职责 |
| --- | --- |
| `moonbaby/mesh/` | 新增 `ground_data.mbt`、`plane_data.mbt`、`torus_data.mbt`（+ 类型），扩 `types.mbt`、`mesh_test.mbt` |
| `moonbaby/texture/`（新，纯） | `texture.mbt`（`Texture2D` / 选项 / `create_*` / `acquire` / `release` / `clone`）、`mipmap.mbt`、`sampler.mbt`、`texture_test.mbt`、`moon.pkg` |
| `moonbaby/material/` | 扩 `standard.mbt`（新字段）、`material_test.mbt` |
| `moonbaby/core/` | 扩 `mesh.mbt`（uv 顶点流）、`mesh_factories.mbt`（ground/plane/torus）、`light.mbt`（point/spot）、`camera.mbt`（limits）、`uniforms.mbt`（MatUniforms 扩展 + range/spot 打包）、`standard_wgsl.mbt`（uv/纹理/高光/环境光/alpha 裁剪）、`render_task.mbt` / `pipeline` 缓存键（build-time 维度 + rebuild）、对应 `_test.mbt` |
| `moonbaby/web/` | 扩 `controls.mbt`（panning / 触控 / options）、`engine_dom.mbt`（external image 注入）、`web_suite_test.mbt` |
| `demo/02-lit-sphere/`（新） | `moon.mod`、`main/main.mbt`、`main/moon.pkg`、`index.html`、`screenshot.png` |
| `tools/check_demo.sh`（或 `check_demo02.sh`） | 支持 `demo/02` 的像素 + CDP 验收 |
| `docs/divergences.md` | S3 新增 / 更新差异行（DIV-077+） |
| `tools/parity-evidence.txt`、`docs/parity.md` | S3 符号 evidence + 重新生成 |
| `docs/demos.md` | 登记 `demo/02-lit-sphere` |
| `tools/check_pure_layers.sh`、`tools/ci.sh`、`moon.work` | 纳入 `texture` 纯包与 `demo/02` |
| `moonbaby/PORTING.md`、`README.mbt.md`、`README.zh-CN.md`、`skills/moonbaby/SKILL.md` | 同步 S3 状态与映射规则 |
| `specs/PLAN.md`、`.agents/memory/*`、`.agents/implementations/` | 阶段状态、分层、决策、change record |

## Milestones

### M1 纹理基础包 + uv 顶点流

落地 `moonbaby/texture`（`Texture2D` / `create_texture_2d_from_pixels` / `acquire` / `release` / `clone` / 采样器 / mip），`create_mesh_from_data` 消费 `uvs` 建 uv vertex buffer，pipeline 缓存键含纹理维度。接入纯层门与 wasm-gc 门。

验收：`texture` 100% 分支覆盖且 wasm-gc 通过；`gpu/mock` 断言 `write_texture` / 采样器 / mip 调用序列；`create_mesh_from_data` 带 uv 时 vertex layout 含 location(2)；`tools/ci.sh` 绿。

### M2 几何工厂补齐

`create_ground_data` / `create_plane_data` / `create_torus_data` 与 `core` 的 `create_ground` / `create_plane` / `create_torus`，数值与上游同参数一致。

验收：几何数据对照测试逐值一致；`mesh` 100% 分支覆盖；新工厂 wasm-gc 通过；parity 中 ground/plane/torus 行推进。

### M3 Standard 材质高光 + 纹理 + 环境光

`StandardMaterialProps` 新字段、`MatUniforms` 扩展、standard WGSL 加 diffuse 采样 + Blinn-Phong 高光 + 环境光 + alpha 裁剪 + 点光 / 聚光；材质 / 纹理 dirty → rebuild。

验收：`gpu/mock` 差分断言新 UBO 字段与纹理 bind、rebuild 触发；`core` / `material` 100% 分支覆盖；像素级 mock 断言采样与高光分支。

### M4 相机 limits + attach_control 补全 + demo/02

`ArcRotateCamera` limits + `set_camera_limits`；`attach_control` 加 panning / 触控 / options；`demo/02-lit-sphere` 与验收脚本。

验收：`demo/02` 无头 Chrome 通过（status OK、中心 ≠ 角、拖拽 hash 变、纹理采样断言）；`demo/01` 与 `demo/00-smoke` 仍绿；`web` fake-DOM 100% 覆盖；人工浏览器里确认纹理球 + 高光 + 地面平铺 + 多灯 + panning / 触控 / limits 生效。

### M5 收口

三张清单、`PORTING.md`、README 英中、skill、`specs/PLAN.md`、`.agents/memory/*`、change record、本地 commit（不 push）。

验收：干净检出 `tools/ci.sh` 全绿；`docs/divergences.md` 与实现逐条对齐（无未登记偏离、无登记未实现）；`docs/parity.md` 的 S3 行与 DIV 链接正确；S3 才标完成并写 `FINISHED.md`。

## Verification

```bash
tools/ci.sh                                   # 全部门

tools/check_pure_layers.sh                    # 纯层无 JS/DOM 泄漏（含 texture）
moon test --target wasm-gc --deny-warn moonbaby/math moonbaby/gpu moonbaby/gpu/mock moonbaby/mesh moonbaby/material moonbaby/core moonbaby/texture

tools/check_coverage.sh                       # 全部库包 100% 分支

tools/fetch_upstream.sh && moon run --target native tools/parity.mbtx
git diff --exit-code -- docs/parity.md

tools/build_demo_site.sh && tools/check_demo.sh   # demo/01 仍绿
# demo/02 验收（像素 + 纹理采样 + CDP 拖拽）
tools/smoke_chrome.sh
```

人工验收逐项确认：

- `demo/02-lit-sphere` 在浏览器里画出带纹理与高光的球、平铺纹理的地面，多灯（半球 / 方向 / 点 / 聚光）可见，panning / 触控 / limits 生效，边缘有 MSAA。
- `docs/divergences.md` 覆盖 S3 全部有意识偏离，parity 的 `partial` 行能点回 DIV 编号。
- `moonbaby/texture` / `material` / `core` 的 `.mbti` 无 JS / DOM / Promise 类型；`web` 仍是唯一新增 js-only 包。
- 未用批量 `#coverage.skip` 换覆盖率，未放宽任何既有门。
- `demo/00-smoke` / `demo/01-clear` 的 DOM 契约与验收脚本未被破坏。

## Risks

- **S3 范围比 plan-v2 原表大（并入相机 / 灯光补漏）。** 工作量上升，可能挤压纹理与 shader 的完成度。缓解：M1–M3（纹理 / 工厂 / 材质）是主线，M4 的 limits / attach_control 相对独立可后做；若紧张，limits 与触控可再切分，但需崔总确认，不擅自缩。
- **自写 shader 与上游 standard-template 的差距在加高光 / 纹理后更难维持。** 光照公式、衰减、高光模型的细节容易与上游不一致，S4 逐字节对齐成本升高。缓解：公式照上游 `standardLightingFunction` 与 `set-std-*` 系列逐行核对，登记 `DIV-020` 时写清「自写、S4 对齐」；关键分支加 mock 像素断言。
- **外部图片纹理（`copy_external_image_to_texture`）跨纯层 / JS 边界的注入。** 纯层不能碰 DOM，但 `GPUCopyExternalImageSource` 是浏览器对象，若边界划分不清会破坏硬规则 10。缓解：纯层只定义契约与参数，`web` 提供实现并注入（同 `create_engine` 模式）；无头 demo 主用 `create_texture_2d_from_pixels`，external image 路径单独用 fake image 在 `web` 测试。
- **点光 / 聚光的 UBO 打包与衰减 / 锥角计算。** range / angle / exponent 的槽位与衰减公式容易出错且 mock 难覆盖真实光照。缓解：UBO 布局照上游 `lights-ubo.ts`，demo 用点光 / 聚光各一盏做像素验证，必要时截真实帧核对。

## Open questions

已按崔总 v1 批注定案，无遗留问题：

1. `tools/check_demo.sh` 扩展为支持多 demo（`tools/check_demo.sh [01-clear|02-lit-sphere]`，默认全部），demo 用法写进 README（英中）。
2. `AttachControlOptions.keyboard` 与 `enable_arc_rotate_keyboard_controls` 延后到 S4+（见 `docs/divergences.md` DIV-013/014）。
