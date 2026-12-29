# Architecture

> Layering, version baseline, decision records (context / decision / consequence / date)
> and the investigation archive. One fact, one home.

## Layering

现状（2026-12-30，S1 完成后）：

| 单元 | 目录 | 说明 |
| --- | --- | --- |
| `andares/moonkit/js` | `moonkit/js/` | 工具库首个包：`JsValue`/`JsPromise`/typed-array 桥（js-only package）；**不依赖** `andares/moonbaby` |
| `andares/moonbaby/math` | `moonbaby/math/` | 纯 MoonBit math（Vec2/3/4、Mat4、Quat、Color3/4、Aabb、Ray、Spherical/Polar、Decomposed、Observable*）；js + wasm-gc |
| `andares/moonbaby/gpu` | `moonbaby/gpu/` | 纯 MoonBit WebGPU 形状契约（全量公开方法/描述符/枚举+flags/`GpuError`/error scope/`GpuAdapterInfo`/`GpuFeatures`/`GpuLimits`/`GpuBackend`/`Surface`/render bundle/external texture）；js + wasm-gc；生成枚举表 `generated_webgpu_enums.mbt` |
| `andares/moonbaby/gpu/js` | `moonbaby/gpu/js/` | 浏览器 WebGPU 后端（js-only）：生成签名 schema、53 个描述符转换器与 111 个逐 overload 调用/属性壳 + 手写资源表/owner/error scope/Promise 桥 |
| `andares/moonbaby/gpu/mock` | `moonbaby/gpu/mock/` | 纯 MoonBit 录制型 mock 后端（调用日志 + 注入返回/失败）；js + wasm-gc |
| `andares/moonbaby`（根包） | `moonbaby/moon.pkg` | 无源码，仅让 `README.mbt.md` 作为可执行文档被 `moon test` 检查；js-only |
| `andares/moonbaby-demo-smoke` | `demo/00-smoke/main/` | 嵌套 demo 模块：契约 + `gpu/js` 冒烟页（js-only） |
| 工作区 | `moon.work` | members = `["moonbaby", "moonkit", "demo/00-smoke"]` |

依赖方向：`math`（无依赖）→ `gpu`（条约）→ `gpu/js`（实现，另依赖 `moonkit/js`）/ `gpu/mock`（实现）；上层只依赖 `gpu` 契约。模块 `moonbaby/moon.mod` `supported_targets = "+js+wasm-gc"`（`preferred_target = "js"`）；js 专属包在包级声明 `supported_targets = "js"`；纯层禁 JS/DOM 泄漏由 `tools/check_pure_layers.sh` 检查（AGENTS 硬规则 10）。

模块目录平级的原因（2026-12-29 实测）：`.moonignore` 按目录树继承；moonkit 若嵌套在 moonbaby 模块根内，排除它的规则会让 moonkit 自己的归档为空、不排除则主库归档混入 moonkit 文件。

后续阶段的包分层（计划，未落地）：`docs/plan.md` §6.1，修订见 `docs/plan-v2.md` §6。跨包单向依赖；互引用的实体类型在 S2 起合并进宽包 `core`。第一个真实渲染 demo（`demo/01-clear`）在 S2。

## Version baseline

来自 `docs/plan.md` 头注（2026-12-29 调研时的实测环境，未在仓库内复测）：

| 项 | 版本 |
| --- | --- |
| moon | 0.1.20261218 (6ec65ea 2026-12-18) |
| moonc | v1.0.0-rc3+59b6157b9 (2026-12-22) |
| Node | v26.15 |
| 上游 `@babylonjs/lite` | 1.48.0（2026-12-17 发布，Apache-2.0） |

### Upstream source

- **本地参考副本**：`../Babylon-Lite`（相对仓库根；`https://github.com/BabylonJS/Babylon-Lite`，Apache-2.0，完整 git clone 含全部 tag，位于上层目录、不属 moonbaby 仓库、不入 git）。TS 源码：`../Babylon-Lite/packages/babylon-lite/src/`；官方架构规格：`../Babylon-Lite/docs/lite/architecture/`。仅用于阅读/查上游实现，不参与构建；npm tarball 仍由 `tools/fetch_upstream.sh` 固定到 1.48.0（parity 门读 `.repos/@babylonjs/lite/index.d.ts`）。
- **当前检出**：tag `npm-lite-v1.48.0`（commit `c0f7468ef0a1c29d108b9a8ecc665f1cbce7ded7`，2026-12-17）——对应 npm 基线 1.48.0。2026-12-30 克隆时上游 master 为 `83ecf81c`（2026-12-24，比 v1.48.0 多 11 个提交；当时尚无更新的 `npm-lite-v*` tag）。
- **纪律**：S0–S9 全部完成前保持 `npm-lite-v1.48.0`（API 严格按基线机械映射）。
- **全部阶段完成后的升级/比较流程**（随时可用）：

  ```bash
  git -C ../Babylon-Lite fetch --tags --prune
  git -C ../Babylon-Lite tag --sort=-v:refname | grep '^npm-lite-v' | head -1   # 最新 npm 版本 tag
  git -C ../Babylon-Lite log --oneline npm-lite-v1.48.0..<新tag>               # 版本间提交
  git -C ../Babylon-Lite diff npm-lite-v1.48.0..<新tag> -- packages/babylon-lite   # 源码差异
  git -C ../Babylon-Lite checkout <新tag>                                      # 切到新版本参考
  ```

  升级时同一改动同步：`tools/fetch_upstream.sh` 的 version/sha256、本文件 Version baseline、重生成 `docs/parity.md`（`tools/fetch_upstream.sh && moon run --target native tools/parity.mbtx`）、受影响的 `docs/divergences.md` 与实现。

## Decisions

- **D1 路线：MoonBit 原生重写，不做 npm 绑定**（2026-12-29，崔总确认）。Context：绑定路线三条实测障碍（MoonBit 不能 import npm ESM / `extern "js"` 只能内联或绑全局 / `#external type` = any 且 `extern "js"` 不支持 wasm-gc）。Decision：原生重写，API 形状对齐 Babylon Lite，目标 js 后端，零 npm 运行时依赖。Consequence：工作量按 S0–S9 分期；见 `docs/plan.md` §4、`docs/plan-v2.md` §1。
- **D2 API 机械映射**（2026-12-29，崔总）。对外 API 严格按上游机械映射（`camelCase` → `snake_case`，参数顺序/可选参数/返回语义一致）；内部文件与包组织可调整。细则：`PORTING.md`。
- **D2b API 严格跟随的时限**（2026-12-29，崔总追加）：在 API 进度完全追上 Babylon Lite 之前必须严格跟上游；追上以后视情况再定。已写入 `AGENTS.md` 硬规则 5。
- **D3 命名与发布**（2026-12-29，崔总）：mooncakes `andares/moonbaby` + `andares/moonkit`；npm `moonbaby` + `@andares/moonkit`（unscoped `moonkit` 已被占）；npm 自动发版延后（GitHub CI/CD，已有经验）。
- **D4 阶段纪律**（2026-12-29，崔总）：每阶段必须完整完成，不得把未完成部分往后延，不得虚假进度；后阶段内容可提前并入当前阶段（进度只可超不可拖）。原文见 `AGENTS.md` 硬规则 4 与 S0 spec。
- **D5 提交**（2026-12-29，崔总）：每个单元结束做一次本地 git commit（不 push）。
- **D6 README**（2026-12-29，崔总）：英文 `README.mbt.md` 主 + 中文 `README.zh-CN.md` 副 + `README.md` 软链；目的句「把 Babylon Lite 优雅的 WebGPU 使用体验带到 MoonBit」；底部两行徽章式 powered-by 广告（pi + @andares/pi-toolkits）。
- **D7 早先决策**（2026-12-29 采纳）：S0–S9 顺序由 agent 定；许可证跟随上游 Apache-2.0（LICENSE 原文 + NOTICE + 非官方声明 + 逐文件 provenance 头）；`docs/plan.md` §13 五项按建议通过。
- **D8 spec 粒度**（2026-12-29，崔总）：S0 spec 单单元批准；S1 起各自再写 spec。
- **D9 三张清单与工具库集群**（2026-12-29，崔总）：`docs/parity.md` / `docs/toolkit.md` / `docs/demos.md` 必须持续维护；基础工具库集群 `andares/moonkit`（`moonkit/`），先查 core/x/async/moonbitstack 再自建；es-toolkit 是 TS 库，MoonBit 不能引入（只借鉴 API 设计）。
- **D10 GPU 契约与跨后端路线**（2026-12-29，崔总确认按调研建议执行）：`gpu` 采用「WebGPU 形状的纯 MoonBit 契约 + 可替换后端」；S1 落契约 + `gpu/js` + `gpu/mock`，不实现 native、不自研 Vulkan 级抽象，WGSL 保持唯一 shader 源；未来 native 首期从 offscreen/readback 开始（优先 wgpu-native / `wgpu_mbt`），窗口 surface 后补；一致性按能力查询与降级处理，不要求跨后端像素一致。依据 `docs/research-render-backends.md`，工作项 `specs/S1-gpu-contract.md`；**S1 已按此落地**（2026-12-29，S1 执行 spec `specs/s0已经完成-s1可以开工-同时加入s1-增补工作项-提前做好webgpu接口抽.md`）。**S1 复审进展**：契约补齐 WebGPU 公开方法/描述符/枚举/limits，JS 后端捕获同步异常并路由到 error scope/uncaptured handler、按 owner 清理设备资源与 surface 当前纹理，mock 镜像新增面并追踪已释放句柄；`tools/check_webgpu_surface.mjs` 检查 schema→契约成员存在，`tools/parity.mbtx` 只扫描上游 API 包。**验收未闭合**：`tools/gen_gpu_binding.mjs` 仍只生成枚举/schema，实际描述符与调用壳为手写，尚未满足 spec 的 IDL 生成要求；该完整性门也不校验参数类型与全部重载签名。 **S1 收口（2026-12-30，收口 spec `specs/调研制定完全完成s1目标所需要做的工作spec-准备继续实施.md` 批准实施）**：固定 TypeScript `5.9.3` compiler API（`.repos/typescript` tarball + sha256 缓存，无 package.json/node_modules）解析 pinned `@webgpu/types@0.1.74`；AST 模型含 106 个唯一接口（修正旧正则 `GPU\w+` 漏根接口 `GPU` 的缺陷）、声明合并与 `Omit`/`Required` 继承、`Iterable`/`Record`/`Promise`/重载；`gpu/js` 生成 53 个真实描述符转换器与 111 个逐 overload 方法/属性调用壳并由后端直接调用；公开纯契约保留手写语义层（closed one-of enum、optional entryPoint/copy size、nullable 槽位），`tools/webgpu_contract_map.mjs` 作为生成器与 `tools/check_webgpu_surface.mjs` 共享映射，签名门直接读 `pkg.generated.mbti` 核对参数/optional/返回/字段/枚举变体/flag 常量及生成函数从手写后端的可达性。S1 验收完成。
- **D11 多后端预留为硬约束**（崔总 2026-12-29，S1）：除后端实现包及边界层（`gpu/js`、未来 `gpu/native`、`web`/`facade` 的 JS 边界）外，代码不得使用限定后端/平台的 API（`window`/`document`/`navigator.gpu`/`Promise`/`@js.JsValue`/`extern "js"`/`#external`/DOM 对象）；纯层只用纯 MoonBit 与契约类型、平台能力由调用方注入后端。已写入 `AGENTS.md` 硬规则 10，门：`tools/check_pure_layers.sh`。

## Investigation archive

- 2026-12-29 S0 实测（写进 S0 spec 与 `.agents/implementations/` 记录）：headless Chrome 的 WebGPU canvas swap chain 需要 `--enable-features=Vulkan --use-angle=swiftshader`（否则 configure 后 device 立刻 destroyed，`mapAsync` 报 "A valid external Instance reference no longer exists"）；`--virtual-time-budget` 下 `GPUBuffer.mapAsync` 不会在期限内 resolve，故冒烟用 CDP 实时轮询。
- 2026-12-29 跨渲染后端调研归档：`docs/research-render-backends.md`（MoonBit 多目标、moonwgpu/wgpu_mbt/moonnaga、Godot RenderingDevice、提前抽象成本）。
- 2026-12-29 S1 实测（写进 S1 spec 与 change record）：`moonbaby/moon.mod` `supported_targets = "+js+wasm-gc"` 与包级 `supported_targets = "js"` 组合可用；`moon check/test --target wasm-gc <path>` 对纯包生效，且 `moon check --target wasm-gc` 不改写 `pkg.generated.mbti`；`Int64` 负值经 `extern "js"` 变成无符号大数（`-1L` → `18446744073709551615`），不要用负 `Int64` 哨兵。
