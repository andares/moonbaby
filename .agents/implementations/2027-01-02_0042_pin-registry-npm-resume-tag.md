# 2027-01-02T00:42+08:00 — 第三方审查修复：发版 pin、registry 回读、npm 前置拦截与 resume tag

第三方审查本轮（针对 366722b 之后的 S9 发版工具改动）发现并已修复：

- `scripts/release.mjs` 的 `manifestPaths()` 原先排除了 `moonbaby/moon.mod`，导致 moonkit 升版时 moonbaby 自己的 `andares/moonkit@…` pin 没有重写；`tools/check_version_pins.sh` 也跳过了这个文件。现在两者都覆盖根 manifest，并避免 release commit 文件列表重复。
- moonbaby `moon publish` 后原先只看进程退出码，没有按 D20「两包都确认后」回读 registry。新增 `waitForMooncakesVersion`，moonkit 与 moonbaby 都在发布后轮询确认目标版本，未确认则中止并提示 `--resume`。
- 阶段 0 原先只打印 npm 包名/目标版本状态，未执行「未被别人占用、目标版本尚未存在」的拦截。新增 `npmPackageInfo` 读取公开 maintainers，配合 `npmPrecheckProblem` 拒绝非 andares 所有的包名及非 resume 的重复目标版本；`--manual --resume` 已公开版本不再打印重复 `npm publish` 步骤。
- `--resume` 原先按「moonkit 是否还需 publish」决定是否处理 `moonkit-v…` tag，导致 moonkit 已发布但 tag 未推时漏推。新增 `moonkitTagForRelease`：tag 跟随 release 而不是 publish 判定；已有 tag 会保留并推送，缺失时在已验证的 release commit 上补打；所有 resume tag 都校验指向 HEAD。
- gates 报告原先在确认点前就写 `mode=execute`。现在确认前始终为 `preview`，且只有确认成功、外发前干净树检查通过后才写 `execute`。
- `tools/check_npm_page.mjs` 的本地静态服务器原先以 `startsWith(root)` 做路径边界，存在 sibling-prefix 越界读取风险；改为 `path.relative` + 绝对路径/上级路径拦截，并处理坏 URL 编码。
- `docs/release.md` 补充 `npm stage publish --dry-run --ignore-scripts` 的无参数实测证据及 resume tag 规则。
- 曾评估「moonkit 不变时跳过 publish dry-run」，但 spec 明确要求 moonkit 必跑且重复版本 dry-run 行为未实测，已撤回该未证实改动，不改变 spec 原行为。

验证：
- `node --test scripts/lib/release-core.test.mjs`：18/18 通过（新增 npm 归属/重复版本、resume tag、manual 已发布版本步骤等用例）。
- `node --check`：`scripts/release.mjs`、`release-skill.mjs`、`tools/check_npm_page.mjs`、`tools/verify_npm_package.mjs` 全通过。
- `tools/check_version_pins.sh`：18 pins 通过；故意把根 `moonbaby/moon.mod` 的 moonkit pin 改错会失败，恢复后通过。
- 在临时 clone 中以即时 gates stub 跑 `pnpm release patch --prepare-only`：release commit 中 `moonbaby/moon.mod` 同时包含 `version = "0.1.1"` 与 `andares/moonkit@0.1.1`，18 pins 通过，gates 报告为 `preview`；按打印命令 reset/tag -d 后完全回滚。另用带开发期条目的 fixture 验证 CHANGELOG 归档、dev 文件删除与回滚恢复。
- `tools/ci.sh` 全绿（含新增 pin 门与 release 单测）；`tools/check_npm_package.sh` 通过（tarball 内容、Vite build、无头 Chrome CDP 页面检查）。
- `npm stage publish --dry-run --ignore-scripts` 在包目录无参数运行成功；随后 `npm view moonbaby version` 仍 404，确认未创建 registry 包。
- 未执行任何真实 `moon publish` / `npm publish` / `npm stage publish` / `npm trust` / `git push` / `gh release create` 或 npmjs.com 配置。
