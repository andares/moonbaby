# Plan (open work)

> Route-level plan and open questions only. A unit of work gets its own
> `specs/<unit>.md` before implementation starts; closed work moves to
> `.agents/memory/FINISHED.md` as a summary plus an evidence pointer.
> Progress itself lives in the todo tool — never here.

## Route

- 阶段计划：S0–S9 十个阶段，见 `docs/plan-v2.md` §3。当前进行到 **S9 发布形态**；S0–S8 已收口（S1–S3 早期收口，S4–S8 验收记录见 `FINISHED.md`）。
- **S0 已完成**（2026-12-29）：仓库骨架、治理文件、`moonkit/js`、`gpu` 最小绑定、`demo/00-smoke`、三张清单、skill、CI 门。spec：`specs/moonbit-生态引入-babylon-lite-moonbaby-库方案调研.md`；摘要见 `FINISHED.md`。
- **S1 已完成**（2026-12-30 收口验收）：`math`、`gpu` 纯契约、`gpu/js` 生成式绑定、`gpu/mock`、`demo/00-smoke` 迁移。spec：`specs/s0已经完成-s1可以开工-同时加入s1-增补工作项-提前做好webgpu接口抽.md`（并入 `specs/S1-gpu-contract.md`）与 `specs/调研制定完全完成s1目标所需要做的工作spec-准备继续实施.md`；摘要见 `FINISHED.md`。
- **S2 已完成**（2026-12-30 收口验收）：核心渲染闭环与 `demo/01-clear`。spec：`specs/开始进入第三阶段-先调研做spec-注意这一阶段需要做第一个demo了.md`、补漏 `specs/根据上面的测评提供完整解决的方案-还有哪些漏的全部要补上.md`；摘要见 `FINISHED.md`。
- **S3 已完成**（2026-12-30 收口验收）：几何工厂 + 纹理基础 + Standard 材质 + 相机/灯光补漏（`demo/02-lit-sphere`）。spec：`specs/准备第三阶段的规划spec.md`；摘要见 `FINISHED.md`。
- **S4 已完成**（2027-01-01 验收）：PBR 核心 + `shader` 组合器 + 场景构建收口（`demo/03-pbr-sphere`）。spec：`specs/开始第4阶段的spec.md`；摘要与证据见 `FINISHED.md`。
- **S5 已完成**（2027-01-01 验收）：环境 / IBL / 纹理变体（`demo/04-environment`）。spec：`specs/来吧-第5阶段-还是先调研做spec.md`；摘要与证据见 `FINISHED.md`。
- **S6 已完成**（2027-01-01 验收）：glTF / GLB 静态加载 + 常用扩展 + 非 culling thin instances（`demo/05-gltf-viewer`）。spec：`specs/开始第6阶段spec.md`；摘要与证据见 `FINISHED.md`。
- **S7 已完成**（2027-01-01 验收）：非 CSM 阴影 + GPU picking + 核心生命周期（`demo/06-shadows`）。spec：`specs/继续第7阶段.md`；摘要与证据见 `FINISHED.md`。
- **S8 已完成**（2027-01-01 验收）：动画核心 + skeleton / morph + 形变阴影与拾取（`demo/07-animated-gltf`）。spec：`specs/开始规划第8阶段.md`；摘要与证据见 `FINISHED.md`。
- **S9 已实现（自动验证通过，待人工验收）**（2027-01-01）：发布形态 —— `moonbaby/facade`（`mount` 唯一导出、`FacadePlatform` trait + `WebPlatform`、选项校验、Promise 桥、100% 覆盖）、手写 `.d.ts` + tsc 门（`tools/check_npm_types.sh`）、`<moonbaby-scene>` 外部 JS 壳、npm 包配置与构建脚本（`tools/build_npm_package.sh`，未发布）、`demo/08-embed` 静态页（release 产物 + `<moonbaby-scene>` 真实 Chrome 回归）、skill 校验门与 `scripts/install-skills.sh`、`docs/release.md`、`release.yml`（未触发）、parity 0.1.0 收口（`tools/parity-scope.txt` + `parity.mbtx` fail-closed：750/294/860）、FUTURE 核心子集缺口登记。本轮禁止真实发布（含 `--dry-run`），`tools/check_npm_package.sh` 与 Vite 工程只写待发版轮。spec：`specs/准备开工第9阶段-先做spec.md`；待人工验收后再写入 `FINISHED.md`。
- **S9 发版形态调整**（2027-01-01，自动验证通过，待人工验收）：一条 `pnpm release <patch|minor>`（阶段 0–7：前置检查 → 计划 → 写入版本/pin/CHANGELOG → 门禁 → 本地 commit+tag → 确认点 → 外发 → 等待）—— mooncakes 本机 `moon publish`（moonkit 仅在有变更时按同档位提升，先 moonkit 后 moonbaby 并回读确认 + pin 断言）、npm 由推 tag 触发的 `.github/workflows/publish.yml`（等 ci.yml 结论 → build → 包校验 → `npm stage publish`，OIDC 可信发布，已存在则跳过；旧的 `release.yml` token 直发删除）、`--manual` 首版本机 2FA 直发（不推 tag）、`--resume` / `--prepare-only` / `--dry-run` / `--no-wait`、`pnpm release-skill` 独立发 skill、单文件 CHANGELOG 归档、git 纪律（只 push 不 commit，脏树即中止）、`tools/check_version_pins.sh` 与 release 单测串入 `tools/ci.sh`、`tools/verify_npm_package.mjs`、`tools/check_npm_package.sh` 首次实跑通过（页面检查改成 CDP）。本轮不做任何真实发布。spec：`specs/是这样啊-现在明面上10个阶段都完成了-但是最后一个阶段其实还要再调整一下-你检.md`。

## Open questions

_None._
