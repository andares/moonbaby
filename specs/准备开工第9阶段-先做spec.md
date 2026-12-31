# SPEC: S9 发布形态 —— facade（ESM + `.d.ts`）、npm 包配置、Web Component、skill 发布准备与 parity 0.1.0 收口

> 状态：已批准并实现（2027-01-01，自动验证通过，待人工验收）。崔总批注已落实：① `skills/moonbaby/SKILL.md` 状态段与包清单补上 S9；② `app.capture()` 进 `moonbaby.d.ts`；③ parity 收口状态词用 `out-of-0.1.0:<category>`。本轮只做发布前准备：禁止任何真实发布（`moon publish` / `npm publish` / `moonx moonbit-community/skills publish`，含 `--dry-run`），发布前配置不做实跑检验；实际发版构建与优化由崔总亲自指导的下一轮完成。
> 阶段定位：S0–S9 的第十个阶段（S0 骨架 → S1 math + gpu → S2 核心闭环 → S3 几何/纹理/Standard → S4 PBR + composer → S5 环境/IBL → S6 glTF + thin instances → S7 阴影 + picking + 生命周期 → S8 动画 → **S9 发布形态**）。上游基线仍固定 `@babylonjs/lite@1.48.0`。

## Context

S0–S8 的库能力已经齐备（math / gpu 契约 / gpu-js / gpu-mock / mesh / texture / environment / shader / material / core / gltf / picking / web），但对外只有 MoonBit 侧 API。`moonbaby/web` 是 MoonBit 回调式（`on_done~` / `on_error~`）加 `@js.JsValue` canvas；仓库里唯一的 `#export_name` 导出是各 demo 的 `run_demo`，没有任何面向 JS/TS 的库入口。JS/TS 项目今天无法使用 moonbaby。

`docs/plan-v2.md` §3 给 S9 的定义是「发布形态」：`facade`（ESM + `.d.ts`）、npm 包、Web Component、skill 发布、`parity.md` 全量、0.1.0 发布，出口判据是「外部 MoonBit 项目 `moon add` 可用；Vite 项目 `npm i` 可用；skill 装好可用」。`docs/plan.md` §8 已给出形态 B/C 的设计（npm 包 = 构建产物 + 薄壳；Web Component 可以是 ~100 行外部 JS 壳），§6.1 与 §7.3 给了导出面的硬约束：`#export_name` 只能用在固定位置参数的非泛型函数上、async 导出是 CPS、`#external type` 在 `.d.ts` 里是 `any`、DCE 以导出为根。

现状盘点（2027-01-01 实测）：`moon whoami` = `Not logged in`；npm registry 可达，`moonbaby` 与 `@andares/moonbaby` 均 404（未被占），`moonkit` 已被占（1.0.4），`@andares/moonkit` 404；`docs/parity.md` 的 2262 个上游符号 = 205 `ported` + 153 `partial` + 1904 `deferred`（全部仍是 `deferred:S3+`，从未细分）；`skills/moonbaby/SKILL.md` 未发布，仓库没有 `scripts/` 目录；没有 `.moonignore`；`moon package --list`（S0 起登记在 `FUTURE.md` 的待验项）从未跑过。

本轮边界（崔总 2027-01-01 指示）：只做发布前配置与准备，禁止真实发布，发布前配置不做实跑检验（避免真的推东西出去）；准备工作完成后由崔总亲自指导实际发版构建与优化。因此 S9 的出口判据在本轮改写为「发布前配置齐备 + facade 在本地可用 + 全部门绿」，而「外部 `moon add` / Vite `npm i` / skill 装好可用」三条真实可用性验证留到发版轮。

## Goal

仓库新增 js-only 包 `moonbaby/facade`，只导出极简的 `mount(canvas, options) -> Promise<App>`，JS/TS 侧可以加载 glTF、挂 HDR/`.env` 环境、摆放 primitives、开阴影、按 clip 名播放/定位动画、接 picking 回调。`tools/build_npm_package.sh` 能产出完整的 npm 包目录（release ESM + 手写 `.d.ts` + `element.js` + `package.json` + README/LICENSE/NOTICE）。`demo/08-embed` 静态页用 `<moonbaby-scene>` 与 facade 产物在无头 Chrome 里渲染并通过 DOM 契约。1904 个 deferred 符号完成 0.1.0 收口分类，核心子集缺口按大致范围登记进 `FUTURE.md`。skill 与发版 workflow 的发布前配置齐备但不触发。`tools/ci.sh` 全绿。本轮不产生任何对外发布。

## Scope

### In

- `moonbaby/facade`（js-only）：`FacadePlatform` trait、选项解析、`mount` 编排、app 方法对象、Promise 桥、`#export_name("mount")`。
- 手写 `dist/moonbaby.d.ts` 与 `tsc --noEmit` 类型门。
- `dist/element.js` + `dist/element.d.ts`：外部 JS 壳 Web Component。
- `tools/build_npm_package.sh`：npm 包目录生成（`name` 为变量、`version` 取自 `moonbaby/moon.mod`）。
- `demo/08-embed`（静态页 + 手写 JS）与 `tools/build_demo_site.sh` / `tools/check_demo.sh` / `tools/ci.sh` 的 08 特例。
- Vite 示例工程与 `tools/check_npm_package.sh`（本轮只写不跑）。
- parity 0.1.0 收口分类（`tools/parity.mbtx` + 分类清单 + `docs/parity.md` 汇总）与 `FUTURE.md` 核心子集缺口登记。
- skill 发布准备：`tools/check_skill_package.sh`（frontmatter/大小/名字规则校验，接 `ci.sh`）、`scripts/install-skills.sh`、`docs/release.md`。
- `.github/workflows/release.yml`（写但不触发）。
- 文档同步：README（英/中）、`docs/demos.md`、`AGENTS.md`（硬规则 9 的 npm 部分、Layout、change impact 索引）、`specs/PLAN.md`、`.agents/memory/ARCHITECTURE.md`、`moonbaby/PORTING.md`。
- S4–S8 验收记录补写（`.agents/memory/FINISHED.md` 摘要；UAT 台账由 `/ask-uat` 流程写）。

### Out

- 任何真实发布：`moon publish`、`npm publish`、`moonx moonbit-community/skills publish`（含 `--dry-run`）。
- `moonkit` 的 npm 包（facade 产物已内含 `moonkit/js`）。
- facade 的中层或全量 API 导出（只导出 `mount`）。
- 新增上游 API 移植（parity 只分类，不移植）。
- minify、bundle 优化、性能优化、release 产物调优（发版轮由崔总指导）。
- skill 去上游化、文档站、对外差异映射文档、MoonBit 本土化改写（`FUTURE.md` 既有条目）。
- native 后端与跨后端一致性。
- `tools/check_npm_package.sh` 的实跑（`npm pack` / 本地 tarball 安装 / Vite build）。

## Decisions

- **D1 发布边界**：只做发布前配置与准备；禁止任何真实发布（含 `--dry-run`）；实际发版构建与优化由崔总指导的下一轮完成。（崔总 2027-01-01）
- **D2 本地验证边界**：允许纯本地归档检查（`moon build --target js --release`、`moon package --list`、tsc 门、库门、demo/08 无头 Chrome）；npm 打包链（`npm pack` / 本地 tarball 安装 / Vite build）脚本只写不跑。（崔总问答）
- **D3 npm 包名**：unscoped `moonbaby`（实测 404 未被占）；`moonkit` 不发 npm 包，`AGENTS.md` 硬规则 9 的 npm 部分同步改为「只发 `moonbaby`」。（崔总问答 + 实测）
- **D4 facade 导出面**：只导出 `mount`（`#export_name("mount")`，固定位置参数、非泛型、非方法）；高级用法留在 MoonBit 侧。（崔总问答 + `docs/plan.md` §6.1 的 DCE 约束）
- **D5 `mount` 覆盖范围**：model / environment / camera / shadows / background / primitives（PBR 或 Standard 材质）/ animation（按 clip 名 play、pause、stop、seek）/ onPick / toneMapping（exposure、contrast）。（崔总问答）
- **D6 Web Component**：外部手写 JS 壳 `dist/element.js`（约 100 行：observedAttributes + Shadow DOM canvas + ResizeObserver + mount/dispose）；MoonBit 侧不感知 element。（崔总问答 + `docs/plan.md` §8.3）
- **D7 类型声明**：手写面向使用者的 `dist/moonbaby.d.ts`（真类型，不暴露 `any` / `MoonBit.Unit`）+ `tsc --noEmit` 类型门（固定 TypeScript 版本，沿用 `.repos/typescript` + sha256 的既有做法）。（崔总问答）
- **D8 产物形态**：`moon build --target js --release` 原样输出（带 sourcemap），不 minify、不引入 bundler。（崔总问答）
- **D9 parity**：只做 0.1.0 收口分类，不新增移植；分类清单手写、`tools/parity.mbtx` fail-closed 校验；核心子集缺口按「大致范围」登记进 `FUTURE.md`。（崔总问答 + 追加指示）
- **D10 demo/08**：静态页做并验（`tools/check_demo.sh` + `tools/ci.sh` + `tools/build_demo_site.sh` 特例）；Vite 示例工程与 `tools/check_npm_package.sh` 只写不跑。（崔总问答）
- **D11 skill**：只做发布准备——`SKILL.md` 正文不动（仍声明配套 babylite），加校验门、`scripts/install-skills.sh` 与 `docs/release.md` 发布命令；不跑 publish。（崔总问答）
- **D12 发版 workflow**：写 `.github/workflows/release.yml`（tag 或 `workflow_dispatch` 触发、凭据走 secrets），本轮不触发、不验证。（崔总问答）
- **D13 S4–S8 视为已验收**（崔总问答）；本轮只补写验收记录，不改代码验收状态。
- **D14 facade 可测性**（推荐）：平台能力经 `FacadePlatform` trait 注入，生产实现委托 `@web`，测试用 `@gpu/mock` + stub platform，使 facade 在 Node 里达成 100% 分支覆盖，不重构 `web` 现有 fake DOM。
- **D15 `app.capture()` 作为公开方法进 `.d.ts`**（推荐）：返回 `{ width, height, data: Uint8Array }`；demo/08 的像素与帧 hash 契约需要回读，它本身也是通用截图能力。见 Open questions #2。
- **D16 demo/08 的产物来源**（推荐）：demo/08 使用 `tools/build_npm_package.sh` 产出的 release `dist/`（与 npm 包同源），不用 debug bundle，这样 demo/08 同时是 release 产物的真实浏览器回归。

## Approach

### 1. facade 包与导出面

`moonbaby/facade/moon.pkg` 声明 `import { core, web, gltf, picking, material, mesh, texture, environment, math, gpu, moonkit/js }`、`pkgtype(kind: "foreign_library")`、`options(link: { "js": { "format": "esm" } })`、`supported_targets = "js"`。文件按职责拆：`platform.mbt`（trait 与平台记录类型）、`platform_web.mbt`（生产实现）、`options.mbt`（JsValue 选项解析、校验与默认值）、`promise.mbt`（Promise 桥与错误对象）、`app.mbt`（app 状态、JS 方法对象、幂等 dispose）、`mount.mbt`（编排与失败释放）、`exports.mbt`（`#export_name("mount")`）。

导出面只有 `mount(canvas, options)`。其余函数保持包内可见或 `pub` 但不写 `#export_name`，因此不进 JS 产物（DCE 以导出为根）。

### 2. Promise 桥与 app 方法对象

`mount` 是同步函数并返回 JS Promise：`extern "js" fn promise_with_resolvers() -> @js.JsValue` 返回 `{ promise, resolve, reject }`（`Promise.withResolvers` 不可用时退回手写 `new Promise`），编排成功时 `resolve(app)`、失败时 `reject(error)`。不使用 `core/async` 的 `Promise::from_async`（`docs/plan.md` 附录 A #6：引入后最小 bundle 约 57 KB）。

app 是普通 JS 对象，方法由 MoonBit 闭包经 `extern "js"` 挂载；先例是 `moonbaby/web/dom_ffi.mbt` 的 `js_add_listener`，它直接把 `(@js.JsValue) -> Unit` 当 JS 回调用。app 状态（engine、scene、camera、picker、manager、groups、canvas、disposed）留在 MoonBit 侧，方法体只做「读参数 → 调 core/web → 写回状态」。

### 3. 平台注入与可测性

`FacadePlatform` trait 覆盖 facade 用到的全部平台能力：`create_engine(canvas, options, on_done, on_error)`、`load_gltf(engine, url, on_done, on_error)`、`load_environment(scene, url, on_done, on_error)`、`attach_control(camera, canvas, scene)`、`start_engine(engine)` / `stop_engine(engine)`、`resize_engine(engine)`、`start_animation_manager(manager)` / `stop_animation_manager(manager)`、`pick_async(picker, x, y, on_done, on_error)`、`add_canvas_click_listener(canvas, cb)` / `remove_canvas_click_listener(canvas, cb)`。picker 的创建与销毁（`create_gpu_picker` / `dispose_picker`）是纯层调用，直接用，不进 trait。

生产实现逐个委托 `@web`。测试用 stub：`create_engine` 走 `core.create_engine_with(mock.gpu(), mock.surface(), …)`，其余方法记录调用并可注入失败。这样 facade 的编排与选项解析在 Node 里达成 100% 分支覆盖，真实 DOM/WebGPU 路径由 demo/08 无头 Chrome 覆盖，`web` 现有 fake DOM 一行不动。

### 4. mount 编排顺序

顺序对齐 demo05/06/07 已验证的路径，环境与 image processing 必须在注册前完成。

1. 解析并校验 options；非法值直接 reject，不创建任何资源。
2. `platform.create_engine(canvas, SurfaceOptions::new(msaa_samples=4), …)`。
3. `create_scene_context(engine.surfaces[0])`；`background` → `scene.set_clear_color`；`toneMapping` → `set_scene_image_processing`（注册前）。
4. 相机：`create_default_camera(scene)`，有 `camera` 选项时用 `create_arc_rotate_camera(alpha, beta, radius, target)`；`scene.set_camera(Some(camera))`。
5. 灯光：半球光（intensity 0.6）；`shadows: true` 时再加方向光并建 PCF 方向阴影生成器。
6. primitives：`create_sphere` / `create_box` / `create_ground` / `create_plane` / `create_torus` + `set_material`（PBR 或 Standard）+ `position()` / `rotation_quaternion()` / `scaling()` + `add_to_scene`。
7. `model`：`platform.load_gltf(engine, url)` → `add_to_scene(scene, SceneEntity::Container(container))`，记下 `container.animation_groups`。
8. `environment`：按扩展名分派 `load_hdr_environment`（`.hdr`）或 `load_environment`（`.env`），在注册前完成。
9. 注册：`shadows` → `register_scene_with_shadow_support` + `set_shadow_task_caster_meshes` + 逐 mesh `set_receive_shadows(true)`；否则 `register_scene`。
10. `platform.attach_control(camera, canvas, scene)`。
11. `onPick`：`create_gpu_picker(scene)` + canvas click → `platform.pick_async` → 回调 JS `onPick`。
12. animation：`create_animation_manager` + `add_animation_groups` + `platform.start_animation_manager`；`animation.autoplay !== false` 时播放 `animation.clip ?? groups[0]`。
13. `platform.start_engine(engine)` → `resolve(app)`。

### 5. 失败与释放

任一步 `on_error` 时构造错误对象 `{ code, message }`（`code` 是上游 LiteError code，`message` 来自 `decode_error`），逆序释放已建资源（`stop_animation_manager` → `dispose_picker` → `dispose_scene` → `dispose_engine`），然后 `reject`。`dispose()` 幂等，重复调用不报错；`dispose()` 之后所有 app 方法变成 no-op。这与 S7 生命周期入口一致：`dispose_engine` 仍要求 scene 资源由各自 owner 先释放。

### 6. Web Component（element.js）

手写 `dist/element.js`（ESM，`import { mount } from "./moonbaby.js"`）。`class MoonbabyScene extends HTMLElement`，`observedAttributes = ["src", "skybox", "camera", "shadows", "background", "autoplay"]`。`connectedCallback` 在 Shadow DOM 里建 `<canvas>`（`width:100%; height:100%`）与 `ResizeObserver`（回调 `app.resize()`），然后 `mount(canvas, {...})`；`disconnectedCallback` 断开 observer 并 `app.dispose()`；`attributeChangedCallback` 在已挂载时按「dispose + 重新 mount」处理（简单一致，不做增量更新）；`camera` 属性是 JSON（`{"alpha":1.2,"beta":1.1,"radius":3}`）；属性缺失时不传对应 option。`dist/element.d.ts` 声明 `HTMLElementTagNameMap["moonbaby-scene"]`。限制写进 npm README：需要 `HTMLElement`（SSR 环境不可用），WebGPU 需安全上下文（https 或 localhost）。

### 7. npm 包目录与构建脚本

`tools/build_npm_package.sh [out]`（默认 `_build/npm/moonbaby`，纯本地、不发布）：

1. `moon build --target js --release`；
2. 复制 `_build/js/release/build/andares/moonbaby/facade/facade.js` 为 `dist/moonbaby.js`（带 `.js.map`），并断言产物无 `import` 语句（自包含 ESM）；
3. 复制 `moonbaby/facade/npm/` 下的手写文件：`moonbaby.d.ts`、`element.js`、`element.d.ts`、`README.md`；
4. 复制 `moonbaby/LICENSE` 与 `moonbaby/NOTICE`；
5. 生成 `package.json`：`name` 取 `MOONBABY_NPM_NAME`（默认 `moonbaby`）、`version` 从 `moonbaby/moon.mod` 读、`type: "module"`、`sideEffects: false`、`exports`（`.` 与 `./element` 各带 `types` + `import`）、顶层 `types`、`files`、`license`、`repository`、`keywords`、`description`；
6. 打印产物清单与体积。

release 下 foreign_library 的产物路径需在 M3 实测确认（debug 下 demo 的路径是 `_build/js/debug/build/<module>/<pkg>/<pkg>.js`）。

### 8. 类型声明与 tsc 门

`moonbaby/facade/npm/moonbaby.d.ts` 手写 `MountOptions`、`CameraSpec`、`PrimitiveSpec`（按 `kind` 判别的联合）、`MaterialSpec`、`AnimationSpec`、`ToneMappingSpec`、`PickInfo`、`MoonbabyError`、`MoonbabyApp` 与 `export function mount(canvas: HTMLCanvasElement, options?: MountOptions): Promise<MoonbabyApp>`。

`tools/check_npm_types.sh` 用 `tools/fetch_typescript.sh` 缓存的固定 TypeScript 5.9.3（`.repos/typescript`，sha256 校验）跑 `tsc --noEmit --strict`，输入是 `moonbaby/facade/npm/types_test.ts`：每个导出类型与方法各一个正例，外加若干 `@ts-expect-error` 负例（错误字段、错误 `kind`、错误方法名）。M3 实测确认 `tsc` 入口（预期 `node .repos/typescript/lib/tsc.js`）。该门串入 `tools/ci.sh`。

### 9. demo/08-embed 与站点/门特例

`demo/08-embed/` 只有 `index.html` 与 `main.js`（手写 ESM，`import { mount } from "./dist/moonbaby.js"` 与 `import "./dist/element.js"`），页面同时放一个 `<moonbaby-scene>` 和一个直接 `mount()` 的 canvas，资产复用站点已有的 `/assets/gltf/boombox.glb` 与 `/assets/environment/studio_small_09_1k.hdr`。

DOM 契约：`#demo08-status` 取 `MOONBABY_DEMO08_OK` / `MOONBABY_DEMO08_ELEMENT_OK`，`#demo08-pixel` ≠ `#demo08-corner`，`#demo08-hash` 在 CDP 拖拽后变化，`#demo08-pick` 记录 onPick 命中。像素与 hash 用 `app.capture()` 在启动后与交互停稳后各采一次；正常访问不常驻逐帧回读，`?probe=1` 才开 CI 探针（AGENTS 硬规则 13）。

`tools/build_demo_site.sh` 增加 08 特例：先跑 `tools/build_npm_package.sh`，把 `dist/` 拷到 `_site/08-embed/dist/`，再拷 `index.html` 与 `main.js`。`tools/check_demo.sh` 增加 08-embed 用例（复用现有 status / pixel / hash 与 CDP 拖拽逻辑）。`tools/ci.sh` 的 demo 注册门从「含 `moon.mod`」放宽为「含 `index.html`」，`docs/demos.md` 补 08 行。

### 10. parity 0.1.0 收口分类与 FUTURE 登记

新增手写清单 `tools/parity-scope.txt`（上游符号或前缀 → 类别 + 一句原因）。`tools/parity.mbtx` 读取它，把每个 deferred 行改写为 `out-of-0.1.0:<category>`，缺分类即失败（fail-closed）；`docs/parity.md` 增加按类别的汇总表。

三类按上游 `packages/babylon-lite/src/<dir>` 归属，本轮已用脚本粗算（1904 = 750 + 294 + 860）：

- `core-subset-gap`（已覆盖目录里尚未移植的符号）约 750：material 267、mesh 116、texture 70、frame-graph 52、camera 45、engine 45、light 23、animation 22、loader-gltf 18、scene 17、skeleton 15、math 15、shadow 12、render 10、picking 10、loader-env 8、shader 1、root 3、loader-babylon 1。
- `adjacent-not-started`（相邻但未启动的子系统）约 294：compute 110、post-process 84、effect 25、render-shader 22、resource 22、vat 15、input 11、collision 4、large-world 1。
- `out-of-scope`（`docs/plan.md` §6.4 明确不移植）约 860：sprite 137、physics 132、audio 93、flow-graph 78、gizmo 68、navigation 65、xr 65、text 48、volumetric-fog 40、particle 39、accessibility 30、mesh-lod 25、compat 15、loader-usd 9、loader-splat-stream 7、gaussian-point-splatting 5、loader-splat 3、export-gltf 1。

`.agents/memory/FUTURE.md` 追加一条：0.1.0 之后核心子集仍有约 750 个上游符号未移植（material / mesh / texture / frame-graph / camera / engine 等已覆盖目录），另有约 294 个相邻子系统未启动（compute / post-process / effect / resource / render-shader / vat / input 等），按需立项；触发条件是 0.1.0 发布后出现明确需求。数字以 M1 的精确分类为准，FUTURE 条目只写「大致范围」，不写承诺。

### 11. skill 发布准备与发版 workflow

`tools/check_skill_package.sh`（纯本地）：校验 `skills/moonbaby/SKILL.md` 的 frontmatter 是单个 YAML mapping、`name` 满足 1–64 个小写字母/数字/单个连字符且首尾非连字符、`description` 非空且 ≤1024 字符、文件 ≤256 KiB、目录内无符号链接或设备文件；串入 `tools/ci.sh`。

`scripts/install-skills.sh`：两条 `moonx moonbit-community/skills download` 组合安装 moonbaby skill 与配套 babylite skill（注册表没有依赖机制）。

`docs/release.md`：发布命令清单与顺序（mooncakes 先 `andares/moonkit` 再 `andares/moonbaby`；npm `npm publish`；skills `moonx moonbit-community/skills publish ./skills/moonbaby --version <module version>`）、凭据要求（`moon login`、npm token）、`--dry-run` 说明，以及「本轮未执行任何发布」的现状与发版轮待验清单（外部项目 `moon add`、`npm i` + Vite、skill 安装）。

`.github/workflows/release.yml`：tag `v*` 或 `workflow_dispatch` 触发，步骤为 checkout、setup-node、安装 MoonBit、`moon publish`（moonkit → moonbaby）、`tools/build_npm_package.sh`、`npm publish`、skills publish，凭据走 secrets。本轮不触发、不验证。

### 12. 文档与验收记录

README（`moonbaby/README.mbt.md` + `README.zh-CN.md`）状态段改 S9，加 npm 与 element 用法并写明「尚未发布」。`docs/demos.md` 加 08 行。`AGENTS.md`：硬规则 9 的 npm 部分改为「只发 `moonbaby`（`moonkit` 不发 npm）」，Layout 加 `moonbaby/facade`，change impact 索引加「facade / npm 包 / element」一行。`specs/PLAN.md` 加 S9 条目，并把 S4–S8 标为已验收。`.agents/memory/ARCHITECTURE.md` 加本轮 D 决策与 facade 分层行。`moonbaby/PORTING.md` 补 facade 导出约定（固定位置参数、Promise 桥、app 方法对象）。`skills/moonbaby/SKILL.md` 正文不动（D11）。S4–S8 验收记录：`FINISHED.md` 补四段摘要，UAT 台账由 `/ask-uat` 流程写。

## Data & contracts

### mount 选项（JS 对象）

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `model` | `string?` | glTF / GLB URL |
| `environment` | `string?` | `.hdr` 或 `.env` URL，按扩展名分派 |
| `camera` | `CameraSpec?` | `{ alpha?, beta?, radius?, target?: [x, y, z] }`；缺省用 `create_default_camera` |
| `shadows` | `boolean?` | 默认 `false`；`true` 时加方向光 + PCF 方向阴影 + `register_scene_with_shadow_support` |
| `background` | `string?` | CSS 颜色 `#rgb` / `#rrggbb` / `#rrggbbaa` → `scene.set_clear_color` |
| `primitives` | `PrimitiveSpec[]?` | 见下 |
| `animation` | `AnimationSpec?` | `{ autoplay?: boolean, clip?: string, loop?: boolean }`；默认 `autoplay: true`、`clip` 取第一个 group |
| `toneMapping` | `ToneMappingSpec?` | `{ exposure?, contrast? }` → 注册前 `set_scene_image_processing` |
| `onPick` | `((info: PickInfo) => void)?` | 有则创建 GPU picker 并监听 canvas click |

### PrimitiveSpec / MaterialSpec

```ts
interface SphereOptions { segments?: number; diameter?: number; diameterX?: number; diameterY?: number; diameterZ?: number }
interface BoxOptions { size?: number; width?: number; height?: number; depth?: number }
interface GroundOptions { width?: number; height?: number; subdivisions?: number; minHeight?: number; maxHeight?: number; uvScale?: [number, number] }
interface PlaneOptions { size?: number; width?: number; height?: number }
interface TorusOptions { diameter?: number; thickness?: number; tessellation?: number }

interface MaterialSpec {
  type: "pbr" | "standard";
  baseColor?: string;   // CSS 颜色 → pbr base_color_factor / standard diffuse_color
  metallic?: number;    // pbr metallic_factor
  roughness?: number;   // pbr roughness_factor
  emissive?: string;    // pbr set_pbr_emissive / standard emissive_color
  alpha?: number;
}

type PrimitiveSpec =
  | ({ kind: "sphere" } & SphereOptions & PrimitiveCommon)
  | ({ kind: "box" } & BoxOptions & PrimitiveCommon)
  | ({ kind: "ground" } & GroundOptions & PrimitiveCommon)
  | ({ kind: "plane" } & PlaneOptions & PrimitiveCommon)
  | ({ kind: "torus" } & TorusOptions & PrimitiveCommon);

interface PrimitiveCommon {
  position?: [number, number, number];
  rotation?: [number, number, number, number];  // 四元数 x, y, z, w
  scale?: [number, number, number];
  material?: MaterialSpec;
}
```

### App 方法

```ts
interface MoonbabyApp {
  setCamera(camera: CameraSpec): void;
  resize(): void;
  playAnimation(name?: string): void;
  pauseAnimation(name?: string): void;
  stopAnimation(name?: string): void;
  seekAnimation(seconds: number, name?: string): void;
  capture(): Promise<{ width: number; height: number; data: Uint8Array }>;
  dispose(): void;
}
```

`name` 省略时作用于当前 clip（默认第一个 group）；未知 clip 名静默 no-op，不抛错。`seekAnimation(seconds)` 映射为 `go_to_frame(group, seconds * group.frame_rate, engine)`。

### onPick 载荷与错误对象

```ts
interface PickInfo {
  hit: boolean;
  id: string | null;                        // Mesh::get_id()
  point: [number, number, number] | null;   // PickingInfo.picked_point
  distance: number;
  faceId: number;
  thinInstanceIndex: number;
}

interface MoonbabyError { code: number; message: string }  // mount / capture 的 reject 对象
```

`code` 是上游 LiteError code，`message` 来自 `@core.decode_error`。

### element.js 属性

| 属性 | 映射 |
| --- | --- |
| `src` | `options.model` |
| `skybox` | `options.environment` |
| `camera` | JSON → `options.camera` |
| `shadows` | 布尔属性 → `options.shadows` |
| `background` | `options.background` |
| `autoplay` | 布尔属性 → `options.animation.autoplay` |

### npm package.json（生成）

```json
{
  "name": "moonbaby",
  "version": "0.1.0",
  "type": "module",
  "sideEffects": false,
  "types": "./dist/moonbaby.d.ts",
  "exports": {
    ".": { "types": "./dist/moonbaby.d.ts", "import": "./dist/moonbaby.js" },
    "./element": { "types": "./dist/element.d.ts", "import": "./dist/element.js" }
  },
  "files": ["dist", "README.md", "LICENSE", "NOTICE"],
  "license": "Apache-2.0",
  "repository": { "type": "git", "url": "https://github.com/andares/moonbaby" }
}
```

`name` 由环境变量 `MOONBABY_NPM_NAME` 覆盖；`version` 从 `moonbaby/moon.mod` 读，不手写。

## Files

新增：

- `moonbaby/facade/moon.pkg` — js-only foreign_library（ESM link）的 facade 包清单。
- `moonbaby/facade/platform.mbt` — `FacadePlatform` trait 与平台记录类型。
- `moonbaby/facade/platform_web.mbt` — 生产实现，逐个委托 `@web`。
- `moonbaby/facade/options.mbt` — JsValue 选项解析、校验与默认值。
- `moonbaby/facade/promise.mbt` — Promise withResolvers 桥与错误对象构造。
- `moonbaby/facade/app.mbt` — app 状态、JS 方法对象、幂等 dispose。
- `moonbaby/facade/mount.mbt` — 编排与失败释放。
- `moonbaby/facade/exports.mbt` — `#export_name("mount")`。
- `moonbaby/facade/*_test.mbt` / `*_wbtest.mbt` — stub platform + `@gpu/mock` 的 Node 测试（100% 分支覆盖）。
- `moonbaby/facade/npm/moonbaby.d.ts` — 手写对外类型。
- `moonbaby/facade/npm/element.js` / `element.d.ts` — Web Component 壳与类型。
- `moonbaby/facade/npm/README.md` — npm 包 README（安装、mount 与 element 用法、限制、许可证）。
- `moonbaby/facade/npm/types_test.ts` — tsc 门用例（含 `@ts-expect-error` 负例）。
- `demo/08-embed/index.html` / `main.js` — S9 demo 静态页。
- `demo/08-embed/vite-example/`（`package.json`、`index.html`、`src/main.js`）— Vite 示例工程（只写不跑）。
- `tools/build_npm_package.sh` — npm 包目录生成。
- `tools/check_npm_types.sh` — tsc 类型门。
- `tools/check_npm_package.sh` — `npm pack` + 本地 tarball 安装 + Vite build + 无头 Chrome（只写不跑）。
- `tools/check_skill_package.sh` — SKILL.md 发布前校验。
- `tools/parity-scope.txt` — deferred 符号的 0.1.0 收口分类清单。
- `scripts/install-skills.sh` — moonbaby + babylite skill 组合安装。
- `docs/release.md` — 发布命令清单、凭据要求、发版轮待验清单。
- `.github/workflows/release.yml` — 发版 workflow（不触发）。

修改：

- `tools/parity.mbtx` — 读取 `parity-scope.txt`，deferred → `out-of-0.1.0:<category>`，fail-closed。
- `docs/parity.md` — 重新生成（含分类汇总表）。
- `tools/build_demo_site.sh` — 08-embed 特例（dist + 静态文件）。
- `tools/check_demo.sh` — 08-embed 用例。
- `tools/ci.sh` — 串入 facade 覆盖、tsc 门、skill 校验门、demo08，并把 demo 注册门放宽为「含 `index.html`」。
- `docs/demos.md` — 08 行。
- `moonbaby/README.mbt.md` / `README.zh-CN.md` — 状态与 npm / element 用法。
- `AGENTS.md` — 硬规则 9 的 npm 部分、Layout、change impact 索引。
- `specs/PLAN.md` — S9 条目与 S4–S8 验收状态。
- `.agents/memory/ARCHITECTURE.md` — 本轮 D 决策与 facade 分层行。
- `.agents/memory/FUTURE.md` — 核心子集缺口条目。
- `.agents/memory/FINISHED.md` — S4–S8 验收摘要。
- `moonbaby/PORTING.md` — facade 导出约定。

## Milestones

### M1 parity 0.1.0 收口分类 + FUTURE 缺口登记 + S4–S8 验收记录

`tools/parity-scope.txt` 覆盖全部 1904 个 deferred 符号；`tools/parity.mbtx` 改写状态并 fail-closed；`docs/parity.md` 重新生成无 diff；`FUTURE.md` 追加核心子集缺口条目；`FINISHED.md` 补 S4–S8 摘要。

验收：`moon test --target native --deny-warn tools/parity.mbtx` 通过；`tools/fetch_upstream.sh && moon run --target native tools/parity.mbtx && git diff --exit-code -- docs/parity.md` 通过；分类汇总与本 spec 的粗算一致（允许归属修正，修正写进 change record）。

### M2 facade 包（trait / options / mount / app / Promise 桥）+ Node 测试

facade 全部源码与测试落地，`web` 与其它包不改。

验收：`moon check --deny-warn --target js`、`moon test --target js --deny-warn`、`tools/check_coverage.sh`（facade 100% 分支）、`tools/check_pure_layers.sh` 不受影响。

### M3 手写 `.d.ts` + tsc 门 + `element.js` + npm 包生成脚本

`moonbaby/facade/npm/*`、`tools/build_npm_package.sh`、`tools/check_npm_types.sh` 落地。

验收：`tools/build_npm_package.sh _build/npm/moonbaby` 产出完整目录（`dist/moonbaby.js` 自包含无 import、`.d.ts`、`element.js`、`package.json`、README/LICENSE/NOTICE）；`tools/check_npm_types.sh` 绿；`moon build --target js --release` 成功；`moon package --list` 归档内容检查通过（S0 起登记的待验项）。

### M4 demo/08-embed 静态页 + 站点/门接入

`demo/08-embed/`、`tools/build_demo_site.sh` 特例、`tools/check_demo.sh` 用例、`tools/ci.sh` 注册门放宽、`docs/demos.md` 行。

验收：`tools/check_demo.sh 08-embed` 绿（status、pixel ≠ corner、CDP 拖拽改 hash，element 与直接 mount 两条路径）；`tools/check_demo.sh`（全 demo）绿。

### M5 发布准备（skill / workflow / 文档）+ Vite 示例与打包验证脚本（只写不跑）

`tools/check_skill_package.sh`、`scripts/install-skills.sh`、`docs/release.md`、`.github/workflows/release.yml`、`demo/08-embed/vite-example/`、`tools/check_npm_package.sh` 落地，README / AGENTS / PLAN / ARCHITECTURE / PORTING 同步。

验收：新脚本 `bash -n` 通过、`tools/check_skill_package.sh` 绿、`tools/ci.sh` 全绿；未执行任何 publish，也未跑 `tools/check_npm_package.sh`。

## Verification

自动门（`tools/ci.sh` 必须全绿）：

- 既有门不变：fmt、check、test（js 与纯层 wasm-gc）、纯层门、100% 分支覆盖（自动纳入新 `moonbaby/facade`）、生成物复现、parity（含新分类）、WebGPU 签名门、真 Chrome smoke、`tools/check_demo.sh`（01–08）。
- 新增门：`tools/check_npm_types.sh`（tsc）、`tools/check_skill_package.sh`、`tools/check_demo.sh 08-embed`、`moon package --list`（本地归档检查）。
- 本轮不执行：`moon publish`、`npm publish`、`moonx moonbit-community/skills publish`（含 `--dry-run`）、`tools/check_npm_package.sh`（`npm pack` / 本地 tarball 安装 / Vite build）。

人工验收：

- 崔总在浏览器打开 `_site/08-embed/`：`<moonbaby-scene>` 与直接 `mount()` 两条路径都出图；model、environment、primitives、shadows、animation、onPick 至少各有一个可见效果；`app.dispose()` 后控制台无 GPU 报错。
- 人工过一遍 `tools/build_npm_package.sh` 的产物目录：`package.json` 字段、`.d.ts`、LICENSE / NOTICE、README。

## Risks

- **release 构建与 debug 行为差异**（`docs/plan.md` §7.3 第 4 条记录过 release 常量提升 bug）。缓解：demo/08 直接用 release 产物做真实浏览器回归（D16）；M3 先跑 `moon build --target js --release`；若 release 产物异常，本轮退回 debug 产物并把问题记进 `docs/release.md` 的发版轮待解项。
- **facade 靠 trait 注入 + mock GPU 覆盖，真实 DOM/WebGPU 边界（Promise、element.js、canvas 事件）不在 Node 覆盖内**。缓解：demo/08 无头 Chrome 覆盖 element 与直接 mount 两条真实路径，tsc 门覆盖类型面，发版轮再跑 `tools/check_npm_package.sh` 补 npm / Vite 链。
- **1904 个 deferred 符号的归属分类靠脚本加手写清单，容易错分**。缓解：分类清单 fail-closed（每个符号必须命中）；`docs/parity.md` 汇总表可人工抽查；`FUTURE.md` 只写大致范围，不写承诺数字。
- **本轮不实跑 npm 打包链，「Vite 项目 `npm i` 可用」未验证**。缓解：`tools/check_npm_package.sh` 与 Vite 示例工程写好待跑；`docs/release.md` 明确列为发版轮待验项。

## Open questions

1. `skills/moonbaby/SKILL.md` 的状态段仍写「stage S8」，本轮是否更新？D11 说正文不动，需要崔总定。
2. `app.capture()` 是否作为公开方法进 `.d.ts`（D15），还是只在 `?probe=1` 下可用、不进 `.d.ts`？需要崔总定。
3. parity 收口后的状态词用 `out-of-0.1.0:<category>`（本 spec 假设），还是保留 `deferred` 并另加一列 Scope？需要崔总定。
