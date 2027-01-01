# 2027-01-01T23:57+08:00 — 一条 `pnpm release` 发版：mooncakes 本机发（moonkit 变更才发）+ npm 走 CI staged 可信发布，skill 独立发布

按批准的 spec（`specs/是这样啊-现在明面上10个阶段都完成了-但是最后一个阶段其实还要再调整一下-你检.md`，v1–v3 批注全部落实）实现 S9 发版形态调整。本轮不做任何真实发布。

## 做了什么

- **根 `package.json`**（private、无依赖、**不带 `"type": "module"`**）：`pnpm release` / `pnpm release-skill` / `pnpm test:release` 入口。
- **`scripts/release.mjs`**：一条命令 `pnpm release <patch|minor>` 的阶段 0–7 —— 前置检查（工作区必须干净，脚本只 push 绝不 commit；`git fetch` 后落后远端即中止、领先只记录外发时一并 push；默认分支；moon/gh 登录（`--dry-run`/`--prepare-only` 只记 informational）；pin 门；本地版本 == registry 最新；目标 tag 空闲；npm 状态）→ 计划（moonkit 变更判定）→ 写入（两个 `moon.mod` 版本 + 所有成员 pin + `CHANGELOG.dev.md` → `CHANGELOG.md` 归档）→ 门禁（`tools/ci.sh`、两包 `moon package --list`、moonkit `moon publish --dry-run`（已登录时）、`tools/check_npm_package.sh`，失败自动 `git checkout --` 回滚写入）→ 本地 commit（只 `git add` 显式文件列表）+ 注解 tag `v<x.y.z>` / `moonkit-v<x.y.z>` → 确认点（再断言干净 + 输入目标版本号）→ 外发（moonkit → 回读 registry 确认 + 断言 moonbaby pin → moonbaby；`--manual` 在此停）→ 等待（ci.yml success → publish.yml staged → 批准指引 → npm 公开 → `gh release create`）。flags：`--dry-run` / `--prepare-only` / `--manual` / `--resume` / `--no-wait` / `--skip-npm-check=<理由>`；`major` 直接拒绝（MoonBit 1.0 前 registry 不接受 ≥ 1.0.0）。gates 报告写到 `.release/gates/v<version>.json`（gitignored）。
- **`scripts/lib/release-core.mjs` + `.test.mjs`**：纯函数（getopt 解析与互斥、版本递增与 <1.0.0 校验、`moon.mod` 版本/pin 读写、moonkit 变更判定（只忽略 `moon.mod` 的 version 行，其余字段/文件都算）、CHANGELOG 归档、moonkit→moonbaby 闸门、gates 报告/回退命令/手动步骤），15 个 `node --test` 用例，已串入 `tools/ci.sh`。
- **`scripts/release-skill.mjs`**：独立 `pnpm release-skill [--dry-run]` —— 版本跟随 `moonbaby/moon.mod`、不 bump、不动 git；未登录先报错；用 `moonx moonbit-community/skills list --json` 判同版本已存在则跳过；`check_skill_package.sh` 后 `skills publish`。
- **`.github/workflows/publish.yml`**（新增，删除旧 `release.yml`）：tag `v*` / `workflow_dispatch`；读版本并校验 tag==版本；目标版本已在 npm 上则跳过并 notice（`--manual` 直发后推 tag 走这条）；等同一提交的 `ci.yml` 结论为 success（不重跑测试，dispatch 可勾 `skip_ci_check`）；`build_npm_package.sh` → `node tools/verify_npm_package.mjs` → `npm pack` 内容校验 → `npm stage publish --access public`（`id-token: write` 的 OIDC 可信发布，trusted publisher 只给 stage 权限，2FA 批准才公开）；显式装 `npm@12.2.3`；不设 `environment:`。
- **`tools/check_version_pins.sh`**（串入 ci）：断言工作区所有成员 `moon.mod` 的 `andares/moonbaby@x` / `andares/moonkit@x` pin 等于模块当前版本（工作区里 `@version` 被忽略、pin 写错只炸 publish）。
- **`tools/verify_npm_package.mjs`**：校验构建出的 npm 包目录（name/version/repository.url/license/type/files/exports 指向的文件存在）。
- **`tools/check_npm_package.sh` + 新 `tools/check_npm_page.mjs`**：首次实跑时发现原页面检查用 `--dump-dom --virtual-time-budget` 在异步 WebGPU 下永远 PENDING；改成 CDP 轮询等待 `#vite-status` 后通过（`npm pack` + tarball 安装 + Vite build + 无头 Chrome 全过）。
- **`CHANGELOG.md` / `CHANGELOG.dev.md`** 骨架；**`.gitignore`** 加 `.release/`。
- **文档与记忆**：`docs/release.md` 重写（一条命令各阶段、版本/tag 规则、moonkit 变更判定与发布顺序、git 纪律、恢复/回退、`--manual`、npm 首次发版与 trusted publisher 配置表、`publish.yml` 行为、2027-01-01 实测记录、发版轮待验清单、官方依据）；`AGENTS.md` 硬规则 9 / Commands / Layout / change impact；`specs/PLAN.md`；README 英中；`ARCHITECTURE.md` 追加 D24；`FUTURE.md` 改写 npm/skill 两条并新增「文档站发布 `pnpm release-home`」。

## 验证

- `tools/ci.sh` 全绿两次（含新增 pin 门与 release 单测）。
- `node --test scripts/lib/release-core.test.mjs`：15/15。
- `pnpm release patch --dry-run` / `minor --manual --dry-run`：打印完整计划、`git status --porcelain` 为空、gates 报告 `mode=preview`。
- `pnpm release major`：被拒绝并说明 <1.0.0 规则。
- 脏树（含未提交文件）→ 阶段 0 中止，无新提交。
- 临时克隆（`/tmp/mb-rel-test`，rsync 自提交后的仓）里 `pnpm release patch --prepare-only`：写入 12 个文件 → 门禁 → commit `chore(release): v0.1.1` + tag `v0.1.1` / `moonkit-v0.1.1` → 停住并打印回退命令；按打印命令 `git reset --hard HEAD~1` + `git tag -d` 后回到干净状态。第一次跑还在门禁阶段验证了失败回滚：`tools/ci.sh` 挂（根 `package.json` 的 `"type": "module"` 让 `babylon.ktx2Decoder.js` UMD 导出为空 → gltf fixture 测试失败）时脚本自动回滚了 12 个文件、零残留，随后删掉 `type` 修复。
- `tools/check_npm_package.sh` 首次实跑通过（tarball 内容、Vite build、无头 Chrome 页面）。
- `node scripts/release-skill.mjs --dry-run`：未登录时给出明确前置提示并退出 1。
- 未做（按 spec）：任何 `moon publish` / `npm publish` / `npm stage publish` / `npm trust` / `git push` / `gh release create` / npmjs.com 配置。

## 实测发现（已写进 docs/release.md）

- `moon work sync` 会重写成员 pin（`a/moon.mod` 的 `me/b@0.1.0` → `0.3.0`）；`--dry-run` 不支持。
- `moon publish --dry-run` 需要登录（未登录报 `Registry login is required; run moon login`）；未登录时无法验证它是否校验 pin 的依赖版本存在 → moonbaby 的 dry-run 排在 moonkit 发布之后。
- `npm stage` 子命令形态；`moonx moonbit-community/skills` 只有 `publish --version` / `list [--json]` / `download`。
