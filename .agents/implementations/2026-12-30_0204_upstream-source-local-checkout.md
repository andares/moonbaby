# 2026-12-30T02:04+08:00 — 签出上游 Babylon Lite 本地源码并在 AGENTS.md 记录位置与升级流程

1. 在上层目录克隆上游完整源码：`../Babylon-Lite`（`https://github.com/BabylonJS/Babylon-Lite`，Apache-2.0，完整 git 历史，约 453MB），检出与 npm 基线一致的 tag `npm-lite-v1.48.0`（commit `c0f7468ef0a1c29d108b9a8ecc665f1cbce7ded7`，2026-12-17）。
   - TS 源码：`../Babylon-Lite/packages/babylon-lite/src/`
   - 官方架构规格：`../Babylon-Lite/docs/lite/architecture/`
   - 该目录属于仓库上层目录、不属 moonbaby 仓库，不参与构建也不入 git。
2. `AGENTS.md` 新增 `## Upstream source` 节：记录本地源码路径（开发中随时参考）与全部阶段完成后随时升级/比较的命令入口。
3. `.agents/memory/ARCHITECTURE.md` 新增 `Upstream source` 小节：记录当前检出 tag/commit、克隆时上游 master（`83ecf81c`，2026-12-24，比 v1.48.0 多 11 个提交、尚无新 npm tag）、S0–S9 期间保持 1.48.0 的纪律，以及完整升级流程与需同步项（`tools/fetch_upstream.sh`、版本基线、`docs/parity.md` 重生成、`docs/divergences.md`）。
4. `.agents/memory/FUTURE.md` 增加触发项：S9 验收通过（10 阶段全部完成）后升级本地源码到最新 `npm-lite-v*` tag 并比较变更。

## 证据

- `git -C ../Babylon-Lite rev-parse npm-lite-v1.48.0^{commit}` = `c0f7468e…`（与 HEAD 一致，工作区干净）。
- 上游 tag 列表确认 `npm-lite-v1.48.0` 为当前最新 `npm-lite-v*` tag；master 领先 11 个提交但未发新 npm tag。
- `wc -m AGENTS.md` = 11439（soft 预算 12000 内）。
