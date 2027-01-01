# 发版手册（`pnpm release`）

> 状态（2027-01-01）：**工具与文档已就位，尚未发布任何东西**。本轮只交付脚本、workflow
> 与文档；首次真发（mooncakes 两包、npm 建库、skill、tag、GitHub Release）由崔总在发版轮执行。
> 发版动作在确认点之后只能由崔总执行（AGENTS.md 硬规则 12）；agent 只准备与验证。

## 一条命令

```bash
pnpm release patch            # 0.1.0 → 0.1.1
pnpm release minor            # 0.1.0 → 0.2.0
pnpm release patch --dry-run          # 只打印计划，零写入
pnpm release patch --prepare-only     # 走到本地 commit + tag 停住，不推不发布
pnpm release patch --manual           # 走到 mooncakes 发完停住，npm 由崔总本机 2FA 直发
pnpm release patch --no-wait          # 推完 tag 就返回，不盯 CI / npm
pnpm release patch --skip-npm-check=<理由>   # 跳过 npm 打包链校验（理由记进 gates 报告）
pnpm release --resume [--manual] [--no-wait] # 半途失败后把当前版本发完（不 bump）
pnpm release-skill [--dry-run]        # 独立发 skill（mooncakes skills registry）
```

`major` 被直接拒绝：MoonBit 1.0 之前 mooncakes 不接受 ≥ 1.0.0 的版本。

### 阶段 0–7

| 阶段 | 做什么 | 可回退 |
| --- | --- | --- |
| 0 前置检查（零写入） | 工作区必须干净（`git status --porcelain` 为空，脚本**只 push、绝不 commit**）；`git fetch origin`，落后远端即中止，领先只记录「外发时一并 push」；必须在默认分支；`moon whoami` 已登录、`gh auth status` 可用（`--dry-run` / `--prepare-only` 允许未登录）；`tools/check_version_pins.sh`；本地版本 == registry 最新（未发布过则要求 `0.1.0` 且无 tag）；目标 tag 未被占用；npm 上 `moonbaby` 状态 | 无写入 |
| 1 计算与计划（零写入） | 判定 moonkit 是否有变更；算 next（moonbaby 必然提升，moonkit 仅在有变更时同档位提升）；打印计划 | 无写入 |
| 2 写入 | bump `moonbaby/moon.mod`（+ 条件 `moonkit/moon.mod`）；重写工作区所有成员 `moon.mod` 的 `andares/moonbaby@x` / `andares/moonkit@x` pin；把 `CHANGELOG.dev.md` 条目归档成 `CHANGELOG.md` 顶部新章节（无条目跳过） | 失败时 `git checkout --` 本次写入的文件 |
| 3 门禁（在已写入版本的树上） | `tools/ci.sh` 全量；两包 `moon package --list`；`moon publish --dry-run`（moonkit，已登录时）；`tools/check_npm_package.sh`（npm pack + tarball 安装 + Vite + 无头 Chrome） | 失败即回滚阶段 2，零残留 |
| 4 本地提交与 tag | 只 `git add` 本轮写入的显式文件列表；`chore(release): vX.Y.Z`；注解 tag `vX.Y.Z`（moonkit 发布时再加 `moonkit-vX.Y.Z`） | `git reset --hard HEAD~1 && git tag -d ...` |
| 5 最后确认点 | 再断言一次工作区干净；打印 gates 报告；**必须输入目标 moonbaby 版本号**才继续 | 仍零外发 |
| 6 外发 | moonkit（有变更时）→ 回读 registry 确认 → 断言 moonbaby pin == 该版本 → moonbaby → push 分支 + tags（tag 触发 `publish.yml`）；`--manual` 在这里停（见下） | **不可逆** |
| 7 等待与收尾 | 等 `ci.yml` 结论为 success、`publish.yml` 完成 staged → 打印批准指引 → 轮询 npm 直到公开 → `gh release create vX.Y.Z --generate-notes`（best-effort） | — |

gates 报告写在 `.release/gates/v<version>.json`（gitignored），`mode` 为 `preview`
（`--dry-run` / `--prepare-only`）或 `execute`（进入外发）。

### 版本与 tag

| 对象 | 版本来源 | 每次发版 | tag |
| --- | --- | --- | --- |
| mooncakes `andares/moonbaby` | `moonbaby/moon.mod` | 必然提升（patch/minor） | `v<x.y.z>` |
| mooncakes `andares/moonkit` | `moonkit/moon.mod` | 仅在有变更时按同档位提升 | `moonkit-v<x.y.z>`（仅发布时） |
| npm `moonbaby` | 同 `moonbaby/moon.mod` | 与 moonbaby 同号 | 复用 `v<x.y.z>` |
| skill `andares/moonbaby` | 同 `moonbaby/moon.mod` | 独立命令 `pnpm release-skill`，不 bump | 无 |

**moonkit 有没有变更**（D7/D16）：基线 tag = `moonkit-v<registry 上最新已发布版本>`；
`git diff --name-only <基线>..HEAD -- moonkit/` 非空即「有变更」，但只有 `moonkit/moon.mod`
变化时再比一次「去掉 `version = "..."` 行后的内容」——相同则判为无变更（上次 bump 了但没发出去，
不重复 bump）。`moon.mod` 的其他字段变化仍算变更；`README.md` / `LICENSE` / `pkg.generated.mbti`
等任何 tracked 文件变化都算变更。registry 未发布过或基线 tag 不存在 → 判为有变更（宁可多发一次）。

**发布顺序硬约束**（D20）：moonkit 有变更时必须先发 moonkit —— registry 校验 moonbaby 的精确
pin 指向的版本已存在。脚本在 moonkit 发布后回读 `GET /api/v0/registry/modules/andares/moonkit`
确认 `version` 等于目标版本，并断言 `moonbaby/moon.mod` 的 pin 等于该版本，否则中止、不发
moonbaby。pin 重写与两个版本 bump 在同一个 release commit 里（早于任何 publish）。

### git 纪律（D23）

- **只 push、绝不 commit**：工作区有任何未提交项就在阶段 0 中止（不同于 promptdown 的自动 sync 提交）。
- release commit 只含本轮写入的版本文件 / pin / CHANGELOG（显式 `git add` 列表，禁用 `git add -A`）。
- 本地领先远端的既有 commit 在阶段 6 随 `git push origin <branch>` 一并推送；本地落后远端即中止。
- 确认点前与外发前各再断言一次工作区干净（门禁跑很久，期间有人改文件就中止）。

### 恢复与回退

- 阶段 2/3 失败：脚本自动 `git checkout --` 回滚本次写入，零残留。
- 阶段 4 之后未外发：按 `--prepare-only` 打印的命令回退（`git reset --hard HEAD~1` + `git tag -d ...`）。
- 阶段 6 中途失败（moonkit 已发、moonbaby 未发，或 mooncakes 已发、tag 未推）：`pnpm release --resume`
  —— 不 bump、不重写 CHANGELOG，tag 已在 HEAD 则跳过，重跑门禁后进确认点，把当前版本发完；
  moonkit 已在 registry 上则跳过发布，但本次 release 的 `moonkit-v…` tag 仍会保留、必要时补打并推送
  （tag 属于 release，不属于「是否需要再次 publish」的判定）。
- 阶段 6 之后不可回退：mooncakes 只能 `moon deprecate`，npm 只能弃用或发新版。

### `--manual` 手动直发（首版走这条，D19/D22）

`pnpm release <patch|minor> --manual` 跑完阶段 0–5 与阶段 6 的 mooncakes 部分就停：

- **不推分支、不推 tag**（推 tag 会触发 `publish.yml` 去 stage 同一版本，与人工直发撞车）、
  不创建 GitHub Release。
- 随后重新跑一次 `tools/build_npm_package.sh` 保证 `_build/npm/moonbaby` 与刚发的版本一致，
  打印三步手动命令：
  1. `cd _build/npm/moonbaby && npm login && npm publish --access public`（交互 2FA；unscoped 默认 public）
  2. `git push origin <branch> refs/tags/v<x.y.z>`（有 moonkit 时再加 `refs/tags/moonkit-v<x.y.z>`）
  3. `gh release create v<x.y.z> --generate-notes`

手动直发之后再推 tag 是正常流程：`publish.yml` 看到该版本已在 npm 上就跳过并打印提示
（tag 推送与 `workflow_dispatch` 都跳过），不会报错。

## 前置条件（一次性）

| 项 | 要求 | 不满足时 |
| --- | --- | --- |
| mooncakes 登录 | `moon login`（写 `$MOON_HOME/credentials.json`）；`moon whoami` 显示账号 | 阶段 0 中止（`--dry-run`/`--prepare-only` 只记录 informational） |
| GitHub CLI | `gh auth login`（阶段 7 查 `ci.yml`/`publish.yml` 结论、建 GitHub Release） | 阶段 0 中止（同上仅在真正外发时） |
| npm 账号 2FA | 2FA 开启（建议 WebAuthn/FIDO，官方要弃用 TOTP） | 无法批准 staged 版本 / 无法本机直发 |
| npm trusted publisher | 见下表；**首次发版前不需要**（首版走 `--manual` 本机直发） | `publish.yml` 的 `npm stage publish` 会 404/401 |
| 工作区干净 | `git status --porcelain` 为空 | 阶段 0 中止 |
| 版本 pin | `tools/check_version_pins.sh` 通过（已串入 `tools/ci.sh`） | 阶段 0 中止 |

### npm trusted publisher 配置（首次直发之后、下次 CI staged 之前配）

npm 上包 Settings → Trusted publishing → Add trusted publisher → GitHub Actions
（或 CLI：`npm trust github moonbaby --file publish.yml --repo andares/moonbaby --allow-stage-publish`，
需 npm ≥ 11.15.0 与交互 2FA）：

| 项 | 值 |
| --- | --- |
| 包 | `moonbaby`（unscoped，public） |
| Organization or user | `andares` |
| Repository | `moonbaby` |
| Workflow filename | `publish.yml`（只填文件名，含扩展名，必须与仓库里的完全一致、区分大小写） |
| Environment name | 留空（`publish.yml` 不设 `environment:`；将来要加必须两边同时改） |
| Allowed actions | 只允许 `npm stage publish`（**不勾** `npm publish`） |
| workflow 权限 | `id-token: write` + `contents: read` + `actions: read`（已在 `publish.yml` 里写好） |
| npm CLI | 工作流里显式装 `npm@12.2.3`（staged 需要 ≥ 11.15） |
| `package.json` `repository.url` | 必须与 GitHub 仓库一致（`https://github.com/andares/moonbaby`，由 `tools/build_npm_package.sh` 生成，`tools/verify_npm_package.mjs` 校验） |
| 有效期 | 新建配置 **2 天内**必须完成首次成功发布，否则删除重建 |

可信发布跑通后，在包 Settings → Publishing access 选「Require two-factor authentication and
disallow tokens」。

### npm 首次发版（建库）

1. **主路径（崔总 2027-01-01 定）**：`pnpm release <patch|minor> --manual` 跑到 mooncakes 发完 →
   按打印步骤在 `_build/npm/moonbaby` 里 `npm login && npm publish --access public`（交互 2FA）。
   这一步同时完成建库与首版发布，不需要占位版本、也不需要先配 trusted publisher。
2. 之后要转 CI staged 路径时，按上一节配 trusted publisher（建议在下一次发版前再配，避免 2 天有效期过期）。
3. 备选（不用 `--manual` 时的 staged 建库）：`npm stage publish` 对还不存在的包会发出公开占位版本
   `0.0.0-stage` 把名字占住，staged 的首版等 2FA 批准（`npm stage approve <stage-id>` 或 npmjs.com
   的 Staged Packages 页）后才公开。

### `publish.yml` 做什么

推 `v*` tag 或手动 `workflow_dispatch` 触发：

1. 读 `moonbaby/moon.mod` 版本；tag 推送时校验 `tag == v<version>`。
2. 目标版本已在 npm 上 → 跳过并打印 notice（`--manual` 直发后推 tag 走这条）。
3. 等同一提交的 `ci.yml` 结论为 success（不重跑测试；`workflow_dispatch` 可勾 `skip_ci_check` 应急）。
4. `tools/build_npm_package.sh` → `node tools/verify_npm_package.mjs` → `npm pack` 内容校验。
5. `npm stage publish --access public`（OIDC 可信发布，provenance 自动生成）→ 打印批准提醒。

批准：npmjs.com 的 Staged Packages 页，或 `npm stage list moonbaby` / `npm stage approve <stage-id>`
（需 2FA；批准前可 `npm stage reject <stage-id>`）。

## 实测记录（2027-01-01）

- `moon work sync` 会重写成员 `moon.mod` 的 pin（在临时工作区实测：`a/moon.mod` 的
  `"me/b@0.1.0"` 被改成 `0.3.0`）；`moon work sync --dry-run` 不支持。发版脚本自己重写 pin，
  `tools/check_version_pins.sh` 是门。
- `moon publish --dry-run` 需要登录：未登录时报 `Registry login is required; run moon login`。
  所以门禁只在已登录时跑 dry-run；`moonbaby` 的 dry-run 排在 moonkit 发布之后、moonbaby 发布之前。
- 未登录状态下无法验证「`moon publish --dry-run` 是否校验 registry 上 pin 的依赖版本存在」，
  发版轮首次真发时确认。
- `npm stage` 子命令：`publish <package-spec> [--access public] [--provenance] [--dry-run] [--otp]`、
  `list [<package-spec>]`、`view <stage-id>`、`approve <stage-id>`、`reject <stage-id>`、`download <stage-id>`。
  已在 `_build/npm/moonbaby` 实测 `npm stage publish --dry-run --ignore-scripts`：包目录内**无参数**可运行，
  dry-run 只打印 staging 计划，不创建 registry 包；`publish.yml` 的无参数调用形态与此一致。
- `moonx moonbit-community/skills`：`publish --version <semver> <dir>`、`list [--json]`（数组，含
  `owner`/`name`/`version`）、`download`；凭据与 `moon` 同一个 `credentials.json`。
  `pnpm release-skill` 用 `list --json` 判断同版本是否已存在。
- registry 查询：mooncakes 用 `GET https://mooncakes.io/api/v0/registry/modules/<owner>/<mod>`
  （200 取 `version`，404 视为未发布；`/api/v0/manifest/<mod>/<ver>` 会忽略版本段返回最新，不能用）；
  npm 用 `GET https://registry.npmjs.org/moonbaby/<version>`（200 = 已存在）。
- 工作区成员依赖的 `@version` 被忽略（从本地源码解析）：pin 写错不炸本地门禁，但会炸 `moon publish`。

## 发版轮待验（本轮不做）

1. `moon login` 后的 `moon publish --dry-run` 与真实 `moon publish`（moonkit → moonbaby 顺序与 pin 校验）。
2. `--manual` 首次直发：`npm login` + `npm publish --access public` 建库成功，版本公开。
3. 下一次发版配 trusted publisher 后，`publish.yml` 在真实 tag 上完成 staged 发布；注意 2 天有效期；
   批准前 `npm stage reject` 能撤；已发布版本再推 tag 会走「跳过」分支（可手动 `workflow_dispatch` 验证）。
4. 外部 MoonBit 项目 `moon add andares/moonbaby` + `moon add andares/moonkit` 可用。
5. `scripts/install-skills.sh <tmp-dir>` 装出 moonbaby + babylite 两个 skill。
6. release 产物真 GPU 冒烟（`_site/08-embed/` 与 Vite 示例；自动检查用 SwiftShader）。
7. `dist/moonbaby.js` 的 minify / bundle 优化（仍留发版轮）。

## 官方依据（2027-01-01 核对）

- 本地 2FA 直发保留、bypass-2FA token 直发 2027-02-28 终止：
  `https://blog.github.com/changelog/2026-12-14-npm-ending-bypass-2fa-direct-publishing-feb-28-2027-whats-next-ga/`
- npm 安全路线图（本地 2FA / 7 天 granular token / 可信发布三类）：
  `https://blog.github.com/security/supply-chain-security/our-plan-for-a-more-secure-npm-supply-chain/`
- 可信发布文档（包必须已存在、2 天有效期、workflow 文件名、`id-token: write`、provenance）：
  `https://docs.npmjs.com/trusted-publishers/`
- staged publishing（`0.0.0-stage` 占位、2FA 批准、reject）：
  `https://docs.npmjs.com/staged-publishing/`
- `npm trust` CLI：`https://docs.npmjs.com/cli/v11/commands/npm-trust/`
- 2027 Q1 路线（approve-while-scan、group、定时发布、账号级可信连接）：
  `https://github.com/orgs/community/discussions/215216`
- 首次建库不能 OIDC：`https://github.com/npm/cli/issues/8544`
