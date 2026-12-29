# SPEC: S4 PBR 核心 + WGSL 组合器 + 场景构建收口（demo/03-pbr-sphere）

> 状态：实现完成、自动验证通过，待人工验收（2026-12-30）。S4 是阶段计划里的第五个阶段（S0 骨架 → S1 math + gpu → S2 核心渲染闭环 → S3 几何/纹理/Standard → **S4 PBR + composer**）。基线固定为 `@babylonjs/lite@1.48.0`，上游源码仍以 `../Babylon-Lite` 的当前 pinned 检出为准。

## Context

S3 已交付几何工厂、纹理基础、四种灯、相机 limits 与 Standard 纹理/高光，`demo/01-clear` 和 `demo/02-lit-sphere` 均在真 Chrome 跑通。灯光 UBO、mesh light indices、动态 `max_lights`、UV 顶点流和纹理生命周期可以直接复用，不需要在 S4 另造一套。

当前 Standard 渲染仍是一套自写 WGSL：`moonbaby/core/standard_wgsl.mbt` 固定使用一份 group-1 布局、一个同时含 vertex/fragment 的 shader module 和每帧材质签名轮询。它与上游 `standard-template + composeShader` 的字符串、UBO、绑定顺序及 dirty/rebuild 调用逻辑不同，相关差异集中在 DIV-020、DIV-034、DIV-035。

上游 PBR 不是一个 `PbrMaterialProps` 加几行 GGX 就能完整接入：其基础模板始终绑定 baseColor/ORM，法线贴图在没有 tangent 时走 cotangent frame，自发光颜色和 alpha cutoff 通过 fragment 扩展注入；通用 composer 还负责拓扑排序、slot 注入、vertex layouts、bind-group layouts 与 UBO offset 计算。S4 必须把这些基础真实落地，而不是在现有 Standard shader 旁平行手写一条“看着像 PBR”的固定管线。

差异表还把 `registerFrameGraphContextAsync`（DIV-010）和 `registerScene` 的 buildScene、renderable 排序、材质分组及预编译（DIV-035）明确标为 S4。崔总已确认两项都在本阶段收口，因此 S4 同时完成场景构建主干，让 Standard 和 PBR 共用一条可验证的注册、重建和渲染路径。

## Goal

使用纯 MoonBit 的通用 WGSL composer 生成 Standard 与直接光 PBR 的 vertex/fragment shader、UBO 布局和绑定布局；本阶段支持的 WGSL 变体与 pinned 上游逐字节一致，布局描述符和 UBO offsets 结构一致。Standard 不再使用 S3 的自写 shader，PBR 支持 baseColor、metallic/roughness、cotangent normal、emissive、alpha 与四种灯的直接光 GGX。

`register_scene` 完成当前实体/材质范围内的构建、稳定排序、材质分组、task preload 与管线预编译；Standard/PBR 都采用上游显式 `mark_material_ubo_dirty` / `rebuild_material` 语义。`demo/03-pbr-sphere` 在浏览器中展示 metallic/roughness 材质矩阵和综合纹理球，并由无头 Chrome 的像素与交互检查验收。

## Scope

### In

新增纯包 `moonbaby/shader`：移植上游通用 `ShaderFragment` / `ShaderTemplate` / `ComposedShader` 数据模型、确定性拓扑排序、vertex/fragment slot 注入、attribute/varying 去重、binding 编号、vertex buffer layouts、mesh/material UBO layout 计算、mesh/shadow BGL descriptor 输出及 fragment cache key。composer 保持纯函数，不持有 GPU device，不包含材质 WGSL 常量。

扩展 `moonbaby/material`：`Material` 增加 `Pbr`；新增 `PbrMaterialProps`、`create_pbr_material`、PBR feature bits、基础 PBR template/composer、GGX BRDF、单灯/多灯直接光 WGSL、cotangent normal、emissive-color 和 alpha-test fragments。迁移 Standard 上游 template/composer 及本阶段已有的 diffuse、UV scale/offset、per-texture UV transform、unlit 和 alpha 路径。

扩展材质公开入口：`set_pbr_emissive` / `get_pbr_emissive_color`、`set_pbr_alpha_cutoff` / `get_pbr_alpha_cutoff`、`is_pbr_material` / `is_standard_material` / `get_material_family`、`mark_material_ubo_dirty`、`enable_material_uv_transform` / `has_material_uv_transform`、`enable_standard_uv_offset`，以及 `core.rebuild_material` 和 `RebuildMaterialOptions` 的当前可用子集。

重构 `moonbaby/core` 渲染主干：内部 renderable/material-group 模型；按 composed variant 创建 group-1 BGL、独立 vertex/fragment shader modules、pipeline 和 bind group；缓存键覆盖材质/mesh/scene features、灯光路径、`max_lights`、UV transform、target format/sample count 和透明/culling 状态。group 0 继续复用现有 scene/lights UBO 与四种灯 writer。

把 SceneUniforms 扩展为上游完整 368-byte WGSL/UBO 形状，写入 viewProjection、view、eye 与默认 image-processing 值；环境、SH、fog、clip plane 槽位只保留上游默认数据，不在 S4 开放对应场景功能。PBR 使用上游默认 exposure/gamma/contrast 输出路径。

`create_mesh_from_data` 对齐上游 UV 兜底：未提供 UV 时也创建逐顶点零填充的 `float32x2` buffer，并保留“是否真有 UV 数据”的内部信息；Standard/PBR 按上游模板决定何时绑定它。公开签名仍不增加 `uvs2` / `tangents` / `colors`。

Standard/PBR 统一显式更新语义：标量/向量变化只有 `mark_material_ubo_dirty` 后才重传；texture、sampler、feature、UV transform、culling 等 build-time 变化只有 `rebuild_material` 后才重建。初建、显式 rebuild、材质替换、场景/任务 dispose 都正确释放旧 bind groups/UBOs/pipelines 并维护纹理引用计数。

完成 `register_scene` 当前支持范围内的 buildScene：初建使用每个 mesh 的最终材质、Standard/PBR 分组、每 mesh 恰一个 renderable、opaque/transparent 稳定排序、任务 preload、frame graph build 和注册。默认任务仍在 `create_scene_context` 自动创建并尊重 `default_render_task=false`；管线在首帧执行前按 render-target signature 预编译。

新增 `register_frame_graph_context_async`，为 `Task` 增加默认同步完成的纯 MoonBit preload 回调契约；异步注册等待全部 preload，失败不注册，等待期间 disposed 则不 build/register。同步 `register_frame_graph_context` 保留上游现有的无 preload 行为。

新增 `demo/03-pbr-sphere`：五个左右的 metallic/roughness 直接光 PBR 球组成可见材质矩阵，一个同时使用 baseColor/ORM/normal/emissive 的综合 PBR 球，一个 Standard 地面用于证明两种材质共存；四种灯、轨道相机和程序化像素纹理均可复现，无外部模型或图片资产。

新增上游黄金生成器与 CI 门：Node 直接 import `.repos/@babylonjs/lite` 内部 composer/template 模块生成 MoonBit 数据文件；MoonBit 测试调用自己的 composer，对 vertex WGSL、fragment WGSL 做无归一化的逐字节比较，并对 BGL/vertex-buffer descriptors、UBO offsets/sizes 做结构比较。

### Out

S4 不做任何真实或近似的 IBL：不移植 environment cubemap、SH irradiance、BRDF LUT、skybox、local environment probes、HDR/.env loader，也不添加非上游的常量环境反射项。`environmentIntensity` 仅按上游基础材质字段和 UBO 默认值保留，实际环境贡献留 S5。

不开放场景 image-processing/tone-mapping 配置、fog、clip plane 或后处理；本阶段只使用上游默认 image-processing 数据及禁用 tone mapping 的 PBR 输出路径。`ImageProcessingConfig`、`setSceneImageProcessing`、内置 ACES/Neutral tone mapping 不在本阶段。

PBR 高级功能全部排除：specular-glossiness、独立 occlusion/UV2、bent normal、lightmap、reflectance extensions、specular AA、gamma albedo、clearcoat、sheen、iridescence、anisotropy、subsurface/scattering/translucency、transmission/refraction、unlit/skybox/shadow-only、parallax、plugins、stencil 和 material views。

不做 ShaderMaterial、NodeMaterial、用户自定义材质插件、geometry renderer/no-color/ESM views、阴影、post-process、thin instances、动画或 glTF。通用 composer 可以为这些未来能力表达数据和生成描述符，但 S4 不把对应公开 API 或 GPU 渲染路径提前实现。

不扩展 mesh 的 `uvs2` / `tangents` / `vertex colors` / interleaved 上传；normal map 本阶段只走上游无 tangent 的 cotangent 路径。`diffuse_coord_index=1`、PBR UV2、独立 occlusion texture 仍不作为可用功能声明。

不纳入 `createDevice`、`createSurface`、`addRenderPass`、键盘相机控制、异步 ShaderMaterial 管线编译 opt-in 或 `whenSceneBuildsComplete`。S4 的“预编译”是当前 Standard/PBR variant 的同步 WebGPU pipeline 创建，不等同于上游 ShaderMaterial 的异步编译扩展。

不实现 native 后端、npm/facade 发布或跨后端像素一致门；WGSL 仍是唯一 shader 源，`shader`、`material`、`core` 继续通过纯层与 wasm-gc 门。

## Decisions

- **D1（既有 S3 spec，继续有效）**：S4 必须处理 Standard 与上游 `standard-template` 的对齐；本阶段直接迁移 Standard 到通用 composer，而不是只添加一份对照测试后继续保留自写实现。
- **D2（崔总，本 spec 问答）**：S4 只做四种灯的直接光 GGX；任何真实或近似 IBL 都留 S5。
- **D3（崔总，本 spec 问答）**：Standard 和 PBR 都改为上游显式 dirty/rebuild 语义，不保留 S3 的自动材质签名轮询作为兼容捷径。
- **D4（崔总，本 spec 问答）**：DIV-010 的 async frame-graph 注册和 DIV-035 的 buildScene/排序/分组/预编译全部并入 S4，不再顺延。
- **D5（崔总，本 spec 问答）**：demo 采用 metallic/roughness 材质矩阵 + 综合纹理球，而不是单球或引入上游资产截图基线。
- **D6**：新增 `shader` 纯包只依赖 `gpu` 契约；`material` 拥有 Standard/PBR 模板、features 和纯 UBO writers；`core` 拥有 scene build、GPU caches、renderables 和生命周期。不得让 `shader` 反向依赖 `material/core`，也不新增 `moonkit` 包。
- **D7**：上游 Promise 在本阶段继续机械映射为 `on_done~` / `on_error~`。`register_scene` 和 `register_frame_graph_context_async` 使用回调；全部 preload 同步时允许同步完成，不为制造 microtask 引入 `core/async` 或 JS 依赖。
- **D8**：S4 的 PBR/Standard fragment 均静态可用，`rebuild_material` 没有真实异步工作，采用同步 `Unit raise MoonbabyError`；返回差异和 `MaterialView` 字段子集显式登记，不伪造 Promise。
- **D9**：PBR 灯光覆盖上游 no-light、四种 single-light 和 multi-light 路径；直接复用 S3 灯光数据及动态 `max_lights`，不把“多灯 UBO”重复列成新系统。
- **D10**：黄金对比禁止 trim、空白归一化或只比 hash。生成器校验上游版本，stable case id 必须被 MoonBit 测试逐个消费；生成物复现和实际 composer 断言同时进入 CI。
- **D11**：renderable/material group 是内部重构，不新增上游没有的公开渲染 API。公开签名继续机械映射，必要差异先写 `docs/divergences.md`，再改实现和 parity evidence。

## Approach

### 1. 通用 shader composer

按上游 `fragment-types.ts`、`ubo-layout.ts`、`shader-composer.ts` 移植数据与算法。拓扑排序按 fragment id 字典序选择 ready 节点；重复 id、缺失依赖和循环显式报错。attribute/varying 按 base 后 fragment 的顺序首次出现去重，slot 按排序后的 fragment 顺序拼接，未知 marker 与上游一样替换为空。

UBO layout 实现 f32/u32/i32、vec2/vec3/vec4、mat4x4 和 `array<vec4<u32>, N>` 的上游 align/size/16-byte 尾部对齐。binding 编号、stage visibility、mesh/material UBO 注入、vertex buffer grouping、post-compose patch 和 fragment key 顺序全部由同一 composer 产生，渲染层不得再次手工重排。

S4 材质实际只实例化 uniform buffer、2D texture 和 filtering sampler；其余上游 binding 数据形态可在 composer 单元测试中覆盖。这样通用算法一次到位，又不会把 shadow/storage/cube 的渲染资源生命周期误拉进本阶段。

### 2. Standard 迁移到上游模板

删除 S3 自写 Standard WGSL 路径，使用上游 `createStandardTemplate` 和 `composeStandardShader` 的当前功能子集。vertex/fragment WGSL 分别创建 shader module，入口都使用上游 `main`；不再保留 `vs_main` / `fs_main` 的兼容平行实现。

Standard material UBO 改为上游 `matUniforms` 24-float 布局；未开放的 bump/lightmap/opacity/reflection 等字段由内部 writer 填上游默认值，字段是否公开仍由 DIV-019 如实描述。基础 UV scale/offset 使用上游独立 `upUniforms`；`enable_standard_uv_offset` 控制非零 offset 的全局 opt-in。

per-texture scale/offset/rotation/invertY 使用上游 `std-uv-transform-fragment`，通过 `enable_material_uv_transform` 开启。S4 只让当前 diffuse/UV1 路径实例化该 fragment，但其 UBO 通道布局、slot 文本和 writer 与上游一致；S3 的“总是自动启用纹理变换”行为由显式 opt-in + rebuild 取代。

Standard 的 textured mesh 没有真实 UV 时使用零 UV buffer，与上游一致，不再退化为 plain variant。`alpha < 1` 进入透明 renderable、对应 blend/depth-write 状态；alpha cutoff、culling 和 disableLighting 的行为由上游模板和 feature bits 决定。

### 3. PBR 材质和直接光 GGX

基础 PBR 模板始终采样 baseColor 和 ORM；缺省时绑定共享 1×1 白色纹理，使 factor-only 材质满足 `baseColor = baseColorFactor`、`metallic = metallicFactor`、`roughness = roughnessFactor`。实际材质纹理在 renderable 构建时 acquire，在 rebuild/dispose 时 release；共享 fallback 由 task/engine 资源所有者统一释放。

normalTexture 使用上游 cotangent-frame WGSL，从 world position 和 UV 导数构造 TBN。emissive texture 直接参与基础模板，emissive color 由 setter 注册 fragment 后与纹理相乘或单独输出；alpha cutoff fragment 按 `base alpha × material alpha` discard。

直接光实现上游 GGX distribution、Smith geometry、Schlick Fresnel、dielectric/metallic F0 和 directIntensity。point/spot 默认物理 inverse-square 与物理 spot falloff，`usePhysicalLightFalloff=false` 切到 Standard-style range/exponent；hemisphere 的 diffuse/specular 处理及 multi-light specular 颜色选择照上游源码，不自行“修正”公式。

无环境时只输出 directDiffuse + directSpecular + emissive，再走上游默认 exposure、gamma、contrast。alphaBlend 或上游自动透明条件使用对应 color/alpha blend descriptor，透明材质关闭 depth write 并排在 opaque 后；doubleSided 同时影响模板 backface normal 和 pipeline cull mode。

### 4. 场景构建、排序和预编译

`core` 内部引入 material-group/renderable 表示。初建按 scene mesh add order 扫描最终 `mesh.material`，分别构建 Standard/PBR 组；初建前重复赋材质不得留下旧组 renderable 或 double draw。每个 renderable 持有 composed variant、UBO spec、world/material UBO、绑定纹理和 per-target pipeline/bind-group 状态。

renderable 默认 order 按上游当前路径计算：opaque 100，transparent 150；相同 order 保持插入顺序。`Mesh.renderOrder` 仍是未移植公开字段，不在本阶段偷偷增加。现有 `RenderTask` 的 explicit list/autoMirror 差异继续由 DIV-047/057/058 记录，本阶段只改其消费共享 renderable 的方式。

`register_scene` 先完成 buildScene 和排序，再并发启动所有 task preload；全部成功后 record frame graph、按当前 target signature 创建首帧需要的 shader/BGL/pipeline/bind group，最后加入 surface contexts。任何 preload/record 错误走 `on_error`，不得把半构建场景注册进去；重复注册保持幂等，disposed 守卫继续登记为 DIV-076。

`register_frame_graph_context_async` 使用同一个 preload join 机制。同步注册仍直接 build + register；async 注册在 preload 完成后再次检查 disposed，避免等待期间释放的 context 被重新挂回。

### 5. 显式 dirty/rebuild 与材质替换

每个 Standard/PBR props 持有单调递增的 UBO version 和可失效的 render-feature cache。每个 renderable 独立记住最后上传的 version；`mark_material_ubo_dirty` 只递增源材质 version，不用一个会被第一个 renderable 清掉的布尔值。

初建总是写一次 material UBO。后续标量/向量字段变化在未 mark 时不自动重传，mark 后的下一更新周期按 composed offsets 重写；world matrix 和 light selection 继续按各自版本更新，不把 material dirty 与 transform dirty 混为一谈。

`rebuild_material` 使 feature cache 失效，按 props 身份找到 scene 内匹配 mesh，重建其 renderable 和 target bindings，保留不匹配 mesh。`rebuild_frame_graph=true` 在重建后 record frame graph，false 允许调用方批量处理；MaterialView 不存在，因此 `rebuild_views` 暂不作为可用字段声明。

`Mesh::set_material` 在初建前只改变最终分组成员，在已构建场景中使对应 renderable 失效并同步重建；同帧不得同时保留新旧 draw。材质 emissive/alpha-cutoff/UV-transform 从无到有属于 feature 变化，必须 rebuild；已激活 variant 内的标量变化只 mark。

### 6. 上游黄金门

`tools/gen_shader_goldens.mjs` 直接加载 pinned npm 包内的真实 JS 实现，不复制上游算法到生成器。通用 composer 黄金覆盖拓扑顺序、错误、slot、dedup、bindings、vertex layouts 和全部 UBO 标量类型；材质黄金覆盖下述所有 WGSL-affecting 分支，而非只留一份“代表性 shader”。

Standard cases 至少包含 plain/diffuse × lit/unlit、基础 UV、per-texture UV transform、alpha、默认 16 lights 和 20 lights。PBR cases 至少包含 factor-only/no-light、四种 single-light、multi-light、baseColorFactor、baseColor/ORM、cotangent normal、emissive color/texture、alpha test/blend、doubleSided、UV transform、全部基础纹理组合和 20 lights。

生成器分别写 `moonbaby/shader/generated_shader_goldens.mbt` 与 `moonbaby/material/generated_material_shader_goldens.mbt`，文件只含 stable id 和上游期望数据。对应测试建立同一 case 的 MoonBit 输入，断言输出完全相等，并检查生成表中的每个 id 恰好消费一次；布局数据逐字段比较，WGSL 直接字符串相等。

### 7. demo/03-pbr-sphere

材质矩阵使用相同球几何和可控灯光，让 smooth dielectric、rough dielectric、smooth metal、rough metal 和中间 metallic/roughness 的高光宽度与反射颜色可直接目视比较。综合球使用程序化 sRGB baseColor、线性 ORM、扰动 normal 和 emissive 纹理；Standard 地面沿用棋盘像素纹理。

场景按 `create_engine` 回调 → 创建场景/相机/灯/材质/mesh → `register_scene(on_done/on_error)` → `attach_control` / `start_engine` 的顺序启动。每帧沿用 screenshot readback 写 DOM 状态、中心/角像素和整帧 FNV-1a hash，并输出 smooth-metal、rough-metal、composite 三个固定采样点。

`tools/check_demo.sh` 默认加入 03：等待 OK、中心不等于角、smooth 与 rough 采样有实质通道差、composite 为有色彩且达到可辨识度阈值、CDP 拖拽后 hash 改变。自动测试不写死精确 RGB；人工截图必须另外确认 normal 起伏、自发光和金属高光，而不是只看 DOM 通过。

## Data & contracts

### PbrMaterialProps 的 S4 字段

| 字段 | MoonBit 类型 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `base_color_texture` | `Texture2D?` | `None` | 缺省绑白色 fallback |
| `base_color_factor` | `Color4?` | `None` | 线性 RGBA；`Some` 即使为白色也按上游启用 factor variant |
| `normal_texture` | `Texture2D?` | `None` | 无 tangent 时使用 cotangent frame |
| `normal_texture_scale` | `Double` | 1 | 写入上游基础材质 UBO，消费位置严格跟模板 |
| `orm_texture` | `Texture2D?` | `None` | R=occlusion、G=roughness、B=metallic；缺省绑白色 |
| `emissive_texture` | `Texture2D?` | `None` | 与 emissive color 同时存在时相乘 |
| `double_sided` | `Bool` | false | 控制 backface normal 与 cull mode |
| `alpha` | `Double` | 1 | 基础 material alpha |
| `alpha_blend` | `Bool` | false | alpha<1 且未启用 cutoff 时也按上游自动启用 |
| `environment_intensity` | `Double` | 1 | 基础字段/UBO 保留；S4 无环境贡献 |
| `direct_intensity` | `Double` | 1 | 直接光倍率 |
| `use_physical_light_falloff` | `Bool` | true | false 使用 Standard-style falloff |
| `reflectance` | `Double` | 0.04 | dielectric F0 |
| `metallic_factor` | `Double` | 1 | 乘 ORM.b |
| `roughness_factor` | `Double` | 1 | 乘 ORM.g 后 clamp |

`PbrMaterialProps::new` 用带标签可选参数提供默认值和覆盖。`create_pbr_material(props? : PbrMaterialProps)` 对应上游可选 Partial props：复制公开覆盖值、初始化内部 version/feature 状态并返回可用材质；emissive color、alpha cutoff 和 UV-transform 内部状态只能通过各自 setter/enabler 维护。

### PBR setter、guard 与更新入口

```text
set_pbr_emissive(PbrMaterialProps, Color3) -> Unit
get_pbr_emissive_color(PbrMaterialProps) -> Color3?
set_pbr_alpha_cutoff(PbrMaterialProps, Double) -> Unit
get_pbr_alpha_cutoff(PbrMaterialProps) -> Double?
is_pbr_material(Material) -> Bool
is_standard_material(Material) -> Bool
get_material_family(Material) -> String?
mark_material_ubo_dirty(Material) -> Unit
rebuild_material(SceneContext, Material, options? : RebuildMaterialOptions) -> Unit raise MoonbabyError
```

`get_material_family` 对当前封闭 enum 返回 `Some("standard")` 或 `Some("pbr")`；`None` 预留给上游可表达、当前 enum 尚不能表达的未知 family。`RebuildMaterialOptions` 本阶段只有 `rebuild_frame_graph : Bool?`，默认 false；`rebuild_views` 随 MaterialView 延后。

### 异步注册入口

```text
register_scene(SceneContext, on_done~ : () -> Unit, on_error~ : (MoonbabyError) -> Unit) -> Unit
register_frame_graph_context_async(FrameGraphContext, on_done~ : () -> Unit, on_error~ : (MoonbabyError) -> Unit) -> Unit
```

`Task` 新增带默认实现的 preload 回调方法；默认立即 `on_done`，已有 task 无需被迫增加异步代码。所有 task 都同步 preload 时，注册回调允许同步返回成功；这一 Promise→callback 及时序差异继续登记，而不是隐瞒为 `ported`。

### demo/03-pbr-sphere 的 DOM 契约

| 元素 | 内容 |
| --- | --- |
| `#demo03-status` | `MOONBABY_DEMO03_OK` / `MOONBABY_DEMO03_FAIL <原因>` |
| `#demo03-pixel` | 综合球中心像素 `r,g,b,a` |
| `#demo03-corner` | 左上角背景像素 |
| `#demo03-smooth` | smooth metal 球固定中心采样 |
| `#demo03-rough` | rough metal 球固定中心采样 |
| `#demo03-composite` | baseColor/ORM/normal/emissive 综合球固定中心采样 |
| `#demo03-hash` | 整帧 FNV-1a 校验和（十六进制） |

### 差异与 parity 更新

DIV-010 从“延后实现”改为 callback 返回语义；DIV-020 的自写 Standard 差异在迁移完成后退役；DIV-034 更新为真实 build/preload 的 callback 映射；DIV-035 在当前支持范围全部对齐后退役。DIV-018/019/030/045/052 等按实际字段、零 UV 和 preload 契约更新，编号不复用。

新差异从 DIV-086 起顺序分配，至少覆盖：`PbrMaterialProps` 字段子集与类型映射、`createPbrMaterial` 的 Partial/对象复制映射、PBR setter 的 concrete props 签名、`Material` 封闭 enum 对 guard/family 的影响、`rebuildMaterial` 同步返回及 options 子集、公开 SceneUniforms 功能仍为默认子集。没有差异的内部 composer/renderable 文件组织不登记。

`tools/parity-evidence.txt` 为每个新公开入口添加 evidence，重新生成 `docs/parity.md`。只有 WGSL 字节一致但公开 API 仍有字段/类型差异的符号保持 `partial`，不得为了数字好看写成 `ported`。

## Files

| 文件/目录 | 职责 |
| --- | --- |
| `moonbaby/shader/`（新，纯） | `moon.pkg`、fragment/template 类型、UBO layout、composer、SceneUniforms WGSL、通用黄金数据与测试 |
| `moonbaby/material/material.mbt` | `Material::Pbr`、family/guards 和共享材质状态 |
| `moonbaby/material/pbr_*.mbt`（新） | props/factory、flags、template/composer、BRDF、单灯/多灯/cotangent WGSL、emissive/alpha/UV fragments 与 UBO writer |
| `moonbaby/material/standard*.mbt` | 现有 props；新增上游 Standard template/composer 和 UV fragment，废弃 core 自写 WGSL |
| `moonbaby/material/material_dirty.mbt`、`material_uv_transform.mbt` | version dirty、UV opt-ins、family 相关公开入口 |
| `moonbaby/material/generated_material_shader_goldens.mbt` | 生成器产出的 Standard/PBR 上游期望，不手改 |
| `moonbaby/core/renderable.mbt`、`material_pipeline.mbt`（新） | 内部 renderable/group、composed variant、BGL/shader/pipeline/bind-group caches |
| `moonbaby/core/pbr_pipeline.mbt`、`standard_pipeline.mbt`（新） | 两族 GPU binding、透明/culling 状态和纹理所有权 |
| `moonbaby/core/scene.mbt`、`scene_build.mbt` | buildScene、稳定排序、材质替换/rebuild、注册与销毁 |
| `moonbaby/core/render_task.mbt` | 消费共享 renderables、预编译、每帧更新与 draw；移除固定 Standard 布局 |
| `moonbaby/core/uniforms.mbt` | 368-byte SceneUniforms、动态 mesh/material specs、灯光与 UV writers |
| `moonbaby/core/mesh.mbt` | 零 UV fallback、材质替换失效与 UV buffer dispose |
| `moonbaby/core/frame_graph.mbt`、`frame_graph_context.mbt` | Task preload、async 注册和 disposed/error 路径 |
| `moonbaby/core/standard_wgsl.mbt` | 完成迁移后删除，避免保留第二套 Standard 实现 |
| `demo/03-pbr-sphere/`（新） | `moon.mod`、main、index.html、README、screenshot.png、DOM 验收 |
| `tools/gen_shader_goldens.mjs`、`tools/shader_golden_generator_test.mjs`（新） | 上游黄金生成、版本/case 校验和正负测试 |
| `tools/check_demo.sh` | 注册 03 及 PBR 像素/交互断言，默认跑 01/02/03 |
| `tools/ci.sh`、`tools/check_pure_layers.sh`、`moon.work` | 新纯包、黄金复现门和 demo03 纳入全部门 |
| `docs/divergences.md`、`tools/parity-evidence.txt`、`docs/parity.md` | 差异先行、公开 API evidence 和生成清单 |
| `docs/demos.md`、`moonbaby/README.mbt.md`、`moonbaby/README.zh-CN.md` | demo03、显式注册/更新用法和 S4 能力说明 |
| `moonbaby/PORTING.md`、`skills/moonbaby/SKILL.md` | PBR/composer 包边界、Promise/Partial/dirty/rebuild 映射 |
| `specs/PLAN.md`、`.agents/memory/*`、`.agents/implementations/` | 只在实现验收后更新阶段状态、架构决策和 change record |

## Milestones

### M1 通用 composer 与黄金生成器

落地 `moonbaby/shader`、完整通用数据模型/算法、上游 Node 生成器和通用黄金测试，接入纯层、wasm-gc、覆盖率与生成物复现门。

验收：拓扑/错误/slot/dedup/binding/UBO 全部分支通过；所有通用 vertex/fragment WGSL 逐字节相等，布局结构相等；`shader` 100% 分支覆盖，生成器与黄金测试的负向用例能抓住版本错误、重复/未消费 case 和输出漂移。

### M2 场景构建与异步注册主干

实现 Task preload、`register_frame_graph_context_async`、callback 版 `register_scene`、内部 material groups/renderables、稳定排序、default task 语义和首帧前预编译；暂时可让现有 Standard GPU 路径作为被迁移对象，但不得新增另一套长期抽象。

验收：初建前多次赋材质不 double draw；opaque/transparent 排序稳定；preload 成功/失败/disposed 路径正确；注册完成后首帧不再创建已覆盖 variant 的 pipeline；同步 FGC 行为不变，DIV-010/035 evidence 与测试同步。

### M3 Standard composer 迁移与显式更新

用上游 Standard template 替换自写 WGSL，落完整 SceneUniforms、零 UV、独立 shader modules、UV opt-ins、透明 pipeline 和动态绑定布局；Standard 使用 version dirty 与同步 rebuild，不再每帧轮询材质签名。

验收：M1 生成器中的全部 Standard cases 在 MoonBit 测试逐字节通过；未 mark 不写材质 UBO、mark 后写，未 rebuild 不换 variant、rebuild 后换；demo01/02 和 smoke 真 Chrome 全绿，S3 资源释放回归通过。

### M4 PBR 核心直接光渲染

落地 PBR props/factory/setters/guards、PBR template/fragments、单灯/多灯 GGX、cotangent normal、emissive、alpha、纹理绑定与引用计数、PBR dirty/rebuild 和 disposal。

验收：全部 PBR 黄金 cases 通过；mock 验证 factor-only fallback、各纹理 binding 序号、UBO bytes、物理/非物理 falloff、blend/depth/cull、缓存键和 acquire/release；无 IBL import/绑定；`material`/`core` 100% 分支覆盖。

### M5 demo03 与浏览器验收

完成材质矩阵、综合球、Standard 地面、四灯、轨道交互、DOM 采样和 `check_demo.sh` 注册，保存实际运行截图与 README。

验收：`tools/check_demo.sh 03-pbr-sphere` 的 OK、像素差、composite 色彩及拖拽 hash 全通过；默认 `tools/check_demo.sh` 同时通过 01/02/03；浏览器无 WGSL 编译错误，人工截图能辨认粗糙度、金属度、normal 和 emissive。

### M6 清单、文档与整阶段收口

完成差异表、parity、三张清单、README 英中、PORTING、skill、架构记忆和 change record；检查没有旧 Standard 平行路径、未登记偏离或伪 `ported`。按项目约定做本地 commit，不 push。

验收：干净工作区运行完整 `tools/ci.sh` 和黄金复现无 diff；全部库包 100% 分支覆盖、纯层/wasm-gc/parity/WebGPU 生成与签名门、smoke 和三个 demo 全绿；人工验收完成后才把 S4 写入 FINISHED。

## Verification

```bash
tools/ci.sh

moon test --target js --deny-warn
moon test --target wasm-gc --deny-warn moonbaby/math moonbaby/gpu moonbaby/gpu/mock moonbaby/mesh moonbaby/shader moonbaby/material moonbaby/texture moonbaby/core
tools/check_pure_layers.sh
tools/check_coverage.sh

node --test tools/shader_golden_generator_test.mjs
node tools/gen_shader_goldens.mjs
git diff --exit-code -- moonbaby/shader/generated_shader_goldens.mbt moonbaby/material/generated_material_shader_goldens.mbt

tools/fetch_upstream.sh && moon run --target native tools/parity.mbtx
git diff --exit-code -- docs/parity.md

tools/build_demo_site.sh
tools/smoke_chrome.sh
tools/check_demo.sh
```

自动测试必须逐项证明：

- composer 的每个排序/错误/注入/布局分支都有正负测试，黄金比较没有任何空白归一化。
- `register_scene` 在 on_done 前完成当前 variants 预编译；preload 失败和 disposed 不注册，重复注册不重复添加 context。
- Standard/PBR 标量未 mark 不重传，feature 未 rebuild 不重建；mark/rebuild 后分别发生且只发生预期 GPU 调用。
- PBR 的 baseColor/ORM fallback、normal、cotangent、emissive、alpha、单灯/多灯和物理衰减都同时有 WGSL 黄金与 GPU mock 行为断言。
- rebuild、材质替换、remove/dispose 不留下新旧双 draw，不释放仍被其他 renderable 持有的纹理，不保留已销毁 device 的 pipeline/sampler cache。
- demo01/02 的既有 DOM 契约仍有效，demo03 的新采样与拖拽断言有效；没有用批量 `#coverage.skip` 或放宽像素阈值换通过。

人工验收逐项确认：

- demo03 一眼可见 smooth/rough 高光差异、金属/非金属颜色差异、综合球 normal 细节和 emissive；Standard 地面与 PBR 球同场正常。
- 改 PBR 颜色后不调 mark 不变、mark 后变；替换 normal/ORM 或启停 UV transform 后按文档 rebuild，画面和 bind group 正确更新。
- `docs/divergences.md` 中本阶段每项公开语义差异都可定位到测试，DIV-020/035 只在证据真实闭环后退役。
- `shader`、`material`、`core` 的 `.mbti` 不出现 JS/DOM/Promise；新增异步入口保持回调模型。

## Risks

- **Standard、PBR 和 registerScene 同时重构，回归面大。** 缓解：M1 先锁 composer 黄金，M2 锁构建/生命周期，M3 先恢复两个旧 demo，M4 才加入 PBR；高级 PBR、IBL、UV2/tangent 和 ShaderMaterial 明确 Out，任何阶段不得以缩小测试来假装收口。
- **逐字节黄金容易被上游全局扩展注册顺序、动态 max_lights 和空白细节扰乱。** 缓解：生成器直接执行 pinned 上游真实模块，stable case 独立构造并校验版本；字符串不归一化，默认与 20-light cases 都保留，case id 必须全部消费，失败时输出实际 unified diff 定位。
- **动态 BGL/pipeline 与显式 rebuild 容易造成 stale bind group、纹理泄漏或异步注册半提交。** 缓解：renderable 以 props/mesh 显式身份匹配，缓存键包含全部 build-time 维度；mock 断言 acquire/release/destroy 顺序和首帧无重复编译，async 注册采用 join + disposed 复查，最后由三个真 Chrome demo 验证实际 WGSL 和资源生命周期。

## Open questions

无。IBL 边界、Standard/PBR 更新语义、DIV-010/035 的阶段归属和 demo 形态均已由崔总在本 spec 问答中拍板。
