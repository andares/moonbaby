# SPEC: moonbaby S0 — 仓库骨架、治理文件与 WebGPU 冒烟

## Context

moonbaby 的目标是把 Babylon Lite（`@babylonjs/lite@1.48.0`，Apache-2.0）优雅的 WebGPU 使用体验带到 MoonBit。两轮调研已落盘：`docs/plan.md`（一轮）与 `docs/plan-v2.md`（二轮），结论是原生重写、暴露的 API 严格机械映射上游（snake_case）、十个阶段 S0–S9、模块 `andares/moonbaby` + `andares/moonkit`；开发规范沉淀在 `.agents/memory/MBTDEV.md`（100% 分支覆盖、`mbt check` 文档测试、CI/FFI/发布约定）。

仓库目前只有文档与框架 memory：没有 `moon.mod`、没有源码、没有 CI、没有任何 git 提交。继续写移植代码之前，需要先把工程底座立起来：清单、许可证与声明、README、开发约束、CI 门，以及一条能证明「MoonBit JS 后端 + 浏览器 WebGPU + 无头测试」全链路可用的最小冒烟。

本 spec 只覆盖第一个单元 S0（崔总 2026-12-29 确认，D8）；S1 起各自再写 spec。

## Goal

S0 结束时，仓库是一个可构建、可测试、可冒烟的 MoonBit 工作区：`moon fmt --check`、`moon check --deny-warn --target js`、`moon test --target js --deny-warn`、100% 分支覆盖门、无头 Chrome 像素回读全部通过；`andares/moonbaby` 与 `andares/moonkit` 两个模块清单就位；README（英文主 + 中文副）与 LICENSE/NOTICE/PORTING 讲清目的与合规声明；AGENTS.md 写入「阶段必须完整完成、进度只可超不可拖」的硬约束；三张清单（parity / toolkit / demos）就位且 parity 由脚本生成；skill 骨架就位；最后留下一次本地 git commit。

## Scope

In（S0 交付）：

- 工作区：根 `moon.work`（成员 = 主库根、`moonkit`、`demo/00-smoke`）；主库模块 `andares/moonbaby`（`moon.mod`，`preferred_target = "js"`）；工具库模块 `andares/moonkit`（`moonkit/moon.mod`）。
- 治理文件：`LICENSE`（Apache-2.0 原文，跟随上游）、`NOTICE`（derived from `@babylonjs/lite` 1.48.0，Modifications: rewritten in MoonBit）、`PORTING.md`（API 机械映射与文件归属约定）、`.gitignore`、`.moonignore`。
- README：`README.mbt.md`（英文、可执行文档）、`README.zh-CN.md`（中文）、`README.md`（软链到 `README.mbt.md`）；含目的句与底部 powered-by 广告（D6）。
- `AGENTS.md`：写入阶段完整完成硬约束（D4 原文），并同步 What this is / Commands / Layout / Change impact index；`specs/PLAN.md` 同步状态。
- `moonkit/js` 包：`andares/moonkit` 的第一个工具包——Promise 桥与 TypedArray / JS 值薄封装，Node 侧可测。
- `gpu` 包（`andares/moonbaby/gpu`）：清屏链路的 WebGPU 最小绑定——`navigator.gpu` → `requestAdapter` → `requestDevice` → canvas `configure` → `beginRenderPass` 清屏 → `submit`，含 Node mock 测试。
- `demo/00-smoke`：纯 MoonBit 冒烟页（ESM 构建），渲染清屏后回读一个像素并把结果写进 DOM。
- `tools/`：`build_demo_site.sh`、`smoke_chrome.sh`、`fetch_upstream.sh`、`parity.mbtx`、`check_coverage.sh`、`ci.sh`。
- 三张清单：`docs/parity.md`（由 `tools/parity.mbtx` 生成上游导出清单，状态全为 `deferred:S<n>`）、`docs/toolkit.md`、`docs/demos.md`。
- `skills/moonbaby/SKILL.md` 骨架（合法 frontmatter：`name: moonbaby`、`description`；正文写 S0 现状与可用命令）。
- `.github/workflows/ci.yml`：调用 `tools/ci.sh` 的 CI 门。
- 收尾：本地 git commit（D5）。

Out（S0 不做）：

- 不移植 math / scene / camera / light / material / mesh / shader 等 S1+ 的包；`gpu` 只做清屏链路用到的 WebGPU 调用。
- 不做 npm 发布与自动发版（D3：延后，成型后再按 GitHub CI/CD 调）。
- 不发布 mooncakes 模块、不发布 skill、不写 `scripts/install-skills.sh`（S9）。
- 不做 `demo/01-clear` 及之后的 demo（S2 起）。
- 不 push 远端（只本地 commit）。

## Decisions

D1 路线：MoonBit 原生重写，API 形状对齐 Babylon Lite；不做 npm 绑定（崔总 2026-12-29 确认）。
D2 API 规则：暴露出去的 API 严格按上游机械映射（如 `createEngine` → `create_engine`，参数顺序、可选参数、返回语义一致）；内部文件与包的组织可优化调整（崔总 2026-12-29）。
D3 命名：mooncakes 发 `andares/moonbaby`（主库）与 `andares/moonkit`（工具库）；npm 发 `moonbaby`（主库）与 `@andares/moonkit`（工具集；unscoped `moonkit` 已被占）；npm 自动发版延后（崔总已有 GitHub CI/CD 现成经验）。
D4 阶段纪律（写进 AGENTS.md 硬约束）：每个阶段必须完整完成，不得把未处理完的部分往后延，不得有虚假进度；做到某阶段时若发现前期规划把后阶段的功能混进来了，允许把后阶段的内容提前到当前阶段一起做掉——进度只能超，不能拖。
D5 提交：每个单元（含 S0）结束时做一次本地 git commit（不 push）。
D6 README：英文 `README.mbt.md` 为主、`README.zh-CN.md` 为副，`README.md` 软链英文；目的句为「把 Babylon Lite 优雅的 WebGPU 使用体验带到 MoonBit」；底部用崔总选定的两行徽章式 powered-by 广告（`pi` + `@andares/pi-toolkits`）。
D7 早先决策（2026-12-29 采纳）：S0–S9 顺序由 agent 定；许可证跟随上游（Apache-2.0 + NOTICE + 非官方声明）；`docs/plan.md` §13 五项按建议通过。
D8 本 spec 只覆盖 S0 单元（崔总 2026-12-29 选择）。

## Approach

**1. 工作区与模块。** 根目录建 `moon.work`，`members = [".", "moonkit", "demo/00-smoke"]`（嵌套模块 + 工作区在本机 `moon 0.1.20261218` 实测可行）。主库 `moon.mod` 用 `name = "andares/moonbaby"`、`preferred_target = "js"`、`supported_targets = "js"`、`license = "Apache-2.0"`、`readme = "README.mbt.md"`；工具库 `moonkit/moon.mod` 用 `name = "andares/moonkit"`，只声明实际支持的 target（`js` 包声明包级 `supported_targets = "js"`，纯逻辑包不限制）。主库暂不建根包（无根 `.mbt`），首个包是 `gpu/`。

**2. 合规与文档。** `LICENSE` 原样复制上游包里的 Apache-2.0 全文；`NOTICE` 写清 derived from `@babylonjs/lite@1.48.0`（https://github.com/BabylonJS/Babylon-Lite，Apache-2.0），Modifications: rewritten in MoonBit，并声明不包含上游打包的第三方 vendor（manifold-3d / recast-navigation / text-shaper / navcat / mathcat）；`PORTING.md` 记录 API 机械映射规则（`camelCase` → `snake_case`、参数顺序与可选参数、上游一个 `.ts` 对应一个 `.mbt`、每文件顶行 `// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): <上游路径>`、内部布局可调）。README 英文主、中文副、`README.md` 软链；顶部写目的与非官方声明，中段写当前状态（S0 早期，尚无 API 可依赖）与开发命令，底部放 D6 的徽章式广告。

**3. 微冒烟链路。** `moonkit/js` 提供 `#external type` 的 JS 值与 Promise 桥（`Promise::from_async` 用法在 `MBTDEV.md` 已验证）并带 Node 单测；`gpu` 包只用 `extern "js"` 内联 lambda 包住清屏所需的那几个 WebGPU 调用，把 `navigator.gpu` 当依赖注入点（测试里用 fake `navigator.gpu` 对象）；`demo/00-smoke` 是嵌套模块的 `foreign_library` 包（`link: { "js": { "format": "esm" } }`）+ `index.html` + `main.mbt`，页面 import 构建产物，清屏后把回读的像素写进 DOM。

**4. 清单与工具。** `tools/fetch_upstream.sh` 用 curl 取 `https://registry.npmjs.org/@babylonjs/lite/-/lite-1.48.0.tgz` 解到 `.repos/`（本机 `npm pack` 被配置禁掉，curl 实测可用）；`tools/parity.mbtx` 读 `.repos/.../index.d.ts` 的 export 清单 × 各包 `pkg.generated.mbti` 的 public 符号，生成 `docs/parity.md`（S0 全部条目为 `deferred:S1`…）；`docs/toolkit.md` 登记 `moonkit/js` 及其来源（自研 / core / x），`docs/demos.md` 登记 `demo/00-smoke`。`tools/build_demo_site.sh` 把各个 demo 的 `main.js` 与 `index.html` 汇总到 `_site/`。

**5. CI 与收尾。** `tools/ci.sh` 串起本地同样的门：`moon fmt --check`、`moon check --deny-warn --target js`、`moon test --target js --deny-warn`、`moon coverage clean` + `moon test --enable-coverage --target js` + `check_coverage.sh` 判 100%、`tools/fetch_upstream.sh` + `moon run tools/parity.mbtx` + `git diff --exit-code docs/parity.md`、`tools/smoke_chrome.sh`。`.github/workflows/ci.yml` 在 ubuntu-latest 上装 MoonBit 后调用它。全部通过后 `git add -A && git commit`。

## Data & contracts

目录树（S0 结束时的形态）：

```text
moon.work                      members = [".", "moonkit", "demo/00-smoke"]
moon.mod                       andares/moonbaby
LICENSE / NOTICE / PORTING.md
README.mbt.md / README.zh-CN.md / README.md(软链)
.gitignore / .moonignore
gpu/                           andares/moonbaby/gpu（最小 WebGPU 绑定）
moonkit/                       andares/moonkit
moonkit/moon.mod
moonkit/js/                    Promise/TypedArray/JS 值薄封装
demo/00-smoke/                 冒烟页（moon.mod / moon.pkg / main.mbt / index.html）
docs/plan.md / plan-v2.md / parity.md / toolkit.md / demos.md
skills/moonbaby/SKILL.md
tools/                         build_demo_site.sh / smoke_chrome.sh / fetch_upstream.sh
                               parity.mbtx / check_coverage.sh / ci.sh
specs/PLAN.md / 本 spec
.agents/                       框架 memory（MBTDEV.md 等）
.github/workflows/ci.yml
```

`AGENTS.md` 的新增硬约束原文（D4）：

> **阶段完整完成**：每个阶段（S0–S9）必须完整做完才能进入下一阶段，不得把未处理完的部分往后延，不得有虚假进度（测试没绿、demo 没跑、清单没更新都算没做完）。做到某阶段时若发现前期规划把后阶段的功能混进来了，允许把后阶段的内容提前到当前阶段一起做掉——进度只能超，不能拖。

冒烟页 DOM 契约：清屏色固定 `rgba(51, 102, 153, 255)`（0.2/0.4/0.6/1.0），回读后在 `#smoke-status` 写入 `MOONBABY_SMOKE_OK 51,102,153,255`（失败写 `MOONBABY_SMOKE_FAIL <原因>`）；`tools/smoke_chrome.sh` 起本地临时静态服务后用 `google-chrome --headless=new --enable-unsafe-webgpu --enable-unsafe-swiftshader --virtual-time-budget=8000 --dump-dom`，结尾 `0` 且输出含 `MOONBABY_SMOKE_OK 51,102,153,255`。

`docs/parity.md` 列：`Upstream symbol | Kind (function/type/interface/enum/const) | moonbaby symbol | Status | Module | Evidence`；`Status` 枚举：`ported` / `partial` / `skipped` / `deferred:S<n>`。生成器 `tools/parity.mbtx` 只读上游 `index.d.ts` 与各包 `pkg.generated.mbti`，不手改表体。
`docs/toolkit.md` 列：`Package | What | Source (self / core / moonbitlang/x / moonbitstack) | Used by | Coverage`。
`docs/demos.md` 列：`Demo | Stage | Capabilities | Screenshot | Run`。

`tools/check_coverage.sh` 契约：先 `moon coverage clean`，再 `moon test --enable-coverage --target js`，`moon coverage report -f summary` 输出中每个文件都必须为 `N/N`（工具无阈值参数，实测），否则非零退出。

## Files

| 文件 | 职责 |
| --- | --- |
| `moon.work` | 工作区：主库、`moonkit`、`demo/00-smoke` |
| `moon.mod` | 主库模块 `andares/moonbaby` 清单（js 目标，Apache-2.0） |
| `moonkit/moon.mod`、`moonkit/js/*` | 工具库模块 `andares/moonkit` 与首个 `js` 包（含测试与 doc test） |
| `gpu/moon.pkg`、`gpu/*.mbt` | `andares/moonbaby/gpu`：清屏链路最小 WebGPU 绑定与 Node mock 测试 |
| `demo/00-smoke/*` | 纯 MoonBit 冒烟 demo（ESM 构建 + index.html） |
| `LICENSE`、`NOTICE`、`PORTING.md` | 许可证跟随上游、归属与修改声明、移植约定 |
| `README.mbt.md`、`README.zh-CN.md`、`README.md` | 项目 README（英文主/中文副/软链），目的句 + 底部广告 |
| `.gitignore`、`.moonignore` | 忽略 `_build/`、`.repos/`、`_site/` 等；发布归档排除 `docs/`、`demo/`、`moonkit/`、`tools/` |
| `AGENTS.md`、`specs/PLAN.md` | 写入阶段完整完成约束并同步现状 |
| `docs/parity.md`、`docs/toolkit.md`、`docs/demos.md` | 三张清单（parity 由脚本生成） |
| `tools/fetch_upstream.sh`、`tools/parity.mbtx` | 取上游 `index.d.ts` 并生成 `docs/parity.md` |
| `tools/build_demo_site.sh`、`tools/smoke_chrome.sh` | 构建 `_site/`；无头 Chrome 冒烟校验 |
| `tools/check_coverage.sh`、`tools/ci.sh` | 覆盖率 100% 门；本地 CI 门入口 |
| `.github/workflows/ci.yml` | 跑 `tools/ci.sh` |
| `skills/moonbaby/SKILL.md` | skill 骨架（合法 frontmatter + 现状与命令） |

## Milestones

**M1 骨架与治理文件**：`moon.work`、两个 `moon.mod`、`LICENSE`、`NOTICE`、`PORTING.md`、`.gitignore`、`.moonignore`、英文/中文 README、`AGENTS.md` 硬约束与现状同步。验收：`moon fmt --check` 与 `moon check --target js` 通过（含空壳包），`README.mbt.md` 代码块可被 `moon test` 检查，文件中不含 `TODO(ask-init)`。

**M2 工具包与 gpu 最小绑定**：`moonkit/js` 与 `gpu/` 完成，Node 侧 mock `navigator.gpu` 的测试覆盖清屏链路全部调用；`mbt check` 文档测试加在 `gpu` 的关键入口上（`MBTDEV.md` 判据）。验收：`moon test --target js --deny-warn` 全绿，`tools/check_coverage.sh` 报告 100%。

**M3 冒烟 demo 与无头 Chrome**：`demo/00-smoke` 构建为 ESM 并在无头 Chrome（SwiftShader）里清屏 + 像素回读成功；`tools/build_demo_site.sh` 与 `tools/smoke_chrome.sh` 落盘。验收：`tools/smoke_chrome.sh` 退出 0 且输出含 `MOONBABY_SMOKE_OK 51,102,153,255`。

**M4 清单、CI 与提交**：`tools/fetch_upstream.sh` + `tools/parity.mbtx` 生成 `docs/parity.md`（全部 `deferred:S<n>`），`docs/toolkit.md`/`docs/demos.md` 有首条记录，`skills/moonbaby/SKILL.md` 骨架就位，`tools/ci.sh` 串起所有门，`.github/workflows/ci.yml` 调用它。验收：`tools/ci.sh` 本地全绿；`moon package --list`（主库、moonkit）内容符合 `.moonignore`；本地 git commit 完成。

## Verification

```bash
moon fmt --check
moon check --deny-warn --target js
moon test --target js --deny-warn
tools/check_coverage.sh                       # 每文件 N/N（100% 分支覆盖）
tools/fetch_upstream.sh && moon run tools/parity.mbtx && git diff --exit-code docs/parity.md
tools/smoke_chrome.sh                         # 输出 MOONBABY_SMOKE_OK 51,102,153,255
moon package --list                           # 主库与 moonkit 的归档内容
tools/ci.sh                                   # 上面全部串起来
git log --oneline -1                          # S0 的本地 commit
```

人工检查：README 英文/中文/软链三件套内容一致且含目的句与底部广告；`NOTICE`/`PORTING.md` 的归属与修改声明齐全；`docs/parity.md` 行数覆盖上游 1,310 个函数且无 `ported` 假条目。

## Risks

无头 Chrome 的 WebGPU 在 GitHub Actions 的 ubuntu-latest 上可能因 SwiftShader/驱动差异失败或超时——缓解：`tools/smoke_chrome.sh` 先在本机实测通过；CI 用同一脚本，若 runner 不支持则记录证据并把 CI 该步降级为本地门（记入 `specs/PLAN.md`），不伪造跳过。

`gpu` 包的 `extern "js"` 薄壳在 coverage 里可能显示未覆盖——缓解：Node 测试注入 fake `navigator.gpu` 对象跑通整条清屏调用链，让 extern lambda 也被执行到；确实无法覆盖的防御分支才用 `#coverage.skip` 并写理由。

S0 容易被拖成提前写渲染功能——缓解：Scope 明确 Out 列表，`gpu` 只实现清屏所需调用；任何多做的功能只能是把后续阶段内容提前（D4 允许），不允许留下半成品。

## Open questions

（无——崔总 2026-12-29 已确认路线、命名、阶段纪律、README 语言与广告样式、提交策略与 S0 范围。）
