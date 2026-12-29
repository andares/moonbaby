# Architecture

> Layering, version baseline, decision records (context / decision / consequence / date)
> and the investigation archive. One fact, one home.

## Layering

现状（2026-12-29，S0 完成后）：

| 单元 | 目录 | 说明 |
| --- | --- | --- |
| `andares/moonkit/js` | `moonkit/js/` | 工具库模块 `andares/moonkit` 首个包：`JsValue` / `JsPromise` / typed-array 桥；**不依赖** `andares/moonbaby` |
| `andares/moonbaby/gpu` | `moonbaby/gpu/` | 主库首个包：清屏 + 像素回读的最小 WebGPU 绑定（`extern "js"`）；依赖 `andares/moonkit/js` |
| `andares/moonbaby`（根包） | `moonbaby/moon.pkg` | 无源码，仅让 `README.mbt.md` 作为可执行文档被 `moon test` 检查 |
| `andares/moonbaby-demo-smoke` | `demo/00-smoke/main/` | 嵌套 demo 模块：纯 MoonBit 冒烟页；依赖 `gpu` + `moonkit/js` |
| 工作区 | `moon.work` | members = `["moonbaby", "moonkit", "demo/00-smoke"]`（平级模块目录；仓库根不是模块） |

后续阶段的包分层（计划，未落地）：`docs/plan.md` §6.1，修订见 `docs/plan-v2.md` §6。跨包单向依赖；互引用的实体类型在 S2 起合并进宽包 `core`。

模块目录平级的原因（2026-12-29 实测）：`.moonignore` 按目录树继承；moonkit 若嵌套在 moonbaby 模块根内，排除它的规则会让 moonkit 自己的归档为空、不排除则主库归档混入 moonkit 文件。

S1 增补（计划，未落地）：`moonbaby/gpu` 拆成纯 MoonBit 契约（WebGPU 形状）+ `moonbaby/gpu/js` 浏览器后端 + `moonbaby/gpu/mock` 录制后端；native 后端不在 S1。见 `specs/S1-gpu-contract.md`。

## Version baseline

来自 `docs/plan.md` 头注（2026-12-29 调研时的实测环境，未在仓库内复测）：

| 项 | 版本 |
| --- | --- |
| moon | 0.1.20261218 (6ec65ea 2026-12-18) |
| moonc | v1.0.0-rc3+59b6157b9 (2026-12-22) |
| Node | v26.15 |
| 上游 `@babylonjs/lite` | 1.48.0（2026-12-17 发布，Apache-2.0） |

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
- **D10 GPU 契约与跨后端路线**（2026-12-29，崔总确认按调研建议执行）：`gpu` 采用「WebGPU 形状的纯 MoonBit 契约 + 可替换后端」；S1 落契约 + `gpu/js` + `gpu/mock`，不实现 native、不自研 Vulkan 级抽象，WGSL 保持唯一 shader 源；未来 native 首期从 offscreen/readback 开始（优先 wgpu-native / `wgpu_mbt`），窗口 surface 后补；一致性按能力查询与降级处理，不要求跨后端像素一致。依据 `docs/research-render-backends.md`，工作项 `specs/S1-gpu-contract.md`。

## Investigation archive

- 2026-12-29 S0 实测（写进 S0 spec 与 `.agents/implementations/` 记录）：headless Chrome 的 WebGPU canvas swap chain 需要 `--enable-features=Vulkan --use-angle=swiftshader`（否则 configure 后 device 立刻 destroyed，`mapAsync` 报 "A valid external Instance reference no longer exists"）；`--virtual-time-budget` 下 `GPUBuffer.mapAsync` 不会在期限内 resolve，故冒烟用 CDP 实时轮询。
- 2026-12-29 跨渲染后端调研归档：`docs/research-render-backends.md`（MoonBit 多目标、moonwgpu/wgpu_mbt/moonnaga、Godot RenderingDevice、提前抽象成本）。
