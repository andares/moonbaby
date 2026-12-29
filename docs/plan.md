# moonbaby 方案报告：把 Babylon Lite 引入 MoonBit 生态

> 状态：调研稿 · 2026-12-29
> 调研环境：`moon 0.1.20261218` / `moonc v1.0.0-rc3+59b6157b9`；Node v26.15；本机 Chrome 可无头跑 WebGPU（SwiftShader）
> 上游基线：`@babylonjs/lite@1.48.0`（2026-12-17 发布，Apache-2.0）
> 仓库：`andares/moonbaby`（当前为空仓库，未提交）

---

## 0. 结论摘要

1. **可行**。MoonBit 的 JS 后端 + `extern "js"` 足以直接调用浏览器 WebGPU（`navigator.gpu`）与 DOM，工具链闭环（`moon check/test/build/fmt/ide/doc/package/publish`）齐全；`wasm-gc` 明确不支持 `extern "js"`（实测 E4156），因此**浏览器渲染目标只能是 JS 后端**。
2. **形态**：做 **MoonBit 原生重写**（mooncakes 模块 `andares/moonbaby`），而不是 `@babylonjs/lite` 的 MoonBit 类型绑定。API 形状对齐 Babylon Lite（工厂函数 + 纯数据对象 + opt-in `enable_*`），命名 snake_case；**零 npm 运行时依赖**，只依赖浏览器 WebGPU。
3. **工具链**：开发主循环**纯 `moon`** 即可（含浏览器调试：debug 构建自带 source map 指回 `.mbt`）；npm / Vite 只在三处**可选**介入：① 差分测试对照上游（dev-only）② 发布 npm 包给 JS 生态 ③ 宿主 JS 项目自己的 bundler。**不需要**以 Vite/npm 为开发前提。
4. **使用形态**（5 种）：纯 MoonBit 应用；MoonBit 产出 ESM 供 JS/TS `import`；Web Component（`<moonbaby-scene>`）；无构建静态引用；远期 headless / native（见 §8）。
5. **范围必须分期**：全量 `@babylonjs/lite` 约 **14.4 万行 JS / 1,310 个导出函数**（另有 ~10MB 第三方 vendor chunk 不在移植范围）；核心渲染链路约 **4 万行**，含 glTF/shadow/animation 约 **9 万行**。对标 `moonbit-community/three`（three.js 全量移植 = 1,201 个 `.mbt`、**34.1 万行 MoonBit**），全量是「数月级」工程，应先做 M1「PBR 球」→ M2「glTF viewer」。
6. **关键风险**：上游周更漂移（近一月 12 个 release）、MoonBit `async` 导出是 CPS 而非 Promise、`--release` 常量提升已知 bug、MoonBit 包不能循环依赖（需合并互引类型）、WGSL 组合器移植工作量集中。

---

## 1. 调研方法与依据

- 读上游 **npm 实际产物** `@babylonjs/lite@1.48.0`（`index.d.ts`、`lib/*.js`、`package.json`、`CHANGELOG.md`）——不是只看文档。
- 用本机 **babylite skill** 的离线文档快照（`~/.agents/skills/babylite`，61 页官方文档，2026-08-29 快照）+ **moonbit skill**（`~/.agents/skills/moonbit`，1.0 RC 校准的 13 主题）做语义校准。
- 在本机**实测** MoonBit 工具链的关键能力（清单见附录 A，命令与结论均来自真实运行，不是记忆）。
- 对照 MoonBit 生态既有先例：`moonbit-community/three`、`moonbitstack/moonwgpu`、`Milky2018/wgpu_mbt`、`tonyfettes/webgpu`。

---

## 2. 上游画像：Babylon Lite 是什么样的一块料

| 维度 | 事实（1.48.0） |
| --- | --- |
| 定位 | WebGPU-first 轻量渲染库，Babylon.js 的「可 tree-shake、纯工厂函数」衍生版；**仅 WebGPU，无 WebGL fallback** |
| 包体 | 2,988 个文件 / 57.0 MB unpacked（含 19MB `dist` source map）；`lib/` 36 MB |
| 规模 | `lib/` 共 1,521 个 `.js`；**排除 `_chunks/vendor` 后 143,702 行 JS** |
| 第三方 vendor（不移植） | recast-navigation 2.3MB、manifold 1.5MB、text-shaper 1.2MB、navcat 0.25MB（导航/CSG/字形） |
| API 面 | `index.d.ts` 19,253 行：**1,310 个函数**、668 个 interface、129 个 type、142 个 const、7 个 enum、4 个 class；`index.js` 共导出 1,458 个名字 |
| 核心子集 | 去掉 physics / sprite / audio / flow-graph / gizmo / navigation / xr / text / particle / volumetric-fog / mesh-lod / vat / accessibility 后，约 **857 个导出**，约 **9.2 万行 JS**（其中「核心渲染链路」≈4 万行） |
| 演进速度 | `CHANGELOG` 61 个版本；近一个月 12 个 release（11-16 → 12-17），基本周更 |
| 心智模型 | **纯数据对象 + 工厂函数**，没有类实例、没有 `scene.render()`：`createEngine(canvas)` → `createSceneContext(engine)` → `addToScene(scene, entity)` → `registerScene(scene)` → `startEngine(engine)` |
| 生命周期 | 「scene 是唯一所有者」：一切实体显式 `addToScene`；`removeFromScene` 同时停渲染并释放 GPU 资源；`disposeScene`/`disposeEngine` 拆全套 |
| 特性开关 | 大量能力是 **opt-in**：82 个 `enable*` 函数（顶点色、镜像网格、材质插件、模板、SSAO…），必须在 `registerScene` 之前调用 |
| 状态存储 | 119 个文件用 `WeakMap/WeakSet` 做对象侧表（内部状态不挂在对象字段上）—— 对 MoonBit 反而是好消息：可以直接做成 struct 字段 |
| 无 GPU 模式 | 自带 **null engine**（`createNullEngine` / `stepScene` / `runHeadlessSteps`）：无 canvas 跑物理/动画/变换，正好对应测试与 headless 场景 |
| 文档资产 | 官方有 61 页「Architecture Specification」，自称「即使删光源码，也能只凭该文档重新生成整个引擎」；babylite skill 里已有离线快照——**这对 AI 辅助移植是至关重要的原料** |
| 许可 | Apache-2.0（含 `NOTICE.txt`，衍生物需保留声明并注明修改） |

**为什么说它的心智模型适合 MoonBit**：`three.js` 靠类继承（`Object3D` → `Mesh` → …），three.mbt 为此设计了 `Object3D + kind enum` 的大一统结构体、`Material` 扁平大结构体；而 Babylon Lite 本身就是「plain data + 自由函数」，天然对应 MoonBit 的 `struct` + 顶层函数，几乎不需要「类层次翻译层」。这是本项目最大的结构性红利。

---

## 3. MoonBit 侧事实画像（全部实测）

实测项目与结论（完整命令与输出见附录 A）：

| 能力 | 结论 |
| --- | --- |
| 调浏览器 API | `extern "js" fn f(c : Canvas) -> Int = "(c) => c.width"` + `#external type Canvas`（JS 后端映射为 `any`）→ 可直接调 `navigator.gpu` / canvas / DOM |
| **wasm-gc 目标** | `extern "js"` 直接报 `E4156: unsupported in wasm-gc backend` → **浏览器 WebGPU 只能用 JS 后端** |
| 产出 ESM 给 JS | `pkgtype(kind: "foreign_library")` + `#export_name("name")` + `options(link: { "js": { "format": "esm" } })` → 产出 `export { … }` 的 ESM，**并自动生成 `.d.ts`（含 `moonbit.d.ts`）** |
| 死代码消除 | 链接器只保留从 `#export_name`/`main` 可达的代码（实测：未被导出的 `pub fn` 被裁掉）→ 导出面越大包越大，**JS 侧导出面要克制** |
| Promise 互操作 | ① 直接给 `#export_name` 函数标 `async fn` → JS 侧变成 **CPS 回调签名**（`(n, _cont, _err_cont)`），**不是 Promise**（坑）；② 在同步函数里用 `@js_async.Promise::from_async(() => { … })` 可以返回真 JS `Promise`；③ `@js_async.Promise::wait(p)` 可在 MoonBit `async fn` 里等 JS Promise。`async test` 在 JS 后端可跑 |
| async 运行时体积 | 引入 `core/async` 后最小 bundle 约 57 KB（未压缩 debug；不含 async 时 <1 KB） |
| 源码映射 | debug 构建产出 `.js.map`，含 `sourcesContent` 并指回 `.mbt` → 浏览器 DevTools 可直接断到 MoonBit 源码 |
| 目录/包文件 | 包内可携带任意 `.js` 文件（`moon package --list` 实测包含 `glue.js`）；`.mbt.md` 可执行文档中的代码块会被 `moon test` 跑 |
| 打包/发布 | `moon package`/`moon publish` 内置 check 默认按 wasm 目标；含 `extern "js"` 的模块必须写 `preferred_target = "js"` + `supported_targets = "js"`，否则报 `wasm` 不支持（实测） |
| 开发辅助 | `moon build --target js -w`（watch 存在）；`moon doc --serve` 起文档服务；`moon ide doc` 查签名；`moon check` 更新 `.mbti` |
| Web Component | `extern "js"` 的内联 lambda 里 `customElements.define(name, class extends HTMLElement { … })` 编译通过 → **自定义元素可以直接写在 MoonBit 包里**，无需外部 JS 文件 |
| npm 模块 | `fn f = "lodash" "identity"` 生成的是全局 `lodash.identity(...)`，**不是 `import`** → MoonBit 源码不能直接 import npm ESM 包；要用 npm 包必须由 JS 入口先挂到 global/或用打包器 |
| 类型拿给 JS | `Bytes` → `Uint8Array`（GPU buffer 上传友好）；但 `FixedArray[Float]` → 普通 JS 数组 + `Math.fround`，**不是 `Float32Array`** → GPU 层需要显式转换 helper |
| 浏览器验证路径 | `google-chrome --headless=new --enable-unsafe-webgpu --enable-unsafe-swiftshader --virtual-time-budget=5000 --dump-dom` 下 `navigator.gpu` → adapter → device 均成功（软件适配器） |

**生态先例（可复用经验）**：

| 项目 | 事实 | 对本项目的意义 |
| --- | --- | --- |
| `moonbit-community/three` 0.2.1 | three.js r187 全量移植到 MoonBit JS 后端：**1,201 个 `.mbt` / 341,140 行**；含 WebGPURenderer、`renderers/gpu`（7.5k 行 WebGPU 绑定，由 `tools/gpu_spec.mjs` 生成，带录制型 mock）、`diff/` 差分测试、浏览器像素对比、`skills/three/SKILL.md`、`PORTING.md` | 证明「大引擎完整移植到 MoonBit JS 后端」可跑通；其**工具链范式**（spec 生成绑定、录制 mock 差分、skill、PORTING 约定）可直接照搬 |
| `moonbitstack/moonwgpu` 0.3.2 | MoonBit 的 WebGPU API（Hal：metal/vulkan/gles/dx12），**`web` 后端只有桩**（`open()` 返回 `Unbound`），并依赖 moonnaga/moonrgba 等模块 | 不能直接当浏览器 GPU 层；但其 Hal 分层的思路可作为 `gpu` 包的 seam 参考（远期 native 时可接） |
| `Milky2018/wgpu_mbt` 0.16.2 | wgpu-native C API 的 MoonBit 绑定（native） | 远期 native GPU 后端的候选 |
| `tonyfettes/webgpu` 0.1.7 | 仍是旧 `moon.mod.json` 清单，1.0 RC 直接拒绝 | 已不可用，别参考 |

---

## 4. 三条路线对比与推荐

| 路线 | 做法 | 优点 | 致命缺点 |
| --- | --- | --- | --- |
| **A. 绑定（wrapper over @babylonjs/lite）** | MoonBit `extern "js"` 声明一堆 `@babylonjs/lite` 函数 | 快；1:1 覆盖 | ① MoonBit 源码不能 `import` npm ESM（实测），必须先有 JS 入口把库挂出来 → **强制依赖 npm + bundler**；② 用户拿到的只是「带类型的 JS 调用壳」，运行时/语义仍是 JS，MoonBit 的类型/测试/工具链红利几乎归零；③ 声明的签名是手抄，上游一改就错，且 `.d.ts` 已经给了 TS 类型，增量价值很薄 |
| **B. MoonBit 原生重写（推荐）** | 用 MoonBit 重写 Lite 的 API 形状与渲染管线，只对浏览器 WebGPU 做 `extern "js"` | 纯 MoonBit 开发闭环（check/test/fmt/ide/doc）；零 npm 运行时依赖；类型安全；可跨后端跑纯逻辑（math/scene/animation/glTF 解析可编 wasm-gc/native）；可长出 MoonBit 自己的生态（其它 MoonBit 库可依赖它） | 工作量大（见 §5）；要追上游漂移；WGSL 组合器移植难度集中 |
| C. 混合（A+薄 B） | 核心渲染走 B，把「重且非核心」的（Havok 物理、Recast 导航、audio、XR）留给 JS 侧 / 不做 | 范围可控 | 本质上就是 B 的范围裁剪；不需要单独一条路线 |

**推荐 B**，并把 C 里的「非核心交给 JS 或不做」写进 **非目标清单**（§6.4）。

---

## 5. 规模与可行性判断

| 切片 | 上游 JS 行数（约） | 说明 |
| --- | --- | --- |
| 核心渲染链路（math + engine + scene + camera + light + mesh + material 核心 + shader + frame-graph + texture + render/resource） | **~4.0 万** | 能画出「带光照的 PBR 球 + 可交互相机」 |
| + glTF  loader + env/HDR + shadow + animation/skeleton/morph + picking | **~9.2 万**（核心子集全部） | 「glTF viewer + 动画 + 阴影」级别的可用引擎 |
| 全量（含 sprite/particle/audio/X-ray/flow-graph/navigation…） | **14.4 万** | 不建议追求 |
| 参考：three.mbt | three.js 全量 → **34.1 万行 MoonBit**（1201 文件） | 折算系数约 1.5–2× 上游 JS 行数 |

粗估：M1（核心渲染链路）≈ 5–7 万行 MoonBit；M2（+glTF/阴影/动画）≈ 12–15 万行。**全量 = 数月级、多轮 AI 协作工程**；不是一个「写个库」的量级。因此路线的第一原则是：**先窄后宽、可运行优先、对照上游做差分**。

---

## 6. 形态设计：库长什么样

### 6.1 模块与包布局（mooncakes：`andares/moonbaby`）

原则：**单向 DAG 依赖**（MoonBit 包之间不能循环 import）；互相引用的实体类型合并进少数「宽包」；纯逻辑包不依赖 JS，可在 wasm-gc/native 上测试。

```text
andares/moonbaby/
├── moon.mod                    # preferred_target = "js"; supported_targets = "js"
├── math/                       # Vec3/Mat4/Quat/Color3/4/ObservableVec3 —— 纯 MoonBit，全后端
├── gpu/                        # WebGPU 绑定层（navigator.gpu / device / queue / buffer / texture / pipeline / bind group / WGSL）
│                               #   仅 js 目标；spec 驱动生成 + 录制型 mock 测试（照抄 three.mbt 的 gpu_spec 套路）
├── shader/                     # ShaderFragment 组合器 + WGSL 模板 + UBO 布局
├── texture/                    # Texture2D / cube / KTX2 / mipmap / 采样器池
├── material/                   # PBR / Standard / ShaderMaterial / GridMaterial（属性结构 + 管线缓存 + 片段装配）
├── mesh/                       # Mesh + 几何工厂（sphere/box/ground/torus/plane/…）+ thin instance
├── core/                       # Scene / Engine / Camera / Light / TransformNode（互相引用的对象合在这里）
├── frame_graph/                # 任务图 / RenderTask / 渲染目标
├── loaders/                    # gltf / env / hdr / babylon
├── shadow/ animation/ skeleton/ morph/ picking/     # 可选层，按里程碑加入
├── facade/                     # 面向 JS 的导出层：#export_name + Promise 桥 + 生成的 .d.ts
└── web/                        # 可选：web component 注册 / mount 辅助（extern "js" 内联）
```

- **为什么要有 `core` 宽包**：`Mesh.material: Material`、`Material` 持有 `Texture2D`、`Scene` 持有 `Mesh` 与 `Camera`——跨包就会成环。three.mbt 的解法就是把互相引用的对象（objects/cameras/lights/scenes/materials/textures）塞进同一个 `src/core`；我们照做，只把「不参与环」的 math/gpu/shader/texture/material/mesh/frame_graph 拆出去。
- **依赖方向**：`math` → `gpu` → (`shader`, `texture`, `mesh`, `material`) → `core` → (`frame_graph`, `loaders`, `shadow`, …) → `facade` / `web`。
- **`gpu` 包不必等 moonwgpu**：它还没写 web 后端；自己按 WebGPU IDL 生成一个（约 5–7k 行，含测试），并把 `gpu` 做成可替换的 seam（键值只在 `gpu` 包内出现），远期想接 moonwgpu Hal / native wgpu 时不用改上层。
- **`facade` 的导出面要小**：DCE 只保留 `#export_name` 可达代码（实测），把 857 个函数全导给 JS 会把整个引擎拖进任何 JS 页面。JS 侧只暴露一个紧凑 API（如 `mount` / `createScene` / `dispose` / `resize`），高级用法走 MoonBit 侧。

### 6.2 API 形态与类型映射规则

| Babylon Lite（TS） | moonbaby（MoonBit） |
| --- | --- |
| `createEngine(canvas, options)` → `Promise<EngineContext>` | `create_engine(canvas, options?) -> Engine`（内部 `async`；JS 边界用回调/Promise 包装，见 §7.1） |
| `{x, y, z}` / `[x, y, z]` | `Vec3`（struct + `Vec3::new(x, y, z)`）；需要传入时用标注参数 |
| `light.diffuse = [1,0,0]` | `light.set_diffuse(1.0, 0.0, 0.0)`（写即生效，内部打脏标） |
| `node.position.set(x,y,z)`（`ObservableVec3` 回调式副作用） | setter 方法：`set_position` / `set_rotation` / `set_scale`（内部更新版本号/脏标，等价 `ObservableVec3`） |
| `mesh.material = mat` | `mesh.set_material(mat)` |
| `createHemisphericLight([0,1,0], 1.0)` | `create_hemispheric_light(direction=[0.0,1.0,0.0], intensity=1.0)`（或 `Vec3` 标注参数） |
| 可选配置对象（`SphereOptions`） | 可选标注参数（`create_sphere(engine, segments?=32, diameter?=1.0)`） |
| 字符串联合类型（`"high-performance"` 等） | 常量 `enum`（编译为常量，JS 边界转字符串：`to_string()`/`of_string()`），内部用枚举更安全 |
| `throw LiteError(code)`（数字码 + `error-messages` 表） | `raise MoonbabyError::LiteError(Int)`，**保留同一套 code**，`decode_error` 对照上游文案表；错误码 1:1 可查 |
| `any` / `JsValue` | 暴露 `JsValue` 类型（`#external type`）做逃生口 |
| 全部小写驼峰函数 | **snake_case**（`create_scene_context`、`register_scene_with_shadow_support`、`set_thin_instances`、`mark_material_ubo_dirty`）；机械映射，别名可查 |
| `removeFromScene(scene, e)` / `disposeScene(scene)` / `disposeEngine(engine)` | 同名（snake_case）；**MoonBit GC 不能替代 GPU 资源释放**，显式生命周期必须保留 |

补充约定（建议写进 `PORTING.md`，照 three.mbt 的体例）：

- 可写字段的 struct 用 `pub(all) struct { mut x : Double }`（`pub mut` 字段在 MoonBit 不可用）；「写入要触发副作用」的字段改 setter。
- 上游一个 `.ts` → 一个 `.mbt`（snake_case 文件名）；
- 每个顶层项前加 `///|`；注释克制（`///` 一行）；
- MoonBit 关键字加下划线（`type_`、`module_`）；
- 每个包的测试用双胞胎文件：`*_test.mbt`（黑盒）+ `*_wbtest.mbt`（白盒）。

### 6.3 「纯 MoonBit」和「JS 生态」的边界画在哪

- 引擎**核心**（math / gpu / scene / material / …）全在 MoonBit 里；JS 只在 `gpu`（WebGPU 调用）与 `web`/`facade`（DOM/导出）两处出现。
- 纯 MoonBit 库用户**永远不需要 npm**：`moon add andares/moonbaby` → 写 MoonBit → `moon build --target js` → 得到可直接被浏览器加载的 ESM。
- 只有「给 JS 项目用」才需要 npm 包（由 CI 生成，见 §8.2）。

### 6.4 非目标（明确不做 / 交给 JS 生态 / 远期）

- **不移植**：Havok 物理（`@babylonjs/havok` 是外部 JS/WASM）、Recast 导航 / navcat、audio（WebAudio）、WebXR、flow-graph（可视化脚本）、Gaussian Splatting、mesh-lod、USD/SPZ 流式加载、accessibility、export-gltf、text（slug 字形，依赖外部 text-shaper）、gizmo、sprite/particle/volumetric-fog（可作「之后按需」）。
- **不移植第三方 vendor**：recast-navigation / manifold（CSG）/ text-shaper / navcat。
- **不做 WebGL fallback**（上游设计上也不做）。
- **远期观察**：native / wasm-gc 目标（需另做 GPU 后端，参考 moonwgpu Hal）；`@babylonjs/lite-compat` 那套类式兼容层不做。

---

## 7. 工具链：怎么开发、什么时候才需要 JS 生态

### 7.1 纯 `moon` 的开发闭环（主路径）

```bash
moon add andares/moonbaby             # 依赖（moon.mod: import { "andares/moonbaby@0.1.0" }）
moon check --target js                # 最快反馈，刷新 pkg.generated.mbti
moon test --target js                 # Node 里跑单测（mock GPU / 纯逻辑）
moon build --target js                # debug：产出 ESM + .js.map（含 .mbt 源码）
moon build --target js --release      # 发布（注意 release 的已知 bug，见 §7.2）
moon fmt && moon ide doc '@core.*'    # 格式化 / 查签名
moon doc --serve                      # 本地起 API 文档站
moon build --target js -w             # watch 重建（配合任意静态服务器手动刷新）
python3 -m http.server -d dist 8080   # 静态托管 demo（不需要 Vite）
```

**入口的两种写法**（都实测过）：

- **自启动**：`pkgtype(kind: "executable")` + `fn main` → 产物是 IIFE 脚本，页面 `<script src="main.js">` / `<script type="module">` 皆可（`fn main` 在 1.0 会从函数体推断 `async`/`raise`，所以 `create_engine` 这类 async API 可以直接在 main 里调）。
- **页面驱动**：`pkgtype(kind: "foreign_library")` + `options(link: { "js": { "format": "esm" } })` + `#export_name("boot")` → 产物是 ESM（`export { boot }`），页面 `import { boot } from "./main.js"`；同时自动产出 `.d.ts` 给 TS 项目用。

**浏览器调试**：debug 构建带 `.js.map`（含 `sourcesContent`），DevTools 里打断点直接落在 `.mbt`。没有内置 dev server，也不必要——`python3 -m http.server` 够用（three.mbt 的 demo 就是这么跑的）。

**Promise 的正确导出方式**（关键实测结论）：

```moonbit
// ❌ 直接给 #export_name 标 async：JS 侧签名变成 CPS 回调 (n, _cont, _err_cont)，不是 Promise
// ✅ 同步导出函数里用 Promise::from_async 包一层：
#export_name("create_engine")
pub fn create_engine(canvas : Canvas) -> @js_async.Promise[Engine] {
  @js_async.Promise::from_async(() => { do_create_engine(canvas) })
}
// ✅ 或者走回调风：on_done / on_error 标注参数 + 一个 *_promise 孪生（three.mbt 的做法）
```

### 7.2 什么时候必须 / 可选地借助 JS 生态工具链

| 场景 | 需要吗 | 说明 |
| --- | --- | --- |
| 写库、写 App、单元测试、浏览器调试 | **不需要** | 纯 `moon` + 静态服务器 + Chrome DevTools（source map） |
| 对照上游做差分测试（dev-only） | 需要 Node + `@babylonjs/lite` | 放独立 `tests/upstream/package.json`；不进 `moon.mod` 依赖（MoonBit 没有 devDependencies 概念） |
| 浏览器端到端/像素测试 | 需要 Chrome（可无头）或 Playwright | 本机已实测 `google-chrome --headless=new --enable-unsafe-webgpu --enable-unsafe-swiftshader` 下 `navigator.gpu` 可用 |
| 发布 npm 包给 JS 项目 | 需要 `npm publish`（CI 做） | 产物 = `moon build --target js --release` 的 ESM + `.d.ts` + 手写补充类型 + `package.json` |
| 宿主项目是 Vite/React 等 | 宿主自己的 bundler | 与我们无关；我们的产物是标准 ESM，Vite/Rollup 可直接吃 |
| 日常热更新 | 可选 | `moon build -w` + 手动刷新；想要真 HMR 再上 Vite/一个小 livereload 脚本，不是必需 |

**不推荐**把 Vite/npm 变成开发前提（那正是路线 A 的问题）：实测 MoonBit 源码不能用 `extern "js"` 直接 import npm ESM（`"lodash" "identity"` 只能绑到全局），一旦绑定 `@babylonjs/lite` 就必须额外写 JS 入口把 npm 包挂成全局，用户永远逃不开 bundler。

### 7.3 已知坑（实测/从先例得到）

1. **`extern "js"` 不支持 wasm-gc**（E4156）→ 含 `extern "js"` 的包要写 `supported_targets = "js"`，否则 `moon package`/`moon check`（默认 wasm）会报错。
2. **`moon package` 不看 `--target`**：靠 `preferred_target = "js"` + `supported_targets = "js"` 让它按 js 做内置 check（实测否则失败）。
3. **async 导出是 CPS**（不是 Promise）——必须像 §7.1 那样包；并且引入 `core/async` 会让最小 bundle 从 <1KB 涨到 ~57KB（未压缩 debug）。
4. **release 常量提升 bug**（three.mbt 的 `repro/release_hoist_cycle`，`moon 0.1.20261102`）：release 构建把字面量 hoist 成模块级 const，可能落到初始化它的值之后 → 需要给 release 留回归测试，必要时先以 debug 构建做 demo。
5. **DCE 以 `#export_name`/`main` 为根**：不写导出名字的 `pub fn` 不会出现在 JS 产物里（给人手动浏览的库里正常，给 JS 用时要注意）。
6. **`FixedArray[Float]` 不是 `Float32Array`**；`Bytes` 才是 `Uint8Array`。写 GPU buffer 要用 `Bytes` 或 JS helper 转 TypedArray。
7. **包不能循环 import**（同包内全部文件共享作用域）→ 互引类型必须合并到同一包。
8. **`#external type` 在 JS 后端是 `any`**：`.d.ts` 里会变 `any`，要 JS 侧类型友好得手写一层 `.d.ts` 或 wrapper。
9. **`#export_name` 不能用在泛型/可选参数函数/方法上**（FFI 文档规则）→ `facade` 层要用固定位置参数的薄包装。

---

## 8. 使用形态：这个包最终能被怎么用

### 8.1 形态 A：纯 MoonBit 应用（推荐主用法）

```moonbit
// moon.mod: preferred_target = "js"；moon.pkg: import { "andares/moonbaby" }

///|
fn main {
  let canvas = @facade.canvas_by_id("render")     // JsValue 句柄
  let engine = @core.create_engine(canvas)
  let scene = @core.create_scene_context(engine)
  let camera = @core.create_arc_rotate_camera(1.2, 1.1, 3.0, @math.Vec3::new(0.0, 0.0, 0.0))
  @core.attach_control(camera, canvas, scene)
  @core.add_to_scene(scene, @mesh.create_sphere(engine, diameter=1.0))
  @core.add_to_scene(scene, @core.create_hemispheric_light(direction=[0.0, 1.0, 0.0], intensity=1.0))
  @core.register_scene(scene)
  @core.start_engine(engine)
}
```

- 依赖：**仅** `moon` 工具链（无 npm）。
- 构建：`moon build --target js` → `_build/js/debug/build/<pkg>/main.js`。
- 部署：任意静态服务器；页面 `<script type="module" src="main.js">`（或 `<script>`）。

### 8.2 形态 B：JS/TS 项目 `import`（npm 包 `moonbaby`）

CI 产出一个 npm 包（**不是手写代码，是构建产物 + 薄壳**）：

```text
moonbaby/                          (npm)
├── package.json                   {"type":"module","exports":{".":"./dist/moonbaby.js"}, ...}
├── dist/moonbaby.js               ← moon build --target js --release 的 ESM
├── dist/moonbaby.d.ts             ← 自动生成 + 手写补充（Canvas 等 any 换真类型）
├── dist/moonbit.d.ts
└── dist/element.js                ← 可选：Web Component 壳
```

```js
import { mount } from "moonbaby";
const app = mount(canvas, { environment: "/sky.hdr", model: "/boombox.glb" });
app.setCamera({ alpha: 1.2, beta: 1.1, radius: 3 });
app.dispose();
```

- 依赖：`npm i moonbaby`；宿主用 Vite/Rollup 或 `<script type="importmap">`。
- 注意：`facade` 导出面要紧凑（DCE 原因），并给 `.d.ts` 补真类型。

### 8.3 形态 C：Web Component（`<moonbaby-scene>`）

```html
<moonbaby-scene src="/boombox.glb" skybox="/sky.hdr" height="480"></moonbaby-scene>
<script type="module" src="./moonbaby-element.js"></script>
```

- 实现：`extern "js"` 内联 lambda 里 `class extends HTMLElement` + `customElements.define("moonbaby-scene", …)`（已实测可编译）——**可以直接写在 MoonBit 的 `web` 包里**，也可以是一个 ~100 行的外部 JS 壳（更灵活：attribute 映射、ResizeObserver、Shadow DOM）。
- 生命周期映射：`connectedCallback` → 建 canvas + resize observer + `create_engine`；`disconnectedCallback` → `dispose_scene`/`dispose_engine` + 断 observer；`attributeChangedCallback` → 改配置。
- 适合：嵌入 CMS/文档/低代码页面，宿主只写 HTML。
- 限制：需 `HTMLElement`（Node/SSR 环境不可用）；WebGPU 需安全上下文（https/localhost）。

### 8.4 形态 D：无构建静态引用（CDN / demo 单页）

- 把打好的一份 `moonbaby.js` 放静态目录，页面直接 `<script type="module">import { create_engine } from "./moonbaby.js"</script>`。
- 适合：文档示例、单文件 HTML demo、无需 npm 的内网页面。和形态 B 是同一份产物，只是不经过 npm。

### 8.5 形态 E：headless / 其它后端（远期）

- **Headless（现在就能做）**：对应上游 null engine 的思路——`math`、`core` 里不碰 GPU 的部分（变换、场景图、动画求值、glTF 解析、碰撞射线）可编 **wasm-gc / native**，跑在 Node/服务器上做确定性模拟与测试（`moon test` 默认后端就是 wasm）。
- **Native / wasm-gc 渲染（远期）**：wasm-gc 不支持 `extern "js"`（实测），需要独立 GPU 后端（moonwgpu 的 Hal 思路 / wgpu-mbt）。`gpu` 包做 seam 就是为这一天留的。

**形态对照表**

| 形态 | 谁用 | 需要 npm? | 需要 bundler? | 产物 | 现状 |
| --- | --- | --- | --- | --- | --- |
| A 纯 MoonBit 应用 | MoonBit 开发者 | 否 | 否 | `main.js`（IIFE/ESM） | 立即可用 |
| B npm ESM 包 | JS/TS 项目 | 是（`npm i moonbaby`） | 建议有（也可 importmap） | `dist/moonbaby.js` + `.d.ts` | M2 之后 |
| C Web Component | HTML 页面/CMS | 可选（也可直接 `<script>` 引） | 否 | `element.js` + bundle | M2 之后 |
| D 静态引用 | demo/文档 | 否 | 否 | 单文件 `moonbaby.js` | 立即可用 |
| E headless/native | 服务器/测试/远期渲染 | 否 | 否 | wasm-gc / native | 纯逻辑部分随 M1 起可用 |

---

## 9. 调试与验证策略

| 层 | 手段 | 说明 |
| --- | --- | --- |
| 纯逻辑（math/解析/状态机） | `moon test`（wasm）/ `moon test --target js` | 不依赖浏览器/GPU，CI 最快的一层 |
| GPU 调用层（`gpu` 包） | **录制型 mock**：照 three.mbt 的 `gpu_spec.mjs` + `gen_gpu_mock.mjs` 生成一个记录调用的假 `navigator.gpu`，逐条比对调用序列；外加 `gpu_usage` 覆盖检查 | 不依赖真 GPU 就能测「我们发起了正确的 WebGPU 调用」 |
| 渲染器整体（场景→GPU调用） | **差分测试**：同一场景分别跑上游 `@babylonjs/lite`（Node + 录制 mock / null engine）与 moonbaby，比较调用序列 | 等价于 three.mbt 的 `diff/`；上游有 175 个 lab 场景可借用 |
| 真 GPU 像素 | **无头 Chrome + SwiftShader**（本机实测可用）：跑同场景截图，逐像素对比上游 golden | 需要 golden 图；可用上游 Playground/lab 的基准或自建 |
| 源码级调试 | debug 构建的 `.js.map`（含 `.mbt` 源文）+ Chrome DevTools | 断点落在 MoonBit 源码 |
| 发布前 | `moon check --deny-warn` + `moon fmt` + release 构建回归（§7.3 第 4 条） | |

---

## 10. 文档与 AI Skill

目标：**AI（和人类）不用读 JS 源码就能写出正确的 moonbaby 代码**，并且能自动发现「API 漂移」。

1. **仓库内**：
   - `AGENTS.md`：仓库级硬约束（同 babylite skill 的写法）。
   - `PORTING.md`：移植约定（命名、类型映射、文件对照、scratch let 前缀、禁改文件、每个上游文件→一个 `.mbt`、测试命名）——直接照 three.mbt 的 `PORTING.md` 体例裁剪。
   - `README.mbt.md`：可执行文档（`moon test` 会跑代码块）。
   - `docs/parity.md`：**自动生成**的覆盖表（上游 `index.d.ts` 导出清单 ↔ moonbaby public API 的 `.mbti`），标 `ported / partial / skipped`；CI 检查上游新版本带来的差异。
   - `pkg.generated.mbti` + `///` 文档注释 → `moon doc --serve`、`moon ide doc '@pkg.*'` 是**权威签名源**（AI 不该凭空写签名）。
2. **上游资产复用**：`~/.agents/skills/babylite/` 里 61 页 Architecture Specification 是「可重生成整个引擎」级别的规格书；把它映射成 moonbaby 的 **包级 spec 文档**（每个包一份 `spec.md`），移植时先读 spec 再读 JS。
3. **对外 Skill**：`skills/moonbaby/SKILL.md`（随仓库分发，另可发独立包），结构参照 babylite/three 的 skill：
   - 路由表：效果 → 用哪些 API（「我想加一盏方向光」→ `create_directional_light` + `setShadowTaskCasterMeshes` …）；
   - **映射表**：Babylon Lite 的 TS 函数 → moonbaby 的 snake_case 名（以及「Lite 文档里的哪些条目已支持/未支持」）；
   - 反模式/坑清单：§7.3 全部 + 运行时（`registerScene` 前必须 `enable_*`；`addToScene` 一个都不能忘；`loadEnvironment` 的 `brdfUrl` 必填；`loadGltf` 传给 engine 等——从 babylite skill 的高频陷阱表翻译）；
   - 构建/测试/调试命令清单 + 最小模板（§8.1/8.2/8.3 的三个）；
   - **与 babylite skill 分工**：语义/设计问题查 babylite（离线快照），moonbaby 的签名查 `moon ide doc` + `.mbti`。
4. **AI 协作流水线**：因为上游 docs 有 one-shot 架构规格、上游代码有 `index.d.ts`、我们又有 `parity.md` 覆盖表，AI 的手改范围可以限定在「单包 + 单文件」，每轮用 `moon check`/`moon test`/差分测试收敛。

---

## 11. 路线图（里程碑）

| 阶段 | 内容 | 出口判据 |
| --- | --- | --- |
| **M0 · 骨架与 spike**（1–2 周） | 模块/包骨架；`gpu` 包（spec 生成绑定 + 录制 mock）；最小「清屏 + 三角形」demo；`moon test --target js` + 无头 Chrome 测试管线（截图像素读回）；CI | 纯 moon 构建出页面在 Chrome 无头里画出三角形；CI 绿 |
| **M1 · 核心渲染链路** | `math`；`core`（engine/scene/camera/light/transform）；`mesh` 工厂（sphere/box/ground）；`material`（PBR 最小 + Standard 最小）+ `shader` 组合器最小；`frame_graph` 最小；`texture` 基础；PBR 球 demo（可交互相机） | 能画出带光照的 PBR 球（↔ 上游 Scene 1/2 级别）；差分测试比较 GPU 调用序列通过 |
| **M2 · 可用引擎** | PBR 完整片段（IBL/clearcoat/sheen/transmission/…按需）+ Standard 完整；textures（KTX2/mipmap）；`loaders`（glTF/GLB、env/HDR）；shadow（ESM/PCF）；animation/skeleton/morph；`facade` ESM + `.d.ts`；npm 包 + `<moonbaby-scene>`；`skills/moonbaby` 初版 | 打开一个 BoomBox/飞行头盔级别的 glTF 场景（↔ 上游 Scene 1/30 级别）；npm 包可被 Vite 项目 import；skill 可用 |
| **M3 · 深化**（按需） | thin instances、picking（GPU/CPU）、CSM、grid material、shader material、device-lost recovery、`parity.md` 覆盖表到核心子集 100% | 视需求 |
| **不做** | 见 §6.4 | |

---

## 12. 风险与对策

| 风险 | 对策 |
| --- | --- |
| **规模**（全量 14.4 万行 JS ↔ three.mbt 34 万行 MoonBit） | 严格分期（M0→M1→M2），先窄后宽；每阶段都「可运行」；不追全量 |
| **上游周更漂移**（61 release，近月 12 个） | **钉死上游基线**（例如 1.48.0，写进 `UPSTREAM_VERSION`）；`parity.md` 自动对比新版本导出差异；不实时跟版本，按里程碑对齐 |
| **MoonBit 工具链边界**（wasm-gc 无 extern "js"、async 导出是 CPS、release hoist bug、fixedarray 转换） | 全部写进 `PORTING.md` 与 skill 的坑清单；CI 加 release 构建回归；`facade` 层集中封装 Promise 桥与 TypedArray 转换 |
| **MoonBit 包不能循环依赖** | `core` 宽包合并互引类型；上层只依赖下层（§6.1） |
| **WGSL 组合器移植工作量大**（`material` 2.27 万行 JS，其中大量 WGSL 模板字符串） | 拆成「片段表 + 组合器」；WGSL 模板用 MoonBit 多行字符串直译；先做 PBR 最小（单灯→多灯→IBL）分步验证 shader 输出与上游逐字节对比（three.mbt 有 shader diff 做法可借） |
| **动态 JS 语义**（getter/setter、`ObservableVec3` 回调、可选 union 参数、`WeakMap` 侧表、`any`） | 统一规则：元数据进 struct 字段（替 WeakMap）；写入副作用改 setter（替 getter/setter）；union 改常量 enum；可选参数用标注默认值 |
| **性能**（MoonBit→JS 有装箱/`Math.fround` 开销） | 每阶段做 bench（对比同场景上游 JS）；热点走 `Bytes`/TypedArray 且减少跨 `extern` 调用；必要时把热点下沉到 `extern "js"` 内联函数 |
| **许可** | 仓库 `LICENSE = Apache-2.0`，保留上游 `NOTICE.txt` 的归属声明，README 注明「derived from @babylonjs/lite vX.Y」；不引入上游的 vendor 第三方库代码 |

---

## 13. 需要崔总拍板的问题

1. **路线**：确认走 **B（MoonBit 原生重写，API 形状对齐 Babylon Lite）**，而不是 A（npm 绑定）或混合？
2. **首发布范围**：M1（PBR 球）就作为一个可发布的 0.x，还是攒到 M2（glTF viewer）再发？
3. **npm 包 / Web Component**：是否第一版（M2）就要 `moonbaby` npm 包 + `<moonbaby-scene>`，还是先纯 MoonBit 侧？
4. **命名**：mooncakes 模块名 `andares/moonbaby`（发布需 `moon login`）、npm 包名 `moonbaby`（可能被占用，备选 `@andares/moonbaby`）；是否现在就去占位？
   - 查证（2026-12-29）：mooncakes 的命名空间**锁死为账号用户名**、一账号一个命名空间。官方 Module Configuration 文档：「For modules published to mooncakes.io, the module name must begin with the username」；注册表对不匹配的模块返回 403 `User mismatch: The username in the module config file (…) does not match the authenticated user's username (…)`（社区已发布模块 PUBLISHING.md 记录）。mooncakes.io 注册页提供「Continue with GitHub」或「邮箱注册（Username 可自选）」。账号 `andares` 已存在（GitHub 登录，0 个已发布模块），因此 `andares/moonbaby` 无需再注册账号；只有想要独立命名空间（如 `moonbaby/…`）才需要另注册账号。`moonbitlang`、`moonbit-community` 是各自独立的账号命名空间（头像为空、非个人 GitHub 账号）。
5. **API 对齐度**：严格镜像上游函数名/拆分（snake_case 机械映射，便于直接套 Babylon Lite 文档/skill），还是允许 MoonBit 化重排（更顺手但文档对照要维护映射表）？我推荐**镜像 + 机械映射**，映射表自动生成。

---

## 附录 A · 本次实测记录（可复现）

| # | 命令/最小复现 | 结果 |
| --- | --- | --- |
| 1 | `moon version --all` | `moon 0.1.20261218 (6ec65ea 2026-12-18)` / `moonc v1.0.0-rc3+59b6157b9 (2026-12-22)` / `moonrun 0.1.20261218` |
| 2 | `extern "js" fn f(c : Int) -> Int = "(c) => c"`，`moon build --target wasm-gc` | `E4156: extern "js" is unsupported in wasm-gc backend.` |
| 3 | `pkgtype(kind:"foreign_library")` + `options(link:{"js":{"format":"esm"}})` + `#export_name("hello")` | 产出 `probe.js`（`export { … as hello }`）+ `probe.d.ts` + `moonbit.d.ts`；`probe.d.ts` 里 `Canvas`（`#external type`）为 `any` |
| 4 | 未写 `#export_name` 的 `pub fn` | 不出现在产物（DCE 以导出为根） |
| 5 | `#export_name` 标 `async fn` | JS 侧签名变成 `f(n, _cont, _err_cont)`（CPS），`.d.ts` 签名也如此 |
| 6 | `@js_async.Promise::from_async(() => { … })` 放在同步 `#export_name` 函数里 | 编译通过；`.d.ts` 返回 `any`（即 JS Promise）；引入 `core/async` 后最小 bundle ~57 KB（debug，未压缩）；无 async 时 <1 KB |
| 7 | `async test` + `@js_async.Promise::wait(js_resolve_int(...))`，`moon test --target js` | 通过（1/1） |
| 8 | `moon build --target js`（debug） | 产出 `main.js` + `main.js.map`（`sourcesContent` 含 `.mbt` 源文，`sources: ["/…/probe.mbt"]`） |
| 9 | `moon package --list` | 无 `preferred_target`/`supported_targets` 时失败（check 走 wasm）；二者设为 `"js"` 后通过，且归档包含任意 `glue.js` |
| 10 | `fn f = "lodash" "identity"` | 生成 `lodash.identity(…)`（全局引用），不是 `import` |
| 11 | `Bytes`、`FixedArray[Float]` 传给 `extern "js"` | `Bytes`→`new Uint8Array([...])`；`FixedArray[Float]`→`[Math.fround(1), …]`（普通数组，**非** `Float32Array`） |
| 12 | `extern "js"` 内联 `customElements.define(name, class extends HTMLElement {…})` | 编译通过 |
| 13 | `google-chrome --headless=new --enable-unsafe-webgpu --enable-unsafe-swiftshader --virtual-time-budget=5000 --dump-dom <page>` | `navigator.gpu: true \| adapter: yes \| device: yes` |
| 14 | `moon build --help` / `moon doc --help` | 有 `-w, --watch`；`moon doc --serve` 可起文档服务 |
| 15 | `moon search webgpu` / `moon view tonyfettes/webgpu` | `moonbitstack/moonwgpu`、`Milky2018/wgpu_mbt` 存在；`tonyfettes/webgpu@0.1.7` 用旧清单不可用（`moon fetch` 报错） |
| 16 | `npm view @babylonjs/lite` + 下载 tarball 统计 | 1.48.0；2,988 文件；57,027,312 B；`index.d.ts` 19,253 行 / 1,310 函数 / 668 interface / 129 type / 142 const / 7 enum / 4 class；`lib` 1,521 个 JS；排除 vendor 后 143,702 行；CHANGELOG 61 个版本；近月 12 个 release |

## 附录 B · 规模数据（上游 `lib/` 分目录行数，排除 vendor）

| 目录 | 行数 | 目录 | 行数 |
| --- | ---: | --- | ---: |
| material | 22,674 | mesh | 7,640 |
| post-process | 8,715 | loader-gltf | 7,355 |
| flow-graph | 7,739 | physics | 5,692 |
| frame-graph | 5,056 | particle | 5,015 |
| texture | 4,795 | volumetric-fog | 4,655 |
| sprite | 4,513 | gizmo | 3,486 |
| picking | 3,380 | shadow | 3,296 |
| export-gltf | 3,288 | mesh-lod | 3,028 |
| engine | 2,833 | camera | 2,666 |
| light | 2,558 | text | 2,526 |
| scene | 2,524 | loader-splat-stream | 2,484 |
| math | 2,461 | audio | 2,392 |
| xr | 2,386 | (root) | 2,192 |
| compute | 2,127 | animation | 1,972 |
| gaussian-point-splatting | 1,734 | loader-usd | 1,541 |
| navigation | 1,370 | loader-splat | 1,331 |
| loader-env | 1,094 | shader | 1,012 |
| … | | **合计** | **143,702** |

（完整 40 项见调研脚本输出；本表列出前 30+）

## 附录 C · 参考

- 上游包：`@babylonjs/lite@1.48.0`（npm），仓库 https://github.com/BabylonJS/Babylon-Lite ；文档 https://doc.babylonjs.com/lite/
- 官方架构规格（离线快照）：`~/.agents/skills/babylite/references/raw-doc/architecture/`（61 页）
- MoonBit 语言/工具链速查：`~/.agents/skills/moonbit/`（源仓库 `andares/babylite` 的 `skills/moonbit`）
- 先例：`moonbit-community/three`（https://github.com/moonbit-community/three.mbt）、`moonbitstack/moonwgpu`（https://github.com/moonbitstack/moonwgpu）、`Milky2018/wgpu_mbt`（https://github.com/moonbit-community/wgpu-mbt）
