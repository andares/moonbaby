# moonbaby — project guide (AGENTS.md)

> Memory contract (agent-framework v1): one fact, one home; never invent facts; progress lives in the todo tool.
> Plans in `specs/` (PLAN.md + unit specs), memory in `.agents/memory/`, evidence in `.agents/implementations/`.
> Audit with `/ask-init check`; read `.agents/memory/README.md` before writing memory.
> **写任何 MoonBit 代码前必读 `.agents/memory/MBTDEV.md`**（测试 100% 覆盖率、`mbt check` 文档测试、doc/CI/FFI/发布规范）。

> Created 2026-12-29 by `/ask-init` (agent-framework v1).

## What this is

`moonbaby` 是把 Babylon Lite（`@babylonjs/lite@1.48.0`，Apache-2.0）优雅的 WebGPU 使用体验带到 MoonBit 的库：原生重写（非绑定），对外 API 严格机械映射上游（snake_case），零 npm 运行时依赖。模块：mooncakes `andares/moonbaby` + `andares/moonkit`；npm `moonbaby`（facade 产物；不单独发 moonkit；发布前准备已备，尚未发布）。

当前进度 **S8 实现完成（自动验证通过，待人工验收）**（S0–S3 已验收；S4–S8 待人工验收）：S1 `math/`、`gpu/`、`gpu/js`、`gpu/mock`；S2 `mesh/`、`material/`、`core/`、`web/` 与 `demo/01-clear`；S3 `texture/`、ground/plane/torus、Standard 纹理/高光与 `demo/02-lit-sphere`；S4 `shader/`、PBR 核心与 `demo/03-pbr-sphere`；S5 `environment/`、IBL/`.env`/KTX2、`core` 图像处理与背景、`web` loaders 与 `demo/04-environment`；S6 新增纯包 `moonbaby/gltf`（GLB/JSON、accessor/sparse/interleave、层级矩阵、PBR+常用扩展材质/灯光/可见性/EXT 实例装配）、`core` `AssetContainer`/raw-matrix node/共享几何引用计数/submit-fence GPU 退役/完整 thin instances（direct+indirect、颜色、world bounds）、`material` tangent/flat normal/UV2/vertex color/unlit/specAA/thin WGSL 与 UBO、`web` `load_gltf`（Url/Bytes/Blob、外部 buffer/图片、KTX2、ORM Canvas2D 合批、回调与错误包装）及 `demo/05-gltf-viewer`。S7 新增纯包 `moonbaby/picking`（basic/detailed GPU picking、filter/ignore、thin interleave、串行队列、dispose 守卫）、`core` 非 CSM 阴影（方向 ESM+blur、方向/聚光 PCF、点光六面 PCF）、四类 LightBase 筛选与逐 mesh 灯光选择、Mesh 字符串 id/receive_shadows/pickable/lazy CPU geometry、生命周期入口（on_scene_dispose/unregister_scene/rebuild_scene_renderables/remove_mesh(es)_from_task/wait_for_gpu_idle/wait_for_gpu_resource_retirements）及 `demo/06-shadows`（ESM/PCF/spot/point/pick 五模式）。S8 新增纯层 animation 求值/group/manager/property 强类型 target/混合与曲线编辑/frame interpolation/controller、skeleton/morph runtime 与 Standard/PBR 形变 shader、形变阴影与 picking、glTF animation/skin/morph 装配及 `demo/07-animated-gltf`（default/blend/property/pick/std-skel 五模式，`tools/check_demo.sh` 默认跑 01–07 全模式）。API 覆盖：`docs/parity.md` 由 `tools/parity.mbtx` 生成（S8 差异 DIV-176–DIV-191，共 184 行登记，205 `ported` + 153 `partial`）。方案：`docs/plan.md` + `docs/plan-v2.md`；S4–S8 待人工验收后再写入 FINISHED；下一步 S9 见 `specs/PLAN.md`。

## Hard rules (do not violate)

1. 记忆写入遵循 `.agents/memory/README.md`：one fact, one home；未核实写 `TBD`，不得把推断当事实。
2. 进度只写在 todo 工具，不在任何文档另立进度表（`.agents/memory/README.md` 规则 7）。
3. 变更记录写 `.agents/implementations/`（首行带分钟级时间）；`.agents/uat/ledger.jsonl` 只追加、只由工具或页面写（见下方 Ask workflow）。
4. **阶段完整完成**：每个阶段（S0–S9）必须完整做完才能进入下一阶段，不得把未处理完的部分往后延，不得有虚假进度（测试没绿、demo 没跑、清单没更新都算没做完）。做到某阶段时若发现前期规划把后阶段的功能混进来了，允许把后阶段的内容提前到当前阶段一起做掉——进度只能超，不能拖。（崔总 2026-12-29）
5. **API 严格跟随上游**：在 API 进度完全追上 Babylon Lite 之前，对外 API（名字、参数顺序、可选参数、返回语义）严格按上游机械映射（`camelCase` → `snake_case` 等），不得自行改名/重排；追上后是否偏离再定（崔总 2026-12-29）。内部文件与包组织可调。细则：`PORTING.md`。
6. **三张清单必维护**：`docs/parity.md`（`tools/parity.mbtx` 生成，不手改）、`docs/toolkit.md`、`docs/demos.md`；新接口/工具包/demo 在同一改动里更新；阶段结束未更新 = 阶段未完成。
7. **工具库集群**：先查 `moonbitlang/core` / `x` / `async` / `moonbitstack`，没有再自建；新工具进 `moonkit/`（`andares/moonkit`，绝不依赖 `andares/moonbaby`）；禁止在引擎包内重复手搓。
8. 实测约束（2026-12-29，`docs/plan.md` 附录 A #2）：`wasm-gc` 不支持 `extern "js"`（E4156），浏览器 WebGPU 只能走 JS 后端（含 `extern "js"` 的包声明 `supported_targets = "js"`）。
9. **命名**：mooncakes `andares/moonbaby` + `andares/moonkit`；npm 只发 `moonbaby`（unscoped；`moonkit` 不发 npm——facade 产物已含 `moonkit/js`；`@andares/moonkit` 已退役）。**发版走 `pnpm release <patch|minor>`（手册 `docs/release.md`，崔总 2027-01-01）：mooncakes 由本机 `moon publish` 发（moonkit 仅在有变更时按同档位提升，先 moonkit 后 moonbaby）；npm 由推 tag 触发的 `.github/workflows/publish.yml` 走 OIDC 可信发布，只做 `npm stage publish`（崔总 2FA 批准才公开）；skill 走独立 `pnpm release-skill`；首次建库/首版用 `--manual` 本机 2FA 直发；确认点之后的外发动作只能由崔总执行。目前尚未真实发布。**
10. **多后端预留 / backend-agnostic by default**（崔总 2026-12-29）：为多渲染后端预留（`gpu` 契约 + 可替换后端；浏览器走 `gpu/js`，未来 Vulkan/Metal/D3D12 走 `gpu/native`）。除后端实现包及边界层（`gpu/js`、`gpu/native`、`web`/`facade` 的 JS 边界）外，代码不得依赖限定后端/平台的 API 或类型——`window`、`document`、`navigator.gpu`、`Promise`/`JsPromise`、`@js.JsValue`、`extern "js"`、`#external`、DOM 对象。纯层（`math`、`gpu` 契约、`gpu/mock` 及后续 `shader`/`texture`/`material`/`core` 等）只用纯 MoonBit 与契约类型，平台能力由调用方显式注入；门：`tools/check_pure_layers.sh`。
11. **上游差异必须登记**（崔总 2026-12-30）：任何与上游在**公开 API 形状**或**调用逻辑**（顺序、前置条件、副作用、资源生命周期、错误行为）上明显不一致的地方，实现前必须先在 `docs/divergences.md` 登记一行（固定列 + 稳定 `DIV-xxx` 编号，一行一个上游符号）；同一改动里同步 `tools/parity-evidence.txt` 并重新生成 `docs/parity.md`（已实现且有 DIV 行的符号是 `partial`）。内部文件/包组织与内部实现不登记（硬规则 5）。门：`tools/parity.mbtx` 对该表做 fail-closed 校验。

12. **Git 提交与推送纪律**（崔总 2026-12-30）：崔总说「提交」「全部提交」只做本地 `git commit`，**绝不 `git push`**（即使工作区已干净、本地有领先远端的提交也一样）。`git push` 一律由崔总本人执行。崔总原话：「推送我来推，我只说提交就只提交」。

13. **Demo 是代码与效果展示，探针只在测试态开**（崔总 2026-12-30）：`demo/*` 主要用来展示库的代码用法与实际渲染效果，正常访问不做常驻整帧回读/HUD 采样（只在首帧与交互结束后采样一次）。CI 验收所需的截图探针（每帧 `capture_screenshot` + DOM 像素/hash/seq 采样）只通过 URL `?probe=1` 开启（`tools/check_demo.sh` 自动注入），或测完即关；禁止把探针逻辑当作 demo 的常驻运行时行为。**Demo 代码面向对外展示、写法保持精简**（崔总 2026-12-30）：公共 DOM/HUD/探针/哈希/投影在 `demo/support`（`@demo`），场景代码优先用库既有简便写法（`scene.set_camera`、`mesh.as_entity()`、`PbrMaterialProps::new` / 结构体更新），不重复造 plumbing；详见 `.agents/memory/ARCHITECTURE.md#D20`。

## Commands

```bash
tools/ci.sh                                  # 全部门：fmt/check/test/纯层/wasm-gc/覆盖率/parity/生成物/签名门/冒烟/check_demo
tools/check_demo.sh 06-shadows               # 只跑 S7 demo06 五模式
tools/check_demo.sh 07-animated-gltf         # 只跑 S8 demo07 五模式（含 Standard skeleton 晚启用）
moon check --target js                       # 类型检查（默认 js）
moon test --target js --deny-warn            # 单元测试 + doc tests
moon test --target wasm-gc --deny-warn moonbaby/math moonbaby/gpu moonbaby/gpu/mock moonbaby/mesh moonbaby/shader moonbaby/material moonbaby/texture moonbaby/core moonbaby/environment moonbaby/gltf moonbaby/picking   # 纯层测试
tools/check_pure_layers.sh                   # 纯层无 JS/DOM 泄漏门
tools/check_coverage.sh                      # 100% 分支覆盖门（全部库包）
tools/check_npm_types.sh                     # 手写 npm 声明（facade/npm）tsc 严格类型门
tools/build_npm_package.sh                   # 产 npm 包目录到 _build/npm/moonbaby（纯本地，不发布）
tools/check_npm_package.sh                   # npm pack + tarball 安装 + Vite build + 无头 Chrome（CDP 等异步 WebGPU）
tools/check_skill_package.sh                 # skill 发布约束校验（frontmatter/大小/名字/无软链）
tools/check_version_pins.sh                  # 工作区 moon.mod 的 moonbaby/moonkit pin 必须等于模块当前版本（串入 ci）
pnpm release patch --dry-run                 # 发版预演（零写入）；--prepare-only / --manual / --resume / --no-wait 见 docs/release.md
pnpm release-skill [--dry-run]               # 独立发 skill（版本跟随 moonbaby/moon.mod，不动 git）
node --test scripts/lib/release-core.test.mjs # 发版脚本纯函数单测（已串入 ci）
tools/smoke_chrome.sh                        # 无头 Chrome 冒烟（demo/00-smoke，MOONBABY_SMOKE_OK 51,102,153,255）
tools/check_demo.sh [demo]                   # 无头 Chrome 验 demo（默认全部：01–08 + 各模式；像素 + CDP 交互 + 本地网络门）
tools/build_demo_site.sh && python3 -m http.server -d _site 8080   # 预览 demo 站点（/01-clear/ … /04-environment/）
node tools/gen_environment_fixtures.mjs && node tools/gen_environment_goldens.mjs && tools/check_demo_assets.sh   # S5 合成 fixture/环境黄金复现与固定资产离线校验
node tools/gen_gltf_fixtures.mjs && node tools/gen_gltf_goldens.mjs && node --test tools/gltf_golden_generator_test.mjs   # S6 glTF fixtures/黄金
node --test tools/shadow_golden_generator_test.mjs && node tools/gen_shadow_goldens.mjs   # S7 阴影黄金
node --test tools/picking_golden_generator_test.mjs && node tools/gen_picking_goldens.mjs   # S7 picking 黄金
node --test tools/animation_golden_generator_test.mjs && node tools/gen_animation_goldens.mjs   # S8 动画黄金
tools/fetch_upstream.sh && moon run --target native tools/parity.mbtx   # 重新生成 docs/parity.md（含 divergences 校验）
node tools/gen_error_messages.mjs && node --test tools/error_messages_generator_test.mjs   # 重新生成上游错误文案表
node tools/gen_shader_goldens.mjs && node --test tools/shader_golden_generator_test.mjs   # 重新生成上游 WGSL/UBO 黄金
tools/fetch_webgpu_types.sh && tools/fetch_typescript.sh && node tools/gen_gpu_binding.mjs   # 重新生成 WebGPU 绑定
node --test tools/webgpu_generator_test.mjs                             # 解析器/生成器/签名门正负测试
node tools/check_webgpu_surface.mjs                                     # WebGPU 签名级契约完整性门（读 .mbti）
```

框架侧：`/ask-init check`、`/ask`、`/ask-spec`、`/ask-review`、`/ask-uat`。环境与上游版本基线见 `.agents/memory/ARCHITECTURE.md`。

## Layout

```text
AGENTS.md                  会话入口与索引（本文件）
README.md                  软链 → moonbaby/README.mbt.md（GitHub 入口）
moon.work                  工作区 members = ["moonbaby", "moonkit", "demo/support", "demo/00-smoke" … "demo/07-animated-gltf"]（demo/08-embed 是静态页，不在 work 里）
moonbaby/                  andares/moonbaby：moon.mod、moon.pkg（根包，仅 README doc test）、README、LICENSE/NOTICE/PORTING
moonbaby/math/             纯 MoonBit math（Vec2/3/4, Mat4, Quat, Color, Aabb, Ray, Spherical/Polar, Observable*）
moonbaby/gpu/              纯 MoonBit WebGPU 形状契约（句柄/描述符/枚举/flags/错误/能力/后端 trait/Surface）
moonbaby/gpu/js/           JS 后端（js-only）：生成签名 schema/描述符转换/逐 overload 调用壳 + 手写资源表/owner/error scope/Promise 桥
moonbaby/gpu/mock/         纯 MoonBit 录制型 mock（调用日志 + 注入返回/失败）
moonbaby/mesh/             纯几何数据工厂（create_box_data / create_sphere_data / create_ground_data / create_plane_data / create_torus_data；js+wasm-gc）
moonbaby/texture/          纯纹理（Texture2D、CubeTexture、EnvironmentTextures、采样器池、mipmap、prefilter、KTX1/KTX2 上传；js+wasm-gc）
moonbaby/environment/      纯环境（RGBE HDR/SH/.env 解析、equirect→cube、BRDF LUT、RGBD compute 管线；js+wasm-gc）
moonbaby/shader/           纯 WGSL 组合器（compose_shader、compute_ubo_layout、368-byte SceneUniforms、通用黄金；js+wasm-gc）
moonbaby/material/         纯材质属性与 shader 装配（Material Standard/Pbr、PBR props/setters/guards/features、上游 Standard/PBR WGSL 模板与 UBO writers；js+wasm-gc）
moonbaby/core/             纯层核心渲染闭环（engine/scene/camera/light/Mesh、frame graph、Standard/PBR IBL + tone mapping 管线、背景天空盒、环境/image-processing、S7 阴影生成器/task/生命周期/灯光筛选、S8 动画/形变、错误表）
moonbaby/picking/          纯层 GPU picking（1×1 ID/depth/detail targets、24-bit ID、barycentric/normal/UV、thin ignore、串行队列）
moonbaby/web/              js-only DOM 边界（engine/rAF/attach_control、纹理/立方体贴图/HDR/.env URL loaders、KTX2 主线程 decoder 配置与加载）
moonbaby/facade/           js-only JS/TS 入口（唯一 #export_name("mount")）：FacadePlatform trait + WebPlatform、JS 选项解析、mount 编排、app 方法、Promise 桥；npm/ 手写 .d.ts、element.js、README、types_test.ts
moonkit/                   andares/moonkit（平级模块）：moon.mod、LICENSE、README.md、js/
demo/00-smoke/             纯 MoonBit 冒烟页（契约 + gpu/js）
demo/01-clear/             S2 第一个真实渲染 demo（球+方块光照、4x MSAA、轨道相机；含 README 与 screenshot.png）
demo/02-lit-sphere/        S3 demo（纹理球+地面+圆环、高光、四种灯光、轨道/平移/捏合/limits；含 index.html 与 screenshot.png）
demo/03-pbr-sphere/        S4 demo（PBR 材质矩阵 + 综合纹理球 + Standard 地面、四种灯光、固定采样 DOM 契约；含 README、index.html 与 screenshot.png）
demo/04-environment/       S5 demo（CC0 HDR IBL/天空盒、.env、Standard cube 天空盒与反射、KTX 自测；含各模式 DOM 契约）
demo/05-gltf-viewer/       S6 demo（BoomBox GLB PBR 查看器 + 手动/EXT thin instances 交互；`?mode=instancing`）
demo/06-shadows/           S7 demo（方向 ESM/PCF、聚光/点光 PCF、软透明 caster、override、GPU picking 与生命周期；`?mode=pcf|spot|point|pick`）
demo/07-animated-gltf/     S8 demo（动画 glTF、骨架/形变、动态阴影与 picking、Standard skeleton 晚启用；`?mode=blend|property|pick|std-skel`）
demo/08-embed/             S9 demo（静态页 main.js 直接用构建好的 npm 包 dist/：mount() 场景 + <moonbaby-scene>；vite-example/ 只写待发版轮）
demo/support/              demo 公共支撑模块 andares/moonbaby-demo-support（`@demo`）：DOM/HUD/截图探针/哈希/投影；不是 demo 页面（无 index.html）
moonbaby/gltf/             纯层 glTF/GLB 解析、accessor/几何/材质/AssetContainer 装配（js+wasm-gc）
demo/assets/               S5/S6 随仓离线资产（CC0 HDR、CC0 BoomBox、确定性合成 fixture 与固定哈希自托管 ktx2decoder 9.32.1 及 LICENSE/NOTICE）
docs/                      plan.md / plan-v2.md / parity.md / toolkit.md / demos.md / divergences.md / release.md / research-render-backends.md
package.json               仓库根（private，无依赖）：`pnpm release` / `pnpm release-skill` 入口（不发 npm）
scripts/release.mjs        `pnpm release` 编排（阶段 0–7；--dry-run/--prepare-only/--manual/--resume/--no-wait）
scripts/lib/release-core.mjs (+ .test.mjs)  发版纯函数（版本/pin/CHANGELOG/moonkit 变更判定/moonkit→moonbaby 闸门）+ node --test 单测
scripts/release-skill.mjs  `pnpm release-skill`（skill 独立发布；版本跟随 moonbaby，不动 git）
scripts/install-skills.sh  组合安装 moonbaby skill + 配套 babylite skill（注册表无依赖机制）
CHANGELOG.md / CHANGELOG.dev.md   发版记录（开发期条目写 dev，发版时归档）与开发期条目（归档后删除）
.release/gates/            `pnpm release` 的 gates 报告（gitignored）
skills/moonbaby/SKILL.md   moonbaby skill（babylite skill 的配套）
tools/                     ci / check_coverage / check_pure_layers / smoke_chrome / check_demo / build_demo_site / fetch_upstream / gen_shader_goldens / shader_golden_generator_test /
                           fetch_webgpu_types / fetch_typescript(dev-only) / parity.mbtx / parity-evidence.txt / gen_gpu_binding /
                           webgpu_schema / webgpu_codegen / webgpu_contract_map / webgpu_generator_test / mbti / check_webgpu_surface /
                           gen_error_messages.mjs / error_messages_generator_test.mjs / parity-scope.txt /
                           check_npm_types.sh / build_npm_package.sh / check_npm_package.sh / check_npm_page.mjs / verify_npm_package.mjs /
                           check_skill_package.sh / check_version_pins.sh
specs/                     PLAN.md + S0 / S1（含收口与 gpu-contract）/ S2 spec
.agents/                   框架材料：memory/（含必读 MBTDEV.md）、uat/、implementations/、framework/
.github/workflows/ci.yml   CI 门（跑 tools/ci.sh）
.github/workflows/publish.yml  npm 发布（tag v* / workflow_dispatch）：等 ci 结论 → build → 包校验 → `npm stage publish`（OIDC 可信发布；已存在则跳过）
```

- **模块平级**：`moonbaby/` 与 `moonkit/` 平级（仓库根不是模块）。原因（实测 2026-12-29）：`.moonignore` 按目录树继承，嵌套会让 moonkit 归档为空或主库混入 moonkit 文件。
- git：分支 `master`，远端 `origin git@github.com:andares/moonbaby.git`。

## Upstream source

- **本地源码**：`../Babylon-Lite`（`BabylonJS/Babylon-Lite`，Apache-2.0，完整 git 历史；仓库上层目录，不属于本仓库、不入 git）。开发中查上游实现随时直接读：TS 源码 `../Babylon-Lite/packages/babylon-lite/src/`，官方架构规格 `../Babylon-Lite/docs/lite/architecture/`。当前检出 tag `npm-lite-v1.48.0`（= 基线 1.48.0）；S0–S9 全部完成前保持该 tag。
- **全部阶段完成后可随时升级**：`git -C ../Babylon-Lite fetch --tags` 后，用 `git -C ../Babylon-Lite log` / `diff` 比较新旧 `npm-lite-v*` tag 的变更，再 `git -C ../Babylon-Lite checkout <新tag>`。完整步骤与需同步项（`tools/fetch_upstream.sh`、版本基线、parity/divergences）见 `.agents/memory/ARCHITECTURE.md` 的 Upstream source 节。

## Plan and memory index

### Plan

| File | Owns | Read when |
| --- | --- | --- |
| `specs/PLAN.md` | Route-level plan and open questions | before work |
| `specs/<unit>.md` | One unit of work: requirement / approach / acceptance | that unit |
| `specs/moonbit-生态引入-babylon-lite-moonbaby-库方案调研.md` | S0 spec（已实现） | S0 回顾 |
| `specs/s0已经完成-s1可以开工-同时加入s1-增补工作项-提前做好webgpu接口抽.md` | S1 spec（已完成）：math、gpu 契约/js/mock、demo 迁移、CI 门 |
| `specs/调研制定完全完成s1目标所需要做的工作spec-准备继续实施.md` | S1 收口 spec（已完成）：TypeScript AST 生成式绑定与 `.mbti` 签名级门 | S1 回顾、S2 spec 参照 |
| `specs/S1-gpu-contract.md` | S1 gpu 契约增补细则（已并入 S1 spec） | gpu 契约细节 |
| `specs/开始进入第三阶段-先调研做spec-注意这一阶段需要做第一个demo了.md` | S2 spec（核心渲染闭环、差异登记机制、`demo/01-clear`） | S2 回顾、S3 spec 参照 |
| `specs/根据上面的测评提供完整解决的方案-还有哪些漏的全部要补上.md` | S2 补漏收口 spec（完整父级体系、相机层级与审查残留修复） | 父级层级实现回顾、后续接口对齐参照 |
| `docs/plan.md` · `docs/plan-v2.md` · `docs/parity.md` · `docs/toolkit.md` · `docs/demos.md` | 调研报告；三张清单 | 接手、决策、查覆盖 |

### Memory

| File | Owns | Read when |
| --- | --- | --- |
| `.agents/memory/README.md` | Framework contract: roles, write rules, budgets, compaction | before memory |
| `.agents/memory/FINISHED.md` | closed work: summary + evidence pointer + appendices | closing work |
| `.agents/memory/FUTURE.md` | deferred / rejected / waiting-for-a-trigger | before deferring |
| `.agents/memory/ARCHITECTURE.md` | layering, version baseline, decisions, investigation archive | layering/versions |
| `.agents/memory/TERMS.md` | 易混术语表 | 名词有歧义时 |
| `.agents/memory/MBTDEV.md` | **MoonBit 开发规范（必读）**：测试/覆盖率、文档、CI 门、FFI、发布、skill | **写 MoonBit 前必读** |

## Change impact index

| 改动 | 位置 | 同一改动里还要更新 |
| --- | --- | --- |
| 调研/路线/里程碑/风险 | `docs/plan.md` · `docs/plan-v2.md` | `specs/PLAN.md`；拍板后写 `.agents/memory/ARCHITECTURE.md` |
| 上游 API 实现 | 对应包（`math/` 或后续 `core/`…；`gpu/` 非上游公开 API） | `tools/parity-evidence.txt` + `docs/parity.md` 重新生成 + 测试（100% 分支）+ 阶段切换改 `specs/PLAN.md` |
| 上游 API 偏离（形状 / 调用逻辑） | `docs/divergences.md`（唯一登记处） | 同一改动里更新 `tools/parity-evidence.txt` + 重新生成 `docs/parity.md`；硬规则 11 |
| 上游错误文案表 | `tools/gen_error_messages.mjs` | 重跑生成器 → `moonbaby/core/generated_error_messages.mbt`（不手改）；`node --test tools/error_messages_generator_test.mjs`（已串入 `tools/ci.sh`） |
| gpu 契约/后端操作 | `gpu/`、`gpu/js`、`gpu/mock`（三角色同改）；映射规则改 `tools/webgpu_contract_map.mjs` | 纯层门 + 三包 100% 覆盖；生成器重跑（4 个生成文件）+ 生成器测试 + `tools/check_webgpu_surface.mjs` 签名门 |
| 新增 `moonkit` 工具包 | `moonkit/<pkg>/` | `docs/toolkit.md` + 100% 覆盖 + 先查 core/x/async/moonbitstack |
| 新增 demo | `demo/<nn-name>/`（嵌套模块 + `moon.work` 成员；静态页如 `demo/08-embed` 只需 `index.html`） | `docs/demos.md` 行（`tools/build_demo_site.sh` 自动收录，`index.html` 为准） |
| facade / npm 包 / Web Component | `moonbaby/facade/`、`tools/build_npm_package.sh`、`tools/check_npm_types.sh`、`tools/check_npm_package.sh` | README 英中、`docs/release.md`、`demo/08-embed`、`docs/demos.md`、`PORTING.md`、`skills/moonbaby/SKILL.md` |
| 工具/门 | `tools/` · `.github/workflows/ci.yml` | `tools/ci.sh` 串起来；README 英中开发命令同步 |
| 发版工具 / 流程 / npm workflow | `package.json`、`scripts/release*.mjs`、`scripts/lib/release-core.mjs`、`.github/workflows/publish.yml`、`CHANGELOG*.md` | `docs/release.md`、`AGENTS.md` 硬规则 9、`scripts/lib/release-core.test.mjs`；版本/pin 规则变更同步 `tools/check_version_pins.sh` |
| 后端边界规则 | 硬规则 10、`tools/check_pure_layers.sh` | 新纯层包加入 `pure_packages` |
| README 目的句/广告/状态 | `moonbaby/README.mbt.md` + `README.zh-CN.md` | 两份一致；根 `README.md` 是软链 |
| skill | `skills/moonbaby/SKILL.md` | 与 `docs/parity.md` 一致；配套 babylite skill 不变 |
| MoonBit 规范 | `.agents/memory/MBTDEV.md` | 同步 `AGENTS.md` Memory 索引说明；项目专属条目标 `[项目]` |
| 记忆契约/规则 | `.agents/memory/README.md` | 本文件 Memory 索引（仅文件名或索引变化时） |
| 框架工作流区块 | 本文件 `ask-init:begin/end` 之间 | 由 `/ask-init refresh` 维护，不要手改 |

## Terms

完整表见 `.agents/memory/TERMS.md`。最易混：**上游** = Babylon Lite（npm `@babylonjs/lite`），**moonbaby** = 本仓库项目名。

## Framework maintenance

- framework: agent-framework v1 (`.agents/framework/state.toml`)
- budgets: AGENTS.md soft 12000 / hard 20000 chars; one memory file 80000
- audit: `/ask-init check`
- before writing memory: read `.agents/memory/README.md`
- records: one file per change in `.agents/implementations/`, first line carries the exact time

<!-- ask-init:begin workflow v1 -->
## Ask workflow

This project uses the `@andares/pi-toolkits` ask workflow. The steps run in this order:

| step | entry | what it does |
| --- | --- | --- |
| discuss | `/ask` | read-only consult; `scratchpad` is the only write channel |
| spec | `/ask-spec <topic>` | research, ask questions, write `specs/<slug>.md`, review it block by block in the browser, implement only after approval |
| record | `record_change` | after the work: write the change record and one user-visible behaviour sentence |
| review | `/ask-review` | optional third-party model cross-check (check + fix); it leaves no state behind |
| accept | `/ask-uat` | cluster pending change records into acceptance items, verify them on the page, tick them off |

Rules that are easy to break:

- Change records live in `.agents/implementations/`; new ones carry the minute in the name (`YYYY-MM-DD_HHMM_slug.md`) and repeat it in the first line (`# YYYY-MM-DDTHH:MM±HH:MM — title`).
- The acceptance ledger is `.agents/uat/ledger.jsonl`, append-only, committed to git, and belongs to the main checkout. Never edit it by hand: the tools and the page write it.
- Acceptance items are created by clustering on the UAT side, never by an implementation session.
- Specs go in `specs`, memory in `.agents/memory/`, evidence in `.agents/implementations/`.

<!-- ask-init:end workflow -->
