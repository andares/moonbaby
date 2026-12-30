# SPEC: S5 环境 / IBL / 纹理变体（demo/04-environment）

> 状态：实现完成、自动验证通过，待人工验收（2026-12-30）。基线固定为 `@babylonjs/lite@1.48.0`。S5 是阶段计划里的第六个阶段（S0 骨架 → S1 math + gpu → S2 核心闭环 → S3 几何/纹理/Standard → S4 PBR + composer → **S5 环境 / IBL / 纹理变体**）。本 spec 只定义本阶段，不提前实施。

## Context

S4 已交付直接光 PBR、上游 WGSL composer、完整 368-byte SceneUniforms 布局和场景构建主干，`demo/01-clear`、`demo/02-lit-sphere`、`demo/03-pbr-sphere` 均通过真实 Chrome 检查。当前 PBR 的 `environmentIntensity` 只有字段，SH、环境旋转和 BRDF 相关 UBO 槽位仍写默认值，金属球的反射只能来自 punctual lights，没有环境漫反射或环境镜面反射。

上游 1.48.0 的 HDR 路径不是一张 cube texture 加一个采样语句：它包含 RGBE/RLE 解析、二阶 SH、equirect→cube、逐 mip GGX 预过滤和 256×256 BRDF split-sum LUT。`.env` 则是另一套 RGBD cubemap + BRDF PNG 解码路径。两条路径最终都产出 `EnvironmentTextures`，并分别修改 scene image processing；S5 必须完整接上这些阶段以及后续 PBR fragment、bind-group、背景 renderable 和生命周期，不能只实现 URL loader 名称。

现有 `gpu` 契约已经有 compute pipeline、2d-array storage texture、cube view、`rgba16float` / `rgba32float` 和纹理复制操作，`shader` composer 已能表达 cube binding，`texture` 已有 sampler pool 和 blit mipmap。需要新增的是环境资源与解析、逐面 mipmap、GGX 预过滤、PBR 环境 fragment、背景 draw 类型和浏览器加载边界，不需要另写一套 WebGPU 绑定。

本地上游工作树由 `git describe` 显示为 `npm-lite-gl-v1.30.0`，但复核后 `npm-lite-gl-v1.30.0` 与 `npm-lite-v1.48.0` 指向同一 commit `c0f7468e`，源码内容没有偏离基线。调研和黄金仍以 pinned `.repos/@babylonjs/lite` 与该 tag 为准，不切换工作树，也不采用 babylite skill 中已过时的细节（例如旧快照把 `brdfUrl` 写成必填，而 1.48.0 已有内置默认 LUT）。

## Goal

交付可离线复现的 HDR/.env 环境加载与 IBL 渲染闭环：纯 MoonBit 完成 HDR/RGBE、SH、`.env` manifest 与 KTX1 容器解析，GPU 完成 equirect→cubemap、GGX 预过滤、BRDF LUT、RGBD 解码和逐面 mipmap；PBR 正确使用 SH irradiance、预过滤 radiance、BRDF、occlusion、环境强度与环境旋转。

交付实体/HDR 天空盒与六面 Standard 天空盒/反射、基础 image processing、环境 blur/rotation，以及普通纹理、KTX1 和 KTX2 2D 主线程加载。`demo/04-environment` 用随仓的 CC0 实景 HDR 展示真实环境反射和天空盒，并用合成 `.env`、六面 cube 与 KTX 样例做真实 Chrome 验收；所有测试和 demo 运行时不访问网络。

## Scope

### In

新增纯包 `moonbaby/environment`，实现 HDR/RGBE flat + new-RLE 解析、SH→polynomial→pre-scaled harmonics、`.env` 二进制/manifest 解析、HDR GPU 管线和 RGBD GPU 解码。该包可以依赖 `core` / `texture` / `gpu` / `math` / `shader`，但不依赖 DOM、Promise 或 JS 后端。

扩展 `moonbaby/texture`：新增契约型 `CubeTexture` 与 `EnvironmentTextures`、逐面 mipmap、bilinear/trilinear sampler helper、GGX `prefilter_cube_texture` / `dispose_prefiltered_cube_texture`、KTX1 compressed upload 和 KTX2 decoded-mip upload。`CubeTexture` 保留尺寸、mip 数、格式和 usage 等预过滤所需元数据，但对外不暴露上游私有 `_texture` 形状。

扩展 `moonbaby/material`：加入上游 IBL fragment、scene feature bits、默认 Standard tone mapping WGSL 和 Standard cube reflection fragment；新增 `set_standard_reflection_cube_texture` / `get_standard_reflection_cube_texture` 与 `reflection_level`，保持现有显式 dirty/rebuild 语义。

扩展 `moonbaby/core`：scene environment、image processing、environment rotation/blur、scene UBO contributor、PBR 环境 bindings、内部背景 renderable/draw 类型、deferred background builders 和资源释放。新增 `set_scene_image_processing` 的当前子集，以及 `set_environment_rotation` / `set_environment_lighting_rotation` / `set_environment_skybox_rotation` / `set_environment_blur`。

实现两类环境背景：默认 solid-color skybox 与复用 specular cubemap 的 HDR skybox；实现 scene-bounds sizing、order 0、reverse-Z/depth-write/MSAA 行为和 HDR exposure/gamma/contrast。另实现 `load_skybox` 的六面 LDR cubemap 天空盒与 Standard 材质 cube reflection，不把背景伪装成一个普通 PBR mesh。

扩展 `moonbaby/web` 作为 URL / DOM / Promise 边界：`load_texture_2d`、`load_ktx_texture_2d`、`load_ktx2_texture_2d`、`load_cube_texture`、`load_hdr_environment`、`load_environment`、`load_skybox`、`set_ktx2_decoder_url`。公开 Promise 入口继续映射为 `on_done~` / `on_error~`；纯 GPU/解析工作委托给 `texture` / `environment` / `core`。

KTX2 采用 **2D 主线程完整路径**：按 device compression caps 选择 BC/ETC2/ASTC 或 RGBA，保留 authored mip chain，支持 RGBA8/R8/RG8 uncompressed 与上游 compressed format map、sRGB 格式映射、错误处理和自托管 decoder/transcoder URL。默认 URL 保持上游 `v9.32.1`；测试与 demo 通过 override 使用随仓的 decoder 资产，不在运行时访问 CDN。

新增可复现测试资产与黄金：合成 flat/RLE HDR、RGBD `.env`、六面 PNG、BC1 KTX1、UASTC KTX2、默认 BRDF PNG bytes；由 pinned 上游真实 JS 产生 CPU 数值与 WGSL 黄金。真实 KTX2 验收必须执行上游 decoder，不能用注入的假 decoded mips 代替。

新增 `demo/04-environment`：主页面使用 Poly Haven `studio_small_09` 1K HDR（CC0），展示 IBL-only 的金属/粗糙度球与 HDR 天空盒；附加 `.env` 和 Standard cube 模式，以及 KTX 自测模式。保留轨道交互、固定像素采样与整帧 hash，截图存 `demo/04-environment/screenshot.png`。

### Out

不实现 `loadDdsEnvironment`、DDS cubemap/skybox、默认 BackgroundMaterial ground、`groundTextureUrl` 的实际地面加载或 Fresnel 地面管线。`loadEnvironment` 的 `.dds` `skyboxUrl` 和 `groundTextureUrl` 必须显式报 Unsupported，不能静默忽略；`skipGround` 可以保留为兼容字段，但本阶段两种取值都不创建 ground。

不实现 KTX2 `Texture2DArray`、多文件 array、`createTexture2DArrayFromKtx2`、worker decoding pool、`enableKtx2WorkerDecoding` 或其生命周期。S6 glTF 的 `KHR_texture_basisu` 复用本阶段 2D decoder/upload，不提前实现 glTF。

不实现 local cubemap/probe：`setPbrEnvironment`、`setPbrLocalEnvironment`、probe set/grid、parallax correction 全部排除。普通 scene IBL 不借道 `setPbrEnvironment`，因为上游该入口属于 local-cubemap override。

不实现 PBR skybox material mode（`setPbrSkybox` / `isPbrSkybox`）；本阶段的 HDR 背景走上游专用 background renderable。也不实现 `buildDdsSkyboxRenderable`、procedural sky、screen-space reflection 或 environment specular geometry output。

不实现 ACES/Neutral/custom ToneMapping、post-process image-processing task、fog 或 clip plane。本阶段只支持上游默认 Standard exponential tone mapping 及 exposure/contrast/toneMappingEnabled；`ImageProcessingConfig` / `ImageProcessingUpdate` 的算法字段差异必须登记。

不扩展高级 PBR：specular-glossiness、独立 occlusion/UV2、bent normal、lightmap、specular AA、reflectance extensions、clearcoat、sheen、anisotropy、subsurface、transmission/refraction、parallax、iridescence、plugins、stencil 和 MaterialView 仍不在本阶段。

不实现 glTF、阴影、picking、动画、thin instances、native 后端、npm/facade 发布、device-lost recovery、KTX2 多线程、跨后端像素一致门，也不追求本阶段之外的全部 parity 数字。

## Decisions

- **D1（既有硬规则）**：公开 API 的名字、参数顺序、可选参数、默认值和调用前置条件按上游 1.48.0 机械映射；内部文件与包组织可调整。公开差异先登记 `docs/divergences.md`，再写实现和 parity evidence。
- **D2（崔总，本 spec 问答）**：KTX2 只做 2D 主线程完整路径；2D-array 与 worker pool 明确 Out。S6 复用同一 2D 路径，不在 S5 再复制 decoder glue。
- **D3（崔总，本 spec 问答）**：环境范围为完整 HDR/.env、SH/BRDF/预过滤、PBR IBL、solid/HDR 天空盒、六面 Standard 天空盒与反射、rotation/blur；DDS 和默认 ground 明确 Out。
- **D4（崔总，本 spec 问答）**：测试资产用本地生成的确定性小样本，demo 使用随仓 CC0 实景 HDR；CI 与 demo 不联网，不为本阶段再建上游同场景像素对照 harness。
- **D5**：`.env` 与 HDR 对 image processing 的上游副作用属于加载闭环的一部分。实现默认 Standard tone mapping 和运行时 update 子集，不能把 `.env` 的 `toneMappingEnabled=true` 静默当成无效果。
- **D6**：`EnvironmentTextures` / `CubeTexture` 放在 `texture` 纯包，`core` 只依赖这些资源类型；新 `environment` 包可以依赖 `core`，因此依赖方向保持 `gpu → texture → material → core → environment → web`，不得形成 `core ↔ environment` 循环。
- **D7（沿用既有映射）**：Promise→callback；同步完成的 GPU 提交允许同步触发回调，不引入 `core/async`。需要并发的 `.env` face decode、BRDF decode 和普通纹理 cache 在 `web` 内管理，不把 JS Promise 泄漏进纯包。
- **D8**：demo 实景采用 `studio_small_09_1k.hdr`，官方资产页 https://polyhaven.com/a/studio_small_09 ，许可页 https://polyhaven.com/license 。固定文件大小 1,615,248 bytes 和 MD5 `d5d7eb9d26d341d6aa4d11c1a54fd97c`，随仓提交并保留来源记录。
- **D9**：KTX2 使用真实 `@babylonjs/ktx2decoder@9.32.1` 资产，npm tarball integrity 为 `sha512-IVcVx5wOX/eYNUi/r/D8kivw8mhTwQZOxpEt7mfAS1uBzntTUjJa1MQus2wA+/MjUZwjdtdzXqydvPouP9pQug==`。实现时从固定 tarball 提取所需文件、LICENSE/NOTICE 并记录哈希，测试不依赖 CDN。
- **D10**：黄金不得手抄预期后自证。CPU 数值由 pinned 上游 parser/SH 函数生成；WGSL 与 GPU 调用黄金由上游真实 runtime 配合录制 fake GPU 产生。比较不做 trim、空白归一化或只比较 hash。
- **D11**：测试既覆盖设备选择的压缩格式，也覆盖 `forceRGBA` 的内部解码路径；二者都使用真实 decoder 和真实 GPU upload。没有某种硬件 feature 时按上游能力树 fallback，不把 BC 的成功冒充所有格式成功。

## Approach

### 1. 资源类型、解析与可复现资产

`texture.EnvironmentTextures` 持有 specular cube、BRDF LUT、两个 view、两个 sampler、27-float irradiance polynomial、36-float stride-4 pre-scaled SH、`lodGenerationScale` 和可选 `lodGenerationOffset`。Typed arrays 按既有规则映射为 `FixedArray[Double]`，GPU 对象为 `@gpu` 契约句柄。

`CubeTexture` 是带 opaque 语义的 MoonBit struct，保留 view/sampler 以及尺寸、mip、format、usage 元数据。提供内部构造与只读访问，不让普通 `Texture2D` 误绑到 `texture_cube` slot。预过滤直接使用元数据，不要求 `gpu.Texture` 增加跨后端描述符查询 API。

HDR parser 逐行读取 `#?` signature、FORMAT 和 `-Y h +X w`，实现 new-style 四通道 RLE 与 flat scanline。覆盖零长度 packet、宽度不符、run/literal 越界、截断、非法 signature/format/resolution 和 exponent 0；RGBE 转换使用 `2^(e-136)`。

SH 按上游方向与 solid angle 积分，使用 Double 累加、4096 极值钳制、L0/L1/L2 irradiance scale 和 polynomial 转换，再生成 36-float shader layout。不得把 27-float polynomial 直接当 36-float pre-scaled SH 上传。

`.env` parser 校验 8-byte magic、NUL 结尾 UTF-8 JSON manifest、width、irradiance、specular mip positions/lengths 与 imageType，按 `floor(log2(width)) + 1` 计算 mip 数并切片 face bytes。图片解码在 `web`，manifest/SH 与错误路径在纯包测试。

`tools/gen_environment_goldens.mjs` 从 pinned 上游模块生成 HDR/SH、默认 BRDF bytes 和计算/背景 WGSL 黄金；`tools/gen_environment_fixtures.mjs` 生成小型 HDR、`.env`、cube PNG、BC1 KTX1 与 UASTC KTX2。KTX2 fixture 参考上游 `tests/lite/integration/fixtures/spec-gloss-occlusion-ktx2.ts` 的 8×8 两级 UASTC 构造，保留来源头与确定性字节。

### 2. HDR 与预过滤 GPU 管线

equirect 上传使用 `rgba32float`，RGB 扩展成 RGBA；输出是六层 `rgba16float` 2d-array。compute shader 使用上游 24 个 face corners、`atan2`/`acos`、round/clamp 和 invertY，dispatch `ceil(faceSize/8)² × 6`，临时 equirect texture 与 params buffer 在提交后释放。

`prefilter_cube_texture` 产生同尺寸、完整 mip 的线性 `rgba16float` cube。mip0 在 linear + 同格式 + `COPY_SRC` 时走精确 copy；其余 mip 的 `alpha = min(2^(m/0.8) / size, 1)`，有源 mip 时 512 samples、无源 mip 时 1024 samples。实现上游 Hammersley/reverseBits、GGX importance sampling、PDF LOD 和 gamma decode，逐 mip 创建单级 2d-array storage view。

BRDF LUT 固定 256×256 `rgba16float`，1024 个重要性样本，使用 height-correlated Smith-GGX 与 Schlick split-sum；输出严格是 `vec4(B/N, (A+B)/N, 0, 1)`。pipeline cache 按 device 隔离，device 更换时不得复用旧 pipeline。

`.env` RGBD 解码复用一条 compute pipeline 的 flip/no-flip variants：BRDF PNG 不翻 Y，cubemap face 读时翻 Y；执行 `pow(rgb, 2.2) / max(alpha, 1/255)`，alpha 置 1。逐 face 提交并复制到对应 cube mip，临时输入/输出纹理及时销毁。

逐面 mipmap 在现有 blit generator 上增加可选 `face` 参数：face 缺省时行为完全不变；指定时用 `dimension=2d`、`baseArrayLayer=face`、`arrayLayerCount=1` 的 source/destination views。六面 cube 使用 full mip chain 与 trilinear sampler，BRDF 使用 bilinear sampler。

### 3. PBR IBL 与 scene image processing

`compose_pbr_shader` 增加 scene features 与 tone-mapping 参数，`PBR_HAS_ENV` / `PBR_HAS_TONEMAP` 只存在于 scene features，不混入 material `_renderFeatures`。variant/cache key 同时包含 environment presence 和有效 tone-mapping id；既有无环境黄金必须保持逐字节不变。

IBL fragment 按上游加入 BRDF LUT + sampler 与 cube + sampler 四个 bindings，位于普通材质 bindings 之后、后续 fragment bindings 之前。`core` 按 composer BGL 的真实顺序绑定 `scene.environment`，不能凭当前 S4 binding 数字硬编码。

环境计算实现 `rotateY`、SH irradiance、反射方向、BRDF split-sum、specular occlusion、normal-map horizon occlusion、energy conservation、`specLod = log2(cubemapDim * alphaG) * lodGenerationScale`、`mix(environmentRadiance, environmentIrradiance, alphaG)` 和 direct+IBL 合成。`environmentIntensity` 只缩放环境贡献，direct light 仍由 `directIntensity` 控制；alpha blend 的 luminance 包含 `finalRadianceScaled`。

`SceneContext` 新增当前环境及旋转/blur 状态、`ImageProcessingConfig { exposure=1, contrast=1, toneMappingEnabled=false }`。scene UBO 每帧按需写入 envRotationY、36 个 SH floats、blur/lod offset、exposure/contrast/lod scale/toneMapping flag；environment identity、相机、曝光、对比度和 blur 变化都要使缓存失效。

`.env` 完成后设置 `toneMappingEnabled=true`、`exposure=0.8`、`contrast=1.2`；HDR 设置 `toneMappingEnabled=false`、同样的 exposure/contrast。默认 Standard tone mapping 为 `color *= exposure; color = 1 - exp2(-1.590579 * color)`，启用时替代普通 exposure 语句，不能重复乘曝光。

`set_scene_image_processing` 合并 exposure/contrast/toneMappingEnabled：只改前两者时下一帧 UBO 生效，切换 toneMappingEnabled 时使 PBR variants/draws 失效并重建，完成后 `on_done`。`ImageProcessingUpdate` 只含这三个字段；算法选择留作明确差异，不伪造 ACES/Neutral/custom 支持。

`set_environment_rotation` 同时影响 lighting 与可见 skybox，`set_environment_lighting_rotation` 只影响 lighting，`set_environment_skybox_rotation` 只固定可见 skybox 方向。lighting rotation 动态更新 UBO；`set_environment_rotation` / `set_environment_skybox_rotation` / `set_environment_blur` 的首次调用必须在背景构建前，和上游一样通过 shader patch 选择路径，之后的 blur/lighting rotation 更新无需手工重建。

### 4. 背景与 Standard cube

内部 `Renderable` 改为可区分普通 mesh、solid skybox、HDR skybox 和 Standard cubemap skybox 的 sum model，统一按 order/sequence 稳定排序；普通 mesh 保持 opaque 100 / transparent 150，背景 order 0。不得为了复用 `MeshDraw` 而制造带假材质的 mesh。

scene bounds 使用完整 world matrix 转换 AABB，空场景返回 groundSize 15、skyboxSize 默认 20、root 0；非空时按 diagonal、camera upperRadiusLimit、1.1/1.5 系数和 rootPosition 规则计算。HDR 的显式 `skyboxPosition + skyboxSize` 同时存在时跳过自动 sizing。

solid skybox 使用 8 个位置顶点/36 indices、96-byte mesh UBO、clearColor/primaryColor；HDR skybox 使用相同几何、112-byte UBO 和 specular cube，depth compare `greater-equal`、depth write false、cull back、order 0。HDR skybox 的 exposure/contrast 在 deferred build 时快照，环境 lighting 的 SH 则继续走 scene UBO。

`load_skybox` 通过 `load_cube_texture` 获取六面 LDR cube，复用 `create_box_data(size)` 的 position/normal/index 数据，构建独立 Standard cubemap draw：cull none、反向面可见、depth write true、64-byte world UBO、order 0。六面文件命名为 `_px/_nx/_py/_ny/_pz/_nz + ext`，默认 ext `.jpg`，cache key 为 device + baseUrl + ext，失败要 evict pending entry。

`set_standard_reflection_cube_texture` 写入 material 内部 cube 字段，`reflection_level` 默认 1 并进入 Standard material UBO 的 `rLvl`；feature 变化按既有规则 `rebuild_material`。getter 返回当前 cube；传 `None` 清除并在 rebuild 后移除 binding。普通 scene environment 与 Standard reflection 是独立路径，不互相偷用资源。

### 5. URL、KTX 与 decoder 边界

`web.load_texture_2d` 以 URL + 全部有效 options 为 cache key，同 key 共享一次 pending decode/upload，失败 evict；保留上游对普通图片 fetch 不额外检查 `response.ok`、由 `createImageBitmap` 报解码错误的行为。成功返回带正确 sampler、mip 和 sRGB/alpha 语义的 `Texture2D`。

KTX1 parser 校验 64-byte header、magic、little-endian、compressed glType/glFormat、pixelDepth/arrayElements/faces、mip offsets 与 4-byte alignment，使用上游完整 GL→WebGPU format map。上传按 block 计算 bytesPerRow 和 block-padded copy extent，尾部 2×2/1×1 mip 也按一个完整 block 写入。

`load_ktx_texture_2d` 先按 suffix 过滤设备支持的 feature，再依序 fetch/parse/upload；单个 suffix 失败继续下一个，全部失败后走 `load_texture_2d(baseUrl)`。KTX 自带 mip 不再生成，`mipMaps` option 对该路径无影响；fallback 才遵循普通图片 options。

`create_engine_with` 按上游 `OPTIONAL_DEVICE_FEATURES` 对 adapter 求交集并请求：float32-filterable、texture-compression-astc/bc/etc2/unaligned、timestamp-query、primitive-index。不支持的可选项不请求，不能导致设备创建失败；DIV-064 在证据闭环后更新或退役。

KTX2 decoder 只在首次使用时加载，缓存成功 Promise、失败时清缓存以便重试；主线程设置 `MSCTranscoder.UseFromWorkerThread=false` 与 `LoadBinariesFromCurrentThread=true`，WASM fetch 采用上游 100ms/200ms 的三次尝试。`set_ktx2_decoder_url` 支持 decoder URL 与按 transcoder 名称的 JS/WASM URL override，必须在首次 KTX2 加载前调用。

随仓 decoder 至少覆盖 decoder script、MSC transcoder JS/WASM、UASTC ASTC/BC7/RGBA-unorm/RGBA-sRGB 模块和 ZSTD，保留对应 LICENSE/NOTICE。测试服务器把 `set_ktx2_decoder_url` 指向本地路径，并设置所有实际会用到的 WASM URLs；不得只替换 script URL 后仍让二级 WASM 请求落到 CDN。

decoded mips 先验证 errors、空 mip 和每级尺寸/字节数，再按 transcodedFormat 选择 compressed 或 RGBA8/R8/RG8 upload。compressed 路径复查 device feature 和 block layout，uncompressed 路径验证 `width*height*bytesPerPixel`；sRGB 只映射上游列出的格式。保留 authored mips，设置 `invertY=true` 元数据，不做额外行翻转。

### 6. demo/04-environment

主模式读取本地 `studio_small_09_1k.hdr`，显式使用较小 `faceSize` 控制 SwiftShader 成本，构造只受环境光照的 smooth/rough metal 与 dielectric 球；`useCubemapSkybox=true` 直接展示 HDR 环境，便于同时判断背景与反射是否来自同一 cube。

`.env` 模式使用合成 RGBD 预过滤环境，证明 `.env` manifest、PNG decode、SH、solid skybox 和默认 tone mapping 的真实 GPU 路径。Standard 模式使用六面彩色 PNG，展示 `load_skybox` 与 Standard reflection，证明它不是把 HDR PBR 背景换个名字重复验收。

KTX 自测模式依次加载 BC1 KTX1、默认 caps 的真实 UASTC KTX2 和 `forceRGBA` 的内部 KTX2 路径，显示实际 transcoder/format/mip 信息与采样结果。该模式验证 decoder 的二级资源全部本地命中，并记录任何网络请求；发现外网 URL 即失败。

主页面提供 lighting rotation 与 blur 控件：首次 setter 在注册前安装所需 shader path，后续修改验证 UBO 动态更新。固定采样包括 smooth metal、rough metal、背景与中心球，整帧 FNV-1a 用于 CDP 拖拽检查；`check_demo.sh` 为不同模式声明各自 OK 状态和必要断言，不强迫 KTX 自测模式满足主视觉的粗糙度阈值。

## Data & contracts

### 环境 options 与 image processing

```text
HdrLoadOptions {
  face_size?: Int32                 // default 256
  use_cubemap_skybox?: Bool         // default false
  skip_skybox?: Bool                // default false
  skip_ground?: Bool                // accepted; S5 never builds ground
  skybox_size?: Double
  skybox_position?: Vec3
}

EnvironmentLoadOptions {
  ground_texture_url?: String       // Some -> Unsupported in S5
  skip_skybox?: Bool
  skip_ground?: Bool                // accepted; S5 never builds ground
  skybox_url?: String               // same URL / .env supported; .dds -> Unsupported
  skybox_size?: Double
  brdf_url?: String                 // None uses bundled upstream RGBD PNG
}

ImageProcessingConfig {
  exposure: Double                  // default 1
  contrast: Double                  // default 1
  tone_mapping_enabled: Bool        // default false
}
```

`load_hdr_environment` / `load_environment` 返回 `EnvironmentTextures`，并把它安装到 scene；调用方仍需在添加完 mesh 后执行 `register_scene`。背景通过 deferred builders 在注册时创建，使 mesh bounds 和调用方在注册前对 image processing 的调整生效。S5 支持的环境加载调用时机是注册前；注册后替换环境的自动 PBR 重建不在本阶段承诺范围内。

`EnvironmentTextures.lodGenerationScale`：HDR/prefilter 路径为 0.8，`.env` 路径为 0.8；`lodGenerationOffset` 缺省为 0。SH 公开数组保持 27 floats，`sphericalHarmonics` 是独立 36 floats，不共享会被调用方修改的缓冲。

### 主要公开入口与所在包

| 上游符号 | moonbaby 入口 | 位置与返回语义 |
| --- | --- | --- |
| `loadHdrEnvironment` | `load_hdr_environment(scene, url, options?, on_done~, on_error~)` | `web`；fetch 后委托纯 HDR 管线 |
| `loadEnvironment` | `load_environment(scene, url, options?, on_done~, on_error~)` | `web`；并发 face/BRDF decode 后安装 |
| `loadTexture2D` | `load_texture_2d(engine, url, options?, on_done~, on_error~)` | `web`；按 URL+options cache |
| `loadKtxTexture2D` | `load_ktx_texture_2d(engine, base_url, suffixes, options?, on_done~, on_error~)` | `web`；KTX1 + 普通图片 fallback |
| `loadKtx2Texture2D` | `load_ktx2_texture_2d(engine, url, srgb?, on_done~, on_error~)` | `web`；真实主线程 decoder |
| `setKtx2DecoderUrl` | `set_ktx2_decoder_url(url, wasm_urls?)` | `web`；同步设置，Map 表达 Record |
| `loadCubeTexture` | `load_cube_texture(engine, base_url, ext?, on_done~, on_error~)` | `web`；六面并行 decode + 共享 pending |
| `prefilterCubeTexture` | `prefilter_cube_texture(device, cube, options?)` | `texture`；同步记录 GPU 工作，Device 替代 EngineContext |
| `disposePrefilteredCubeTexture` | `dispose_prefiltered_cube_texture(cube)` | `texture`；只销毁 prefiltered 独占 cube |
| `loadSkybox` | `load_skybox(scene, base_url, ext, size?, on_done~, on_error~)` | `web`；cube 完成后建立背景 draw |
| `setStandardReflectionCubeTexture` | `set_standard_reflection_cube_texture(props, cube?)` | `material`；`None` 对应上游 null |
| `getStandardReflectionCubeTexture` | `get_standard_reflection_cube_texture(props)` | `material`；返回 `CubeTexture?` |
| `setSceneImageProcessing` | `set_scene_image_processing(scene, update, on_done~, on_error~)` | `core`；无异步工作时允许同步完成 |
| `setEnvironment*` | `set_environment_rotation/lighting_rotation/skybox_rotation/blur(scene, value)` | `core`；同步 UBO/shader-patch 状态更新 |

`environment` 内的 `parse_rgbe`、`compute_sh_from_equirect`、`load_hdr_environment_from_bytes`、RGBD upload helpers 等跨包函数是分层辅助入口，不冒充上游 barrel 的新导出；parity 只给上表及实际新增的上游公开类型登记 evidence。上游 `uploadKtx2Texture2D` 不是 barrel 导出，本阶段内部 decoded-upload helper 供 S6 复用，不伪装成新的上游公开 API。

### 加载失败与资源所有权

HTTP/parse/decode/GPU error 全部进入对应 `on_error`，错误类型映射到 `MoonbabyError` / `TextureError` / `EnvironmentError` 并保留上游关键文案。HDR 非 2xx 在读取 body 前失败；KTX2 fetch 非 2xx 报 `KTX2 fetch failed: <status> for <url>`；BRDF override 非图片附 URL/status/content-type。

`.env` 的 env 与 BRDF 并发分支采用 join-owned：任一分支失败，两个分支的 rejection 都被观察，已成功图片全部 close；不得留下未处理 rejection 或等另一分支永久悬挂。成功后每个 ImageBitmap/ExternalImageSource 的关闭与 backend registration release 分开处理。

环境 scene 持有 specular/BRDF 的引用，dispose_scene 对每次成功安装执行对应 release；背景 renderable 与普通 draw 的 UBO、buffer、bind group、pipeline、render target 也随 task/scene 释放。加载失败不注册 deferred builder，不留下半安装环境或泄漏中间 cube/LUT。

普通 `load_cube_texture` 的 cache 共享资源不得调用 `dispose_prefiltered_cube_texture`；后者只用于 prefilter 新建的独占结果。`load_texture_2d` / cube cache 在 device dispose 时清理 cache-held ref，sampler cache 继续由 `dispose_engine` 统一释放。

### 差异与 parity 更新

DIV-019 增加 Standard cube reflection 与 `reflection_level` 的真实支持；DIV-030 从“SceneUniforms 环境槽位仅默认值”改为当前环境/image-processing 子集；DIV-064 在 optional feature 请求完整对齐后退役。DIV-086 保持 PBR 字段子集，DIV-099 按实际 scene contributor 支持更新。

新差异从 DIV-100 起顺序分配，至少覆盖：`CubeTexture` opaque brand→contract struct、`EnvironmentTextures` typed-array 映射、`HdrLoadOptions`/匿名 options→struct、URL Promise→callback、Device 替代 EngineContext、无默认 ground、DDS 显式 Unsupported、ImageProcessing 算法字段子集、KTX2 仅 2D 主线程、decoder 外部资产边界，以及注册后替换环境不在本阶段承诺的调用范围。

`tools/parity-evidence.txt` 为每个实现的上游符号添加具体测试证据并重新生成 `docs/parity.md`。只有 API 与调用逻辑对齐且无未登记差异的符号才能写 `ported`；有字段子集、类型映射、返回语义或支持范围差异的写 `partial`，未实现的 array/worker/DDS/local probe 继续 `deferred`。

## Files

| 文件/目录 | 职责 |
| --- | --- |
| `moonbaby/environment/`（新，纯） | `moon.pkg`、RGBE/HDR parser、SH、`.env` parser、HDR compute 管线、RGBD decoder、环境安装 helper 与测试 |
| `moonbaby/texture/cube_texture.mbt`（新） | `CubeTexture` / `EnvironmentTextures`、六面外部图片上传、cache-owned 资源访问 |
| `moonbaby/texture/prefilter_cube_texture.mbt`（新） | GGX 预过滤、精确 mip0 copy、独占结果释放 |
| `moonbaby/texture/mipmap.mbt` | 可选 face 的逐面 mipmap，不改既有默认行为 |
| `moonbaby/texture/sampler.mbt` | bilinear/trilinear helper 与既有 pool 复用 |
| `moonbaby/texture/ktx1.mbt`、`ktx2.mbt`（新） | KTX1 parser/upload、KTX2 decoded-mip validation/upload、format map |
| `moonbaby/material/pbr_ibl.mbt`（新） | 上游 IBL fragment、scene feature bits、环境 WGSL 与绑定声明 |
| `moonbaby/material/tone_mapping.mbt`（新） | 默认 Standard tone mapping WGSL 与有效 id/cache 输入 |
| `moonbaby/material/standard.mbt`、`standard_shader.mbt` | cube reflection props/feature/fragment 与 UBO writer |
| `moonbaby/core/scene.mbt`、`scene_environment.mbt`（新） | scene environment/image processing、deferred builders、环境更新与 dispose |
| `moonbaby/core/uniforms.mbt` | 368-byte SceneUniforms 的 env/SH/blur/image-processing writers |
| `moonbaby/core/renderable.mbt`、`render_task.mbt` | 环境 variant key、IBL bind entries、背景 sum model、排序与资源生命周期 |
| `moonbaby/core/background.mbt`（新） | solid/HDR/Standard skybox、scene sizing、patch 与背景 draw |
| `moonbaby/core/engine.mbt` | 按 adapter 请求上游 optional features |
| `moonbaby/web/texture_dom.mbt`、`loader_dom.mbt`（新） | URL fetch、图片解码、texture/cube cache、KTX1/KTX2 URL loader |
| `moonbaby/web/environment_dom.mbt`（新） | HDR/.env 高-level loader、join-owned decode、skybox DOM 边界 |
| `moonbaby/web/ktx2_decoder_dom.mbt`（新） | decoder 全局配置、script/WASM 加载、重试与 decoded data 转换 |
| `moonkit/js/` | 只扩展确有复用价值的 ArrayBuffer/Blob/Promise 薄桥，不放渲染逻辑，不依赖 moonbaby |
| `demo/04-environment/`（新） | `moon.mod`、main、index.html、README、screenshot、各模式 DOM 契约 |
| `demo/assets/environment/`（新） | CC0 HDR、合成 HDR/.env/cube/KTX 与来源、哈希、许可证说明 |
| `demo/assets/ktx2-decoder/`（新） | 固定 9.32.1 decoder/transcoder/ZSTD 资产及 LICENSE/NOTICE |
| `tools/gen_environment_goldens.mjs`、`tools/environment_golden_generator_test.mjs`（新） | 上游 CPU/WGSL/调用黄金、版本和 case 消费正负测试 |
| `tools/gen_environment_fixtures.mjs`（新） | 确定性合成环境/KTX 测试资产生成与哈希校验 |
| `tools/fetch_demo_assets.sh`、`tools/check_demo_assets.sh`（新） | 一次性获取 CC0/decoder 资产；CI 只校验本地文件，不联网 |
| `tools/gen_shader_goldens.mjs` | 新增 IBL/tone mapping/Standard reflection 的上游 shader cases |
| `tools/build_demo_site.sh`、`tools/check_demo.sh`、`tools/ci.sh` | 拷贝资产、注册 demo04 分模式验收、串入新生成门 |
| `tools/check_pure_layers.sh`、`moon.work` | 新纯包 environment 与 demo04 纳入构建和边界门 |
| `docs/divergences.md`、`tools/parity-evidence.txt`、`docs/parity.md` | 新差异、公开 evidence 与生成清单 |
| `docs/demos.md`、`docs/toolkit.md`、README 英中 | demo04 与工具/加载用法、运行说明 |
| `moonbaby/PORTING.md`、`skills/moonbaby/SKILL.md` | 环境包边界、Promise/typed-array/decoder 映射与排障 |
| `specs/PLAN.md`、`.agents/memory/*`、`.agents/implementations/` | 仅在实现验收后更新阶段状态、架构决策与 change record |

## Milestones

### M1 资源类型、纯解析与黄金/资产基线

落地 `CubeTexture` / `EnvironmentTextures`、HDR/SH/`.env` parser、合成 fixture 与上游黄金生成器；固定 CC0/decoder 下载与本地校验，完成纯包接入。

验收：flat/RLE/错误 HDR cases、SH 27/36 floats、`.env` 切片与坏输入均由上游数值黄金验证；KTX1/UASTC fixture 哈希稳定，CC0 文件 size/MD5 匹配，decoder tarball integrity 和 LICENSE/NOTICE 齐全；新包通过 wasm-gc、纯层门和 100% 分支覆盖。

### M2 逐面纹理、GGX 预过滤与 HDR GPU 管线

实现逐面 mipmap、sampler helpers、equirect→cube、prefilter、BRDF LUT 和 RGBD compute decode，完成 HDR 从 bytes 到 `EnvironmentTextures` 的纯 GPU 管线。

验收：录制 mock 核对 texture descriptors、view dimensions/layers、dispatch、copy 和 destroy 顺序；上游录制黄金逐字节/结构一致；真实 Chrome 小 faceSize 样例产生非零 cube/LUT，mip0 copy 与高 mip 模糊路径都执行，未发生外部网络访问。

### M3 PBR IBL 与 scene image processing

接入 scene features、IBL fragment/bindings、SH writer、rotation/blur、Standard tone mapping 与 `set_scene_image_processing`，扩展现有 shader 黄金生成与 case 消费闭环。

验收：S4 全部旧黄金不漂移；新增 IBL no-light/direct/normal/alpha/tone-map cases 逐字节一致；环境 UBO offsets/bytes 正确，binding 顺序与 BGL 一致；曝光/对比度只改 UBO，toneMappingEnabled 切换重建 variant，环境加载前后没有 stale zero SH。

### M4 `.env`、双天空盒与 Standard reflection

完成 `.env` 的 join-owned 解码与安装、solid/HDR 背景、scene sizing、deferred builders、`load_cube_texture` / `load_skybox` 和 Standard cube reflection。

验收：`.env` 与 HDR 的 image-processing 副作用分别正确；背景 order/depth/cull/UBO/资源释放正确，显式 size+position 生效；六面 cache 共享/失败 evict、逐面 mipmap 和 reflection clear/rebuild 通过；DDS/groundTextureUrl 显式 Unsupported，旧 demo 不回归。

### M5 普通纹理、KTX1 与 KTX2 2D 主线程

实现 URL cache、KTX1 parser/format fallback、optional device features、真实 KTX2 decoder 与自托管模块、compressed/RGBA upload 和错误路径。

验收：KTX1 block-padded 尾 mip 正确，失败 suffix 最终走普通图片；KTX2 默认 caps 与 forceRGBA 都执行真实 decoder/upload，sRGB/mip/invertY/format 正确；测试服务器无 CDN 请求，失败 fetch/decode/transcode 可重试且无未处理 rejection。

### M6 demo04、清单与整阶段收口

完成 CC0 HDR 主 demo、`.env`/Standard/KTX 模式、交互和截图，更新三张清单、差异、README 英中、PORTING、skill、架构记忆和 change record；按项目约定本地 commit，不 push。

验收：干净工作区完整 `tools/ci.sh` 与生成物复现无 diff，全部库包 100% 分支覆盖；四个既有页面（smoke + 01/02/03）和 demo04 各模式真实 Chrome 全绿，无外部网络请求；人工能辨认 HDR 背景、粗糙度/金属反射差异、环境旋转/blur 与 Standard cube 反射。

## Verification

```bash
tools/ci.sh

moon test --target js --deny-warn
moon test --target wasm-gc --deny-warn moonbaby/math moonbaby/gpu moonbaby/gpu/mock moonbaby/mesh moonbaby/shader moonbaby/material moonbaby/texture moonbaby/core moonbaby/environment
tools/check_pure_layers.sh
tools/check_coverage.sh

node --test tools/shader_golden_generator_test.mjs
node --test tools/environment_golden_generator_test.mjs
node tools/gen_shader_goldens.mjs
node tools/gen_environment_goldens.mjs
node tools/gen_environment_fixtures.mjs
git diff --exit-code -- moonbaby/shader moonbaby/material moonbaby/environment demo/assets

tools/check_demo_assets.sh
tools/fetch_upstream.sh && moon run --target native tools/parity.mbtx
git diff --exit-code -- docs/parity.md

tools/build_demo_site.sh
tools/smoke_chrome.sh
tools/check_demo.sh
tools/check_demo.sh 04-environment
```

自动测试必须逐项证明：

- HDR RLE/flat、SH、`.env`、KTX1 的所有成功与错误分支都覆盖；数值黄金来自上游，不用自写预期镜像实现。
- compute/prefilter/skybox WGSL 与布局、dispatch、copy 顺序和上游录制黄金一致；黄金 case id 唯一且全部被 MoonBit 测试消费。
- IBL 的四个绑定顺序、SH/曝光/旋转 UBO、energy conservation、occlusion/horizon、alpha luminance 与 tone mapping 都有 WGSL 黄金或 GPU 行为断言。
- 背景与普通 mesh 的排序稳定，资源释放不多不少；重复注册、dispose during load、重复纹理/cache key、失败重试不会 double draw 或泄漏。
- KTX1 的 block padding、KTX2 的真实 transcoder 选择、compressed/RGBA 两条路径和本地二级 WASM 加载都经过真实 Chrome，不用 mock decoder 替代。
- demo01/02/03 的既有 DOM 契约保持有效，demo04 各模式使用自己的明确断言；不得放宽像素阈值、跳过真实 decoder 或批量 `#coverage.skip` 换通过。
- 浏览器网络日志只包含本地 origin；没有 Poly Haven、Babylon CDN 或其他运行时外网请求。

人工验收逐项确认：

- demo04 的 HDR 天空盒有真实摄影环境内容，smooth/rough metal 与 dielectric 的反射差异明显，不是 punctual-only 高光或常量环境色。
- lighting rotation 只转环境光照，rotation 同时转天空盒，blur 连续变化；首次调用时机与文档一致。
- `.env` 模式的默认 tone mapping 与 solid 背景正确，Standard 模式能同时看到六面天空盒和材质反射。
- KTX 自测页能看到实际 transcoder/GPU format/mip 信息，默认 caps 与 forceRGBA 都成功；自托管资源断网可用。
- `docs/divergences.md` 对 DDS/ground、KTX2 array/worker、image-processing 算法、Device/callback 映射和环境调用时机的描述与实际一致。

## Risks

- **HDR/.env、PBR variant、背景和资源生命周期同时改动，最容易出现“解析完成但渲染闭环错误”。** 缓解：按 M1 解析、M2 GPU 资源、M3 PBR、M4 背景、M5 KTX、M6 demo 的顺序落地；每一步都用上游黄金和旧 demo 回归，bind entries 从 composer BGL 驱动，不在多处手写 binding 顺序。
- **GGX/BRDF 在 SwiftShader 上成本高，float format、view layer 或 mip 细节又容易被 mock 掩盖。** 缓解：单元使用小 faceSize 与真实 shader 黄金，demo 显式控制成本并给 HDR 独立超时；真实 Chrome 验证 2d-array storage view、mip0 copy、尾部 mip 和 LUT 内容，不仅检查调用日志。
- **KTX2 的外部 decoder、可选压缩 feature 和许可证是独立的交付风险。** 缓解：固定 npm tarball integrity 和全部二级资产，保存 LICENSE/NOTICE 与文件哈希；同时验收默认压缩路径与 forceRGBA，按 adapter 能力请求 feature，任何外部 URL 都让 CI 失败。

## Open questions

无。KTX2 层级、环境/背景边界、demo 资产与对照强度已由崔总确认；默认 Standard tone mapping、包依赖方向、Promise 映射、自托管与验证方式均可从现有代码和 pinned 上游直接确定。
