# moonbaby — project guide (AGENTS.md)

> Memory contract (agent-framework v1): one fact, one home; never invent facts; progress lives in the todo tool.
> Plans in `specs/` (PLAN.md + unit specs), memory in `.agents/memory/`, evidence in `.agents/implementations/`.
> Audit with `/ask-init check`; read `.agents/memory/README.md` before writing memory.
> **写任何 MoonBit 代码前必读 `.agents/memory/MBTDEV.md`**（测试 100% 覆盖率、`mbt check` 文档测试、doc/CI/FFI/发布规范）。

> Created 2026-12-29 by `/ask-init` (agent-framework v1).

## What this is

`moonbaby` 是把 Babylon Lite（`@babylonjs/lite@1.48.0`，Apache-2.0）优雅的 WebGPU 使用体验带到 MoonBit 的库项目：MoonBit 原生重写（非绑定），暴露的 API 严格机械映射上游（snake_case），目标后端 js，零 npm 运行时依赖。模块：mooncakes `andares/moonbaby`（主库）+ `andares/moonkit`（工具库）；npm 规划 `moonbaby` + `@andares/moonkit`。

当前进度 **S0 已完成（仓库骨架 + WebGPU 冒烟）**：工作区 `moon.work`、`gpu/`（最小清屏/回读绑定）、`moonkit/js`、`demo/00-smoke`、`docs/` 三张清单、`tools/` CI 门、README。方案见 `docs/plan.md` + `docs/plan-v2.md`；S0 spec 见 `specs/moonbit-生态引入-babylon-lite-moonbaby-库方案调研.md`；后续 S1–S9 每阶段先写 spec。

## Hard rules (do not violate)

1. 记忆写入遵循 `.agents/memory/README.md`：one fact, one home；未核实写 `TBD`，不得把推断当事实。
2. 进度只写在 todo 工具，不在任何文档另立进度表（`.agents/memory/README.md` 写入规则 7）。
3. 变更记录写 `.agents/implementations/`（首行带分钟级时间）；`.agents/uat/ledger.jsonl` 只追加、只由工具或页面写（见下方 Ask workflow 区块）。
4. **阶段完整完成**：每个阶段（S0–S9）必须完整做完才能进入下一阶段，不得把未处理完的部分往后延，不得有虚假进度（测试没绿、demo 没跑、清单没更新都算没做完）。做到某阶段时若发现前期规划把后阶段的功能混进来了，允许把后阶段的内容提前到当前阶段一起做掉——进度只能超，不能拖。（崔总 2026-12-29）
5. **API 严格跟随上游**：在 API 进度完全追上 Babylon Lite 之前，对外 API（名字、参数顺序、可选参数、返回语义）严格按上游机械映射（`camelCase` → `snake_case` 等 MoonBit 风格），不得自行改名/重排；追上之后是否偏离视情况再定（崔总 2026-12-29）。内部文件与包组织可调。细则：`PORTING.md`。
6. **三张清单必维护**：`docs/parity.md`（`tools/parity.mbtx` 生成，不手改）、`docs/toolkit.md`、`docs/demos.md`；新接口/新工具包/新 demo 在同一改动里更新；阶段结束未更新 = 阶段未完成。
7. **工具库集群**：先查 `moonbitlang/core` / `x` / `async` / `moonbitstack`，没有再自建；新工具进 `moonkit/`（`andares/moonkit`，绝不依赖 `andares/moonbaby`）；禁止在引擎包内重复手搓。
8. 实测约束（2026-12-29，`docs/plan.md` 附录 A #2）：MoonBit `wasm-gc` 后端不支持 `extern "js"`（E4156），浏览器 WebGPU 目标只能走 MoonBit JS 后端（含 `extern "js"` 的包声明 `supported_targets = "js"`）。
9. **命名**：mooncakes `andares/moonbaby`（主库）+ `andares/moonkit`（工具库）；npm `moonbaby`（主库）+ `@andares/moonkit`（unscoped `moonkit` 已被占）；npm 自动发版延后（崔总已有 GitHub CI/CD 经验）。

## Commands

```bash
tools/ci.sh                                  # 全部门：fmt / check / test / 覆盖率 / parity / 无头 Chrome 冒烟
moon check --target js                       # 类型检查（默认 js）
moon test --target js --deny-warn            # 单元测试 + doc tests
tools/check_coverage.sh                      # 100% 分支覆盖门（gpu、moonkit）
tools/smoke_chrome.sh                        # 无头 Chrome WebGPU 冒烟（DOM 契约: MOONBABY_SMOKE_OK 51,102,153,255）
tools/build_demo_site.sh && python3 -m http.server -d _site 8080   # 构建并预览 demo 站点
moon run --target native tools/parity.mbtx   # 重新生成 docs/parity.md
tools/fetch_upstream.sh                      # 拉上游 index.d.ts 到 .repos/（dev-only）
```

框架侧：`/ask-init check`（审计）、`/ask`、`/ask-spec`、`/ask-review`、`/ask-uat`。环境与上游版本基线见 `.agents/memory/ARCHITECTURE.md`。

## Layout

```text
AGENTS.md                  会话入口与索引（本文件）
README.md                  软链 → moonbaby/README.mbt.md（GitHub 入口）
moon.work                  工作区 members = ["moonbaby", "moonkit", "demo/00-smoke"]
moonbaby/                  andares/moonbaby 模块：moon.mod、moon.pkg（根包，仅让 README.mbt.md 可被 moon test 检查）、
                           README.mbt.md / README.zh-CN.md、LICENSE / NOTICE / PORTING.md
moonbaby/gpu/              gpu 包：清屏+回读最小 WebGPU 绑定（+测试 + pkg.generated.mbti）
moonkit/                   andares/moonkit 模块（与 moonbaby 平级）：moon.mod、LICENSE、README.md、js/（首包）
demo/00-smoke/             纯 MoonBit 冒烟页（main/ 包 + index.html）
docs/                      plan.md / plan-v2.md / parity.md / toolkit.md / demos.md
skills/moonbaby/SKILL.md   moonbaby skill 骨架（babylite skill 的配套）
tools/                     build_demo_site.sh / smoke_chrome.sh / fetch_upstream.sh / parity.mbtx / check_coverage.sh / ci.sh
specs/                     PLAN.md + 单元 spec（S0 spec：moonbit-生态引入-babylon-lite-moonbaby-库方案调研.md）
.agents/                   框架材料：memory/（契约与记忆，含必读 MBTDEV.md）、uat/、implementations/、framework/
.github/workflows/ci.yml   CI 门（跑 tools/ci.sh）
```

- **模块平级**：`moonbaby/` 与 `moonkit/` 是工作区里平级的模块目录（仓库根不是任何模块）。原因（实测 2026-12-29）：`.moonignore` 按目录树继承，若 moonkit 嵌套在 moonbaby 根模块内，排除 `moonkit/` 的规则会让 `moonkit` 自己的 `moon package` 归档为空，不排除则主库归档会混入 moonkit 文件——两者无法用 ignore 规则区分。
- git：分支 `master`，远端 `origin git@github.com:andares/moonbaby.git`。

## Plan and memory index

### Plan

| File | Owns | Read when |
| --- | --- | --- |
| `specs/PLAN.md` | Route-level plan and open questions | before starting work |
| `specs/<unit>.md` | One unit of work: requirement / approach / acceptance | when doing that unit |
| `specs/moonbit-生态引入-babylon-lite-moonbaby-库方案调研.md` | S0 spec（已批准并实现）：骨架、治理文件、gpu 冒烟、清单、CI | S0 回顾、S1 起写新 spec 时参照 |
| `docs/plan.md` · `docs/plan-v2.md` · `docs/parity.md` · `docs/toolkit.md` · `docs/demos.md` | 两轮调研报告；三张清单（parity 生成、toolkit/demos 手维护） | 接手项目、做决定、查覆盖 |

### Memory

| File | Owns | Read when |
| --- | --- | --- |
| `.agents/memory/README.md` | Framework contract: roles, write rules, budgets, compaction | before writing memory |
| `.agents/memory/FINISHED.md` | closed work: summary + evidence pointer + historical appendices | closing work, tracing evidence |
| `.agents/memory/FUTURE.md` | deferred / rejected / waiting-for-a-trigger registry | before deferring or rejecting work |
| `.agents/memory/ARCHITECTURE.md` | layering, version baseline, decision records, investigation archive | layering, versions, cross-module changes |
| `.agents/memory/TERMS.md` | 易混术语表 | 名词有歧义时 |
| `.agents/memory/MBTDEV.md` | **MoonBit 库项目开发规范（必读）**：测试/覆盖率、文档与 `mbt check`、CI 门、FFI、发布、skill；可搬运 | **写 MoonBit 代码前必读** |

## Change impact index

| 改动 | 位置 | 同一改动里还要更新 |
| --- | --- | --- |
| 调研结论 / 路线 / 里程碑 / 风险 | `docs/plan.md`（一轮）· `docs/plan-v2.md`（二轮） | `specs/PLAN.md`（路线与开放问题）；拍板后把决策写进 `.agents/memory/ARCHITECTURE.md` |
| 新增/修改上游 API 实现 | 对应包（`gpu/` 或后续 `math/` `core/` …） | `docs/parity.md`（重新生成）＋ 测试（lib 包 100% 分支覆盖）＋ 若阶段切换则 `specs/PLAN.md` |
| 新增 `moonkit` 工具包 | `moonkit/<pkg>/` | `docs/toolkit.md` 行 ＋ 100% 覆盖 ＋ 先确认 core/x/async/moonbitstack 无现成 |
| 新增 demo | `demo/<nn-name>/`（嵌套模块 + `moon.work` 成员） | `docs/demos.md` 行（`tools/build_demo_site.sh` 自动收录） |
| 工具/门 | `tools/` · `.github/workflows/ci.yml` | `tools/ci.sh` 串起来；`moonbaby/README.mbt.md` 与 `moonbaby/README.zh-CN.md` 的开发命令同步 |
| README 目的句/广告/状态 | `moonbaby/README.mbt.md` ＋ `moonbaby/README.zh-CN.md` | 两份保持一致；根 `README.md` 是到 `moonbaby/README.mbt.md` 的软链 |
| skill | `skills/moonbaby/SKILL.md` | 与 `docs/parity.md` 现状一致；配套 babylite skill 分工不变 |
| MoonBit 开发规范（测试/覆盖率/文档/CI/FFI/发布） | `.agents/memory/MBTDEV.md` | 改规范时同步 `AGENTS.md` 的 Memory 索引说明；项目专属条目改标记 `[项目]` 段落 |
| 记忆契约与记忆文件规则 | `.agents/memory/README.md` | 本文件 Plan and memory index（仅当文件名或索引变了） |
| 框架工作流区块 | 本文件 `ask-init:begin/end` 之间 | 由 `/ask-init refresh` 维护，不要手改 |

## Terms

完整表见 `.agents/memory/TERMS.md`。最易混的一对：**上游** = Babylon Lite（npm `@babylonjs/lite`），**moonbaby** = 本仓库项目名。

## Framework maintenance

- framework: agent-framework v1 (`.agents/framework/state.toml`)
- budgets: AGENTS.md soft 12000 / hard 20000 characters; one memory file 80000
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
