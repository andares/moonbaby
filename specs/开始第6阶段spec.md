# SPEC: S6 glTF / GLB + thin instances（demo/05-gltf-viewer）

> 状态：待批准，未实施。基线固定为 `@babylonjs/lite@1.48.0`（commit `c0f7468ef0a1c29d108b9a8ecc665f1cbce7ded7`）。S6 是阶段计划里的第七个阶段（S0 骨架 → S1 math + gpu → S2 核心闭环 → S3 几何/纹理/Standard → S4 PBR + composer → S5 环境 / IBL / 纹理变体 → **S6 glTF / GLB + thin instances**）。本 spec 只定义本阶段，不提前实施。

## Context

S5 已具备 Standard/PBR 渲染、IBL、普通图片与 KTX1/KTX2 纹理加载、共享 sampler、显式材质更新和真实 Chrome 验收。当前仍只能由 MoonBit 代码逐个创建 mesh；`loadGltf`、`AssetContainer`、完整顶点属性、thin instances 都尚未实现，`SceneEntity` 也没有 container 变体。

上游 `loadGltf` 不是“读 JSON 后调用 `createMeshFromData`”：它包含 GLB/外部多 buffer、accessor/sparse、真正的 GPU interleave、法线生成、tangent/UV2/vertex color、材质因子与纹理转换、特性模块、层级与坐标转换、重复 primitive 的共享几何，以及失败时的图片/GPU 资源所有权。S6 必须把这些选定范围内的阶段接通，不能只交付一个同名 URL fetcher。

现有 `MeshGpu` 只有 position/normal/UV/index，index 固定 uint32，pipeline 固定 triangle-list；PBR 只有 cotangent normal，缺少 flat normal、specular AA、unlit、独立 occlusion/UV2 和实例路径。`create_mesh_from_data` 还省略 `uvs2` / `tangents` / `colors`，DIV-044/045/080/086 记录了这些缺口，S6 需要按本阶段边界逐项更新，而不是绕过原渲染器另画一套 glTF 专用管线。

glTF 同一 primitive 可被多个节点引用，上游因此共享 `MeshGPU` 并引用计数；当前 `remove_from_scene` / `dispose_scene` 却立即销毁每个 mesh 的 buffer。DIV-033/036 已把共享所有权与 submit 后退役队列指向 S6。本阶段同时收口该生命周期，否则重复节点不是重复上传，就是移除一个节点后破坏其他节点。

## Goal

交付可离线复现的静态 glTF 2.0 / GLB 加载闭环：URL、自包含 bytes/Blob 均可加载，选定核心数据与常用扩展被解析为普通 moonbaby `Mesh`、`TransformNode`、`Light` 和 `PbrMaterialProps`，通过 `AssetContainer` 显式加入场景，并由现有 Standard/PBR composer 与 IBL 管线真实渲染。

交付完整非 GPU-culling thin instances：矩阵/颜色编辑、dirty-range 同步、动态 count、稳定 indirect 参数、world bounds、Standard/PBR instanced draw 与 `EXT_mesh_gpu_instancing`。重复 primitive 共享几何，移除与销毁遵守跨场景所有权和 submit-fence 退役语义。

`demo/05-gltf-viewer` 默认展示随仓 CC0 BoomBox，实例模式同时展示 glTF 实例扩展与手动 Standard/PBR thin instances；所有模型、图片、环境和 decoder 均在本地，CI 与正常 demo 运行不访问外网。

## Scope

### In

新增纯包 `moonbaby/gltf`，负责 GLB/glTF 文档、二进制与 accessor 解析、sparse materialization、几何/材质中间表示、GPU interleave 描述、层级与实例矩阵、共享几何构建和已解析图片到 moonbaby 实体的装配。该包可以依赖 `core` / `material` / `texture` / `mesh` / `gpu` / `math`，但不得依赖 DOM、Promise、JS 后端或 `web`。

实现 GLB 2.0 与 JSON glTF：按 magic 而非扩展名识别；URL 可引用外部单/多 `.bin` 与图片，相对 URI 以源 URL 为 base；raw bytes/Blob 与 `blob:` / `data:` 输入必须自包含。多 buffer 按 4 字节对齐拼接并重写 bufferView，支持 data URI、GLB embedded image 与明确的 baseless-relative 错误。

实现核心 accessor：六种 componentType、无 bufferView 的零初始化、stride/offset 检查、sparse base + override、normalized UV/color 转换、u8 index 提升与 u16/u32 保留、非 indexed 顺序 index、缺失 NORMAL 的 smooth normal 数据与 flat-shading 标记。实现真正的 GPU interleave：同一 bufferView 只上传一次，bind offset 为 0，attribute offset/stride 进入 vertex layout；无法满足 `offset + elementSize <= stride` 时按上游回退为 tight buffer。

扩展 `core.MeshGpu` 与公开 `create_mesh_from_data`：按上游顺序加入 `uvs2` / `tangents` / `colors`，保留现有调用方；支持 tangent、UV2、RGBA vertex color、object-local AABB、u16/u32 index 和每属性 stride/offset。扩展 PBR 的 tangent/cotangent normal、flat normal、per-channel UV2 mask、vertex color、独立 occlusion/occlusionStrength、specular AA、unlit，以及 points/lines/line-strip/triangle-strip 和负 determinant winding；LINE_LOOP/TRIANGLE_FAN 明确 Unsupported。

扩展 `texture.Texture2D` 的 wrapper 元数据与 clone 能力：保留共享 GPU texture/view，支持每槽 sampler、`_hasTx` 与 `_texCoord`，实现 glTF wrap/filter、mip0-only LOD clamp 和合法 anisotropy 组合。普通图片按 baseColor/emissive=sRGB、normal/ORM/occlusion=linear 上传并生成 mip；KHR_basisu 保留 authored mips。

实现核心 metallic-roughness 材质转换：factor-only 的 1×1 baseColor/ORM fallback、baseColorFactor、normal scale、emissive factor、OPAQUE/BLEND/MASK、doubleSided、共享/独立 ORM、独立 occlusion UV 与 sampler。glTF 材质默认开启上游 specular AA；缺省材质与 factor alpha 遵循上游装配顺序。

实现下列常用扩展，且每项都有独立 fixture 与浏览器证据：
- `KHR_texture_transform`（含 `texCoord` override、每纹理 transform、独立 occlusion transform）与核心 `texCoord=1`。
- `EXT_texture_webp`（浏览器原生解码）与 `KHR_texture_basisu`（复用 S5 真实主线程 KTX2 decoder/upload，含独立 KTX2 ORM 合成）。
- `KHR_materials_emissive_strength`、`KHR_materials_unlit`（同时公开上游 `set_pbr_unlit`）。
- `KHR_lights_punctual`（point/directional/spot、颜色/intensity/range/cone、node parent、加载后注册前提高 `max_lights`）。
- `KHR_node_visibility`（加载时对子树级联 visibility）。
- `EXT_mesh_gpu_instancing`（TRANSLATION/ROTATION/SCALE 可缺省、count 一致性、每 primitive 独立 thin state 共享同一 CPU matrix slab、自动 world bounds）。

新增 `core.AssetContainer` 与 `SceneEntity::Container`：`load_gltf` 返回默认 scene 的 synthetic `__root__` 和所选层级，punctual lights 作为额外 entities；`add_to_scene` / `remove_from_scene` 递归处理 container。实现 `get_container_meshes` 与 `create_scene_node_from_matrix`，matrix 节点的 raw local matrix、TRS 默认值、RH→LH root scale 和对象局部 bounds 与上游一致。

实现完整非 culling thin instances API：`set_thin_instances`、`set_thin_instance_count`、`set_thin_instance_draw_count`、`enable_thin_instance_dynamic_draw_count`、`add_thin_instance`、`set_thin_instance_matrix`、`remove_thin_instance`、`flush_thin_instances`、`set_thin_instance_colors`、`set_thin_instance_color`、`enable_thin_instance_world_bounds` 与 `ThinInstanceData` 当前公开子集。

实现 Standard/PBR 共用的 thin-instance shader fragment：四个 matrix row 使用 instance step mode，`finalWorld = mesh.world * instanceWorld`，可选 instanceColor 同时乘 baseColor.rgb 与 alpha；有 tangent 的实例按上游走 cotangent normal。普通 vertex colors 与 instance colors 进入 mesh/variant key，不能共享错误 pipeline。

为 `Mesh` 增加 `has_vertex_alpha` 对应的状态与 setter/getter：Standard 仅在该标志开启且存在普通/instance color 时按上游启用 alpha blending，PBR 的透明资格仍按现有 material features；instanceColor.a 不能只写进 WGSL 却被不透明 pipeline 吞掉。

实现矩阵/颜色 GPU buffer 的容量与版本管理、dirty range 上传、swap-remove、直接 instanced draw、count 改变后的稳定 20-byte indexed-indirect args，以及零/非零 count 转换。`set_thin_instance_draw_count` 只在固定容量池已完全同步后接受 `[0, capacity]` 的整数；`enable_thin_instance_dynamic_draw_count` 在预热同步时提前创建 args。

`enable_thin_instance_world_bounds` 复用同一个 world-AABB accumulator，让 `create_default_camera` 与环境自动 sizing 计算 `mesh.world × instance × prototypeBounds`，忽略近零线性变换的 parked instances；普通 mesh 行为保持不变。

实现重复 primitive 的 `MeshGPU` 共享：每个 node/primitive 仍有独立 Mesh、材质、层级、bounds、winding 与 thin state，但活动 scene 中相同 primitive 只上传一份几何。跨场景 mesh 采用 per-(mesh, scene) 所有权，最后一次 remove/dispose 才释放该 mesh 的 geometry/thin 资源，重复释放幂等。

新增 submit-fence GPU 退役队列：remove/rebuild 先从画面和场景所有权中同步摘除，再在后续 submission 的 `on_submitted_work_done` 后销毁；无渲染 context、stop engine 也能推进 fence，dispose engine 在 device destroy 前同步 drain 所有 pending/in-flight retirement。退役失败不阻断其余清理，device-lost recovery 不在本阶段承诺范围内。

新增 `demo/05-gltf-viewer` 与确定性 fixtures：BoomBox 主 viewer、合成 EXT 实例网格、手动 Standard/PBR 实例颜色与动态 count、外部 `.gltf` 多 buffer/图片测试、KHR_basisu 真 decoder 测试和错误输入。复用现有 demo probe、HDR、PNG/KTX2 fixture 与本地 decoder，不新建第二套测试运行时。

### Out

不实现 AnimationGroup、animation manager、glTF animation channels、`KHR_animation_pointer`、skeleton/skinning、morph target deformation 或 VAT。S6 对含这些数据的资产只承诺静态 base geometry 与 node TRS：不返回 animationGroups，不应用 skin/morph deformation；该行为必须登记为差异，S8 再替换为真实实现。

不实现高级材质工作流与扩展：`KHR_materials_pbrSpecularGlossiness`、clearcoat、sheen、anisotropy、iridescence、ior/specular/transmission/volume/dispersion、diffuse transmission、subsurface、parallax、neural texture、bent normal/lightmap、MaterialView/plugins/stencil。

不实现 `KHR_draco_mesh_compression`、`EXT_meshopt_compression`、`KHR_mesh_quantization` 或其外部 decoder URL API；不实现 `KHR_materials_variants`、`KHR_xmp_json_ld`、ExtrasAsMetadata、`enableGltfCameras`、`KHR_interactivity`、Gaussian splatting、SPZ 或 glTF export。

不实现 `enableThinInstanceGpuCulling`、compute frustum culling、indirect compaction、`setThinInstanceCullBoundsPad`、LOD partner/clear、hierarchy instance pool、`cloneTransformNode`、NodeMaterial/ShaderMaterial thin instances 或 transparent GPU culling。

不实现 Standard 普通 vertex-color 的全局 opt-in `enableStandardVertexColors`；本阶段的 COLOR_0 渲染指 PBR，Standard 颜色能力指 thin instance colors。`has_vertex_alpha` 仍按上游为后续 Standard vertex-color opt-in 保留同一透明判定入口。

不实现 `.babylon`、USD、DDS environment、glTF exporter、picking、阴影、device-lost recovery、native 后端、npm/facade 发布。S7 的阴影/picking 与 S8 的动画不得被本阶段假装提前覆盖。

不追求本阶段之外的 parity 数字，不引入上游浏览器像素对照大 harness，不让测试或 demo 在运行时访问 CDN/GitHub/Poly Haven；黄金、模型与 decoder 都固定版本并随仓复现。

## Decisions

- **D1（既有硬规则）**：公开 API 的名字、参数顺序、可选参数、默认值与调用前置条件按上游 1.48.0 机械映射；内部包与文件组织可调整。任何 source union、Promise、typed array、字段子集、静态 fallback 或错误行为差异先登记 `docs/divergences.md`，再写实现与 parity evidence。
- **D2（崔总，本 spec 问答）**：glTF 范围为“静态核心 + 常用扩展”，即本 Scope 列出的核心数据与常用扩展；高级材质、压缩、variants/XMP/camera 与 S8 动画体系明确 Out，不缩小已选核心能力。
- **D3（崔总，本 spec 问答）**：thin instances 做完整非 culling 层，包括动态 draw count、稳定 indirect 参数和 world bounds；GPU culling/LOD 不做。
- **D4（崔总，本 spec 问答）**：重复 primitive 共享几何，并同步收口 DIV-033/036 的跨场景所有权与 submit-fence 退役队列，不把该问题继续推给 S7。
- **D5（崔总，本 spec 问答）**：demo 使用 BoomBox + 实例模式；只引入 BoomBox 这一份真实模型，其余覆盖使用确定性合成 `.gltf` / GLB / 图片，运行零外网。
- **D6**：包依赖保持 `math/gpu → texture/material/shader → core → gltf → web`。纯 `gltf` 处理文档、数据与同步 GPU/实体装配；`web` 负责 URL/Blob、ImageBitmap、Canvas2D ORM composite、KTX2 decoder 与并发资源所有权，不让 JS 类型泄入纯包。
- **D7（沿用既有映射）**：`loadGltf` 的 Promise 映射为 `on_done~` / `on_error~`；`string | ArrayBuffer | Blob` 映射为封闭 `GltfSource`。纯解析与装配可同步完成，浏览器加载的 join 顺序与失败清理显式实现，不引入 `core/async`。
- **D8**：S6 只加载 `scenes[json.scene ?? 0]` 的可达层级。动画/skin/morph 的静态 base 行为是明确的阶段差异，不把“文件成功打开”冒充这些特性已支持；验收资产也不利用该 fallback 冒充正确动画姿势。
- **D9**：`extensionsRequired` 中任何未实现能力都报 `Unsupported`；Draco/meshopt/quantization 等改变二进制解读的扩展只要声明就失败，不能继续误读。未实现的可选高级材质扩展按 glTF core-material fallback 渲染并 `console.warn`，但不登记为已支持；LINE_LOOP/TRIANGLE_FAN 与非法数据显式报错。
- **D10**：CPU/WGSL/UBO/pipeline/调用黄金由 pinned 上游真实模块与录制 runtime 生成，禁止手抄预期后自证，禁止 trim、空白归一化或只比较 hash。真实 Chrome 验证实际画面与交互，不另建上游同场景像素基线。
- **D11**：BoomBox 使用 Khronos 官方 CC0 资产，固定 commit `6927e3f720516e33929f0361d564a2c075f4b3d2`，文件 10,614,184 bytes，SHA256 `f8b918445ebdd006768232205a62f5182d2208ca57f84c6ccc084943c0bc8f15`。来源：https://github.com/KhronosGroup/glTF-Sample-Assets/tree/6927e3f720516e33929f0361d564a2c075f4b3d2/Models/BoomBox ；许可：https://github.com/KhronosGroup/glTF-Sample-Assets/blob/6927e3f720516e33929f0361d564a2c075f4b3d2/Models/BoomBox/LICENSE.md 。
- **D12**：GPU 退役只在后续 submission fence 后执行；`dispose_engine` 是同步兜底 drain。DIV-076 的 disposed-scene register guard 经回归审查后作为 deliberate safety difference 保留并重写到期说明，不为了消表而复活已销毁场景。
- **D13**：demo 复用 S5 HDR 环境、真实 KTX2 decoder、页面控件和 `?probe=1` 探针。正常访问只在首帧与交互结束后采样，CI probe 才进行逐帧 DOM/hash 采样，遵守 AGENTS 硬规则 13。

## Approach

### 1. 文档、buffer 与 accessor 管线

`gltf` 用纯 MoonBit bytes/json 实现小端读取与结构化类型。GLB 校验 12-byte header、version 2、声明总长、JSON/BIN chunk 类型与边界；JSON glTF 先形成统一 `GltfDocument`，再由 `web` 获取外部 buffers，最后以 4-byte 对齐合并。所有越界、截断、非法 UTF-8/JSON、未知 componentType 与不可能 stride 都转为带上下文的 loader error，不暴露宿主 `RangeError` 作为控制流。

URI 规则严格区分 URL source 与 baseless source。URL 先解析为绝对 base，外部 buffer/image 相对该 base；bytes/Blob、`blob:` / `data:` 没有目录 base，只允许 GLB、data URI 或绝对 URI。多 buffer 并发获取后按原顺序拼接，重写 `bufferView.buffer=0` 与全局 byteOffset。

accessor 先解析 base view，再对 sparse accessor 按原 componentType 物化到对齐的 tight 区域：可复制 strided base 或零初始化 base，再按 unsigned sparse indices 覆盖 values，检查 sparse index 范围。后续 geometry、instancing 与未来 S8 都读取同一结果，不在各消费者重复实现 sparse。

POSITION/NORMAL/TANGENT 使用 float 数据；TEXCOORD_0/1 的 normalized ubyte/ushort 转 float32x2，COLOR_0 的 float/normalized ubyte/ushort、VEC3/VEC4 统一转 float32x4，VEC3 alpha 补 1。index u8 转 u16，u16/u32 保留原宽度；无 indices 时按 vertex count 选择 u16/u32 顺序索引。

缺失 NORMAL 时用上游 area-weighted smooth normal 算法生成上传数据，同时设置 `MSH_FLAT_NORMAL`，fragment 再从 worldPos 导数得到 flat face normal；不能用零 NORMAL 产生 NaN，也不能把 smooth 生成结果误当成上游最终 flat 行为。

### 2. GPU interleave、Mesh 与 primitive state

`MeshGpu` 增加可选 tangent/uv2/color buffers、index format 与可选每属性 packing。interleave 以 bufferView index 为 key 共享原始 GPU buffer，pipeline 的 `arrayStride` 与 `attributes[].offset` 描述读取位置，`set_vertex_buffer` 始终 offset 0；相同 stride 但不同 offset 必须产生不同 variant key。

不满足单 stride attribute 限制的布局按上游 de-stride 为独立 tight buffer。AABB 可直接扫描 strided FLOAT POSITION，不在层级构建时烘焙 node world；CPU position/normal/UV 的 lazy de-stride 副本只在后续 picking 等消费者首次需要时生成，S6 不为渲染预先复制一份。

`create_mesh_from_data` 保持现有参数顺序并追加 `uvs2? / tangents? / colors?`，现有 box/sphere/ground/plane/torus 不传新增参数时描述符与画面保持不变。glTF 内部构造器另外保留 u16 index、interleave packing 与共享 `MeshGPU`，不强迫上游公开工厂接受其本来不接受的 glTF union。

`Renderable` 增加 mesh features 与 primitive state。variant/cache key 覆盖 tangent、UV2、vertex color、flat normal、thin matrix/color、topology、strip index format、negative winding、interleave packing 和原有 material/scene/target 维度；pipeline 不再固定 triangle-list/ccw，points/lines 关闭 culling，strip 设置正确 index format。

### 3. PBR 与纹理材质语义

PBR 新增 `occlusion_strength` / `occlusion_tex_coord` / `occlusion_texture` / `enable_specular_aa` / `name` 及内部 `_uv2_mask` / `_unlit` / `_unlit_color`。`PBR_HAS_OCCLUSION` 按上游 strength 规则计算，不再无条件开启；无独立 occlusion 时仍从 ORM.r 读取，独立 occlusion 在 UV2 或独立 transform 时新增采样路径。

normal map 在非实例且有 tangent 时使用 vertex TBN；无 tangent 或 thin instance 使用 cotangent frame。specular AA 写入上游 `AA_factor_x/y` 并同时影响 direct/IBL roughness；unlit fragment 按真实上游 composer 顺序覆盖 lit/IBL color，后续 output/image-processing 顺序由逐字节黄金锁定，不依据注释猜行为。

`Texture2D` wrapper 增加 transform 与 texCoord 元数据。`clone_texture_2d` 在保留现有具名参数的基础上支持内部 `_hasTx` / `_texCoord` 和派生 sampler，GPU texture/view 仍共享，引用计数仍按底层 allocation；同一图片不同 sampler/UV wrapper 不重复上传像素。

glTF sampler 按 33071/33648/repeat、9728/9729 与 9984–9987 映射，非 mip min filter 设置 `lodMaxClamp=0`，只有 mag/min/mip 全 linear 且非 mip0-only 时 `maxAnisotropy=4`，其余为 1。默认 repeat/linear 路径复用共享 sampler。

### 4. 图片、材质转换与常用扩展

`web` 把纯 `GltfImageRequest` 解析为 `@gpu.ExternalImageSource` 或已经上传的 KTX2 `Texture2D`，再交给 `gltf` 做同步材质/Mesh 装配。每次 load 维护 image-by-index、bitmap+sRGB+ sampler、material-by-index 与 KTX2-by-texture/colorspace cache；所有 cache 都只在本 load 存活，失败可整体清理，不引入全局模型缓存。

factor-only baseColor 使用上游 linear→sRGB byte 的 1×1 sRGB texture，ORM 使用 `[255, roughnessByte, metallicByte, 255]` 的 1×1 linear texture。存在 core image 时 RGB factor 走 baseColorFactor，BLEND/MASK 的 factor alpha 写 material alpha；emissiveFactor 按“全零无效果、有 texture 时全一可省略、无 texture 时全一仍是真实 white emissive”规则调用 setter。

MR 与 occlusion 指向不同图片时在 `web` 用 OffscreenCanvas 按上游把 occlusion.R 合成进 MR.R，再由纯层按 metallicRoughness textureInfo 包装。共享图片但 occlusion 具有不同 textureInfo/transform 时不复制 GPU image，只增加独立 wrapper 与 occlusion sampling。

`KHR_texture_basisu` 在 core image 解析前剥离 KTX2 slots，避免把 KTX2 bytes 送进 PNG decoder；每 slot 走 S5 decoder/upload，sRGB 与 mips 保持正确。分离 KTX2 ORM 需要合成时复用同一 decoder 的 RGBA 结果生成临时 bitmap，不复制 decoder glue，也不请求第二套 transcoder。

`EXT_texture_webp` 只重定向 texture image source；`KHR_materials_emissive_strength` 在核心 emissive setter 前乘 strength 并取得优先级；`set_pbr_unlit` 设置 unlit 状态与可选 linear tint。每个特性仍有独立 WGSL/UBO/像素证据，不用“加载成功”代替材质正确。

### 5. 层级、AssetContainer 与 punctual lights

`NodeState` 增加可选 raw local matrix 与锁定状态，`create_scene_node_from_matrix` 返回 `TransformNode`，按上游可选 translation/rotation/scale 填充 TRS 展示值；raw matrix 存在时 world matrix 以它为准。属性式 `set_parent` 不改变 raw matrix，未来自由函数 `setParent` 的转换语义仍不在本阶段。

loader 为每个可达 glTF node 建 `TransformNode`，mesh primitives 作为其 Mesh children，默认 scene roots 挂到 scaling `(-1,1,1)` 的 `__root__`。负 determinant 按预计算 node world 判断 winding，Mesh bounds 保持 object-local，避免二次变换。

`AssetContainer.entities` 以 root 为首，随后为 punctual lights。灯光优先 parent 到对应 source node，局部位置为原点、方向为 -Z；point/directional/spot 复用现有 Light 类型，颜色同时写 diffuse/specular，range/cone/intensity 按上游，注册前按实际引用数提高全局 `max_lights`。

`add_to_scene(Container)` 顺序展开 entities，`remove_from_scene(Container)` 对称撤销；`get_container_meshes` 遍历 root 树并按 mesh id 去重。AssetContainer 本阶段只有 entities 与内部资源所有权数据，animation/camera/variants/XMP 等字段继续 deferred。

### 6. 共享几何与 submit-fence 退役

`MeshGpu` 持有隐含 1 的 ref count；loader 为每个额外活动 owner retain，Mesh 本身仍独立。释放时按 GPU buffer identity 去重，避免 interleave 中同一 buffer 同时出现在多个属性槽而被多次 destroy；index 与独有 attributes 只在最后 owner 释放时销毁。

每个 Mesh 记录内部 scene-id 所有权集，不保存 SceneContext 引用。重复 add 同一 scene 不增加所有权，跨 scene add 增加独立场景所有权；非最后 remove 不 dispose 且可重新 add，最后 remove/dispose 标记 mesh retired，之后 add 继续抛上游 916。

remove/rebuild 同步移除 scene lists、renderables、bindings 和 CPU owner，再把 geometry/thin buffer destruction 作为一个批次放进 engine retirement queue。批次在一次后续 `queue.submit` 后通过现有纯契约 `queue.on_submitted_work_done` 执行；mock 可显式控制完成与失败。

`render_frame` 在 submit 后触发 retirement flush，即便没有 rendering context 也处理已提交/停止场景的队列。`web.stop_engine` 通过 `moonkit/js` 的 microtask 桥在当帧 submission 之后 flush；`dispose_engine` 在其他 disposables、sampler cache 与 device.destroy 前同步执行 pending 和 in-flight 批次，失败只记录并继续。

### 7. Thin instances 与动态 draw count

`ThinInstanceData` 保存 `FixedArray[Double]` matrices、count/capacity、独立 matrix/color versions、dirty ranges、可选 colors、GPU buffers 与 indirect args。公开只暴露上游 `matrices/count/colors` 对应的读写能力，GPU/version/capacity 等字段保持内部实现细节。

bulk set 替换 slab 与 capacity；add 从 16 起按 2 倍增长；set matrix/color 只标脏对应 instance；remove 按上游 swap-remove；flush 标脏当前 active matrix range。count-only convenience path 标脏 `[0,count)`，fixed-pool draw-count path 不标脏 matrix/color，且要求初次完整同步已完成。

matrix buffer 始终带 VERTEX/COPY_DST/STORAGE 以便后续 picking，color buffer 在非 culling 下无需 STORAGE。容量不足时才重建，重建与替换 buffer 走退役队列；每帧 update 只上传 dirty span，draw 绑定四个 `float32x4` matrix rows 与可选一个 `float32x4` color。

直接 draw 使用 `draw_indexed(indexCount, count)`。首次 count 改变或预先调用 dynamic-count enabler 时创建并上传 20-byte `[indexCount, instanceCount, firstIndex, baseVertex, firstInstance]`，随后仅 count/geometry snapshot 变化时更新 args 并走 `draw_indexed_indirect`，不随 count 重建 matrix buffer。

instanceColor 在 composer 的上游 slot 中乘入 baseColor.rgb 与 alpha。Standard 的 transparent/order/pipeline 同时检查 `mesh.has_vertex_alpha` 和颜色路径，PBR 不因 instanceColor 自动改变材质透明资格；两者的 blend 判定与对应黄金/浏览器用例保持一致。

`EXT_mesh_gpu_instancing` 逐 instance 以 T·R·S 组成 local matrix，缺省属性分别为单位 translation/rotation/scale，属性 count 不一致或全缺省为零时按上游处理。矩阵不预乘 node world，渲染时由 mesh hierarchy 再组合；同一 node 的 primitives 共享 CPU slab，但各自拥有 GPU sync state。

### 8. demo/05-gltf-viewer

默认模式依次执行 `create_engine` → `load_gltf(BoomBox)` → `add_to_scene(container)` → 复用本地 HDR environment → `create_default_camera` → 添加 hemisphere light → `register_scene` → `attach_control/start_engine`。画面必须能看到 BoomBox 的 baseColor、normal、金属粗糙度和 emissive，而不是仅证明 GLB 返回成功。

实例模式加载合成 EXT_mesh_gpu_instancing GLB，并加入一只 PBR 与一只 Standard 手动 thin-instanced cube；两者使用不同矩阵和 RGBA colors。控件执行单实例 matrix/color 更新、remove/add、count 归零/恢复与 fixed-pool draw-count，验证直接/indirect 两条路径及 world-bounds camera framing。

`#demo05-status`、`#demo05-info`、`#demo05-pixel`、`#demo05-corner`、`#demo05-instances`、`#demo05-hash` 构成 probe DOM 契约。默认与实例模式使用各自 OK 字符串；网络日志只准本地 origin，截图保存 `demo/05-gltf-viewer/screenshot.png` 与 `screenshot-instancing.png`。

## Data & contracts

### 加载入口与 source 映射

```text
GltfSource =
  | Url(String)                 // 上游 string；URL/data:/blob:
  | Bytes(Bytes)                // 上游 ArrayBuffer；必须自包含
  | Blob(@js.JsValue)           // 上游 Blob；只在 web 包出现

load_gltf(
  engine : EngineContext,
  source : GltfSource,
  on_done~ : (AssetContainer) -> Unit,
  on_error~ : (MoonbabyError) -> Unit,
) -> Unit
```

`load_gltf` 位于 `web`，纯包内部入口采用已获取 bytes 与已解析图片，不冒充新的上游公开 loader。HTTP、JSON/GLB、buffer/image decode、KTX2、validation 与 GPU error 统一进入 `on_error`；成功回调只交付完整 container，不先交付半成品再后台补材质。

### AssetContainer、层级与公开 mesh 工厂

```text
AssetContainer {
  entities : Array[SceneEntity]  // S6 public 字段子集；其余上游可选字段 deferred
}

SceneEntity += Container(AssetContainer)

get_container_meshes(container : AssetContainer) -> Array[Mesh]

create_scene_node_from_matrix(
  name : String,
  matrix : @math.Mat4,
  translation? : @math.Vec3,
  rotation? : @math.Quat,
  scale? : @math.Vec3,
) -> TransformNode

create_mesh_from_data(
  engine, name, positions, normals, indices,
  uvs? : FixedArray[Double],
  uvs2? : FixedArray[Double],
  tangents? : FixedArray[Double],
  colors? : FixedArray[Double],
) -> Mesh
```

`TransformNode` 返回类型与上游 `SceneNode` interface 的差异登记。`AssetContainer` 的 animation/camera/variants/XMP/skeleton/flow-graph 字段不属于 S6；`SceneEntity` 仍没有 ShadowGenerator。

### PBR 与纹理新增状态

| 字段/入口 | 语义 |
| --- | --- |
| `occlusion_strength` | 默认按上游 1；无 glTF occlusion 时 loader 写 0，控制 occlusion feature |
| `occlusion_tex_coord` / `occlusion_texture` | 独立 UV2/独立 transform 的 occlusion 采样；共享 ORM 时不复制 GPU image |
| `enable_specular_aa` | glTF 默认 true，写上游 AA_factor_x/y |
| `set_pbr_unlit(props, unlit_color?)` | 设置 unlit 与可选 linear RGB tint，公开对应上游 setter |
| `_uv2_mask` | baseColor/ORM/normal/emissive/occlusion 各 bit 选择 TEXCOORD_1 |
| `Texture2D._has_tx` / `_tex_coord` | clone wrapper 的 transform 存在性与 UV set，不改变底层 texture identity |

高级 PBR 字段仍按 DIV-086 子集记录；新增字段不意味着 clearcoat/transmission 等能力同时开放。

### Thin instances 公开入口

```text
set_thin_instances(mesh, matrices : FixedArray[Double], count : Int32) -> Unit
set_thin_instance_count(mesh, count : Int32) -> Unit
set_thin_instance_draw_count(mesh, count : Int32) -> Unit raise MoonbabyError
enable_thin_instance_dynamic_draw_count(mesh) -> Unit raise MoonbabyError
add_thin_instance(mesh, matrix : @math.Mat4) -> Int32
set_thin_instance_matrix(mesh, index : Int32, matrix : @math.Mat4) -> Unit
remove_thin_instance(mesh, index : Int32) -> Unit
flush_thin_instances(mesh) -> Unit
set_thin_instance_colors(mesh, colors : FixedArray[Double]) -> Unit
set_thin_instance_color(mesh, index : Int32, r : Double, g : Double, b : Double, a : Double) -> Unit
enable_thin_instance_world_bounds(mesh) -> Unit raise MoonbabyError
```

`ThinInstanceData` 公开 `matrices/count/colors` 的对应访问；Float32Array/Float64Array 统一映射为 `FixedArray[Double]`。GPU handles、version、capacity、dirty range、indirect args 与 ownership 是内部字段。GPU culling/LOD API 继续 `deferred`，不在该 struct 上伪造字段后再忽略。

`Mesh::set_has_vertex_alpha` / `Mesh::has_vertex_alpha` 对应上游公开 property 的写读，默认 false；该 setter/getter 是属性映射，不伪装成新的上游自由函数。

### 支持、静态 fallback 与错误矩阵

| 输入类别 | S6 行为 |
| --- | --- |
| 本 spec In 的核心/扩展 | 完整加载、渲染与测试 |
| animation channels | 静态 node TRS，container 不含 animationGroups，登记 S8 差异 |
| skin/JOINTS/WEIGHTS、morph targets | 静态 base geometry，不执行 deformation，登记 S8 差异 |
| 未实现的可选高级材质扩展 | core-material fallback + `console.warn`，不声称支持 |
| `extensionsRequired` 含未实现能力 | `on_error Unsupported`，不返回半成品 |
| Draco/meshopt/quantization（无论 required 与否） | `on_error Unsupported`，不误读压缩/量化 bytes |
| LINE_LOOP、TRIANGLE_FAN | `on_error Unsupported` |
| malformed GLB/accessor/image、baseless relative URI | 带具体路径/索引的 `on_error`，清理已产生资源 |

### 差异与 parity 更新

DIV-031/032 增加 Container 与 container add/remove；DIV-033/036 在跨场景与 fence 证据闭环后退役。DIV-044/045 更新完整 attributes、thin state、`has_vertex_alpha`、index format 与仍有字段子集；DIV-080 增加 `_hasTx` / `_tex_coord` / 派生 sampler；DIV-086 更新 occlusion/specularAA/unlit 子集；DIV-076 改为 deliberate safety difference。

新差异从 DIV-125 起顺序分配，至少覆盖：`GltfSource` union→enum、Promise→callback、`AssetContainer` 字段子集、typed arrays→`FixedArray`、`createSceneNodeFromMatrix` 返回 `TransformNode`、静态 animation/skin/morph fallback、扩展支持子集与 Unsupported 策略、ThinInstanceData 内部状态/typed-array 映射、无 culling/LOD、纯 `gltf` + `web` 分层，以及更严格的 malformed-input 错误包装。

`tools/parity-evidence.txt` 为 `loadGltf`、`AssetContainer`、`getContainerMeshes`、`createSceneNodeFromMatrix`、`createMeshFromData`、`setPbrUnlit`、`ThinInstanceData` 和本阶段全部 thin 函数添加具体测试证据并重新生成 `docs/parity.md`。有字段/返回/支持范围差异的符号必须保持 `partial`，GPU culling/LOD、动画、压缩与高级扩展继续 `deferred`。

### demo DOM 契约

| 元素 | 默认模式 | 实例模式 |
| --- | --- | --- |
| `#demo05-status` | `MOONBABY_DEMO05_OK` / `MOONBABY_DEMO05_FAIL <原因>` | `MOONBABY_DEMO05_INSTANCING_OK` / 同一 FAIL 前缀 |
| `#demo05-info` | mesh/primitive/vertex/index/texture 数量与源文件标识 | EXT 实例数、手动 PBR/Standard 实例数、direct/indirect 状态 |
| `#demo05-pixel` | BoomBox 主体固定采样 | 实例网格固定采样 |
| `#demo05-corner` | 背景固定采样 | 背景固定采样 |
| `#demo05-instances` | `1` | 当前 active count 与更新后的单实例 matrix/color 摘要 |
| `#demo05-hash` | 整帧 FNV-1a；拖拽后改变 | 整帧 FNV-1a；实例编辑/拖拽后改变 |

## Files

| 文件/目录 | 职责 |
| --- | --- |
| `moonbaby/gltf/`（新，纯） | `moon.pkg`、文档类型、GLB/JSON parser、buffer 合并、accessor/sparse、URI 数据模型与错误 |
| `moonbaby/gltf/geometry*.mbt`（新） | tight/interleaved geometry、normal/index/color/UV 转换、AABB、primitive state 与共享 MeshGPU 构建 |
| `moonbaby/gltf/material*.mbt`（新） | 核心材质 IR、factor textures、sampler/wrapper、ORM 与常用材质扩展装配 |
| `moonbaby/gltf/hierarchy*.mbt`（新） | active scene、matrix/TRS hierarchy、punctual lights、visibility、EXT instance matrices |
| `moonbaby/gltf/asset_builder*.mbt`（新） | 已解析图片到 `AssetContainer` 的同步装配、per-load cache、失败资源回滚 |
| `moonbaby/core/mesh.mbt`、`mesh_geometry.mbt`（新） | 完整公开 mesh 工厂、扩展 MeshGpu、共享/interleaved buffer 与唯一释放 |
| `moonbaby/core/node.mbt` | raw local matrix、`create_scene_node_from_matrix` 与层级行为 |
| `moonbaby/core/asset_container.mbt`（新） | AssetContainer、Container add/remove、`get_container_meshes` |
| `moonbaby/core/scene.mbt`、`renderable.mbt` | mesh scene ownership、mesh/primitive features、同步摘除与 variant key |
| `moonbaby/core/gpu_retirement.mbt`（新） | pending/in-flight batches、submit fence、同步 drain 与错误隔离 |
| `moonbaby/core/engine.mbt`、`render.mbt` | engine retirement 状态、submit/no-context flush、dispose drain |
| `moonbaby/core/thin_instance*.mbt`（新） | CPU/GPU thin state、dirty sync、direct/indirect draw、world bounds |
| `moonbaby/core/render_task.mbt`、`uniforms.mbt` | 扩展 vertex layouts/primitive state、实例绑定/draw、资源重建与释放 |
| `moonbaby/core/camera.mbt`（或 `scene.mbt`）与 `scene_environment.mbt` | 共用 world-AABB accumulator，接入 thin world bounds |
| `moonbaby/material/pbr*.mbt`、`standard_shader.mbt`、`flags.mbt` | tangent/flat/UV2/colors/specAA/unlit/occlusion/thin WGSL、features 与 UBO writers |
| `moonbaby/material/thin_instance_shader.mbt`（新） | Standard/PBR 共用 instance matrix/color fragment 与 vertex layouts |
| `moonbaby/texture/types.mbt`、`texture.mbt`、`sampler.mbt` | wrapper metadata、派生 sampler/clone、引用计数兼容 |
| `moonbaby/web/gltf_dom.mbt`、`gltf_image_dom.mbt`（新） | source/fetch/URI、ImageBitmap、join-owned 多请求、Canvas2D ORM、回调与错误 |
| `moonbaby/web/ktx2_decoder_dom.mbt`、`loader_ffi.mbt` | 复用真实 decoder，补 glTF 所需最小 Blob/bytes/microtask/Canvas FFI，不复制解码器 |
| `moonkit/js/` | 仅增加通用 microtask/二进制薄桥（若现有桥不足）；不得出现 glTF/渲染逻辑或反向依赖 |
| `demo/05-gltf-viewer/`（新） | `moon.mod`、main、index.html、README、两张截图与默认/实例 DOM 契约 |
| `demo/assets/gltf/`（新） | BoomBox、确定性 core/material/instancing/external/error fixtures、来源/许可/SHA256 |
| `tools/gen_gltf_fixtures.mjs`（新） | 确定性 glTF/GLB/PNG/WebP/KTX2/外部 buffer fixture 生成；复用 S5 PNG/KTX2 helper |
| `tools/gen_gltf_goldens.mjs`、`tools/gltf_golden_generator_test.mjs`（新） | 上游 CPU/WGSL/layout/调用黄金、版本/case 消费与负向测试 |
| `tools/gen_shader_goldens.mjs`、`tools/shader_golden_generator_test.mjs` | 新增 PBR/Standard/thin/mesh-feature shader cases 与全部消费校验 |
| `tools/fetch_demo_assets.sh`、`tools/check_demo_assets.sh` | 固定 commit 拉取/校验 BoomBox；CI 只读本地资产 |
| `tools/build_demo_site.sh`、`tools/check_demo.sh`、`tools/ci.sh` | 注册 demo05 两模式、生成物与资产门、真实 decoder/零外网验收 |
| `tools/check_pure_layers.sh`、`moon.work` | 新纯包 gltf 与 demo05 纳入构建、wasm-gc 与边界门 |
| `docs/divergences.md`、`tools/parity-evidence.txt`、`docs/parity.md` | 差异先行、上游公开 evidence 与生成清单 |
| `docs/demos.md`、`docs/toolkit.md`、README 英中 | demo05、loader/thin 用法与新增通用工具（若有） |
| `moonbaby/PORTING.md`、`skills/moonbaby/SKILL.md` | source/callback/typed-array/container/thin 映射、支持矩阵与排障 |
| `specs/PLAN.md`、`.agents/memory/*`、`.agents/implementations/` | 仅在实现验收后更新阶段状态、架构决策与 change record |

## Milestones

### M1 纯文档/accessor 与 fixture/黄金基线

落地 `moonbaby/gltf`、GLB/JSON/multi-buffer、sparse/accessor/interleave 数据模型、URI 规则、确定性 fixture 生成与上游 CPU 黄金；接好纯层与生成门。

验收：全部合法/非法 GLB/accessor/sparse/stride cases 通过，CPU 数值与上游黄金逐项一致；外部多 buffer 对齐、baseless error、index/color/UV 转换和 AABB 正确；新包 wasm-gc、纯层门与 100% 分支覆盖通过。

### M2 Mesh 与 PBR/Standard 渲染前置能力

扩展 MeshGpu、`create_mesh_from_data`、interleaved vertex layouts、primitive state，以及 PBR tangent/flat/UV2/colors/specAA/unlit/occlusion 和 texture wrapper；生成并消费全部 WGSL/UBO/pipeline 黄金。

验收：S4/S5 旧黄金不漂移，新黄金逐字节/结构一致；u16/u32、strip/topology/winding、tangent/cotangent、flat normal、独立 occlusion 与 sampler/LOD clamp 都有 mock 证据；既有 smoke 与 demo01–04 不回归。

### M3 AssetContainer、共享几何与退役生命周期

实现 matrix 节点、Container add/remove/get meshes、重复 primitive 共享、跨场景 ownership 和 submit-fence retirement，接入 render/stop/dispose。

验收：同 primitive 只上传一次且 node 层级各自正确；移除一个 owner 不破坏 sibling，最后 owner 才在 fence 后销毁；interleave buffer 不 double-destroy，重复 remove/dispose 幂等，非最后 remove 可 re-add、最后 remove 抛 916；mid-frame remove 不在 submit 前 destroy，无 context/stop/dispose 都能清理。

### M4 核心 load_gltf 与材质/层级闭环

实现 URL/Bytes/Blob、图片并发、核心 metallic-roughness、缓存、default scene hierarchy、失败回滚和第一个端到端 GLB/glTF 加载。

验收：BoomBox 结构为 1 个活动 mesh primitive、3,575 vertices、18,108 indices、tangent+UV 与 4 张 2048² texture；factor-only、外部多 buffer、raw self-contained、baseless-relative、图片/HTTP/GPU 失败均有明确结果且无资源泄漏；成功 callback 前实体完整。

### M5 常用扩展逐项闭环

实现 texture_transform/webp/basisu、emissive_strength、unlit、punctual lights、node_visibility 与独立 ORM；真实 KTX2 decoder 和全部二级资源保持本地。

验收：每个扩展都有独立 WGSL/UBO/结构或像素断言；UV2 override、独立 occlusion transform、sampler、emissive precedence、unlit output、light parenting/max_lights、visibility cascade 正确；basisu 默认 caps 与合成 ORM 路径执行真实 decoder，失败可重试且无未处理 rejection。

### M6 完整非 culling thin instances 与 EXT_mesh_gpu_instancing

实现全部选定 thin API、matrix/color dirty sync、direct/indirect、world bounds、Standard/PBR fragment 与 EXT 扩展，完成实例模式场景。

验收：add/update/remove/flush/color/count 全分支通过；dirty bytes、容量增长、buffer 退役、count 0↔N、未同步 draw-count error、20-byte args 与 indirect 状态准确；EXT 缺省 TRS/count mismatch/多 primitive 共享 slab 正确，default camera 覆盖全部活动实例，一次 draw 绘制整个实例集合。

### M7 demo05、清单与整阶段收口

完成 BoomBox/实例两模式、交互、截图、README 与全部文档，更新三张清单、差异、PORTING、skill、架构记忆和 change record；按项目约定本地 commit，不 push。

验收：干净工作区完整 `tools/ci.sh` 与生成物复现无 diff，全部库包 100% 分支覆盖；smoke、demo01–04 与 demo05 两模式真实 Chrome 全绿且零外网；人工能辨认 BoomBox 材质和实例 matrix/color/count 变化，差异表不夸大动画/culling/高级扩展能力。

## Verification

```bash
tools/ci.sh

moon test --target js --deny-warn
moon test --target wasm-gc --deny-warn moonbaby/math moonbaby/gpu moonbaby/gpu/mock moonbaby/mesh moonbaby/shader moonbaby/material moonbaby/texture moonbaby/core moonbaby/environment moonbaby/gltf
tools/check_pure_layers.sh
tools/check_coverage.sh

node --test tools/shader_golden_generator_test.mjs
node --test tools/gltf_golden_generator_test.mjs
node tools/gen_shader_goldens.mjs
node tools/gen_gltf_goldens.mjs
node tools/gen_gltf_fixtures.mjs
git diff --exit-code -- moonbaby/shader moonbaby/material moonbaby/gltf demo/assets/gltf

tools/check_demo_assets.sh
tools/fetch_upstream.sh && moon run --target native tools/parity.mbtx
git diff --exit-code -- docs/parity.md

tools/build_demo_site.sh
tools/smoke_chrome.sh
tools/check_demo.sh
tools/check_demo.sh 05-gltf-viewer
```

自动测试必须逐项证明：

- GLB/JSON、multi-buffer、sparse、accessor、interleave、URI 与全部成功/错误分支覆盖；CPU 黄金来自 pinned 上游，不用自写镜像实现生成预期。
- interleave 同 bufferView 只上传一次、bind offset 为 0、attribute stride/offset 正确；tight fallback、normalized UV/color、u16/u32 与 non-indexed 路径都有描述符断言。
- PBR tangent/flat/specAA/unlit/UV2/occlusion、primitive topology/winding 与 Standard/PBR thin WGSL 逐字节一致，UBO offsets/bytes、BGL、vertex layouts 和 blend/cull/strip 状态结构一致。
- 材质 factor、alphaMode、emissive precedence、sampler LOD clamp、独立 ORM/occlusion 与各常用扩展都有独立 case；case id 唯一且全部消费。
- 重复 primitive 的 geometry refcount、跨场景所有权、interleave 唯一释放、mid-frame retirement、fence rejection、stop/no-context/dispose drain 不多不少；重复 remove/dispose 不 double-free。
- thin matrix/color 只上传 dirty span，动态 count 不重分 matrix buffer，direct→indirect 与 0↔N 转换正确；未同步 fixed-pool draw-count 被拒绝，world bounds 忽略 parked instances；Standard 的 `has_vertex_alpha` 与 PBR 材质透明资格分别正确，instanceColor.a 不被错误 pipeline 吞掉。
- URL/Bytes/Blob、data URI、外部图片/buffer、baseless error 与多次失败重试均验证；并发图片失败观察所有 rejection、关闭所有已解码/晚到 ImageBitmap，并释放已上传 texture/geometry。
- KHR_basisu 使用真实本地 decoder，不用假 decoded mips 替代；所有 decoder JS/WASM、模型、图片与环境请求只命中本地 origin。
- demo01–04 的既有 DOM 契约保持有效，demo05 两模式使用自己的像素/实例/hash 断言；不得通过批量 `#coverage.skip`、跳过真实 decoder 或放宽旧像素阈值换通过。

人工验收逐项确认：

- BoomBox 的形体、baseColor、normal、金属/粗糙度与发光面板正确，轨道交互正常，没有因 RH→LH 或 winding 导致的反面/黑面。
- 实例模式的整个网格可见且被相机完整框住，PBR/Standard 实例 transform 与颜色不同；编辑单实例、remove/add、count 归零/恢复后画面与 DOM 摘要同步。
- `.gltf` 外部资源、raw GLB、KHR_basisu 和错误页面都给出明确结果；断网时全部 demo 与测试仍可运行。
- `docs/divergences.md` 对静态 animation/skin/morph、可选扩展 fallback、无 culling/LOD、source/callback/typed-array 映射的描述与实际一致。

## Risks

- **glTF parser、PBR variant、interleave、thin instances 与生命周期同时改动，最容易出现“能加载但画面/所有权错误”。** 缓解：按 M1 数据、M2 渲染、M3 生命周期、M4 核心 loader、M5 扩展、M6 实例、M7 demo 的顺序收口；每一步跑上游黄金与全部旧 demo，不在最后一次性拼接。
- **动态 vertex layout、topology 与 instance attributes 容易造成 stale pipeline、错误槽位或 SwiftShader 才暴露的 WGSL 问题。** 缓解：variant key 纳入全部 mesh/primitive/packing 维度，mock 核对 descriptor 与 bind 顺序，真实 Chrome 覆盖 BoomBox tangent、合成 interleave/topology 和 Standard/PBR 实例，不仅检查字符串或调用日志。
- **并发图片/KTX2、共享几何与 fence 退役叠加，容易产生晚到 bitmap、double-free 或仍在 submit 中销毁。** 缓解：统一 per-load join-owned 状态机与失败回滚，MeshGPU 按 owner retain/release，buffer identity 去重，所有替换走 make-before-break + retirement；用可控 mock fence、真实 KTX2 与 mid-frame 浏览器测试交叉验收。

## Open questions

无。glTF 扩展边界、thin instances 层级、共享几何/退役生命周期和 demo 资产已由崔总确认；包分层、source/callback 映射、静态 fallback、Unsupported 策略、黄金与离线验收方式均可从现有代码和 pinned 上游直接确定。
